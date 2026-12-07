---
name: api
description: 当任务涉及 Go HTTP 或 RPC 接口开发、请求校验、响应协议、鉴权限流、幂等或接口性能审查时使用。
---

# Go API SOP

通用流程见 [Go 入口](../SKILL.md)，授权与敏感信息处理见 [安全](../../common/security/SKILL.md)，验证方法见 [测试](../../common/testing/SKILL.md)。

## 协议与请求链路
1. 阅读路由注册、拦截链、相邻 handler、DTO、service 和错误映射，沿用实际框架与协议。
2. 明确调用方、认证身份和资源权限；边界层解析与校验失败后立即返回，不继续昂贵 I/O。
3. DTO 注明用途、场景、字段来源、tag、必填性、空值、单位、枚举、默认值和前后端映射；变更联查客户端、handler、service、repository 及旧客户端行为。
4. handler 只处理接口边界，由 service 编排业务，保留事务、幂等和补偿顺序；数据访问与响应编码分离。
5. 保持 HTTP 状态、业务错误码、响应结构和 RPC 错误语义；内部诊断上下文不直接作为响应返回。
6. 数据库和外部调用沿用请求 context，分配超时并释放 cancel；独立任务有显式生命周期，不借脱离 context 掩盖超时。

## MLC_GO 专用：接口注册与 API Guard 同步（必查）
- 新增接口或修改路径、HTTP 方法、版本、鉴权要求时，同时核对业务路由和 API Guard 规则，不能仅添加 handler 或路由。
- MLC_GO 新路由以 `internal/pkg/hg_router/` 的 `RouteSpec` 为统一声明源：同一声明生成 HTTP 绑定、路由目录与 Guard 规则。确保 Method、SubPath、Version、NeedAuth、Permissions、PermissionMatch 和 Handler 一致；Guard 路径以实际 `StripPrefix` 后的模块内路径为准。同一路径可有 GET/POST 等不同方法，排障时必须确认实际方法，不能只看 URL。
- `RouteSpec.Permissions` 声明 JWT 后检查的 IAM 全局权限，使用 `internal/pkg/permission` 的已知枚举；默认 all，只有明确共享的读入口才使用 any。service/repository 仍须按[安全](../../common/security/SKILL.md)核验业务主体、对象与租户边界。
- 授权只信任 JWT 身份和服务端 IAM/业务数据，不把 `X-Role`、请求体 userID 或客户端权限列表当作身份或权限。authorizer 缺失或权限服务故障返回 503；确定无权才使用集中错误构造返回 403，按安全规则说明所需 IAM 权限及“由生效角色授予”。
- 典型遗漏：新增 handler 却未加入模块 `RouteSpec`、同一路径选错 GET/POST、权限枚举与 IAM 三段编码不一致，都会在进入业务或权限判断时出现 404/403。此时先核对路由目录和实际 Method，再检查 IAM 与业务资格，不要把协议层失败误判为数据缺失。
- 验证路由目录与 Guard 规则一致性时，使用已有测试或手动核验真实路由组及根入口相同的 `StripPrefix` 链；仅直接调用 handler 不能覆盖此类问题。
- 验证区分路由可达、鉴权通过与业务成功：缺少公共请求头、签名或 JWT 时，应按既有协议返回对应校验错误，不能为消除404关闭鉴权。涉及前端代理时还需核对实际代理 URL；未携带有效登录会话验证成功响应，不得宣称完整接口或浏览器验收通过。

## MLC_GO 专用：HTTP 状态与业务返回码（必查）
- 每次新增、修改接口，都先在 `MLC_GO/internal/response/` 查集中定义：`hgerrors/hg_codes_*.go` 是业务码字典，`hg_legacy_codes.go` 和 `hg_business_response.go` 处理旧码及响应协商。按业务含义、失败原因和 HTTP 状态核对该接口应新增、删除映射、复用或调整哪些返回码，并同步客户端及接口文档。
- 同原因、同恢复方式的错误优先复用；确无对应语义才在所属 `hg_codes_*.go` 注册唯一的新码和公开文案，用 `hgerrors.Wrap` 保留内部原因。停用接口返回时可以删除该分支的映射，但不删、不重用、不改义已发布的编号；新语义分配新码，联查旧客户端，并按仓库发布规范评审新版字典及增量迁移。
- 联调分别核对 HTTP 状态和响应体的 `code`/`error`，不要用文案判断分支。业务响应 v2 通过 `Accept: application/vnd.mlc.v2+json` 显式协商；旧协议仍需保持兼容。验证实际成功及失败响应，至少运行 `go test ./internal/response/...`；用 `go run ./cmd/hg_error_catalog -baseline docs/error-codes.v1.json` 校验历史快照（有新版时传最近发布的快照），命令只导出，不自动写库或修改历史迁移。

## 幂等与容量
- 写接口的幂等键绑定调用主体和请求语义，明确存储、保留期、载荷冲突、并发处理和超时后的结果查询方式。
- 仅对可安全重放操作重试，限制次数、总预算并退避，避免放大下游压力。
- body、上传、分页、扇出和队列有上限及超限响应；容量目标依据请求率、并发、响应大小和下游预算。
- 限流明确用户、租户或 IP 等维度、拒绝及恢复行为，保证原子性并评估窗口边界突刺；高成本接口优先评估令牌桶、漏桶或滑动窗口。
- 流式读写处理取消、背压、大小限制及响应已开始后的失败语义。
- 异步接口区分任务受理与完成，提供可观测状态。
- 避免重复读取完整 body、重复鉴权和无必要的 panic 恢复层；存储与并发实现使用对应专题。

## 验证重点
- 协议快照、错误映射和旧客户端兼容；缺字段、未知枚举、空值、越权、超大 body 与分页上限。
- 重复提交、并发幂等冲突、下游超时、取消和部分失败。
- 代表性流量下的吞吐、P95/P99、错误率及连接池、队列压力；未压测不宣称容量已验证。
