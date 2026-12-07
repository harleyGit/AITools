---
name: go
description: MLC_GO 定制入口；开发接口、迁移、弹幕或统计时加载，其他 Go 项目使用 dev_general_skill。
---

# MLC_GO

先确认目标是 MLC_GO，并核对其根 `AGENTS.md` 和现行版本；其他 Go 工程只用公共方法。按 [MLC 框架接入](../README.md#加载公共框架)加载 [`general.go`](../../dev_general_skill/modules/go/MODULE.md)（`go_task`）及实际命中的通用专题。实施叠加 [MLC 项目约定](../policies/project-development.md)。

| MLC 专题 | 按需读取 |
| --- | --- |
| `RouteSpec`、API Guard、HTTP 与业务返回码 | [API](api/SKILL.md) |
| MySQL 字段说明、本地 debug 和迁移命令 | [MySQL](mysql/SKILL.md) |
| 统计投影和对账 | [statistic](statistic/SKILL.md) |
| 弹幕写入、历史、实时副本 | [danmaku](danmaku/SKILL.md) |

Redis key、Lua 位置、消息协议、聚合口径及真正写入入口按项目实际规则核对；本包不复制框架的 Redis、Kafka、ClickHouse 或 Go 并发方法。
