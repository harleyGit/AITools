# 公共模块契约 1.0.0

模块文件必须位于框架内，固定为 `modules/<slug>/MODULE.md`，不使用 `SKILL.md`。ID 使用 `general.<slug>`；注册后不任意改名，消费者不得发布同命名空间的定义。

| frontmatter 字段 | 契约 |
| --- | --- |
| `id` | 与注册项及文件路径一致，唯一 |
| `version` / `contract_version` | 分别为模块版本、接口契约版本；当前契约为 `1.0.0` |
| `description` | 一句职责说明 |
| `activation` | 注册表 `events` 中的一项 |
| `enforcement` | `required` 或 `recommended`；启用后按该级别执行 |
| `dependencies` | 公共模块 ID 列表，无重复；无需依赖用 `[]` |

正文必须依次有非空 `## Inputs`、`## Outputs`、`## Rules`、`## Validation`、`## Failure Policy`；详细规则放 Rules 下的三级标题，资料以相对链接引用。模块说明适用输入、可检查的结果、约束、验证方法和失败处理；强制模块用 `BLOCK_COMPLETION`，推荐模块使用 `REPORT_LIMITATION`。

注册表保存加载索引（版本、路径、触发、执行级别、依赖），校验器要求它与模块 frontmatter 一致：索引用于轻量解析，不复制正文。依赖先于模块加载；跨模块可用链接提示另一场景，但不等于声明硬依赖。使用 [MODULE 模板](../templates/MODULE.template.md)新增模块。
