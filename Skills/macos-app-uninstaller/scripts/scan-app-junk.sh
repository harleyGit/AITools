#!/usr/bin/env bash
# WHAT: 指定脚本的解释器；HOW: 首行让 env 从 PATH 中找到 bash；WHY: 后面的数组和条件表达式使用 Bash 语法。
# WHAT: 让管道反映中间命令的失败；HOW: 用 set -o pipefail 把管道状态改为最右侧失败命令的状态；WHY: 即使后面的 awk 正常结束，前面的 du 失败也应让扫描跳过该项。
set -o pipefail

# WHAT: 定义帮助函数；HOW: 用 usage() 组织后面的输出命令；WHY: 长短两种帮助选项可以共用一份说明。
usage() {
    # L1 WHAT: 开始输出多行帮助；HOW: 用 cat 读取从引号包住的 EOF 到结束标记之间的原文；WHY: 示例里的引号和选项要按原样显示。
    # L2 WHAT: 标明帮助主题；HOW: 在示例前输出用法标题；WHY: 读者可以从这里开始查找调用格式。
    # L3 WHAT: 展示默认扫描方式；HOW: 只写脚本名，省略所有选项；WHY: 让初次使用者知道可以先查看各个时间段的候选项。
    # L4 WHAT: 演示按时间筛选；HOW: 在 --days 后传入数字 30；WHY: 说明如何排除近三十天内更新的项目。
    # L5 WHAT: 展示交互式清理；HOW: 只传 --execute 开启执行模式；WHY: 用户可以先阅读报告再决定是否确认删除普通缓存和日志。
    # L6 WHAT: 演示非交互清理；HOW: 把 --yes 与 --execute 一起传入；WHY: 自动化任务需要明确表达对普通缓存和日志的删除许可。
    # L7 WHAT: 展示按时间和路径单选；HOW: 组合 --days 90 和 --select 并用引号包住路径；WHY: 指定项目也必须通过本轮时间筛选，含空格的路径要作为一个参数。
    # L8 WHAT: 演示选择安装包；HOW: 把 --include-downloads 与指定安装包的 --select 配对；WHY: 下载项需要单独授权和逐项选择。
    # L9 WHAT: 演示选择应用数据；HOW: 用 --include-data 允许处理指定的数据路径；WHY: 未匹配应用标识的数据中可能还有用户文件。
    # L10 WHAT: 演示选择高风险缓存；HOW: 用 --include-review 配合单个完整缓存路径；WHY: 需核实的缓存要由用户明确指定。
    # L12 WHAT: 解释省略天数的含义；HOW: 说明不传 --days 会取消时间筛选；WHY: 时间范围和是否允许删除属于两个独立条件。
    # L13 WHAT: 说明三类额外项目的选择要求；HOW: 列出三个开关和必须搭配的 --select；WHY: 用户需要按当前扫描结果填写准确的路径。
    # L14 WHAT: 说明确认方式；HOW: 列出交互终端须输入的 DELETE 及 --yes 的适用范围；WHY: 避免用户用普通缓存的确认方式处理敏感项目。
    # L15 WHAT: 结束帮助文本；HOW: 让 EOF 独占一行并从行首开始；WHY: 后续函数结束符要交回 Bash 解析。
    cat <<'EOF'
用法：
  scan-app-junk.sh                         扫描全部候选（默认只读，无时间限制）
  scan-app-junk.sh --days 30               只列出最近 30 天未更新的候选
  scan-app-junk.sh --execute               清理扫描到的用户缓存/日志；交互确认
  scan-app-junk.sh --execute --yes          非交互清理用户缓存/日志
  scan-app-junk.sh --execute --days 90 --select "/完整/路径"
  scan-app-junk.sh --execute --include-downloads --select "/完整/安装包路径"
  scan-app-junk.sh --execute --include-data --select "/完整/应用数据路径"
  scan-app-junk.sh --execute --include-review --select "/完整/高风险缓存路径"

不提供 --days 表示全部，不代表会自动删除用户数据或下载的应用。
--include-downloads、--include-data、--include-review 必须配合 --select 指定本次扫描中的路径，
且只能在交互终端输入 DELETE 确认；--yes 只适用于缓存/日志。
EOF
    # WHAT: 结束帮助函数定义；HOW: 用右花括号封闭 usage 的函数体；WHY: 调用帮助时只打印这段文字。
}

# WHAT: 定义参数错误处理函数；HOW: 把错误输出和退出操作放进 die；WHY: 各种参数检查可以统一返回错误状态。
die() {
    # WHAT: 发送错误说明；HOW: 用 printf 将参数合成一条消息，借助 >&2 写入标准错误；WHY: 调用方可单独保存正常的扫描报告。
    printf '错误：%s\n' "$*" >&2
    # WHAT: 停止整个脚本；HOW: 用 exit 2 返回参数或请求校验失败的状态；WHY: 错误请求不能继续进入清理阶段。
    exit 2
    # WHAT: 结束错误处理函数；HOW: 用右花括号收起 die 内的两条命令；WHY: 后面的大小格式化功能可以独立调用。
}
# WHAT: 定义占用量格式化函数；HOW: 用 format_size 接收一个以千字节计的数值；WHY: 每条候选记录和总量需要相同的显示规则。
format_size() {
    # L1 WHAT: 把占用数传给 awk；HOW: 用 -v 将第一个函数参数赋给 kb，在 BEGIN 中直接计算；WHY: 已有数值可以立即格式化，无需读入文件内容。
    # L2 WHAT: 显示至少一吉字节的占用量；HOW: 把千字节数除以 1048576 并保留三位小数；WHY: 与系统工具使用的二进制换算一致，报告将这个单位标为 GB。
    # L3 WHAT: 显示较小的占用量；HOW: 将不足门槛的数值除以 1024 并保留一位小数；WHY: 用 MB 展示小项目时更容易分辨大小。
    # L4 WHAT: 结束格式化计算；HOW: 右花括号结束 BEGIN，单引号结束 awk 程序；WHY: 调用者可以把产生的短文本直接嵌入报告行。
    awk -v kb="$1" 'BEGIN {
    if (kb >= 1048576) printf "%.3f GB", kb/1048576
    else printf "%.1f MB", kb/1024
  }'
    # WHAT: 结束大小格式化函数；HOW: 用右花括号闭合 format_size；WHY: 后续默认值只在脚本启动时设置一次。
}

# WHAT: 设定默认操作；HOW: 把 MODE 设为 scan；WHY: 用户未显式要求执行时只生成扫描报告。
MODE=scan
# WHAT: 取消默认时间限制；HOW: 把 DAYS 初始化为空字符串；WHY: 后面的时间检查能用空值识别未传 --days 的情况。
DAYS=
# WHAT: 默认要求确认；HOW: 将 YES 设为零；WHY: 普通清理需要用户输入确认词或明确提供 --yes。
YES=0
# WHAT: 默认排除安装包清理；HOW: 给 INCLUDE_DOWNLOADS 赋零；WHY: 下载目录里的安装包需要额外授权。
INCLUDE_DOWNLOADS=0
# WHAT: 默认排除应用数据清理；HOW: 给 INCLUDE_DATA 赋零；WHY: 应用数据可能包含用户需要长期保留的内容。
INCLUDE_DATA=0
# WHAT: 默认排除需核实的缓存；HOW: 给 INCLUDE_REVIEW 赋零；WHY: 重要缓存和大体积项目需要单独确认。
INCLUDE_REVIEW=0
# WHAT: 选择默认用户目录；HOW: 把 HOME 的值保存到 SCAN_HOME；WHY: 允许测试用独立目录替代实际主目录。
SCAN_HOME="$HOME"
# WHAT: 准备应用搜索目录列表；HOW: 用空数组初始化 APP_ROOTS；WHY: 多个 --app-root 可以分别保存，空列表还可触发默认目录设置。
APP_ROOTS=()
# WHAT: 准备逐项选择列表；HOW: 用空数组初始化 SELECTIONS；WHY: 每个 --select 的路径要保留独立的参数边界。
SELECTIONS=()

# WHAT: 逐个处理命令行参数；HOW: 用 $# 判断剩余参数数目是否大于零；WHY: 每次消耗已解析的选项，直到没有参数可读。
while [[ $# -gt 0 ]]; do
    # WHAT: 识别当前选项；HOW: 用 case 将第一个剩余参数与各个选项名匹配；WHY: 带值的选项和单独的开关需要消耗不同数量的参数。
    case "$1" in
        # WHAT: 识别帮助请求；HOW: 让 --help 和 -h 共用一个分支；WHY: 长写法便于理解，短写法便于快速查询。
        --help | -h)
            # WHAT: 打印使用说明；HOW: 调用前面定义的 usage 函数；WHY: 无需进入扫描就能查看可用选项。
            usage
            # WHAT: 正常结束帮助请求；HOW: 用 exit 0 返回成功；WHY: 查询用法时无需检查用户目录或访问候选项。
            exit 0
            # WHAT: 划定帮助分支的边界；HOW: 用两个分号结束当前 case 分支；WHY: 后面的天数选项有自己的入口。
            ;;
        # WHAT: 识别时间过滤选项；HOW: 匹配 --days 这个参数；WHY: 需要从紧随其后的参数获取天数。
        --days)
            # WHAT: 检查天数参数是否存在；HOW: 用 $# 确认剩余参数至少有两个，否则调用 die；WHY: 读取第二个参数前要能区分缺值和数值格式错误。
            [[ $# -ge 2 ]] || die "--days 缺少天数"
            # WHAT: 保存指定的天数；HOW: 将第二个参数原样赋给 DAYS；WHY: 解析完所有选项后统一检查正整数格式。
            DAYS="$2"
            # WHAT: 消耗天数选项和值；HOW: 用 shift 2 移去前两个参数；WHY: 下一轮应从新选项开始解析。
            shift 2
            # WHAT: 结束天数分支；HOW: 用两个分号收束 --days 的处理；WHY: 本轮只处理该选项及其值。
            ;;
        # WHAT: 识别清理请求；HOW: 用 --execute 匹配执行开关；WHY: 这个选项无需另外提供取值。
        --execute)
            # WHAT: 切换到执行模式；HOW: 将 MODE 改为 execute；WHY: 扫描结果可以进入目标校验和确认流程。
            MODE=execute
            # WHAT: 消耗执行开关；HOW: 用 shift 移走当前第一个参数；WHY: 保留紧随其后的其他选项。
            shift
            # WHAT: 结束执行分支；HOW: 用两个分号完成模式设置；WHY: 是否跳过交互由独立选项决定。
            ;;
        # WHAT: 识别免交互请求；HOW: 匹配 --yes 选项；WHY: 后面还要根据模式和类别检查这种确认方式。
        --yes)
            # WHAT: 记录自动确认意愿；HOW: 把 YES 置为一；WHY: 普通缓存和日志可据此跳过交互输入。
            YES=1
            # WHAT: 消耗自动确认开关；HOW: 用 shift 让下一个参数成为首项；WHY: 这个开关本身已经表达了确认意愿。
            shift
            # WHAT: 结束自动确认分支；HOW: 用两个分号结束 --yes 的处理；WHY: 后面的类别开关须另行解析。
            ;;
        # WHAT: 识别安装包授权；HOW: 匹配 --include-downloads；WHY: 下载项的许可应独立于普通缓存。
        --include-downloads)
            # WHAT: 允许选择下载项；HOW: 把 INCLUDE_DOWNLOADS 置为一；WHY: 后续可核对用户是否为选中的安装包提供了许可。
            INCLUDE_DOWNLOADS=1
            # WHAT: 消耗下载项开关；HOW: 用 shift 移走 --include-downloads；WHY: 与之配套的 --select 要留给下一轮处理。
            shift
            # WHAT: 结束下载项分支；HOW: 用两个分号结束当前匹配；WHY: 应用数据需要另一个授权开关。
            ;;
        # WHAT: 识别应用数据授权；HOW: 匹配 --include-data；WHY: 持久数据需要用户明确同意处理。
        --include-data)
            # WHAT: 允许选择应用数据；HOW: 把 INCLUDE_DATA 置为一；WHY: 后面可以按候选类别核对授权。
            INCLUDE_DATA=1
            # WHAT: 消耗数据开关；HOW: 用 shift 移走 --include-data；WHY: 用户指定的数据路径由 --select 分支读取。
            shift
            # WHAT: 结束数据授权分支；HOW: 用两个分号收束当前分支；WHY: 高风险缓存还有自己的许可条件。
            ;;
        # WHAT: 识别人工核实选项；HOW: 匹配 --include-review；WHY: 重要缓存和普通缓存的授权条件不同。
        --include-review)
            # WHAT: 允许选择需核实的项目；HOW: 把 INCLUDE_REVIEW 置为一；WHY: 用户仍须指定具体路径并在终端确认。
            INCLUDE_REVIEW=1
            # WHAT: 消耗核实开关；HOW: 用 shift 移除当前选项；WHY: 后续路径和其他选项仍要继续解析。
            shift
            # WHAT: 结束核实开关分支；HOW: 用两个分号完成当前匹配；WHY: 是否选择了具体项目留给后续校验。
            ;;
        # WHAT: 识别逐项选择请求；HOW: 匹配 --select；WHY: 每次调用该选项都应跟一个完整路径。
        --select)
            # WHAT: 检查选择项是否有值；HOW: 用 $# 确认存在第二个参数，缺少时调用 die；WHY: 路径缺失时应立即指出是哪一个选项出错。
            [[ $# -ge 2 ]] || die "--select 缺少完整路径"
            # WHAT: 追加选中路径；HOW: 用数组追加语法把带引号的第二个参数保存为单个元素；WHY: 重复选择多个项目时要保留前面的选择和路径中的空格。
            SELECTIONS+=("$2")
            # WHAT: 消耗选择选项和路径；HOW: 用 shift 2 一次移走两项；WHY: 路径值已经保存，可以继续读其他选项。
            shift 2
            # WHAT: 结束路径选择分支；HOW: 用两个分号结束本次追加；WHY: 下一次 --select 可以继续往同一数组添加路径。
            ;;
        # Testing and advanced use only: restrict scans to a separate home/app tree.
        # WHAT: 识别用户目录覆盖选项；HOW: 匹配 --home；WHY: 测试可以把扫描限制在专用目录中。
        --home)
            # WHAT: 检查用户目录参数；HOW: 用 $# 检查是否包含路径参数，缺少时调用 die；WHY: 后面需要一个可验证的目录作为扫描起点。
            [[ $# -ge 2 ]] || die "--home 缺少路径"
            # WHAT: 保存指定的用户目录；HOW: 用第二个参数覆盖 SCAN_HOME；WHY: 用户缓存、数据和下载路径都以此目录为基准。
            SCAN_HOME="$2"
            # WHAT: 消耗用户目录选项和值；HOW: 用 shift 2 跳过已保存的路径；WHY: 下一轮要继续处理剩余选项。
            shift 2
            # WHAT: 结束用户目录分支；HOW: 用两个分号完成这次覆盖；WHY: 路径是否有效要在全部选项解析完后检查。
            ;;
        # WHAT: 识别应用搜索目录选项；HOW: 匹配 --app-root；WHY: 应用索引使用的目录可以独立于用户目录指定。
        --app-root)
            # WHAT: 检查应用搜索目录参数；HOW: 要求剩余参数至少有两个，缺少路径时调用 die；WHY: 显式指定搜索范围必须提供目录名。
            [[ $# -ge 2 ]] || die "--app-root 缺少路径"
            # WHAT: 追加应用搜索目录；HOW: 用 APP_ROOTS 的数组追加语法保存第二个参数；WHY: 重复传入 --app-root 时多个目录都能参与搜索。
            APP_ROOTS+=("$2")
            # WHAT: 消耗应用目录选项和值；HOW: 用 shift 2 移走当前两项；WHY: 避免把目录名再次解释成选项。
            shift 2
            # WHAT: 结束应用目录分支；HOW: 用两个分号完成当前匹配；WHY: 后续参数仍可添加其他搜索目录。
            ;;
        # WHAT: 拒绝无法识别的参数；HOW: 用星号匹配剩余情况，调用 die 并显示出错参数；WHY: 拼写错误可能改变用户预期的清理范围。
        *) die "未知参数：$1" ;;
            # WHAT: 结束选项匹配；HOW: 用 esac 封闭整个 case；WHY: 每次循环只选择一个参数分支。
    esac
    # WHAT: 结束参数解析循环；HOW: 用 done 返回循环条件检查剩余参数；WHY: 全部选项收集完成后才能校验它们的组合。
done

# WHAT: 校验天数格式；HOW: 允许空值，非空时用正则要求首位为一到九且其余全为数字；WHY: 传给 find 的时间范围应是无前导零的正整数。
[[ -z "$DAYS" || "$DAYS" =~ ^[1-9][0-9]*$ ]] || die "--days 必须是正整数"
# WHAT: 检查用户目录的类型；HOW: 要求 -d 成立且 -L 不成立，否则调用 die；WHY: 扫描入口必须是存在的目录，不能直接使用符号链接。
[[ -d "$SCAN_HOME" && ! -L "$SCAN_HOME" ]] || die "用户目录不存在或是符号链接：$SCAN_HOME"
# WHAT: 取得用户目录的物理路径；HOW: 清空 CDPATH 后用 cd -P 进入目录，再用 pwd -P 保存绝对路径，失败则退出；WHY: 避免目录搜索设置或父级链接影响后续路径比较。
SCAN_HOME="$(CDPATH='' cd -P -- "$SCAN_HOME" && pwd -P)" || exit 1
# WHAT: 排除系统根目录；HOW: 把解析后的路径与单个斜杠比较，相等时调用 die；WHY: 不能把整个文件系统的根当成用户主目录。
[[ "$SCAN_HOME" != / ]] || die "拒绝以系统根目录作为用户目录"
# WHAT: 遍历选择列表的下标；HOW: 让 s 从零递增到数组长度之前；WHY: 要逐项更新原数组中的路径，同时保留选择顺序。
for ((s = 0; s < ${#SELECTIONS[@]}; s++)); do
    # WHAT: 取出当前选择的路径；HOW: 用变量 s 作为 SELECTIONS 的下标；WHY: 后面的路径检查可以围绕同一个局部名称展开。
    selection="${SELECTIONS[s]}"
    # WHAT: 要求选择项使用绝对路径；HOW: 用斜杠开头的通配模式匹配 selection；WHY: 相对路径会随执行脚本时的工作目录而改变。
    [[ "$selection" == /* ]] || die "--select 必须使用完整绝对路径：$selection"
    # L1 WHAT: 解析所选路径的父目录；HOW: 用 % 去掉最后一个斜杠及其后缀，在子进程中进入目录并读取物理路径；WHY: 只解析父级可以保留最后一段名称供后续检查。
    # L2 WHAT: 报告父目录解析失败；HOW: 在前面的命令返回失败时调用 die 并写出原始选择；WHY: 定位不到父级就无法可靠地比对本轮候选路径。
    resolved_parent="$(cd "${selection%/*}" 2>/dev/null && pwd -P)" ||
        die "--select 的父目录不存在：$selection"
    # WHAT: 更新选择列表中的路径；HOW: 用解析后的父目录拼接 ## 去掉前缀后的文件名，赋给下标 s；WHY: Bash 的数组下标按算术表达式求值，可直接用变量名定位原位置。
    SELECTIONS[s]="$resolved_parent/${selection##*/}"
    # WHAT: 结束选择路径的规范化；HOW: 用 done 完成本轮数组遍历；WHY: 后面的授权检查和候选比对需要统一的路径形式。
done
# L1 WHAT: 限制清理参数的使用模式；HOW: 允许 execute 模式，否则要求确认开关和三个授权开关都为零且选择列表为空；WHY: 只读请求不能夹带影响清理范围的参数。
# L2 WHAT: 拒绝只读模式下的清理参数；HOW: 在条件失败时调用 die 并提示缺少 --execute；WHY: 用户可以据此纠正模式选择。
[[ "$MODE" == execute || ("$YES" -eq 0 && "$INCLUDE_DOWNLOADS" -eq 0 && "$INCLUDE_DATA" -eq 0 && "$INCLUDE_REVIEW" -eq 0 && "${#SELECTIONS[@]}" -eq 0) ]] ||
    die "清理选项必须配合 --execute"
# L1 WHAT: 检查额外类别是否逐项选择；HOW: 三个额外开关都关闭时直接通过，否则要求选择列表长度大于零；WHY: 授权某类项目不能自动选中这一整类。
# L2 WHAT: 提示缺少选择路径；HOW: 在前一行检查失败时调用 die；WHY: 用户应为要清理的敏感项目逐一补上 --select。
[[ "$INCLUDE_DOWNLOADS" -eq 0 && "$INCLUDE_DATA" -eq 0 && "$INCLUDE_REVIEW" -eq 0 || "${#SELECTIONS[@]}" -gt 0 ]] ||
    die "安装包、应用数据和高风险缓存必须使用 --select 逐项指定"
# L1 WHAT: 检查自动确认的适用范围；HOW: 允许 YES 为零，启用时要求三个额外授权开关均为零；WHY: 敏感类别必须使用人工确认。
# L2 WHAT: 拒绝自动确认与敏感授权同时使用；HOW: 用 die 报出 --yes 的限制；WHY: 在扫描前就能发现无法执行的组合。
[[ "$YES" -eq 0 || ("$INCLUDE_DOWNLOADS" -eq 0 && "$INCLUDE_DATA" -eq 0 && "$INCLUDE_REVIEW" -eq 0) ]] ||
    die "--yes 不能用于安装包、应用数据或高风险缓存"

# WHAT: 识别网页执行请求；HOW: 同时检查 execute 模式和非空的 HG_WEB_PLAN，变量未设置时按空串处理；WHY: 只有这类请求需要复核网页传来的清单。
if [[ "$MODE" == execute && -n "${HG_WEB_PLAN:-}" ]]; then
    # WHAT: 限定网页清理范围；HOW: 要求至少有一个所选路径且三个额外类别开关都为零，否则调用 die；WHY: 网页只允许逐项清理普通缓存和日志。
    [[ "${#SELECTIONS[@]}" -gt 0 && "$INCLUDE_DATA" -eq 0 && "$INCLUDE_DOWNLOADS" -eq 0 && "$INCLUDE_REVIEW" -eq 0 ]] || die "网页清理仅支持已选的普通缓存和日志"
    # WHAT: 跳过网页执行时的应用索引；HOW: 将 APP_ROOTS 清空，让后面的目录循环没有输入；WHY: 普通缓存和日志的分类无需查询已安装的应用标识。
    APP_ROOTS=()
# WHAT: 判断是否需要补上默认搜索目录；HOW: 在其他模式用数组长度检查 APP_ROOTS 是否为空；WHY: 显式传入的应用目录应优先于默认位置。
elif [[ "${#APP_ROOTS[@]}" -eq 0 ]]; then
    # WHAT: 设置默认应用搜索位置；HOW: 把系统和用户的应用目录以及用户下载目录放入 APP_ROOTS；WHY: 这些位置可能含有需要纳入索引的应用包。
    APP_ROOTS=(/Applications "$SCAN_HOME/Applications" /System/Applications "$SCAN_HOME/Downloads")
# WHAT: 结束搜索目录设置；HOW: 用 fi 闭合网页复核和默认目录的条件分支；WHY: 后面可以统一遍历已经确定的目录列表。
fi

# WHAT: 初始化应用标识列表；HOW: 将 INSTALLED_IDS 设为空数组；WHY: 每次扫描只使用本次从应用包读出的标识。
INSTALLED_IDS=()
# WHAT: 逐个读取应用包路径；HOW: 用空 IFS、read -r 和空分隔参数按零字节读入 app；WHY: 保留文件名开头的空格、反斜杠和换行。
while IFS= read -r -d '' app; do
    # L1 WHAT: 查询主应用的标识；HOW: 用系统 PlistBuddy 的 Print 命令读取 CFBundleIdentifier 键；WHY: 应用包文件名可能与系统用于标记应用数据的标识不同。
    # L2 WHAT: 指定主应用元数据并处理读取失败；HOW: 传入包内的 Contents/Info.plist，隐藏错误输出，读取失败时跳到下一个应用；WHY: 缺少有效元数据的包无法提供可靠的应用标识。
    identifier=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" \
        "$app/Contents/Info.plist" 2>/dev/null) || continue
    # WHAT: 记录非空的主应用标识；HOW: 用 tr 把大写字符转换为小写，再追加到 INSTALLED_IDS；WHY: 后面可以忽略标识大小写差异进行匹配。
    [[ -n "$identifier" ]] && INSTALLED_IDS+=("$(printf '%s' "$identifier" | tr '[:upper:]' '[:lower:]')")
    # 主 App 中可能包含独立 Bundle ID 的辅助 App / 扩展（如 QQ 文档容器）。
    # 只从实际 Info.plist 读取，避免把仍在使用的辅助组件误报为卸载残留。
    # WHAT: 逐个读取包内的元数据路径；HOW: 用 read 按零字节分隔路径并关闭反斜杠转义；WHY: 辅助组件所在的目录名也可能含空格或换行。
    while IFS= read -r -d '' nested; do
        # WHAT: 查询包内组件的标识；HOW: 用 PlistBuddy 读取当前文件的 CFBundleIdentifier，失败时跳过该文件；WHY: 部分元数据文件没有应用标识，仍需继续检查其他组件。
        nested_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$nested" 2>/dev/null) || continue
        # WHAT: 追加非空的组件标识；HOW: 将 nested_id 转换为小写后加入同一索引数组；WHY: 独立标识的扩展也可能拥有自己的数据目录。
        [[ -n "$nested_id" ]] && INSTALLED_IDS+=("$(printf '%s' "$nested_id" | tr '[:upper:]' '[:lower:]')")
        # WHAT: 搜索应用包内的元数据；HOW: 用进程替换把 find 在 Contents 下十二层内找到的普通 Info.plist 文件按零字节送入循环；WHY: 限定搜索深度，并让循环在当前 Shell 中保留新增的标识。
    done < <(find "$app/Contents" -maxdepth 12 -type f -name Info.plist -print0 2>/dev/null)
    # L1 WHAT: 为应用索引循环提供路径；HOW: 用 done 结束读取循环，再用进程替换引入下面生成的路径流；WHY: 读取循环在当前 Shell 内运行，添加的标识可以留给后续判断。
    # L2 WHAT: 遍历应用搜索根目录；HOW: 用带引号的数组展开按顺序取出每个 root；WHY: 含空格的目录要作为一个完整的搜索起点。
    # L3 WHAT: 跳过无效的搜索位置；HOW: 用 -d 检查目录，失败时继续下一轮；WHY: 用户可能没有个人应用目录或下载目录。
    # L4 WHAT: 查找应用包入口；HOW: 用 find 在五层内匹配以 .app 结尾的目录或链接，遇到匹配项时停止深入并输出零字节结尾的路径；WHY: 包内组件交给专门的元数据扫描处理，避免重复遍历整个包。
    # L5 WHAT: 结束各个目录的搜索；HOW: 用 done 闭合根目录循环；WHY: 所有目录的结果共用一个应用路径输入流。
    # L6 WHAT: 结束应用路径生成；HOW: 用右圆括号闭合进程替换；WHY: 外层读取循环可以在路径流结束后转入数据筛选。
done < <(
    for root in "${APP_ROOTS[@]}"; do
        [[ -d "$root" ]] || continue
        find "$root" -maxdepth 5 \( -type d -o -type l \) -name '*.app' -prune -print0 2>/dev/null
    done
)

# WHAT: 定义应用标识外形检查；HOW: 用 is_app_id 函数封装名称判断；WHY: 后续只对形似应用标识的目录检查数据归属。
is_app_id() {
    # WHAT: 取得待检查的名称；HOW: 用 local 将首个参数保存为函数内的 name；WHY: 避免改动调用者循环中的同名变量。
    local name="$1"
    # Conservative identifier shape: three segments, no spaces or wildcard matching.
    # WHAT: 检查名称是否符合标识形状；HOW: 用正则要求前两段只含英文字母、数字、下划线或连字符，第二个点后还允许点号，失败时返回一；WHY: 先排除普通文件名和带空格的名称，减少误报。
    [[ "$name" =~ ^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_.-]+$ ]] || return 1
    # WHAT: 排除两个保留前缀；HOW: 用 case 匹配 com.apple. 和 org.freedesktop. 开头的名称并返回一；WHY: 系统或公共组件的数据不应作为疑似应用残留列出。
    case "$name" in com.apple.* | org.freedesktop.*) return 1 ;; esac
    # WHAT: 标记名称通过初筛；HOW: 用 return 0 表示两个检查都已通过；WHY: 调用者可继续用应用索引查找归属。
    return 0
    # WHAT: 结束名称检查函数；HOW: 用右花括号关闭 is_app_id；WHY: 标识格式和安装状态由不同函数判断。
}

# WHAT: 定义已安装标识匹配函数；HOW: 用 installed_match 封装索引查询；WHY: 同一套归属规则可用于多个用户数据目录。
installed_match() {
    # WHAT: 声明匹配过程的局部变量；HOW: 用 local 限定 name 和 id 的作用域；WHY: 比较时的大小写转换和循环赋值不能覆盖外层变量。
    local name id
    # WHAT: 统一待查名称的大小写；HOW: 把第一个参数交给 tr 转成小写后保存；WHY: 索引中的标识已经按同样的方式处理。
    name="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    # WHAT: 遍历索引中读到的标识；HOW: 用带引号的数组展开逐个取出 id；WHY: 任一应用或组件匹配都足以排除该数据项。
    for id in "${INSTALLED_IDS[@]}"; do
        # WHAT: 判断名称是否等于或隶属于当前标识；HOW: 用 case 匹配完整 id 或带点号后缀的 id，匹配时返回零；WHY: 点号分隔能避免把具有相同开头的无关名称当作子标识。
        case "$name" in "$id" | "$id".*) return 0 ;; esac
        # WHAT: 判断当前标识是否隶属于待查名称；HOW: 用 case 检查 id 是否以名称和点号开头；WHY: 数据目录可能以多个已安装组件共用的父标识命名。
        case "$id" in "$name".*) return 0 ;; esac
        # WHAT: 结束索引遍历；HOW: 用 done 继续检查剩余标识直到数组耗尽；WHY: 只有全部匹配都失败才能判定未找到归属。
    done
    # WHAT: 标记未找到匹配；HOW: 用 return 1 返回未匹配状态；WHY: 调用者可以把该路径列为需要核实的数据线索。
    return 1
    # WHAT: 结束标识匹配函数；HOW: 用右花括号闭合 installed_match；WHY: 后面的时间检查不依赖应用索引。
}

# WHAT: 定义时间筛选函数；HOW: 用 old_enough 封装对路径及其内容的修改时间检查；WHY: 扫描候选和删除前复核需要采用同一时间条件。
old_enough() {
    # WHAT: 准备保存近期更新的路径；HOW: 用 local 声明函数内的 found；WHY: 该变量只用于判断本次搜索是否找到匹配项。
    local found
    # WHAT: 处理未限定天数的情况；HOW: 用 -z 检查 DAYS 为空时立即返回零；WHY: 没有时间门槛时无需遍历文件树。
    [[ -z "$DAYS" ]] && return 0
    # WHAT: 查找时间范围内更新过的条目；HOW: 用 find 的 -P 和 -xdev 限制链接及跨卷遍历，按 -mtime 匹配并在首次命中后停止，失败时返回一；WHY: 发现任一近期更新或搜索出错都应排除该候选项。
    found="$(find -P "$1" -xdev -mtime "-$DAYS" -print -quit 2>/dev/null)" || return 1
    # WHAT: 判断是否满足时间条件；HOW: 用 -z 检查 found 是否为空并把检查结果作为函数状态；WHY: 没有找到近期更新的条目才允许通过。
    [[ -z "$found" ]]
    # WHAT: 结束时间筛选函数；HOW: 用右花括号封闭 old_enough；WHY: 调用方可以用函数返回状态直接决定是否跳过路径。
}

# WHAT: 准备保存候选路径；HOW: 把 CANDIDATES 初始化为空数组；WHY: 后续以数组位置标识每一个扫描结果。
CANDIDATES=()
# WHAT: 准备保存候选类别；HOW: 把 CATEGORIES 初始化为空数组；WHY: 同一位置的类别决定展示标签和删除授权。
CATEGORIES=()
# WHAT: 准备保存占用量；HOW: 把 SIZES 初始化为空数组；WHY: 保留原始千字节数供统计和网页清单使用。
SIZES=()
# WHAT: 准备保存文件指纹；HOW: 把 IDENTITIES 初始化为空数组；WHY: 删除前需要把当前文件信息与扫描时的记录比较。
IDENTITIES=()
# WHAT: 初始化占用量总计；HOW: 把 TOTAL_KB 设为零；WHY: 即使扫描结果为空也能输出明确的总量。
TOTAL_KB=0

# WHAT: 定义候选项登记函数；HOW: 用 add_candidate 集中执行筛选、分类和记录；WHY: 不同来源的项目需要遵守相同的文件和时间检查。
add_candidate() {
    # WHAT: 准备本次登记的局部变量；HOW: 用 local 接收路径和初始类别，并声明占用量和指纹变量；WHY: 当前项目的临时数据不应影响外层扫描循环。
    local path="$1" category="$2" kb fingerprint
    # WHAT: 检查项目是否存在且不是链接；HOW: 同时测试 -e 和取反的 -L，失败时提前返回零；WHY: 跳过已消失的路径和符号链接，同时继续扫描其他项目。
    [[ -e "$path" && ! -L "$path" ]] || return 0
    # WHAT: 限定可登记的文件类型；HOW: 用 -d 和 -f 接受目录或普通文件，其他类型直接返回；WHY: 套接字和设备等特殊文件不属于普通清理对象。
    [[ -d "$path" || -f "$path" ]] || return 0
    # WHAT: 应用时间筛选；HOW: 调用 old_enough 检查当前路径，未通过时提前返回；WHY: 指定天数后近期有更新的项目应留在候选列表之外。
    old_enough "$path" || return 0
    # WHAT: 记录文件身份和修改时间；HOW: 用 macOS stat 的格式串读取设备号、文件编号和修改时间，失败时跳过；WHY: 删除前可以据此发现路径所指对象或时间戳的变化。
    fingerprint="$(stat -f '%d:%i:%m' "$path" 2>/dev/null)" || return 0
    # WHAT: 计算实际磁盘占用；HOW: 用 du -sk 汇总千字节数，交给 awk 取首行第一列，管道失败时跳过；WHY: 只提取数值可以避免路径中的空格或换行干扰统计。
    kb="$(du -sk "$path" 2>/dev/null | awk 'NR==1 {print $1}')" || return 0
    # WHAT: 检查占用量是否可用于计算；HOW: 用正则要求 kb 只含一位或多位数字；WHY: 空输出或异常文本不能参与后面的数值比较和求和。
    [[ "$kb" =~ ^[0-9]+$ ]] || return 0
    # WHAT: 筛查需要人工核实的缓存或日志；HOW: 用 if 判断初始类别是否为 cache；WHY: 数据和安装包保留各自的授权类别。
    if [[ "$category" == cache ]]; then
        # WHAT: 按项目名称识别需核实的缓存；HOW: 用 ## 去掉路径前缀，再用 case 匹配末段名称；WHY: 同一类缓存可能位于不同的标准目录下。
        case "${path##*/}" in
            # L1 WHAT: 列出常见依赖、应用和迁移缓存；HOW: 从 CocoaPods 等固定名称开始，并用星号匹配 BundleMigration 后缀；WHY: 依赖下载和迁移过程可能需要保留这些文件。
            # L2 WHAT: 补充系统家庭与服务组件；HOW: 用竖线连接家庭共享、定位、支付、云服务等名称；WHY: 这些缓存可能与系统服务的当前状态有关。
            # L3 WHAT: 补充系统代理和迁移工具的缓存；HOW: 将 JetPackCache、权限请求代理和语音服务等名称加入同一匹配分支；WHY: 清理这些已知组件前应先核实用途。
            # L4 WHAT: 补充临时安装和开发工具缓存；HOW: 列出安装目录、浏览器测试工具、编译工具和包管理器的名称；WHY: 这些项目可能含有仍需使用的安装文件或离线依赖。
            # L5 WHAT: 补充编译和构建工具缓存；HOW: 列出 Swift 包管理器、编译器、构建服务和 bun 等名称；WHY: 自动清理可能导致重新下载或构建。
            # L6 WHAT: 补充开发环境及诊断目录；HOW: 加入 Flutter 引擎、编辑器工具、SwiftLint 和诊断报告名称；WHY: 开发依赖及故障排查材料需要人工评估。
            # L7 WHAT: 完成需核实名称的匹配；HOW: 以基带、模拟器和照片搜索项目收尾，并用右圆括号结束模式列表；WHY: 任一列出的名称都应进入同一复核分支。
            CocoaPods | Yarn | Homebrew | Google | LarkShell | *.BundleMigration | \
                familycircled | FamilyCircle | GeoServices | PassKit | CloudKit | GameKit | Animoji | \
                JetPackCache | mbuseragent | AMSDataMigratorTool | askpermissiond | SiriTTS | \
                TemporaryItems | INSTALLATION | ms-playwright-go | node-gyp | pip | typescript | \
                org.swift.swiftpm | swift-frontend | BuildService | prebuild | bun | \
                flutter_engine | vscode-cpptools | SwiftLint | DiagnosticReports | \
                Baseband | CoreSimulator | PhotosSearch.aapbz)
                # WHAT: 提高命中项目的确认要求；HOW: 将 category 改为 review；WHY: 后续会要求明确授权、逐项选择和终端确认。
                category=review
                # WHAT: 结束已知名称的匹配分支；HOW: 用两个分号结束分类赋值；WHY: 无论是否命中名称还要检查占用量。
                ;;
                # WHAT: 结束缓存名称判断；HOW: 用 esac 闭合 case；WHY: 没有命中名称的项目仍可能因体积较大而需要核实。
        esac
        # Large caches can hide downloaded resources, migration data or local build artifacts.
        # WHAT: 按占用量提高确认要求；HOW: 当 kb 不小于 262144 时把类别设为 review；WHY: 达到二百五十六兆字节的缓存也可能包含下载资源或构建产物。
        [[ "$kb" -lt 262144 ]] || category=review
    # WHAT: 结束缓存分类；HOW: 用 fi 收束名称和大小两种检查；WHY: 各类候选都可以用确定后的类别登记。
    fi
    # WHAT: 记录完整路径；HOW: 把带引号的 path 追加到 CANDIDATES；WHY: 保留原始文件名便于报告和精确选择。
    CANDIDATES+=("$path")
    # WHAT: 记录最终分类；HOW: 把 category 追加到 CATEGORIES；WHY: 分类与刚登记的路径使用相同下标。
    CATEGORIES+=("$category")
    # WHAT: 记录磁盘占用量；HOW: 把 kb 追加到 SIZES；WHY: 后面需要按下标读取原始数值并转换显示单位。
    SIZES+=("$kb")
    # WHAT: 记录扫描时的指纹；HOW: 把 fingerprint 追加到 IDENTITIES；WHY: 网页确认和删除前复核可以引用同一份文件身份信息。
    IDENTITIES+=("$fingerprint")
    # WHAT: 更新所有候选项的占用量；HOW: 用算术展开把 kb 加到 TOTAL_KB；WHY: 总量需要使用未四舍五入的数值计算。
    TOTAL_KB=$((TOTAL_KB + kb))
    # WHAT: 结束候选登记函数；HOW: 用右花括号封闭 add_candidate；WHY: 后面可以反复调用同一函数处理不同来源的路径。
}

# WHAT: 遍历用户缓存和日志目录；HOW: 按顺序把 Library 下的 Caches 和 Logs 赋给 root；WHY: 两处的直接子项共用普通缓存和日志的分类规则。
for root in "$SCAN_HOME/Library/Caches" "$SCAN_HOME/Library/Logs"; do
    # WHAT: 检查当前扫描目录；HOW: 用 -d 和取反的 -L 要求目录存在且不是符号链接，否则跳过；WHY: 避免通过目录链接扫描其他位置。
    [[ -d "$root" && ! -L "$root" ]] || continue
    # WHAT: 读取当前目录的每个子项；HOW: 用空 IFS 和 read -r -d 空串接收零字节分隔的路径；WHY: 保持文件名中的空白和反斜杠原样。
    while IFS= read -r -d '' path; do
        # WHAT: 提取子项名称；HOW: 用 ## 删除路径中到最后一个斜杠为止的部分；WHY: 排除规则只针对文件或目录的名称。
        name="${path##*/}"
        # WHAT: 跳过保留前缀的缓存和日志；HOW: 用 case 匹配 com.apple. 和 org.freedesktop. 开头的名称并继续下一轮；WHY: 减少将系统或公共组件文件列为普通清理项的机会。
        case "$name" in com.apple.* | org.freedesktop.*) continue ;; esac
        # WHAT: 登记缓存或日志候选；HOW: 把完整路径和 cache 类别传给 add_candidate；WHY: 统一检查时间和文件类型，并识别需要复核的项目。
        add_candidate "$path" cache
        # WHAT: 限制缓存和日志的枚举深度；HOW: 用进程替换向循环提供 find 在第一层找到的零字节结尾路径；WHY: 以直接子项为清理单位，避免父目录和内部文件重复计数。
    done < <(find "$root" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    # WHAT: 结束缓存与日志目录遍历；HOW: 用 done 收束两个标准目录的循环；WHY: 此时可根据是否为网页执行决定还要扫描哪些位置。
done

# WHAT: 决定是否继续查找应用数据和下载项；HOW: 只在执行模式且 HG_WEB_PLAN 非空时跳过整段；WHY: 网页执行已跳过应用索引，此时判断数据归属会产生误报。
if [[ "$MODE" != execute || -z "${HG_WEB_PLAN:-}" ]]; then
    # WHAT: 遍历常见应用数据目录；HOW: 依次取出 Application Support、Containers 和 HTTPStorages 的完整路径；WHY: 应用支持文件、沙盒数据和网络存储都可能以应用标识命名。
    for root in "$SCAN_HOME/Library/Application Support" "$SCAN_HOME/Library/Containers" "$SCAN_HOME/Library/HTTPStorages"; do
        # WHAT: 排除缺失或链接形式的数据目录；HOW: 用 -d 和取反的 -L 检查 root，失败时继续下一处；WHY: 只处理实际存在的标准数据目录。
        [[ -d "$root" && ! -L "$root" ]] || continue
        # WHAT: 读取数据目录中的子项路径；HOW: 让 read 以零字节为结束标记并保留原始字符；WHY: 带空格和换行的路径仍应作为一个项目处理。
        while IFS= read -r -d '' path; do
            # WHAT: 提取数据项的末段名称；HOW: 用 ## 去掉最后一个斜杠及之前的路径；WHY: 应用标识检查针对末段名称而非完整路径。
            name="${path##*/}"
            # WHAT: 检查名称是否形似应用标识；HOW: 调用 is_app_id，返回非零时跳过当前项目；WHY: 普通文档或不符合标识规则的名称不进入疑似残留列表。
            is_app_id "$name" || continue
            # WHAT: 排除有归属的数据；HOW: 调用 installed_match，找到匹配时继续下一轮；WHY: 已安装的应用及其辅助组件可能仍需要这些数据。
            installed_match "$name" && continue
            # WHAT: 登记待核实的应用数据；HOW: 将完整路径和 data 类别交给 add_candidate；WHY: 未匹配的名称只能提供核实线索，清理还要单独授权。
            add_candidate "$path" data
            # WHAT: 枚举数据目录的直接子项；HOW: 用 find 将深度限制在一层并把零字节路径流交给读取循环；WHY: 避免把单个应用的数据目录拆成多个清理目标。
        done < <(find "$root" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
        # WHAT: 结束应用数据目录遍历；HOW: 用 done 关闭遍历三个数据位置的循环；WHY: 下载目录需要改用文件名后缀判断。
    done

    # WHAT: 指定用户下载目录；HOW: 用 SCAN_HOME 拼接 Downloads 并赋给 root；WHY: 安装包线索只从该用户的标准下载位置收集。
    root="$SCAN_HOME/Downloads"
    # WHAT: 检查下载目录是否可用；HOW: 要求 root 是目录且不是符号链接；WHY: 用户没有该目录或目录指向其他位置时可以跳过扫描。
    if [[ -d "$root" && ! -L "$root" ]]; then
        # WHAT: 逐个读取下载项目；HOW: 用 read 接收以零字节结束的路径并保留原始字符；WHY: 安装包名称可能含空格或换行。
        while IFS= read -r -d '' path; do
            # WHAT: 统一下载项目名称的大小写；HOW: 取路径最后一段并用 tr 转换为小写；WHY: 同一种安装包后缀可以有多种大小写写法。
            lower="$(printf '%s' "${path##*/}" | tr '[:upper:]' '[:lower:]')"
            # WHAT: 按下载项目的名称判断类型；HOW: 用 case 匹配转换后的小写名称；WHY: 可以一次检查多类文件后缀。
            case "$lower" in
                # WHAT: 登记常见安装包或应用；HOW: 匹配磁盘镜像、安装包、应用压缩包和应用后缀，并把原路径按 download 类别登记；WHY: 保留真实路径供用户核实，扩展名只用于初步分类。
                *.dmg | *.pkg | *.mpkg | *.app.zip | *.app) add_candidate "$path" download ;;
                    # WHAT: 结束下载名称匹配；HOW: 用 esac 闭合 case；WHY: 未命中后缀的项目直接留给下一轮处理。
            esac
            # WHAT: 限制下载目录的搜索深度；HOW: 用 find 输出第一层子项的零字节路径流并结束读取循环；WHY: 避免将下载目录内其他文件夹中的内容列为独立候选。
        done < <(find "$root" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
    # WHAT: 结束下载目录检查；HOW: 用 fi 闭合仅在目录可用时执行的分支；WHY: 下载目录缺失时仍可输出其他来源的结果。
    fi

# WHAT: 结束额外候选项的收集；HOW: 用 fi 闭合应用数据和下载项共用的条件；WHY: 网页复核和常规扫描都要继续输出已有候选项。
fi

# WHAT: 判断报告是否需要显示时间限制；HOW: 用 -z 检查 DAYS 是否为空；WHY: 默认全时段和指定天数的筛选条件需要分别说明。
if [[ -z "$DAYS" ]]; then
    # WHAT: 显示无时间限制的扫描范围；HOW: 用 echo 输出全部时间及用户目录范围；WHY: 用户可以了解本轮候选未受天数约束。
    echo "扫描范围：全部时间（只限当前用户的标准应用目录）"
# WHAT: 选择按天筛选的提示；HOW: 用 else 处理 DAYS 非空的情况；WHY: 只有提供天数后才需要在报告中显示这个数字。
else
    # WHAT: 显示本轮筛选天数；HOW: 用双引号展开 DAYS 并输出用户目录范围；WHY: 用户可以核对报告采用的时间门槛。
    echo "扫描范围：最近 $DAYS 天未更新的项目（只限当前用户的标准应用目录）"
# WHAT: 结束时间范围提示；HOW: 用 fi 闭合两个提示分支；WHY: 接下来统一说明本轮应用索引或网页复核情况。
fi
# WHAT: 选择报告中的范围提示；HOW: 检查执行模式和 HG_WEB_PLAN 是否同时生效；WHY: 网页复核跳过了应用索引，空数组无法反映已安装应用的数量。
if [[ "$MODE" == execute && -n "${HG_WEB_PLAN:-}" ]]; then
    # WHAT: 标识复核目标；HOW: 打印缓存和日志范围；WHY: 方便区分预览和执行报告。
    echo "正在复核已选缓存与日志。"
# WHAT: 保留扫描提示；HOW: 选择常规索引分支；WHY: 扫描时继续报告识别到的应用数。
else
    # WHAT: 展示读到的应用标识条数；HOW: 用 ${#INSTALLED_IDS[@]} 计算数组长度；WHY: 数组中也有辅助组件和重复条目，计数反映的是索引记录数。
    echo "识别到 ${#INSTALLED_IDS[@]} 个应用 Bundle ID。"
# WHAT: 结束范围提示；HOW: 闭合条件；WHY: 统一进入候选项报告。
fi
# WHAT: 遍历所有待报告的候选项；HOW: 从零开始递增 i，直到达到 CANDIDATES 的长度；WHY: 同一下标可以访问路径、分类和占用量。
for ((i = 0; i < ${#CANDIDATES[@]}; i++)); do
    # WHAT: 选择候选项的显示名称；HOW: 用 case 检查 CATEGORIES 中第 i 项的类别；WHY: 报告使用中文标签帮助用户理解不同的确认要求。
    case "${CATEGORIES[$i]}" in
        # WHAT: 标记普通缓存和日志；HOW: 将 cache 映射成缓存和日志的标签；WHY: 用户可以识别默认执行模式会考虑的项目。
        cache) label="缓存/日志" ;;
        # WHAT: 标记需要人工核实的项目；HOW: 把 review 映射成重要缓存、大体积缓存或诊断提示；WHY: 提醒用户先确认这些项目的用途。
        review) label="重要或大体积缓存/诊断（需人工核实）" ;;
        # WHAT: 标记归属待核实的应用数据；HOW: 为 data 使用带有索引匹配说明的标签；WHY: 缺少匹配只能说明本轮索引没有找到归属。
        data) label="待核实应用数据（未匹配应用索引，不代表已卸载）" ;;
        # WHAT: 标记下载的安装包或应用；HOW: 为 download 设置仅供核实的标签；WHY: 用户需要自行判断下载项目是否仍有用途。
        download) label="下载的安装包或应用（仅供核实）" ;;
            # WHAT: 结束类别标签选择；HOW: 用 esac 闭合四种分类的匹配；WHY: 所有候选项都能使用同一种报告格式。
    esac
    # WHAT: 输出一条候选记录；HOW: 用 printf 依次展示标签、格式化后的大小和原始路径；WHY: 用户可以在同一行核对项目性质、占用量和位置。
    printf '[%s] %s | %s\n' "$label" "$(format_size "${SIZES[$i]}")" "${CANDIDATES[$i]}"
    # WHAT: 结束候选报告循环；HOW: 用 done 完成逐项输出；WHY: 所有项目列出后再展示合计数值。
done
# L1 WHAT: 准备汇总报告；HOW: 用 printf 的两个字符串占位符显示数量和占用，并附上估算说明；WHY: 列出的项目可能需要额外核实，合计数值只反映扫描结果。
# L2 WHAT: 提供合计数量和大小；HOW: 用数组长度统计项目数，并调用 format_size 转换 TOTAL_KB；WHY: 总量和单项使用相同的单位换算方式。
printf '合计 %s 项，约 %s（磁盘占用估算，不代表均可安全删除）。\n' \
    "${#CANDIDATES[@]}" "$(format_size "$TOTAL_KB")"

# WHAT: 区分只读扫描和实际清理；HOW: 用条件判断 MODE 是否不同于 execute；WHY: 只读请求可以导出报告并提前结束，避免进入删除流程。
if [[ "$MODE" != execute ]]; then
    # WHAT: 提供网页扫描记录；HOW: 仅在本机服务指定独立输出文件时启用；WHY: 保持终端报告兼容并避免从显示文本识别路径。
    if [[ -n "${HG_WEB_SCAN:-}" ]]; then
        # WHAT: 校验网页扫描的输出位置；HOW: 要求绝对路径且不是符号链接；WHY: 预览只能写入调用方指定的独立记录文件。
        [[ "$HG_WEB_SCAN" == /* && ! -L "$HG_WEB_SCAN" ]] || die "无效的网页扫描文件路径"
        # WHAT: 限制导出操作的文件权限；HOW: 在子 Shell 中设置权限与重定向；WHY: CLI 的其他文件不受设置影响。
        (
            # WHAT: 限制新清单的访问权限；HOW: 用 umask 077 去掉组内用户和其他用户的读写执行权限；WHY: 清单中的绝对路径可能包含个人信息。
            umask 077
            # WHAT: 防止覆盖现有普通文件；HOW: 用 set -C 让后面的输出重定向拒绝截断已有普通文件；WHY: 预览应使用本次调用新建的清单。
            set -C
            # WHAT: 逐项导出候选；HOW: 遍历现有候选数组的下标；WHY: 将原始路径与分类、大小和身份一一对应。
            for ((i = 0; i < ${#CANDIDATES[@]}; i++)); do
                # WHAT: 写入一条候选记录；HOW: 用 printf 依次输出分类、千字节数、完整路径和指纹，每个字段后加一个零字节，写入失败则退出；WHY: 文件名可以含换行，却不能含零字节。
                printf '%s\0%s\0%s\0%s\0' "${CATEGORIES[$i]}" "${SIZES[$i]}" "${CANDIDATES[$i]}" "${IDENTITIES[$i]}" || exit 1
                # WHAT: 将所有候选记录写入清单；HOW: 在 done 后用重定向符号把整个循环的标准输出送到 HG_WEB_SCAN 指定的文件；WHY: 只需打开文件一次，零个候选项时也会创建空文件。
            done >"$HG_WEB_SCAN"
            # WHAT: 返回网页导出结果；HOW: 利用子 Shell 的状态并向上传递失败；WHY: 服务不能把失败文件当作正常空清单。
        ) || exit 1
        # WHAT: 结束网页导出；HOW: 关闭条件分支；WHY: 普通只读扫描继续输出原有提示。
    fi
    # WHAT: 告知用户只读扫描完成；HOW: 用 echo 输出完成提示；WHY: 用户可以确认这次操作只查看了候选项。
    echo "只读扫描完成；未删除文件。"
    # WHAT: 正常结束只读请求；HOW: 用 exit 0 返回成功；WHY: 避免继续执行后面的目标选择和删除代码。
    exit 0
# WHAT: 结束只读流程分支；HOW: 用 fi 闭合模式判断；WHY: 只有执行模式能够继续准备清理目标。
fi

# WHAT: 准备保存待删除的项目下标；HOW: 将 TARGETS 初始化为空数组；WHY: 复用候选数组中的路径、分类、大小和指纹。
TARGETS=()
# WHAT: 初始化敏感项目标记；HOW: 把 SENSITIVE 设为零；WHY: 只有选中需要额外核实的类别时才须强制交互确认。
SENSITIVE=0
# WHAT: 逐项校验用户选择；HOW: 用带引号的数组展开遍历 SELECTIONS；WHY: 每个显式选择都必须出现在本轮扫描中。
for selection in "${SELECTIONS[@]}"; do
    # WHAT: 重置当前路径的匹配状态；HOW: 把 found 设为零；WHY: 上一个路径的匹配结果不能影响这次判断。
    found=0
    # WHAT: 遍历本轮候选项；HOW: 用 i 从零开始逐项访问 CANDIDATES；WHY: 需要找到路径对应的下标才能核对类别授权。
    for ((i = 0; i < ${#CANDIDATES[@]}; i++)); do
        # WHAT: 比较所选路径和候选路径；HOW: 在双引号内按完整字符串比较两个值；WHY: 路径中的星号或问号应按普通字符处理。
        if [[ "$selection" == "${CANDIDATES[$i]}" ]]; then
            # WHAT: 记录路径已经匹配；HOW: 将 found 设为一；WHY: 结束搜索后可以区分已找到和完全未找到的情况。
            found=1
            # WHAT: 按匹配项的类别检查授权；HOW: 用 case 读取同一下标的 CATEGORIES 元素；WHY: 普通缓存以外的类别需要各自对应的开关。
            case "${CATEGORIES[$i]}" in
                # WHAT: 识别所选应用数据；HOW: 匹配 data 类别；WHY: 持久数据需要专门的删除许可。
                data)
                    # WHAT: 核对应用数据许可；HOW: 要求 INCLUDE_DATA 等于一，否则调用 die 并显示路径；WHY: 选择路径本身不足以授权清理应用数据。
                    [[ "$INCLUDE_DATA" -eq 1 ]] || die "应用数据需要 --include-data：$selection"
                    # WHAT: 标记本次选择含敏感数据；HOW: 将 SENSITIVE 设为一；WHY: 后面必须要求交互终端确认。
                    SENSITIVE=1
                    # WHAT: 结束应用数据授权分支；HOW: 用两个分号收束当前类别检查；WHY: 安装包使用独立的授权条件。
                    ;;
                # WHAT: 识别所选下载项；HOW: 匹配 download 类别；WHY: 安装包或已下载的应用需要专门许可。
                download)
                    # WHAT: 核对下载项许可；HOW: 要求 INCLUDE_DOWNLOADS 等于一，否则调用 die 并显示路径；WHY: 下载项目可能仍被用户用于安装或备份。
                    [[ "$INCLUDE_DOWNLOADS" -eq 1 ]] || die "安装包需要 --include-downloads：$selection"
                    # WHAT: 记录下载项需要人工确认；HOW: 把 SENSITIVE 设为一；WHY: 即使同时选中了普通缓存，本轮也需要交互确认。
                    SENSITIVE=1
                    # WHAT: 结束下载项授权分支；HOW: 用两个分号收束当前类别检查；WHY: 高风险缓存有自己的授权条件。
                    ;;
                # WHAT: 识别需要人工核实的项目；HOW: 匹配 review 类别；WHY: 已知重要缓存和大体积缓存都使用这一类别。
                review)
                    # WHAT: 核对高风险缓存许可；HOW: 要求 INCLUDE_REVIEW 等于一，否则调用 die 并显示路径；WHY: 用户需要明确允许清理这类缓存。
                    [[ "$INCLUDE_REVIEW" -eq 1 ]] || die "高风险缓存需要 --include-review：$selection"
                    # WHAT: 标记高风险项目需要交互确认；HOW: 将 SENSITIVE 设为一；WHY: 后面应拒绝无人值守的删除请求。
                    SENSITIVE=1
                    # WHAT: 结束高风险缓存授权分支；HOW: 用两个分号完成当前类别的处理；WHY: 该路径的授权检查已经完成。
                    ;;
                    # WHAT: 结束类别授权判断；HOW: 用 esac 闭合 case；WHY: 普通缓存没有额外分支，可以直接通过这一阶段。
            esac
            # WHAT: 停止搜索当前所选路径；HOW: 用 break 退出内层候选循环；WHY: 已经找到匹配并核实授权，无需继续比较其他候选路径。
            break
        # WHAT: 结束匹配成功时的处理；HOW: 用 fi 闭合完整路径比较条件；WHY: 路径不匹配时应继续检查下一条候选记录。
        fi
        # WHAT: 结束当前选择的候选搜索；HOW: 用 done 关闭内层遍历；WHY: 现在可以根据 found 判断有没有匹配项。
    done
    # WHAT: 拒绝扫描结果之外的选择；HOW: 要求 found 等于一，否则调用 die 并指出所选路径；WHY: 即使指定绝对路径也不能绕过本轮范围和时间筛选。
    [[ "$found" -eq 1 ]] || die "所选路径不在本次扫描中：$selection"
    # WHAT: 结束全部选择的授权检查；HOW: 用 done 闭合选择列表循环；WHY: 所有显式请求都通过检查后才开始生成清理目标。
done
# WHAT: 按扫描顺序建立目标列表；HOW: 用 i 依次遍历 CANDIDATES 的下标；WHY: 同一候选只需按本次扫描顺序加入一次。
for ((i = 0; i < ${#CANDIDATES[@]}; i++)); do
    # WHAT: 判断用户是否逐项选择；HOW: 用数组长度检查 SELECTIONS 是否非空；WHY: 显式选择时只保留匹配的项目，空选择时采用默认规则。
    if [[ "${#SELECTIONS[@]}" -gt 0 ]]; then
        # WHAT: 初始化当前候选的选择状态；HOW: 把 found 设为零；WHY: 每个候选项都要单独确认是否被选中。
        found=0
        # WHAT: 遍历所有已校验的路径；HOW: 用带引号的数组展开逐一取得 selection；WHY: 一个候选项可能出现在用户提供的任意位置。
        for selection in "${SELECTIONS[@]}"; do
            # WHAT: 标记已选中的候选；HOW: 按完整字符串比较路径，匹配时把 found 设为一；WHY: 重复传入同一选择也只需记录一次命中。
            [[ "$selection" == "${CANDIDATES[$i]}" ]] && found=1
            # WHAT: 结束当前候选的选择比对；HOW: 用 done 闭合路径循环；WHY: 找到任意匹配后标记会保持为一。
        done
        # WHAT: 跳过未选中的候选；HOW: 用 found 和一比较，失败时继续外层循环；WHY: 显式指定路径后不应自动清理其他普通缓存。
        [[ "$found" -eq 1 ]] || continue
    # WHAT: 进入默认选择分支；HOW: 用 else 处理没有 --select 的情况；WHY: 此时按项目类别决定清理范围。
    else
        # WHAT: 只保留普通缓存和日志；HOW: 用类别等于 cache 的条件过滤，其他项目直接跳过；WHY: 默认清理不应包含需人工核实的项目。
        [[ "${CATEGORIES[$i]}" == cache ]] || continue
    # WHAT: 结束目标选择条件；HOW: 用 fi 合并显式选择和默认选择的处理；WHY: 通过任一规则的项目都可以登记为目标。
    fi
    # WHAT: 登记待清理的下标；HOW: 将 i 追加到 TARGETS；WHY: 删除时可从原候选数组取回对应的路径和指纹。
    TARGETS+=("$i")
    # WHAT: 结束清理目标收集；HOW: 用 done 完成候选遍历；WHY: 网页清单比较和确认提示需要完整的目标列表。
done

# WHAT: 核对网页确认的清单；HOW: 在首次删除前比较本次选中记录和预览快照；WHY: 已替换、重新分类或大小变化的项目需要重新确认。
if [[ -n "${HG_WEB_PLAN:-}" ]]; then
    # WHAT: 检查网页执行范围；HOW: 要求精确选择且不含敏感项目；WHY: 不能把空选择扩展为全部缓存或绕过终端确认。
    [[ "${#SELECTIONS[@]}" -gt 0 && "$SENSITIVE" -eq 0 ]] || die "网页清理仅支持已选的普通缓存和日志"
    # WHAT: 按扫描顺序取出选中项；HOW: 遍历 TARGETS 中保存的候选下标；WHY: 逐字节比较要求记录的顺序也与网页清单一致。
    for i in "${TARGETS[@]}"; do
        # WHAT: 重建本次选中项的记录；HOW: 用同一个下标读取分类、占用、路径和指纹，每个字段后输出零字节；WHY: 两次记录格式一致才能识别实际数据的差异。
        printf '%s\0%s\0%s\0%s\0' "${CATEGORIES[$i]}" "${SIZES[$i]}" "${CANDIDATES[$i]}" "${IDENTITIES[$i]}"
        # WHAT: 检查网页确认的清单是否仍然匹配；HOW: 用管道把循环输出送给 cmp，参数 - 表示从标准输入读取，-s 静默比较；WHY: 文件有差异或比较失败时要在删除前退出。
    done | /usr/bin/cmp -s "$HG_WEB_PLAN" - || die "清理清单已变化，请重新扫描"
# WHAT: 结束网页校验；HOW: 关闭条件分支；WHY: 终端仍沿用原有交互规则。
fi
# WHAT: 检查有无清理目标；HOW: 用数组长度判断是否大于零，空列表时进入花括号内的命令组；WHY: 没有目标时无需提示删除确认。
[[ "${#TARGETS[@]}" -gt 0 ]] || {
    # WHAT: 报告没有可清理项目；HOW: 用 echo 输出空目标提示；WHY: 用户可以区分无匹配和实际删除成功。
    echo "无符合要求的清理目标。"
    # WHAT: 正常结束空目标请求；HOW: 用 exit 0 返回成功；WHY: 扫描没有命中可清理项属于正常结果。
    exit 0
    # WHAT: 结束空目标处理；HOW: 用右花括号闭合仅在目标为空时执行的命令组；WHY: 有目标时继续展示删除提示。
}
# WHAT: 提示待清理数量和缓存重建成本；HOW: 用 printf 插入 TARGETS 的元素数；WHY: 用户在确认前可以评估删除范围和后续下载或构建开销。
printf '将清理 %s 项；注意缓存可能需要软件重新下载或构建。\n' "${#TARGETS[@]}"
# WHAT: 检查敏感请求是否来自交互终端；HOW: 同时检查 SENSITIVE 为一且标准输入的文件描述符零未连接终端；WHY: 敏感项目要求用户在终端亲自确认。
if [[ "$SENSITIVE" -eq 1 && ! -t 0 ]]; then
    # WHAT: 拒绝无人值守的敏感清理；HOW: 用 die 输出交互终端要求并结束脚本；WHY: 管道输入和定时任务不能替代人工确认。
    die "高风险缓存/安装包/疑似残留数据只能在交互终端确认，不支持无人值守删除"
# WHAT: 结束敏感终端检查；HOW: 用 fi 闭合拒绝分支；WHY: 已通过终端检查的请求再决定是否需要输入确认词。
fi
# WHAT: 判断是否需要手动确认；HOW: 检查 YES 是否等于零；WHY: 只有获准使用 --yes 的普通项目可以跳过输入步骤。
if [[ "$YES" -eq 0 ]]; then
    # WHAT: 要求标准输入连接终端；HOW: 用 -t 0 检查输入来源，失败时调用 die；WHY: 普通缓存的非交互清理也必须显式提供 --yes。
    [[ -t 0 ]] || die "非交互终端请为缓存/日志使用 --yes；敏感数据须在交互终端操作"
    # WHAT: 读取用户确认词；HOW: 用 read -r -p 显示提示并把输入保存在 answer，保留反斜杠；WHY: 用户必须主动输入指定的确认词。
    read -r -p "输入 DELETE 确认删除上述目标：" answer
    # WHAT: 检查用户是否确认删除；HOW: 将 answer 与大写 DELETE 比较，失败时进入取消命令组；WHY: 空输入、不同大小写和其他回答都不能授权删除。
    [[ "$answer" == DELETE ]] || {
        # WHAT: 告知用户操作已取消；HOW: 用 echo 输出取消消息；WHY: 此时尚未开始删除任何目标。
        echo "已取消，未删除。"
        # WHAT: 以取消状态结束脚本；HOW: 用 exit 1 返回非零状态；WHY: 调用方需要区分用户取消和正常完成。
        exit 1
        # WHAT: 结束取消处理；HOW: 用右花括号闭合确认失败时执行的命令组；WHY: 输入正确时直接继续执行确认分支之后的代码。
    }
# WHAT: 结束手动确认流程；HOW: 用 fi 闭合 YES 条件；WHY: 手动确认和获准自动确认的请求从这里进入同一删除流程。
fi

# WHAT: 初始化成功删除计数；HOW: 将 removed 设为零；WHY: 最终报告要统计实际移除的项目数量。
removed=0
# WHAT: 初始化失败与跳过计数；HOW: 将 failed 设为零；WHY: 路径变化和删除失败都需要影响最终退出状态。
failed=0
# WHAT: 初始化已删除项目的占用量；HOW: 将 removed_kb 设为零；WHY: 释放空间估算只累计成功删除的目标。
removed_kb=0
# WHAT: 记录删除前的可用空间；HOW: 用 df -Pk 查询用户目录所在文件系统，取第二行第四列的可用千字节数；WHY: 为后续比较磁盘可用空间的变化提供基准。
before_free="$(df -Pk "$SCAN_HOME" 2>/dev/null | awk 'NR==2 {print $4}')"
# WHAT: 逐项处理已确认的目标；HOW: 遍历 TARGETS 保存的候选下标；WHY: 每个项目在删除前都要单独复核。
for i in "${TARGETS[@]}"; do
    # WHAT: 取出待删除的完整路径；HOW: 用当前下标从 CANDIDATES 中读取 path；WHY: 使用扫描时记录的原始路径执行检查和删除。
    path="${CANDIDATES[$i]}"
    # WHAT: 提取目标父目录；HOW: 用 % 去掉最后一个斜杠和末段名称；WHY: 后面要检查目标是否位于允许清理的目录下一层。
    parent="${path%/*}"
    # Revalidate direct-child whitelist, symlink ancestors, existence and inode/mtime.
    # WHAT: 检查目标的直接父目录；HOW: 用 case 将 parent 与允许的完整路径逐一匹配；WHY: 只允许处理限定位置的直接子项。
    case "$parent" in
        # L1 WHAT: 列出缓存、日志和应用支持目录；HOW: 将三个以 SCAN_HOME 为基准的路径加引号并用竖线连接；WHY: 按完整路径匹配可以排除同名的其他目录。
        # L2 WHAT: 补齐容器、网络存储和下载目录；HOW: 追加三个许可路径并以空分支结束匹配；WHY: 这些目录的直接子项可以继续接受身份复核。
        "$SCAN_HOME/Library/Caches" | "$SCAN_HOME/Library/Logs" | "$SCAN_HOME/Library/Application Support" | \
            "$SCAN_HOME/Library/Containers" | "$SCAN_HOME/Library/HTTPStorages" | "$SCAN_HOME/Downloads") ;;
        # WHAT: 捕获其他父目录；HOW: 用星号进入默认分支；WHY: 不在允许列表内的路径必须跳过。
        *)
            # WHAT: 报告异常路径；HOW: 用 echo 将完整路径写入标准错误；WHY: 调用者可以定位哪些目标被目录检查拦下。
            echo "跳过异常路径：$path" >&2
            # WHAT: 累计一次路径检查失败；HOW: 用算术展开把 failed 加一；WHY: 跳过异常目标也需要反映在最终报告里。
            failed=$((failed + 1))
            # WHAT: 跳过当前异常目标；HOW: 用 continue 直接开始下一轮；WHY: 不让未经许可的路径进入删除命令。
            continue
            # WHAT: 结束异常路径分支；HOW: 用两个分号结束默认匹配；WHY: 父目录允许列表到此完整。
            ;;
            # WHAT: 结束父目录检查；HOW: 用 esac 闭合 case；WHY: 通过检查的项目还要核对文件身份和时间。
    esac
    # WHAT: 重新读取文件指纹；HOW: 用 stat 读取与扫描时相同的设备号、文件编号和修改时间，失败时将 current 清空；WHY: 目标消失或无法读取时要触发后面的跳过条件。
    current="$(stat -f '%d:%i:%m' "$path" 2>/dev/null)" || current=
    # L1 WHAT: 检查目标身份和链接状态；HOW: 比较 current 与原始指纹，并用 -L 检查目标和父目录；WHY: 目标被替换、无法读取或改成符号链接时要停止处理该项。
    # L2 WHAT: 复核上层目录和修改时间；HOW: 检查 Library 是否为符号链接，并在前面条件均通过后再次调用 old_enough；WHY: 扫描后可能出现新的文件更新或目录链接变化。
    if [[ -z "$current" || "$current" != "${IDENTITIES[$i]}" || -L "$path" || -L "$parent" ||
        -L "$SCAN_HOME/Library" ]] || ! old_enough "$path"; then
        # WHAT: 报告未通过删除前复核的项目；HOW: 用 echo 把跳过提示和路径写到标准错误；WHY: 用户可以查明哪些目标因变化或安全检查被保留。
        echo "跳过已变更或不安全的目标：$path" >&2
        # WHAT: 统计复核未通过的项目；HOW: 用算术展开将 failed 加一；WHY: 报告要包含未执行删除的目标。
        failed=$((failed + 1))
        # WHAT: 跳过未通过复核的路径；HOW: 用 continue 进入下一个目标；WHY: 后面的删除命令只处理通过本次检查的项目。
        continue
    # WHAT: 结束删除前安全检查；HOW: 用 fi 闭合跳过分支；WHY: 仍符合条件的路径可以进入删除操作。
    fi
    # WHAT: 删除目标并核对结果；HOW: 用系统 rm 递归强制删除，-x 限制跨文件系统遍历，-- 结束选项，再检查路径和链接均已消失；WHY: 只有命令成功且目标确实不再存在时才计入成功。
    if /bin/rm -rfx -- "$path" && [[ ! -e "$path" && ! -L "$path" ]]; then
        # WHAT: 报告已删除项目；HOW: 用 printf 输出扫描时的格式化占用量和原始路径；WHY: 文件已删除后仍能从候选记录中读取它的大小。
        printf '已删除：%s | %s\n' "$(format_size "${SIZES[$i]}")" "$path"
        # WHAT: 累计成功删除的项目数；HOW: 将 removed 加一；WHY: 最终计数以实际删除结果为准。
        removed=$((removed + 1))
        # WHAT: 累计已删除项目的估算占用量；HOW: 把同一下标的 SIZES 数值加到 removed_kb；WHY: 用原始千字节数汇总可以减少逐项显示时的舍入误差。
        removed_kb=$((removed_kb + ${SIZES[$i]}))
    # WHAT: 处理删除或结果核对失败；HOW: 用 else 接收 rm 失败或路径仍存在的情况；WHY: 失败目标不能计入已释放空间。
    else
        # WHAT: 报告删除失败的路径；HOW: 用 printf 将路径和错误说明写入标准错误；WHY: 用户可以按路径检查未清理的项目。
        printf '删除失败：%s\n' "$path" >&2
        # WHAT: 累计一次删除失败；HOW: 将 failed 加一；WHY: 有任何目标未成功处理时脚本应返回失败状态。
        failed=$((failed + 1))
    # WHAT: 结束单项删除结果判断；HOW: 用 fi 合并成功与失败分支；WHY: 一次失败后仍可以处理其他已确认的目标。
    fi
    # WHAT: 结束目标删除循环；HOW: 用 done 完成 TARGETS 中的所有项目；WHY: 在全部尝试完成后才能统计整体效果。
done
# WHAT: 记录删除后的可用空间；HOW: 用与删除前相同的 df -Pk 和 awk 取值方式读取文件系统可用千字节数；WHY: 两次结果采用相同单位和位置才能比较。
after_free="$(df -Pk "$SCAN_HOME" 2>/dev/null | awk 'NR==2 {print $4}')"
# L1 WHAT: 传入删除结果统计；HOW: 用 awk 的 -v 选项传递成功数、失败数和占用量；WHY: 报告需要同时反映完成情况和按目标估算的释放空间。
# L2 WHAT: 传入前后可用空间并开始计算；HOW: 用 -v 设置 before 和 after，再用 BEGIN 直接处理传入值；WHY: 不必读取其他文件就能计算磁盘可用量变化。
# L3 WHAT: 判断估算释放量是否达到一吉字节；HOW: 比较 kb 与 1048576；WHY: 较大的占用量适合使用 GB 单位展示。
# L4 WHAT: 输出较大的释放量估算；HOW: 用 printf 展示成功数、失败数和除以 1048576 后保留三位小数的 GB 数值；WHY: 让总量采用与候选报告一致的换算规则。
# L5 WHAT: 选择较小释放量的输出方式；HOW: 用 else 处理低于一吉字节的结果；WHY: 小体积和零释放量可以用 MB 展示。
# L6 WHAT: 输出较小的释放量估算；HOW: 用 printf 把千字节数除以 1024 并保留一位小数，同时列出计数；WHY: 用户可以读到适合小项目的占用单位。
# L7 WHAT: 检查两次磁盘统计是否有效；HOW: 用数字正则要求 before 和 after 都是非空的十进制整数；WHY: 缺失或异常值不能直接用于计算空间变化。
# L8 WHAT: 计算可用空间的净变化；HOW: 用删除后的可用量减去删除前的可用量；WHY: 正值代表可用空间增加，负值代表可用空间减少。
# L9 WHAT: 判断空间变化的幅度；HOW: 检查 delta 是否达到正或负 1048576 千字节；WHY: 增加和减少都按变化幅度选择显示单位。
# L10 WHAT: 显示较大的磁盘空间变化；HOW: 将差值换算为 GB，用带符号的三位小数输出并提示快照和缓存重建的影响；WHY: 磁盘可用量还受其他文件系统活动影响。
# L11 WHAT: 选择较小变化量的显示方式；HOW: 用 else 处理绝对值低于一吉字节的差值；WHY: 较小的增减量用 MB 更易阅读。
# L12 WHAT: 显示较小的磁盘空间变化；HOW: 把差值除以 1024 并输出带符号的一位小数和影响因素；WHY: 用户可以直接看出空间增减方向及变化幅度。
# L13 WHAT: 结束可用空间变化计算；HOW: 用右花括号闭合数字校验分支；WHY: 磁盘统计不可用时仍能保留之前的删除结果报告。
# L14 WHAT: 结束汇总程序；HOW: 用右花括号结束 BEGIN，再用单引号关闭 awk 程序；WHY: 后面的退出状态判断由 Bash 执行。
awk -v items="$removed" -v failed="$failed" -v kb="$removed_kb" \
    -v before="$before_free" -v after="$after_free" 'BEGIN {
  if (kb >= 1048576)
    printf "完成：删除 %d 项，失败或跳过 %d 项；按目标文件估算释放 %.3f GB。\n", items, failed, kb/1048576
  else
    printf "完成：删除 %d 项，失败或跳过 %d 项；按目标文件估算释放 %.1f MB。\n", items, failed, kb/1024
  if (before ~ /^[0-9]+$/ && after ~ /^[0-9]+$/) {
    delta = after - before
    if (delta >= 1048576 || delta <= -1048576)
      printf "磁盘可用空间变化：%+.3f GB；APFS 快照、缓存重建等可能影响此数值。\n", delta/1048576
    else
      printf "磁盘可用空间变化：%+.1f MB；APFS 快照、缓存重建等可能影响此数值。\n", delta/1024
  }
}'
# WHAT: 返回本轮清理结果；HOW: 把 failed 与零比较并使用最后一条条件命令的退出状态；WHY: 任何失败或跳过都会让调用方收到非零结果。
[[ "$failed" -eq 0 ]]
