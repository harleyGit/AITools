---
id: general.skill
version: "1.0.0"
contract_version: "1.0.0"
description: Skill 创建、修改、复核及演进边界。
activation: skill_development
enforcement: required
dependencies: [general.shell, general.comment, general.security, general.testing]
---

# Skill 开发与演进

## Inputs
任务触发、受影响消费者、注册表、现有规则和改动授权。

## Outputs
单一规则来源、可解析的接口/依赖、版本记录和校验证据。

## Rules
- 先定位已有模块。公共能力复用或新增 `MODULE.md`，业务 Skill 只声明依赖并写特有行为；不增加同职责 Skill，不把业务路径放入公共模块。
- 框架、模块和契约版本分开维护：修复为 PATCH，兼容新增为 MINOR，不兼容契约变更为 MAJOR；修改对应索引和 `CHANGELOG.md`。
- Skill Evolution 等工具的自动提案不能更改公共接口或全局强制规则，除非获明确授权；不能自动降低安全、语言、逐行注释或校验要求。演进变更跟普通变更用同一套校验，不存在自动放行路径。
- 平台元数据只描述展示和触发；不把自定义依赖系统写成 CLI 原生能力。接入和验收参见[使用说明](../../references/module-usage.md)。

## Validation
严格验证框架与受影响消费者，运行适用回归；核对注册、加载、真实行为三种证据。

## Failure Policy
`BLOCK_COMPLETION`：兼容关系不成立、强制规则被弱化或必要证据缺失时不交付成功。
