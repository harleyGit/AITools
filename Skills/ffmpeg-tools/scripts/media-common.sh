#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 通过 env 查找 PATH 中的 Bash；WHY: macOS 系统 Bash 与 Linux 都能加载本文件。

# WHAT: 识别从终端直接运行公共脚本；HOW: 比较 BASH_SOURCE 的首项和 Bash 的入口路径；WHY: 被其他脚本加载时只提供函数，直接执行时给用户指明入口。
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    # WHAT: 显示公共脚本的帮助；HOW: 用固定文案列出图片拼接、PDF 和视频入口；WHY: 直接运行或传入 --help 时都可找到真正执行任务的命令。
    printf '%s\n' '用法：media-common.sh --help' '这是 FFmpeg 工具的公共 Shell 库。可运行 compose-images.sh、images-to-a4-pdf.sh 或 download-video.sh，并用各自的 --help 查看参数。'
    # WHAT: 结束直接执行；HOW: 用状态零退出帮助入口；WHY: 查询帮助时无需创建临时目录或处理媒体。
    exit 0
# WHAT: 完成直接执行检查；HOW: 闭合 if；WHY: 通过 source 加载时继续安静地定义函数。
fi

# WHAT: 统一报告媒体处理错误；HOW: 接收一条消息并用固定格式输出；WHY: 命令失败时调用者可以看到具体原因。
media_error() {
    # WHAT: 提示失败原因；HOW: 将消息作为 printf 的字符串参数写到标准错误；WHY: 路径中的百分号不会被解释成格式指令。
    printf '[ERROR] %s\n' "$1" >&2
    # WHAT: 终止当前处理；HOW: 以退出码一结束脚本；WHY: 上层不能把失败当成有效媒体产物。
    exit 1
    # WHAT: 结束统一错误处理；HOW: 闭合函数定义；WHY: 后续函数可直接调用此错误出口。
}

# WHAT: 检查一项运行依赖；HOW: 接收调用方需要的命令名；WHY: 每条处理路线只要求实际用到的工具。
media_require() {
    # WHAT: 确认命令可执行；HOW: 用 command -v 查找 PATH 并在找不到时报告；WHY: 让用户知道缺少哪个工具。
    command -v "$1" >/dev/null 2>&1 || media_error "Missing required command: $1"
    # WHAT: 结束依赖检查；HOW: 闭合函数定义；WHY: 找到工具时控制权交还给调用方。
}

# WHAT: 确认带值的选项给了值；HOW: 接收当前未消费的参数；WHY: 缺值时能在 shift 移除参数之前定位到选项名。
media_require_value() {
    # WHAT: 验证当前选项值；HOW: 检查第二项存在、非空且没有长选项前缀；WHY: 避免把下一个长选项误当成此处的值。
    [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || media_error "$1 requires a value."
    # WHAT: 结束选项值检查；HOW: 闭合函数定义；WHY: 参数的取值范围仍由各入口核对。
}

# WHAT: 把路径转成绝对路径；HOW: 根据绝对路径、用户目录或当前目录分支赋值；WHY: 路径传给工具时不会被识别为选项或协议。
media_absolute_path() {
    # WHAT: 区分路径写法；HOW: 用 case 检查参数开头；WHY: 只需要对相对路径和字面的当前用户目录补前缀。
    case "$1" in
        # WHAT: 处理已有根目录的路径；HOW: 匹配斜杠开头的路径；WHY: 绝对路径已可以独立于当前目录使用。
        /*)
            # WHAT: 保留绝对路径；HOW: 直接赋给共享结果变量；WHY: 原样保留路径中的空格和换行。
            MEDIA_PATH="$1"
            # WHAT: 完成绝对路径分支；HOW: 终止这一项模式；WHY: 同一路径只解析一次。
            ;;
        # WHAT: 处理被引用的当前用户主目录；HOW: 匹配字面波浪号和后续路径；WHY: 引号中的波浪号需要由入口显式展开。
        \~ | \~/*)
            # WHAT: 展开用户目录；HOW: 用 HOME 拼接去掉首字符的后缀；WHY: 保持文件名其余部分原样传入。
            MEDIA_PATH="$HOME${1:1}"
            # WHAT: 完成用户目录分支；HOW: 终止当前模式；WHY: 用户目录路径无需再拼接工作目录。
            ;;
        # WHAT: 处理普通相对路径；HOW: 用通配分支接收其余参数；WHY: 相对路径应以调用者当前目录为基准。
        *)
            # WHAT: 固定相对路径的起点；HOW: 在参数前拼接当前目录和斜杠；WHY: 工具读取的路径不依赖后续的工作目录变化。
            MEDIA_PATH="$PWD/$1"
            # WHAT: 完成相对路径分支；HOW: 结束通配项；WHY: 路径解析只有一个来源分支。
            ;;
            # WHAT: 完成路径选择；HOW: 闭合 case；WHY: 每次调用都会产生一个绝对路径。
    esac
    # WHAT: 结束路径转换；HOW: 闭合函数定义；WHY: 调用者从 MEDIA_PATH 读取转换结果。
}

# WHAT: 读取非负十进制整数；HOW: 先校验文本再传给 Bash 算术；WHY: 前导零应按十进制处理并避免算术表达式注入。
media_read_number() {
    # WHAT: 保存数字文本；HOW: 取入参并去掉可选的前导加号；WHY: 旧 PDF 参数接受显式正号。
    local number="${1#+}"
    # WHAT: 检查数字格式；HOW: 只接受至少一位十进制数字；WHY: Bash 会递归解释算术中的变量文本，需先限定内容。
    [[ "$number" =~ ^[0-9]+$ ]] || return 1
    # WHAT: 去掉多余前导零；HOW: 使用两次参数展开取出并裁掉全零前缀；WHY: 零填充的参数不会改变长度校验与数值。
    number="${number#"${number%%[!0]*}"}"
    # WHAT: 恢复纯零值；HOW: 将去掉全部零后得到的空串设为零；WHY: 后续十进制转换至少需要一位数字。
    number="${number:-0}"
    # WHAT: 限制输入为常用媒体工具支持的整数宽度；HOW: 先限制最多十位再比较上限；WHY: 在 Bash 算术运算前挡住溢出的用户文本。
    ((${#number} <= 10 && 10#$number <= 2147483647)) || return 1
    # shellcheck disable=SC2034
    # WHAT: 返回已校验的整数值；HOW: 用十进制基数前缀转换并写入共享结果；WHY: 算宽高和质量时不受前导零影响。
    MEDIA_NUMBER=$((10#$number))
    # WHAT: 完成数字读取；HOW: 闭合函数定义；WHY: 调用者可基于此值检查业务范围。
}

# WHAT: 将原 PDF 接口接受的 CSS 函数颜色转换为色码；HOW: 用 awk 对固定的颜色分量做数据换算；WHY: 可保留历史参数用法并只把十六进制颜色交给 FFmpeg。
media_function_color() {
    # L1 WHAT: 把待转换的颜色交给 awk；HOW: 将参数作为数据变量而非程序文本传入；WHY: 用户颜色不会改变转换逻辑。
    # L2 WHAT: 对正数颜色分量取最近整数；HOW: 先截断小数，再在过半或偶数舍入条件下进位；WHY: 保持旧颜色换算的整数规则。
    # L3 WHAT: 判断是否为颜色分量的数字；HOW: 匹配十进制整数或小数；WHY: 防止 awk 把任意文本默认当成零。
    # L4 WHAT: 启动一次颜色解析；HOW: 在没有输入文件的 BEGIN 块内执行；WHY: 此转换只处理当前参数。
    # L5 WHAT: 从参数提取颜色函数名；HOW: 先转小写再去掉括号起的内容；WHY: CSS 函数名可不区分大小写。
    # L6 WHAT: 取出函数的实际分量文本；HOW: 剥掉前后括号并按含可选空白的逗号划分；WHY: 各分量能逐项检查单位和范围。
    # L7 WHAT: 识别 RGB 与 RGBA 函数；HOW: 检查已取出的名称；WHY: 此类颜色已经按红、绿、蓝给出。
    # L8 WHAT: 校对两种函数的分量数目；HOW: 对 RGB 要求三项，对 RGBA 要求四项；WHY: 透明度只属于 RGBA。
    # L9 WHAT: 识别百分数版本的 RGB；HOW: 检查首个分量的百分号；WHY: RGB 的三种颜色分量应使用同一单位。
    # L10 WHAT: 逐项验证和转换各分量；HOW: 循环处理颜色及可选透明度；WHY: 只有合法数值才能成为一个二进制颜色字节。
    # L11 WHAT: 确认分量使用正确单位；HOW: 对比百分号和已选单位，再去掉百分号；WHY: 不把绝对字节和百分比混合解释。
    # L12 WHAT: 拒绝超出范围的分量；HOW: 验证数字格式和百分比或字节上限；WHY: 每个颜色字节必须落在零到二百五十五。
    # L13 WHAT: 将当前分量换成一个颜色字节；HOW: 百分比乘二百五十五后除以百，再按旧规则取整；WHY: 十六进制色码需要整数通道值。
    # L14 WHAT: 完成 RGB 分量转换；HOW: 闭合循环；WHY: 现在可以输出所有颜色值。
    # L15 WHAT: 输出颜色的十六进制表示；HOW: 使用两位十六进制分别格式化 RGB 和可选透明度；WHY: 结果只含 FFmpeg 颜色解析接受的字符。
    # L16 WHAT: 完成 RGB 分支；HOW: 直接退出本次数据转换；WHY: RGB 已有明确的三个颜色分量。
    # L17 WHAT: 闭合 RGB 或 RGBA 分支；HOW: 结束条件块；WHY: 下面只处理基于色相的颜色函数。
    # L18 WHAT: 校验色相颜色的函数与参数形状；HOW: 仅允许 HSL、HSV、HSB，要求三个分量且后两项带百分号；WHY: 其他表示不能套用这个换算公式。
    # L19 WHAT: 检查色相、饱和度和亮度的数值；HOW: 删去单位后限制有效数字与百分比范围；WHY: 不允许空值或不在范围内的饱和度与亮度。
    # L20 WHAT: 将色相转到六个颜色扇区内；HOW: 按三百六十度求周期余量后除以六十，并将另外两项转成比例；WHY: 计算 RGB 时可由扇区决定三个通道的顺序。
    # L21 WHAT: 计算 RGB 的最大最小差和基准亮度；HOW: 区分 HSL 的亮度公式和 HSV、HSB 的明度公式；WHY: 相同参数在不同颜色模型中的 RGB 值不同。
    # L22 WHAT: 计算扇区内变化的第二颜色分量；HOW: 根据色相扇区的奇偶线性插值；WHY: 颜色在相邻扇区之间连续变化。
    # L23 WHAT: 选择色相在前三个扇区时的 RGB 排列；HOW: 将最大分量、插值分量和零按扇区排列；WHY: 色相角控制主颜色分量的位置。
    # L24 WHAT: 选择色相在后三个扇区时的 RGB 排列；HOW: 对剩余扇区按对应顺序赋值；WHY: 覆盖整个色环直到回到第一个扇区。
    # L25 WHAT: 输出三分量颜色码；HOW: 加上基准亮度后换算到零到二百五十五并格式化；WHY: FFmpeg 接收标准六位 RGB 色值。
    # L26 WHAT: 完成单次颜色换算；HOW: 闭合 awk 的 BEGIN 块；WHY: 此程序无需读入其他数据。
    # L27 WHAT: 结束固定的数据处理语句；HOW: 闭合 Shell 的单引号；WHY: awk 内的元字符保持字面内容。
    LC_ALL=C awk -v input="$1" '
        function nearest(x, low) { low = int(x); return low + (x - low > .5 || (x - low == .5 && low % 2)) }
        function numeric(x) { return x ~ /^([0-9]+([.][0-9]*)?|[.][0-9]+)$/ }
        BEGIN {
            input = tolower(input); name = input; sub(/\(.*/, "", name)
            sub(/^[a-z]+\([[:space:]]*/, "", input); sub(/[[:space:]]*\)$/, "", input); count = split(input, value, /[[:space:]]*,[[:space:]]*/)
            if (name == "rgb" || name == "rgba") {
                if (count != (name == "rgb" ? 3 : 4)) exit 1
                percent = (name == "rgb" && value[1] ~ /%$/)
                for (i = 1; i <= count; i++) {
                    if ((value[i] ~ /%$/) != percent) exit 1; sub(/%$/, "", value[i])
                    if (!numeric(value[i]) || value[i] > (percent ? 100 : 255)) exit 1
                    byte[i] = nearest(percent ? value[i] * 255 / 100 : value[i])
                }
                printf "#%02X%02X%02X", byte[1], byte[2], byte[3]; if (count == 4) printf "%02X", byte[4]
                exit
            }
            if (name !~ /^(hsl|hsv|hsb)$/ || count != 3 || value[2] !~ /%$/ || value[3] !~ /%$/) exit 1
            sub(/%$/, "", value[2]); sub(/%$/, "", value[3]); if (!numeric(value[1]) || !numeric(value[2]) || !numeric(value[3]) || value[2] > 100 || value[3] > 100) exit 1
            h = (value[1] % 360) / 60; s = value[2] / 100; v = value[3] / 100
            c = (name == "hsl" ? (v < .5 ? 2 * v : 2 * (1 - v)) : v) * s; m = v - (name == "hsl" ? c / 2 : c)
            sector = int(h); x = c * (sector % 2 ? 1 - (h - sector) : h - sector)
            if (sector == 0) { r = c; g = x } else if (sector == 1) { r = x; g = c } else if (sector == 2) { g = c; b = x }
            else if (sector == 3) { g = x; b = c } else if (sector == 4) { r = x; b = c } else { r = c; b = x }
            printf "#%02X%02X%02X", nearest(255 * (r + m)), nearest(255 * (g + m)), nearest(255 * (b + m))
        }
    '
    # WHAT: 完成函数式颜色换算；HOW: 闭合 Shell 函数；WHY: 调用者可直接检验结果与退出状态。
}

# WHAT: 准备可安全放入 FFmpeg 滤镜的背景色；HOW: 规范化原接口的颜色写法并只接受颜色字符；WHY: 颜色值不能拼入其他滤镜或选项。
media_read_color() {
    # WHAT: 保存原始颜色值；HOW: 用局部字符串接收第一个参数；WHY: 转换颜色时可保持调用者变量不动。
    local color="$1"
    # WHAT: 识别括号形式的 CSS 颜色；HOW: 匹配英文函数名与括号包裹的数据；WHY: 需要把旧 PDF 写法转换成 FFmpeg 的十六进制字符串。
    if [[ "$color" =~ ^[a-zA-Z]+\(.*\)$ ]]; then
        # WHAT: 换算 CSS 颜色函数；HOW: 用固定的分量换算逻辑返回合法色码；WHY: 用户参数不会原样进入 FFmpeg 的滤镜语法。
        color=$(media_function_color "$color") || media_error 'Invalid --bg color.'
    # WHAT: 完成函数式颜色识别；HOW: 闭合 if；WHY: 颜色名和十六进制可以继续原样校验。
    fi
    # WHAT: 展开三位或四位的色码；HOW: 识别井号后的十六进制短写；WHY: PDF 旧接口接受此类色码，FFmpeg 需要完整的每通道两位。
    if [[ "$color" =~ ^#[[:xdigit:]]{3,4}$ ]]; then
        # WHAT: 展开红绿蓝各通道；HOW: 重复原串中的位置一、二、三各一次；WHY: 单个十六进制数字应映射到同值的两位颜色分量。
        color="#${color:1:1}${color:1:1}${color:2:1}${color:2:1}${color:3:1}${color:3:1}${color:4:1}${color:4:1}"
    # WHAT: 完成短色码转换；HOW: 闭合 if；WHY: 完整色码与颜色名可直接检查字符。
    fi
    # WHAT: 拒绝滤镜分隔符；HOW: 仅允许颜色名、十六进制和透明度常见字符；WHY: FFmpeg 只会把该值解析为颜色选项。
    [[ "$color" =~ ^[a-zA-Z0-9.#@+-]+$ ]] || media_error 'Invalid --bg color.'
    # shellcheck disable=SC2034
    # WHAT: 返回可安全插入滤镜的颜色；HOW: 把规范化结果写入 MEDIA_COLOR；WHY: 拼接和 PDF 可以共用同一份输入约束。
    MEDIA_COLOR="$color"
    # WHAT: 结束颜色处理；HOW: 闭合函数定义；WHY: 具体颜色名称是否存在由 FFmpeg 校验。
}

# WHAT: 判断路径后缀是否为支持的图片格式；HOW: 匹配每种扩展名的大小写组合；WHY: 不需要启动额外进程或修改全局大小写匹配设置。
media_is_image() {
    # WHAT: 筛选可消费的图片扩展名；HOW: 对文件路径末尾执行 shell 模式匹配；WHY: 目录里常同时存放其他类型的文件。
    [[ "$1" == *.[jJ][pP][gG] || "$1" == *.[jJ][pP][eE][gG] || "$1" == *.[pP][nN][gG] || "$1" == *.[bB][mM][pP] || "$1" == *.[wW][eE][bB][pP] || "$1" == *.[tT][iI][fF] || "$1" == *.[tT][iI][fF][fF] ]]
    # WHAT: 结束图片类型检查；HOW: 闭合函数定义；WHY: 条件执行结果可直接用于筛选文件。
}

# WHAT: 收集一个路径指向的图片；HOW: 把合格文件加入共享数组并展开一层目录；WHY: 数组能保留传入顺序和路径的完整内容。
media_collect_path() {
    # WHAT: 定义当前路径和目录项变量；HOW: 用 local 限定两个变量为函数内部；WHY: 目录展开无需修改外层循环的参数。
    local path="$1" child
    # WHAT: 区分目录输入和单文件输入；HOW: 用文件类型条件测试绝对路径；WHY: 只有目录需要展开成员。
    if [[ -d "$path" ]]; then
        # WHAT: 遍历目录的第一层；HOW: 将通配符放在引用的目录名之后；WHY: 目录名中的空格保留且子目录不会递归扫描。
        for child in "${path%/}"/*; do
            # WHAT: 筛选目录中的常规图片；HOW: 确认文件存在且有支持的后缀；WHY: 目录和其他文件类型不计入结果。
            [[ -f "$child" ]] || continue
            # WHAT: 检查图片扩展名；HOW: 用公共匹配函数筛除其他格式；WHY: 目录中作为常规文件存在的文本也不应交给解码器。
            media_is_image "$child" || continue
            # WHAT: 添加匹配的目录项；HOW: 以一个完整元素追加到图片数组；WHY: 保留含空格、逗号或换行的文件名。
            MEDIA_IMAGES+=("$child")
            # WHAT: 完成单层目录扫描；HOW: 闭合 for；WHY: 不展开图片子目录。
        done
    # WHAT: 判断单文件是否可用；HOW: 同时检查常规文件和支持的扩展名；WHY: 避免将无关文件传给媒体解码器。
    elif [[ -f "$path" ]] && media_is_image "$path"; then
        # WHAT: 添加调用者明确指定的文件；HOW: 把完整路径作为数组元素追加；WHY: 其顺序由参数位置确定。
        MEDIA_IMAGES+=("$path")
    # WHAT: 处理缺失或未知格式的路径；HOW: 用兜底分支输出提示；WHY: 其他有效图片仍可继续参与处理。
    else
        # WHAT: 报告跳过的输入；HOW: 在标准错误写入路径；WHY: 用户可以核对结果的图片数和输入集合。
        printf '[WARN] Skipping unsupported or missing input: %s\n' "$path" >&2
    # WHAT: 完成当前路径收集；HOW: 闭合 if；WHY: 输入目录、文件和无效目标已经分别处理。
    fi
    # WHAT: 结束单路径收集；HOW: 闭合函数定义；WHY: 外层循环可以转去消费下一条路径。
}

# WHAT: 读取图片脚本的全部位置参数；HOW: 优先匹配现有路径，再拆解中英文逗号列表；WHY: 支持列表语法也能打开名字本身带逗号的图片。
media_collect_images() {
    # WHAT: 重新初始化图片路径数组；HOW: 赋空数组供本轮收集；WHY: 多次调用不会混入上一次的文件。
    MEDIA_IMAGES=()
    # WHAT: 为输入和单个列表项预留变量；HOW: 用 local 定义两个字符串；WHY: 逐次拆分只修改当前参数的副本。
    local raw token
    # WHAT: 配置目录通配符；HOW: 打开 dotglob 和 nullglob；WHY: 纳入隐藏图片并使空目录产生零个匹配。
    shopt -s dotglob nullglob
    # WHAT: 按传入顺序读取每个位置参数；HOW: 省略 for 的 in 列表以使用原始参数；WHY: 每个参数都保有完整的路径内容。
    for raw; do
        # WHAT: 先尝试按完整路径解释参数；HOW: 计算不切分的绝对路径；WHY: 单张图片的文件名可以包含逗号或边缘空格。
        media_absolute_path "$raw"
        # WHAT: 判断完整路径是否真实存在；HOW: 同时检查路径或符号链接本身；WHY: 已存在的文件和目录优先于列表语法。
        if [[ -e "$MEDIA_PATH" || -L "$MEDIA_PATH" ]]; then
            # WHAT: 收集完整路径；HOW: 把规范化的结果交给路径处理函数；WHY: 不错误拆开有效路径里的逗号。
            media_collect_path "$MEDIA_PATH"
            # WHAT: 前往下一个位置参数；HOW: 用 continue 跳过列表拆分；WHY: 完整路径已处理完毕。
            continue
        # WHAT: 完成完整路径判断；HOW: 闭合 if；WHY: 没有命中的参数才按列表解释。
        fi
        # WHAT: 统一两种逗号分隔符；HOW: 将所有中文逗号替换成英文逗号；WHY: 拆分时仅需匹配一种字符。
        raw="${raw//，/,}"
        # WHAT: 逐个拆出列表路径；HOW: 循环到字符串中没有剩余分隔符；WHY: 不依靠按行读入，列表内文件名可以包含换行。
        while true; do
            # WHAT: 取出分隔符前的第一项；HOW: 删除从第一个逗号起的后缀；WHY: 每次只处理一个路径。
            token="${raw%%,*}"
            # WHAT: 去掉列表项前侧的空白；HOW: 删除第一个非空白字符之前的前缀；WHY: 允许逗号后留一个分隔空格。
            token="${token#"${token%%[![:space:]]*}"}"
            # WHAT: 去掉列表项后侧的空白；HOW: 用对称的参数展开删除末尾空白；WHY: 路径内部的空格仍保持原状。
            token="${token%"${token##*[![:space:]]}"}"
            # WHAT: 仅采集非空列表项；HOW: 检查裁剪后的字符串长度；WHY: 两个相邻的逗号不应被解释为当前目录。
            if [[ -n "$token" ]]; then
                # WHAT: 定位列表项指向的文件或目录；HOW: 使用与普通路径相同的绝对路径转换；WHY: 相对路径和引用的波浪号仍可使用。
                media_absolute_path "$token"
                # WHAT: 收集当前列表项；HOW: 按规范化结果追加支持的图片；WHY: 保留列表中的相对顺序。
                media_collect_path "$MEDIA_PATH"
            # WHAT: 完成单个列表项处理；HOW: 闭合 if；WHY: 空列表项已被跳过。
            fi
            # WHAT: 在最后一个列表项之后结束；HOW: 检查不到逗号时退出循环；WHY: 避免持续处理同一个字符串。
            [[ "$raw" == *,* ]] || break
            # WHAT: 移到列表余下部分；HOW: 删除从开头到第一个逗号的最短前缀；WHY: 下一轮对应下一个路径。
            raw="${raw#*,}"
            # WHAT: 完成一个逗号列表；HOW: 闭合 while；WHY: 外层可以读取下一个位置参数。
        done
        # WHAT: 完成位置参数扫描；HOW: 闭合 for；WHY: 所有图片已按读入先后放进数组。
    done
    # WHAT: 恢复常规的目录通配行为；HOW: 关闭本函数打开的 dotglob、nullglob；WHY: 后续处理无需继承用于图片收集的通配选项。
    shopt -u dotglob nullglob
    # WHAT: 结束图片收集；HOW: 闭合函数定义；WHY: 各入口可检查图片数量并安排各自的布局。
}

# WHAT: 读取文件的字节数；HOW: 用标准 wc 从重定向的文件统计字节；WHY: 不依赖 macOS 和 Linux 相异的 stat 参数。
media_file_bytes() {
    # WHAT: 预留计数变量；HOW: 使用局部字符串接收 wc 的结果；WHY: 不污染调用方已有的字节计数变量。
    local bytes
    # WHAT: 统计文件字节；HOW: 把文件重定向给 wc -c 并检查退出码；WHY: 文件名中的空白不会混入计数结果。
    bytes=$(wc -c <"$1") || return 1
    # WHAT: 输出纯数字计数；HOW: 删除 wc 对齐使用的空白字符；WHY: 结果可直接用于大小比较和 PDF 偏移计算。
    printf '%s\n' "${bytes//[[:space:]]/}"
    # WHAT: 完成文件字节计数；HOW: 闭合函数定义；WHY: 调用方可使用命令替换读取整数。
}

# WHAT: 清除本次创建的临时产物；HOW: 仅处理保存了 mktemp 路径的工作目录；WHY: 资源必须在成功、失败或中断时释放。
media_cleanup() {
    # WHAT: 判断是否已经分配工作目录；HOW: 检查已填充的路径变量；WHY: 建目录之前失败时没有文件需要清理。
    if [[ -n "${MEDIA_WORK_DIR:-}" ]]; then
        # WHAT: 删除本次工作的目录及中间文件；HOW: 将私有目录逐字传给 rm -rf；WHY: 不触碰输入和已发布的输出文件。
        rm -rf -- "$MEDIA_WORK_DIR"
    # WHAT: 完成清理判断；HOW: 闭合 if；WHY: 没有工作目录时清理函数直接结束。
    fi
    # WHAT: 结束退出清理函数；HOW: 闭合回调定义；WHY: EXIT 钩子只在此处处理临时文件。
}

# WHAT: 创建待交付文件的临时工作目录；HOW: 在目标文件的父目录内使用 mktemp；WHY: 同一文件系统可以原子发布完整产物。
media_prepare_output() {
    # WHAT: 验证目标是文件路径且尚不存在；HOW: 检查尾部斜杠、实际文件和悬空符号链接；WHY: 禁止把产物覆盖到现有文件、目录或链接。
    [[ "$1" != */ && ! -e "$1" && ! -L "$1" ]] || media_error "Output already exists or is not a file path: $1"
    # WHAT: 读取目标的父目录；HOW: 去掉绝对路径的末段并将空结果补为根目录；WHY: 位于根目录的目标也有明确的父目录。
    local parent="${1%/*}"
    # WHAT: 创建目标父目录；HOW: 用 mkdir -p 按需创建并检查失败；WHY: 用户可指定当前尚未建立的输出目录。
    mkdir -p -- "${parent:-/}" || media_error "Cannot create output directory: ${parent:-/}"
    # WHAT: 注册正常和异常退出清理；HOW: 给 EXIT 安装清理函数；WHY: 任何后续失败都能删除本次生成的中间文件。
    trap media_cleanup EXIT
    # WHAT: 处理终端挂断信号；HOW: 用约定状态码退出以触发 EXIT；WHY: 挂断时也需要释放临时目录。
    trap 'exit 129' HUP
    # WHAT: 处理用户中断信号；HOW: 把 Ctrl-C 转成非零退出；WHY: 调用者可区分用户取消和成功交付。
    trap 'exit 130' INT
    # WHAT: 处理服务停止信号；HOW: 把 TERM 转成约定状态码退出；WHY: 上层超时取消时最终文件仍保持完整或不存在。
    trap 'exit 143' TERM
    # WHAT: 分配唯一的工作目录；HOW: 在目标父目录下用 mktemp -d 创建随机名字；WHY: 并发执行不会共享候选文件。
    MEDIA_WORK_DIR=$(mktemp -d "${parent:-/}/.ffmpeg-tools.XXXXXX") || media_error "Cannot create work directory: ${parent:-/}"
    # WHAT: 结束输出准备；HOW: 闭合函数定义；WHY: 接下来可以在私有路径中生成媒体。
}

# WHAT: 发布已经生成的最终文件；HOW: 原子创建指向临时产物的硬链接；WHY: 目标名称只有在完整产物可用时出现，并发不能互相覆盖。
media_publish() {
    # WHAT: 验证准备发布的产物；HOW: 确认临时文件非空；WHY: 空文件不满足任何媒体输出契约。
    [[ -s "$1" ]] || media_error 'The staged output is empty.'
    # WHAT: 创建指定的最终名称；HOW: 使用 link 的单路径接口并检查结果；WHY: 它不会覆盖现有名称，也不会把产物误写到临时出现的目标目录中。
    link "$1" "$2" || media_error "Cannot publish output: $2"
    # WHAT: 结束原子发布；HOW: 闭合函数定义；WHY: 清理临时路径后最终名称仍持有同一个完整文件。
}
