#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 由 env 从 PATH 查找 bash；WHY: 兼容 macOS 系统提供的 Bash 3.2。

# WHAT: 设置管道和文件权限；HOW: 启用 pipefail 并使用 umask 077；WHY: 处理失败应可见，上传文件只供当前用户读取。
set -o pipefail
# WHAT: 保护临时资料；HOW: 限制新文件的权限掩码；WHY: 上传文件可能含有个人照片。
umask 077
# WHAT: 定位媒体脚本；HOW: 按当前脚本位置解析真实目录；WHY: 从任意目录运行都能复用 Skill 脚本。
scripts=$(cd -P -- "$(dirname -- "$0")" && pwd -P) || exit 1

# WHAT: 定义错误报告；HOW: 接收一条提示并按运行方式选择输出；WHY: 浏览器与终端使用不同输出协议。
fail() {
    # WHAT: 判断请求形式；HOW: 检查 CGI 环境变量；WHY: 浏览器请求需要返回 HTTP 状态。
    if [[ -n ${GATEWAY_INTERFACE:-} ]]; then
        # WHAT: 返回浏览器错误；HOW: 用纯文本发送状态和错误内容；WHY: 来自文件名的文字不能作为 HTML 执行。
        printf 'Status: 400 Bad Request\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n%s\n' "$1"
    # WHAT: 处理终端错误；HOW: 进入普通命令行分支；WHY: 标准输出可能被调用者重定向。
    else
        # WHAT: 报告终端错误；HOW: 将提示写入标准错误；WHY: 输出流可继续用作处理结果。
        printf '%s\n' "$1" >&2
    # WHAT: 结束分支；HOW: 闭合条件；WHY: 随后统一终止失败操作。
    fi
    # WHAT: 停止当前任务；HOW: 用非零状态退出；WHY: 无效请求不应生成可下载文件。
    exit 1
    # WHAT: 完成错误函数；HOW: 闭合函数；WHY: 后续校验可以共用失败入口。
}

# WHAT: 提供终端调用；HOW: 在普通 Shell 中解析一个固定子命令；WHY: 用户可从命令行单独练习同一能力。
if [[ -z ${GATEWAY_INTERFACE:-} ]]; then
    # WHAT: 选择媒体工具；HOW: 将子命令映射到固定的脚本文件；WHY: 技能只允许列出的媒体操作。
    case "${1:-}" in
        # WHAT: 选择图片拼接；HOW: 匹配 collage；WHY: 参数仍由 compose-images 解释。
        collage) tool=compose-images.sh ;;
        # WHAT: 选择 PDF 转换；HOW: 匹配 pdf；WHY: 页序与纸张设置由同一个脚本处理。
        pdf) tool=images-to-a4-pdf.sh ;;
        # WHAT: 选择视频入口；HOW: 匹配 video；WHY: 终端可使用该工具的完整参数。
        video) tool=download-video.sh ;;
        # WHAT: 展示子命令帮助；HOW: 匹配空参数、-h 或 --help；WHY: 新用户可以先了解使用方式。
        '' | -h | --help)
            # WHAT: 打印终端示例；HOW: 将命令格式与例子分行输出；WHY: 明确选项应交给哪一个工具。
            printf '%s\n' '用法：web-media.sh <collage|pdf|video> [原脚本参数]' '示例：web-media.sh collage --mode v --output strip.png 1.png 2.png'
            # WHAT: 退出帮助模式；HOW: 返回成功；WHY: 打印说明无需打开文件。
            exit 0
            # WHAT: 结束帮助分支；HOW: 使用 case 终止符；WHY: 其他值转入失败处理。
            ;;
        # WHAT: 拒绝未注册工具；HOW: 使用默认分支；WHY: 用户不能指定任意命令。
        *) fail '未知媒体工具，请使用 --help。' ;;
            # WHAT: 完成工具选择；HOW: 关闭 case；WHY: 剩余参数可原样传给目标脚本。
    esac
    # WHAT: 移除子命令；HOW: 用 shift 去掉第一个位置参数；WHY: 目标脚本只收到自己的参数。
    shift
    # WHAT: 执行媒体脚本；HOW: 传递路径和带引号的参数数组；WHY: 保留文件名空格和真实退出状态。
    exec /bin/bash "$scripts/$tool" "$@"
# WHAT: 结束终端入口；HOW: 闭合模式检查；WHY: 只有网页请求继续解析 CGI 参数。
fi

# WHAT: 识别同源视频播放请求；HOW: 限定本机 GET、视频目标和会话内的随机编号；WHY: 原生播放器可直接按字节读取，避免整段视频先进入浏览器内存。
if [[ "$REQUEST_METHOD" == GET ]]; then
    # WHAT: 验证播放来源；HOW: 只接受同源视频元素发出的固定接口请求；WHY: 禁止跨站嵌入、外部导航和其他文件访问。
    [[ ${HTTP_HOST:-} == 127.0.0.1:47831 && ${HTTP_SEC_FETCH_SITE:-} == same-origin && ${HTTP_SEC_FETCH_DEST:-} == video && "$SCRIPT_NAME" == /api/media && -z ${PATH_INFO:-} ]] || fail '请从本机工具箱预览视频。'
    # WHAT: 读取成品编号；HOW: 匹配固定查询格式和完整 UUID；WHY: 浏览器不能提交任意文件路径。
    [[ ${QUERY_STRING:-} =~ ^video=([A-F0-9]{8}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{12})$ ]] || fail '视频编号无效。'
    # WHAT: 确定播放目录；HOW: 只使用已校验的结果编号；WHY: 每次工具箱运行有独立缓存。
    id=${BASH_REMATCH[1]}
    # WHAT: 定位视频目录；HOW: 在运行目录内拼接固定前缀和编号；WHY: 每个视频使用独立的播放授权。
    result="$HG_RUNTIME/result-$id"
    # WHAT: 校验预览授权；HOW: 检查会话内的预览令牌与浏览器的专用 Cookie；WHY: 原生视频请求不能设置自定义会话头。
    [[ -d "$result" && ! -L "$result" && -f "$result/preview-key" && ! -L "$result/preview-key" ]] || fail '请重新打开视频预览。'
    # WHAT: 读取授权值；HOW: 从已认证的预览请求生成的文件读取随机令牌；WHY: 会话凭据无需放入 URL。
    key=$(cat "$result/preview-key") || fail '视频预览授权已失效。'
    # WHAT: 核对播放凭据；HOW: 比对完整 Cookie 项和令牌格式；WHY: 防止用其他结果的授权访问视频。
    [[ "$key" =~ ^[A-F0-9-]{36}$ && "; ${HTTP_COOKIE:-};" == *"; HGPreview_$id=$key;"* ]] || fail '请重新打开视频预览。'
    # WHAT: 定位视频；HOW: 只读取缓存内的普通 MP4 文件；WHY: 已清理的文件和符号链接不能播放。
    pending="$result/video.mp4"
    # WHAT: 校验文件；HOW: 确认视频存在且非空；WHY: 防止向播放器返回空文件。
    [[ -f "$pending" && -s "$pending" && ! -L "$pending" ]] || fail '视频已清理。'
    # WHAT: 获取总长度；HOW: 使用 stat 读取实际字节数；WHY: 浏览器需要知道可读范围。
    length=$(/usr/bin/stat -f %z "$pending") || fail '无法读取视频大小。'
    # WHAT: 设置默认播放区间；HOW: 从首字节到最后一个字节；WHY: 普通请求仍可读取完整视频。
    start=0 end=$((length - 1))
    # WHAT: 处理播放器的区间请求；HOW: 解析单个字节范围；WHY: CGI 需要明确返回 206 才能支持跳转播放。
    if [[ -n ${HTTP_RANGE:-} ]]; then
        # WHAT: 校验范围写法；HOW: 只接受有界的十进制位置和可选结束位置；WHY: 防止算术表达式或超长整数进入计算。
        [[ "$HTTP_RANGE" =~ ^bytes=([0-9]{1,12})-([0-9]{0,12})$ ]] || fail '视频播放范围无效。'
        # WHAT: 读取区间起点；HOW: 指定十进制解析防止前导零按八进制处理；WHY: 字节偏移量应与浏览器请求一致。
        start=$((10#${BASH_REMATCH[1]}))
        # WHAT: 读取可选终点；HOW: 缺省时使用文件末尾；WHY: 播放器通常仅指定起点。
        [[ -z ${BASH_REMATCH[2]} ]] || end=$((10#${BASH_REMATCH[2]}))
        # WHAT: 限制区间终点；HOW: 将超出文件长度的范围截断到最后一字节；WHY: 响应长度必须与实际可读内容一致。
        ((end < length)) || end=$((length - 1))
        # WHAT: 拒绝不可满足的范围；HOW: 检查起点是否超过终点；WHY: 避免空区间或负数长度。
        if ((start > end)); then
            # WHAT: 告知范围错误；HOW: 返回 416 和完整大小；WHY: 浏览器能据此修正请求。
            printf 'Status: 416 Range Not Satisfiable\r\nContent-Range: bytes */%s\r\n\r\n' "$length"
            # WHAT: 结束无效请求；HOW: 正常退出；WHY: 无需读取媒体数据。
            exit 0
        # WHAT: 完成范围校验；HOW: 闭合条件；WHY: 有效请求继续构造响应。
        fi
        # WHAT: 标记部分内容；HOW: 返回 206 和实际起止字节；WHY: 浏览器据此定位播放进度。
        printf 'Status: 206 Partial Content\r\nContent-Range: bytes %s-%s/%s\r\n' "$start" "$end" "$length"
    # WHAT: 完成范围解析；HOW: 闭合条件；WHY: 所有有效请求共用流式输出。
    fi
    # WHAT: 计算返回长度；HOW: 按闭区间计算字节数；WHY: 结束字节也应包含在内。
    bytes=$((end - start + 1))
    # WHAT: 返回预览流；HOW: 提供 MP4 类型、字节范围能力和实际长度；WHY: 播放器可按需缓冲并跳转。
    printf 'Content-Type: video/mp4\r\nAccept-Ranges: bytes\r\nContent-Length: %s\r\n\r\n' "$bytes"
    # WHAT: 处理正常断管；HOW: 以 head 的输出状态为准；WHY: 读取指定字节后上游可能收到 SIGPIPE。
    set +o pipefail
    # WHAT: 输出指定区间；HOW: 用 tail 定位起点并由 head 限制长度；WHY: 避免将完整视频读入内存。
    tail -c "+$((start + 1))" "$pending" | head -c "$bytes"
    # WHAT: 结束播放请求；HOW: 返回读取状态；WHY: 播放无需进入上传处理流程。
    exit $?
# WHAT: 结束播放分支；HOW: 闭合条件；WHY: 其他请求继续使用原有会话校验。
fi
# WHAT: 校验浏览器请求；HOW: 比对主机、Origin、方法和会话；WHY: 阻止外部网站发起本机媒体处理。
[[ ${HTTP_HOST:-} == 127.0.0.1:47831 && ${HTTP_ORIGIN:-} == http://127.0.0.1:47831 && ${HTTP_X_HG_SESSION:-} == "$HG_SESSION" && "$REQUEST_METHOD" == POST && "$SCRIPT_NAME" == /api/media && -z ${PATH_INFO:-} ]] || fail '请从本机工具箱打开媒体页面。'
# WHAT: 限制上传请求；HOW: 要求二进制类型且请求体最多 100 MiB；WHY: 上传内容无需被解释成表单或命令。
[[ ${CONTENT_TYPE:-} == application/octet-stream && ${CONTENT_LENGTH:-} =~ ^[1-9][0-9]{0,8}$ && $CONTENT_LENGTH -le 104857600 ]] || fail '请求无效或文件超过 100 MB。'
# WHAT: 设置工具搜索路径；HOW: 从启动器取得固定目录；WHY: CGI 也能找到 FFmpeg 和系统自带命令。
export PATH="$HG_PATH"
# WHAT: 创建本次工作区；HOW: 用 mktemp 获取私有子目录；WHY: 输入、输出和报告不会与其他任务重名。
work=$(mktemp -d "$HG_RUNTIME/media.XXXXXXXX") || fail '无法创建临时目录。'
# WHAT: 回收上传和结果；HOW: 在脚本退出时删除本次目录；WHY: 复用工具时不会遗留用户文件。
trap 'rm -rf -- "$work"' EXIT
# WHAT: 限制脚本的临时文件位置；HOW: 将 TMPDIR 指向本次工作区；WHY: 子命令产生的文件也随任务清理。
export TMPDIR="$work"
# WHAT: 保存原始正文；HOW: 将标准输入复制到文件；WHY: 后续按字节偏移提取每个文件。
cat >"$work/upload" || fail '无法读取上传内容。'
# WHAT: 校验传输完整性；HOW: 用 stat 核对实际大小与 Content-Length；WHY: 请求中断时不能处理不完整文件。
[[ $(/usr/bin/stat -f %z "$work/upload") == "$CONTENT_LENGTH" ]] || fail '上传未完成。'
# WHAT: 读取元数据；HOW: 在 C 环境中用 read 取首行的最多 8192 字节；WHY: 计算文件偏移时需以字节为单位。
LC_ALL=C IFS= read -r -n 8192 metadata <"$work/upload" || fail '缺少上传参数。'
# WHAT: 计算首个文件位置；HOW: 统计元数据字节并加上换行及一基偏移；WHY: tail -c +N 从第 N 个字节开始读取。
offset=$(LC_ALL=C printf '%s' "$metadata" | wc -c | tr -d ' ') || fail '上传参数无效。'
# WHAT: 跨过正文首行；HOW: 在元数据大小基础上加二；WHY: 一个字节为换行，一个是 tail 的起始编号。
offset=$((offset + 2))
# WHAT: 保存参数对象；HOW: 把首行写入独立文件；WHY: plutil 不需要读取其余二进制数据。
printf '%s' "$metadata" >"$work/options" || fail '无法保存上传参数。'
# WHAT: 读取上传参数；HOW: 用 plutil 按指定类型提取 JSON 字段；WHY: 参数和文件内容不能参与 Shell 展开。
field() {
    # WHAT: 输出字段值；HOW: 用 raw 提取指定名称及类型；WHY: 间接传入布尔、数组或对象会失败。
    /usr/bin/plutil -extract "$1" raw -expect "${2:-string}" -o - "$work/options" 2>/dev/null
    # WHAT: 完成字段函数；HOW: 闭合函数体；WHY: 媒体选项可以使用同一解析方式。
}
# WHAT: 读取处理类别；HOW: 从元数据取 type；WHY: 仅图片拼接、PDF 和视频可进入下一步。
type=$(field type) || fail '缺少媒体类型。'
# WHAT: 读取文件总数；HOW: 提取 files 数组长度；WHY: 通过显式数量确定需要提取的文件。
count=$(field files array) || fail '缺少文件列表。'
# WHAT: 识别成品；HOW: 按固定文件名查找本次处理的输出；WHY: 浏览器不能选择服务器上的任意文件。
read_result() {
    # WHAT: 枚举允许的文件名；HOW: 只遍历四种已知输出；WHY: 缩略图和其他工作文件不能作为成品返回。
    for output in collage.png collage.jpg images-a4.pdf video.mp4; do
        # WHAT: 验证文件类型；HOW: 跳过空文件和符号链接；WHY: 只有完成的普通文件能被预览或保存。
        [[ -s "$1/$output" && -f "$1/$output" && ! -L "$1/$output" ]] || continue
        # WHAT: 设置成品路径；HOW: 使用已校验的目录和固定文件名；WHY: 实际文件路径由服务端维护。
        pending="$1/$output"
        # WHAT: 返回有效成品；HOW: 找到首个匹配文件即结束；WHY: 每个结果目录只包含一个成品。
        return 0
        # WHAT: 结束查找；HOW: 闭合循环；WHY: 缺失结果由调用方处理。
    done
    # WHAT: 标记结果缺失；HOW: 返回非零状态；WHY: 已删除的结果不能继续操作。
    return 1
    # WHAT: 完成成品检查；HOW: 闭合函数；WHY: 列表和单项操作共用校验。
}

# WHAT: 返回缓存条目；HOW: 从固定名称和系统文件属性构造 JSON；WHY: 文件名与编号均由工具箱生成，无需回显用户输入。
result_info() {
    # WHAT: 读取大小和时间；HOW: 用 stat 获取字节数与 Unix 时间；WHY: 刷新页面后也能恢复文件信息。
    local details
    # WHAT: 获取文件属性；HOW: 用固定格式返回两个数字；WHY: 列表按实际文件排序并展示磁盘占用。
    details=$(/usr/bin/stat -f '"size":%z,"created":%m' "$pending") || return 1
    # WHAT: 识别视频成品；HOW: 按固定文件名选择 MP4；WHY: 图片和 PDF 不需要视频流信息。
    if [[ "$output" == video.mp4 ]]; then
        # WHAT: 读取实际分辨率；HOW: 用 ffprobe 读取首条真实视频流的宽高；WHY: 网页标称画质可能与实际可用的视频流不同。
        local resolution
        # WHAT: 探测本机文件；HOW: 只允许本地 MP4 并以 x 分隔宽高；WHY: 旧缓存也能显示真实尺寸。
        resolution=$(ffprobe -v error -protocol_whitelist file -format_whitelist mov -select_streams V:0 -show_entries stream=width,height -of csv=p=0:s=x "$pending" 2>/dev/null)
        # WHAT: 附加画面尺寸；HOW: 仅接受数字宽高；WHY: 避免异常元数据破坏列表 JSON。
        [[ ! "$resolution" =~ ^[0-9]+x[0-9]+$ ]] || details+=",\"resolution\":\"$resolution\""
    # WHAT: 结束视频探测；HOW: 闭合条件；WHY: 其他类型沿用现有属性。
    fi
    # WHAT: 输出一条记录；HOW: 写入编号、名称及属性；WHY: 页面使用编号进行后续操作。
    printf '{"id":"%s","name":"%s",%s}' "$id" "$output" "$details"
    # WHAT: 完成条目输出；HOW: 闭合函数；WHY: 列表和生成结果使用同一结构。
}

# WHAT: 处理缓存请求；HOW: 限定操作类型并检查空文件列表及正文边界；WHY: 缓存操作无需重新上传媒体。
if [[ "$type" =~ ^(list|preview|stream|thumbnail|save|clear)$ ]]; then
    # WHAT: 验证请求体；HOW: 要求仅包含元数据；WHY: 拒绝附加的未声明数据。
    ((count == 0 && offset == CONTENT_LENGTH + 1)) || fail '缓存请求无效。'
    # WHAT: 查询本次会话的全部结果；HOW: 只枚举运行目录内的成品目录；WHY: 其他会话和清理计划不可见。
    if [[ "$type" == list ]]; then
        # WHAT: 开始列表响应；HOW: 输出 JSON 数组头；WHY: 空目录也能返回有效列表。
        printf 'Content-Type: application/json\r\n\r\n['
        # WHAT: 初始化分隔符；HOW: 首条记录前留空；WHY: 避免多余逗号。
        separator=''
        # WHAT: 遍历已发布的结果；HOW: 使用固定目录前缀和编号长度；WHY: 请求工作区与缓存目录分开。
        for result in "$HG_RUNTIME"/result-????????-????-????-????-????????????; do
            # WHAT: 排除非法目录；HOW: 要求目录存在且不是符号链接；WHY: 避免越出本次运行目录。
            [[ -d "$result" && ! -L "$result" ]] || continue
            # WHAT: 提取编号；HOW: 去掉目录前缀；WHY: 页面只使用编号访问缓存。
            id=${result##*/result-}
            # WHAT: 验证编号；HOW: 检查 UUID 格式和对应成品；WHY: 只返回工具箱生成的完整记录。
            [[ "$id" =~ ^[A-F0-9]{8}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{12}$ ]] || continue
            # WHAT: 检查成品文件；HOW: 只读取有效目录中的固定文件名；WHY: 避免列出缺失或未完成的记录。
            read_result "$result" || continue
            # WHAT: 读取记录；HOW: 先准备完整条目再输出；WHY: 文件失效时仍能返回有效 JSON。
            entry=$(result_info) || continue
            # WHAT: 添加记录；HOW: 写入分隔符和条目；WHY: 保持数组格式正确。
            printf '%s%s' "$separator" "$entry"
            # WHAT: 更新分隔符；HOW: 后续条目以逗号分隔；WHY: 首条和后续条目共用输出逻辑。
            separator=,
            # WHAT: 结束枚举；HOW: 闭合循环；WHY: 完成当前会话列表。
        done
        # WHAT: 结束列表；HOW: 写入数组结尾；WHY: 浏览器可直接解析结果。
        printf ']'
        # WHAT: 完成列表请求；HOW: 正常退出；WHY: 无需进入文件处理分支。
        exit 0
    # WHAT: 完成列表处理；HOW: 闭合条件；WHY: 单项操作继续验证编号。
    fi
    # WHAT: 读取结果编号；HOW: 从已验证的请求头部提取字符串；WHY: 只允许选择本次工具箱运行期间生成的结果。
    id=$(field id) || fail '缺少缓存编号。'
    # WHAT: 限制编号格式；HOW: 按系统生成的 UUID 格式校验；WHY: 禁止路径分隔符及目录跳转。
    [[ "$id" =~ ^[A-F0-9]{8}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{12}$ ]] || fail '缓存编号无效。'
    # WHAT: 定位缓存目录；HOW: 用已验证的编号拼接固定前缀；WHY: 所有操作都局限于本次会话。
    result="$HG_RUNTIME/result-$id"
    # WHAT: 检查结果；HOW: 验证目录和成品；WHY: 拒绝已清理的记录及符号链接。
    [[ -d "$result" && ! -L "$result" ]] || fail '缓存已清理，请刷新列表。'
    # WHAT: 校验成品；HOW: 只在已验证的目录中查找文件；WHY: 后续操作需要明确的成品路径。
    read_result "$result" || fail '缓存已清理，请刷新列表。'
    # WHAT: 清理指定结果；HOW: 只删除当前编号对应的私有目录；WHY: 成品和缩略图一起释放，桌面副本独立保留。
    if [[ "$type" == clear ]]; then
        # WHAT: 删除文件；HOW: 递归删除已校验的独立目录；WHY: 清理后不留对应缩略图或成品。
        rm -rf -- "$result" || fail '清理失败，请重试。'
        # WHAT: 确认清理成功；HOW: 返回空响应；WHY: 页面可移除对应行。
        printf 'Status: 204 No Content\r\n\r\n'
        # WHAT: 结束清理；HOW: 立即退出；WHY: 已删除的条目不再用于其他操作。
        exit 0
    # WHAT: 完成清理分支；HOW: 闭合条件；WHY: 其他操作继续使用成品。
    fi
    # WHAT: 授权浏览器播放视频；HOW: 在已认证的 POST 中生成独立令牌并设置专用 Cookie；WHY: 播放器可在不暴露会话凭据的情况下读取视频。
    if [[ "$type" == stream ]]; then
        # WHAT: 限制授权范围；HOW: 只允许已验证的 MP4；WHY: 图片和 PDF 继续使用普通预览。
        [[ "$output" == video.mp4 ]] || fail '仅支持视频播放。'
        # WHAT: 创建预览令牌；HOW: 首次播放时用 uuidgen 生成独立编号；WHY: 多个标签页预览同一视频时保持已有授权有效。
        if [[ ! -e "$result/preview-key" ]]; then
            # WHAT: 记录播放权限；HOW: 在受保护的缓存目录内独占创建令牌文件；WHY: 清理缓存时同步移除权限。
            (
                # WHAT: 禁止覆盖令牌；HOW: 仅在子进程中设置 noclobber；WHY: 并发预览不能改写已有授权。
                set -C
                # WHAT: 写入令牌；HOW: 通过系统 uuidgen 输出随机值；WHY: 文件编号本身不能用于访问视频。
                /usr/bin/uuidgen >"$result/preview-key"
                # WHAT: 检查授权结果；HOW: 以子进程退出码判断创建是否成功；WHY: 失败时不能返回可用的播放地址。
            ) || fail '无法授权视频预览。'
        # WHAT: 完成令牌创建；HOW: 闭合条件；WHY: 再次打开时使用原令牌。
        fi
        # WHAT: 读取播放凭据；HOW: 排除符号链接并校验 UUID；WHY: 响应头只能包含预期的安全字符。
        [[ -f "$result/preview-key" && ! -L "$result/preview-key" ]] || fail '无法授权视频预览。'
        # WHAT: 获取令牌；HOW: 读取该视频的授权文件；WHY: 不向前端暴露工具箱会话标识。
        key=$(cat "$result/preview-key") || fail '无法读取播放凭据。'
        # WHAT: 验证令牌内容；HOW: 只允许大写十六进制字符与连字符；WHY: 确保写入响应头的值格式安全。
        [[ "$key" =~ ^[A-F0-9-]{36}$ ]] || fail '播放凭据无效。'
        # WHAT: 发送播放凭据；HOW: 设置仅限媒体接口的独立 HttpOnly 同站 Cookie；WHY: 不同视频可同时播放，凭据不进入页面脚本和 URL。
        printf 'Status: 204 No Content\r\nSet-Cookie: HGPreview_%s=%s; Path=/api/media; HttpOnly; SameSite=Strict\r\n\r\n' "$id" "$key"
        # WHAT: 完成播放授权；HOW: 返回空响应；WHY: 实际数据由浏览器按需请求。
        exit 0
    # WHAT: 结束授权分支；HOW: 闭合条件；WHY: 普通预览继续使用现有流程。
    fi
    # WHAT: 提供预览数据；HOW: 以固定类型返回成品或缩略图；WHY: 预览只在用户点击时读取完整文件。
    if [[ "$type" == preview || "$type" == thumbnail ]]; then
        # WHAT: 选择媒体类型；HOW: 按已校验的文件名确定 MIME；WHY: 浏览器可按实际格式预览。
        case "$output" in
            # WHAT: 识别 PNG；HOW: 匹配拼图名称；WHY: 保留透明通道。
            collage.png) mime=image/png ;;
            # WHAT: 识别 JPEG；HOW: 匹配拼图名称；WHY: 使用通用 JPEG 类型。
            collage.jpg) mime=image/jpeg ;;
            # WHAT: 识别 PDF；HOW: 匹配 A4 文件名；WHY: 浏览器可打开文档预览。
            images-a4.pdf) mime=application/pdf ;;
            # WHAT: 识别视频；HOW: 匹配 MP4 文件名；WHY: 视频播放器需要正确类型。
            video.mp4) mime=video/mp4 ;;
                # WHAT: 完成类型识别；HOW: 闭合匹配；WHY: 缩略图可覆盖默认类型。
        esac
        # WHAT: 切换到缩略图；HOW: 按请求类型读取固定的 JPEG 文件；WHY: 列表无需加载原始视频或整份 PDF。
        if [[ "$type" == thumbnail ]]; then
            # WHAT: 选择缩略图；HOW: 使用缓存目录中的固定名称；WHY: 不接受外部文件名。
            pending="$result/thumb.jpg" mime=image/jpeg
            # WHAT: 检查缩略图；HOW: 仅接受非空普通文件；WHY: 防止读取符号链接或损坏的预览。
            [[ -s "$pending" && -f "$pending" && ! -L "$pending" ]] || fail '缩略图不可用。'
        # WHAT: 结束缩略图选择；HOW: 闭合条件；WHY: 两类文件使用同一响应流程。
        fi
        # WHAT: 输出预览头；HOW: 返回已识别的媒体类型；WHY: 页面可以直接创建预览对象。
        printf 'Content-Type: %s\r\n\r\n' "$mime"
        # WHAT: 发送预览；HOW: 逐字节输出文件；WHY: 避免在 Shell 变量中缓存二进制数据。
        cat "$pending"
        # WHAT: 结束预览请求；HOW: 保留读取状态退出；WHY: 浏览器请求不触发保存操作。
        exit $?
    # WHAT: 完成预览分支；HOW: 闭合条件；WHY: 余下操作为保存到桌面。
    fi
    # WHAT: 确认桌面可用；HOW: 检查启动器提供的用户目录与桌面；WHY: 仅向当前用户的桌面写入。
    [[ "$HG_USER_HOME" == /* && -d "$HG_USER_HOME/Desktop" ]] || fail '找不到桌面目录。'
    # WHAT: 获取生成时间；HOW: 读取成品修改时间；WHY: 多个结果同时保存时也能区分文件。
    created=$(/usr/bin/stat -f '%Sm' -t '%Y%m%d-%H%M%S' "$pending") || fail '缓存已清理，请刷新列表。'
    # WHAT: 固定保存目标；HOW: 使用生成时间和编号前缀；WHY: 同一结果的并发请求使用同一个无覆盖目标。
    filename="${output%.*}-$created-${id:0:8}.${output##*.}"
    # WHAT: 确定桌面文件位置；HOW: 使用登录用户的桌面和生成的文件名；WHY: 避免请求指定输出路径。
    destination="$HG_USER_HOME/Desktop/$filename"
    # WHAT: 检查目标占用；HOW: 排除已有文件、目录和悬空链接；WHY: 同名内容不能被覆盖或当作目录使用。
    [[ ! -e "$destination" && ! -L "$destination" ]] || fail '桌面已有同名文件，请先更名后重试。'
    # WHAT: 准备桌面副本；HOW: 在本次请求的工作区复制成品；WHY: 所有暂存文件留在项目目录内，原缓存可继续预览。
    staged="$work/$filename"
    # WHAT: 写入副本；HOW: 复制已完成的文件；WHY: 磁盘空间不足时可保留原有结果并重试。
    cp "$pending" "$staged" || fail '复制文件失败，请检查可用空间后重试。'
    # WHAT: 发布完整副本；HOW: 使用 mv -n 并核对源文件已移走；WHY: 保留同名文件，避免桌面硬链接限制。
    mv -n -h "$staged" "$destination" && [[ ! -e "$staged" && -s "$destination" ]] || fail '保存到桌面失败，请检查权限或同名文件后重试。'
    # WHAT: 返回保存结果；HOW: 以纯文本发送实际文件名；WHY: 页面可以显示用户在桌面上查找的名称。
    printf 'Content-Type: text/plain; charset=utf-8\r\n\r\n%s' "$filename"
    # WHAT: 结束保存请求；HOW: 正常退出并触发临时目录清理；WHY: 无需再次执行视频处理流程。
    exit 0
# WHAT: 完成保存分支；HOW: 闭合条件；WHY: 其余操作继续使用原有文件校验。
fi
# WHAT: 核对操作与文件数量；HOW: 用类目选项分别检查输入；WHY: 拼接至少两张图，PDF 至少一张图，视频最多一个文件。
case "$type" in
    # WHAT: 限制拼接数量；HOW: 比较二至二十四张；WHY: 控制多路解码内存和处理时间。
    collage) ((count >= 2 && count <= 24)) || fail '拼接需要 2 至 24 张图片。' ;;
    # WHAT: 限制 PDF 数量；HOW: 比较一至二十四张；WHY: 每张图片对应一个页面。
    pdf) ((count >= 1 && count <= 24)) || fail 'PDF 需要 1 至 24 张图片。' ;;
    # WHAT: 检查视频文件数；HOW: 允许零个或一个上传；WHY: 零个时可使用公开 MP4 直链或 B 站视频页。
    video) ((count <= 1)) || fail '每次只能处理一个视频。' ;;
    # WHAT: 拒绝未知处理；HOW: 使用默认分支；WHY: 不能由客户端选择其他可执行文件。
    *) fail '未知媒体操作。' ;;
        # WHAT: 完成初步验证；HOW: 闭合 case；WHY: 现在可以按文件描述提取字节。
esac
# WHAT: 准备文件参数；HOW: 初始化 Bash 数组；WHY: 文件须按网页顺序传给拼接器和 PDF 脚本。
inputs=()
# WHAT: 逐个提取上传文件；HOW: 根据元数据中的大小和扩展名切割正文；WHY: 原始文件名不需要参与临时路径生成。
for ((i = 0; i < count; i++)); do
    # WHAT: 读取文件大小；HOW: 提取整数并检查数值；WHY: 不能从外部传递表达式到 Bash 算术。
    size=$(field "files.$i.size" integer) || fail '文件大小无效。'
    # WHAT: 校验文件边界；HOW: 限制文件大小且不能超出请求体；WHY: 防止解析错误时混入下一份文件。
    [[ "$size" =~ ^[1-9][0-9]{0,8}$ && $((offset + size - 1)) -le $CONTENT_LENGTH ]] || fail '文件边界无效。'
    # WHAT: 获取文件扩展名；HOW: 从对应描述项读取后缀；WHY: 文件类型必须与处理方式一致。
    ext=$(field "files.$i.ext") || fail '缺少扩展名。'
    # WHAT: 验证格式白名单；HOW: 以工具类别和扩展名组合匹配；WHY: 拒绝任意路径片段与不支持的媒体格式。
    case "$type:$ext" in
        # WHAT: 允许标准图片；HOW: 匹配拼接或 PDF 及常见扩展名；WHY: 这些格式可由 FFmpeg 解码。
        collage:png | collage:jpg | collage:jpeg | collage:webp | collage:bmp | collage:tif | collage:tiff | pdf:png | pdf:jpg | pdf:jpeg | pdf:webp | pdf:bmp | pdf:tif | pdf:tiff) ;;
        # WHAT: 允许 MP4 视频；HOW: 将视频上传后缀限制为 mp4；WHY: 后续强制按 MP4 容器读取。
        video:mp4) ;;
        # WHAT: 接收可选的 B 站登录文件；HOW: 只接收小型 TXT 文件并在视频分支校验站点；WHY: 登录数据只能用于用户主动选择的 B 站下载。
        video:txt) ((size <= 1048576)) || fail 'B 站登录文件不能超过 1 MB。' ;;
        # WHAT: 拒绝不支持的格式；HOW: 在默认分支返回提示；WHY: 扩展名也用来构造临时文件路径。
        *) fail '不支持此文件格式。' ;;
            # WHAT: 完成扩展名验证；HOW: 关闭分支；WHY: 后续可安全使用规范化后缀。
    esac
    # WHAT: 生成临时文件名；HOW: 用序号和受限后缀组成路径；WHY: 保证 PDF 自然排序等于网页顺序。
    file="$work/$((i + 1)).$ext"
    # WHAT: 切出原始字节；HOW: tail 跳到偏移，head 截取指定长度；WHY: head 提前读完后，tail 的正常断管不能当作失败。
    (
        # WHAT: 允许正常断管；HOW: 仅在子进程关闭 pipefail；WHY: head 读够字节后 tail 可能收到 SIGPIPE。
        set +o pipefail
        # WHAT: 复制指定文件范围；HOW: 用 tail 定位首字节并让 head 限制长度；WHY: 保存过程不读取其他文件的内容。
        tail -c "+$offset" "$work/upload" | head -c "$size" >"$file"
        # WHAT: 结束切割子进程；HOW: 保留 head 的退出状态；WHY: 写入失败必须中止上传。
    ) || fail '无法拆分上传文件。'
    # WHAT: 复核切割结果；HOW: 比较新文件与预期大小；WHY: 读取错误或不完整文件不能交给 FFmpeg。
    [[ $(/usr/bin/stat -f %z "$file") == "$size" ]] || fail '上传文件不完整。'
    # WHAT: 记录文件位置；HOW: 把路径追加到参数数组；WHY: 按用户调整后的顺序交给工具。
    inputs+=("$file")
    # WHAT: 移动到下一文件；HOW: 将偏移加上本文件长度；WHY: 二进制正文没有额外的分隔字符。
    offset=$((offset + size))
    # WHAT: 完成文件循环；HOW: 闭合循环；WHY: 全部上传资料已转换为独立路径。
done
# WHAT: 验证文件区域末尾；HOW: 将最终一基偏移与请求长度比较；WHY: 防止清单漏计文件或额外数据。
((offset == CONTENT_LENGTH + 1)) || fail '上传内容与文件列表不符。'
# WHAT: 释放上传副本；HOW: 只删除本次请求的原始正文文件；WHY: 已切出的文件将作为后续输入。
rm -- "$work/upload"

# WHAT: 检查本地图像元数据；HOW: 查询 FFmpeg 识别的编码和尺寸；WHY: 扩展名相同也可能包含错误格式或过大的画布。
probe_image() {
    # WHAT: 读取图像属性；HOW: ffprobe 只允许本地文件协议和支持的图像解复用器；WHY: 上传数据不能让探测器联网或读取播放列表。
    ffprobe -v error -protocol_whitelist file -format_whitelist png_pipe,jpeg_pipe,webp_pipe,bmp_pipe,tiff_pipe -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$1"
    # WHAT: 完成探测函数；HOW: 关闭函数；WHY: 输入文件和拼接结果可以共用验证。
}
# WHAT: 处理图片限制；HOW: 仅对拼接和 PDF 逐图探测；WHY: 视频使用独立的 MP4 验证。
if [[ "$type" != video ]]; then
    # WHAT: 初始化尺寸统计；HOW: 将累计像素和最大宽高置零；WHY: 用于约束解码和输出尺寸。
    pixels=0 max_w=0 max_h=0
    # WHAT: 枚举图片；HOW: 逐个处理已有临时文件；WHY: 先校验所有输入再调用合成工具。
    for file in "${inputs[@]}"; do
        # WHAT: 探测输入；HOW: 调用本地图片探测并捕获错误；WHY: 用户应看到哪一步无法解码。
        info=$(probe_image "$file" 2>&1) || fail "无法读取图片。$info"
        # WHAT: 拆分图像属性；HOW: 按逗号读取编码、宽和高；WHY: 使用固定 CSV 格式即可避免解析终端说明。
        IFS=, read -r codec width height <<<"$info"
        # WHAT: 检查内容与扩展名；HOW: 将编码和后缀组成匹配项；WHY: 拒绝伪装成图片的其他文件。
        case "$codec:${file##*.}" in
            # WHAT: 接受正确图像类型；HOW: 匹配 FFmpeg 编码名和常见后缀；WHY: 不同扩展名可以对应同一编码。
            png:png | mjpeg:jpg | mjpeg:jpeg | webp:webp | bmp:bmp | tiff:tif | tiff:tiff) ;;
            # WHAT: 拒绝内容不符；HOW: 返回错误说明；WHY: 不能仅凭文件名决定如何解码。
            *) fail '图片内容与扩展名不匹配。' ;;
                # WHAT: 完成类型检查；HOW: 关闭匹配语句；WHY: 后续可以使用探测得到的尺寸。
        esac
        # WHAT: 限制尺寸；HOW: 要求宽高均为最多五位的正整数；WHY: 防止异常元数据溢出或产生不可处理的文件。
        [[ "$width" =~ ^[1-9][0-9]{0,4}$ && "$height" =~ ^[1-9][0-9]{0,4}$ ]] || fail '图片分辨率无效。'
        # WHAT: 累计输入像素；HOW: 加入本图的宽乘高；WHY: 上传体积小也可能解码成巨大图片。
        pixels=$((pixels + width * height))
        # WHAT: 限制累计像素；HOW: 拒绝超过 1.2 亿像素的请求；WHY: 给普通本机环境保留足够内存。
        ((pixels <= 120000000)) || fail '图片总像素过大，请分批处理。'
        # WHAT: 更新最大宽度；HOW: 与上一张的最大值比较；WHY: 默认拼接格子要容纳最宽的图片。
        ((width <= max_w)) || max_w=$width
        # WHAT: 更新最大高度；HOW: 与上一张的最大值比较；WHY: 默认拼接格子要容纳最高的图片。
        ((height <= max_h)) || max_h=$height
        # WHAT: 完成图片统计；HOW: 闭合循环；WHY: 处理工具只接收已核验的输入。
    done
# WHAT: 结束图片探测；HOW: 关闭条件；WHY: 媒体选项按类型进入各自分支。
fi

# WHAT: 读取有限范围的数字；HOW: 校验十进制字符串后比较上下限；WHY: 外部参数不能作为 Bash 表达式求值。
number() {
    # WHAT: 读取表单值；HOW: 从 JSON 提取指定字段；WHY: 错误的数字字段应显示准确名称。
    local value
    # WHAT: 获取原始数字；HOW: 用 field 读取字符串；WHY: HTML 输入可能为空或不合法。
    value=$(field "$1") || return 1
    # WHAT: 判断范围；HOW: 先限制数字写法再按上下界比较；WHY: 拒绝前导零及算术表达式。
    [[ "$value" =~ ^(0|[1-9][0-9]{0,5})$ && "$value" -ge "$2" && "$value" -le "$3" ]] || return 1
    # WHAT: 返回规范值；HOW: 输出通过验证的数字；WHY: 构造参数时无需重新转义。
    printf '%s' "$value"
    # WHAT: 完成数字函数；HOW: 闭合函数；WHY: 拼接和 PDF 共用数值校验。
}

# WHAT: 选择网页视频来源；HOW: 只把标准 B 站视频页转换为固定站点地址，其余链接交给直链校验；WHY: 网页不能向通用提取器传入任意地址。
select_video_source() {
    # WHAT: 读取表单视频链接；HOW: 用现有字段函数获取字符串；WHY: 只有未上传文件时才使用远程来源。
    local url query part=''
    # WHAT: 校验链接是否存在；HOW: 提取 url 字段；WHY: 缺失时直接提示可用的输入方式。
    url=$(field url) || fail '请输入公开 HTTPS MP4 直链或 B 站视频链接。'
    # WHAT: 匹配标准视频页；HOW: 限制 HTTPS 主机、BV 或 av 编号及路径结构；WHY: 排除自定义端口、凭据、短链和其他站点。
    if [[ "$url" =~ ^https://(www\.)?bilibili\.com/video/(BV[[:alnum:]]{10}|av[1-9][0-9]*)/?(\?[^[:space:]#]*)?(#[^[:space:]]*)?$ ]]; then
        # WHAT: 重建可信视频地址；HOW: 仅保留捕获的编号并固定主机；WHY: 跟踪参数、片段和未经验证的查询值不会传给下载器。
        source="https://www.bilibili.com/video/${BASH_REMATCH[2]}/"
        # WHAT: 提取查询部分；HOW: 忽略片段并用与号分隔参数；WHY: 分 P 参数可能位于分享链接末尾。
        query="${url%%#*}"
        # WHAT: 识别分 P 参数；HOW: 在参数边界匹配 p= 的值；WHY: 避免把其他字段中的数字当成分集编号。
        if [[ "$query" =~ [\?\&]p=([^\&]*) ]]; then
            # WHAT: 保存分集值；HOW: 先读取匹配组再做校验；WHY: 后续正则会覆盖 Bash 的匹配结果。
            part=${BASH_REMATCH[1]}
            # WHAT: 校验分集编号；HOW: 限制为正整数；WHY: 无效编号不能静默回退到第一集。
            [[ "$part" =~ ^[1-9][0-9]{0,8}$ ]] || fail 'B 站分 P 编号必须是正整数。'
            # WHAT: 指定下载分集；HOW: 在标准地址上追加 p 参数；WHY: 让 yt-dlp 仅提取指定分集。
            source="${source}?p=$part"
        # WHAT: 完成分集解析；HOW: 闭合条件；WHY: 普通视频页沿用默认分集。
        fi
        # WHAT: 限制网页处理文件大小；HOW: 设置 Bash 的单文件上限为 512 MiB；WHY: 音画合并及转码后的文件也受限。
        ulimit -f 524288 || fail '无法设置视频大小限制。'
        # WHAT: 交给现有视频脚本；HOW: 从函数返回并保留标准化地址；WHY: 由脚本统一完成下载、音画合并和兼容处理。
        return 0
    # WHAT: 完成视频页识别；HOW: 闭合条件；WHY: 其他输入继续按公开直链规则检查。
    fi
    # WHAT: 限制登录文件用途；HOW: 在直链下载前拒绝带登录信息的请求；WHY: 只允许已验证的 B 站视频页使用登录文件。
    [[ ! -f "$work/bili-cookies.txt" ]] || fail '登录文件仅适用于 B 站视频页。'
    # WHAT: 处理公开直链；HOW: 将链接和本地目标路径传入受限下载函数；WHY: 直链仍需经过原有的公网 IPv4 和证书校验。
    download_mp4 "$source" "$url"
    # WHAT: 结束来源选择；HOW: 闭合函数；WHY: 调用方可按来源执行本地探测或网页下载。
}

# WHAT: 下载授权的公开 MP4；HOW: 验证 HTTPS 地址并固定已核验的 IPv4；WHY: 网页下载接口不能访问本机或局域网资源。
download_mp4() {
    # WHAT: 接收公开直链；HOW: 读取第二个参数；WHY: 复用来源选择阶段已经提取的表单值。
    local url="$2" host ip a b c response
    # WHAT: 限制 URL 形式；HOW: 只接受域名或 IPv4、标准 HTTPS 端口及 MP4 路径；WHY: 排除凭据、自定义协议和异常主机写法。
    [[ "$url" =~ ^https://([A-Za-z0-9][A-Za-z0-9.-]*)(:443)?/[^[:space:]\#]*\.[mM][pP]4(\?[^[:space:]\#]*)?$ && "$url" != *\\* ]] || fail '请输入公开的 HTTPS MP4 直链。'
    # WHAT: 保存请求主机；HOW: 从已匹配的捕获组取出域名；WHY: 用同一主机做 DNS 核验和 TLS 证书校验。
    host=${BASH_REMATCH[1]}
    # WHAT: 校验主机写法；HOW: 要求完整域名或四段 IPv4 地址；WHY: 禁止 curl 将短地址、整数或十六进制主机另外解释为 IP。
    [[ "$host" =~ ^([A-Za-z0-9-]+\.)+[A-Za-z][A-Za-z0-9-]*$ || "$host" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || fail '请输入完整的公网域名或 IPv4 地址。'
    # WHAT: 查询 IPv4；HOW: 用系统解析器获取第一个 IPv4 地址；WHY: 后续把 curl 连接绑定到已检查的地址。
    ip=$(/usr/bin/dscacheutil -q host -a name "$host" | awk '/^ip_address: / && !seen++ {print $2}')
    # WHAT: 处理 IPv4 数字写法；HOW: 当主机本身是数字地址时直接用它；WHY: 本机地址同样要经过公网分类。
    [[ ! "$host" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || ip=$host
    # WHAT: 核对 IPv4 格式；HOW: 分别捕获各段并拒绝前导零；WHY: 防止八进制或缩写绕开地址范围判断。
    [[ "$ip" =~ ^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$ ]] || fail '视频地址无法解析为公网 IPv4。'
    # WHAT: 取得地址前缀；HOW: 将匹配到的前三段赋给局部变量；WHY: 常见的保留网段由这些位确定。
    a=${BASH_REMATCH[1]} b=${BASH_REMATCH[2]} c=${BASH_REMATCH[3]}
    # WHAT: 拒绝非公网网络；HOW: 排除回环、私网、文档及保留地址段；WHY: 防止媒体任务访问本机或内网服务。
    ((a > 0 && a < 224 && a != 10 && a != 127 && !(a == 100 && b >= 64 && b <= 127) && !(a == 169 && b == 254) && !(a == 172 && b >= 16 && b <= 31) && !(a == 192 && (b == 0 || b == 168)) && !(a == 198 && (b == 18 || b == 19 || b == 51)) && !(a == 203 && b == 0 && c == 113))) || fail '只允许访问公网视频地址。'
    # WHAT: 下载到私有工作区；HOW: 禁用本地 curl 配置和代理，固定 DNS 结果并限制文件大小；WHY: 保留 TLS 校验，禁止重定向或代理改变已验证目标。
    response=$(/usr/bin/curl -qfsS --ipv4 --noproxy '*' --proto '=https' --resolve "$host:443:$ip" --connect-timeout 15 --max-time 180 --max-filesize 536870912 -o "$1" -w '%{response_code}' -- "$url" 2>"$work/download.log") || fail '视频下载失败。请检查 HTTPS 链接、证书和 512 MB 大小限制。'
    # WHAT: 核查响应状态；HOW: 要求 HTTP 200 和非空结果；WHY: 重定向和错误页面不能冒充视频。
    [[ "$response" == 200 && -s "$1" ]] || fail '请输入可直接下载且无需重定向的 MP4 地址。'
    # WHAT: 完成下载函数；HOW: 闭合函数定义；WHY: 本地视频选择时不会发起网络请求。
}

# WHAT: 选择媒体执行入口；HOW: 按已校验的 type 组织白名单参数；WHY: 浏览器不能直接传递命令行开关。
case "$type" in
    # WHAT: 配置图片拼接；HOW: 从表单读取布局、背景和压缩；WHY: 参数由同一个 CLI 处理。
    collage)
        # WHAT: 读取布局；HOW: 默认值由页面提供；WHY: 缺少选项时应提示而非猜测。
        mode=$(field mode) || fail '请选择拼接布局。'
        # WHAT: 读取输出类型；HOW: 提取格式值；WHY: 只生成可预览的 PNG 或 JPEG。
        format=$(field format) || fail '请选择输出格式。'
        # WHAT: 读取背景；HOW: 从表单取 white 或 black；WHY: 不接受可注入 FFmpeg 过滤表达式的颜色值。
        bg=$(field bg) || fail '请选择背景。'
        # WHAT: 读取压缩方式；HOW: 提取 compress 字段；WHY: 由脚本选择编码质量。
        compress=$(field compress) || fail '请选择压缩方式。'
        # WHAT: 验证布局和格式；HOW: 分别用正则匹配各自的允许值；WHY: 命令数组只包含已知参数。
        [[ "$mode" =~ ^(grid|h|v)$ && "$format" =~ ^(png|jpg)$ && "$bg" =~ ^(white|black)$ && "$compress" =~ ^(on|off|match)$ ]] || fail '拼接选项无效。'
        # WHAT: 确定网格列数；HOW: 只在网格模式读取列数，其余模式根据方向确定；WHY: 水平和垂直模式不需要列数输入。
        case "$mode" in
            # WHAT: 读取网格列数；HOW: 限定 1 至 24；WHY: 数量和图片上限一致。
            grid) cols=$(number cols 1 24) || fail '列数应为 1 至 24 的整数。' ;;
            # WHAT: 计算横排列数；HOW: 使用输入图片数量；WHY: 每张图片占一列。
            h) cols=$count ;;
            # WHAT: 计算竖排列数；HOW: 固定为一列；WHY: 所有图片垂直堆叠。
            v) cols=1 ;;
                # WHAT: 完成列数判断；HOW: 闭合分支；WHY: 后续验证输出尺寸。
        esac
        # WHAT: 构造参数数组；HOW: 使用经过白名单的布局和压缩设置；WHY: 保留各参数作为独立字面值。
        args=(--mode "$mode" --cols "$cols" --bg "$bg" --compress "$compress")
        # WHAT: 读取可选格子尺寸；HOW: 没有设置时使用照片最大尺寸；WHY: 保持原有自动格子行为。
        cell=$(field cell) || cell=''
        # WHAT: 应用用户尺寸；HOW: 在输入不为空时解析宽乘高；WHY: 用户提供较小格子时会等比缩小。
        if [[ -n "$cell" ]]; then
            # WHAT: 检查宽高格式；HOW: 捕获两个无前导零的正整数；WHY: 不允许尺寸字符串进入滤镜表达式。
            [[ "$cell" =~ ^([1-9][0-9]{0,4})x([1-9][0-9]{0,4})$ ]] || fail '单元格格式应为宽x高，例如 1280x720。'
            # WHAT: 覆盖估算尺寸；HOW: 将安全解析后的数字用于输出计算；WHY: 自定义格子大小决定最终画布。
            max_w=${BASH_REMATCH[1]} max_h=${BASH_REMATCH[2]}
            # WHAT: 传递格子设置；HOW: 给 CLI 添加 --cell 与 --resize contain；WHY: 居中铺放时保持原图比例。
            args+=(--cell "$cell" --resize contain)
        # WHAT: 结束自定义尺寸；HOW: 闭合条件；WHY: 默认尺寸也可继续计算总画布。
        fi
        # WHAT: 估算输出尺寸；HOW: 按有效列数和向上取整的行数乘格子尺寸；WHY: 最后一行未填满也占用整行。
        out_w=$((max_w * (cols < count ? cols : count))) out_h=$((max_h * ((count + cols - 1) / cols)))
        # WHAT: 限制拼接画布；HOW: 同时检查边长和总像素；WHY: 防止输入的网格或格子尺寸耗尽本机内存。
        ((out_w <= 32768 && out_h <= 32768 && out_w * out_h <= 100000000)) || fail '拼接画布过大，请减小单元格或减少图片。'
        # WHAT: 配置 JPEG 编码；HOW: 只在输出 JPEG 时读取质量；WHY: PNG 使用不同的压缩选项。
        if [[ "$format" == jpg ]]; then
            # WHAT: 核对质量范围；HOW: 接受 1 至 31 的整数；WHY: 与 FFmpeg 的 JPEG 质量参数一致。
            quality=$(number quality 1 31) || fail 'JPEG 质量应为 1 至 31 的整数。'
            # WHAT: 保存 JPEG 参数；HOW: 向参数数组追加质量设置；WHY: 终端与网页采用同一质量解释。
            args+=(--jpg-quality "$quality")
        # WHAT: 结束 JPEG 处理；HOW: 闭合条件；WHY: 可统一选择输出文件。
        fi
        # WHAT: 设置结果名称；HOW: 按所选格式创建固定文件名；WHY: 下载名称不需要信任输入图片名。
        output="collage.$format" tool=compose-images.sh
        # WHAT: 整理输入和输出；HOW: 追加绝对输出路径与按顺序保存的图片；WHY: 文件名不会被解析成选项。
        args+=(--output "$work/$output" "${inputs[@]}")
        # WHAT: 完成拼接选项；HOW: 结束分支；WHY: 后续执行流程统一处理错误。
        ;;
    # WHAT: 准备 A4 PDF；HOW: 读取纸张方向、DPI 和边距；WHY: 每张图按原比例生成一页。
    pdf)
        # WHAT: 获取页面方向；HOW: 从请求取 orientation；WHY: 控制 A4 宽高排列。
        orientation=$(field orientation) || fail '请选择纸张方向。'
        # WHAT: 验证方向；HOW: 只接受 portrait 或 landscape；WHY: 保持与原 PDF 脚本选项一致。
        [[ "$orientation" =~ ^(portrait|landscape)$ ]] || fail '纸张方向无效。'
        # WHAT: 核对 DPI；HOW: 要求 72 至 300 的整数；WHY: 网页模式需要限制可生成的画布尺寸。
        dpi=$(number dpi 72 300) || fail 'DPI 应为 72 至 300 的整数。'
        # WHAT: 核对页边距；HOW: 接受零至 1200 像素；WHY: 给纸张内容保留最小可见区域。
        margin=$(number margin 0 1200) || fail '页边距应为 0 至 1200 像素。'
        # WHAT: 配置结果；HOW: 选择固定 PDF 文件名和 MIME 类型；WHY: 浏览器可直接下载打印。
        output=images-a4.pdf tool=images-to-a4-pdf.sh
        # WHAT: 构造 PDF 参数；HOW: 传入纸张选项和全部图片；WHY: 数字文件名的自然顺序与网页列表一致。
        args=(--output "$work/$output" --orientation "$orientation" --dpi "$dpi" --margin "$margin" --order input "${inputs[@]}")
        # WHAT: 结束 PDF 分支；HOW: 完成参数列表；WHY: 后续由同一响应流程返回文件。
        ;;
    # WHAT: 准备视频处理；HOW: 检查 QuickTime 选项及已上传的视频；WHY: 网页沿用终端工具的转换能力。
    video)
        # WHAT: 读取兼容选项；HOW: 提取 quicktime 字段；WHY: 用户可选择保留原编码。
        quicktime=$(field quicktime) || fail '请选择视频输出方式。'
        # WHAT: 校验开关；HOW: 只允许 on 或 off；WHY: 不把任意字符串传给视频脚本。
        [[ "$quicktime" == on || "$quicktime" == off ]] || fail '无效的视频输出方式。'
        # WHAT: 准备输入位置；HOW: 使用上传 MP4 的固定路径；WHY: 下载和本地上传共用后续校验。
        source="$work/1.mp4"
        # WHAT: 区分本地视频与可选登录文件；HOW: 本地 MP4 以外的请求走原有链接校验；WHY: 防止把登录文件当作视频或发送到其他站点。
        if [[ ! -f "$source" ]]; then
            # WHAT: 校验登录文件用途；HOW: 有 TXT 文件时要求标准 B 站链接；WHY: 禁止在直链或其他站点使用登录信息。
            if [[ -f "$work/1.txt" ]]; then
                # WHAT: 筛选 B 站登录信息；HOW: 仅保留 Netscape 文件中的 B 站 SESSDATA，忽略其他站点和字段；WHY: 下载工具只需要本次请求的登录凭据。
                LC_ALL=C awk -F '\t' 'BEGIN { print "# Netscape HTTP Cookie File" } { sub(/\r$/, "") } NF == 7 && $1 ~ /^(#HttpOnly_)?\.?bilibili\.com$/ && $6 == "SESSDATA" && length($7) > 0 { print; found=1 } END { if (!found) exit 1 }' "$work/1.txt" >"$work/bili-cookies.txt" || fail '请提供含有效 B 站登录信息的 Netscape 格式 TXT 文件。'
            # WHAT: 完成登录文件检查；HOW: 闭合条件；WHY: 无登录文件时继续匿名处理。
            fi
            # WHAT: 选择远程来源；HOW: 复用标准 B 站链接和公网 MP4 直链校验；WHY: 保留原有分 P 及下载限制。
            select_video_source
        # WHAT: 完成来源选择；HOW: 闭合条件；WHY: 本地上传走后续 MP4 检查。
        fi
        # WHAT: 区分本地输入；HOW: 仅对上传或直链下载的文件执行入口探测；WHY: B 站链接由视频脚本先下载再探测。
        if [[ "$source" == "$work/1.mp4" ]]; then
            # WHAT: 检查 MP4 容器；HOW: 仅允许 mov 解复用器和本地文件协议；WHY: 拒绝伪装成 MP4 的其他输入。
            ffprobe -v error -protocol_whitelist file -format_whitelist mov -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 "$source" >"$work/video-info" 2>&1 || fail '无法读取 MP4。'
            # WHAT: 验证视频轨；HOW: 确认探测输出非空；WHY: 只有音轨的容器无法在视频结果中预览。
            [[ -s "$work/video-info" ]] || fail '文件中没有视频轨。'
        # WHAT: 完成局部探测；HOW: 闭合条件；WHY: 两种来源都交给统一的输出流程。
        fi
        # WHAT: 选择结果；HOW: 设置已知视频脚本、文件名和内容类型；WHY: 输出路径由当前任务控制。
        output=video.mp4 tool=download-video.sh
        # WHAT: 传递已校验的视频来源；HOW: 用 --url 指定本地文件或标准化的 B 站链接；WHY: 不允许浏览器传入任意脚本参数。
        args=(--url "$source" --quicktime "$quicktime" --output "$work/$output")
        # WHAT: 使用已授权的 B 站登录信息；HOW: 仅在本次请求生成筛选文件时添加 --cookies；WHY: 处理完毕后工作区自动回收，不保存登录态。
        [[ ! -f "$work/bili-cookies.txt" ]] || args+=(--cookies "$work/bili-cookies.txt")
        # WHAT: 完成视频分支；HOW: 结束 case 分支；WHY: 统一开始实际处理。
        ;;
        # WHAT: 完成选项处理；HOW: 关闭 case；WHY: 所有输出路径均已确定。
esac
# WHAT: 运行处理；HOW: 通过 Bash 执行 Skill 脚本并保存标准输出和错误；WHY: 网页可显示原始错误且二进制响应不混入日志。
/bin/bash "$scripts/$tool" "${args[@]}" >"$work/report" 2>&1 || fail "$(tail -n 20 "$work/report")"
# WHAT: 验证生成结果；HOW: 检查文件存在且非空；WHY: 空产物不能当成有效下载。
[[ -s "$work/$output" ]] || fail '脚本没有生成有效输出。'
# WHAT: 分配结果编号；HOW: 用系统 UUID 生成独立标识；WHY: 同名输出也能在会话内同时保留。
id=$(/usr/bin/uuidgen) || fail '无法创建结果编号。'
# WHAT: 准备成品目录；HOW: 在请求工作区创建子目录；WHY: 缩略图和成品必须一起发布。
mkdir "$work/result" || fail '无法创建缓存目录。'
# WHAT: 选择缩略图来源；HOW: 默认使用成品，PDF 使用第一页对应的图片；WHY: FFmpeg 能直接读取图片和视频帧。
thumbnail_source="$work/$output"
# WHAT: 区分 PDF；HOW: 用按用户顺序排列的第一张图；WHY: 缩略图能显示文档首页内容。
[[ "$type" != pdf ]] || thumbnail_source=${inputs[0]}
# WHAT: 生成缩略图；HOW: 取一帧等比缩放到 192 像素以内并写成 JPEG；WHY: 列表无需加载完整媒体文件。
ffmpeg -v error -nostdin -protocol_whitelist file -i "$thumbnail_source" -frames:v 1 -vf 'scale=192:192:force_original_aspect_ratio=decrease' -update 1 "$work/result/thumb.jpg" >"$work/thumb.log" 2>&1 || fail '无法生成缩略图。'
# WHAT: 整理输出；HOW: 把成品移入同一目录；WHY: 原始上传文件和处理日志仍由请求清理回收。
mv "$work/$output" "$work/result/$output" || fail '无法暂存成品。'
# WHAT: 发布缓存；HOW: 在同一会话内整体改名；WHY: 列表只看到已完成的结果，保留到手动清理或服务停止。
mv "$work/result" "$HG_RUNTIME/result-$id" || fail '无法保存缓存。'
# WHAT: 指定已发布的文件；HOW: 选择固定输出名和本次编号；WHY: 后续只读取最终文件属性。
pending="$HG_RUNTIME/result-$id/$output"
# WHAT: 返回处理结果；HOW: 发送 JSON 元数据；WHY: 用户预览时再读取完整文件，减少大视频传输。
printf 'Content-Type: application/json\r\n\r\n'
# WHAT: 输出成品信息；HOW: 使用列表共用的记录格式；WHY: 页面立即显示新结果。
result_info
