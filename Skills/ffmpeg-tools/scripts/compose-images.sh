#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 用 env 查找 PATH 中的 Bash；WHY: macOS 系统 Bash 与 Linux 可运行相同的脚本。

# 先把每张图放进同样大的单元格，再交给 FFmpeg 拼版。网格用整数像素坐标，因此第三行、第三列之后也能定位。

# WHAT: 启用脚本错误检查；HOW: 打开 errexit、nounset 和 pipefail；WHY: 工具失败或变量未赋值时，不发布不完整的拼图。
set -euo pipefail

# shellcheck source=media-common.sh disable=SC1091
# WHAT: 加载公共媒体函数；HOW: 从 BASH_SOURCE 的目录加载同级脚本；WHY: 从任意工作目录调用都能访问图片收集、参数检查和无覆盖发布函数。
source "$(dirname -- "${BASH_SOURCE[0]}")/media-common.sh"

# WHAT: 提供拼接命令的帮助；HOW: 将选项文本封装在 usage 函数中；WHY: 调用者查询参数时无需先准备图片或 FFmpeg。
usage() {
    # L1 WHAT: 打开帮助文本块；HOW: 用单引号保护 HERE 文档的定界符；WHY: 文本应按原样打印。
    # L2 WHAT: 说明入口及路径参数；HOW: 给出最短调用形式及可追加的输入；WHY: 用户可混传文件、目录和列表。
    # L4 WHAT: 说明三种拼接方向；HOW: 列出网格、横排和竖排模式；WHY: 默认网格适合多张图片。
    # L5 WHAT: 说明网格列数；HOW: 列出 --cols 及默认值；WHY: 网格布局需要知道每行最多放几张图。
    # L6 WHAT: 说明指定单元格的写法；HOW: 给出宽乘高的参数格式；WHY: 省略时会自动使用最大宽高。
    # L7 WHAT: 说明缩放模式；HOW: 列出不缩放和等比缩小两个值；WHY: 当原图大于单元格时用户可主动选择缩小。
    # L8 WHAT: 说明三种压缩级别策略；HOW: 提供默认压缩、最高质量和大小匹配选择；WHY: 内容质量与目标大小可由用户取舍。
    # L9 WHAT: 提示 JPEG 质量的范围；HOW: 写明一到三十一与方向；WHY: 数值越小画质越高。
    # L10 WHAT: 说明背景选项；HOW: 写明填充使用的默认黑色；WHY: 补边和网格空位用相同背景。
    # L11 WHAT: 说明输出路径；HOW: 提示默认目录和带时间戳的名称；WHY: 用户可以自行指定完整文件名。
    # L12 WHAT: 说明查看帮助的选项；HOW: 给出长短两个写法；WHY: 命令行使用习惯保持兼容。
    # L13 WHAT: 关闭帮助文本块；HOW: 在行首放置匹配定界符；WHY: 后续 Shell 代码不属于帮助输出。
    cat <<'HELP'
Usage: compose-images.sh [options] <image_or_dir> [image_or_dir ...]

  --mode <grid|h|v>           网格、横排或竖排，默认 grid
  --cols <N>                  每行的网格列数，默认 2
  --cell <WxH>                单元格宽和高，默认用输入的最大宽高
  --resize <none|contain>     不缩放或等比缩小到单元格，默认 none
  --compress <on|off|match>   默认压缩、最高质量或尽量匹配输入大小，默认 on
  --jpg-quality <1-31>        JPEG 质量，数值越小画质越高，默认 3
  --bg <color>                填充背景色，默认 black
  --output <path>             输出路径，默认桌面上的带时间戳的 PNG
  -h, --help                  显示帮助
HELP
    # WHAT: 完成帮助定义；HOW: 闭合函数；WHY: 参数解析时可直接调用帮助函数。
}

# WHAT: 初始化拼接默认配置；HOW: 写入布局、默认列数、尺寸、缩放、压缩、质量和背景变量；WHY: 没有显式选项的用法还保持常用行为。
MODE=grid COLS=2 CELL='' RESIZE_MODE=none COMPRESS_MODE=on JPG_QUALITY=3 BACKGROUND=black
# WHAT: 准备默认输出文件；HOW: 把带日期和秒数的 PNG 名称放到桌面路径下；WHY: 简单拼接可省略 --output。
OUTPUT="$HOME/Desktop/hl_$(date +%yY%mM%dD%Ss).png"
# WHAT: 清空要收集的位置参数；HOW: 初始化 Bash 数组；WHY: 带空格和逗号的用户参数保持完整。
ARGS=()

# WHAT: 逐项读取命令行；HOW: 在参数个数大于零时循环；WHY: 可以处理任意数量的位置参数和选项。
while (($# > 0)); do
    # WHAT: 决定当前参数的用途；HOW: 将首项匹配到允许的选项或位置参数分支；WHY: 参数解析需要拒绝拼错的选项。
    case "$1" in
        # WHAT: 识别拼接布局选项；HOW: 匹配完整的 --mode 名称；WHY: 用户可在三种布局间选择。
        --mode)
            # WHAT: 指定布局值的接收变量；HOW: 记录固定变量名 MODE；WHY: 循环尾部直接为此变量赋值。
            OPTION_VAR=MODE
            # WHAT: 完成布局选项识别；HOW: 结束当前模式；WHY: 下方统一读取选项的值。
            ;;
        # WHAT: 识别列数选项；HOW: 匹配完整的 --cols 名称；WHY: 网格的列数由此配置决定。
        --cols)
            # WHAT: 指定列数值的接收变量；HOW: 使用固定的 COLS 变量名；WHY: 后续验证正整数后用于算列号。
            OPTION_VAR=COLS
            # WHAT: 完成列数选项识别；HOW: 结束当前模式；WHY: 列数与其他带值选项使用相同的消费逻辑。
            ;;
        # WHAT: 识别单元格尺寸选项；HOW: 匹配完整的 --cell 名称；WHY: 手工网格可以指定每格的宽和高。
        --cell)
            # WHAT: 选出保存原始尺寸的变量；HOW: 把 OPTION_VAR 设为 CELL；WHY: 此值要验证格式后再拆成宽高。
            OPTION_VAR=CELL
            # WHAT: 完成尺寸选项识别；HOW: 结束当前分支；WHY: 剩余处理由循环底部统一完成。
            ;;
        # WHAT: 识别缩放选项；HOW: 匹配 --resize；WHY: 用户能够选择是否等比缩小大图片。
        --resize)
            # WHAT: 选出缩放设置变量；HOW: 使用固定名称 RESIZE_MODE；WHY: 由此确定每张图的缩放滤镜。
            OPTION_VAR=RESIZE_MODE
            # WHAT: 完成缩放选项识别；HOW: 结束当前分支；WHY: 实际枚举值稍后统一校验。
            ;;
        # WHAT: 识别压缩选项；HOW: 匹配 --compress；WHY: 同一布局支持几种不同的文件输出策略。
        --compress)
            # WHAT: 选出压缩设置变量；HOW: 使用固定名称 COMPRESS_MODE；WHY: 编码阶段会根据它选择处理路线。
            OPTION_VAR=COMPRESS_MODE
            # WHAT: 完成压缩选项识别；HOW: 结束当前分支；WHY: 用户值统一从第二参数读取。
            ;;
        # WHAT: 识别 JPEG 质量选项；HOW: 匹配 --jpg-quality；WHY: 图像的尺寸不等于 JPEG 品质。
        --jpg-quality)
            # WHAT: 选出 JPEG 质量变量；HOW: 指定 JPG_QUALITY 接收原始文本；WHY: 之后需要验证编码器接受的整数范围。
            OPTION_VAR=JPG_QUALITY
            # WHAT: 完成 JPEG 质量选项识别；HOW: 结束当前分支；WHY: 质量只在对应的 JPEG 编码路径使用。
            ;;
        # WHAT: 识别背景颜色选项；HOW: 匹配 --bg；WHY: 边缘填充与网格空位都需要颜色值。
        --bg)
            # WHAT: 选出背景色变量；HOW: 使用 BACKGROUND 保存原始参数；WHY: 拼入滤镜之前需要做颜色检查。
            OPTION_VAR=BACKGROUND
            # WHAT: 完成背景选项识别；HOW: 结束当前分支；WHY: 背景色值和其他参数不会混用。
            ;;
        # WHAT: 识别输出路径选项；HOW: 匹配 --output；WHY: 用户可覆盖自动生成的默认路径设置。
        --output)
            # WHAT: 选出输出路径变量；HOW: 使用固定名称 OUTPUT；WHY: 稍后会据此确定文件类型与发布路径。
            OPTION_VAR=OUTPUT
            # WHAT: 完成输出选项识别；HOW: 结束当前分支；WHY: 选项路径会在循环尾部原样保存。
            ;;
        # WHAT: 识别帮助请求；HOW: 兼容 -h 和 --help；WHY: 查询用法时无需媒体输入。
        -h | --help)
            # WHAT: 打印拼接帮助；HOW: 调用 usage；WHY: 告诉调用者如何传文件和选项。
            usage
            # WHAT: 正常结束帮助查询；HOW: 以零退出脚本；WHY: 此次没有生成拼图的意图。
            exit 0
            # WHAT: 完成帮助分支；HOW: 终止当前模式；WHY: case 中每一项都有明确边界。
            ;;
        # WHAT: 识别选项终止符；HOW: 匹配单独一个双短横线；WHY: 后面可输入以连字符开头的图片路径。
        --)
            # WHAT: 移除分隔符参数；HOW: 只移动一次；WHY: 分隔符自身不会被当成路径。
            shift
            # WHAT: 保存后续所有原始输入；HOW: 以独立数组元素追加各个参数；WHY: 不再对后续位置参数执行选项判断。
            ARGS+=("$@")
            # WHAT: 完成选项消费；HOW: 跳出 while 循环；WHY: 剩余参数已全部进入路径数组。
            break
            # WHAT: 关闭终止符分支；HOW: 结束当前模式；WHY: 未遇到终止符时还可以处理其他参数。
            ;;
        # WHAT: 找出未知选项；HOW: 匹配剩余以短横线开头的输入；WHY: 无效选项不可静默退回默认设置。
        -*)
            # WHAT: 拒绝未知选项；HOW: 报告用户实际传入的参数；WHY: 有助于纠正拼写或用法。
            media_error "Unknown option: $1"
            # WHAT: 完成未知选项分支；HOW: 关闭该模式；WHY: 最后一个分支只接收普通路径参数。
            ;;
        # WHAT: 读取普通位置参数；HOW: 用兜底分支接收文件、目录或逗号列表；WHY: 先保留用户提供的位置顺序。
        *)
            # WHAT: 保存完整的位置参数；HOW: 将首项作为一个数组元素追加；WHY: 路径中的空格不能被拆成参数。
            ARGS+=("$1")
            # WHAT: 移除已保存的位置参数；HOW: 将参数指针向后移一项；WHY: 下一轮可直接处理下一个输入。
            shift
            # WHAT: 开始下一轮解析；HOW: 用 continue 跳过带值选项逻辑；WHY: 普通位置参数不需要附带值。
            continue
            # WHAT: 完成位置参数分支；HOW: 关闭最后一项；WHY: 首参数到此已经正确分类。
            ;;
            # WHAT: 完成当前参数的类型判断；HOW: 闭合 case；WHY: 走到这里的分支都是明确指定的带值选项。
    esac
    # WHAT: 确认当前选项的值存在；HOW: 用公共函数检查第二项；WHY: 参数末尾的缺值应得到清楚提示。
    media_require_value "$@"
    # WHAT: 写入选项值；HOW: 用 printf -v 写到分支指定的固定变量名；WHY: 可共用赋值逻辑，且不执行用户输入文本。
    printf -v "$OPTION_VAR" '%s' "$2"
    # WHAT: 移除已使用的选项和值；HOW: 向后移动两项；WHY: 用户的路径和其他选项保持原先顺序。
    shift 2
    # WHAT: 完成所有命令行参数解析；HOW: 闭合循环；WHY: 可根据最终配置核对媒体布局。
done

# WHAT: 拒绝缺少输入路径；HOW: 要求位置参数数组非空；WHY: 避免空列表被交给输入展开和拼接步骤。
((${#ARGS[@]} > 0)) || media_error 'Provide at least one image path or directory.'
# WHAT: 校验拼接布局；HOW: 限定模式为 grid、h 或 v；WHY: 这三种布局有各自的 FFmpeg 滤镜。
[[ "$MODE" =~ ^(grid|h|v)$ ]] || media_error '--mode must be grid, h, or v.'
# WHAT: 读取网格列数；HOW: 校验十进制格式并保存转换后的整数；WHY: 前导零不会影响取余和除法。
media_read_number "$COLS" || media_error '--cols must be a positive integer.'
# WHAT: 保存用于布局计算的列数；HOW: 从公共函数的结果变量取出数值；WHY: 网格坐标不使用原始参数文本。
COLS="$MEDIA_NUMBER"
# WHAT: 拒绝没有列的网格；HOW: 确认列数至少为一；WHY: 计算行号时列数同时是除数。
((COLS > 0)) || media_error '--cols must be a positive integer.'
# WHAT: 检查指定的缩放模式；HOW: 只接受 none 或 contain；WHY: 任何模式都必须有明确的尺寸处理规则。
[[ "$RESIZE_MODE" == none || "$RESIZE_MODE" == contain ]] || media_error '--resize must be none or contain.'
# WHAT: 检查指定的压缩策略；HOW: 限定 on、off、match 三项；WHY: 拼接阶段将据此选择编码参数。
[[ "$COMPRESS_MODE" =~ ^(on|off|match)$ ]] || media_error '--compress must be on, off, or match.'
# WHAT: 读取 JPEG 的质量值；HOW: 对用户文本做十进制整数检查；WHY: 编码器参数不能是空值或其他表达式。
media_read_number "$JPG_QUALITY" || media_error '--jpg-quality must be an integer in [1, 31].'
# WHAT: 保存已校验的 JPEG 质量数字；HOW: 读取公共数字转换结果；WHY: 各编码分支都可以安全地传给 FFmpeg。
JPG_QUALITY="$MEDIA_NUMBER"
# WHAT: 限制 JPEG 质量范围；HOW: 使用整数比较核对一至三十一；WHY: 该范围与脚本原有质量参数兼容。
((JPG_QUALITY >= 1 && JPG_QUALITY <= 31)) || media_error '--jpg-quality must be an integer in [1, 31].'
# WHAT: 规范化背景色；HOW: 通过公共色彩函数验证格式；WHY: 用户颜色会被拼入 pad 和 xstack 滤镜。
media_read_color "$BACKGROUND"
# WHAT: 确认 FFmpeg 可用；HOW: 在 PATH 中查找执行文件；WHY: 拼接与编码依赖 FFmpeg。
media_require ffmpeg
# WHAT: 确认 FFprobe 可用；HOW: 在 PATH 中查找媒体探测工具；WHY: 自动单元格及尺寸校验需要读取输入宽高。
media_require ffprobe
# WHAT: 按输入顺序收集图片；HOW: 展开目录和逗号列表并筛选后缀；WHY: 每张图片的位置对应其被收集的顺序。
media_collect_images "${ARGS[@]}"
# WHAT: 确认至少有两张图片；HOW: 读取收集结果的数组长度并检查；WHY: 拼接需要两个或更多的输入。
COUNT="${#MEDIA_IMAGES[@]}"
# WHAT: 拒绝图片数量不足；HOW: 当计数小于二时报告实际数量；WHY: 无效路径等原因可能导致候选图片被跳过。
((COUNT >= 2)) || media_error "Need at least 2 valid images. Found: $COUNT"

# WHAT: 初始化宽度、高度和总像素测量；HOW: 把累积变量置零；WHY: 每次扫描图片可更新最大宽高和原图像素量。
MAX_WIDTH=0 MAX_HEIGHT=0 TOTAL_PIXELS=0
# WHAT: 准备每张图的尺寸列表；HOW: 初始化宽、高两个索引数组；WHY: 固定单元格模式可能需要提示哪张图片超出尺寸。
WIDTHS=() HEIGHTS=()
# WHAT: 逐张检查图片尺寸；HOW: 遍历图片数组的数字下标；WHY: 同一索引统一用于尺寸、文件路径与拼接位置。
for index in "${!MEDIA_IMAGES[@]}"; do
    # WHAT: 读取当前图片宽和高；HOW: 让 ffprobe 从单图输入返回一个宽乘高的记录；WHY: 用单文件模式防止带百分号的文件名被当成图像序列。
    size=$(ffprobe -v error -protocol_whitelist file -f image2 -pattern_type none -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "${MEDIA_IMAGES[$index]}") || media_error "Cannot read image dimensions: ${MEDIA_IMAGES[$index]}"
    # WHAT: 校验 FFprobe 的尺寸；HOW: 要求宽与高均为不带符号的正整数；WHY: 损坏图片的零像素尺寸无法用于滤镜。
    [[ "$size" =~ ^[1-9][0-9]*x[1-9][0-9]*$ ]] || media_error "Invalid image dimensions: ${MEDIA_IMAGES[$index]}"
    # WHAT: 从探测值拆出宽和高；HOW: 分别提取分隔符 x 两侧数字；WHY: 可直接用于计算最大尺寸和像素量。
    width="${size%x*}" height="${size#*x}"
    # WHAT: 记住当前图的尺寸；HOW: 将宽高写到和图片相同的数组位置；WHY: 若单元格过小，可以指出具体文件。
    WIDTHS[index]="$width" HEIGHTS[index]="$height"
    # WHAT: 更新最大图片宽度；HOW: 比较当前图与已有最大值；WHY: 自动单元格要能容纳任意图片宽度。
    if ((width > MAX_WIDTH)); then
        # WHAT: 保存较宽的测量值；HOW: 更新 MAX_WIDTH；WHY: 后续图片可能需要同样宽的填充画布。
        MAX_WIDTH="$width"
    # WHAT: 完成宽度比较；HOW: 闭合 if；WHY: 高度使用独立的最大值。
    fi
    # WHAT: 更新最大图片高度；HOW: 比较当前图与已有最大值；WHY: 自动单元格要能容纳任意图片高度。
    if ((height > MAX_HEIGHT)); then
        # WHAT: 保存较高的测量值；HOW: 更新 MAX_HEIGHT；WHY: 横图和竖图可以共同决定不同的边长。
        MAX_HEIGHT="$height"
    # WHAT: 完成高度比较；HOW: 闭合 if；WHY: 可以独立累加本图像素数。
    fi
    # WHAT: 累计所有输入的像素量；HOW: 将本图宽和高的乘积加入总量；WHY: JPEG 匹配模式使用像素比例估计目标大小。
    TOTAL_PIXELS=$((TOTAL_PIXELS + width * height))
    # WHAT: 完成所有图片的尺寸探测；HOW: 闭合 for；WHY: 此时最大尺寸可以用来初始化单元格。
done

# WHAT: 设置自动单元格宽高；HOW: 使用收集到的最大宽度和高度；WHY: 未指定 --cell 时保留每张图片原始大小。
CELL_WIDTH="$MAX_WIDTH" CELL_HEIGHT="$MAX_HEIGHT"
# WHAT: 处理手工指定的单元格尺寸；HOW: 仅当 CELL 有内容时解析宽高；WHY: 默认尺寸允许用户省略该选项。
if [[ -n "$CELL" ]]; then
    # WHAT: 检查尺寸的完整格式；HOW: 要求两个数字片段以小写字母 x 分开；WHY: 避免把其他分隔字符传入 FFmpeg。
    [[ "$CELL" =~ ^[0-9]+x[0-9]+$ ]] || media_error '--cell must be in WxH format, e.g. 1280x720.'
    # WHAT: 转换单元格宽度；HOW: 只将第一个数字片段交给十进制转换函数；WHY: 防止越界或前导零造成错误计算。
    media_read_number "${CELL%x*}" || media_error 'Invalid --cell width.'
    # WHAT: 保存单元格宽度；HOW: 将转换结果复制到 CELL_WIDTH；WHY: 下一次解析会重用公共数字变量。
    CELL_WIDTH="$MEDIA_NUMBER"
    # WHAT: 转换单元格高度；HOW: 将 x 后面的数字交给同一转换函数；WHY: 两条边需要遵守相同格式约束。
    media_read_number "${CELL#*x}" || media_error 'Invalid --cell height.'
    # WHAT: 保存单元格高度；HOW: 将转换结果复制到 CELL_HEIGHT；WHY: 下面可以同时检查两条边的长度。
    CELL_HEIGHT="$MEDIA_NUMBER"
    # WHAT: 要求单元格宽高都为正数；HOW: 拒绝任一条边为零；WHY: 没有面积的单元格无法生成图像。
    ((CELL_WIDTH > 0 && CELL_HEIGHT > 0)) || media_error '--cell width and height must be positive.'
# WHAT: 完成单元格计算；HOW: 闭合 if；WHY: 滤镜可用同一组确定的尺寸拼接图片。
fi

# WHAT: 准备拼接滤镜和输入数组；HOW: 初始化来自 FFmpeg 的输入选项、各格滤镜、输出标签和坐标记录；WHY: 可用结构化参数传入每个图片文件和单独的滤镜图。
INPUT_FLAGS=() FILTER='' STACK_INPUTS='' LAYOUT=''
# WHAT: 初始化可选的缩放滤镜；HOW: 默认设为空字符串；WHY: none 模式只居中填充，不缩放输入像素。
SCALE=''
# WHAT: 查找等比缩小模式；HOW: 在 contain 时生成比例表达式；WHY: 小的图片留在原始尺寸，过大的图片才缩小。
if [[ "$RESIZE_MODE" == contain ]]; then
    # WHAT: 构造等比且不放大的缩放规则；HOW: 取一及宽高限制比例中的最小值，并保证像素尺寸至少为一；WHY: 细长图片缩小后仍有可见像素且完整留在格内。
    SCALE="scale=w='max(1,iw*min(1,min(${CELL_WIDTH}/iw,${CELL_HEIGHT}/ih)))':h='max(1,ih*min(1,min(${CELL_WIDTH}/iw,${CELL_HEIGHT}/ih)))',"
# WHAT: 完成缩放滤镜构造；HOW: 闭合 if；WHY: 后续各输入共用同一个缩放前缀。
fi
# WHAT: 为每张图建立单元格和位置；HOW: 用数组索引创建 FFmpeg 输入、滤镜标签和整数坐标；WHY: 输入顺序必须与画布上的位置相对应。
for index in "${!MEDIA_IMAGES[@]}"; do
    # WHAT: 在不缩放模式检查图片能否装入单元格；HOW: 仅在 none 时对其宽高和格子宽高做比较；WHY: 宽或高超出都会使无裁切填充无法完成。
    if [[ "$RESIZE_MODE" == none ]] && ((WIDTHS[index] > CELL_WIDTH || HEIGHTS[index] > CELL_HEIGHT)); then
        # WHAT: 报告超出的具体图片；HOW: 带路径和输入输出尺寸提示放大单元格或使用 contain；WHY: 用户可以按明确信息选择处理方式。
        media_error "Input larger than --cell with --resize none: ${MEDIA_IMAGES[$index]} (${WIDTHS[$index]}x${HEIGHTS[$index]}) > ${CELL_WIDTH}x${CELL_HEIGHT}. Use a larger --cell or set --resize contain."
    # WHAT: 完成本图的尺寸预检查；HOW: 闭合 if；WHY: 允许的图片可安全加入滤镜图。
    fi
    # WHAT: 向 FFmpeg 添加一张单图输入；HOW: 使用图片解复用器、关闭序列解析并限定本地协议；WHY: 带空格、百分号和逗号的图片以单独文件读取。
    INPUT_FLAGS+=(-protocol_whitelist file -f image2 -pattern_type none -i "${MEDIA_IMAGES[$index]}")
    # WHAT: 将当前图片转换成同规格的单元格；HOW: 可选缩放后统一为 RGBA，按宽高差将图放在中央并填补背景；WHY: 各格需要格式及尺寸一致，且奇数尺寸也要保持精确。
    FILTER+="[${index}:v:0]${SCALE}format=rgba,pad=${CELL_WIDTH}:${CELL_HEIGHT}:(ow-iw)/2:(oh-ih)/2:color=${MEDIA_COLOR},setsar=1[v${index}];"
    # WHAT: 收集当前单元格的输出标签；HOW: 追加方括号里的编号标签；WHY: 后续的拼接滤镜依次接收这些输出流。
    STACK_INPUTS+="[v${index}]"
    # WHAT: 计算当前格子的行列编号；HOW: 用索引对列数取余得列号，用整除得行号；WHY: 一行装满后列号回到零且行号加一。
    col=$((index % COLS)) row=$((index / COLS))
    # WHAT: 根据行列编号算出横纵像素坐标；HOW: 各自乘以单元格宽高；WHY: xstack 需要整数坐标且不支持用 2*w0 写乘法。
    x=$((col * CELL_WIDTH)) y=$((row * CELL_HEIGHT))
    # WHAT: 追加一个网格位置；HOW: 以竖线分隔位置并用下划线分隔同一格的横纵坐标；WHY: xstack 能逐项读出三行三列或更大的布局。
    LAYOUT+="${LAYOUT:+|}${x}_${y}"
    # WHAT: 完成所有拼接输入；HOW: 闭合 for；WHY: 下一步只需要挑选最终的排列方式。
done
# WHAT: 选择最后的拼接滤镜；HOW: 按用户指定的模式配置网格、横排或竖排；WHY: 所有单元格用同一份预处理结果。
case "$MODE" in
    # WHAT: 选择横向排列；HOW: 匹配 h 模式；WHY: 需要生成只有一行的拼图。
    h)
        # WHAT: 添加横向堆叠滤镜；HOW: 用 hstack 拼接全部同高单元格；WHY: 拼图宽度随输入数增加。
        FILTER+="${STACK_INPUTS}hstack=inputs=${COUNT}[out]"
        # WHAT: 完成横排布局；HOW: 结束当前分支；WHY: 不同时添加其他拼接滤镜。
        ;;
    # WHAT: 选择纵向排列；HOW: 匹配 v 模式；WHY: 需要生成只有一列的拼图。
    v)
        # WHAT: 添加纵向堆叠滤镜；HOW: 用 vstack 拼接全部同宽单元格；WHY: 拼图高度随输入数增加。
        FILTER+="${STACK_INPUTS}vstack=inputs=${COUNT}[out]"
        # WHAT: 完成竖排布局；HOW: 结束当前分支；WHY: 输出标签统一留给编码阶段读取。
        ;;
    # WHAT: 选择网格排列；HOW: 匹配 grid 模式；WHY: 该模式允许最后一行有空位。
    grid)
        # WHAT: 指定网格格子与空白背景；HOW: 用 xstack 的 layout 指明各格坐标，用 fill 设置缺格区域；WHY: 最后一行没排满时空白颜色与单元格背景一致。
        FILTER+="${STACK_INPUTS}xstack=inputs=${COUNT}:layout=${LAYOUT}:fill=${MEDIA_COLOR}[out]"
        # WHAT: 完成网格布局；HOW: 结束当前模式；WHY: 只生成一个直接交给编码器的输出。
        ;;
        # WHAT: 完成输出滤镜图；HOW: 闭合 case；WHY: 后续模式仅控制压缩和打包方式。
esac

# WHAT: 读取用户选择的输出文件名；HOW: 从目标路径取出最后一段；WHY: 只根据文件名后缀选择编码器。
OUTPUT_NAME="${OUTPUT##*/}"
# WHAT: 确认目标含有扩展名；HOW: 检查文件名是否有点号；WHY: FFmpeg 需要扩展名判断默认输出格式。
[[ "$OUTPUT_NAME" == *.* ]] || media_error 'Output path must have a supported file extension.'
# WHAT: 规范化文件后缀；HOW: 提取最后的扩展名并以 C locale 转成小写；WHY: 大写 JPEG 与 PNG 也应走相同编码分支。
EXT=$(printf '%s' "${OUTPUT_NAME##*.}" | LC_ALL=C tr '[:upper:]' '[:lower:]')
# WHAT: 验证暂存文件的扩展名；HOW: 只允许常用的字母数字后缀；WHY: 私有输出名应由脚本完整控制。
[[ "$EXT" =~ ^[a-z0-9]+$ ]] || media_error 'Invalid output file extension.'
# WHAT: 定位拼接图片的目标；HOW: 把输出路径转换成绝对路径；WHY: 可在同一目标目录安全发布。
media_absolute_path "$OUTPUT"
# WHAT: 保存规范化后的目标路径；HOW: 把共享转换结果写回 OUTPUT；WHY: 之后其他路径计算不影响最终输出位置。
OUTPUT="$MEDIA_PATH"
# WHAT: 建立本次拼接的私有目录；HOW: 检查输出不存在并在同一父目录内创建临时工作区；WHY: 可同时处理压缩候选并避免覆盖别人的文件。
media_prepare_output "$OUTPUT"
# WHAT: 为完整拼图选择暂存文件名；HOW: 给工作区中的固定名字附加用户所选扩展名；WHY: 最终格式由真实编码决定，文件不会提前出现。
RESULT="$MEDIA_WORK_DIR/result.$EXT"

# WHAT: 调用 FFmpeg 生成拼图；HOW: 先应用完整的拼接滤镜，随后用调用方选定的参数编码一帧；WHY: 普通压缩与匹配压缩都共用同一份布局逻辑。
render_montage() {
    # WHAT: 保存当前要写入的路径；HOW: 用局部变量接收首参数；WHY: 剩余参数可以按原始顺序转交 FFmpeg。
    local destination="$1"
    # WHAT: 从参数列表取走输出路径；HOW: 将指针移过第一项；WHY: 后续 "$@" 只包含编码选项。
    shift
    # WHAT: 生成静态拼接图；HOW: 提供逐文件输入、单线程滤镜图、输出标签和编码选项；WHY: 错误时中断，路径空格不会破坏调用。
    ffmpeg -hide_banner -loglevel error -nostdin -xerror -y -filter_complex_threads 1 "${INPUT_FLAGS[@]}" -filter_complex "$FILTER" -map '[out]' -frames:v 1 "$@" "$destination"
    # WHAT: 完成拼图渲染；HOW: 闭合函数定义；WHY: 产物可供直接发布或进一步比较大小。
}

# WHAT: 找到最接近目标大小的编码；HOW: 先渲染无损拼图，再逐个比较压缩级别或 JPEG 质量；WHY: 不需要为每个候选重新读取和拼接原图。
render_matching_size() {
    # WHAT: 建立大小和候选跟踪变量；HOW: 设置目标字节初始值并准备暂存路径；WHY: 整个搜索过程始终在这个调用的私有目录完成。
    local input target=0 bytes level diff best_level best_diff=-1 best_bytes=0
    # WHAT: 定义候选图和无损拼图位置；HOW: 以私有目录构造两个不同的名字；WHY: 后续搜索时只需保存一个正在比较的候选。
    local base="$MEDIA_WORK_DIR/montage.png" candidate="$MEDIA_WORK_DIR/candidate.$EXT"
    # WHAT: 统计所有原图的字节数；HOW: 逐张读取文件长度并累加；WHY: 匹配模式的目标从输入媒体总大小确定。
    for input in "${MEDIA_IMAGES[@]}"; do
        # WHAT: 读取一张图的精确文件长度；HOW: 用 wc 计数字节的公共函数读取路径；WHY: 不依赖某个系统特有的 stat 参数。
        bytes=$(media_file_bytes "$input")
        # WHAT: 加入当前图的字节数；HOW: 将字节长度累加至匹配目标；WHY: 每张来源图都参与估计。
        target=$((target + bytes))
        # WHAT: 完成输入大小统计；HOW: 闭合 for；WHY: 可按输出格式解释目标尺寸。
    done
    # WHAT: 准备编码参数集合；HOW: 用数组记录编码器、质量选项名和上下限；WHY: 循环只改变当前要尝试的整数值。
    local -a encoding=(-c:v png -compression_level)
    # WHAT: 设置 PNG 默认搜索范围；HOW: 从零级遍历到九级；WHY: 该范围由 FFmpeg 的 PNG 编码器支持。
    local min=0 max=9
    # WHAT: 查找 JPEG 格式分支；HOW: 判断后缀为 jpg 或 jpeg；WHY: JPEG 用质量等级和按像素比例调整的目标。
    if [[ "$EXT" == jpg || "$EXT" == jpeg ]]; then
        # WHAT: 切换到 JPEG 质量参数；HOW: 选择 MJPEG 编码器和一到三十一的质量范围；WHY: JPEG 需要通过质量整数改变码流大小。
        encoding=(-c:v mjpeg -pix_fmt yuvj444p -q:v) min=1 max=31
        # WHAT: 按已用单元格像素数调整 JPEG 目标；HOW: 以单元格总像素除以所有原图像素数；WHY: 延续原命令对缩放与填充面积的大小估算。
        target=$((target * CELL_WIDTH * CELL_HEIGHT * COUNT / TOTAL_PIXELS))
    # WHAT: 完成各格式目标配置；HOW: 闭合 if；WHY: 两种格式都共享下面的绝对差值比较。
    fi
    # WHAT: 生成一张可重复编码的无损底图；HOW: 以快速压缩的 PNG 暂存一次拼接结果；WHY: 后续调节质量时布局和像素内容保持不变。
    render_montage "$base" -c:v png -compression_level 1 -update 1
    # WHAT: 遍历支持的压缩或质量等级；HOW: 从格式最小值循环到最大值；WHY: 文件大小与等级未必单调，逐项评估才能选出最接近的候选。
    for ((level = min; level <= max; level++)); do
        # WHAT: 编码当前质量的候选图；HOW: 读取同一张无损底图并覆盖仅本脚本拥有的临时候选；WHY: 输出文件从未在这一阶段被覆盖或公开。
        ffmpeg -hide_banner -loglevel error -nostdin -xerror -y -protocol_whitelist file -f image2 -pattern_type none -i "$base" -frames:v 1 "${encoding[@]}" "$level" -update 1 "$candidate"
        # WHAT: 测量候选的实际字节数；HOW: 读取 FFmpeg 生成的文件长度；WHY: 真实编码结果比对压缩率的猜测更准确。
        bytes=$(media_file_bytes "$candidate")
        # WHAT: 计算候选与目标的差值；HOW: 用文件字节数减去目标字节数；WHY: 小于目标或大于目标都按离目标的距离评估。
        diff=$((bytes - target))
        # WHAT: 判断差值是否为负数；HOW: 比较差值与零；WHY: 比较接近程度需要非负距离。
        if ((diff < 0)); then
            # WHAT: 得到差值的绝对值；HOW: 对负差值取相反数；WHY: 让两个方向的偏离具备相同权重。
            diff=$((-diff))
        # WHAT: 完成绝对差值计算；HOW: 闭合 if；WHY: 现在可直接与先前最佳候选的距离比较。
        fi
        # WHAT: 选择首个或更接近的候选；HOW: 只在未选取或目标差值减小时保存；WHY: 各次同差值时沿用先选参数，结果更稳定。
        if ((best_diff < 0 || diff < best_diff)); then
            # WHAT: 保存该候选的等级和大小；HOW: 同时更新最佳距离、质量和字节记录；WHY: 后续候选与同一组最佳结果比较。
            best_diff="$diff" best_level="$level" best_bytes="$bytes"
            # WHAT: 暂存当前最佳文件；HOW: 在工作目录里把候选移动为结果名；WHY: 下一次编码不会销毁已经找到的最佳文件。
            mv -f -- "$candidate" "$RESULT"
        # WHAT: 完成一次候选选择；HOW: 闭合 if；WHY: 仅最佳文件会保留到最终发布。
        fi
        # WHAT: 完成所有候选的比较；HOW: 闭合 for；WHY: 剩下的是与目标字节数最接近的文件。
    done
    # WHAT: 报告匹配到的压缩或质量值；HOW: 将实际大小、参数和目标大小写到标准错误；WHY: 内容决定压缩率，用户可看到真实差距。
    printf '[INFO] Match picked level=%d, output=%d bytes, target=%d bytes.\n' "$best_level" "$best_bytes" "$target" >&2
    # WHAT: 完成大小匹配；HOW: 闭合函数定义；WHY: 最佳结果可交给无覆盖发布函数。
}

# WHAT: 依据格式和压缩模式选择编码流程；HOW: 匹配扩展名与压缩模式拼成的组合；WHY: PNG、JPEG 和其他 FFmpeg 格式使用不同的参数。
case "$EXT:$COMPRESS_MODE" in
    # WHAT: 识别支持匹配大小的格式；HOW: 选择处于 match 模式的 PNG 或 JPEG；WHY: 仅这两类有脚本定义的完整搜索范围。
    png:match | jpg:match | jpeg:match)
        # WHAT: 生成大小最佳匹配的结果；HOW: 调用候选筛选函数；WHY: 用户要求尽可能接近估算目标。
        render_matching_size
        # WHAT: 完成匹配编码分支；HOW: 结束当前模式；WHY: 结果已统一留在暂存路径。
        ;;
    # WHAT: 识别常规 PNG 压缩；HOW: 匹配 PNG 文件与 on 模式；WHY: 可用标准无损压缩减少文件大小。
    png:on)
        # WHAT: 以正常压缩级别编码 PNG；HOW: 使用 PNG 编码器和级别六；WHY: 保留像素质量且压缩时间适中。
        render_montage "$RESULT" -c:v png -compression_level 6 -update 1
        # WHAT: 完成常规 PNG 分支；HOW: 结束当前编码项；WHY: 不再套用其他输出参数。
        ;;
    # WHAT: 识别关闭 PNG 压缩的请求；HOW: 匹配 PNG 文件和 off 模式；WHY: 希望尽量省掉压缩处理。
    png:off)
        # WHAT: 保存低压缩开销的无损 PNG；HOW: 使用 PNG 编码器和级别零；WHY: 不执行常规大小压缩，图像仍可无损读取。
        render_montage "$RESULT" -c:v png -compression_level 0 -update 1
        # WHAT: 完成关闭 PNG 压缩的分支；HOW: 结束当前编码项；WHY: 产物已保存在最终暂存路径。
        ;;
    # WHAT: 识别非匹配模式的 JPEG 输出；HOW: 判断文件后缀和 on、off 模式；WHY: 该流程按请求的质量生成单一结果。
    jpg:* | jpeg:*)
        # WHAT: 判断用户是否请求关闭压缩的最高 JPEG 质量；HOW: 匹配 off 模式；WHY: JPEG 最高质量应优先于默认质量参数。
        if [[ "$COMPRESS_MODE" == off ]]; then
            # WHAT: 选择 JPEG 的最高质量；HOW: 把质量值设为一；WHY: 该选项保留旧的高质量 JPEG 行为。
            JPG_QUALITY=1
        # WHAT: 完成 JPEG 品质选择；HOW: 闭合 if；WHY: 两种模式都使用同一个 JPEG 编码调用。
        fi
        # WHAT: 按确定质量编码 JPEG；HOW: 指定 MJPEG 编码器及质量值；WHY: 普通质量由用户控制且不需要多次编码。
        render_montage "$RESULT" -c:v mjpeg -pix_fmt yuvj444p -q:v "$JPG_QUALITY" -update 1
        # WHAT: 完成 JPEG 编码流程；HOW: 关闭当前模式；WHY: 后续仅依扩展名提示 JPEG 有损特性。
        ;;
    # WHAT: 处理其他文件后缀；HOW: 将没有专门配置的格式交给 FFmpeg 默认推断；WHY: 原命令允许输出 FFmpeg 支持的其他格式。
    *)
        # WHAT: 检查是否指定了未专门支持的匹配模式；HOW: 对比传入的压缩模式；WHY: 默认编码不会做大小搜索。
        if [[ "$COMPRESS_MODE" == match ]]; then
            # WHAT: 说明此格式采用默认设置；HOW: 将带目标扩展名的提示写到标准错误；WHY: 调用者能知道匹配大小仅支持 PNG 与 JPEG。
            printf '[WARN] Using the default encoding for .%s. Match supports PNG and JPEG.\n' "$EXT" >&2
        # WHAT: 完成匹配提示判断；HOW: 闭合 if；WHY: 默认编码仍会尝试生成用户请求的格式。
        fi
        # WHAT: 生成 FFmpeg 自动选择的媒体格式；HOW: 只提供带扩展名的暂存路径；WHY: 扩展名决定默认编码器和封装器。
        render_montage "$RESULT"
        # WHAT: 完成默认输出分支；HOW: 结束这一项；WHY: 编码结果统一发布。
        ;;
        # WHAT: 完成全部编码路径；HOW: 闭合 case；WHY: 成功时 RESULT 指向唯一的目标产物。
esac
# WHAT: 在 JPEG 情况下提示有损压缩；HOW: 判断 JPEG 文件后缀后输出标准错误提示；WHY: 即使选最高质量，JPEG 仍有量化损失。
if [[ "$EXT" == jpg || "$EXT" == jpeg ]]; then
    # WHAT: 提示 JPEG 结果的质量特性；HOW: 打印有损格式说明并给出无损格式名；WHY: 用户可据此判断打印或存档需求。
    printf '[WARN] JPEG is lossy. PNG preserves pixels losslessly.\n' >&2
# WHAT: 完成输出格式提示；HOW: 闭合 if；WHY: PNG 和其他结果不需要这条 JPEG 专属提示。
fi
# WHAT: 发布拼接结果；HOW: 通过无覆盖方式链接已完成的暂存文件；WHY: 现有文件和输入都不会被替换。
media_publish "$RESULT" "$OUTPUT"
# WHAT: 报告拼图位置；HOW: 把最终绝对路径写到标准输出；WHY: 网页与命令行调用者可定位生成的文件。
printf '[OK] Image montage saved: %s\n' "$OUTPUT"
