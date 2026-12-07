#!/usr/bin/env bash
# WHAT: 选择 Bash；HOW: 通过 env 查找 PATH 中的解释器；WHY: 兼容 macOS 和 Linux。

# WHAT: 解析依赖和版本；HOW: 将请求交给统一入口的 dependencies 模式；WHY: 单项查询也遵守同一退出码。
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/validate-all.sh" --check dependencies "$@"
