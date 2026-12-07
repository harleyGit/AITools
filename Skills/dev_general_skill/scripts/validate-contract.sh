#!/usr/bin/env bash
# WHAT: 选择 Bash；HOW: 通过 env 查找 PATH 中的解释器；WHY: 兼容 macOS 和 Linux。

# WHAT: 校验模块契约；HOW: 调用统一入口的 contract 模式并转发参数；WHY: 所有入口用同一套注册表解析。
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/validate-all.sh" --check contract "$@"
