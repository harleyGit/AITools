#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 通过 env 在 PATH 查找 bash；WHY: 兼容 macOS 随附的 Bash 3.2。
# WHAT: 启用管道失败状态；HOW: 设置 pipefail 选项；WHY: 防止上游命令错误被管道隐藏。
set -o pipefail

# WHAT: 定义帮助输出函数；HOW: 集中提供调用示例和参数说明；WHY: 用户可先了解脚本的清理规则。
usage() {
    # L1 WHAT: 启动带引号的帮助文档；HOW: cat 读取 EOF 之间的字面文本；WHY: 不展开示例里的波浪号等字符。
    # L2 WHAT: 标明用法；HOW: 显示帮助标题；WHY: 方便初学者区分示例和参数说明。
    # L3 WHAT: 展示只读预览入口；HOW: 写出不带执行选项的命令；WHY: 让用户先查看计划。
    # L4 WHAT: 展示交互执行入口；HOW: 写出 execute 参数和报告默认位置；WHY: 明确实际清理会要求确认。
    # L5 WHAT: 展示自动执行入口；HOW: 在 execute 后增加 yes；WHY: 供预览后的非交互任务使用。
    # L6 WHAT: 展示保留数量设置；HOW: 通过 keep 传入数量；WHY: 允许调整每组保留下限。
    # L7 WHAT: 展示近期保护设置；HOW: 通过 days 传入天数；WHY: 让近期改动继续保留。
    # L8 WHAT: 展示报告路径设置；HOW: 通过 report 传入路径；WHY: 允许用户指定日志位置。
    # L10 WHAT: 解释缓存类别名称；HOW: 对比 Release 版本尾缀与 External 哈希；WHY: 避免把哈希快照误认作语义版本。
    # L11 WHAT: 解释近期保留规则；HOW: 按最近改动时间保护目录及其文件；WHY: 近期使用项不应进入清理计划。
    # L12 WHAT: 解释保留数补足规则；HOW: 从较新非近期目录补足 keep 数；WHY: 近期项目超过下限时仍全部保留。
    # L13 WHAT: 结束帮助文档；HOW: 使用与开头匹配的 EOF 标记；WHY: 后续 Shell 命令恢复执行。
    cat <<'EOF'
用法：
  prune-cocoapods-cache.sh                 只读预览：保留每组最新 3 项及最近 15 天全部项目
  prune-cocoapods-cache.sh --execute       确认后清理；报告默认写入 ~/Desktop
  prune-cocoapods-cache.sh --execute --yes  非交互运行（请先预览）
  prune-cocoapods-cache.sh --keep 2        每个 Pod 的 Release/External 各至少保留 2 项
  prune-cocoapods-cache.sh --days 15       最近 N 天内有改动的项目无条件保留
  prune-cocoapods-cache.sh --report PATH   额外指定输出日志路径

Release 的目录名是版本-校验后缀；External 是哈希快照，无法保证对应语义版本。
按最近改动时间优先排序：最近 N 天的目录及其文件全部保留，
然后从较新的剩余目录补足到 --keep 项（默认 3）；因此近期项目超过 3 项时全保留。
EOF
    # WHAT: 完成帮助函数；HOW: 闭合函数体；WHY: 终端可以在开始任何扫描前查看用法。
}

# WHAT: 定义统一错误处理函数；HOW: 打印参数并以状态码 2 退出；WHY: 让无效输入可识别且不继续操作。
die() {
    # WHAT: 输出错误文本；HOW: 使用固定 printf 格式并传入参数；WHY: 防止错误内容被当作格式字符串。
    printf '错误：%s\n' "$*" >&2
    # WHAT: 返回参数错误状态；HOW: 以 2 结束脚本；WHY: 让调用方区分用法错误。
    exit 2
    # WHAT: 完成错误处理；HOW: 用右花括号结束函数；WHY: 后续参数检查可以独立调用。
}

# WHAT: 选择默认预览模式；HOW: 设置 MODE 为 preview；WHY: 未明确执行时不删除文件。
MODE=preview
# WHAT: 设置每组默认保留数量；HOW: 令 KEEP 等于 3；WHY: 给清理提供保守下限。
KEEP=3
# WHAT: 设置近期保护默认天数；HOW: 令 DAYS 等于 15；WHY: 保护最近使用的缓存。
DAYS=15
# WHAT: 默认要求交互确认；HOW: 将 YES 初始化为 0；WHY: 执行删除前需要明确授权。
YES=0
# WHAT: 设置 CocoaPods 缓存根路径；HOW: 从 HOME 拼出用户缓存位置；WHY: 不依赖启动脚本时的工作目录。
CACHE="$HOME/Library/Caches/CocoaPods/Pods"
# WHAT: 初始化报告路径；HOW: 令 REPORT 为空；WHY: 后续据此生成默认路径或采用用户输入。
REPORT=
# WHAT: 遍历命令行选项；HOW: 只要还有参数就继续循环；WHY: 确保每个选项都经过检查。
while [[ $# -gt 0 ]]; do
    # WHAT: 分派当前选项；HOW: 用 case 匹配第一个参数；WHY: 只接受脚本明确支持的选项。
    case "$1" in
        # WHAT: 处理帮助选项；HOW: 匹配长短两种写法；WHY: 用户请求说明时不进入清理。
        --help | -h)
            # WHAT: 输出帮助文本；HOW: 调用 usage 函数；WHY: 集中维护所有用法说明。
            usage
            # WHAT: 成功结束帮助请求；HOW: 返回状态码 0；WHY: 表示说明已正常打印。
            exit 0
            # WHAT: 结束帮助匹配项；HOW: 用双分号终止分支；WHY: 结束当前 case 动作。
            ;;
        # WHAT: 处理执行选项；HOW: 匹配 --execute；WHY: 只有显式选择时才进入删除模式。
        --execute)
            # WHAT: 切换执行模式；HOW: 把 MODE 设为 execute；WHY: 后续流程据此执行确认和删除。
            MODE=execute
            # WHAT: 消耗已识别选项；HOW: 用 shift 移除第一个参数；WHY: 防止重复解析。
            shift
            # WHAT: 结束执行选项分支；HOW: 用双分号关闭匹配项；WHY: 继续处理其他参数。
            ;;
        # WHAT: 处理免确认选项；HOW: 匹配 --yes；WHY: 支持已预览后的自动执行。
        --yes)
            # WHAT: 启用免交互状态；HOW: 将 YES 设为 1；WHY: 执行时不等待终端输入。
            YES=1
            # WHAT: 消耗已识别选项；HOW: 用 shift 移除当前参数；WHY: 继续解析剩余参数。
            shift
            # WHAT: 结束免确认选项分支；HOW: 用双分号结束匹配；WHY: 回到参数循环。
            ;;
        # WHAT: 处理保留数量选项；HOW: 匹配 --keep；WHY: 允许用户设置每组保留下限。
        --keep)
            # WHAT: 检查保留数量是否给出；HOW: 要求至少两个参数；WHY: 防止读取缺失值。
            [[ $# -ge 2 ]] || die "--keep 需要 2 或 3"
            # WHAT: 保存保留数量；HOW: 把第二个参数写入 KEEP；WHY: 稍后统一验证取值。
            KEEP="$2"
            # WHAT: 消耗选项和值；HOW: shift 2 前进两个参数；WHY: 避免数值被重新解析。
            shift 2
            # WHAT: 结束保留数量分支；HOW: 用双分号结束匹配；WHY: 继续解析后续选项。
            ;;
        # WHAT: 处理保护天数选项；HOW: 匹配 --days；WHY: 允许调整近期保护窗口。
        --days)
            # WHAT: 检查天数值是否给出；HOW: 要求至少两个参数；WHY: 防止空值进入时间判断。
            [[ $# -ge 2 ]] || die "--days 需要正整数"
            # WHAT: 保存保护天数；HOW: 把第二个参数写入 DAYS；WHY: 后续验证正整数格式。
            DAYS="$2"
            # WHAT: 消耗选项和值；HOW: shift 2 前进两位；WHY: 继续解析下一个参数。
            shift 2
            # WHAT: 结束保护天数分支；HOW: 用双分号关闭匹配项；WHY: 完成该选项处理。
            ;;
        # WHAT: 处理报告路径选项；HOW: 匹配 --report；WHY: 允许用户指定日志文件。
        --report)
            # WHAT: 检查报告路径是否提供；HOW: 要求至少两个参数；WHY: 避免使用空路径。
            [[ $# -ge 2 ]] || die "--report 需要路径"
            # WHAT: 保存用户报告路径；HOW: 把第二个参数写入 REPORT；WHY: 后续检查路径安全性。
            REPORT="$2"
            # WHAT: 消耗选项及路径；HOW: shift 2 跳过两个参数；WHY: 继续解析剩余选项。
            shift 2
            # WHAT: 结束报告路径分支；HOW: 用双分号结束匹配；WHY: 继续处理其他参数。
            ;;
        # WHAT: 标记测试专用缓存选项；HOW: 说明只用于隔离夹具；WHY: 避免把它误用于项目 Pods 目录。
        --cache)
            # WHAT: 检查测试目录参数；HOW: 要求至少两个参数；WHY: 防止目标路径为空。
            [[ $# -ge 2 ]] || die "--cache 需要目录"
            # WHAT: 保存测试缓存目录；HOW: 把第二个参数写入 CACHE；WHY: 回归可以针对隔离目录运行。
            CACHE="$2"
            # WHAT: 消耗选项和值；HOW: shift 2 前进两位；WHY: 继续解析剩余参数。
            shift 2
            # WHAT: 结束测试缓存分支；HOW: 用双分号关闭匹配项；WHY: 返回通用解析循环。
            ;;
        # WHAT: 拒绝未知参数；HOW: 把当前值传给 die；WHY: 防止拼写错误被忽略。
        *) die "未知参数：$1" ;;
            # WHAT: 完成选项匹配；HOW: 关闭 case；WHY: 继续处理尚未消费的参数。
    esac
    # WHAT: 完成选项解析；HOW: 关闭 while；WHY: 后续验证使用已解析的参数。
done
# WHAT: 校验保留数量；HOW: 只接受 2 或 3；WHY: 限制到脚本支持的策略。
[[ "$KEEP" == 2 || "$KEEP" == 3 ]] || die "--keep 仅支持 2 或 3"
# WHAT: 校验保护天数格式；HOW: 要求正整数正则匹配；WHY: 避免无效的时间范围。
[[ "$DAYS" =~ ^[1-9][0-9]*$ ]] || die "--days 必须是正整数"
# WHAT: 校验免确认选项依赖；HOW: 要求执行模式或 YES 为零；WHY: 防止单独指定免确认标志。
[[ "$MODE" == execute || "$YES" -eq 0 ]] || die "--yes 需要 --execute"
# WHAT: 检查缓存根目录；HOW: 要求存在且自身不是符号链接；WHY: 避免操作被链接重定向。
[[ -d "$CACHE" && ! -L "$CACHE" ]] || die "缓存目录不存在或是符号链接：$CACHE"
# WHAT: 规范缓存绝对物理路径；HOW: 用 cd -P 和 pwd -P 解析目录；WHY: 消除相对路径和链接歧义。
CACHE="$(CDPATH='' cd -P -- "$CACHE" && pwd -P)" || exit 1
# WHAT: 拒绝控制字符路径；HOW: 用正则检查 CACHE；WHY: 保证输出及清单字段可解析。
[[ ! "$CACHE" =~ [[:cntrl:]] ]] || die "缓存目录不能包含控制字符"
# L1 WHAT: 验证预期缓存布局；HOW: 检查 Release、External 与 Specs 均存在；WHY: 只处理已知 CocoaPods 结构。
# L2 WHAT: 拒绝陌生缓存布局；HOW: 调用 die 并显示缓存路径；WHY: 不对未知目录进行清理。
[[ -d "$CACHE/Release" && -d "$CACHE/External" && -d "$CACHE/Specs" ]] ||
    die "未知的 CocoaPods 缓存结构，拒绝清理：$CACHE"
# WHAT: 遍历缓存顶层组成目录；HOW: 依次检查三个固定名称；WHY: 对所有边界执行相同验证。
for part in Release External Specs; do
    # WHAT: 拒绝顶层符号链接；HOW: 检查当前 part 的路径；WHY: 防止缓存操作跳出根目录。
    [[ ! -L "$CACHE/$part" ]] || die "缓存结构包含符号链接：$CACHE/$part"
    # WHAT: 结束顶层链接检查；HOW: 闭合 for 循环体；WHY: 继续检查下一组成目录。
done
# WHAT: 遍历需要元数据的类别；HOW: 检查 Release 和 External；WHY: 两类都可能对应 podspec。
for part in Release External; do
    # WHAT: 拒绝 podspec 类别链接；HOW: 检查 Specs 下对应路径；WHY: 防止元数据路径逃逸。
    [[ ! -L "$CACHE/Specs/$part" ]] || die "podspec 目录是符号链接：$CACHE/Specs/$part"
    # WHAT: 结束 podspec 链接检查；HOW: 闭合 for 循环体；WHY: 检查另一类别。
done

# WHAT: 判断报告路径来源；HOW: REPORT 为空时建立默认桌面日志；WHY: 保留用户指定目标。
if [[ -z "$REPORT" ]]; then
    # WHAT: 检查桌面目录；HOW: 确认默认报告父目录存在；WHY: 避免写入不存在位置。
    [[ -d "$HOME/Desktop" ]] || die "桌面目录不存在：$HOME/Desktop"
    # L1 WHAT: 创建唯一报告占位文件；HOW: 用 mktemp 生成带时间戳的名称；WHY: 降低并发运行重名风险。
    # L2 WHAT: 处理占位文件创建失败；HOW: 通过 die 中止操作；WHY: 不能在没有日志时继续执行清理。
    TEMP_REPORT="$(mktemp "$HOME/Desktop/cocoapods-cache-$(date '+%Y%m%d-%H%M%S').XXXXXX")" ||
        die "无法在桌面创建报告"
    # WHAT: 构造最终报告路径；HOW: 在占位文件名后加 log；WHY: 便于识别报告文件。
    REPORT="$TEMP_REPORT.log"
    # WHAT: 确定报告文件名；HOW: 用 mv 重命名占位文件；WHY: tee 可直接写入已创建路径。
    mv -- "$TEMP_REPORT" "$REPORT" || die "无法生成桌面日志"
# WHAT: 处理用户指定报告路径；HOW: 进入 else 分支；WHY: 对自定义目标单独验证。
else
    # WHAT: 要求绝对报告路径；HOW: 检查路径以斜杠开头；WHY: 避免位置受当前目录影响。
    [[ "$REPORT" == /* ]] || die "--report 必须是绝对路径"
    # WHAT: 拒绝报告目标链接；HOW: 检查 REPORT 本身不是符号链接；WHY: 避免写入非预期目标。
    [[ ! -L "$REPORT" ]] || die "报告文件不能是符号链接"
    # WHAT: 检查报告目录存在；HOW: 从 REPORT 取父目录并测试；WHY: 确保 tee 有有效位置。
    [[ -d "${REPORT%/*}" ]] || die "报告目录不存在"
# WHAT: 结束报告路径选择；HOW: 闭合 if；WHY: 两种报告来源均已检查。
fi

# WHAT: 定义路径组件检查器；HOW: 允许有限字符并排除点目录名；WHY: 防止异常名称进入计划。
valid_component() { [[ "$1" =~ ^[A-Za-z0-9_.+-]+$ && "$1" != "." && "$1" != ".." ]]; }
# WHAT: 定义近期内容检查器；HOW: 按 DAYS 天数运行 find；WHY: 统一扫描和执行的保护规则。
recent() {
    # WHAT: 声明局部结果变量；HOW: 用 local 限定 found；WHY: 避免覆盖主流程状态。
    local found
    # WHAT: 查找近期内容；HOW: find 过滤修改时间并只取首个结果；WHY: 任一命中即可保护该路径。
    found="$(find "$1" -mtime "-$DAYS" -print -quit 2>/dev/null)" || return 0
    # WHAT: 返回近期判断结果；HOW: 检查 found 是否非空；WHY: 调用方可直接按状态分支。
    [[ -n "$found" ]]
    # WHAT: 结束近期检查函数；HOW: 闭合函数体；WHY: 提供布尔结果给主流程。
}
# WHAT: 定义大小估算器；HOW: du 输出 KB 后由 awk 取首行；WHY: 统一测量缓存容量。
size_kb() { du -sk "$1" 2>/dev/null | awk 'NR==1 {print $1}'; }
# WHAT: 定义路径指纹读取器；HOW: stat 组合设备号 inode 与修改时间；WHY: 复核目录是否变化。
fingerprint() { stat -f '%d:%i:%m' "$1" 2>/dev/null; }

# WHAT: 创建本次私有工作区；HOW: 从 TMPDIR 或系统临时目录生成唯一目录；WHY: 隔离计划文件并由主 Shell 负责清理。
WORK_DIR="$(mktemp -d "${TMPDIR:-/private/tmp}/cocoapods-plan.XXXXXX")" || die "无法创建临时清单目录"
# WHAT: 定义临时文件回收函数；HOW: 只删除固定文件并尝试移除空目录；WHY: 不清理工作区内未知内容。
cleanup_work_dir() {
    # WHAT: 删除固定计划文件；HOW: rm 仅接收 plan 与 group 两条路径；WHY: 限定回收范围。
    /bin/rm -f -- "$WORK_DIR/plan" "$WORK_DIR/group"
    # WHAT: 移除空工作区；HOW: 用 rmdir 要求目录为空；WHY: 保留任何意外遗留内容。
    /bin/rmdir -- "$WORK_DIR"
    # WHAT: 结束清理函数；HOW: 闭合函数体；WHY: 供退出陷阱调用。
}
# WHAT: 注册退出回收；HOW: 在执行报告管道前设置 EXIT 陷阱；WHY: 主 Shell 能回收自己的临时文件。
trap cleanup_work_dir EXIT
# WHAT: 处理交互中断；HOW: 收到 INT 后以 130 退出；WHY: 退出时触发工作区回收。
trap 'exit 130' INT
# WHAT: 处理外部终止；HOW: 收到 TERM 后以 143 退出；WHY: 终止时也触发回收。
trap 'exit 143' TERM
# WHAT: 设置计划文件路径；HOW: 将 PLAN 指向工作区内 plan；WHY: 集中记录待删除项目。
PLAN="$WORK_DIR/plan"
# WHAT: 初始化空计划；HOW: 用空重定向创建文件并检查状态；WHY: 无候选时也能统计和比较。
: >"$PLAN" || die "无法写入临时清单"

# WHAT: 定义扫描与执行主流程；HOW: 将完整任务封装在 main 函数；WHY: 便于最后接入 tee 日志管道。
main() {
    # WHAT: 声明局部扫描变量；HOW: local 保存路径、类别与测量值；WHY: 避免变量污染全局。
    local before_kb after_kb before_free after_free records list="$WORK_DIR/group" kind pod version name
    # WHAT: 声明局部策略变量；HOW: 保存保护标志、路径、答复和计数；WHY: 管理单次运行状态。
    local is_recent stamp kept reason kb spec expected answer deleted=0 retained=0 failed=0
    # WHAT: 初始化容量及分组计数；HOW: 将统计变量设为零；WHY: 汇总从明确基线开始。
    local deleted_kb=0 specs_deleted=0 groups=0
    # WHAT: 读取清理前缓存大小；HOW: 调用 size_kb 测量 CACHE；WHY: 用于执行后计算缩减量。
    before_kb="$(size_kb "$CACHE")"
    # WHAT: 读取清理前磁盘空间；HOW: 从 df 第二行取可用 KB；WHY: 建立空间变化基线。
    before_free="$(df -Pk "$CACHE" 2>/dev/null | awk 'NR==2 {print $4}')"
    # L1 WHAT: 打印策略摘要；HOW: 按格式传入模式、数量和天数；WHY: 让用户确认当前规则。
    # L2 WHAT: 填充策略变量；HOW: 按顺序传入模式、保留项数和天数；WHY: 输出的实际参数与当前清理计划一致。
    printf '模式：%s；每个 Pod 的 Release/External 各至少保留 %s 项，最近 %s 天内有改动的项全部保留。\n' \
        "$MODE" "$KEEP" "$DAYS"
    # WHAT: 显示缓存位置；HOW: 打印规范化 CACHE；WHY: 明确操作边界。
    printf '缓存位置：%s\n' "$CACHE"
    # WHAT: 显示清理前占用；HOW: 输出 before_kb；WHY: 给空间变化提供参照。
    printf '清理前磁盘占用：%s KB\n' "$before_kb"
    # WHAT: 显示报告路径；HOW: 输出 REPORT；WHY: 便于找到运行记录。
    printf '报告路径：%s\n' "$REPORT"

    # WHAT: 遍历缓存类别；HOW: 依次扫描 Release 与 External；WHY: 两类缓存分别应用保留策略。
    for kind in Release External; do
        # WHAT: 遍历 Pod 子目录；HOW: 用 NUL 分隔读取 find 输出；WHY: 正确处理特殊文件名。
        while IFS= read -r -d '' pod; do
            # WHAT: 提取 Pod 名称；HOW: 取路径最后一段；WHY: 拼接对应 Specs 路径。
            name="${pod##*/}"
            # WHAT: 验证 Pod 目录；HOW: 检查组件格式和符号链接；WHY: 拒绝不安全候选。
            if ! valid_component "$name" || [[ -L "$pod" ]]; then
                # WHAT: 报告异常 Pod；HOW: 打印路径后继续循环；WHY: 说明跳过原因。
                printf '跳过不规则 Pod 目录：%s\n' "$pod"
                # WHAT: 跳过当前 Pod；HOW: 用 continue 回到循环；WHY: 不对异常目录建计划。
                continue
            # WHAT: 结束 Pod 安全判断；HOW: 闭合 if；WHY: 合法路径继续。
            fi
            # WHAT: 检查对应 Specs 路径；HOW: 判断类别和 Pod 项是否为链接；WHY: 防止元数据映射逃逸。
            if [[ -L "$CACHE/Specs/$kind/$name" ]]; then
                # WHAT: 报告链接元数据并跳过；HOW: 打印 Pod 路径后 continue；WHY: 不处理不可信映射。
                printf '跳过带符号链接 podspec 的 Pod：%s\n' "$pod"
                # WHAT: 跳过当前 Pod；HOW: 继续外层读取；WHY: 避免把链接项加入计划。
                continue
            # WHAT: 结束元数据链接检查；HOW: 闭合 if；WHY: 安全 Pod 可继续。
            fi
            # WHAT: 增加扫描分组数；HOW: 将 groups 加一；WHY: 汇总 Pod 类别组合数量。
            groups=$((groups + 1))
            # WHAT: 清空本组临时排序文件；HOW: 空重定向到 list；WHY: 隔离不同 Pod 的候选记录。
            : >"$list" || return 1
            # WHAT: 遍历版本目录；HOW: NUL 分隔读取一级子目录；WHY: 兼容带空格路径。
            while IFS= read -r -d '' version; do
                # WHAT: 验证版本目录名称；HOW: 检查组件格式并拒绝链接；WHY: 只计划安全目录。
                if ! valid_component "${version##*/}" || [[ -L "$version" ]]; then
                    # WHAT: 报告异常版本；HOW: 打印路径后跳过；WHY: 避免无效对象进入排序。
                    printf '跳过不规则版本目录：%s\n' "$version"
                    # WHAT: 跳过当前版本；HOW: continue 返回候选循环；WHY: 不处理异常路径。
                    continue
                # WHAT: 结束版本安全判断；HOW: 闭合 if；WHY: 合法目录继续。
                fi
                # WHAT: 读取版本修改时间；HOW: 用 stat 获取 mtime；WHY: 后续按新旧排序。
                stamp="$(stat -f '%m' "$version" 2>/dev/null)" || continue
                # WHAT: 拼接匹配 podspec 路径；HOW: 使用类别、Pod 和版本名称；WHY: 关联对应元数据。
                spec="$CACHE/Specs/$kind/$name/${version##*/}.podspec.json"
                # WHAT: 初始化近期状态；HOW: 把 is_recent 设为零；WHY: 默认按普通保留数量处理。
                is_recent=0
                # WHAT: 检查目录及 podspec 的近期性；HOW: 调用 recent 判断两处修改时间；WHY: 任一近期变化都保护版本。
                if recent "$version" || { [[ -f "$spec" && ! -L "$spec" ]] && recent "$spec"; }; then
                    # WHAT: 标记近期项目；HOW: 将 is_recent 改为一；WHY: 后续排序优先保护。
                    is_recent=1
                # WHAT: 结束近期检查；HOW: 闭合 if；WHY: 继续写入候选数据。
                fi
                # WHAT: 写入排序记录；HOW: 以制表符保存标记、时间和路径；WHY: 后续统一排序。
                printf '%s\t%s\t%s\n' "$is_recent" "$stamp" "$version" >>"$list"
                # WHAT: 结束版本收集循环；HOW: 闭合 find 输入循环；WHY: 开始按优先级决策。
            done < <(find "$pod" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null)

            # WHAT: 初始化本组保留计数；HOW: 将 kept 设为零；WHY: 每个 Pod 类别独立计算下限。
            kept=0
            # WHAT: 按排序结果读取版本；HOW: 解析制表符分隔字段；WHY: 近期与较新项先占保留名额。
            while IFS=$'\t' read -r is_recent stamp version; do
                # WHAT: 复查候选状态；HOW: 要求仍是存在的非链接目录；WHY: 忽略扫描期间变化的目标。
                [[ -d "$version" && ! -L "$version" ]] || continue
                # WHAT: 重建配套元数据路径；HOW: 依类别 Pod 和版本组合；WHY: 供近期和删除逻辑使用。
                spec="$CACHE/Specs/$kind/$name/${version##*/}.podspec.json"
                # WHAT: 判断是否属于近期项目；HOW: 检查排序记录中的标记；WHY: 近期项目不受数量上限约束。
                if [[ "$is_recent" -eq 1 ]]; then
                    # WHAT: 记录近期保留原因；HOW: 将天数写入 reason；WHY: 预览能解释保留决策。
                    reason="保留：最近 $DAYS 天有改动"
                    # WHAT: 计入保留项目；HOW: kept 加一；WHY: 更新该组保留数量。
                    kept=$((kept + 1))
                # WHAT: 判断是否需补足数量；HOW: 比较 kept 与 KEEP；WHY: 保证至少留下配置数量。
                elif [[ "$kept" -lt "$KEEP" ]]; then
                    # WHAT: 记录数量保留理由；HOW: 写入 keep 数；WHY: 说明普通项目为何保留。
                    reason="保留：较新的 ${KEEP} 项"
                    # WHAT: 计入保留项目；HOW: kept 加一；WHY: 达到每组保留下限。
                    kept=$((kept + 1))
                # WHAT: 处理超出保留下限的候选；HOW: 进入 else 分支；WHY: 这些项目可列入计划。
                else
                    # WHAT: 标记计划删除理由；HOW: 给 reason 设置固定文本；WHY: 后续分流生成清单。
                    reason="计划删除"
                # WHAT: 结束保留策略判断；HOW: 闭合 if；WHY: 输出保留或待删结果。
                fi
                # WHAT: 判断是否写入删除计划；HOW: 比较 reason 的固定文本；WHY: 避免保留项进入清单。
                if [[ "$reason" == "计划删除" ]]; then
                    # WHAT: 测量候选大小；HOW: 调用 size_kb；WHY: 生成容量估算和执行记录。
                    kb="$(size_kb "$version")"
                    # WHAT: 验证容量输出；HOW: 只接受数字；WHY: 防止异常值污染计划字段。
                    [[ "$kb" =~ ^[0-9]+$ ]] || {
                        # WHAT: 报告无法计量候选；HOW: 输出路径；WHY: 不把容量未知项目加入计划。
                        printf '跳过无法计量的项目：%s\n' "$version"
                        # WHAT: 跳过当前候选；HOW: continue 返回循环；WHY: 避免写入无效记录。
                        continue
                        # WHAT: 结束容量校验命令组；HOW: 闭合大括号；WHY: 仅有效值继续。
                    }
                    # WHAT: 读取候选目录指纹；HOW: 调用 fingerprint；WHY: 执行前发现目标变化。
                    expected="$(fingerprint "$version")"
                    # WHAT: 写入待删记录；HOW: 制表符保存路径、指纹、元数据路径和大小；WHY: 支持逐项复核。
                    printf '%s\t%s\t%s\t%s\n' "$version" "$expected" "$spec" "$kb" >>"$PLAN"
                    # WHAT: 打印待删预览；HOW: 输出类别、Pod、容量和路径；WHY: 供用户审核计划。
                    printf '待删 [%s/%s] %s KB | %s\n' "$kind" "$name" "$kb" "$version"
                # WHAT: 处理保留候选；HOW: 进入 else 分支；WHY: 保留项只输出说明不入删除清单。
                else
                    # WHAT: 累加保留数；HOW: retained 加一；WHY: 供计划汇总显示。
                    retained=$((retained + 1))
                    # WHAT: 输出保留原因；HOW: 打印理由类别和版本路径；WHY: 让策略结果可核对。
                    printf '%s [%s/%s] %s\n' "$reason" "$kind" "$name" "$version"
                # WHAT: 结束候选结果判断；HOW: 闭合 if；WHY: 继续处理下一版本。
                fi
                # WHAT: 读取排序后的候选文件；HOW: sort 先排近期标记再按 mtime 降序；WHY: 新近目录优先保留。
            done < <(sort -t $'\t' -k1,1nr -k2,2nr "$list")
            # WHAT: 结束 Pod 目录读取；HOW: 闭合 NUL 分隔循环；WHY: 完成本类别扫描。
        done < <(find "$CACHE/$kind" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null)
        # WHAT: 结束缓存类别遍历；HOW: 闭合 for 循环；WHY: 两种类别均已扫描。
    done

    # WHAT: 统计计划行数；HOW: wc 读取 PLAN 并用 tr 去除空白；WHY: 得到待删数量。
    records="$(wc -l <"$PLAN" | tr -d ' ')"
    # WHAT: 生成计划汇总；HOW: awk 汇总第四字段并接收计数参数；WHY: 让用户评估清理规模。
    # L1 WHAT: 传入汇总值；HOW: 通过 awk 的 -v 选项提供分组、保留和删除计数；WHY: 计划文件只保存待删项目。
    # L2 WHAT: 累计计划容量并输出摘要；HOW: awk 汇总字段并格式化数量与单位；WHY: 预览时展示总影响。
    # L3 WHAT: 输出计划统计行；HOW: 使用 printf 打印分组、保留、删除和容量；WHY: 汇总候选决策。
    # L4 WHAT: 填入统计参数；HOW: 传递 groups、retained、count 与换算值；WHY: 显示实际扫描结果。
    # L5 WHAT: 结束 awk 汇总程序；HOW: 用大括号和单引号闭合程序；WHY: 随后把 PLAN 作为输入文件。
    awk -F '\t' -v count="$records" -v retained="$retained" -v groups="$groups" \
        '{sum+=$4} END {
      printf "计划汇总：Pod 分组 %d，保留 %d 项，计划删除 %d 项，预计 %.1f MB (%.2f GB)。\n",
        groups, retained, count, sum/1024, sum/1048576
    }' "$PLAN"
    # WHAT: 校验网页清理计划；HOW: 预览保存计划而执行时比较字节；WHY: 防止计划改变后继续扩大删除。
    if [[ -n "${HG_WEB_PLAN:-}" ]]; then
        # WHAT: 区分网页计划用途；HOW: 检查 MODE 是否为 preview；WHY: 预览负责保存，执行负责比对。
        if [[ "$MODE" == preview ]]; then
            # WHAT: 以禁止覆盖方式保存计划；HOW: 在子 Shell 设置 noclobber 后复制 PLAN；WHY: 不替换既有确认记录。
            (
                # WHAT: 开启禁止覆盖重定向；HOW: 设置 set -C；WHY: 防止覆盖已有网页计划。
                set -C
                # WHAT: 复制计划文件；HOW: cat 输出重定向至 HG_WEB_PLAN；WHY: 留存预览内容供执行复核。
                /bin/cat "$PLAN" >"$HG_WEB_PLAN"
                # WHAT: 完成计划保存；HOW: 关闭子进程并检查退出码；WHY: 未写入完整快照时必须停止。
            ) || die "无法保存网页清单"
        # WHAT: 进入执行复核分支；HOW: 使用 else 处理非预览模式；WHY: 不在执行时覆盖原计划。
        else
            # WHAT: 比较新旧计划；HOW: 用 cmp -s 比较清单字节；WHY: 有变化时阻止删除。
            /usr/bin/cmp -s "$HG_WEB_PLAN" "$PLAN" || die "缓存版本清单已变化，请重新预览"
        # WHAT: 结束模式分支；HOW: 闭合 if；WHY: 校验通过后才继续。
        fi
    # WHAT: 结束网页计划检查；HOW: 闭合外层 if；WHY: 普通命令调用不受影响。
    fi
    # WHAT: 判断是否有实际执行工作；HOW: 要求 execute 且记录数大于零；WHY: 预览和空计划不删除。
    [[ "$MODE" == execute && "$records" -gt 0 ]] || return 0
    # WHAT: 判断是否需要人工确认；HOW: 当 YES 不等于一时进入确认分支；WHY: 默认执行要用户明确同意。
    if [[ "$YES" -ne 1 ]]; then
        # WHAT: 检查输入终端；HOW: 用 -t 判断标准输入；WHY: 非交互环境不能可靠提问。
        [[ -t 0 ]] || {
            # WHAT: 提醒非交互调用方式；HOW: 向 stderr 输出 yes 和预览要求；WHY: 防止任务挂起等待输入。
            echo "非交互执行需 --yes（先预览）" >&2
            # WHAT: 返回非交互错误状态；HOW: 返回 2；WHY: 调用方可识别缺少确认。
            return 2
            # WHAT: 结束非交互拒绝逻辑；HOW: 闭合命令组；WHY: 只有交互终端才继续询问。
        }
        # WHAT: 读取人工确认；HOW: read 提示并写入 answer；WHY: 要求用户明确输入确认词。
        read -r -p "输入 DELETE 删除计划中的旧缓存：" answer
        # WHAT: 检查确认词；HOW: 只接受精确字符串 DELETE；WHY: 防止误输入触发删除。
        [[ "$answer" == DELETE ]] || {
            # WHAT: 输出取消结果；HOW: 打印未删除提示；WHY: 让取消状态清楚可见。
            echo "已取消，未删除。"
            # WHAT: 返回取消状态；HOW: 返回 1；WHY: 调用方能识别用户取消。
            return 1
            # WHAT: 结束确认失败命令组；HOW: 闭合大括号；WHY: 确认通过时才继续。
        }
    # WHAT: 结束人工确认判断；HOW: 闭合 if；WHY: 免交互模式可直接继续。
    fi

    # WHAT: 逐条读取待删清单；HOW: 按制表符拆分四个字段；WHY: 每个目标都要单独复核。
    while IFS=$'\t' read -r version expected spec kb; do
        # WHAT: 取得 Pod 父目录；HOW: 去掉版本路径末尾组件；WHY: 检查删除目标所属类别。
        pod="${version%/*}"
        # WHAT: 限制候选路径根目录；HOW: 只允许 Release 或 External 下的 Pod；WHY: 阻止计划越界。
        case "$pod" in "$CACHE/Release/"* | "$CACHE/External/"*) ;; *)
            # WHAT: 报告越界路径；HOW: 打印版本位置；WHY: 让安全拒绝可追踪。
            printf '跳过越界路径：%s\n' "$version"
            # WHAT: 记录失败或跳过；HOW: failed 加一；WHY: 最终汇总包含未处理项。
            failed=$((failed + 1))
            # WHAT: 跳过越界候选；HOW: continue 读取下一行；WHY: 不运行删除命令。
            continue
            # WHAT: 结束默认路径分支；HOW: 用双分号关闭 case 项；WHY: 隔离越界处理逻辑。
            ;;
        # WHAT: 结束路径范围检查；HOW: 闭合 case；WHY: 合法路径继续指纹复核。
        esac
        # L1 WHAT: 复核目录身份与近期状态；HOW: 检查存在性、链接、指纹及保护期；WHY: 预览后变化的项目不得删除。
        # L2 WHAT: 检查近期变化；HOW: 查询版本目录和关联元数据的改动时间；WHY: 最近重新使用的缓存应受保护。
        if [[ ! -d "$version" || -L "$version" || -L "$pod" || "$(fingerprint "$version")" != "$expected" ]] ||
            recent "$version" || { [[ -f "$spec" ]] && recent "$spec"; }; then
            # WHAT: 报告发生变化的候选；HOW: 打印路径；WHY: 解释为何未执行删除。
            printf '跳过已变更或近期使用的项目：%s\n' "$version"
            # WHAT: 统计被跳过项目；HOW: failed 加一；WHY: 让最终状态反映未处理项。
            failed=$((failed + 1))
            # WHAT: 处理下一行计划；HOW: continue 跳过本目标；WHY: 不操作未通过复核的目录。
            continue
        # WHAT: 结束复核拒绝条件；HOW: 闭合 if；WHY: 通过检查的候选才能尝试删除。
        fi
        # L1 WHAT: 尝试删除候选版本目录；HOW: 先执行 rm，失败时检查残余再限条件重试；WHY: 只清理已复核目标。
        # L2 WHAT: 验证剩余目录；HOW: 判断目录仍存在且不是链接；WHY: 重试不能针对新出现的链接。
        # L3 WHAT: 检查残留内容；HOW: 用 find 查找链接和非 DS_Store 文件；WHY: 有其他文件时不能盲目重试。
        # L4 WHAT: 开始受限重试；HOW: 在前置检查全部通过后开启命令组；WHY: 重试只处理 Finder 生成的残留。
        if rm -rf -- "$version" 2>/dev/null ||
            { [[ -d "$version" && ! -L "$version" ]] &&
                [[ -z "$(find "$version" \( -type l -o -type f ! -name '.DS_Store' \) -print -quit 2>/dev/null)" ]] &&
                {
                    # WHAT: 说明受限重试原因；HOW: 打印仅剩 DS_Store 的提示；WHY: 让特殊处理留在日志中。
                    printf '仅发现 .DS_Store 残余，安全重试：%s\n' "$version"
                    # WHAT: 再次清理版本目录；HOW: 对原路径执行 rm -rf；WHY: 清除已确认无重要内容的残余。
                    rm -rf -- "$version"
                    # WHAT: 结束重试分支；HOW: 关闭两个命令组并进入成功检查；WHY: 只有清理成功才计入删除量。
                }; }; then
            # WHAT: 报告删除成功；HOW: 输出 Pod、容量和路径；WHY: 记录逐项结果。
            printf '已删除 [%s] %s KB | %s\n' "${pod##*/}" "$kb" "$version"
            # WHAT: 增加成功数量；HOW: deleted 加一；WHY: 供执行汇总使用。
            deleted=$((deleted + 1))
            # WHAT: 累加删除容量估算；HOW: 将 kb 加入 deleted_kb；WHY: 汇报目标大小。
            deleted_kb=$((deleted_kb + kb))
            # L1 WHAT: 限定 podspec 清理范围；HOW: 检查文件类型、链接和 Specs 根路径；WHY: 只删精确匹配的缓存元数据。
            # L2 WHAT: 确认元数据位置；HOW: 限定路径以本次缓存的 Specs 目录开头；WHY: 避免误删其他索引。
            # L3 WHAT: 处理对应元数据；HOW: 只移除未在近期使用的普通文件；WHY: 近期 podspec 应留给依赖管理工具。
            if [[ -f "$spec" && ! -L "$spec" && ! -L "${spec%/*}" &&
                "$spec" == "$CACHE/Specs/"* ]] &&
                ! recent "$spec" && rm -f -- "$spec"; then
                # WHAT: 统计已删 podspec；HOW: specs_deleted 加一；WHY: 最终汇报配套文件数量。
                specs_deleted=$((specs_deleted + 1))
            # WHAT: 结束 podspec 清理判断；HOW: 闭合 if；WHY: 继续记录版本目录结果。
            fi
        # WHAT: 进入删除失败分支；HOW: 删除条件不成立时执行 else；WHY: 记录失败而不误报成功。
        else
            # WHAT: 输出删除失败；HOW: 向 stderr 打印版本路径；WHY: 让失败目标可追踪。
            printf '删除失败：%s\n' "$version" >&2
            # WHAT: 累加失败数；HOW: failed 加一；WHY: 最终返回非零状态。
            failed=$((failed + 1))
        # WHAT: 结束删除结果分支；HOW: 闭合 if；WHY: 继续处理下一条计划。
        fi
        # WHAT: 结束计划执行循环；HOW: 以 PLAN 作为输入闭合 while；WHY: 所有记录都已处理。
    done <"$PLAN"
    # WHAT: 测量清理后缓存大小；HOW: 再次调用 size_kb；WHY: 计算实际目录缩减。
    after_kb="$(size_kb "$CACHE")"
    # WHAT: 测量清理后磁盘空闲；HOW: 用 df 读取可用 KB；WHY: 展示文件系统变化。
    after_free="$(df -Pk "$CACHE" 2>/dev/null | awk 'NR==2 {print $4}')"
    # WHAT: 准备执行摘要；HOW: 将计数和大小传给 awk；WHY: 集中格式化结果。
    # L1 WHAT: 提供执行计数；HOW: 用 awk 参数传入已删项目、失败数和元数据数量；WHY: 将不同类型的执行结果分开统计。
    # L2 WHAT: 提供容量数据；HOW: 传入预估大小和清理前后占用；WHY: 比较预估收益与实际变化。
    # L3 WHAT: 开始执行汇总程序；HOW: awk 使用 BEGIN 块输出统计；WHY: 汇总无需读取额外文件。
    # L4 WHAT: 输出缓存与失败计数；HOW: printf 使用 deleted、spec 和 failed；WHY: 报告操作数量。
    # L5 WHAT: 输出删除目标容量；HOW: 把 KB 转为 MB 与 GB；WHY: 展示目标规模。
    # L6 WHAT: 条件输出目录变化；HOW: 检查 before 与 after 均为数字；WHY: 避免无效数据参与计算。
    # L7 WHAT: 打印目录实际缩减；HOW: 计算 before 减 after 并换算单位；WHY: 汇报测量结果。
    # L8 WHAT: 条件输出磁盘空间变化；HOW: 检查 free_before 与 free_after 均为数字；WHY: 排除无效 df 数据。
    # L9 WHAT: 打印可用空间变化；HOW: 计算 after 减 before 并显示正负值；WHY: 反映文件系统观测差值。
    # L10 WHAT: 计算磁盘差值；HOW: 用清理后可用空间减去清理前的数值；WHY: 显示实际观测的变化量。
    # L11 WHAT: 结束 awk 汇总程序；HOW: 闭合 BEGIN 和单引号；WHY: 返回 Shell 控制。
    awk -v deleted="$deleted" -v failed="$failed" -v spec="$specs_deleted" \
        -v planned="$deleted_kb" -v before="$before_kb" -v after="$after_kb" \
        -v free_before="$before_free" -v free_after="$after_free" 'BEGIN {
      printf "执行汇总：删除 %d 项缓存和 %d 个对应 podspec；失败/跳过 %d 项。\n", deleted, spec, failed
      printf "已删除目标估算：%.1f MB (%.2f GB)。\n", planned/1024, planned/1048576
      if (before ~ /^[0-9]+$/ && after ~ /^[0-9]+$/)
        printf "缓存目录实际缩减：%.1f MB (%.2f GB)。\n", (before-after)/1024, (before-after)/1048576
      if (free_before ~ /^[0-9]+$/ && free_after ~ /^[0-9]+$/)
        printf "磁盘可用空间变化：%+.1f MB (%+.2f GB)（APFS 快照和后台写入可能影响结果）。\n",
          (free_after-free_before)/1024, (free_after-free_before)/1048576
    }'
    # WHAT: 根据失败数量返回状态；HOW: 测试 failed 是否为零；WHY: 让调用方知道是否有项目失败。
    [[ "$failed" -eq 0 ]]
    # WHAT: 结束主流程函数；HOW: 闭合函数定义；WHY: 供底部入口调用。
}

# WHAT: 启动主流程并记录日志；HOW: 合并标准输出和错误后交给 tee；WHY: 用户实时查看且保留报告。
main "$@" 2>&1 | tee "$REPORT"
