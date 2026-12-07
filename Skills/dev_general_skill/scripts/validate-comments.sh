#!/usr/bin/env bash
# WHAT: 选择 Bash；HOW: 通过 env 查找 PATH 中的解释器；WHY: 兼容 macOS 和 Linux。

# WHAT: 检查逐行注释；HOW: 调用统一入口的 comments 模式并传递原参数；WHY: 复用文件扫描与解析结果协议。
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/validate-all.sh" --check comments "$@"
