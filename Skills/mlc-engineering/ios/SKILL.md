---
name: ios
description: MLC iOS 定制入口；为该工程选择验证真机和品牌主题，其他 iOS 项目使用 dev_general_skill。
---

# MLC iOS

按 [MLC 框架接入](../README.md#加载公共框架)启用 [`general.ios`](../../dev_general_skill/modules/ios/MODULE.md)（`ios_task`）。目标不是 MLC 时到此为止，只用通用方法。

- 从 MLC 根 `AGENTS.md`、工程设置与依赖锁文件确认工作区、scheme、签名、代表性低配真机及该项目的验证要求，不在 Skill 保存第二份配置。业务中文说明沿用 [项目附加规则](../policies/project-development.md)。
- 涉及品牌、主题 token 或明暗模式时读 [MLC 主题](../theme-color/SKILL.md)，对应到 MLC 实际使用的动态色与资源目录。
