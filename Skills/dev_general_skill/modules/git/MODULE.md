---
id: general.git
version: "1.0.0"
contract_version: "1.0.0"
description: Git 仓库操作、提交格式及授权边界。
activation: git_operation
enforcement: required
dependencies: [general.security]
---

# Git

## Inputs
工作区、暂存差异、真实任务范围及提交或推送授权。

## Outputs
可检查的 Git 操作结果，或按约定拟定的提交消息。

## Rules

When committing code to a git remote repository or creating local commits intended for sharing, use this commit message format:

```text
<type>: <emoji> <description>
```

Type and emoji mapping:

- `feat`:  New feature
- `fix`:  Bug fix
- `docs`:  Documentation change
- `style`:  Code formatting change that does not affect runtime behavior
- `refactor`:  Refactor that is neither a new feature nor a bug fix
- `test`:  Add or update tests

Examples:

```text
feat:  新增用户登录功能
fix: 💯 修复登录验证逻辑错误
docs: 🍎🧩 更新API文档
style: 🍄 格式化代码缩进
refactor: 🍀 重构用户服务层
test: ☔️ 添加用户模块单元测试
```

- 暂存或提交前检查 `git status`，同时审阅已暂存和未暂存差异，保留他人改动。
- 安全门禁按 [general.security](../security/MODULE.md)，选择最小且准确的类型及简明描述。
- 未明确授权不提交、不执行改写历史等破坏性操作；未明确要求不推送。

## Validation
复核差异范围及提交消息；实际提交后核对提交 ID 和工作区，不把拟定消息说成提交。

## Failure Policy
`BLOCK_COMPLETION`：授权不明或发现不应交付的内容，停止相关操作。
