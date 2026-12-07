---
id: general.example
version: "1.0.0"
contract_version: "1.0.0"
description: 用一句话说明公共模块的唯一职责。
activation: document_task
enforcement: recommended
dependencies: []
---

# 模块名称

## Inputs
列出所需上下文和前置条件。

## Outputs
列出可复核的结果或证据。

## Rules
写独立职责的规则；相邻能力使用依赖或链接。把长例子移到 references。

## Validation
说明自动检查和人工核对各能验证什么。

## Failure Policy
`REPORT_LIMITATION`：推荐模块说明未验证的范围。若为 `required`，改用 `BLOCK_COMPLETION` 并明确阻塞条件。
