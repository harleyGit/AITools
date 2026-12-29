#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 用 env 在 PATH 中查找 Bash；WHY: macOS 自带的 Bash 3.2 和较新的 Linux Bash 都能运行。

# 一张图片生成一张 A4 纸。FFmpeg 负责解码、纠正方向和排版。Bash 把 JPEG 与 PDF 的目录和索引写进同一个文件。

# WHAT: 启用失败即停和参数检查；HOW: 打开 errexit、nounset 与 pipefail；WHY: 任何中间产物失败时不能发布不完整的 PDF。
set -euo pipefail

# shellcheck source=media-common.sh disable=SC1091
# WHAT: 加载共用媒体函数；HOW: 根据 BASH_SOURCE 读取入口同目录的 Shell 文件；WHY: 图片路径解析、错误报告和无覆盖发布不依赖当前工作目录。
source "$(dirname -- "${BASH_SOURCE[0]}")/media-common.sh"

# WHAT: 提供 PDF 命令的帮助；HOW: 用函数封装用户可输入的选项；WHY: 查询用法时不需要媒体依赖或临时目录。
usage() {
    # L1 WHAT: 开始输出帮助；HOW: 以单引号引用 HELP 定界符；WHY: 帮助中的路径和标点保持字面文本。
    # L2 WHAT: 展示调用格式；HOW: 列出选项和可重复的输入路径；WHY: PDF 支持传入一个或多个文件、目录或列表。
    # L4 WHAT: 说明输出路径；HOW: 列出全名、短选项与默认文件名；WHY: 用户可以省略输出参数或选用自己的目录。
    # L5 WHAT: 说明纸张方向；HOW: 列出竖版与横版两个值；WHY: 方向只会互换物理纸张的宽高。
    # L6 WHAT: 说明分辨率；HOW: 以每英寸像素描述取样密度；WHY: 调整 DPI 可改变清晰度和文件大小。
    # L7 WHAT: 说明页边距；HOW: 写明数值以 300 DPI 像素为基准；WHY: 改变 DPI 后边距保持近似相同的物理宽度。
    # L8 WHAT: 说明背景色；HOW: 给出页面底色选项和默认白色；WHY: 打印和有色纸张预览可使用不同颜色。
    # L9 WHAT: 说明排序规则；HOW: 写明可选自然排序或读入顺序；WHY: 多页输出有时需要尊重手工排列。
    # L10 WHAT: 展示帮助选项；HOW: 同时列出长短写；WHY: 现有命令行习惯保持可用。
    # L11 WHAT: 结束帮助文本；HOW: 在行首写定界符；WHY: 后续 Shell 语句不会进入帮助输出。
    cat <<'HELP'
Usage: images-to-a4-pdf.sh [options] <image_or_dir> [image_or_dir ...]

  -o, --output <path>              输出 PDF，默认 ./images-a4-one-per-page.pdf
  --orientation <portrait|landscape>  A4 方向，默认 portrait
  --dpi <N>                        渲染分辨率，默认 300
  --margin <N>                     300 DPI 下的边距像素，默认 120
  --bg <color>                     页面背景色，默认 white
  --order <natural|input>           排序方式，默认 natural（按文件名自然排序）
  -h, --help                       显示帮助
HELP
    # WHAT: 完成帮助函数；HOW: 闭合函数定义；WHY: 打印帮助与生成文件是独立入口。
}

# WHAT: 应用 PDF 默认参数；HOW: 初始化输出、方向、分辨率、边距、背景和顺序；WHY: 只传图片路径也能生成常用的 A4 竖版打印文件。
OUTPUT='./images-a4-one-per-page.pdf' ORIENTATION=portrait DPI=300 MARGIN=120 BACKGROUND=white ORDER=natural
# WHAT: 创建位置参数数组；HOW: 初始化为空数组；WHY: 每张图片或目录参数都必须作为独立字符串保存。
ARGS=()

# WHAT: 逐项读取命令行；HOW: 在还有位置参数时循环；WHY: 先解析选项再读输入可以兼容混合传入方式。
while (($# > 0)); do
    # WHAT: 统一选项与值的写法；HOW: 把等号连接的选项和黏连的短选项展开为两项；WHY: 旧命令也接受这些写法。
    case "$1" in
        # WHAT: 识别等号写法；HOW: 匹配所有已知的带值长选项；WHY: 只有受支持的选项被拆分。
        --output=* | --orientation=* | --dpi=* | --margin=* | --bg=* | --order=*)
            # WHAT: 拆分选项和值；HOW: 按第一个等号截取两侧并保留剩余参数；WHY: 路径中其余的等号仍是值的一部分。
            set -- "${1%%=*}" "${1#*=}" "${@:2}"
            # WHAT: 完成等号写法转换；HOW: 结束当前模式；WHY: 规范化的参数由后续选项分支消费。
            ;;
        # WHAT: 识别黏连的输出短选项；HOW: 匹配以 -o 开头并有路径后缀的参数；WHY: 支持直接写 -o文件名 的历史用法。
        -o?*)
            # WHAT: 分开短选项和路径；HOW: 取出首参数的第三个字符到末尾；WHY: 不丢失路径内的空白或符号。
            set -- -o "${1:2}" "${@:2}"
            # WHAT: 完成输出短选项转换；HOW: 结束当前模式；WHY: 输出路径在统一的参数分支赋值。
            ;;
            # WHAT: 完成可选的规范化；HOW: 闭合 case；WHY: 普通参数原样进入下一步。
    esac
    # WHAT: 区分选项和输入路径；HOW: 对规范化后的首项做模式匹配；WHY: 每一项只会被读取一次。
    case "$1" in
        # WHAT: 读取 PDF 目标路径；HOW: 接受短名和长名；WHY: 维持之前的 -o 与 --output 两个入口。
        -o | --output)
            # WHAT: 检查目标路径已给出；HOW: 验证下一项并取其原始字符串；WHY: 路径中的空格需要保留为一个参数。
            media_require_value "$@"
            # WHAT: 保存目标 PDF 路径；HOW: 将第二项赋给 OUTPUT；WHY: 稍后由统一的发布机制处理该文件。
            OUTPUT="$2"
            # WHAT: 消费输出选项和路径；HOW: 跳过头两个参数；WHY: 目标路径不应进入输入图片列表。
            shift 2
            # WHAT: 完成输出路径选项；HOW: 结束当前模式；WHY: 下个参数从新一轮循环开始读取。
            ;;
        # WHAT: 接收排版设置；HOW: 把其他带值选项合并到一组；WHY: 可复用缺值检查及参数消费逻辑。
        --orientation | --dpi | --margin | --bg | --order)
            # WHAT: 检查当前排版选项带有值；HOW: 让公共函数核对第二参数；WHY: 下一个选项不会被吞成排版值。
            media_require_value "$@"
            # WHAT: 将值分配给对应配置；HOW: 根据已识别的选项名选择变量；WHY: 各变量用于不同的尺寸和颜色计算。
            case "$1" in
                # WHAT: 记录纸张方向；HOW: 匹配 orientation 选项；WHY: 决定 A4 的长边是否为宽。
                --orientation)
                    # WHAT: 保存方向文本；HOW: 指定第二参数作为 ORIENTATION；WHY: 稍后统一验证枚举范围。
                    ORIENTATION="$2"
                    # WHAT: 完成方向赋值；HOW: 关闭当前分支；WHY: 不会覆盖其他排版变量。
                    ;;
                # WHAT: 记录分辨率参数；HOW: 匹配 dpi 选项；WHY: 决定每页的像素采样数。
                --dpi)
                    # WHAT: 保存 DPI 文本；HOW: 引用第二参数赋给 DPI；WHY: 数字转换在校验后单独执行。
                    DPI="$2"
                    # WHAT: 完成 DPI 赋值；HOW: 关闭当前分支；WHY: 其他参数仍保有自己的默认或输入值。
                    ;;
                # WHAT: 记录边距参数；HOW: 匹配 margin 选项；WHY: 它决定缩小图片时预留的空白。
                --margin)
                    # WHAT: 保存原始边距值；HOW: 将第二参数交给 MARGIN；WHY: 要先检查基准像素值才能换算到当前 DPI。
                    MARGIN="$2"
                    # WHAT: 完成边距赋值；HOW: 关闭当前分支；WHY: 避免在解析时提前计算尺寸。
                    ;;
                # WHAT: 记录背景参数；HOW: 匹配 bg 选项；WHY: FFmpeg 填充画布时需要用户选择的颜色。
                --bg)
                    # WHAT: 保存页面背景色；HOW: 原样引用第二参数；WHY: 共用函数负责验证并展开颜色表示。
                    BACKGROUND="$2"
                    # WHAT: 完成背景赋值；HOW: 关闭当前分支；WHY: 不影响纸张或排序设置。
                    ;;
                # WHAT: 记录页面排序方式；HOW: 匹配 order 选项；WHY: 需要支持调用方手工指定图片位置。
                --order)
                    # WHAT: 保存排序模式；HOW: 将值赋给 ORDER；WHY: 生成图片列表前还要检查允许的模式。
                    ORDER="$2"
                    # WHAT: 完成排序赋值；HOW: 关闭当前分支；WHY: 排序统一在输入收集之后执行。
                    ;;
                    # WHAT: 完成排版配置分派；HOW: 闭合内层 case；WHY: 选项值已找到唯一归属。
            esac
            # WHAT: 消费排版选项及其值；HOW: 从头移除两项；WHY: 后续循环不会把值误判成图片路径。
            shift 2
            # WHAT: 结束排版选项分支；HOW: 关闭外层模式项；WHY: 剩余选项继续逐项处理。
            ;;
        # WHAT: 识别帮助请求；HOW: 兼容 -h 与 --help；WHY: 帮助无需收集图片或检查工具。
        -h | --help)
            # WHAT: 打印帮助；HOW: 调用 usage 函数；WHY: 当前选项只用于了解调用方式。
            usage
            # WHAT: 正常结束帮助请求；HOW: 用退出码零终止脚本；WHY: 调用者无需提供生成 PDF 的参数。
            exit 0
            # WHAT: 收束帮助模式；HOW: 结束这一项；WHY: case 的结构仍和其他分支一致。
            ;;
        # WHAT: 识别选项结束符号；HOW: 匹配独立的双短横线；WHY: 后面所有文本都可以当成图片路径。
        --)
            # WHAT: 移除选项结束符；HOW: 移动一个位置参数；WHY: 双短横线本身不是输入图片。
            shift
            # WHAT: 保留后续全部路径；HOW: 将剩余参数作为独立元素追加；WHY: 连字符开头的文件名不再按选项解释。
            ARGS+=("$@")
            # WHAT: 停止选项解析；HOW: 跳出参数循环；WHY: 所有剩余路径已经保存。
            break
            # WHAT: 结束选项边界分支；HOW: 闭合当前项；WHY: 保持用法分支结构完整。
            ;;
        # WHAT: 处理其他连字符参数；HOW: 把未认可的选项交给报错路径；WHY: 拼错的参数不能被静默跳过。
        -*)
            # WHAT: 拒绝未知参数；HOW: 将原始选项名写入标准错误；WHY: 用户可直接定位需要修正的参数。
            media_error "Unknown option: $1"
            # WHAT: 完成未知选项分支；HOW: 关闭模式项；WHY: 后续模式仅处理普通位置参数。
            ;;
        # WHAT: 接收普通输入参数；HOW: 用通配分支匹配没有选项前缀的文本；WHY: 该参数可能是图片、目录或逗号列表。
        *)
            # WHAT: 记录输入原文；HOW: 把首项追加到路径数组后移除该参数；WHY: 图片收集时仍可保留最初的顺序。
            ARGS+=("$1")
            # WHAT: 消费一个位置参数；HOW: 将下一个参数移动到首位；WHY: 每轮解析都需要推进。
            shift
            # WHAT: 完成普通参数分支；HOW: 结束最后一个模式；WHY: 所有首项都有明确的处理规则。
            ;;
            # WHAT: 完成本轮参数解析；HOW: 闭合 case；WHY: 剩余位置参数会重新按首项判断。
    esac
    # WHAT: 完成全部参数读取；HOW: 闭合 while；WHY: 下面只处理解析出的参数值。
done

# WHAT: 校验输入路径数量；HOW: 要求位置参数数组非空；WHY: PDF 至少需要一张候选图片才能生成。
((${#ARGS[@]} > 0)) || media_error 'Provide at least one image path or directory.'
# WHAT: 校验页面方向；HOW: 要求值为 portrait 或 landscape；WHY: 两种方向都对应同一规格的 A4 纸张。
[[ "$ORIENTATION" == portrait || "$ORIENTATION" == landscape ]] || media_error '--orientation must be portrait or landscape.'
# WHAT: 校验排序模式；HOW: 仅接受 natural 与 input；WHY: 页面顺序必须按明确的规则生成。
[[ "$ORDER" == natural || "$ORDER" == input ]] || media_error '--order must be natural or input.'
# WHAT: 核对 DPI 的数字格式；HOW: 使用安全的十进制转换；WHY: 后续算术不应把带前导零的数字当八进制。
media_read_number "$DPI" || media_error '--dpi must be a positive integer.'
# WHAT: 保存十进制 DPI；HOW: 读取公共函数的转换结果；WHY: 该值会参与纸张和边距的像素计算。
DPI="$MEDIA_NUMBER"
# WHAT: 确认 DPI 不为零；HOW: 以整数比较拒绝零值；WHY: 页面像素宽高必须为正。
((DPI > 0)) || media_error '--dpi must be a positive integer.'
# WHAT: 核对边距格式；HOW: 将输入限制为非负十进制整数；WHY: 负边距可能导致图片超出画布而被裁掉。
media_read_number "$MARGIN" || media_error '--margin must be a nonnegative integer.'
# WHAT: 将边距换算到输出 DPI；HOW: 乘当前 DPI 后除以基准 300 并取近整数；WHY: 分辨率改变时物理留白基本一致。
MARGIN=$(((MEDIA_NUMBER * DPI + 150) / 300))
# WHAT: 计算 A4 短边的像素数；HOW: 把 300 DPI 下的 2480 像素按比例换算；WHY: 使用旧接口采用的短边取样基准。
PAGE_WIDTH=$(((2480 * DPI + 150) / 300))
# WHAT: 计算 A4 长边的像素数；HOW: 把 300 DPI 下的 3508 像素按比例换算；WHY: 两条边使用相同的缩放基准。
PAGE_HEIGHT=$(((3508 * DPI + 150) / 300))
# WHAT: 声明 A4 的物理尺寸；HOW: 给出 210 毫米和 297 毫米换算后的 PDF 点数；WHY: 一个点是 1/72 英寸，纸张尺寸不受渲染分辨率影响。
POINT_WIDTH=595.275591 POINT_HEIGHT=841.889764
# WHAT: 判断是否需要横版；HOW: 对比用户传入的方向；WHY: 横版 A4 只需交换宽和高。
if [[ "$ORIENTATION" == landscape ]]; then
    # WHAT: 暂存竖版的短边数据；HOW: 在改动宽度前把像素宽和点数宽存到单独变量；WHY: Bash 同行的赋值也按顺序应用，直接覆盖会丢失旧值。
    SHORT_PIXELS="$PAGE_WIDTH" SHORT_POINTS="$POINT_WIDTH"
    # WHAT: 交换纸张的像素宽高；HOW: 将原长边用作宽度，再从暂存值读回短边作为高度；WHY: FFmpeg 需要横版方向对应的画布尺寸。
    PAGE_WIDTH="$PAGE_HEIGHT" PAGE_HEIGHT="$SHORT_PIXELS"
    # WHAT: 交换纸张的物理宽高；HOW: 让 PDF 的宽来自原长边并从暂存值恢复短边；WHY: 阅读器才能以横版 A4 纸显示页面。
    POINT_WIDTH="$POINT_HEIGHT" POINT_HEIGHT="$SHORT_POINTS"
# WHAT: 完成方向换算；HOW: 闭合 if；WHY: 后续页边距使用最终页面方向对应的宽高。
fi
# WHAT: 计算图片可占的宽高；HOW: 分别扣除两侧缩放后的边距；WHY: 居中图片要完整落在留白以内。
AREA_WIDTH=$((PAGE_WIDTH - 2 * MARGIN)) AREA_HEIGHT=$((PAGE_HEIGHT - 2 * MARGIN))
# WHAT: 检查剩余排版区域；HOW: 要求宽和高均大于零；WHY: 边距过大会让 FFmpeg 无法生成画布。
((AREA_WIDTH > 0 && AREA_HEIGHT > 0)) || media_error 'Margin is too large for the page size.'
# WHAT: 读取安全的画布颜色；HOW: 用共用函数验证并规范化背景值；WHY: 颜色会作为 FFmpeg 填充滤镜的一项参数。
media_read_color "$BACKGROUND"
# WHAT: 查找图片渲染工具；HOW: 先确认 ffmpeg 在 PATH 中；WHY: 写 PDF 前需要生成各页的 JPEG 画布。
media_require ffmpeg
# WHAT: 收集可用图片；HOW: 按位置参数展开文件、目录和列表；WHY: 与拼接使用相同的文件格式和路径规则。
media_collect_images "${ARGS[@]}"
# WHAT: 验证有效图片数量；HOW: 至少保留一个支持的路径；WHY: 不为空文件创建 PDF 页树。
((${#MEDIA_IMAGES[@]} > 0)) || media_error 'No supported image files found.'
# WHAT: 定位最终文件；HOW: 将用户的目标路径转换为绝对路径；WHY: 临时文件与结果需要位于同一文件系统。
media_absolute_path "$OUTPUT"
# WHAT: 保存规范化的输出位置；HOW: 读取共享路径结果；WHY: 后续路径函数可以复用临时变量而不改变目标。
OUTPUT="$MEDIA_PATH"
# WHAT: 创建私有输出工作区；HOW: 即时拒绝已存在的目标并在父目录使用 mktemp；WHY: 现有文件不被覆盖，未完成的 PDF 不会公开。
media_prepare_output "$OUTPUT"

# WHAT: 为目录路径和显式输入设定 PDF 页顺序；HOW: 需要时按文件名排序，再逐项去重；WHY: 相同图片只占一页，调用者仍可选择文件读取顺序。
order_images() {
    # WHAT: 为排序与重复检测定义局部变量；HOW: 保存路径、候选记录和已插入的路径；WHY: 排序过程中无需改变调用方的参数数组。
    local image record previous
    # WHAT: 仅在自然排序模式下调整候选顺序；HOW: 检查所选 ORDER 值；WHY: input 模式按传入文件和列表的顺序处理。
    if [[ "$ORDER" == natural ]]; then
        # WHAT: 为文件名排序生成键；HOW: 批量输出每个图片的文件名和完整路径；WHY: 排序依据是文件名，目录结构不应改变页面顺序。
        for image in "${MEDIA_IMAGES[@]}"; do
            # WHAT: 写入一条文件排序记录；HOW: 用斜杠隔开文件名和路径并用空字节结束；WHY: 文件名不能含斜杠，空白和换行也不会割裂记录。
            printf '%s/%s\0' "${image##*/}" "$image"
            # WHAT: 保存待排序列表；HOW: 把 for 循环的输出重定向到私有文件；WHY: 单独检查排序命令失败时不会误处理不完整列表。
        done >"$MEDIA_WORK_DIR/input-paths"
        # WHAT: 按不区分大小写的自然顺序排序；HOW: 在第一个斜杠字段使用版本排序并保留等键的先后；WHY: 十号文件需排在二号之后，相同文件名在各目录间有稳定次序。
        LC_ALL=C sort -z -s -t / -k1,1Vf "$MEDIA_WORK_DIR/input-paths" >"$MEDIA_WORK_DIR/sorted-paths"
        # WHAT: 重建排序后的路径数组；HOW: 清空旧数组后从排序记录读取；WHY: 记录中的排序键无需传给 FFmpeg。
        MEDIA_IMAGES=()
        # WHAT: 逐条读取排序结果；HOW: 使用 read 的空字节分隔和空 IFS；WHY: 保留路径中包括换行和空格的所有字符。
        while IFS= read -r -d '' record; do
            # WHAT: 取回完整绝对路径；HOW: 删除到第一个斜杠为止的排序键；WHY: 其余内容就是原来追加的本地路径。
            MEDIA_IMAGES+=("${record#*/}")
            # WHAT: 完成排序数组的读取；HOW: 从私有记录文件重定向到 while；WHY: 循环在当前 Shell 内修改数组。
        done <"$MEDIA_WORK_DIR/sorted-paths"
    # WHAT: 完成排序模式处理；HOW: 闭合 if；WHY: 现在可以按最终顺序去除重复图片。
    fi
    # WHAT: 初始化唯一页面列表；HOW: 将 PAGES 设为空数组；WHY: 只将每个实际文件首次出现的位置纳入 PDF。
    PAGES=()
    # WHAT: 按当前顺序检查候选图片；HOW: 逐个访问收集的完整路径；WHY: 去重不应打乱已经确定的页序。
    for image in "${MEDIA_IMAGES[@]}"; do
        # WHAT: 对照已经收录的文件；HOW: 展开已入选数组，同时兼容 Bash 3.2 的空数组规则；WHY: 第一张图片时仍可在 nounset 模式运行。
        for previous in "${PAGES[@]+"${PAGES[@]}"}"; do
            # WHAT: 跳过重复的实际文件；HOW: 用 -ef 比较设备与文件编号后跳到下一张；WHY: 同一文件以相对路径、链接等方式传入不应生成重复页。
            [[ ! "$image" -ef "$previous" ]] || continue 2
            # WHAT: 完成当前候选的重复检查；HOW: 闭合内层 for；WHY: 剩余路径尚未被加入过。
        done
        # WHAT: 把首次出现的文件安排到下一页；HOW: 按当前顺序追加完整路径；WHY: 页码可直接对应数组索引。
        PAGES+=("$image")
        # WHAT: 完成页面列表；HOW: 闭合外层 for；WHY: 所有待写页面现在可逐页生成。
    done
    # WHAT: 结束页面排序和去重；HOW: 闭合函数定义；WHY: PDF 写入阶段只遍历最终页列表。
}

# WHAT: 将一张图片渲染到 A4 画布；HOW: 用 FFmpeg 校正 EXIF 方向、等比缩小、居中填充并编码一帧 JPEG；WHY: PDF 可以直接嵌入该画布，不需要另一套图像库。
render_page() {
    # WHAT: 准备只缩小的滤镜；HOW: 用宽高比例及一的最小值约束缩放，再在整页内居中填充；WHY: 原图保持比例且至少一像素，画布大小固定为 A4。
    local filter="format=rgb24,scale=w='max(1,iw*min(1,min(${AREA_WIDTH}/iw,${AREA_HEIGHT}/ih)))':h='max(1,ih*min(1,min(${AREA_WIDTH}/iw,${AREA_HEIGHT}/ih)))':flags=lanczos,pad=${PAGE_WIDTH}:${PAGE_HEIGHT}:(ow-iw)/2:(oh-ih)/2:color=${MEDIA_COLOR},setsar=1"
    # WHAT: 生成当前页面的 JPEG；HOW: 以单文件图片输入保持 FFmpeg 默认 EXIF 自动旋转，再用全采样彩色 JPEG 写一帧；WHY: PDF 使用固定的三分量画布并可逐页重用临时文件。
    ffmpeg -hide_banner -loglevel error -nostdin -xerror -y -protocol_whitelist file -f image2 -pattern_type none -i "$1" -filter_threads 1 -vf "$filter" -map_metadata -1 -frames:v 1 -c:v mjpeg -pix_fmt yuvj444p -q:v 2 -update 1 "$2"
    # WHAT: 结束单页图像渲染；HOW: 闭合函数定义；WHY: JPEG 编码失败会阻止最终 PDF 发布。
}

# WHAT: 写入一段 PDF 文本并推进字节偏移；HOW: 先用 printf -v 格式化固定模板，再把它原样写到标准输出；WHY: 交叉引用需要的是实际文件字节位置。
write_text() {
    # WHAT: 准备本段文本的模板和结果；HOW: 用局部变量保存首参数和最终文本；WHY: 格式字符串与参数值不会混在一起。
    local format="$1" text
    # WHAT: 取出要填入模板的参数；HOW: 移除首个格式参数；WHY: 剩余参数的顺序对应模板占位符。
    shift
    # shellcheck disable=SC2059
    # WHAT: 展开由本脚本提供的格式模板；HOW: 用 printf -v 得到保有末尾换行的字符串；WHY: 命令替换会删除末尾换行并使偏移计数错位。
    printf -v text "$format" "$@"
    # WHAT: 原样写出该段 PDF 文本；HOW: 用固定的字符串格式输出；WHY: 模板展开后的百分号及换行按字节写入。
    printf '%s' "$text"
    # WHAT: 更新下一段的字节偏移；HOW: 在 C locale 下累加文本长度；WHY: C locale 的字符串长度与写出的字节数一致。
    PDF_OFFSET=$((PDF_OFFSET + ${#text}))
    # WHAT: 完成一段 PDF 文本；HOW: 闭合函数定义；WHY: 对象头和索引项都可复用同样的偏移计算。
}

# WHAT: 开始写入已编号的 PDF 对象；HOW: 把当前字节偏移记录到对象索引；WHY: 阅读器可从文件末尾直接跳到对象定义。
start_object() {
    # WHAT: 保存对象开头的字节位置；HOW: 用第一个参数作为偏移数组下标；WHY: PDF 交叉引用表按对象编号排列。
    PDF_OFFSETS[$1]="$PDF_OFFSET"
    # WHAT: 写出对象声明；HOW: 以对象编号和初始代数零构成对象头；WHY: 该头部必须与后文引用的编号匹配。
    write_text '%d 0 obj\n' "$1"
    # WHAT: 完成对象起始标记；HOW: 闭合函数定义；WHY: 调用方接下来可写具体对象的数据。
}

# WHAT: 生成单一的多页 PDF；HOW: 写入目录、页树、每页对象及交叉引用尾部；WHY: 所有页在一个可独立打开和打印的文件中。
write_pdf() {
    # WHAT: 初始化字节计数和对象编号变量；HOW: 设置 C locale 并用局部变量保存计算状态；WHY: 二进制 PDF 要以字节而非 Unicode 字符计数。
    local LC_ALL=C index page_id content_id image_id length jpeg="$MEDIA_WORK_DIR/page.jpg" drawing xref
    # WHAT: 从文件开头开始计数；HOW: 把偏移值初始化为零；WHY: PDF 偏移以第一个文件字节作为位置零。
    PDF_OFFSET=0
    # WHAT: 初始化对象偏移数组；HOW: 每个对象开始时按编号记录；WHY: 交叉引用表在所有对象写完后形成。
    PDF_OFFSETS=()
    # WHAT: 写出 PDF 文件头与二进制标志；HOW: 指定版本和四个高位字节；WHY: 阅读器能识别含 JPEG 二进制流的 PDF。
    write_text '%%PDF-1.4\n%%\342\343\317\323\n'
    # WHAT: 开始目录对象；HOW: 将根目录编号固定为一；WHY: 文件尾可以稳定引用同一个入口。
    start_object 1
    # WHAT: 声明文档目录；HOW: 令 Catalog 指向编号二的 Pages 对象；WHY: 阅读器由此找到页面顺序。
    write_text '<< /Type /Catalog /Pages 2 0 R >>\nendobj\n'
    # WHAT: 开始写页面树；HOW: 为其分配编号二；WHY: 各页可通过同一父对象继承纸张尺寸。
    start_object 2
    # WHAT: 声明页面数量和物理边界；HOW: 在 Pages 中写 Count、MediaBox 并开启 Kids 数组；WHY: 打开时可以按统一的 A4 点数排版所有页。
    write_text '<< /Type /Pages /Count %d /MediaBox [0 0 %s %s] /Kids [' "${#PAGES[@]}" "$POINT_WIDTH" "$POINT_HEIGHT"
    # WHAT: 按顺序写出每一页的对象引用；HOW: 遍历最终图片数组的索引；WHY: 这个数组决定阅读器展示的页码。
    for index in "${!PAGES[@]}"; do
        # WHAT: 引用当前页对象编号；HOW: 从三开始每页留出连续三个编号；WHY: 页面、绘制指令和 JPEG 图像各自需要一个对象。
        write_text ' %d 0 R' "$((3 + index * 3))"
        # WHAT: 完成页树的所有子页引用；HOW: 闭合 for；WHY: 接下来的数据不再属于 Kids 数组。
    done
    # WHAT: 关闭页树对象；HOW: 结束 Kids 数组、对象字典和对象边界；WHY: 后续可以独立写入每页的对象。
    write_text ' ] >>\nendobj\n'
    # WHAT: 格式化所有页共用的绘图指令；HOW: 以 cm 将图像坐标映射到 A4 点数，再绘制名为 Im0 的图像；WHY: 每页 JPEG 画布刚好覆盖一张纸。
    printf -v drawing 'q\n%s 0 0 %s 0 0 cm\n/Im0 Do\nQ\n' "$POINT_WIDTH" "$POINT_HEIGHT"
    # WHAT: 按页生成和嵌入 JPEG；HOW: 遍历页面索引，并为每页写出三个对象；WHY: 同时只需存放一个页面的 JPEG。
    for index in "${!PAGES[@]}"; do
        # WHAT: 为当前页计算对象编号；HOW: 按页索引推算页面、指令和图像三个连续整数；WHY: 与页树中预先写入的编号对应。
        page_id=$((3 + index * 3)) content_id=$((4 + index * 3)) image_id=$((5 + index * 3))
        # WHAT: 渲染当前页的画布；HOW: 将图片路径与固定的私有 JPEG 路径交给 FFmpeg；WHY: 处理失败时退出且不会发布半成品。
        render_page "${PAGES[$index]}" "$jpeg" || media_error "Cannot render image: ${PAGES[$index]}"
        # WHAT: 计算 JPEG 二进制流长度；HOW: 用公共函数数出临时文件的字节数；WHY: PDF 阅读器按精确的 Length 读取压缩流。
        length=$(media_file_bytes "$jpeg")
        # WHAT: 开始当前页对象；HOW: 记录分配好的页面编号与偏移；WHY: 页树的引用可以跳到本页。
        start_object "$page_id"
        # WHAT: 声明本页的资源及内容；HOW: 通过 XObject 引用图像，并通过 Contents 引用绘图指令；WHY: 页面内容和压缩图像可分别定位。
        write_text '<< /Type /Page /Parent 2 0 R /Resources << /XObject << /Im0 %d 0 R >> >> /Contents %d 0 R >>\nendobj\n' "$image_id" "$content_id"
        # WHAT: 开始内容流对象；HOW: 保存当前绘图指令对象的偏移；WHY: 页面可单独读取用于缩放和绘图的小段数据。
        start_object "$content_id"
        # WHAT: 写入页面绘图指令；HOW: 用 C locale 下的文本字节长度作为 Length 并附上指令；WHY: 阅读器能准确解析此流的边界。
        write_text '<< /Length %d >>\nstream\n%sendstream\nendobj\n' "${#drawing}" "$drawing"
        # WHAT: 开始 JPEG 图像对象；HOW: 将辅助图像编号加入偏移表；WHY: 绘图指令通过本页资源字典找到它。
        start_object "$image_id"
        # WHAT: 描述一张三分量 JPEG；HOW: 声明像素宽高、八位颜色分量及 DCT 解码方法；WHY: 阅读器能将嵌入的 JPEG 解码成适合显示的彩色像素。
        write_text '<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n' "$PAGE_WIDTH" "$PAGE_HEIGHT" "$length"
        # WHAT: 写入 JPEG 原始字节；HOW: 用 cat 直接复制二进制文件；WHY: Bash 字符串不能保存空字节，直接复制保持编码完全一致。
        cat -- "$jpeg"
        # WHAT: 计入图像流占用的字节；HOW: 将 JPEG 的精确长度加到当前文件偏移；WHY: 下一个对象和索引的位置才会落在实际边界。
        PDF_OFFSET=$((PDF_OFFSET + length))
        # WHAT: 结束 JPEG 流和图像对象；HOW: 输出分隔换行及 PDF 结束标记；WHY: JPEG 长度只覆盖文件原字节，不包含此处的分隔符。
        write_text '\nendstream\nendobj\n'
        # WHAT: 完成所有页的数据写入；HOW: 闭合 for；WHY: 现在每个对象的文件偏移都已可用。
    done
    # WHAT: 核对传统交叉引用表的容量；HOW: 检查当前偏移可用十位十进制数表示；WHY: 固定宽度的索引项不能截断大文件的位置。
    ((PDF_OFFSET < 10000000000)) || media_error 'PDF exceeds the classic cross-reference table size limit.'
    # WHAT: 保存交叉引用表的起始位置；HOW: 在写出 xref 行之前复制当前字节偏移；WHY: 文件尾的 startxref 要精确指向 xref 的首字符。
    xref="$PDF_OFFSET"
    # WHAT: 写入交叉引用表的表头和保留项；HOW: 从对象零开始声明总项数并标记零号对象为空闲；WHY: PDF 格式保留零号对象作为索引起点。
    write_text 'xref\n0 %d\n0000000000 65535 f \n' "$((${#PDF_OFFSETS[@]} + 1))"
    # WHAT: 逐条写出非保留对象的索引；HOW: 按连续的对象编号遍历偏移数组；WHY: 每条记录与页树和资源中的引用号一致。
    for index in "${!PDF_OFFSETS[@]}"; do
        # WHAT: 写入固定宽度的对象位置；HOW: 使用十位偏移、五位代数和使用中标记；WHY: 传统交叉引用表要求每条记录的字节长度固定。
        write_text '%010d 00000 n \n' "${PDF_OFFSETS[$index]}"
        # WHAT: 完成交叉引用表；HOW: 闭合 for；WHY: 文件余下部分只需要目录引用和结束标记。
    done
    # WHAT: 写入可定位的 PDF 文件尾；HOW: 保存对象总数、根目录、startxref 偏移和结束标记；WHY: 阅读器从文件尾起按偏移读取独立文档。
    write_text 'trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n' "$((${#PDF_OFFSETS[@]} + 1))" "$xref"
    # WHAT: 结束 PDF 写入函数；HOW: 闭合函数定义；WHY: 文件完整生成后才由调用者发布。
}

# WHAT: 确定实际的页面列表；HOW: 根据用户所选顺序对输入排序和去重；WHY: PDF 标头使用最终纳入的图片数量。
order_images
# WHAT: 写入完整的暂存 PDF；HOW: 将写入函数的标准输出重定向到私有文件；WHY: 任何页面生成失败时最终路径都不会出现。
write_pdf >"$MEDIA_WORK_DIR/pages.pdf"
# WHAT: 发布完整 PDF；HOW: 用原子且无覆盖的公共函数提交暂存文件；WHY: 多个任务同时写同一目标时只有一个可以成功。
media_publish "$MEDIA_WORK_DIR/pages.pdf" "$OUTPUT"
# WHAT: 报告生成位置和数量；HOW: 用固定标签打印文件绝对路径及图片和页数；WHY: 调用者可据此核对实际交付结果。
{
    # WHAT: 输出最终 PDF 路径；HOW: 用固定模板打印已经发布的文件；WHY: 便于脚本调用方定位结果。
    printf '[OK] Created: %s\n' "$OUTPUT"
    # WHAT: 输出实际采用的图片与页数；HOW: 两次使用去重后数组的长度；WHY: 一张有效图片对应一页。
    printf '[OK] Images: %d\n[OK] Pages: %d\n' "${#PAGES[@]}" "${#PAGES[@]}"
    # WHAT: 完成结果报告；HOW: 闭合标准输出命令组；WHY: EXIT 钩子接着回收临时文件。
}
