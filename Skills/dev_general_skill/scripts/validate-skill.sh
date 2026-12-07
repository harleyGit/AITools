#!/usr/bin/env bash
# WHAT: 选择 Bash；HOW: 通过 env 查找 PATH 中的解释器；WHY: 兼容 macOS 和 Linux。

# WHAT: 运行入口结构校验；HOW: 将参数原样交给统一入口的 structure 模式；WHY: 不复制 CLI 与报告逻辑。
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/validate-all.sh" --check structure "$@"
