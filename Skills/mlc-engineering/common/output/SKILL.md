---
name: output
description: 当项目规则或用户引用 output 技能时使用；本兼容入口指向 dev_general_skill，不另设回复规范。
---

# 输出技能兼容入口

回复前缀、最终回复格式和发送前核对统一遵循 [dev_general_skill](../../../dev_general_skill/SKILL.md)。本轮尚未读取时，在首次面向用户回复前加载 `dev_general_skill`；客户端未注册时直接读取链接所指的文件。本轮已读则直接复用。
