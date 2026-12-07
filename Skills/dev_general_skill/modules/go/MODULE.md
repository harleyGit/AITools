---
id: general.go
version: "1.0.0"
contract_version: "1.0.0"
description: Go 工程技术入口，按任务选择语言、接口、并发和存储专题。
activation: go_task
enforcement: recommended
dependencies: []
---

# Go 技术入口

## Inputs
目标 Go 工程、实际工具链、组件和任务范围。

## Outputs
已明确验证边界的 Go 专题组合。

## Rules
先核对 `go.mod`、实际构建配置、现有实现和项目规则，不预设 router、ORM、部署或容量。跨层任务仅叠加实际涉及的模块。

| 任务 | 专题 |
| --- | --- |
| 业务逻辑、错误、context、模型、性能 | [开发](../go-development/MODULE.md) |
| HTTP/RPC、DTO、鉴权、幂等、限流 | [API](../go-api/MODULE.md) |
| goroutine、channel、锁、工作池、退出 | [并发](../go-concurrency/MODULE.md) |
| 缓存、TTL、锁、Lua、Cluster | [Redis](../redis/MODULE.md) |
| SQL、索引、事务、分页、批处理 | [MySQL](../mysql/MODULE.md) |
| 消息生产消费、offset、重平衡 | [Kafka](../kafka/MODULE.md) |
| 分析存储、摄入、聚合、去重 | [ClickHouse](../clickhouse/MODULE.md) |
| 系统容量、跨端契约及容灾 | [架构](../architecture/MODULE.md) |

## Validation
用现有 Go 工具链执行受影响路径所需检查；限于本次变更的归属和环境，不把静态检查当作功能测试。

## Failure Policy
`REPORT_LIMITATION`：发现环境、版本或依赖事实缺失时，注明无法支持的判断。
