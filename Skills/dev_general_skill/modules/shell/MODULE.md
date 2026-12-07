---
id: general.shell
version: "1.0.0"
contract_version: "1.0.0"
description: Skill 自动化脚本的语言、兼容性、静态检查与格式。
activation: script_create_or_modify
enforcement: required
dependencies: [general.comment, general.security]
---

# Shell 脚本

## Inputs
脚本路径、用途、目标平台、运行依赖和外部副作用。

## Outputs
Shell 脚本及可复核的语法、语言、静态和格式检查结果。

## Rules
Skill 自动化只用 Shell，校验、测试、辅助脚本也不例外。禁止生成或调用 Python 等非 Shell 脚本、内嵌解释器代码或借其他语言包装绕过；可调用正常 CLI、声明式数据处理工具和既有业务工具链，不能借它们运行新编写的非 Shell 自动化。此约束不替代业务工程的语言约定。

默认 Bash 3.2+，同时面向 macOS/Linux；具体规范见 [Shell 标准](references/shell-standard.md)。逐行注释由 `general.comment` 负责。

## Validation
执行 `validate-shell.sh --target <目标> --strict`；调用方式见[校验契约](../../contracts/validation-contract.md)。核对静态无法证明的解释器路径和副作用。

## Failure Policy
`BLOCK_COMPLETION`：语言、语法或必要工具检查失败时修复或阻塞。
