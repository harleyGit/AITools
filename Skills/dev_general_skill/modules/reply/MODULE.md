---
id: general.reply
version: "1.0.1"
contract_version: "1.0.0"
description: 统一面向用户的回复前缀。
activation: always
enforcement: required
dependencies: []
---

# 回复

## Inputs
本轮所有面向用户的实际回复文本，包括进度与澄清。

## Outputs
只加一次前缀的回复。

## Rules
- 每次面向用户的回复必须原样以 `‌BóYí (๑•̀ㅂ•́)و✧` 开头，作为纯文本输出；保留开头的不可见字符和昵称后的半角空格，不使用 Markdown 链接。前面不加标题、空行或代码围栏；每条回复只加一次。
- 进度说明和澄清问题也必须带此前缀，但不需要展开最终回复结构。

## Validation
发送前核对正文首字符（含不可见前导字符），不要手敲一个看起来相同的前缀。

## Failure Policy
`BLOCK_COMPLETION`：先修正正文再发出。
