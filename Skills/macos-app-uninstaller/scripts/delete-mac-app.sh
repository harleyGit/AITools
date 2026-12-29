#!/usr/bin/env bash
# WHAT: 用 Bash 运行废纸篓入口；HOW: 由 env 在 PATH 中查找 Bash；WHY: 与 macOS 随附的 Bash 3.2 兼容。

# WHAT: 定位入口自身所在的脚本目录；HOW: 用 BASH_SOURCE 和 cd -P 取得物理路径；WHY: 在任意工作目录调用都能找到共用卸载器。
SCRIPT_DIR="$(CDPATH='' cd -P -- "$(/usr/bin/dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || exit 1
# WHAT: 启动废纸篓模式；HOW: 以 exec 调用相邻的 Bash 卸载器并原样转发参数；WHY: 旧入口与永久卸载共享校验，保留提示及退出状态。
exec /bin/bash "$SCRIPT_DIR/uninstall-macos-app.sh" --trash "$@"
