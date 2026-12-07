---
id: general.security
version: "1.0.0"
contract_version: "1.0.0"
description: 秘密保护、信任边界、权限及外部副作用。
activation: always
enforcement: required
dependencies: []
---

# 安全

## Inputs
数据分类、输入来源、授权和实际访问边界。

## Outputs
最小权限的操作及经脱敏的证据；记录未验证风险。

## Rules
- 所有任务保护秘密。密钥、令牌、凭据、真实个人数据和 `.env` 不进入回复、日志、夹具或 Git；生成产物仅在项目接受且明确授权时提交。正常环境使用既有秘密管理设施；发现泄漏停止扩散，不复述原值并按项目流程处理。
- 涉及身份、外部输入、网络、存储或敏感数据时，按[工程安全细则](references/engineering-security.md)核查相应条目；普通问答不加载细则。

## Validation
交付前检查输出与差异无敏感数据；有权限或数据边界变更时，用授权隔离环境和不可敏感的夹具检查负向场景。

## Failure Policy
`BLOCK_COMPLETION`：发现泄漏、越权或不明授权时停止涉及数据或副作用的操作。
