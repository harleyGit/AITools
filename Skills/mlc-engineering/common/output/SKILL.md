---
name: output
description: 当项目规则或用户引用 output 技能时使用；本兼容入口指向 dev_general_skill，不另设回复规范。
---

# 输出技能兼容入口

按 [MLC 框架接入](../../README.md#加载公共框架)加载 `dev_general_skill` 的 `general.reply` 与 `general.output`。客户端未注册框架时直接读相邻入口；本轮已加载则复用。
