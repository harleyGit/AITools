#!/usr/bin/env bash
# WHAT: 选择 Bash；HOW: 通过 env 查找 PATH 中的解释器；WHY: 兼容 macOS 和 Linux。

# WHAT: 运行语言、语法与静态检查；HOW: 调用统一入口的 shell 模式；WHY: 单项命令无需运行依赖检查。
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/validate-all.sh" --check shell "$@"
