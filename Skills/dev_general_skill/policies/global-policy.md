# 全局强制规则

规则唯一正文以对应契约或模块为准。下表给出稳定编号与归属：

| ID | 强制约束 | 归属 |
| --- | --- | --- |
| DG-001 | 已接入消费者必须继承全局规范 | [消费者契约](../contracts/consumer-contract.md) |
| DG-002 | Skill 自动化仅用 Shell | [Shell](../modules/shell/MODULE.md) |
| DG-003 | 禁止创建、生成、内嵌或调用 Python 等非 Shell 自动化 | [Shell](../modules/shell/MODULE.md) |
| DG-004 | 覆盖每个非空 Shell 代码行 | [注释](../modules/comment/MODULE.md) |
| DG-005 | 注释须给出中文 WHAT、HOW、WHY | [注释](../modules/comment/MODULE.md) |
| DG-006 | 不泄露或提交秘密 | [安全](../modules/security/MODULE.md) |
| DG-007 | 执行适用的 Shell 语法和静态检查 | [Shell](../modules/shell/MODULE.md) |
| DG-008 | 不伪造或隐去验证结果 | [验证](../modules/testing/MODULE.md) |
| DG-009 | 消费者不得覆盖强制约束和公共模块 | [消费者契约](../contracts/consumer-contract.md) |
| DG-010 | 禁止循环、未知依赖及不兼容版本 | [消费者契约](../contracts/consumer-contract.md) |
| DG-011 | 按需加载；不遍历无关模块正文 | [生命周期](../contracts/lifecycle-contract.md) |
| DG-012 | 未经授权不推送 | [Git](../modules/git/MODULE.md) |
| DG-013 | 演进不得擅自降低强制规则 | [Skill](../modules/skill/MODULE.md) |
| DG-014 | 代码改动同步修正受影响注释 | [注释](../modules/comment/MODULE.md) |
| DG-015 | 保留合理的既有工程规则和契约 | [工程实施](../modules/engineering-workflow/MODULE.md) |

始终启用 `general.reply`、`general.output`、`general.security`；其他必选模块在相应事件下强制执行。适用检查失败一律进入 `REPAIR` 或 `BLOCKED`，按[优先级](policy-priority.md)处理冲突。
