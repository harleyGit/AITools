#!/usr/bin/env bash
# WHAT: 指定 Bash 解释器；HOW: 通过 env 查找 bash；WHY: 使 Finder 双击和终端启动使用同一套语法。

# WHAT: 防止静默使用空变量；HOW: 开启未定义变量检查和管道失败传播；WHY: 不完整的路径或配置应立即暴露。
set -uo pipefail
# WHAT: 限制文件读取权限；HOW: 用 umask 077 隐藏临时目录和清单；WHY: 预览含有用户文件路径。
umask 077
# WHAT: 展示启动方式；HOW: 匹配帮助参数；WHY: 只想学习用法时无需启动服务。
if [[ "${1:-}" == --help ]]; then
    # WHAT: 说明启动选项；HOW: 用 printf 输出选项及行为；WHY: 方便用户从终端选择只校验或不打开浏览器。
    printf '%s\n' '用法：./hgStart.command [--check | --no-open]' '默认在本机启动工具箱并打开浏览器。按 Ctrl+C 停止。'
    # WHAT: 完成帮助请求；HOW: 以成功状态退出；WHY: 避免进入监听流程。
    exit 0
# WHAT: 结束帮助处理；HOW: 闭合条件；WHY: 其他选项继续检查。
fi
# WHAT: 检查命令行参数；HOW: 只允许单个已知开关；WHY: 拼错参数时不能意外启动服务。
[[ $# -le 1 && ($# -eq 0 || $1 == --check || $1 == --no-open) ]] || exit 2
# WHAT: 拒绝特权运行；HOW: 检查当前用户编号；WHY: 浏览器发起的清理任务应使用当前登录用户的权限。
[[ "$EUID" -ne 0 ]] || exit 1
# WHAT: 定位项目目录；HOW: 按启动文件位置切换目录并取物理路径；WHY: 从其他目录调用时也能找到相邻的技能目录。
cd -P -- "$(dirname -- "$0")" || exit 1
# WHAT: 提供网页根目录；HOW: 导出当前物理路径；WHY: Apache 配置需要明确的静态资源位置。
export HG_WEB_ROOT="$PWD"
# WHAT: 定位两个 Skill；HOW: 从项目父目录查找 Skills；WHY: 统一使用仓库中维护的脚本。
HG_SKILLS=$(cd -P ../Skills && pwd -P) || exit 1
# WHAT: 传递脚本根目录；HOW: 将已解析的目录导出给 Apache；WHY: 让固定接口找到各自的 Shell 脚本。
export HG_SKILLS
# WHAT: 传递登录用户目录；HOW: 保存当前主目录给 CGI；WHY: 服务进程的默认工作目录与用户目录可能不同。
export HG_USER_HOME="$HOME"
# WHAT: 配置命令搜索路径；HOW: 依次列出 Homebrew 与 macOS 工具目录；WHY: Finder 启动时也能找到 FFmpeg。
export HG_PATH='/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin'
# WHAT: 准备工具箱临时目录；HOW: 在项目 src 下创建 runtime 并拒绝符号链接；WHY: 运行文件始终留在项目内。
[[ ! -L "$HG_WEB_ROOT/src/runtime" ]] && mkdir -p "$HG_WEB_ROOT/src/runtime" || exit 1
# WHAT: 分配独立工作区；HOW: 在 runtime 内创建私有会话目录；WHY: 多次启动不会共用清单或日志。
HG_RUNTIME=$(mktemp -d "$HG_WEB_ROOT/src/runtime/hg-web.XXXXXXXX") || exit 1
# WHAT: 导出运行目录；HOW: 同时设置服务路径和子进程临时目录；WHY: Apache、清理脚本和媒体工具使用相同的会话根目录。
export HG_RUNTIME TMPDIR="$HG_RUNTIME"
# WHAT: 初始化进程号；HOW: 先置空服务 PID；WHY: 即使配置检查失败也可安全清理。
server_pid=''
# WHAT: 定义退出清理；HOW: 将停止服务和回收临时目录集中到函数中；WHY: 所有退出路径都应释放自己的资源。
cleanup() {
    # WHAT: 判断服务是否启动；HOW: 检查 PID 是否已记录；WHY: 仅停止本启动器创建的进程。
    if [[ -n "$server_pid" ]]; then
        # WHAT: 请求结束服务；HOW: 向已记录的进程发送 TERM；WHY: 允许 Apache 正常关闭套接字。
        kill "$server_pid" 2>/dev/null || true
        # WHAT: 等待进程退出；HOW: 用 wait 回收子进程；WHY: 避免在服务仍使用工作区时清理它。
        wait "$server_pid" 2>/dev/null || true
    # WHAT: 结束进程处理；HOW: 关闭条件；WHY: 未启动服务时也要回收临时目录。
    fi
    # WHAT: 回收临时文件；HOW: 删除 mktemp 创建的专属目录；WHY: 清单和日志只需保留到本次会话结束。
    rm -rf -- "$HG_RUNTIME"
    # WHAT: 完成清理函数定义；HOW: 闭合函数体；WHY: 后续可通过退出钩子统一调用。
}
# WHAT: 注册退出动作；HOW: 用 EXIT 陷阱调用清理函数；WHY: 配置错误和正常停止都能清理临时文件。
trap cleanup EXIT
# WHAT: 处理终端关闭和中断；HOW: 把信号转换为普通退出；WHY: 让 EXIT 陷阱负责收尾。
trap 'exit 0' HUP INT TERM
# WHAT: 生成会话标识；HOW: 调用系统 uuidgen；WHY: 页面提交时必须持有本次服务的标识。
HG_SESSION=$(/usr/bin/uuidgen) || exit 1
# WHAT: 传递会话标识；HOW: 导出给本机 CGI；WHY: 几个接口需要核对同一会话。
export HG_SESSION
# WHAT: 指定站点配置；HOW: 使用项目内的 Apache 配置文件；WHY: 避免读取或修改系统站点配置。
config="$HG_WEB_ROOT/src/server/hg-httpd.conf"
# WHAT: 检查配置语法；HOW: 用 httpd 的 -t 模式验证；WHY: 在监听端口前发现缺少的模块或错误路径。
/usr/sbin/httpd -t -f "$config" || exit 1
# WHAT: 实现只检查模式；HOW: 在 --check 时提前返回；WHY: 终端验收无需启动站点。
[[ "${1:-}" != --check ]] || exit 0
# WHAT: 启动本机服务；HOW: 用 -X 单进程模式运行指定站点并放入后台；WHY: 启动器能跟踪进程并按需打开浏览器。
/usr/sbin/httpd -X -f "$config" &
# WHAT: 记录服务进程；HOW: 读取最近的后台进程号；WHY: 退出时只向自己的服务发送信号。
server_pid=$!
# WHAT: 设置本地入口；HOW: 使用固定的回环地址和端口；WHY: 浏览器与 CGI 的来源校验保持一致。
url='http://127.0.0.1:47831/HGMain.html'
# WHAT: 检查站点是否就绪；HOW: 静默重试本地页面，最终失败时给出提示；WHY: 启动中的暂时连接失败无需显示给用户。
/usr/bin/curl -qfs --noproxy '*' --retry 3 --retry-connrefused --retry-delay 1 -o /dev/null "$url" || {
    # WHAT: 说明启动失败；HOW: 打印端口和停止方式；WHY: 用户可以检查是否已有工具箱服务占用端口。
    printf '%s\n' '工具箱无法启动。请确认 47831 端口可用，或先停止上一份本机工具箱。' >&2
    # WHAT: 结束失败启动；HOW: 用非零状态退出；WHY: 退出钩子会回收本次临时目录。
    exit 1
    # WHAT: 完成错误处理；HOW: 闭合后备命令组；WHY: 启动成功时继续打开页面。
}
# WHAT: 确认服务仍运行；HOW: 用零号信号查询当前子进程；WHY: 端口已被其他服务占用时不能打开错误的站点。
kill -0 "$server_pid" 2>/dev/null || exit 1
# WHAT: 显示访问地址；HOW: 在终端打印入口链接；WHY: 方便手动重新打开工具箱。
printf 'HG 工具箱已启动 %s\n' "$url"
# WHAT: 检查自动打开选项；HOW: 仅在未传入 --no-open 时继续；WHY: 自动化验收可以在后台运行。
if [[ "${1:-}" != --no-open ]]; then
    # WHAT: 打开工具箱；HOW: 由 macOS 的 open 调用默认浏览器；WHY: 用户可以直接开始操作。
    /usr/bin/open "$url"
# WHAT: 结束浏览器处理；HOW: 关闭条件分支；WHY: 两种模式均应继续提供服务。
fi
# WHAT: 保持服务运行；HOW: 等待 Apache 子进程结束；WHY: 关闭终端或按 Ctrl+C 后再回收资源。
wait "$server_pid"
