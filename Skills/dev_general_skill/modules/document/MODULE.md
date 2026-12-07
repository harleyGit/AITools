---
id: general.document
version: "1.0.0"
contract_version: "1.0.0"
description: 技术文档、操作手册及学术说明的证据与交付。
activation: document_task
enforcement: required
dependencies: [general.security]
---

# 文档

## Inputs
目标读者、文档类型、事实来源、已知限制和现有行文约定。

## Outputs
术语一致、可追溯、可核对的文档。

## Rules
- 技术规格写清目标和非目标、版本与约束、接口/数据语义、失败回退、验收证据；不把计划和未经证实的数字写成事实。
- 操作手册写清前置条件、执行目录、参数、预期结果、影响和恢复；范例不含真实凭据，不默认执行有副作用命令。
- 学术文档区分结果、假设、限制和推论；使用要求的引用样式，注明可核验来源，不杜撰作者、文献或数据。
- 与现有项目文本保持语言、目录和术语一致；变更链接、代码示例或契约时同步相关文档。

## Validation
核对引用、相对链接、命令、版本、数据和代码来源；未执行的例子注明，不把静态核对写成运行验收。

## Failure Policy
`BLOCK_COMPLETION`：关键事实无来源或示例会误导时，修订或标出不能证实的范围。
