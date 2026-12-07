---
name: output
description: 每轮首次面向用户回复前加载；通过本兼容入口使用 dev_general_skill 的统一回复规范。
---

# 输出技能兼容入口

回复前缀、最终回复格式和发送前核对统一遵循 [dev_general_skill](../../../dev_general_skill/SKILL.md)。本轮尚未读取时，在首次面向用户回复前加载 `dev_general_skill`；客户端未注册时直接读取链接所指的文件。本轮已读则直接复用。
