---
name: mysql
description: 仅用于 MLC_GO 的 MySQL 字段 COMMENT、迁移命令与本地 debug 排障。
---

# MLC_GO MySQL

按 [Go 入口](../SKILL.md) 启用 [`general.mysql`](../../../dev_general_skill/modules/mysql/MODULE.md)（`mysql_task`）。以下只补充项目规则。

- 新建表或新增、修改字段时，每个受影响字段的 SQL `COMMENT` 用中文说明业务含义；金额、数量注明单位，状态注明枚举，时间注明精度和已确认的时区，空值、默认值、标识及版本号说明关键语义。保留字段类型、默认值、空值和索引，不用 SQL 行注释代替 `COMMENT`。
- SQL 放在项目规定位置；常量旁按[项目说明规则](../../policies/project-development.md)注明索引、事务或降级前提。模型字段说明对应列、精度与索引约束，SQL 标识符保留现有契约；记录请求 ID 等诊断，不打印完整敏感参数。
- `go run ./cmd/hg_config_check --env=debug --check=migration-version` 用于只读检查本地配置对应的库。`go run ./cmd/hg_config_check --env=debug --migrations-dir ./migrations` 会执行**所有待应用迁移**；只在项目现行规则或用户明确授权、本次任务确实变更迁移、实际连接核实为本机 debug、且待应用版本仅在授权范围时才可执行。pre/prod、共享库、未知地址、非本次迁移、重置、force、down 或清理须单独确认。
- 迁移成功仍报错时，在同库只读核验实际查询、字段映射、扫描错误和跨表 ID 排序规则（如 MySQL `1267`）；不因新表未显式写 `COLLATE` 就认定与旧表一致。回归还要确认运行实例已加载变更后的 SQL。
