# 迁移与所有权

| 原规则 | 新来源 |
| --- | --- |
| `dev_general_skill/SKILL.md` 的回复、输出、提交 | `general.reply`、`general.output`、`general.git`；秘密门禁归 `general.security` |
| MLC 的 `common/` 通用流程 | `general.architecture`、`general.engineering-workflow`、`general.code-review`、`general.security`、`general.testing`、`general.output` |
| Go 开发、接口、并发与存储方法 | `general.go` 及对应 `go-*`、`redis`、`mysql`、`kafka`、`clickhouse` 模块 |
| React、iOS、主题方法 | `general.react`、`general.ios`、`general.theme` |

原 `common/` 入口保留兼容跳转；原 Go 开发、并发及纯存储专题的独立路径迁入模块，新代码只引用模块 ID 或当前路径。MLC 的 DTO/返回码、路由、数据迁移授权、统计、弹幕、JSX、缺图、设备条件和品牌色仍归消费者，不从框架反向引用 MLC。

迁移顺序：核对原约定 → 提取单一公共实现 → 为消费者声明依赖 → 删除重复正文 → 严格校验并确认宿主可发现。交付需保留原回复字符、六项编号标题和 Git 类型映射。平台自带 Skill、无关自维护 Skill 和用户全局配置不能未经授权批量迁移。

演进方式见 [general.skill](../modules/skill/MODULE.md)。迁移后的安装、验证口径见[模块使用说明](module-usage.md)。
