---
id: general.go-api
version: "1.0.0"
contract_version: "1.0.0"
description: Go HTTP/RPC 接口契约、请求链路、幂等与容量。
activation: go_api
enforcement: recommended
dependencies: [general.go, general.security]
---

# Go API

## Inputs
路由、调用者、DTO、鉴权、错误映射与下游预算。

## Outputs
保持客户端兼容的接口以及明确的失败、权限和容量语义。

## Rules

### 协议与请求链路
1. 阅读路由注册、拦截链、相邻 handler、DTO、service 和错误映射，沿用实际框架与协议。
2. 明确调用方、认证身份和资源权限；边界层解析与校验失败后立即返回。
3. DTO 注明用途、字段来源、tag、必填性、空值、单位、枚举、默认值和映射；变更联查客户端、handler、service、repository 及旧客户端行为。
4. handler 负责接口边界，service 编排业务；保留事务、幂等和补偿顺序，数据访问与响应编码分离。
5. 保持 HTTP 状态、业务错误码、响应结构和 RPC 语义；客户端按稳定错误码分支，不按可变文案判断，内部诊断不直接返回。
6. 数据库和外部调用沿用请求 context，分配超时并释放 cancel；独立任务有显式生命周期。

### 幂等与容量
- 写接口幂等键绑定主体和请求语义，说明保留期、载荷冲突、并发和结果查询；仅安全重放的操作可重试，限制次数、预算并退避。
- body、上传、分页、扇出和队列有上限及超限响应。限流说明维度、原子性、窗口突刺、拒绝及恢复；高成本接口比较令牌桶、漏桶或滑动窗口。
- 流式读写处理取消、背压、大小限制及响应开始后的失败；异步入口区分受理与完成，提供可观测状态。
- 避免重复读取完整 body、鉴权和重复恢复层。

## Validation
核对路由与中间件组合、错误映射及旧端兼容；包含缺字段、非法枚举、空值、越权、超大 body、分页边界、重复提交、并发冲突、超时、取消和部分失败。容量需代表性负载实测。

## Failure Policy
`REPORT_LIMITATION`：没有真实链路或负载证据时，不承诺兼容或容量。
