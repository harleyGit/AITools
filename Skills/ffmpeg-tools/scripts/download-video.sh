#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 用 env 从 PATH 查找 Bash；WHY: macOS 的 Bash 3.2 和 Linux 均可执行脚本。

# HTTPS MP4 直链可由 curl 获取，网页和流媒体由 yt-dlp 处理。已有文件可直接进入检查和封装阶段。

# WHAT: 打开脚本错误检查；HOW: 启用 errexit、nounset、pipefail；WHY: 准备文件失败时不能向调用者确认交付成功。
set -euo pipefail

# shellcheck source=media-common.sh disable=SC1091
# WHAT: 加载共用媒体工具；HOW: 从 BASH_SOURCE 指向的入口目录引用同级脚本；WHY: 三个入口从任意工作目录调用时都可共享依赖检查和文件发布行为。
source "$(dirname -- "${BASH_SOURCE[0]}")/media-common.sh"

# WHAT: 定义视频入口的帮助；HOW: 用函数保存可用参数；WHY: 用户查询功能时不需要准备下载依赖。
usage() {
    # L1 WHAT: 开始输出帮助内容；HOW: 用单引号限定 HERE 文档；WHY: 内容应按字面输出，包括路径和选项符号。
    # L2 WHAT: 说明脚本入口；HOW: 列出 --url 和可选参数；WHY: 用户可以直接提供 HTTPS 地址或本地文件。
    # L4 WHAT: 说明 URL 参数；HOW: 提示它可指定远程地址或本地媒体；WHY: 已下载的视频也能使用同一兼容性流程。
    # L5 WHAT: 说明输出路径；HOW: 提示桌面默认路径与日期命名；WHY: 用户仍可自定义保存目标。
    # L6 WHAT: 说明 QuickTime 模式；HOW: 列出 on 和 off 并说明默认行为；WHY: 可选择按需兼容或保持原容器和编码。
    # L7 WHAT: 说明浏览器登录态参数；HOW: 提示由调用者明确选定浏览器；WHY: 只有用户选择时才把浏览器会话用于下载。
    # L8 WHAT: 说明 cookie 文件参数；HOW: 提示读取 Netscape 格式的文件；WHY: 需要时由 yt-dlp 处理站点认证。
    # L9 WHAT: 说明帮助选项；HOW: 列出短写和全名；WHY: 保持常用命令行操作习惯。
    # L10 WHAT: 关闭帮助文本块；HOW: 写出同名定界符；WHY: 文件后续命令无需输出给用户。
    cat <<'HELP'
Usage: download-video.sh --url <https-url|local-file> [options]

  --url <url_or_path>               HTTPS 地址或已下载的本地视频路径
  --output <path>                   输出路径，默认桌面 video-YYYYmmdd-HHMMSS
  --quicktime <on|off>              默认 on，按需兼容 QuickTime；off 保留下载或输入的容器与编码
  --cookies-from-browser <browser>  由 yt-dlp 使用指定浏览器会话
  --cookies <path>                  由 yt-dlp 使用 Netscape 格式的 cookies 文件
  -h, --help                        显示帮助
HELP
    # WHAT: 完成帮助函数；HOW: 闭合函数定义；WHY: 实际下载流程从命令行解析开始。
}

# WHAT: 初始化视频处理的默认配置；HOW: 将来源、认证参数置空并打开 QuickTime 模式；WHY: 用户未要求保留原编码时应优先交付易播放的结果。
URL='' QUICKTIME_MODE=on COOKIES_BROWSER='' COOKIES_FILE='' OUTPUT=''
# WHAT: 限定可探测的常见本地视频容器和裸流；HOW: 将可独立解析的视频格式列入 FFmpeg 的允许列表；WHY: 输入不会作为引用其他文件或地址的清单再次打开。
VIDEO_FORMATS='mov,matroska,webm,avi,mpeg,mpegts,flv,ogg,asf,mxf,nut,dv,h264,hevc,ivf'

# WHAT: 读取命令行的每个参数；HOW: 有未消费的参数时反复判断第一项；WHY: 选项顺序可以由调用者自由安排。
while (($# > 0)); do
    # WHAT: 识别各视频选项；HOW: 对首参数做 case 匹配并选择固定变量名；WHY: 无需对用户参数执行命令或表达式。
    case "$1" in
        # WHAT: 识别视频来源选项；HOW: 匹配 --url；WHY: 下载地址和已下载文件都由该参数进入。
        --url)
            # WHAT: 指定来源变量；HOW: 选择全局变量 URL 接收值；WHY: 之后会区分本地文件和 HTTPS 地址。
            OPTION_VAR=URL
            # WHAT: 完成来源选项识别；HOW: 关闭当前模式；WHY: 选项值通过循环尾部统一读取。
            ;;
        # WHAT: 识别输出路径选项；HOW: 匹配 --output；WHY: 调用者可能已经为产物规划了目录和名称。
        --output)
            # WHAT: 选择输出值的存储位置；HOW: 使用固定名称 OUTPUT；WHY: 发布前会校验目标文件名和容器。
            OPTION_VAR=OUTPUT
            # WHAT: 完成输出选项分支；HOW: 关闭当前模式；WHY: 路径值将作为一个完整参数保存。
            ;;
        # WHAT: 识别 QuickTime 开关；HOW: 匹配 --quicktime；WHY: 有的用户希望保持原文件编码不变。
        --quicktime)
            # WHAT: 选择播放器兼容设置变量；HOW: 记录固定的 QUICKTIME_MODE 变量名；WHY: 稍后统一校验 on 和 off 两种状态。
            OPTION_VAR=QUICKTIME_MODE
            # WHAT: 完成播放器模式识别；HOW: 关闭当前分支；WHY: 不会同时修改其余选项。
            ;;
        # WHAT: 识别浏览器会话选项；HOW: 匹配 --cookies-from-browser；WHY: 只有明确要求时才读取浏览器的会话信息。
        --cookies-from-browser)
            # WHAT: 指定浏览器参数变量；HOW: 选择 COOKIES_BROWSER 保存用户给的浏览器表达式；WHY: 后面会原样传给 yt-dlp 的对应选项。
            OPTION_VAR=COOKIES_BROWSER
            # WHAT: 完成浏览器参数分支；HOW: 关闭当前模式；WHY: 认证信息不需要在参数遍历时读取。
            ;;
        # WHAT: 识别 cookie 文件选项；HOW: 匹配 --cookies；WHY: 认证文件要由用户明确提供并限制为本地文件。
        --cookies)
            # WHAT: 选择保存认证路径的变量；HOW: 指定 COOKIES_FILE 接收参数值；WHY: 使用前会先定位并复制用户自己的文件。
            OPTION_VAR=COOKIES_FILE
            # WHAT: 完成 cookie 文件选项识别；HOW: 关闭分支；WHY: 具体文件检查延迟到需要 yt-dlp 时。
            ;;
        # WHAT: 识别帮助参数；HOW: 接受 -h 与 --help；WHY: 和此前入口的语法一致。
        -h | --help)
            # WHAT: 显示视频脚本的帮助；HOW: 调用 usage；WHY: 告诉用户支持的下载地址与输出选项。
            usage
            # WHAT: 正常退出帮助入口；HOW: 返回退出码零；WHY: 帮助查询无需媒体依赖。
            exit 0
            # WHAT: 完成帮助模式；HOW: 结束当前项；WHY: 其他模式负责实际参数处理。
            ;;
        # WHAT: 识别未声明的参数；HOW: 由兜底分支捕获；WHY: 拼错的参数不可默默忽略。
        *)
            # WHAT: 报告无效调用；HOW: 输出固定错误而不回显未知值；WHY: 误传的参数可能包含签名地址或认证内容。
            media_error 'Unknown argument. Use --help to see the supported options.'
            # WHAT: 完成未知参数处理；HOW: 关闭当前项；WHY: 参数只能落入受支持的用途分支。
            ;;
            # WHAT: 完成参数命名；HOW: 闭合 case；WHY: 下面只处理已列出的带值选项。
    esac
    # WHAT: 确认当前选项带值；HOW: 使用共用参数检查；WHY: 漏写值时要提示具体选项名。
    media_require_value "$@"
    # WHAT: 保存该选项的值；HOW: 把第二参数赋给分支确定的变量；WHY: URL 和本地文件路径可包含特殊字符。
    printf -v "$OPTION_VAR" '%s' "$2"
    # WHAT: 消费选项和它的值；HOW: 从剩余参数首端移动两项；WHY: 下一轮可以从第一个未处理选项继续。
    shift 2
    # WHAT: 完成命令行解析；HOW: 闭合 while；WHY: 可以统一检查最终参数及下载方式。
done

# WHAT: 确认视频来源已提供；HOW: 检查 URL 变量非空；WHY: 无来源时不能继续准备下载。
[[ -n "$URL" ]] || media_error '--url is required.'
# WHAT: 确认 QuickTime 模式有效；HOW: 只允许 on 和 off；WHY: 要明确是否可改变封装或编码。
[[ "$QUICKTIME_MODE" == on || "$QUICKTIME_MODE" == off ]] || media_error '--quicktime must be on or off.'
# WHAT: 记录是否需要自动生成文件名；HOW: 将默认输出标志初始化为零；WHY: off 模式只能为默认路径自动选择容器对应的后缀。
DEFAULT_OUTPUT=0
# WHAT: 判断目标路径是否由用户给出；HOW: 检查 OUTPUT 是否为空；WHY: 仅缺省情况下提供桌面默认路径。
if [[ -z "$OUTPUT" ]]; then
    # WHAT: 标记缺省的目标文件名；HOW: 将标志设为一；WHY: 识别原容器后可自动给默认结果选择后缀。
    DEFAULT_OUTPUT=1
    # WHAT: 创建带时间戳的默认目标名；HOW: 将年、月、日、时、分、秒拼进桌面视频路径；WHY: 与原默认 MP4 命名相同。
    OUTPUT="$HOME/Desktop/video-$(date +%Y%m%d-%H%M%S).mp4"
# WHAT: 完成初始输出路径；HOW: 闭合 if；WHY: 可由共用逻辑处理路径格式和无覆盖发布。
fi
# WHAT: 检查媒体探测依赖；HOW: 查找 PATH 中的 ffprobe；WHY: 每种视频路线都必须核对真实容器与视频轨。
media_require ffprobe
# WHAT: 把指定的输出路径标准化；HOW: 使用公共路径函数处理绝对路径和引用的用户目录；WHY: 可据此在同一文件系统暂存完整产物。
media_absolute_path "$OUTPUT"
# WHAT: 保存标准化的目标路径；HOW: 读取共享函数的绝对路径结果；WHY: 之后的输入路径转换可以重用公共变量。
OUTPUT="$MEDIA_PATH"
# WHAT: 创建同盘私有工作区；HOW: 检查输出未被占用并在对应父目录创建唯一目录；WHY: 下载、处理或中断时不会留下最终名称的半成品。
media_prepare_output "$OUTPUT"

# WHAT: 将网页或流媒体交给 yt-dlp；HOW: 使用单视频设置、证书验证默认值和安全的暂存路径；WHY: 保留此前网页解析、画质选择与显式登录选项。
download_with_ytdlp() {
    # WHAT: 优先使用已配置的下载工具；HOW: 在 PATH 中查找 yt-dlp，缺失时检查用户安装目录；WHY: 工具箱和非交互终端可能没有加载用户的 Shell 配置。
    local user_home="${HOME:-}" PATH="$PATH"
    # WHAT: 选择工具箱用户目录；HOW: 在 CGI 中读取启动器传递的 HG_USER_HOME；WHY: 服务进程的 HOME 可能与桌面用户不同。
    if [[ -n ${GATEWAY_INTERFACE:-} ]]; then
        # WHAT: 定位本机用户安装位置；HOW: 只取启动器设置的绝对目录；WHY: 不从网页表单读取命令路径。
        user_home="${HG_USER_HOME:-}"
    # WHAT: 结束目录选择；HOW: 闭合条件；WHY: 后续使用同一路径规则检查下载器。
    fi
    # WHAT: 检查用户安装的 yt-dlp；HOW: 在命令缺失时验证绝对路径指向可执行文件；WHY: 避免修改其他工具的搜索顺序。
    if ! command -v yt-dlp >/dev/null 2>&1 && [[ "$user_home" == /* && -f "$user_home/.local/bin/yt-dlp" && -x "$user_home/.local/bin/yt-dlp" ]]; then
        # WHAT: 选用已有下载器；HOW: 在函数的局部 PATH 末尾追加用户安装目录；WHY: 现有系统工具仍然优先，函数返回后恢复原路径。
        PATH="$PATH:$user_home/.local/bin"
    # WHAT: 完成下载器选择；HOW: 闭合条件；WHY: 两个位置都缺失时由统一检查报告错误。
    fi
    # WHAT: 校验选中的工具；HOW: 通过公共函数检查命令或绝对路径；WHY: 缺少依赖时给出明确的失败原因。
    media_require yt-dlp
    # WHAT: 配置网页下载限制；HOW: 先准备空数组，仅在 CGI 请求中追加受限参数；WHY: 终端仍可处理其他站点及流媒体。
    local -a web_options=()
    # WHAT: 区分工具箱请求；HOW: 用 CGI 环境标记识别网页入口；WHY: 网页仅允许工具箱验证过的 B 站视频页。
    if [[ -n ${GATEWAY_INTERFACE:-} ]]; then
        # WHAT: 限制网页提取器和下载量；HOW: 仅启用 BiliBili，关闭插件和缓存并限制大小及连接时间；WHY: 避免通用网页解析和跨任务保留下载数据。
        web_options=(--use-extractors BiliBili --no-plugin-dirs --no-cache-dir --max-filesize 512M --socket-timeout 15)
    # WHAT: 完成网页限制设置；HOW: 闭合条件；WHY: 后续复用单视频下载和音画合并流程。
    fi
    # WHAT: 检查合并及元数据写入依赖；HOW: 仅在走 yt-dlp 路线时确认 FFmpeg；WHY: 音画分轨下载或嵌入元数据可能需要该工具。
    media_require ffmpeg
    # WHAT: 准备认证参数数组；HOW: 初始化为空数组；WHY: 未显式传入 cookie 选项时不读取用户会话。
    local -a authentication=()
    # WHAT: 判断是否请求浏览器会话；HOW: 检查用户提供的浏览器参数是否非空；WHY: 默认下载不触及浏览器数据。
    if [[ -n "$COOKIES_BROWSER" ]]; then
        # WHAT: 传递浏览器会话参数；HOW: 将浏览器名作为独立的 yt-dlp 参数；WHY: 值不会被 Shell 再切分成其他选项。
        authentication+=(--cookies-from-browser "$COOKIES_BROWSER")
    # WHAT: 完成浏览器配置分支；HOW: 闭合 if；WHY: cookie 文件是另一项独立的可选认证来源。
    fi
    # WHAT: 判断是否提供了登录文件；HOW: 检查 COOKIES_FILE 是否非空；WHY: 未授权时不查找或访问任何 cookie 文件。
    if [[ -n "$COOKIES_FILE" ]]; then
        # WHAT: 定位用户明确提供的认证文件；HOW: 用公共绝对路径函数转换；WHY: 文件路径里可以包含空格并保持原样。
        media_absolute_path "$COOKIES_FILE"
        # WHAT: 确认认证文件可读；HOW: 检查它是可读取的普通文件；WHY: 不应把缺失文件、设备或目录交给下载工具。
        [[ -f "$MEDIA_PATH" && -r "$MEDIA_PATH" ]] || media_error 'The specified cookies file is not readable.'
        # WHAT: 制作本次使用的认证文件副本；HOW: 将原文件复制到私有工作区；WHY: yt-dlp 保存会话时不会改写用户的文件。
        cp -- "$MEDIA_PATH" "$MEDIA_WORK_DIR/cookies.txt"
        # WHAT: 使用临时的认证文件；HOW: 把副本路径作为 --cookies 参数的值；WHY: 退出清理会回收这份认证信息副本。
        authentication+=(--cookies "$MEDIA_WORK_DIR/cookies.txt")
    # WHAT: 完成认证参数准备；HOW: 闭合 if；WHY: 下载调用可只携带用户指定的认证选项。
    fi
    # WHAT: 选择可用画质；HOW: 先按分辨率排序，同等分辨率优先选择 H.264 和 AAC；WHY: 保留画面尺寸并尽量避免二次压缩和转码开销。
    local format_order='res,vcodec:h264,br,acodec:aac'
    # WHAT: 限制目标画质；HOW: 优先选择 1080P 及以下，仅在没有 1080P 及以下流时使用其他画质；WHY: 避免为 4K 或 8K 占用大量磁盘和解码内存。
    local format_selector='bv*[height<=1080]+ba/b[height<=1080]/bv*+ba/b'
    # WHAT: 处理原编码选项；HOW: 关闭兼容转换时选用同分辨率下的高压缩率编码；WHY: 可以直接保留体积较小的原始视频流。
    if [[ "$QUICKTIME_MODE" == off ]]; then
        # WHAT: 优先选用高效视频编码；HOW: 使用 yt-dlp 的默认编码顺序；WHY: 原编码模式无须为 QuickTime 优先选择 H.264。
        format_order='res,vcodec,br,acodec:aac'
    # WHAT: 结束排序设置；HOW: 闭合条件；WHY: 两种模式都优先保证 1080P 清晰度。
    fi
    # WHAT: 下载单个网页视频或流；HOW: 优先选择 1080P 及以下画质和音频，合并后取得真实路径并保留证书检查；WHY: 支持分轨及单文件来源，避免大体积高分辨率流。
    if SOURCE=$(yt-dlp --ignore-config "${web_options[@]+"${web_options[@]}"}" --no-playlist --no-overwrites --no-part --no-simulate --print after_move:filepath -f "$format_selector" -S "$format_order" --merge-output-format mp4 --embed-metadata --downloader-args 'ffmpeg_i:-tls_verify 1' "${authentication[@]+"${authentication[@]}"}" -o "${MEDIA_WORK_DIR//%/%%}/source.%(ext)s" -- "$URL" 2>"$MEDIA_WORK_DIR/yt-dlp.log"); then
        # WHAT: 校验下载文件的位置和类型；HOW: 用 -ef 比较父目录与工作区，再检查文件名、普通文件和符号链接；WHY: yt-dlp 会合并路径中的重复斜杠，同一目录可能有不同的路径写法。
        [[ "${SOURCE%/*}" -ef "$MEDIA_WORK_DIR" && "${SOURCE##*/}" == source.* && -f "$SOURCE" && ! -L "$SOURCE" ]] || media_error 'yt-dlp did not report a usable downloaded file.'
        # WHAT: 统一后续处理的路径；HOW: 用工作区路径和已验证的文件名重建来源；WHY: 直接发布时能识别暂存文件并避免重复复制。
        SOURCE="$MEDIA_WORK_DIR/${SOURCE##*/}"
    # WHAT: 对失败下载给出脱敏诊断；HOW: 使用工作区中保存的工具日志判断错误种类；WHY: 包含签名地址的原始错误无需回显。
    else
        # WHAT: 检查是否为证书错误；HOW: 在私有日志中匹配常见证书失败文案；WHY: 可给出准确提示而不公开完整地址。
        if LC_ALL=C grep -Eqi 'certificate.*(verify|verification|failed)|self.signed certificate' "$MEDIA_WORK_DIR/yt-dlp.log"; then
            # WHAT: 报告 HTTPS 证书验证失败；HOW: 返回固定的脱敏错误；WHY: 防止把验证失败当成视频格式错误。
            media_error 'HTTPS certificate verification failed in yt-dlp.'
        # WHAT: 完成证书错误分类；HOW: 闭合 if；WHY: 其余下载失败由统一错误提示处理。
        fi
        # WHAT: 报告非证书类下载失败；HOW: 使用不含 URL 或认证内容的固定消息；WHY: 上层调用日志不应泄露用户签名参数。
        media_error 'yt-dlp failed to download the requested video.'
    # WHAT: 完成下载结果处理；HOW: 闭合 if；WHY: 函数成功返回时 SOURCE 指向本次下载文件。
    fi
    # WHAT: 完成 yt-dlp 下载函数；HOW: 闭合函数定义；WHY: 调用方可以继续核对下载容器。
}

# WHAT: 下载 HTTPS MP4 直链；HOW: 让 curl 写固定位置并限制原始和重定向协议；WHY: 可直接下载的文件无需网页提取工具。
download_direct_mp4() {
    # WHAT: 记录 curl 的退出状态；HOW: 预留局部变量；WHY: 需要区分证书失败和可安全回退的下载失败。
    local status
    # WHAT: 指定此路线的暂存媒体路径；HOW: 拼接私有目录和固定 MP4 文件名；WHY: 避免将 URL 中的文本作为本地文件名。
    SOURCE="$MEDIA_WORK_DIR/direct.mp4"
    # WHAT: 发起 HTTPS MP4 下载；HOW: 禁止用户 curl 配置和 URL 通配，限定 HTTPS 并保留默认校验；WHY: 重定向及本地配置都不能关闭这个入口的证书检查。
    if curl --disable --globoff --fail --location --silent --show-error --proto '=https' --proto-redir '=https' --output "$SOURCE" -- "$URL" 2>/dev/null; then
        # WHAT: 标记按 MP4 直链取得的文件；HOW: 设置检查实际容器的标志；WHY: HTTP 成功状态不能证明响应体是 MP4。
        DIRECT_MP4=1
        # WHAT: 完成直链下载函数；HOW: 返回零；WHY: 调用方将检查事件成功后得到的媒体文件。
        return 0
    # WHAT: 保存失败的退出值；HOW: 仅在 curl 返回非零时进入此分支；WHY: 不用后续命令的返回值覆盖原错误。
    else
        # WHAT: 保存 curl 返回的错误码；HOW: 立即读取 Bash 中的上一命令状态；WHY: 降级决策可区分证书问题和其他网络问题。
        status=$?
    # WHAT: 完成 curl 状态读取；HOW: 关闭 if；WHY: 下面依据失败类别给出诊断或回退。
    fi
    # WHAT: 判断 HTTPS 验证是否失败；HOW: 匹配 TLS 握手、证书验证和证书库的常见错误码；WHY: 认证失败时应立即停止该次下载。
    case "$status" in
        # WHAT: 识别证书或 TLS 失败；HOW: 按 curl 定义匹配关键退出码；WHY: 此类问题不能依靠误用不验证证书的方式继续。
        35 | 51 | 58 | 59 | 60 | 77 | 83 | 90 | 91)
            # WHAT: 报告脱敏的 TLS 错误；HOW: 给出 curl 的退出码而不回显 URL；WHY: 提供排查依据同时保护地址中的令牌。
            media_error "HTTPS certificate or TLS verification failed (curl exit $status)."
            # WHAT: 完成证书错误分支；HOW: 关闭模式项；WHY: 其他下载失败才可以走保留验证的回退路线。
            ;;
            # WHAT: 完成 TLS 错误判定；HOW: 关闭 case；WHY: 当前仍能执行表示没有命中证书错误分支。
    esac
    # WHAT: 检查是否具备备用下载器；HOW: 从 PATH 查询 yt-dlp；WHY: 下载失败时允许试用网页提取而无需安装工具。
    if command -v yt-dlp >/dev/null 2>&1; then
        # WHAT: 报告下载路线回退；HOW: 给出原始 curl 退出码并说明调用 yt-dlp；WHY: 调用者能了解失败来源而看不到敏感 URL。
        printf '[INFO] curl failed (exit %s). Trying yt-dlp.\n' "$status" >&2
        # WHAT: 运行 yt-dlp 回退；HOW: 调用使用默认 TLS 校验的下载函数；WHY: 保留直链失败时使用备用工具的行为。
        download_with_ytdlp
    # WHAT: 处理无备用工具的失败；HOW: 进入未发现 yt-dlp 的分支；WHY: 当前 curl 下载无法生成有效产物。
    else
        # WHAT: 报告无法下载直链；HOW: 输出脱敏的 curl 退出码；WHY: 失败原因无需暴露 URL 参数。
        media_error "Could not download the HTTPS MP4 (curl exit $status)."
    # WHAT: 完成回退处理；HOW: 闭合 if；WHY: 只有备用下载器成功才会继续探测媒体。
    fi
    # WHAT: 完成直链下载函数；HOW: 闭合函数定义；WHY: 下载方式与本地兼容处理逻辑保持独立。
}

# WHAT: 初始化媒体来源记录；HOW: 将待处理路径置空，直链标志置零；WHY: 本地或 yt-dlp 路线无需继承 MP4 直链限制。
SOURCE='' DIRECT_MP4=0
# WHAT: 优先把传入值当作一个本地路径检查；HOW: 用公共函数解析绝对路径；WHY: 已下载的文件可直接处理，文件名包括空格也能识别。
media_absolute_path "$URL"
# WHAT: 选择已下载文件或网络下载路线；HOW: 先判断规范化的路径是否为普通文件；WHY: 已下载文件无需使用网络或认证选项。
if [[ -f "$MEDIA_PATH" ]]; then
    # WHAT: 保存用户的本地视频路径；HOW: 读取公共函数的路径结果；WHY: 本地处理阶段只读此文件。
    SOURCE="$MEDIA_PATH"
# WHAT: 处理网络来源；HOW: 当没有匹配本地文件时进入 HTTPS 分支；WHY: 避免把一个失效的本地文件名当作联网指令。
else
    # WHAT: 限制可发起的网络协议；HOW: 只接受带 HTTPS 方案的地址；WHY: 除了本地文件，下载必须从有证书校验的地址开始。
    [[ "$URL" == [hH][tT][tT][pP][sS]://* ]] || media_error 'Provide an existing local video file or an HTTPS URL.'
    # WHAT: 获取不含查询和片段的 URL 文本；HOW: 去掉第一个问号或井号之后的内容；WHY: 判断直链后缀时不需要读取签名参数。
    URL_PATH="${URL%%[?#]*}"
    # WHAT: 选择公开 MP4 的下载方式；HOW: 检查后缀和认证选项，并确认 curl 可用；WHY: 明确使用登录态或需要网页解析时交给 yt-dlp。
    if [[ "$URL_PATH" == *.[mM][pP]4 && -z "$COOKIES_BROWSER" && -z "$COOKIES_FILE" ]] && command -v curl >/dev/null 2>&1; then
        # WHAT: 使用 curl 下载公开直链；HOW: 调用限制 HTTPS 并处理失败分类的函数；WHY: 常见的公开 MP4 无需 yt-dlp 即可获取。
        download_direct_mp4
    # WHAT: 处理网页、流媒体或显式认证；HOW: 切换到具备站点提取能力的下载器；WHY: 这类来源可能包含多个可选画质或音视频轨。
    else
        # WHAT: 运行单视频提取和下载；HOW: 通过统一函数调用 yt-dlp；WHY: 确保网页与流媒体仍可使用原有选项。
        download_with_ytdlp
    # WHAT: 完成网络路线；HOW: 闭合内层判断；WHY: 现在 SOURCE 应指向完整下载文件。
    fi
# WHAT: 完成来源解析；HOW: 关闭本地与网络分流；WHY: 后续可以对该文件进行同一种媒体探测。
fi

# WHAT: 探测本次视频源文件；HOW: 在 ffprobe 中限制协议和解复用器并追加用户选择的查询字段；WHY: 只读取当前源，不让媒体探测访问外部地址。
probe_video() {
    # WHAT: 执行本地 ffprobe 查询；HOW: 用数组参数传入探测选项并在最后固定来源路径；WHY: 兼容含空格的文件名且没有 Shell 重解释。
    ffprobe -v error -protocol_whitelist file -format_whitelist "$VIDEO_FORMATS" "$@" "$SOURCE" 2>/dev/null
    # WHAT: 完成媒体探测函数；HOW: 闭合函数定义；WHY: 流格式、容器等信息使用相同的安全输入设置。
}

# WHAT: 读取源文件的第一条真实视频流；HOW: 用大写 V 忽略封面图并查询编码及像素格式；WHY: 音频文件中的封面图不能当作有效视频。
VIDEO_INFO=$(probe_video -select_streams V:0 -show_entries stream=codec_name,pix_fmt -of csv=p=0) || media_error 'Cannot read the source video stream.'
# WHAT: 确认文件确实有一条视频流；HOW: 要求 ffprobe 返回的视频记录非空；WHY: 文件扩展名或下载器退出码不足以证明存在视频。
[[ -n "$VIDEO_INFO" ]] || media_error 'No video stream found in the source file.'
# WHAT: 确认真实媒体封装；HOW: 查询容器名称和 MP4 系列的主品牌标签；WHY: ffprobe 对 MP4 和 MOV 共用解复用器，需要品牌进一步判断。
FORMAT_INFO=$(probe_video -show_entries format=format_name:format_tags=major_brand -of default=nw=1) || media_error 'Cannot read the source video container.'
# WHAT: 找到容器名称记录；HOW: 只读取第一行并去掉字段名；WHY: 后面的主品牌仅用于拆分 MOV 和 MP4 家族。
CONTAINER="${FORMAT_INFO%%$'\n'*}"
# WHAT: 去掉输出字段的前缀；HOW: 使用 Bash 参数展开移除 format_name=；WHY: 下面按解复用器报告的名称判断容器。
CONTAINER="${CONTAINER#format_name=}"
# WHAT: 按容器给来源选择扩展名；HOW: 使用默认格式名并对多个格式共用同一解复用器的情况细分；WHY: 保持原容器时需要能正确命名文件。
SOURCE_EXT="${CONTAINER%%,*}"
# WHAT: 选择需要转换成友好扩展名的容器报告；HOW: 匹配 ffprobe 输出的标准名称；WHY: 解复用器名称不一定等于常用扩展名。
case "$CONTAINER" in
    # WHAT: 判断是否属于 QuickTime 和 MP4 容器家族；HOW: 识别以 mov 开始的格式别名序列；WHY: MOV、MP4 和 3GP 等文件会由同一解复用器识别。
    mov,*)
        # WHAT: 提取 MP4 家族品牌；HOW: 同时从探测结果中找 TAG:major_brand 行；WHY: 缺少标签的老 MOV 和有 MP4 品牌的文件需要区分。
        BRAND=''
        # WHAT: 检查文件是否标有主品牌；HOW: 匹配换行后的品牌字段；WHY: 某些老式 MOV 没有该标签。
        if [[ "$FORMAT_INFO" == *$'\nTAG:major_brand='* ]]; then
            # WHAT: 保存主品牌值；HOW: 删除此前的容器字段和品牌前缀；WHY: 保留 QuickTime 品牌后的字面空格以便准确比较。
            BRAND="${FORMAT_INFO##*$'\nTAG:major_brand='}"
        # WHAT: 完成主品牌读取；HOW: 闭合 if；WHY: 无品牌时改用老 MOV 的文件后缀。
        fi
        # WHAT: 按主品牌确定容器后缀；HOW: 分别匹配 QuickTime、3GP、Motion JPEG 2000 与其他 MP4 品牌；WHY: 来源格式不会因默认输出名被错误标注。
        case "$BRAND" in
            # WHAT: 捕获原生 MOV 品牌；HOW: 匹配空品牌或固定四字符的 qt 标识；WHY: 这些文件交付时应使用 MOV 后缀。
            '' | 'qt  ')
                # WHAT: 标记 MOV 容器；HOW: 把来源后缀设成 mov；WHY: 默认 QuickTime 模式可按需重新封装为 MP4。
                SOURCE_EXT=mov
                # WHAT: 完成 MOV 品牌识别；HOW: 关闭当前分支；WHY: 不再按通用 MP4 解释该文件。
                ;;
            # WHAT: 捕获 3G2 品牌；HOW: 匹配前缀 3g2；WHY: 3G2 与普通 MP4 使用不同的对外文件后缀。
            3g2*)
                # WHAT: 标记真实的 3G2 容器；HOW: 给 SOURCE_EXT 设原容器的标准后缀；WHY: 保留原格式时可给出正确名称。
                SOURCE_EXT=3g2
                # WHAT: 完成 3G2 品牌识别；HOW: 关闭当前模式；WHY: 防止被更宽的 3GP 模式覆盖。
                ;;
            # WHAT: 捕获 3GP 品牌；HOW: 匹配剩余 3g 开头的格式品牌；WHY: 手机视频的封装依然应保持正确标注。
            3g*)
                # WHAT: 标记 3GP 容器；HOW: 把来源后缀设为 3gp；WHY: 不把 3GP 误写为 MP4 文件。
                SOURCE_EXT=3gp
                # WHAT: 完成 3GP 品牌识别；HOW: 结束当前分支；WHY: 其他 ISO 家族交给后续模式判断。
                ;;
            # WHAT: 捕获 Motion JPEG 2000 品牌；HOW: 根据 mjp2 字面标记匹配；WHY: 它是单独的可识别容器类型。
            mjp2)
                # WHAT: 标记真实的 MJ2 后缀；HOW: 将 SOURCE_EXT 设为 mj2；WHY: off 模式会保留容器命名。
                SOURCE_EXT=mj2
                # WHAT: 完成 MJ2 品牌判断；HOW: 关闭当前模式；WHY: 其余品牌可走常规 MP4 路径。
                ;;
            # WHAT: 处理其余 ISO 基础媒体品牌；HOW: 用兜底分支记录为 MP4 家族；WHY: 常规的 isom 等品牌属于 MP4 输出路径。
            *)
                # WHAT: 标记 MP4 容器；HOW: 设置来源扩展名为 mp4；WHY: 可以比较是否需要为默认 QuickTime 输出重新封装。
                SOURCE_EXT=mp4
                # WHAT: 完成 MP4 家族的内容判断；HOW: 关闭兜底分支；WHY: 每个已读品牌只对应一个选定后缀。
                ;;
                # WHAT: 完成 MOV 家族品牌分派；HOW: 闭合内层 case；WHY: 接下来只需处理非 MOV 的探测别名。
        esac
        # WHAT: 完成 MOV 家族分支；HOW: 关闭外层模式项；WHY: 此时来源后缀已确定。
        ;;
    # WHAT: 判断是否属于 Matroska 和 WebM 家族；HOW: 匹配 FFprobe 的共享格式名；WHY: 两种格式需要从容器头进一步区分。
    matroska,webm)
        # WHAT: 默认标记标准 Matroska；HOW: 先赋值常用的 mkv 后缀；WHY: WebM 有独立的 EBML 文档类型标记。
        SOURCE_EXT=mkv
        # WHAT: 检查 EBML 头是否声明 WebM；HOW: 在文件头 256 字节中查找文档类型的 ID、长度和文本；WHY: 不根据输入文件名猜测真实容器。
        if LC_ALL=C head -c 256 "$SOURCE" | LC_ALL=C grep -aFq $'\102\202\204webm'; then
            # WHAT: 标记确认的 WebM 容器；HOW: 改用 webm 作为来源后缀；WHY: off 模式的默认文件名要与原容器一致。
            SOURCE_EXT=webm
        # WHAT: 完成 WebM 类型判断；HOW: 闭合 if；WHY: 其他 Matroska 文件使用 mkv。
        fi
        # WHAT: 完成 Matroska 家族分支；HOW: 关闭当前模式；WHY: 无需从别的容器分支继续推断。
        ;;
    # WHAT: 识别 MPEG 传输流；HOW: 匹配 mpegts 解复用器名称；WHY: 常见的文件扩展名是 ts。
    mpegts)
        # WHAT: 标记传输流扩展名；HOW: 保存标准短后缀 ts；WHY: off 模式直接交付原始传输流。
        SOURCE_EXT=ts
        # WHAT: 完成传输流分支；HOW: 结束当前模式；WHY: 下一分支只用于节目流。
        ;;
    # WHAT: 识别 MPEG 节目流；HOW: 匹配 mpeg 解复用器名称；WHY: 节目流通常保存成 mpg 文件。
    mpeg)
        # WHAT: 标记节目流的常用后缀；HOW: 将 SOURCE_EXT 设为 mpg；WHY: 兼容时可使用原始文件命名。
        SOURCE_EXT=mpg
        # WHAT: 完成节目流分支；HOW: 结束当前模式；WHY: 其他容器用各自的标准名称。
        ;;
        # WHAT: 完成容器后缀识别；HOW: 闭合 case；WHY: 此时可利用来源容器检查输入及确定输出文件名。
esac
# WHAT: 核对按照 MP4 直链下载的容器；HOW: 在直链分支要求 ffprobe 识别为 MP4；WHY: 避免服务器把其他格式用 MP4 地址伪装交付。
if ((DIRECT_MP4)) && [[ "$SOURCE_EXT" != mp4 ]]; then
    # WHAT: 报告直链内容格式不匹配；HOW: 用固定错误消息结束；WHY: 网络地址中的敏感内容无需回显。
    media_error 'The HTTPS MP4 URL returned a different video container.'
# WHAT: 完成直链容器核对；HOW: 闭合 if；WHY: 本地或网页提取路线可处理其他常见格式。
fi

# WHAT: 确定默认的交付容器；HOW: QuickTime 开启时使用 MP4，关闭时沿用源容器；WHY: off 的默认文件名必须与保留的真实格式对应。
TARGET_EXT=mp4
# WHAT: 处理不转换请求；HOW: 对比 QuickTime 模式是否为 off；WHY: 此模式的结果必须复制原媒体内容。
if [[ "$QUICKTIME_MODE" == off ]]; then
    # WHAT: 保留实际源容器；HOW: 使用探测出的来源后缀作为默认后缀；WHY: WebM、MOV 等文件不会被改名成 MP4。
    TARGET_EXT="$SOURCE_EXT"
# WHAT: 完成目标容器默认值选择；HOW: 闭合 if；WHY: 下一步还要核对调用者指定的输出名称。
fi
# WHAT: 调整默认名称的扩展名；HOW: 只在调用者没给 --output 时替换词尾；WHY: 明确指定的路径应保持原样。
if ((DEFAULT_OUTPUT)); then
    # WHAT: 为默认文件附加实际目标后缀；HOW: 替换时间戳之后的 mp4 扩展名；WHY: 关闭转换时也能在桌面得到正确类型的文件。
    OUTPUT="${OUTPUT%.mp4}.$TARGET_EXT"
# WHAT: 完成缺省文件名处理；HOW: 闭合 if；WHY: 现在可以依据完整目标名检查扩展名。
fi
# WHAT: 获取目标文件名和后缀占位；HOW: 取出绝对路径的最后一段并初始化扩展名变量；WHY: 目录名中的点号不属于文件后缀。
OUTPUT_NAME="${OUTPUT##*/}" OUTPUT_EXT=''
# WHAT: 判断输出文件是否自带扩展名；HOW: 要求最后一段中有扩展名分隔符；WHY: 不带扩展名的明确名称可以按原样保存。
if [[ "$OUTPUT_NAME" == ?*.* ]]; then
    # WHAT: 读取不区分大小写的目标后缀；HOW: 提取最后点号后的文本并用 tr 转小写；WHY: 大写扩展名与小写扩展名表示相同格式。
    OUTPUT_EXT=$(printf '%s' "${OUTPUT_NAME##*.}" | LC_ALL=C tr '[:upper:]' '[:lower:]')
# WHAT: 完成扩展名判断；HOW: 闭合 if；WHY: 未带扩展名时留空供后续校验。
fi
# WHAT: 支持 QuickTime 模式下明确请求 MOV；HOW: 当模式开启且输出后缀为 mov 时使用 MOV 封装；WHY: QuickTime 原生容器仍作为可选输出。
if [[ "$QUICKTIME_MODE" == on && "$OUTPUT_EXT" == mov ]]; then
    # WHAT: 改用 MOV 目标容器；HOW: 将容器后缀设置成 mov；WHY: 明确的 MOV 路径需要真实的 MOV 文件。
    TARGET_EXT=mov
# WHAT: 完成显式 MOV 处理；HOW: 闭合 if；WHY: 后缀校验将以最终目标容器为准。
fi
# WHAT: 核对输出名是否对应真实容器；HOW: 检查同名后缀、无后缀或常见等价扩展名；WHY: 不把保留原格式的文件标成其他类型。
case "$TARGET_EXT:$OUTPUT_EXT" in
    # WHAT: 接受正确或等价的扩展名；HOW: 列出同后缀以及 M4V、MPEG、TS、OGG、ASF 的常见扩展名别称；WHY: 合法的容器允许多种惯用写法。
    "$TARGET_EXT:$TARGET_EXT" | "$TARGET_EXT:" | mp4:m4v | mpg:mpeg | mpg:vob | ts:mts | ts:m2ts | ogg:ogv | asf:wmv)
        # WHAT: 确认目标名合法；HOW: 直接结束该分支；WHY: 已确定输出容器，无需更改用户给定的路径。
        ;;
    # WHAT: 找出目标后缀与容器不匹配的情形；HOW: 捕获剩余的后缀组合；WHY: 文件扩展名应能正确告诉调用者其真实格式。
    *)
        # WHAT: 提示与容器匹配的名称；HOW: 在错误里给出适用的扩展名；WHY: 用户可在 off 模式下保留原视频且选用正确后缀。
        media_error "Output extension does not match the $TARGET_EXT container. Use .$TARGET_EXT."
        # WHAT: 完成后缀不匹配的分支；HOW: 结束该模式项；WHY: 无效后缀不会进入视频处理阶段。
        ;;
        # WHAT: 完成目标容器与后缀检查；HOW: 闭合 case；WHY: 结果可以据此决定复制或兼容处理。
esac

# WHAT: 确定哪些轨道需要 QuickTime 处理；HOW: 默认为复制所有轨道，再标记不兼容的音视频；WHY: 已兼容的视频和音频不应被重复有损编码。
VIDEO_OPTIONS=(-c:v copy) AUDIO_OPTIONS=(-c:a copy) NEEDS_PROCESSING=0
# WHAT: 判断用户是否开启 QuickTime 兼容；HOW: 仅在 on 模式检查需要转码的字段；WHY: off 模式将保持来源文件原字节。
if [[ "$QUICKTIME_MODE" == on ]]; then
    # WHAT: 核对视频是否为常见的八位 4:2:0 H.264；HOW: 比较 ffprobe 返回的编码和像素格式组合；WHY: 只在编码或采样格式不兼容时重编码视频。
    if [[ "$VIDEO_INFO" != h264,yuv420p && "$VIDEO_INFO" != h264,yuvj420p ]]; then
        # WHAT: 配置兼容的视频编码设置；HOW: 用 libx264 双线程、CRF 24 和 8 帧前瞻编码，必要时补齐奇数边长；WHY: 平衡清晰度与体积并限制高清转码内存。
        VIDEO_OPTIONS=(-c:v libx264 -threads:v 2 -preset medium -crf 24 -x264-params rc-lookahead=8 -pix_fmt yuv420p -vf 'pad=ceil(iw/2)*2:ceil(ih/2)*2')
        # WHAT: 记录需要处理视频流；HOW: 将兼容处理标志设为一；WHY: 已有容器即使正确也需要按新编码写出。
        NEEDS_PROCESSING=1
    # WHAT: 完成视频轨判断；HOW: 闭合内层 if；WHY: 可分别检查每条音频轨。
    fi
    # WHAT: 获取全部音轨的编码；HOW: 用 ffprobe 查询音频流 codec_name；WHY: QuickTime 输出应保留所有兼容轨并修正不兼容的轨。
    AUDIO_INFO=$(probe_video -select_streams a -show_entries stream=codec_name -of default=nw=1:nk=1) || media_error 'Cannot read source audio streams.'
    # WHAT: 初始化音频流编号；HOW: 令首条音轨索引为零；WHY: FFmpeg 按输出音轨的相同顺序应用每轨编码参数。
    audio_index=0
    # WHAT: 按视频源中的顺序检查音轨；HOW: 从探测结果逐行读取编解码器名称；WHY: 只改变不兼容轨的编码可保留其他音轨的质量。
    while IFS= read -r audio_codec; do
        # WHAT: 跳过没有音轨时的空记录；HOW: 当读取结果为空时直接下一轮；WHY: 无音轨的视频可以兼容播放。
        [[ -n "$audio_codec" ]] || continue
        # WHAT: 判断本音轨是否需要转换；HOW: 检查编解码器名称是否为 aac；WHY: AAC 可在 QuickTime 兼容容器里直接复制。
        if [[ "$audio_codec" != aac ]]; then
            # WHAT: 单独设置本音频轨的转码参数；HOW: 对其索引指定 AAC 和 192 kbps；WHY: 已是 AAC 的其他轨道不会被重编码。
            AUDIO_OPTIONS+=("-c:a:$audio_index" aac "-b:a:$audio_index" 192k)
            # WHAT: 记录音频需要处理；HOW: 标记本次必须调用 FFmpeg；WHY: 即使视频轨已兼容也要更新音频。
            NEEDS_PROCESSING=1
        # WHAT: 完成单轨的兼容性检查；HOW: 闭合 if；WHY: 已转码和直接复制的音轨都会保留。
        fi
        # WHAT: 前往下一条音轨；HOW: 将索引加一；WHY: 每个输出音轨的参数必须对准正确的序号。
        audio_index=$((audio_index + 1))
        # WHAT: 完成音轨扫描；HOW: 通过 here-string 向 while 提供多行探测结果；WHY: 编码选项必须保存在当前脚本而非管道子进程中。
    done <<<"$AUDIO_INFO"
    # WHAT: 判断是否需要重新封装；HOW: 比较探测到的源容器和选定的目标容器；WHY: 与目标不同的容器可通过复制轨道重新封装。
    if [[ "$SOURCE_EXT" != "$TARGET_EXT" ]]; then
        # WHAT: 标记需要写新容器；HOW: 将兼容处理标志设为一；WHY: 仅改扩展名不能完成容器转换。
        NEEDS_PROCESSING=1
    # WHAT: 完成容器兼容检查；HOW: 闭合 if；WHY: 后续会同时考虑编码和容器需求。
    fi
# WHAT: 完成兼容检测；HOW: 闭合外层 if；WHY: 可以根据统一标志选择复制或处理视频。
fi

# WHAT: 确定待发布文件的暂存路径；HOW: 在私有工作目录内使用真实容器后缀；WHY: 最终文件生成完整之前不占用目标名称。
RESULT="$MEDIA_WORK_DIR/result.$TARGET_EXT"
# WHAT: 判断是否有实际格式处理任务；HOW: 检查前面确定的兼容处理标志；WHY: 已兼容或者关闭兼容处理时可以保留文件原字节。
if ((NEEDS_PROCESSING)); then
    # WHAT: 确认格式处理器可用；HOW: 仅在此路线中查找 ffmpeg；WHY: 已兼容的本地文件只需要 ffprobe 探测后复制。
    media_require ffmpeg
    # WHAT: 重新封装并按需转换轨道；HOW: 限制视频解码线程为二，映射真实视频和音轨并启用 faststart；WHY: 限制高清解码缓冲并避免重编码兼容轨。
    ffmpeg -hide_banner -loglevel error -nostdin -xerror -n -protocol_whitelist file -format_whitelist "$VIDEO_FORMATS" -threads:v 2 -i "$SOURCE" -map 0:V:0 -map '0:a?' "${VIDEO_OPTIONS[@]}" "${AUDIO_OPTIONS[@]}" -movflags +faststart -f "$TARGET_EXT" "$RESULT"
# WHAT: 处理已经暂存的下载结果；HOW: 检查无需处理的源是否位于私有工作区；WHY: 同盘下载文件可直接发布，避免再占一份磁盘空间。
elif [[ "$SOURCE" == "$MEDIA_WORK_DIR"/* ]]; then
    # WHAT: 选用已下载的完整文件；HOW: 将其作为待发布结果；WHY: 保留原媒体字节，无需为同一下载文件复制。
    RESULT="$SOURCE"
# WHAT: 处理无需转换的本地输入；HOW: 进入未创建新产物且来源不在私有工作区的分支；WHY: 最终文件应独立于用户的输入文件。
else
    # WHAT: 把原始本地视频复制到私有目录；HOW: 用 cp 写一份独立文件；WHY: 输出和输入不会因共享同一个文件节点而相互影响。
    cp -- "$SOURCE" "$RESULT"
# WHAT: 完成视频文件准备；HOW: 闭合处理分支；WHY: RESULT 此时指向完整且有正确容器的文件。
fi
# WHAT: 发布视频结果；HOW: 用原子无覆盖方式链接准备好的文件；WHY: 并发或重试不会改变任何已有输出。
media_publish "$RESULT" "$OUTPUT"
# WHAT: 显示视频处理结果；HOW: 将最终绝对路径写到标准输出；WHY: 网页和终端调用者都可以定位该文件。
printf '[OK] Video saved: %s\n' "$OUTPUT"
