---
id: general.comment
version: "1.0.0"
contract_version: "1.0.0"
description: Skill Shell 逐行注释和注释真实性。
activation: script_create_or_modify
enforcement: required
dependencies: []
---

# 注释

## Inputs
待创建或修改的 Shell 代码、参数前提、资源和失败语义。

## Outputs
非空代码行 100% 覆盖的中文注释和语义复核结果。

## Rules
每个非空代码行（含控制结束行、赋值、管道和重定向）都有中文 **WHAT**（真实作用）、**HOW**（命令、参数或变量用法）、**WHY**（选这种写法的具体理由）。空行、注释本身免注释；Shebang 在下一行说明。禁止机械复述或与代码不符；修改代码时同步修正相关说明，不把本规则扩展为业务代码的机械逐行注释。

用法与跨行映射见[注释标准](references/comment-standard.md)。

## Validation
运行 `validate-comments.sh --target <目标>` 检查结构，并逐行人工核实说明与实际行为一致；机器通过不代表语义通过。

## Failure Policy
`BLOCK_COMPLETION`：缺项、漏覆盖或说明失真先修正；未复核不得宣称完全合规。
