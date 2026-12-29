#!/usr/bin/env bash
# WHAT: 使用 Bash 运行卸载器；HOW: 由 env 从 PATH 查找 bash；WHY: 兼容 macOS 自带的 Bash 3.2 和较新版本。

# WHAT: 保留管道前段的失败状态；HOW: 启用 pipefail；WHY: 生成网页快照失败时不能被比较命令的结果掩盖。
set -o pipefail

# WHAT: 提供两种卸载方式的参数帮助；HOW: 由 --help 调用此函数；WHY: 终端可先核对用途和确认要求。
usage() {
    # L1 WHAT: 开始输出帮助；HOW: 用 printf 的字符串格式逐行显示参数；WHY: 文案中的引号不会被解释为命令。
    # L2 WHAT: 标记帮助内容；HOW: 输出用法标题；WHY: 用户可以从标题定位示例。
    # L3 WHAT: 展示常规卸载；HOW: 将应用名称或路径放在引号中；WHY: 含空格的名称须作为一个参数。
    # L4 WHAT: 展示残留清理；HOW: 传入已核实的 Bundle ID；WHY: 应用包已移除时仍能定位数据。
    # L5 WHAT: 展示可恢复卸载；HOW: 给主入口添加 --trash；WHY: 让用户了解废纸篓模式的选择方式。
    # L6 WHAT: 展示旧入口；HOW: 列出独立脚本和可选目标；WHY: 不传名称时也能交互查询。
    # L7 WHAT: 展示 Magpie 缓存模式；HOW: 组合专用开关和完整标识；WHY: 仅清理缓存时保留其他数据。
    # L8 WHAT: 展示 Magpie 整目录模式；HOW: 使用专用配置选项；WHY: 删除资源库需要明确选择。
    # L9 WHAT: 说明永久清理条件；HOW: 列出预览开关及确认词；WHY: 用户能识别不可恢复的操作。
    # L10 WHAT: 说明兼容参数；HOW: 列出旧选项和交互输入方式；WHY: 原有调用者可沿用原范围。
    # L11 WHAT: 说明移动确认方式；HOW: 列出有效肯定回答；WHY: 空输入不能提交移动。
    # L12 WHAT: 提示关联配置；HOW: 提醒先还原 Agent 配置；WHY: 卸载不会恢复其他工具的配置。
    # L13 WHAT: 说明权限要求；HOW: 指向 Finder 和系统设置；WHY: 管理员授权由 macOS 处理。
    printf '%s\n' \
        '用法：' \
        '  uninstall-macos-app.sh [--dry-run] "软件名或 .app 路径"' \
        '  uninstall-macos-app.sh [--dry-run] --bundle-id ID' \
        '  uninstall-macos-app.sh --trash [--dry-run] "软件名或 .app 路径"' \
        '  delete-mac-app.sh [--dry-run] ["软件名或 .app 路径"]' \
        '  uninstall-macos-app.sh --cache-only --bundle-id com.yetone.magpie' \
        '  uninstall-macos-app.sh --purge-magpie-config --bundle-id com.yetone.magpie' \
        '默认永久清理明确关联的数据。预览用 --dry-run；终端输入 DELETE，或已明确授权时使用 --yes。' \
        '--purge-data 与默认范围相同。不传目标时可在终端输入软件名称。' \
        '--trash 预览后须输入 y 或 yes，将项目移到当前用户的废纸篓。' \
        'Magpie 完整清理前请先恢复已接入 Agent 的配置；默认保留其资源库。' \
        '遇到需要管理员权限的目标时，在 Finder 或系统设置中使用 macOS 原生授权处理。'
    # WHAT: 结束帮助函数；HOW: 用大括号闭合；WHY: 帮助输出不进入卸载流程。
}

# WHAT: 报告错误并退出；HOW: 将第二个参数写到标准错误并用第一个参数作为退出码；WHY: 调用方能区分参数错误和运行失败。
die() {
    # WHAT: 输出失败原因；HOW: 用 printf 的固定格式打印参数原文到文件描述符二；WHY: 路径中的百分号或反斜杠不会被解释。
    printf '错误：%s\n' "$2" >&2
    # WHAT: 停止当前流程；HOW: 以调用者指定的退出码退出；WHY: 失败后的步骤不能接着清理。
    exit "$1"
    # WHAT: 结束共用错误处理；HOW: 闭合函数体；WHY: 后续辅助函数可单独调用。
}

# WHAT: 解析物理目录；HOW: 让 cd 和 pwd 均使用 -P 并屏蔽 CDPATH；WHY: 能比较实际目录和原路径以发现链接。
canonical_dir() { CDPATH='' cd -P -- "$1" && pwd -P; }
# WHAT: 约束 Bundle ID 的形状；HOW: 匹配至少两段以点分隔的字母数字或连字符；WHY: 防止斜杠、通配符等进入精确路径。
valid_bundle_id() { [[ "$1" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]]; }
# WHAT: 统一标识的 ASCII 大小写；HOW: 用 C 区域设置下的 tr 转换字母；WHY: 比较 ID 时结果不随系统语言变化。
lower_ascii() { printf '%s' "$1" | LC_ALL=C /usr/bin/tr '[:upper:]' '[:lower:]'; }
# WHAT: 去掉文字两端的空白；HOW: 用 Bash 模式剥掉首尾空白再用 printf 原样输出；WHY: Finder 复制或手工输入的空格不应改变名称搜索。
trim() {
    # WHAT: 保存待去空格的文字；HOW: 将首个实参放在局部变量；WHY: 不改动调用方原字符串。
    local value="$1"
    # WHAT: 去除开头空白；HOW: 将从首个非空白开始的部分定位为前缀之外的正文；WHY: 不需要 Bash 4 的参数转换。
    value="${value#"${value%%[![:space:]]*}"}"
    # WHAT: 去除末尾空白并返回原文；HOW: 用末尾模式剥离空白并输出无换行结果；WHY: 应用名内部的空格要保留。
    printf '%s' "${value%"${value##*[![:space:]]}"}"
    # WHAT: 结束去空白函数；HOW: 闭合函数体；WHY: 其输出供参数检查使用。
}

# WHAT: 设置默认执行模式；HOW: 先记为 execute 并允许 --dry-run 覆盖；WHY: 保留原卸载入口的默认动作。
MODE=execute
# WHAT: 设置默认清理动作；HOW: 先记为 permanent 并允许 --trash 切换；WHY: 区分永久卸载和可恢复移动。
DISPOSITION=permanent
# WHAT: 初始化显式确认状态；HOW: 用零表示未传入 --yes；WHY: 普通命令行执行需要真实确认。
ASSUME_YES=0
# WHAT: 初始化用户提供的应用标识；HOW: 留空直到遇到 --bundle-id；WHY: 默认按名称或应用路径查找。
REQUESTED_ID=""
# WHAT: 初始化网页清单路径；HOW: 默认使用空值；WHY: 命令行调用无需创建额外的文件。
WEB_PLAN=""
# WHAT: 初始化 Magpie 的限定清理范围；HOW: 留空代表沿用默认范围；WHY: 只有显式选项才限制到缓存或整个配置目录。
MAGPIE_SCOPE=""
# WHAT: 记录是否显式请求完整清理；HOW: 单独跟踪旧参数；WHY: 不能同时接受相互冲突的清理范围。
PURGE_DATA=0
# WHAT: 依次读取前置选项；HOW: 检查剩余参数个数并逐次 shift；WHY: 名称或路径保留为独立的位置参数。
while [[ $# -gt 0 ]]; do
    # WHAT: 识别具体选项；HOW: 按第一个剩余参数选 case 分支；WHY: 完整选项名匹配可避免把普通名称误作开关。
    case "$1" in
        # WHAT: 启用只读预览；HOW: 保存 dry-run 状态并取下开关；WHY: 列出目标后应在确认和修改文件之前结束。
        --dry-run)

            # WHAT: 切换运行模式；HOW: 把 MODE 设为 dry-run；WHY: 后续只生成清单。
            MODE=dry-run

            # WHAT: 消耗预览参数；HOW: 用 shift 移走首个开关；WHY: 其余选项仍能继续解析。
            shift

            # WHAT: 结束预览选项；HOW: 闭合分支；WHY: 下一轮可识别其他开关。
            ;;
        # WHAT: 启用废纸篓模式；HOW: 把动作记录为 trash；WHY: 同一识别流程可选择可恢复的移动操作。
        --trash)

            # WHAT: 保存移动方式；HOW: 设置 DISPOSITION 为 trash；WHY: 执行时使用废纸篓而非永久删除。
            DISPOSITION=trash

            # WHAT: 消耗移动开关；HOW: 移走当前参数；WHY: 保留接下来的目标路径。
            shift

            # WHAT: 结束移动选项；HOW: 关闭分支；WHY: 避免进入静默确认模式。
            ;;
        # WHAT: 记录明确授权的非交互永久操作；HOW: 置位确认标志；WHY: 自动化必须主动声明已核准预览范围。
        --yes)

            # WHAT: 保存授权标志；HOW: 设置 ASSUME_YES 为一；WHY: 只有主动传入才允许非交互执行。
            ASSUME_YES=1

            # WHAT: 消耗确认开关；HOW: 移走当前选项；WHY: 剩余内容是应用名称或其他参数。
            shift

            # WHAT: 结束确认分支；HOW: 关闭 case 子分支；WHY: 后续会检查与废纸篓模式的冲突。
            ;;
        # WHAT: 解析网页清单选项；HOW: 接收本机服务提供的临时文件绝对路径；WHY: 预览和执行需要核对同一份清单。
        --web-plan)
            # WHAT: 拒绝无效路径；HOW: 只接受单个绝对路径且禁止符号链接；WHY: 防止把相对路径或链接作为清单文件。
            [[ -z "$WEB_PLAN" && "${2:-}" == /* && ! -L "$2" ]] || die 2 "无效的网页清单路径。"
            # WHAT: 保存清单位置；HOW: 记录紧随选项的参数；WHY: 后续校验必须使用原始路径。
            WEB_PLAN="$2"
            # WHAT: 消耗两个参数；HOW: 移动参数指针；WHY: 继续解析应用名或 Bundle ID。
            shift 2
            # WHAT: 结束清单选项处理；HOW: 关闭分支；WHY: 避免落入其他选项。
            ;;
        # WHAT: 识别两个 Magpie 限定范围选项；HOW: 用独立分支接收准确的参数名；WHY: 缓存模式和整目录模式不能扩大为同一次清理。
        --cache-only | --purge-magpie-config)
            # WHAT: 拒绝在同一调用选择两个范围；HOW: 只允许首次选择或重复相同参数；WHY: 不能因参数顺序意外删除资源库。
            [[ -z "$MAGPIE_SCOPE" || "$MAGPIE_SCOPE" == "$1" ]] || die 2 "--cache-only 与 --purge-magpie-config 不可同用。"
            # WHAT: 保存调用者选择的范围；HOW: 记录当前选项并移动参数指针；WHY: 预览、执行和复查必须采用同一范围。
            MAGPIE_SCOPE="$1"
            # WHAT: 继续读取其余选项；HOW: 消耗已识别的范围参数；WHY: Bundle ID 和预览选项仍需正常解析。
            shift
            # WHAT: 完成限定范围选项处理；HOW: 结束此分支；WHY: 不落入其他清理选项。
            ;;
        # WHAT: 保留完整清理参数的兼容性；HOW: 记录是否传入后继续解析；WHY: 默认效果不变，同时可拒绝与限定范围混用。
        --purge-data)

            # WHAT: 保存兼容选项；HOW: 将 PURGE_DATA 置为一；WHY: 可以检测是否同时请求了限定范围。
            PURGE_DATA=1

            # WHAT: 移除旧参数；HOW: 移动一次参数指针；WHY: 保留目标名称供后续识别。
            shift

            # WHAT: 结束旧参数分支；HOW: 闭合当前选项；WHY: 继续解析标识和名称。
            ;;
        # WHAT: 接收已核实的 Bundle ID；HOW: 要求紧随选项提供标识；WHY: 已卸载应用不能只凭猜测的名称清理。
        --bundle-id)
            # WHAT: 校验标识；HOW: 拒绝重复选项和不符合格式的实参；WHY: 只能处理一个可拼接为精确路径的 ID。
            if [[ -n "$REQUESTED_ID" ]] || ! valid_bundle_id "${2:-}"; then die 2 "--bundle-id 需要一个有效的 Bundle ID。"; fi
            # WHAT: 保存校验通过的标识；HOW: 读取第二个剩余参数；WHY: 后续要与应用包信息核对。
            REQUESTED_ID="$2"
            # WHAT: 跳过选项和值；HOW: 使用 shift 2；WHY: 下一轮读取新的选项。
            shift 2
            # WHAT: 完成标识分支；HOW: 结束 case 分支；WHY: 已校验的标识只记录一次。
            ;;
        # WHAT: 显示帮助并成功退出；HOW: 支持 --help 和 -h；WHY: 浏览说明时不会扫描应用。
        --help | -h)

            # WHAT: 输出帮助；HOW: 调用 usage；WHY: 查看参数时无需访问用户文件。
            usage

            # WHAT: 完成帮助请求；HOW: 以成功状态退出；WHY: 不会进入卸载流程。
            exit 0

            # WHAT: 结束帮助分支；HOW: 闭合分支；WHY: 后续分支保留独立的参数语义。
            ;;
        # WHAT: 结束选项解析；HOW: 移除 -- 并跳出循环；WHY: 之后的首个实参即使以短横线起首也作为名称。
        --)

            # WHAT: 消耗选项终止符；HOW: 用 shift 取下双短横线；WHY: 该标记本身不属于应用名。
            shift

            # WHAT: 停止选项解析；HOW: 跳出 while 循环；WHY: 剩余字符串作为普通目标处理。
            break

            # WHAT: 结束终止符分支；HOW: 闭合选项分支；WHY: 其他未知参数仍会被拒绝。
            ;;
        # WHAT: 拒绝未知开关；HOW: 对余下短横线开头的词报参数错误；WHY: 拼错的预览开关不能意外开始清理。
        -*) die 2 "未知选项：$1" ;;
        # WHAT: 转入位置参数处理；HOW: 遇到名称或路径时保留实参并跳出循环；WHY: 保留旧入口可拼接含空格的名称行为。
        *) break ;;
            # WHAT: 结束选项分派；HOW: 闭合 case；WHY: 下一次循环从剩余参数读取。
    esac
    # WHAT: 完成所有前置选项处理；HOW: 闭合 while；WHY: 后续校验选项组合与目标。
done

# WHAT: 要求废纸篓使用独立确认方式；HOW: 禁止与 --yes 或网页永久清单同用；WHY: 不能用永久模式授权替代废纸篓提示。
[[ "$DISPOSITION" != trash || ("$ASSUME_YES" -eq 0 && -z "$WEB_PLAN") ]] || die 2 "--trash 不可与 --yes 或 --web-plan 同用。"

# WHAT: 校验限定模式的范围和目标；HOW: 要求确切 Magpie Bundle ID 且未传入完整清理选项；WHY: 避免误处理其他应用或扩大范围。
if [[ -n "$MAGPIE_SCOPE" ]]; then
    # WHAT: 拒绝不支持的组合；HOW: 比较标准化的请求 ID 和完整清理开关；WHY: 在扫描前明确目标身份与清理范围。
    [[ "$PURGE_DATA" -eq 0 && "$(lower_ascii "$REQUESTED_ID")" == com.yetone.magpie ]] ||
        # WHAT: 给出限定模式的合法用法；HOW: 以参数错误退出并列出当前选项要求；WHY: 不能在范围不明时继续执行。
        die 2 "$MAGPIE_SCOPE 仅与 --bundle-id com.yetone.magpie 同用，不可与 --purge-data 同用。"
    # WHAT: 结束范围校验；HOW: 关闭条件；WHY: 后续沿用按 ID 拒绝已安装应用的检查。
fi

# WHAT: 限定永久模式的位置参数；HOW: 仅废纸篓入口允许拼接多个词；WHY: 永久模式保持明确的单应用调用格式。
[[ "$DISPOSITION" == trash || $# -le 1 ]] || die 2 "请只传入一个软件名或 .app 路径，选项应放在名称前。"
# WHAT: 读取目标文字；HOW: 在双引号内用 $* 拼接位置参数；WHY: 兼容旧废纸篓入口的未引用多词名称。
QUERY="$*"
# WHAT: 区分已核实 ID 与名称查询；HOW: 检查 --bundle-id 是否已填值；WHY: 单次调用只能有一个目标来源。
if [[ -n "$REQUESTED_ID" ]]; then
    # WHAT: 禁止再传位置参数；HOW: 要求剩余参数个数为零；WHY: 不会在 ID 和名称之间猜测用户的意图。
    [[ $# -eq 0 ]] || die 2 "--bundle-id 不可与软件名或 .app 路径一起使用。"
# WHAT: 开始处理名称和路径；HOW: 在无显式 ID 时进入此分支；WHY: 同一入口也可从终端读应用名称。
else
    # WHAT: 判断是否需要现场输入；HOW: 检查调用时没有位置参数；WHY: 显式传入的内容应直接校验。
    if [[ $# -eq 0 ]]; then
        # WHAT: 要求可交互输入或传统废纸篓输入；HOW: 检查 stdin 是终端或正运行旧模式；WHY: 永久模式不应从后台管道猜取要删除的软件。
        [[ -t 0 || "$DISPOSITION" == trash ]] || die 2 "非交互环境必须提供软件名、.app 路径或 --bundle-id。"
        # WHAT: 显示输入提示；HOW: 用 printf 输出不带换行的提示；WHY: 终端和脚本提供标准输入时都会看到请求。
        printf '%s' '请输入要卸载的软件名或 .app 路径：'
        # WHAT: 读取用户输入的一整行；HOW: 保留空格和反斜线，遇到输入结束时留空；WHY: 不能把部分读到的值作为目标。
        IFS= read -r QUERY || QUERY=""
        # WHAT: 结束现场输入；HOW: 闭合无位置参数分支；WHY: 下面统一检查两种输入来源。
    fi
    # WHAT: 排除终端控制字符；HOW: 检查 Shell 字符类别；WHY: 控制字符可能篡改之后展示的路径。
    [[ ! "$QUERY" =~ [[:cntrl:]] ]] || die 2 "软件名为空或包含控制字符。"
    # WHAT: 去掉旧模式名称的外围空格；HOW: 仅对不含斜杠的查询调用 trim；WHY: 名称可容忍复制空格而显式路径保持原样。
    [[ "$DISPOSITION" != trash || "$QUERY" == */* ]] || QUERY="$(trim "$QUERY")"
    # WHAT: 拒绝空白目标；HOW: 比较非空白字符是否存在；WHY: 空查询不能用于枚举应用或清理数据。
    [[ "$QUERY" == *[![:space:]]* ]] || die 2 "软件名为空或包含控制字符。"
    # WHAT: 结束查询校验；HOW: 闭合两种目标来源分支；WHY: 开始限定磁盘访问根。
fi

# WHAT: 确定用户目录的物理路径；HOW: 以显式测试用户目录优先并根据 cd 返回状态判断；WHY: 所有用户数据路径应有固定起点。
ORIGINAL_HOME="$(canonical_dir "${TARGET_USER_HOME:-$HOME}" 2>/dev/null)" || die 2 "无法确定用户主目录。"
# WHAT: 拒绝过宽或不可报告的用户目录；HOW: 排除系统根与控制字符；WHY: 用户清理不能误以整台 Mac 为主目录。
[[ "$ORIGINAL_HOME" != / && ! "$ORIGINAL_HOME" =~ [[:cntrl:]] ]] || die 2 "无法确定用户主目录。"
# WHAT: 获取启动项所属用户的 UID；HOW: 优先使用指定值，再查目录所有者，失败时读取当前用户；WHY: launchctl 需要数字 GUI 域。
TARGET_UID="${TARGET_USER_UID:-$(/usr/bin/stat -f %u "$ORIGINAL_HOME" 2>/dev/null || /usr/bin/id -u)}"
# WHAT: 校验 UID 格式；HOW: 只接受十进制数字字符；WHY: 用户输入不能改变 launchctl 参数结构。
[[ "$TARGET_UID" =~ ^[0-9]+$ ]] || die 2 "无效的用户 UID。"

# WHAT: 初始化系统路径前缀；HOW: 默认为空并允许在隔离测试中替换；WHY: 常规运行从标准 macOS 系统目录读取。
SYSTEM_ROOT=""
# WHAT: 启用隔离系统根；HOW: 仅当测试环境变量非空时读取；WHY: 测试不得访问实际系统级目标或发出停止进程指令。
if [[ -n "${TARGET_SYSTEM_ROOT:-}" ]]; then
    # WHAT: 验证测试同时隔离用户目录；HOW: 要求 TARGET_USER_HOME 显式设置；WHY: 防止测试误改真实用户应用数据。
    [[ -n "${TARGET_USER_HOME:-}" ]] || die 2 "使用测试根目录时必须显式指定测试用户目录。"
    # WHAT: 固定测试目录的物理路径；HOW: 用 cd -P 与 pwd -P 解开外层路径别名；WHY: 后续候选路径需能逐字核对。
    SYSTEM_ROOT="$(canonical_dir "$TARGET_SYSTEM_ROOT" 2>/dev/null)" || die 2 "无效的测试根目录。"
    # WHAT: 拒绝真实系统根与危险名称；HOW: 检查测试根不是斜杠且无控制字符；WHY: 隔离模式不能直接在系统根运行。
    [[ "$SYSTEM_ROOT" != / && ! "$SYSTEM_ROOT" =~ [[:cntrl:]] ]] || die 2 "无效的测试根目录。"
    # WHAT: 结束测试环境校验；HOW: 闭合环境变量分支；WHY: 以下路径在两种环境中共用。
fi
# WHAT: 组装系统应用目录；HOW: 把 Applications 接到系统前缀；WHY: 测试与常规运行共享应用搜索逻辑。
SYSTEM_APPS="$SYSTEM_ROOT/Applications"
# WHAT: 组装系统数据目录；HOW: 把 Library 接到系统前缀；WHY: 只需替换一个根即可隔离所有系统级残留。
SYSTEM_LIBRARY="$SYSTEM_ROOT/Library"

# WHAT: 检查已限定的候选路径是否含链接；HOW: 拒绝链接本身并比较父目录物理路径；WHY: 数据必须留在声明的物理目录边界内。
physical_target() {
    # WHAT: 保存候选及父目录信息；HOW: 在函数内定义三个变量；WHY: 校验不会覆盖调用方的路径变量。
    local path="$1" parent resolved
    # WHAT: 拒绝明显不安全的候选；HOW: 要求绝对路径、非符号链接且无控制字符；WHY: 路径和显示范围必须确定。
    [[ "$path" == /* && ! -L "$path" && ! "$path" =~ [[:cntrl:]] ]] || return 1
    # WHAT: 分离待核对的父目录；HOW: 从最后一个斜杠处去掉叶名；WHY: 叶本身和所有祖先分别验证。
    parent="${path%/*}"
    # WHAT: 补齐顶层路径的父目录；HOW: 空字符串回退为斜杠；WHY: 应用根路径下的直接项目仍有明确父目录。
    parent="${parent:-/}"
    # WHAT: 读取实际父目录；HOW: 从子 Shell 中调用 canonical_dir；WHY: 中间的链接或无法进入的目录必须使校验失败。
    resolved="$(canonical_dir "$parent" 2>/dev/null)" || return 1
    # WHAT: 确认父目录解析后仍在原路径；HOW: 比较物理与原始字符串；WHY: 不能穿过符号链接或路径别名操作其他目录。
    [[ "$resolved" == "$parent" ]]
    # WHAT: 结束物理路径检查；HOW: 返回最后比较的退出状态；WHY: 调用方可据此跳过候选。
}

# WHAT: 读取应用属性；HOW: 用 macOS PlistBuddy 的 Print 命令查询固定字段；WHY: 文件名与版本都不能替代实际 Bundle 身份。
plist_value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null; }

# WHAT: 加载已核实的应用和专属名称；HOW: 根据完整 ID 选择配置；WHY: 同名应用不能仅凭名称得到专属目录规则。
load_profile() {
    # WHAT: 识别内置的完整 Bundle ID；HOW: 将输入转为小写后比较；WHY: macOS 应用标识可能使用混合大小写。
    case "$(lower_ascii "$1")" in
        # WHAT: 选择 CC Switch 规则；HOW: 精确匹配正式 ID；WHY: 专属配置仅适用于这个应用。
        com.ccswitch.desktop)
            # WHAT: 保存标准 CC Switch ID；HOW: 设置配置标识供后续比较；WHY: 输入别名不能写入 ID 路径。
            PROFILE_ID="com.ccswitch.desktop"
            # WHAT: 保存 CC Switch 的标准显示名；HOW: 用完整名称标识常见数据目录；WHY: 已卸载时可识别正式短名与诊断。
            PROFILE_NAME="CC Switch"
            # WHAT: 收集不同打包方式的准确文件名；HOW: 用数组保留每个 .app 别名；WHY: 名称含空格也应各自精确匹配。
            PROFILE_ALIASES=("$PROFILE_NAME.app" cc-switch.app ccswitch.app "$PROFILE_ID.app")
            # WHAT: 完成 CC Switch 分支；HOW: 用双分号结束；WHY: 保持该应用的配置不被覆盖。
            ;;
        # WHAT: 选择 VS Code 正式版规则；HOW: 精确匹配正式版 ID；WHY: Insiders 等版本的数据另有归属。
        com.microsoft.vscode)
            # WHAT: 保存 VS Code 标准标识；HOW: 使用正式版 ID 的原始大小写；WHY: 在大小写敏感卷上也能构建正确路径。
            PROFILE_ID="com.microsoft.VSCode"
            # WHAT: 保存 VS Code 正式名称；HOW: 用完整显示名作为已知数据别名；WHY: Finder 展示的名称与 ID 不同。
            PROFILE_NAME="Visual Studio Code"
            # WHAT: 设置标准应用包名；HOW: 将唯一常用名称写入数组；WHY: 主程序可和其他内置应用共用精确遍历。
            PROFILE_ALIASES=("$PROFILE_NAME.app")
            # WHAT: 完成 VS Code 分支；HOW: 结束当前 case 分支；WHY: 规则不应落入 Magpie 或默认项。
            ;;
        # WHAT: 选中 Magpie 的已核实规则；HOW: 匹配标准化后的完整 Bundle ID；WHY: 同名应用不共享此规则。
        com.yetone.magpie)
            # WHAT: 记录正式 Bundle ID；HOW: 使用 Magpie 的 macOS 标识；WHY: 应用卸载后也能确认数据归属。
            PROFILE_ID="com.yetone.magpie"
            # WHAT: 提供 Magpie 的标准名称；HOW: 使用官方的短名；WHY: 应用包不在时仍能识别同名的日志和 Library 缓存。
            PROFILE_NAME="magpie"
            # WHAT: 提供已知应用包文件名；HOW: 由官方短名生成别名；WHY: 预览和执行沿用相同的应用查找入口。
            PROFILE_ALIASES=("$PROFILE_NAME.app")
            # WHAT: 结束 Magpie 映射；HOW: 结束此 case 分支；WHY: 防止通用分支清空匹配结果。
            ;;
        # WHAT: 处理没有内置规则的标识；HOW: 命中兜底分支；WHY: 任意应用仍可凭实际 ID 使用通用规则。
        *)
            # WHAT: 清除专属配置标识；HOW: 设置为空字符串；WHY: 不能继承先前查过的应用配置。
            PROFILE_ID=""
            # WHAT: 清除已知专属名称；HOW: 初始化为空文本；WHY: 避免把其他应用的名称拼进路径。
            PROFILE_NAME=""
            # WHAT: 清除旧的安装别名；HOW: 为数组赋空值；WHY: 查找只应使用当前请求的名称。
            PROFILE_ALIASES=()
            # WHAT: 结束通用配置分支；HOW: 结束 case 分支；WHY: 当前应用此后由通用路径规则处理。
            ;;
            # WHAT: 完成应用配置选择；HOW: 闭合 case；WHY: 上层调用可统一读取配置结果。
    esac
    # WHAT: 结束配置加载函数；HOW: 用大括号闭合；WHY: 不在读取配置过程中触及磁盘文件。
}

# WHAT: 初始化待核对的 Bundle ID；HOW: 先复制调用者提供的 ID；WHY: 未指定时可由精确名称映射或 plist 确定。
EXPECTED_ID="$REQUESTED_ID"
# WHAT: 准备精确查找名称数组；HOW: 初始化为无元素列表；WHY: ID 模式无需猜测应用包文件名。
WANTED_APPS=()
# WHAT: 识别显式 ID 的配置；HOW: 在目标 ID 非空时走此分支；WHY: 已卸载软件也可能有正式短名规则。
if [[ -n "$REQUESTED_ID" ]]; then
    # WHAT: 加载指定 ID 的规则；HOW: 把原输入交给 load_profile；WHY: 可取得标准的大小写与专属数据位置。
    load_profile "$REQUESTED_ID"
    # WHAT: 固定预计标识；HOW: 优先使用已核实规则的标准 ID；WHY: 后续比较时仍保留通用应用的实际 ID。
    EXPECTED_ID="${PROFILE_ID:-$REQUESTED_ID}"
# WHAT: 用名称定位内置应用；HOW: 仅匹配不含路径分隔符的查询；WHY: 明确路径应从所选应用包读取身份。
elif [[ -n "$QUERY" && "$QUERY" != */* ]]; then
    # WHAT: 去掉可能提供的 .app 扩展名；HOW: 用忽略扩展名大小写的后缀模式；WHY: 输入 Finder 名称或包名应得到相同查询。
    app_query="${QUERY%.[aA][pP][pP]}"
    # WHAT: 识别确切的历史名称；HOW: 转为小写后比较有限别名；WHY: 已核实的应用名称可以追查该应用的残留。
    case "$(lower_ascii "$app_query")" in
        # WHAT: 归一 CC Switch 的三种别名；HOW: 都载入同一官方 ID；WHY: Homebrew 名称和 Finder 名称写法不同。
        cc-switch | "cc switch" | ccswitch) load_profile com.ccswitch.desktop ;;
        # WHAT: 归一 VS Code 正式版别名；HOW: 按完整短名映射到正式版规则；WHY: 避免根据模糊的 Code 一词认定身份。
        visual-studio-code | "visual studio code" | "vs code") load_profile com.microsoft.VSCode ;;
        # WHAT: 识别 Magpie 名称；HOW: 把小写短名映射到核实 ID；WHY: 应用包不在时也可检查残留。
        magpie) load_profile com.yetone.magpie ;;
        # WHAT: 兼容用正式 ID 作已知名称；HOW: 尝试在内置 ID 中精确查找；WHY: 通用名称只按完全相同的包名匹配。
        *) load_profile "$app_query" ;;
            # WHAT: 结束名称到配置的映射；HOW: 闭合 case；WHY: 下面据此组装搜索名称。
    esac
    # WHAT: 检查是否有已核实配置；HOW: 判断加载结果的 ID 是否非空；WHY: 只有内置配置允许添加已知名字变体。
    if [[ -n "$PROFILE_ID" ]]; then
        # WHAT: 固定内置应用的身份要求；HOW: 保存标准 ID；WHY: 找到同名仿冒应用时必须拒绝套用清理规则。
        EXPECTED_ID="$PROFILE_ID"
        # WHAT: 设置精确包名候选；HOW: 合并内置别名和调用者的名称；WHY: 输入格式和安装包命名都可保留。
        WANTED_APPS=("${PROFILE_ALIASES[@]}" "$app_query.app")
    # WHAT: 处理普通应用名称；HOW: 在没有内置配置时进入此分支；WHY: 不根据片段推断该应用的数据身份。
    else
        # WHAT: 仅设置实际查询包名；HOW: 用剥去旧扩展的名称追加一次 .app；WHY: Finder 的扩展名显示设置不影响匹配。
        WANTED_APPS=("$app_query.app")
        # WHAT: 结束候选包名设置；HOW: 闭合内置配置条件；WHY: 查找入口取得完整的精确名称数组。
    fi
    # WHAT: 结束目标分类；HOW: 闭合 ID 与名称分支；WHY: 显式路径仍由后面的路径逻辑处理。
fi

# WHAT: 搜索安装的应用包；HOW: 在子 Shell 中调整匹配设置并输出空字节分隔路径；WHY: 名称选择不会改变其他路径规则或损坏带空格的路径。
find_apps() (
    # WHAT: 准备扫描变量；HOW: 将可选的名称片段和遍历变量限定为局部值；WHY: 查找过程不改写最终应用选择。
    local partial="${1:-}" root candidate wanted plist name_matches
    # WHAT: 在此查找中忽略大小写；HOW: 在子 Shell 打开 nocasematch；WHY: Finder 名称搜索容忍大小写差异。
    shopt -s nocasematch
    # WHAT: 逐一消费应用路径；HOW: 用 read -d 读取 find 的空字节分隔输出；WHY: 包名中的空格不应拆成多项。
    while IFS= read -r -d '' candidate; do
        # WHAT: 排除无法安全展示的标题；HOW: 拒绝包路径中的控制字符；WHY: 选择列表不能被换行或终端序列伪造。
        [[ ! "$candidate" =~ [[:cntrl:]] ]] || continue
        # WHAT: 支持旧入口的名称片段搜索；HOW: 仅在有片段参数时查找实际包名；WHY: 模糊范围只用于应用发现。
        if [[ -n "$partial" ]]; then
            # WHAT: 输出符合片段的实际应用；HOW: 将片段用引号固定为字面文字且排除符号链接；WHY: 星号等搜索字符不能扩大目标或跟随链接。
            [[ ! -L "$candidate" && "${candidate##*/}" == *"$partial"* ]] && printf '%s\0' "$candidate"
            # WHAT: 结束此候选的片段比较；HOW: 直接读取下一个 find 结果；WHY: 片段查找不依赖可能缺失的候选 plist。
            continue
            # WHAT: 闭合片段搜索；HOW: 结束提前继续的分支；WHY: 其余调用继续精确匹配。
        fi
        # WHAT: 为新候选重置匹配状态；HOW: 将名称匹配标志设为零；WHY: 上一个候选的结果不能影响当前项。
        name_matches=0
        # WHAT: 检查已知包名；HOW: 逐元素遍历精确名称数组；WHY: 多个别名可以代表单一应用身份。
        for wanted in "${WANTED_APPS[@]}"; do
            # WHAT: 记录完全相同的包名；HOW: 比较末段名称，命中即跳出内层循环；WHY: 不需要再匹配剩余别名。
            [[ "${candidate##*/}" != "$wanted" ]] || {

                # WHAT: 记录名称命中；HOW: 把匹配标志设为一；WHY: 后续可直接选取候选应用。
                name_matches=1

                # WHAT: 停止搜索同一包名；HOW: 跳出别名循环；WHY: 避免一份应用重复进入清单。
                break

                # WHAT: 结束命中处理；HOW: 闭合命令组；WHY: 没有命中时继续匹配别名。
            }
            # WHAT: 结束同一候选的别名检查；HOW: 闭合内层循环；WHY: 仍需用已核实的 ID 识别名称不同的应用。
        done
        # WHAT: 生成候选的主 plist 路径；HOW: 追加应用标准 Contents/Info.plist；WHY: ID 查询也需识别仍在使用的应用链接，随后仅接受物理应用包进入清单。
        plist="$candidate/Contents/Info.plist"
        # L1 WHAT: 先判断包名是否已命中；HOW: 用或运算连接包名和身份检查；WHY: 鼠标可见的精确包名也可作为候选。
        # L2 WHAT: 核对候选的实际标识；HOW: 只有在指定预期 ID 且 plist 可读时读取并比较；WHY: 已改名的应用仍能防止误清理正在使用的残留。
        if [[ "$name_matches" -eq 1 ]] ||
            { [[ -n "$EXPECTED_ID" && -f "$plist" ]] && [[ "$(plist_value "$plist" CFBundleIdentifier)" == "$EXPECTED_ID" ]]; }; then
            # WHAT: 输出已定位的应用；HOW: 每个路径后写空字节以便 read 读取；WHY: 不从终端报告中拆分文件名。
            printf '%s\0' "$candidate"
            # WHAT: 结束精确候选判断；HOW: 关闭条件分支；WHY: 下一项将独立比较。
        fi
        # WHAT: 连接候选循环与局部目录遍历；HOW: 通过进程替换把 find 结果作为循环输入；WHY: 保持循环中的 Bash 参数处理。
    done < <(
        # WHAT: 遍历两个标准应用根；HOW: 逐一处理系统和用户的 Applications 目录；WHY: 不需要扫描整块磁盘。
        for root in "$SYSTEM_APPS" "$ORIGINAL_HOME/Applications"; do
            # WHAT: 跳过不存在或含链接的目录；HOW: 要求是可核对的物理目录；WHY: 不能借 Applications 链接扩大扫描范围。
            if [[ ! -d "$root" ]] || ! physical_target "$root"; then continue; fi
            # L1 WHAT: 枚举应用候选；HOW: 不跟随链接且最多向下三层；WHY: 支持应用分组目录而无需遍历整个磁盘。
            # L2 WHAT: 只输出应用包根或链接；HOW: 按 .app 后缀匹配并剪枝，使用空字节输出；WHY: 不把包内 helper 单独列成卸载目标。
            /usr/bin/find -P "$root" -mindepth 1 -maxdepth 3 \
                \( -type d -o -type l \) -iname '*.app' -prune -print0 2>/dev/null
            # WHAT: 完成单个应用根的遍历；HOW: 关闭 for 循环；WHY: 缺失一个目录仍可检查另一个根。
        done
        # WHAT: 结束 find 的进程替换；HOW: 闭合输入子 Shell；WHY: 路径输出只供名称和 ID 查找。
    )
    # WHAT: 结束应用查找函数；HOW: 关闭函数的子 Shell；WHY: nocasematch 不会泄漏到删除路径检查。
)

# WHAT: 初始化最终的应用路径；HOW: 留空直至收到显式路径或用户选择；WHY: 已卸载应用也可以按明确 ID 处理残留。
APP_PATH=""
# WHAT: 准备应用候选数组；HOW: 初始化为空列表；WHY: 多个候选时必须逐个展示给调用者。
APP_CANDIDATES=()
# WHAT: 识别明确指定的应用路径；HOW: 接受含斜杠的路径或当前目录内存在的 .app 名称；WHY: 显式路径应优先于名称搜索。
if [[ "$QUERY" == */* || ("$QUERY" == *.[aA][pP][pP] && (-e "$QUERY" || -L "$QUERY")) ]]; then
    # WHAT: 规范路径的尾部；HOW: 去掉一个可能存在的斜杠；WHY: 检查应用扩展名和链接时需要精确叶名。
    path="${QUERY%/}"
    # L1 WHAT: 检查应用包目录；HOW: 同时要求 .app 后缀、目录类型且不是叶链接；WHY: 普通文件或链接绝不能作为应用卸载。
    # L2 WHAT: 解释应用目录校验失败；HOW: 用错误状态提示名称或 Bundle ID 两种残留入口；WHY: 路径不存在时无需猜测其他目标。
    [[ "$path" == *.[aA][pP][pP] && -d "$path" && ! -L "$path" ]] ||
        die 1 "不是可卸载的 .app 目录：${QUERY}。已经卸载时请用软件名或 --bundle-id。"
    # WHAT: 获得绝对路径锚点；HOW: 将相对路径接到当前物理目录下；WHY: 后续比较不受 cd 路径别名影响。
    [[ "$path" == /* ]] || path="$(pwd -P)/$path"
    # WHAT: 读取输入路径的物理父目录；HOW: 去掉叶名后执行 cd -P；WHY: 路径无法进入时立即停止。
    parent="$(canonical_dir "${path%/*}/" 2>/dev/null)" || die 1 "无法访问应用路径：$QUERY"
    # WHAT: 检查上级路径是否经过符号链接；HOW: 比较逻辑和物理父目录；WHY: 应用名正确也不能借链接触及未获准的文件。
    [[ "$(CDPATH='' cd -L -- "${path%/*}/" 2>/dev/null && pwd -L)" == "$parent" ]] || die 1 "应用路径包含符号链接：$QUERY"
    # WHAT: 保存可确认的完整应用路径；HOW: 拼接物理父目录与原包名；WHY: 清单与删除阶段使用同一绝对路径。
    APP_PATH="${parent%/}/${path##*/}"
    # WHAT: 约束显式应用路径的测试范围；HOW: 测试时要求在指定用户或系统根下；WHY: 防止夹具调用误操作真实安装应用。
    [[ -z "$SYSTEM_ROOT" || "$APP_PATH" == "$SYSTEM_ROOT/"* || "$APP_PATH" == "$ORIGINAL_HOME/"* ]] || die 1 "应用路径超出测试根目录。"
# WHAT: 使用名称或标识搜索；HOW: 在没有显式路径时进入此分支；WHY: 仍可核对未知安装位置或已卸载的应用。
else
    # WHAT: 收集精确应用候选；HOW: 读取查找函数的空字节分隔结果并逐项存入数组；WHY: 名称中包含空格也能完整保留。
    while IFS= read -r -d '' path; do APP_CANDIDATES+=("$path"); done < <(find_apps)
    # WHAT: 兼容旧名称片段查找；HOW: 只有废纸篓模式、没有精确应用且用户按名称请求时才查片段；WHY: 专属残留与永久卸载始终使用明确身份。
    if [[ "$DISPOSITION" == trash && "${#APP_CANDIDATES[@]}" -eq 0 && -z "$REQUESTED_ID" && -n "$app_query" ]]; then
        # WHAT: 收集片段命中的应用包；HOW: 用引号保护查询文本并按原路径读取；WHY: 片段不会被用于猜测数据目录。
        while IFS= read -r -d '' path; do APP_CANDIDATES+=("$path"); done < <(find_apps "$app_query")
        # WHAT: 结束旧模式的名称搜索；HOW: 关闭回退分支；WHY: 后续只接受一个被确认的具体应用。
    fi
    # WHAT: 防止按 ID 清理仍安装的应用；HOW: 当显式 ID 查到任意候选时停止；WHY: 卸载已安装应用应先选定明确的 .app 路径。
    if [[ -n "$REQUESTED_ID" && "${#APP_CANDIDATES[@]}" -gt 0 ]]; then
        # WHAT: 告知阻止处理的应用；HOW: 将每个完整路径写到标准错误；WHY: 用户能辨别影响到的安装位置。
        printf '  %s\n' "${APP_CANDIDATES[@]}" >&2
        # WHAT: 阻止残留清理；HOW: 以错误状态退出并给出所需目标类型；WHY: 不删除正在使用的应用数据。
        die 1 "该 Bundle ID 在应用目录中仍有 .app，请先按完整 .app 路径卸载。"
        # WHAT: 结束显式 ID 的安装检查；HOW: 闭合条件；WHY: 普通名称候选继续走应用选择流程。
    fi
    # WHAT: 识别应用歧义；HOW: 判断候选数是否大于一；WHY: 清理计划只应对应一个应用。
    if [[ "${#APP_CANDIDATES[@]}" -gt 1 ]]; then
        # WHAT: 限定候选选择为交互终端；HOW: 非终端时拒绝自行选择；WHY: 自动化不能默认卸载第一个匹配的应用。
        if [[ ! -t 0 ]]; then
            # WHAT: 展示可以明确指定的路径；HOW: 把每个候选按独立行打印到错误输出；WHY: 调用者能用完整路径重试。
            printf '  %s\n' "${APP_CANDIDATES[@]}" >&2
            # WHAT: 拒绝多义的非交互调用；HOW: 说明需要完整 .app 路径并退出；WHY: 不能盲目采用匹配顺序。
            die 1 "找到多个候选，请改用完整 .app 路径。"
            # WHAT: 结束非交互拒绝分支；HOW: 闭合终端检测；WHY: 下面只在终端显示选择菜单。
        fi
        # WHAT: 标注应用选择范围；HOW: 在 Bash 编号菜单前打印说明；WHY: 用户能区分选择应用与批准删除。
        echo "找到多个应用："
        # WHAT: 提供编号选择；HOW: 用 Bash select 把路径数组交给菜单；WHY: 无需重新输入含空格的完整路径。
        select selected in "${APP_CANDIDATES[@]}"; do
            # WHAT: 记录有效选择；HOW: 只接受 select 返回的非空数组元素；WHY: 非法编号不能成为清理目标。
            [[ -n "$selected" ]] && {
                # WHAT: 保存用户选择；HOW: 将菜单返回的完整路径赋给 APP_PATH；WHY: 下一步需要按实际应用包读取身份。
                APP_PATH="$selected"
                # WHAT: 结束选择；HOW: 退出 select 循环；WHY: 每次只处理一个应用。
                break
                # WHAT: 结束有效选择分支；HOW: 闭合命令组；WHY: 无效输入仍可继续选择。
            }
            # WHAT: 结束一次选择处理；HOW: 闭合 select 循环；WHY: 无效编号继续等待有效输入。
        done
        # WHAT: 检查是否实际选择过应用；HOW: 在自然读完输入后确认路径非空；WHY: 终端关闭应取消清理。
        [[ -n "$APP_PATH" ]] || die 1 "未选择应用，操作已取消。"
    # WHAT: 接受唯一应用或继续已卸载流程；HOW: 当没有歧义时走统一分支；WHY: 不为一项结果重复请求编号。
    else
        # WHAT: 固定唯一的安装路径；HOW: 读取数组首项，缺省为空；WHY: 空值代表只能按已核实身份扫描残留。
        APP_PATH="${APP_CANDIDATES[0]:-}"
        # WHAT: 完成候选选择；HOW: 闭合多候选分支；WHY: 接下来读取应用包身份。
    fi
    # WHAT: 结束显式路径与候选分发；HOW: 闭合主条件；WHY: 预览与执行从此使用同一条精确应用路径。
fi

# WHAT: 初始化应用显示名；HOW: 默认留空并在实际安装时读 plist；WHY: 已卸载的未知应用没有可核实的显示名。
APP_NAME=""
# WHAT: 准备正式与辅助标识列表；HOW: 初始数组为空；WHY: 下文只记录从选定应用包实际读到的子标识。
BUNDLE_IDS=()
# WHAT: 从明确的应用包读取身份；HOW: 判断是否存在最终路径；WHY: 未安装时必须仅依赖已核实的 ID。
if [[ -n "$APP_PATH" ]]; then
    # WHAT: 构造主 plist 的标准位置；HOW: 把 Contents/Info.plist 接到应用包路径；WHY: 实际标识以应用元数据为准。
    INFO_PLIST="$APP_PATH/Contents/Info.plist"
    # L1 WHAT: 检查主 plist 安全可读；HOW: 要求是普通文件且路径各级无符号链接；WHY: 不从应用包以外取身份数据。
    # L2 WHAT: 报告身份来源不可用；HOW: 列出应用路径并以错误状态终止；WHY: 缺失 plist 时不猜测应清理的数据。
    if [[ ! -f "$INFO_PLIST" ]] || ! physical_target "$INFO_PLIST"; then
        die 1 "应用缺少可安全读取的 Info.plist：$APP_PATH"

    # WHAT: 结束标识确认；HOW: 关闭条件分支；WHY: 确认实际标识后才收集数据路径。
    fi
    # WHAT: 读取应用标识；HOW: 查询 Info.plist 的 CFBundleIdentifier；WHY: 以明确的包归属生成精确数据路径。
    BUNDLE_ID="$(plist_value "$INFO_PLIST" CFBundleIdentifier)"
    # WHAT: 验证实际 ID 格式；HOW: 拒绝不符合限定字符规则的标识；WHY: plist 内容不能改变数据目录边界。
    valid_bundle_id "$BUNDLE_ID" || die 1 "无法读取有效的 Bundle ID：$APP_PATH"
    # L1 WHAT: 核对实际 ID 与内置规则一致；HOW: 在要求 ID 时用小写形式比较；WHY: 名称相同也不能套用其他应用的专属清理。
    # L2 WHAT: 说明实际标识冲突；HOW: 输出两个标识并终止；WHY: 应用身份不一致时没有安全默认目标。
    [[ -z "$EXPECTED_ID" || "$(lower_ascii "$BUNDLE_ID")" == "$(lower_ascii "$EXPECTED_ID")" ]] ||
        die 1 "应用的 Bundle ID（${BUNDLE_ID}）与已知 ID（${EXPECTED_ID}）不符，已中止。"

    # WHAT: 读取人能识别的应用名称；HOW: 优先使用 CFBundleDisplayName；WHY: 报告应显示用户熟悉的名称。
    APP_NAME="$(plist_value "$INFO_PLIST" CFBundleDisplayName)"
    # WHAT: 在缺少显示名称时查询内置包名；HOW: 仅为空时读取 CFBundleName；WHY: 有效应用不一定写出两个可选字段。
    [[ -n "$APP_NAME" ]] || APP_NAME="$(plist_value "$INFO_PLIST" CFBundleName)"
    # WHAT: 使用应用包名作为最后的显示名称；HOW: 取绝对路径最后一段；WHY: 两个名称字段都缺失时仍可生成可读报告。
    [[ -n "$APP_NAME" ]] || APP_NAME="${APP_PATH##*/}"
    # WHAT: 去掉名称可能含有的 .app 扩展；HOW: 按不区分扩展大小写的模式去尾；WHY: Library 数据目录的名称通常不含包扩展。
    APP_NAME="${APP_NAME%.[aA][pP][pP]}"
    # WHAT: 拒绝会跳目录的显示名称；HOW: 清空点、双点和含斜杠的名称；WHY: 不可信的显示文字不能生成越界路径。
    case "$APP_NAME" in . | .. | */*) APP_NAME="" ;; esac
    # WHAT: 屏蔽含控制字符的名称；HOW: 匹配控制字符类别并清空；WHY: 此名称之后会进入终端清单和路径匹配。
    [[ ! "$APP_NAME" =~ [[:cntrl:]] ]] || APP_NAME=""

    # WHAT: 枚举已安装应用中的辅助组件；HOW: 逐条读取物理 find 找到的 plist；WHY: helper 和扩展可能有独立偏好与缓存。
    while IFS= read -r -d '' child_plist; do
        # WHAT: 获取辅助组件的实际标识；HOW: 从当前 plist 查询 CFBundleIdentifier；WHY: 包内文件名本身不能证明数据归属。
        child_id="$(plist_value "$child_plist" CFBundleIdentifier)"
        # WHAT: 限制子标识归属；HOW: 要求主 ID 后带点号且整体格式有效；WHY: 独立第三方组件的数据不随应用清理。
        if [[ "$child_id" != "$BUNDLE_ID".* ]] || ! valid_bundle_id "$child_id"; then continue; fi
        # WHAT: 初始化当前 ID 的去重标记；HOW: 将标记清零；WHY: 同一命名空间可能在多个 plist 重复出现。
        duplicate=0
        # WHAT: 查找之前已知的子标识；HOW: 遍历已收集数组；WHY: Bash 3.2 无需关联数组也能精确去重。
        for known_id in "${BUNDLE_IDS[@]}"; do
            # WHAT: 标记已出现的 ID；HOW: 完全一致时把标记置一；WHY: 每个标识只应生成一组清理路径。
            [[ "$known_id" == "$child_id" ]] && duplicate=1
            # WHAT: 结束子标识比较；HOW: 闭合内层循环；WHY: 汇总决定是否添加候选组件。
        done
        # WHAT: 保存首次见到的辅助标识；HOW: 仅在去重标记为零时追加；WHY: 保持报告与 on-disk 检查的顺序稳定。
        [[ "$duplicate" -eq 1 ]] || BUNDLE_IDS+=("$child_id")
        # WHAT: 限定辅助 plist 的来源；HOW: 对 Contents 以空字节输出普通文件且不跟随链接；WHY: 不会借子路径去读应用包外的文件。
    done < <(/usr/bin/find -P "$APP_PATH/Contents" -maxdepth 8 -type f -name Info.plist -print0 2>/dev/null)
# WHAT: 处理已卸载的应用；HOW: 在没有实际包路径时走身份残留分支；WHY: 只有经核实的 ID 能代表已移除应用。
else
    # WHAT: 要求有效身份线索；HOW: 若没有预期 ID 则提示按已核实的标识重试；WHY: 未知名称不能直接变成磁盘匹配条件。
    [[ -n "$EXPECTED_ID" ]] || die 1 "未在 /Applications 或 ~/Applications 找到应用：${QUERY}。已卸载的软件请用 --bundle-id 指定已核实的 Bundle ID。"
    # WHAT: 使用预先核实的主标识；HOW: 将预期 ID 复制到通用规则变量；WHY: 之后与实际应用使用同一组精确路径规则。
    BUNDLE_ID="$EXPECTED_ID"
    # WHAT: 禁止以残留模式清理 macOS 系统标识；HOW: 转小写并拒绝 com.apple 命名空间；WHY: 系统应用已不存在的结论不能由此脚本推断。
    case "$(lower_ascii "$BUNDLE_ID")" in com.apple | com.apple.*) die 1 "不按 Bundle ID 清理 macOS 系统应用数据。" ;; esac
    # WHAT: 结束应用身份读取；HOW: 闭合已安装和残留分支；WHY: 后续都使用明确的主标识。
fi
# WHAT: 将主标识放在关联标识首位；HOW: 前置 BUNDLE_ID 并保留子数组顺序；WHY: 预览清单可先展示主应用身份。
BUNDLE_IDS=("$BUNDLE_ID" "${BUNDLE_IDS[@]}")
# WHAT: 根据最终 ID 重新加载路径规则；HOW: 使用已经验证的 BUNDLE_ID；WHY: 显式应用路径可能与先前推断的文件名无关。
load_profile "$BUNDLE_ID"

# WHAT: 默认不指定 Magpie 配置根；HOW: 将根路径初始化为空；WHY: 其他应用沿用现有的删除规则。
MAGPIE_CONFIG_ROOT=""
# WHAT: 为已核实的 Magpie 设置配置根；HOW: 只在匹配正式 ID 时选用默认短名路径；WHY: 自定义位置和同名应用的数据不应进入删除计划。
[[ "$PROFILE_ID" != com.yetone.magpie ]] || MAGPIE_CONFIG_ROOT="$ORIGINAL_HOME/.config/magpie"

# WHAT: 初始化废纸篓的共用数据保护标记；HOW: 默认允许收集已核实残留；WHY: 只有发现第二套同 ID 安装才缩窄范围。
OTHER_INSTALLATION=""
# WHAT: 检查废纸篓应用是否还有同身份副本；HOW: 仅在实际选定应用包时执行；WHY: 多份安装可能共用偏好、缓存和启动项。
if [[ "$DISPOSITION" == trash && -n "$APP_PATH" ]]; then
    # WHAT: 遍历同完整 ID 的其他安装；HOW: 读共享查找函数的空字节分隔结果；WHY: 相似名称不表示数据共用。
    while IFS= read -r -d '' path; do
        # WHAT: 略过本次选定的软件包；HOW: 用完整物理路径精确比较；WHY: 当前应用本身不能误报为第二份安装。
        [[ "$path" != "$APP_PATH" ]] || continue
        # WHAT: 记录仍使用同一 Bundle ID 的副本；HOW: 保留找到的第一个其他路径；WHY: 有一个副本时就要保留应用数据。
        OTHER_INSTALLATION="$path"
        # WHAT: 结束副本查找；HOW: 找到明确副本后跳出循环；WHY: 无需继续扫描即可应用保护规则。
        break
        # L1 WHAT: 复用精确 ID 查询；HOW: 在子 Shell 中为查找构造独立的名称和 ID 状态；WHY: 不把原应用别名当成副本证据。
        # L2 WHAT: 仅输出由实际 ID 命中的应用；HOW: 清空包名匹配数组；WHY: 同名不同 ID 的应用不会触发副本保护。
        # L3 WHAT: 固定副本预期标识；HOW: 使用实际主 Bundle ID；WHY: 文件名不同的副本也可被定位。
        # L4 WHAT: 开始标准位置查找；HOW: 调用同一个 find_apps 函数；WHY: 搜索边界与正常识别一致。
        # L5 WHAT: 关闭进程替换；HOW: 通过圆括号结束查找子 Shell；WHY: 上层仍保留初次查询的配置。
    done < <(
        WANTED_APPS=()
        EXPECTED_ID="$BUNDLE_ID"
        find_apps
    )
    # WHAT: 结束废纸篓特有的副本核对；HOW: 关闭模式条件；WHY: 其他卸载入口保留原有的目标规则。
fi

# WHAT: 记下无法安全检查的目标；HOW: 在跳过列表做精确去重；WHY: 不可访问或链接路径不应被误报为已清理。
remember_blocked() {
    # WHAT: 保存循环变量；HOW: 将比较项定义在函数内；WHY: 不干扰调用方的候选路径。
    local blocked
    # WHAT: 查找先前已报告的路径；HOW: 遍历已跳过数组；WHY: 多条检测规则可能报告同一个受保护目录。
    for blocked in "${SKIPPED_TARGETS[@]}"; do
        # WHAT: 跳过重复记录；HOW: 相等时立刻成功返回；WHY: 报告同一问题一次即可。
        [[ "$blocked" != "$1" ]] || return 0
        # WHAT: 结束重复路径查找；HOW: 闭合遍历循环；WHY: 只有找不到时才追加。
    done
    # WHAT: 保存未能处理的路径；HOW: 将完整参数追加到跳过数组；WHY: 删除后复查可区分无残留与无法核实。
    SKIPPED_TARGETS+=("$1")
    # WHAT: 结束跳过收集函数；HOW: 闭合函数体；WHY: 不对这些项目执行删除。
}

# WHAT: 判断候选父目录能否核对；HOW: 区分不存在和无权限进入的祖先；WHY: 不能把权限失败误记成清理完成。
target_parent_is_checkable() {
    # WHAT: 取到待核对的父目录；HOW: 在局部变量中截去最后一个路径组件；WHY: 此处只检查候选的祖先。
    local parent="${1%/*}"
    # WHAT: 补齐顶层路径的父目录；HOW: 空值替换为斜杠；WHY: 遍历祖先时需要有明确终点。
    parent="${parent:-/}"
    # WHAT: 识别无法直接看到的父目录；HOW: 同时检查普通存在与可能悬空的链接；WHY: 更深处的无权限路径也会让 test -e 返回假。
    if [[ ! -e "$parent" && ! -L "$parent" ]]; then
        # WHAT: 向上寻找首个可见祖先；HOW: 循环移除末段直到建立性质或抵达根；WHY: 能区分缺目录和拒绝进入祖先。
        while [[ "$parent" != / && ! -e "$parent" && ! -L "$parent" ]]; do
            # WHAT: 上移一级；HOW: 用参数展开去掉最后一段；WHY: 不需要外部命令反复解析路径。
            parent="${parent%/*}"
            # WHAT: 保护根路径终止条件；HOW: 在空值时替换为斜杠；WHY: 防止祖先循环永远停在空路径。
            parent="${parent:-/}"
            # WHAT: 结束祖先上溯；HOW: 闭合 while；WHY: 找到已存在的目录后可判断权限。
        done
        # WHAT: 记录不可进入的祖先；HOW: 检查目录类型和执行权限，失败时登记并返回；WHY: 无法核实该树的残留情况。
        [[ -d "$parent" && -x "$parent" ]] || {

            # WHAT: 登记不可访问目录；HOW: 把父目录加到跳过清单；WHY: 权限异常需要在报告中展示。
            remember_blocked "$parent"

            # WHAT: 终止当前目录检查；HOW: 返回失败状态；WHY: 不能继续访问其子项。
            return 1

            # WHAT: 完成祖先检查；HOW: 闭合失败处理组；WHY: 可访问祖先只表示该路径当前缺失。
        }
        # WHAT: 排除确实没有直接父目录的候选；HOW: 返回失败以跳过后续存在检查；WHY: 不报告确实未创建的可选目录。
        return 1
        # WHAT: 结束缺失父目录分支；HOW: 闭合条件；WHY: 下方只检查看得见的直接父目录。
    fi
    # WHAT: 验证直接父目录可进入；HOW: 检查目录类型和搜索权限；WHY: 路径可能存在但不具备可靠访问条件。
    if [[ ! -d "$parent" || ! -x "$parent" ]]; then
        # WHAT: 记录该父目录未能检查；HOW: 将其路径加入跳过数组；WHY: 用户需要知道权限或路径异常未被清理。
        remember_blocked "$parent"
        # WHAT: 拒绝当前候选；HOW: 返回非零状态；WHY: 无需尝试读取或修改不可访问的子项。
        return 1
        # WHAT: 结束父目录异常分支；HOW: 闭合条件；WHY: 仅可进入的目录供下一步物理路径检查。
    fi
    # WHAT: 允许进一步核对精确候选；HOW: 返回成功；WHY: 如果父目录是链接，随后由 physical_target 阻止删除。
    return 0
    # WHAT: 结束父目录检查函数；HOW: 闭合函数体；WHY: 访问条件与最终删除条件各有单独检查位置。
}

# WHAT: 把存在且可明确核对的路径加入清单；HOW: 按用户或系统归属保存在对应数组；WHY: 清单只包含实际存在的已识别目标。
add_if_exists() {
    # WHAT: 准备范围和去重变量；HOW: 将首个参数与循环状态定义成局部变量；WHY: 可在一次调用提供多条路径。
    local scope="$1" path existing duplicate
    # WHAT: 移除范围参数；HOW: 用 shift 让剩余参数全部是路径；WHY: 循环不应把用户或系统标记误作文件名。
    shift
    # WHAT: 验证传入的每个精确路径；HOW: 按原数组参数逐项循环；WHY: 引号内的空格属于文件路径。
    for path in "$@"; do
        # WHAT: 检查候选父目录能否访问；HOW: 复用父目录校验并跳过失败项；WHY: 不对未知祖先继续探测或生成删除计划。
        target_parent_is_checkable "$path" || continue
        # WHAT: 检查目标是否存在；HOW: 同时检测真实路径与悬空链接；WHY: 链接也需要在后续报告为跳过。
        [[ -e "$path" || -L "$path" ]] || continue
        # WHAT: 初始化当前路径的重复标记；HOW: 为本次迭代清零；WHY: 上个候选的检验结果不应传播。
        duplicate=0
        # WHAT: 去掉跨规则重复的路径；HOW: 遍历已接受和已跳过两个范围的结果；WHY: 备份、日志等路径可被多条规则找到。
        for existing in "${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}" "${SKIPPED_TARGETS[@]}"; do
            # WHAT: 发现完全相同的路径；HOW: 标记重复并退出内层查找；WHY: 保留首个判定避免执行两遍。
            [[ "$existing" != "$path" ]] || {

                # WHAT: 标记重复路径；HOW: 将 duplicate 置为一；WHY: 同一位置只执行一次。
                duplicate=1

                # WHAT: 停止当前去重查找；HOW: 跳出内层循环；WHY: 已找到相同项目无需继续比较。
                break

                # WHAT: 完成重复处理；HOW: 关闭条件命令组；WHY: 未命中时继续遍历已有路径。
            }
            # WHAT: 结束当前路径去重查找；HOW: 闭合内层循环；WHY: 根据比较结果决定是否继续。
        done
        # WHAT: 排除已处理的候选；HOW: 重复标记非零时继续外层循环；WHY: 同一路径只应出现一次。
        [[ "$duplicate" -eq 0 ]] || continue
        # WHAT: 验证目标路径与设备边界；HOW: 拒绝符号链接、别名祖先和目录挂载点；WHY: 文件操作必须限定在已识别目录。
        if ! physical_target "$path" || { [[ -d "$path" ]] && ! same_device "$path" "${path%/*}"; }; then
            # WHAT: 记录物理边界检查失败；HOW: 把精确路径放入跳过清单；WHY: 给出保留证据且不访问链接目标。
            remember_blocked "$path"
        # WHAT: 标记用户级可操作目标；HOW: 依据收集时给定的 scope 区分；WHY: 报告可说明哪些路径是当前用户的数据。
        elif [[ "$scope" == user ]]; then
            # WHAT: 存入用户级计划；HOW: 将完整路径追加到用户目标数组；WHY: 预览和执行可复用同一记录。
            USER_TARGETS+=("$path")
        # WHAT: 处理已核实的系统级目标；HOW: 进入另一个范围分支；WHY: 这类路径可能受管理员权限保护。
        else
            # WHAT: 存入系统级计划；HOW: 将完整路径追加到系统目标数组；WHY: 执行前可单独检查系统目录权限。
            SYSTEM_TARGETS+=("$path")
            # WHAT: 结束路径分组；HOW: 闭合安全与归属条件；WHY: 下一项独立验证。
        fi
        # WHAT: 完成本次候选收集；HOW: 闭合外层循环；WHY: 调用者可继续按其他精确规则添加路径。
    done
    # WHAT: 结束通用候选收集函数；HOW: 闭合函数体；WHY: 此阶段只构建清单。
}

# WHAT: 判断能否枚举目录；HOW: 先验证父目录，再要求目标可读可进入且路径真实；WHY: 避免沿不可核实路径扫描精确数据。
can_list_dir() {
    # WHAT: 检查目录的父级访问权限；HOW: 使用统一的父目录核对函数；WHY: 可报告实际的权限阻塞点。
    target_parent_is_checkable "$1" || return 1
    # WHAT: 验证目录的存在和类型；HOW: 只对目录执行后续权限判断；WHY: 可选目录没有创建时属于正常缺失。
    if [[ -d "$1" ]]; then
        # WHAT: 确认目录可安全枚举；HOW: 检查可读可进入、物理路径和同设备；WHY: 只对预期位置的普通目录运行枚举命令。
        [[ -r "$1" && -x "$1" ]] && physical_target "$1" && same_device "$1" "${1%/*}" && return 0
        # WHAT: 记录不可列表的目录；HOW: 将实际路径交给跳过去重函数；WHY: 执行结果会说明某个已知位置为何无法验证。
        remember_blocked "$1"
        # WHAT: 结束存在目录的处理；HOW: 闭合目录分支；WHY: 未建立完整访问条件时由下面统一返回失败。
    fi
    # WHAT: 拒绝枚举不安全或不存在的目录；HOW: 返回非零状态；WHY: 调用方可跳过该位置继续核对独立项目。
    return 1
    # WHAT: 结束目录枚举检查；HOW: 闭合函数体；WHY: 读取列表本身由收集规则负责。
}

# WHAT: 检查两条路径是否位于同一设备；HOW: 比较 macOS stat 返回的设备号；WHY: 不把挂载的外部数据当作目标应用目录处理。
same_device() {
    # WHAT: 准备两个设备号；HOW: 使用函数内局部变量；WHY: 不影响其他路径检查的状态。
    local first_device second_device
    # WHAT: 读取并核对设备号是否可用；HOW: 用 stat 依次读取两条路径，读取失败即拒绝；WHY: 不能确认边界时不能允许删除。
    first_device="$(/usr/bin/stat -f %d "$1")" && second_device="$(/usr/bin/stat -f %d "$2")" || return 1
    # WHAT: 确认与参照路径同设备；HOW: 比较两个设备编号；WHY: 访问的是挂载边界内的常规路径时才通过。
    [[ "$first_device" == "$second_device" ]]
    # WHAT: 结束设备比较；HOW: 关闭函数体；WHY: 返回最终比较结果给遍历或删除步骤。
}

# WHAT: 收集 Magpie 自身的配置；HOW: 检查物理路径后按模式收集整目录或直接子项；WHY: 只有显式指定的整目录模式才会删除资源库。
collect_magpie_config_targets() {
    # WHAT: 保存配置根和当前候选；HOW: 读取已核实的默认根并记录已有跳过数；WHY: 有任何配置子项被跳过时不尝试删除其父目录。
    local config="$MAGPIE_CONFIG_ROOT" path skipped_count="${#SKIPPED_TARGETS[@]}"
    # WHAT: 判断父目录能否访问；HOW: 沿用检查不可达祖先的函数；WHY: 不能把权限故障误报为无残留。
    target_parent_is_checkable "$config" || return 0
    # WHAT: 判断配置根是否仍存在；HOW: 同时检查普通路径和链接；WHY: 即使链接已经断开也应报告跳过。
    [[ -e "$config" || -L "$config" ]] || return 0
    # WHAT: 核对配置根可安全枚举；HOW: 要求是真实可列目录且与父目录同设备；WHY: 避免进入迁移后的链接或独立挂载。
    if ! can_list_dir "$config" || ! same_device "$config" "${config%/*}"; then
        # WHAT: 标注无法安全检查的配置根；HOW: 保存精确路径到跳过清单；WHY: 不用探测链接目标就能解释为何未清理。
        remember_blocked "$config"
        # WHAT: 停止扫描该目录；HOW: 从当前收集函数返回；WHY: 其余独立路径仍可按规则处理。
        return 0
        # WHAT: 结束访问边界检查；HOW: 关闭提前返回分支；WHY: 以下只枚举通过检查的目录。
    fi
    # WHAT: 处理显式的 Magpie 整目录清理；HOW: 仅在专用模式下走此分支；WHY: 默认行为继续保留资源库。
    if [[ "$MAGPIE_SCOPE" == --purge-magpie-config ]]; then
        # WHAT: 收集整个已核实的配置目录；HOW: 只加入配置根这一条路径；WHY: 清单准确反映包含设置、备份和资源库的范围。
        add_if_exists user "$config"
        # WHAT: 结束本次配置扫描；HOW: 提前成功返回；WHY: 无需枚举目录内的数据文件。
        return 0
        # WHAT: 结束整目录模式分支；HOW: 闭合条件；WHY: 只有默认清理继续逐项收集。
    fi
    # WHAT: 枚举普通和隐藏的直接子项；HOW: 使用限定在当前目录的 glob 并排除点和双点；WHY: 原子写入和历史版本都可能留下隐藏状态。
    for path in "$config/"* "$config/".[^.]* "$config/"..?*; do
        # WHAT: 排除未匹配的 glob；HOW: 只处理存在的项目或链接；WHY: 空目录不会产生虚构的删除候选。
        [[ -e "$path" || -L "$path" ]] || continue
        # WHAT: 避免将控制字符的文件名写到报告；HOW: 只记录其父目录是跳过项；WHY: 保留该文件且不让名字干扰终端输出。
        if [[ "$path" =~ [[:cntrl:]] ]]; then
            # WHAT: 标注配置根有不可报告项目；HOW: 对父路径去重后记录；WHY: 删除后复查不能把该目录误报为已清理。
            remember_blocked "$config"
            # WHAT: 检查下一个直接子项；HOW: 跳过当前包含控制字符的候选；WHY: 不将其加入删除清单。
            continue
            # WHAT: 结束异常文件名分支；HOW: 关闭条件后继续分类；WHY: 其余安全路径仍可正常处理。
        fi
        # WHAT: 按直接子项名称区分资源库；HOW: 精确比较支持大小写差异的 library；WHY: macOS 上不同大小写也可能指向同一资源库。
        case "${path##*/}" in
            # WHAT: 保留资源库及里面的技能和服务器；HOW: 进入单独的保留列表；WHY: 其他 Agent 可能通过链接直接使用这些资源。
            [Ll][Ii][Bb][Rr][Aa][Rr][Yy]) PRESERVED_TARGETS+=("$path") ;;
            # WHAT: 收集 Magpie 的其他专属数据；HOW: 沿用按物理路径检查和去重的入口；WHY: 符号链接或不可达项不进入删除计划。
            *) add_if_exists user "$path" ;;
                # WHAT: 结束单个子项的分类；HOW: 闭合 case；WHY: 循环可继续检查下一个路径。
        esac
        # WHAT: 结束顶层扫描；HOW: 关闭单层遍历循环；WHY: 资源库及其他子目录没有被额外读取。
    done
    # WHAT: 安排移除清理后可为空的配置根；HOW: 仅在没有保留和跳过子项时最后加入；WHY: 执行只会尝试移除空目录。
    if [[ "$DISPOSITION" != trash && "${#PRESERVED_TARGETS[@]}" -eq 0 && "${#SKIPPED_TARGETS[@]}" -eq "$skipped_count" ]]; then
        # WHAT: 把配置根排在已识别的子项之后；HOW: 通过同一收集入口加入用户计划；WHY: 遍历期间新增的文件会由 rmdir 安全保留。
        add_if_exists user "$config"
        # WHAT: 结束空目录收集判断；HOW: 闭合条件；WHY: 有意保留和无法处理的目录不会全量删除。
    fi
    # WHAT: 结束 Magpie 配置收集；HOW: 关闭函数体；WHY: 预览、执行计划和复查复用相同规则。
}

# WHAT: 展示未核实的同名 XDG 目录；HOW: 仅按已安装应用的名称核对四个默认目录；WHY: 名称只提供排查线索，不授予删除资格。
show_unverified_home_targets() {
    # WHAT: 限定到没有内置规则的已安装应用；HOW: 要求有安全的应用名称且没有专属配置；WHY: 无法从已卸载应用的 ID 推断短名，也无需重复报告内置规则。
    [[ -n "$APP_NAME" && -z "$PROFILE_ID" ]] || return 0
    # WHAT: 准备候选清单；HOW: 使用函数内的路径变量和数组；WHY: 保持待核实路径与删除计划完全独立。
    local root path candidates=()
    # WHAT: 遍历四类默认 XDG 目录；HOW: 在当前用户主目录下使用固定相对路径；WHY: 不扫描整个主目录或自定义位置。
    for root in .config .cache .local/share .local/state; do
        # WHAT: 拼出一个精确同名候选；HOW: 原样使用已安全处理的应用名称；WHY: 不按关键词和前缀匹配邻居。
        path="$ORIGINAL_HOME/$root/$APP_NAME"
        # WHAT: 收集真实的同名目录；HOW: 核对目录类型和物理路径；WHY: 空缺路径和符号链接不是可自动归属的线索。
        [[ -d "$path" ]] && physical_target "$path" && candidates+=("$path")
        # WHAT: 结束固定目录遍历；HOW: 关闭循环；WHY: 一次输出全部找到的候选。
    done
    # WHAT: 有候选时提示用户核实；HOW: 检查只读清单非空；WHY: 无线索时不打印空分类。
    if [[ "${#candidates[@]}" -gt 0 ]]; then
        # WHAT: 说明此分类的处理边界；HOW: 在清单前声明不会自动删除；WHY: 避免被误读为执行计划的一部分。
        echo "以下隐藏目录仅与应用名称相同，不会自动删除："
        # WHAT: 打印待核实的精确路径；HOW: 每项加独立标签；WHY: 用户可以按路径查阅应用官方存储规则。
        printf '  [待核实] %s\n' "${candidates[@]}"
        # WHAT: 结束可选报告；HOW: 闭合非空判断；WHY: 不改变后续卸载流程。
    fi
    # WHAT: 完成只读同名核对；HOW: 结束函数；WHY: 函数不会修改任何删除列表。
}

# WHAT: 收集同一应用的精确清理范围；HOW: 从实际 Bundle ID、标准目录和已核实规则逐项生成；WHY: 预览、执行和复查需共享查找逻辑。
collect_exact_targets() {
    # WHAT: 保存两种 Library 根；HOW: 用局部变量区分用户和系统位置；WHY: 相同目录类型的项目可明确分类。
    local library="$ORIGINAL_HOME/Library" system="$SYSTEM_LIBRARY"
    # WHAT: 准备候选变量及 ByHost 位置；HOW: 将其限定在收集函数内；WHY: 该目录仅用于特殊偏好格式检查。
    local path current_id suffix name byhost="$ORIGINAL_HOME/Library/Preferences/ByHost"
    # WHAT: 初始化报告名称的允许列表；HOW: 以主 Bundle ID 作为首个精确匹配；WHY: 崩溃报告可由完整标识命名。
    local report_names=("$BUNDLE_ID")
    # WHAT: 定义已知的 UUID 格式；HOW: 使用十六进制字符和指定段长度；WHY: 偏好及崩溃文件只匹配真实的系统生成后缀。
    local uuid='[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}'
    # WHAT: 重置用户级清理目标；HOW: 在每次收集开始清空数组；WHY: 复查不能把已移除的旧路径算作残留。
    USER_TARGETS=()
    # WHAT: 重置系统级清理目标；HOW: 在每次收集开始清空数组；WHY: 系统状态可能在预览后已经更新。
    SYSTEM_TARGETS=()
    # WHAT: 重置跳过记录；HOW: 重新核对存在的路径与权限；WHY: 复查需要区分已消失和仍无法验证的目录。
    SKIPPED_TARGETS=()
    # WHAT: 重新收集刻意保留的资源；HOW: 每次扫描前清空保留列表；WHY: 复查以当前磁盘状态为准。
    PRESERVED_TARGETS=()

    # WHAT: 限定 Magpie 整目录模式的扫描；HOW: 根据专用选项只调用配置收集；WHY: 目录之外的缓存、日志和启动项不应进入计划。
    if [[ "$MAGPIE_SCOPE" == --purge-magpie-config ]]; then
        # WHAT: 检查唯一获准的配置目录；HOW: 复用配置收集函数的权限和物理路径验证；WHY: 自定义位置、符号链接和挂载点不应被递归删除。
        collect_magpie_config_targets
        # WHAT: 完成限定的配置扫描；HOW: 初始化清单后直接返回；WHY: 删除后复查也只覆盖该目录。
        return 0
        # WHAT: 结束整目录模式的分发；HOW: 闭合条件；WHY: 其他模式继续收集各自的目标。
    fi

    # WHAT: 收集两种 Magpie 清理范围共有的缓存；HOW: 只在正式 ID 匹配且无共享副本时检查默认用户路径；WHY: 缓存模式无需枚举配置、日志或后台服务。
    if [[ "$PROFILE_ID" == com.yetone.magpie && -z "$OTHER_INSTALLATION" ]]; then
        # L1 WHAT: 收集 XDG 缓存；HOW: 检查短名和精确 Bundle ID 的两个路径；WHY: 两种命名方式均已在完整清理范围内。
        # L2 WHAT: 收集 Library 缓存；HOW: 追加两个精确的用户缓存目录；WHY: Magpie 和 macOS 可能分别在此写入缓存。
        add_if_exists user "$ORIGINAL_HOME/.cache/$PROFILE_NAME" "$ORIGINAL_HOME/.cache/$PROFILE_ID" \
            "$library/Caches/$PROFILE_NAME" "$library/Caches/$PROFILE_ID"
        # WHAT: 限定仅缓存模式的收集；HOW: 收集缓存后立即成功返回；WHY: 设置、日志、启动项和系统路径不能进入这个清理清单。
        [[ "$MAGPIE_SCOPE" != --cache-only ]] || return 0
        # WHAT: 结束 Magpie 缓存收集；HOW: 闭合分支；WHY: 完整清理与其他应用继续原有规则。
    fi

    # WHAT: 判断应用包是否属于系统位置；HOW: 比较系统 Applications 和 Library 子树前缀；WHY: 系统目标可能需要 Finder 处理授权。
    if [[ "$APP_PATH" == "$SYSTEM_APPS"/* || "$APP_PATH" == "$SYSTEM_LIBRARY"/* ]]; then
        # WHAT: 收集系统目录中的准确应用包；HOW: 交给通用物理路径校验并标记系统级；WHY: 应用链接不会成为可操作项目。
        add_if_exists system "$APP_PATH"
    # WHAT: 处理其他明确提供的应用路径；HOW: 要求实际应用路径不为空；WHY: 已卸载模式没有应用包可加入计划。
    elif [[ -n "$APP_PATH" ]]; then
        # WHAT: 收集非系统应用包；HOW: 按用户级目标处理其完整路径；WHY: 应用本体与后续数据使用相同安全检查。
        add_if_exists user "$APP_PATH"
        # WHAT: 结束应用包范围区分；HOW: 闭合路径条件；WHY: 下一步只处理应用数据位置。
    fi
    # WHAT: 保护其他副本正在使用的数据；HOW: 发现相同 Bundle ID 安装时结束收集；WHY: 移动一个应用包不能同时移走其他副本的设置和缓存。
    [[ -z "$OTHER_INSTALLATION" ]] || return 0

    # WHAT: 生成已知名称的精确数据路径；HOW: 按应用显示名称和内置正式名检查固定 Library 位置；WHY: 部分应用将缓存和日志保存在名称目录下。
    for name in "$APP_NAME" "$PROFILE_NAME"; do
        # WHAT: 跳过未取得的显示名称；HOW: 只处理非空值；WHY: 空值不能把整个 Library 分类目录误加到计划中。
        [[ -n "$name" ]] || continue
        # WHAT: 在废纸篓模式限定未知显示名称的风险；HOW: 仅把内置正式名用于该模式的精确数据清理；WHY: 任意应用可以声明其他软件的显示名称。
        [[ "$DISPOSITION" != trash || "$name" == "$PROFILE_NAME" ]] || continue
        # WHAT: 允许诊断按当前名称匹配；HOW: 追加处理过的完整应用名；WHY: 诊断报告常按显示名称生成而非按标识。
        report_names+=("$name")
        # WHAT: 收集用户级名称目录；HOW: 在三个固定目录下构造完整名称；WHY: 限制范围可避免匹配其他名称的路径。
        add_if_exists user "$library/Application Support/$name" "$library/Caches/$name" "$library/Logs/$name"
        # WHAT: 收集系统级名称目录；HOW: 仅检查系统 Application Support 和 Logs 的同名项；WHY: 应用有时把专属数据放在这些标准位置。
        add_if_exists system "$system/Application Support/$name" "$system/Logs/$name"
        # WHAT: 完成确切名称的收集；HOW: 闭合名称循环；WHY: 通用 Bundle ID 规则随后独立运行。
    done

    # WHAT: 处理可核实的非标准应用目录；HOW: 用已经读取的配置 ID 分派专属规则；WHY: 通用路径无法覆盖应用自定义的短名。
    case "$PROFILE_ID" in
        # WHAT: 识别 CC Switch 官方目录；HOW: 仅对其完整标准 ID 匹配；WHY: 同名应用和同前缀配置都可能属于其他软件。
        com.ccswitch.desktop)
            # WHAT: 加入 CC Switch 配置根；HOW: 检查 Homebrew Cask 声明的精确短名路径；WHY: 设置、用量记录和本地备份都保存在该根内。
            add_if_exists user "$ORIGINAL_HOME/.cc-switch"
            # WHAT: 检查按短名写入的诊断报告；HOW: 添加 CC Switch 的精确短名；WHY: 崩溃日志可能使用应用进程名称。
            report_names+=(cc-switch)
            # WHAT: 结束 CC Switch 专属规则；HOW: 关闭 case 分支；WHY: 其他规则不会使用其目录。
            ;;
        # WHAT: 识别 VS Code 正式版；HOW: 将官方正式版 ID 与配置结果精确匹配；WHY: Insiders 和共享目录不属于正式版独占数据。
        com.microsoft.VSCode)
            # WHAT: 收集 VS Code 正式版的额外路径；HOW: 检查 .vscode 与 Library 下的 Code 目录；WHY: 官方卸载文档给出这些非 Bundle ID 名称。
            add_if_exists user "$ORIGINAL_HOME/.vscode" "$library/Application Support/Code"
            # WHAT: 结束正式版专属规则；HOW: 退出当前 case 分支；WHY: Magpie 等应用不会共用这些路径。
            ;;
        # WHAT: 应用 Magpie 的短名路径规则；HOW: 仅使用已匹配的正式 Bundle ID；WHY: 通用 Bundle ID 路径不会命中这些数据。
        com.yetone.magpie)
            # WHAT: 收集默认配置和应用状态；HOW: 使用保留资源库的专属收集函数；WHY: 资源库可继续被其他 Agent 引用。
            collect_magpie_config_targets
            # WHAT: 收集 Magpie 的可选后台服务；HOW: 使用官方 launchd 的精确路径；WHY: 不能依靠应用包内的子 Bundle 发现该启动项。
            add_if_exists user "$library/LaunchAgents/com.yetone.magpie.serve.plist"
            # WHAT: 结束 Magpie 专属处理；HOW: 退出 case 分支；WHY: 后续精确 ID 路径由通用规则收集。
            ;;
            # WHAT: 完成已核实的应用规则分派；HOW: 闭合 case；WHY: 未内置的应用直接使用标准路径。
    esac

    # WHAT: 按每个核实的标识定位实际数据；HOW: 遍历主 ID 和有效子 ID；WHY: 应用及其辅助组件可以各自留有专属文件。
    for current_id in "${BUNDLE_IDS[@]}"; do
        # L1 WHAT: 开始收集用户的缓存、运行状态和启动项；HOW: 调用统一存在性检查；WHY: 可选残留只在实际存在时进入清单。
        # L2 WHAT: 提供缓存和日志的候选路径；HOW: 使用固定目录下的完整当前标识；WHY: 仅清理已核实的应用数据。
        # L3 WHAT: 提供窗口和会话状态的路径；HOW: 给当前标识加 savedState 后缀；WHY: macOS 以固定扩展保存恢复信息。
        # L4 WHAT: 提供用户后台服务的路径；HOW: 在 LaunchAgents 与 LaunchDaemons 下匹配准确 plist；WHY: 不按服务名前缀删除其他启动项。
        add_if_exists user \
            "$library/Caches/$current_id" "$library/Logs/$current_id" \
            "$library/Saved Application State/$current_id.savedState" \
            "$library/LaunchAgents/$current_id.plist" "$library/LaunchDaemons/$current_id.plist"
        # L1 WHAT: 开始收集系统可选残留；HOW: 使用系统范围的参数调用通用入口；WHY: 系统项目需单独核对权限。
        # L2 WHAT: 加入系统缓存与日志候选；HOW: 两类目录均用完整标识命名；WHY: 系统路径也可能存有该应用的专属数据。
        # L3 WHAT: 加入系统后台启动项；HOW: 检查精确的 LaunchAgents 和 LaunchDaemons plist；WHY: 部分应用安装系统级服务。
        # L4 WHAT: 加入准确的特权 helper 路径；HOW: 使用完整标识查找单个目标；WHY: 不根据厂商前缀触及共享 helper。
        add_if_exists system \
            "$system/Caches/$current_id" "$system/Logs/$current_id" \
            "$system/LaunchAgents/$current_id.plist" "$system/LaunchDaemons/$current_id.plist" \
            "$system/PrivilegedHelperTools/$current_id"
        # L1 WHAT: 开始收集用户持久数据；HOW: 使用已核实 ID 构造的精确路径；WHY: 用户比较预览时能核对所有相关设置。
        # L2 WHAT: 加入应用支持与偏好候选；HOW: 分别查找标识目录和标识 plist；WHY: 同前缀的别的应用不会匹配。
        # L3 WHAT: 加入网络存储候选；HOW: 检查目录及 binarycookies 的精确名称；WHY: WebView 登录状态有两种存放形式。
        # L4 WHAT: 加入 WebKit 和沙盒容器；HOW: 使用当前标识限定目录名；WHY: 共享容器位于不同位置。
        # L5 WHAT: 加入脚本数据与 Cookies；HOW: 检查固定目录和文件扩展；WHY: 只处理这个应用的准确容器与文件。
        add_if_exists user \
            "$library/Application Support/$current_id" "$library/Preferences/$current_id.plist" \
            "$library/HTTPStorages/$current_id" "$library/HTTPStorages/$current_id.binarycookies" \
            "$library/WebKit/$current_id" "$library/Containers/$current_id" \
            "$library/Application Scripts/$current_id" "$library/Cookies/$current_id.binarycookies"
        # WHAT: 限制主目录下 ID 命名的隐藏数据；HOW: 检查当前 ID 是否属于 Apple 系统命名空间；WHY: 不为 Apple 应用推断非标准用户路径。
        case "$(lower_ascii "$current_id")" in
            # WHAT: 跳过 Apple 隐藏目录推断；HOW: 为系统命名空间使用空分支；WHY: 系统组件数据保留到明确的标准路径范围。
            com.apple | com.apple.*) ;;
            # WHAT: 处理其他标识的通用隐藏路径；HOW: 仅在非 Apple 分支拼接已核实 ID；WHY: 常见跨平台应用可在这些位置留存专属数据。
            *)
                # L1 WHAT: 检查默认配置与缓存目录；HOW: 用完整 Bundle ID 精确拼接两个路径；WHY: 短名和其他相似 ID 都不能自动删除。
                # L2 WHAT: 检查默认数据与状态位置；HOW: 在 .local 的 share 和 state 下查找完整 ID；WHY: 这些是 XDG 的常见默认目录。
                # L3 WHAT: 检查 ID 命名的隐藏根；HOW: 给完整标识加点前缀；WHY: 部分应用直接在用户目录下存储专属数据。
                add_if_exists user "$ORIGINAL_HOME/.config/$current_id" "$ORIGINAL_HOME/.cache/$current_id" \
                    "$ORIGINAL_HOME/.local/share/$current_id" "$ORIGINAL_HOME/.local/state/$current_id" \
                    "$ORIGINAL_HOME/.$current_id"
                # WHAT: 结束用户隐藏目录规则；HOW: 退出通用 case 分支；WHY: 下方检查系统中的其他标准数据。
                ;;
                # WHAT: 完成命名空间分发；HOW: 闭合 case；WHY: 后续系统项仍按相同的精确标识处理。
        esac
        # L1 WHAT: 开始收集系统级持久数据候选；HOW: 调用系统范围的添加函数；WHY: 预览需说明这些数据涉及系统目录。
        # L2 WHAT: 加入应用支持目录和偏好文件；HOW: 使用完整 ID 拼接路径及 plist 后缀；WHY: 避免以不确定名称归属系统数据。
        add_if_exists system \
            "$system/Application Support/$current_id" "$system/Preferences/$current_id.plist"

        # WHAT: 检查 ByHost 偏好目录；HOW: 仅在可物理列出时继续；WHY: 读取失败应记录为跳过而不能沿链接枚举。
        if can_list_dir "$byhost"; then
            # WHAT: 枚举可能的机器专属偏好项；HOW: 用完整 ID 加定界点和 plist 后缀缩窄 glob；WHY: 接下来可严格检验中间后缀格式。
            for path in "$byhost/$current_id".*.plist; do
                # WHAT: 取偏好文件的实际名称；HOW: 去掉路径前缀；WHY: 校验仅作用于叶名。
                suffix="${path##*/}"
                # WHAT: 分离机器 ID 后缀；HOW: 去除完整当前标识和分隔点；WHY: 能区分其他同前缀应用的文件。
                suffix="${suffix#"$current_id".}"
                # WHAT: 只接受系统格式的 ByHost 文件；HOW: 匹配标准 UUID 或十二位十六进制值再添加；WHY: 普通 ID 前缀不证明偏好归属。
                [[ "$suffix" =~ ^($uuid|[[:xdigit:]]{12})\.plist$ ]] && add_if_exists user "$path"
                # WHAT: 完成一个 ID 的 ByHost 文件匹配；HOW: 闭合候选循环；WHY: 每个文件独立检查机器标识格式。
            done
            # WHAT: 结束 ByHost 目录访问分支；HOW: 闭合条件；WHY: 还可扫描其他互相独立的 ID。
        fi
        # WHAT: 结束全部身份对应的标准目录收集；HOW: 闭合 ID 循环；WHY: 下方按应用名与报告格式检查其他位置。
    done

    # WHAT: 判断诊断目录是否能安全列出；HOW: 请求目录的物理和权限检查；WHY: 无法列出的目录不能用广泛搜索替代。
    if can_list_dir "$library/Logs/DiagnosticReports"; then
        # WHAT: 尝试已核实的报告名称；HOW: 遍历精确名称数组；WHY: 多种正式命名可能与同一应用关联。
        for name in "${report_names[@]}"; do
            # WHAT: 枚举特定名称的日期报告；HOW: 要求名称与年-月-日样式由限定分隔符连接；WHY: 避免找出任意同名前缀文件。
            for path in "$library/Logs/DiagnosticReports/$name"[-_][0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*; do
                # WHAT: 验证候选报告是否存在；HOW: 仅对普通文件走扩展名检查；WHY: 未匹配的 glob 与目录都不应进入计划。
                [[ -f "$path" ]] || continue
                # WHAT: 仅收集支持的崩溃报告格式；HOW: 匹配日期候选的已知诊断后缀；WHY: 同名文本或下载文件不应被误判为崩溃报告。
                case "$path" in *.ips | *.crash | *.hang | *.spin | *.diag) add_if_exists user "$path" ;; esac
                # WHAT: 完成单个报告名称的文件扫描；HOW: 闭合日期路径循环；WHY: 好的日期格式也要匹配正式名称。
            done
            # WHAT: 完成已知名称的诊断报告检查；HOW: 闭合名称循环；WHY: 接着检查同样精确的旧版 CrashReporter 格式。
        done
        # WHAT: 结束诊断目录分支；HOW: 闭合条件；WHY: 缺失该目录时可继续检查另一个容器。
    fi
    # WHAT: 考虑旧版崩溃报告数据；HOW: 先验证 CrashReporter 目录是可列表的物理位置；WHY: 该目录整体也可能被多个应用共用。
    if can_list_dir "$library/Application Support/CrashReporter"; then
        # WHAT: 按已核实的名称枚举旧版报告；HOW: 逐一遍历精确名称；WHY: 不会只凭目录位置把所有报告归给该应用。
        for name in "${report_names[@]}"; do
            # WHAT: 搜索完整名称加下划线的候选；HOW: 限定在 CrashReporter 目录和 plist 后缀；WHY: 后续 UUID 校验可以排除相似名称的报告。
            for path in "$library/Application Support/CrashReporter/$name"_*.plist; do
                # WHAT: 取候选文件名；HOW: 剥去前导父目录部分；WHY: UUID 校验使用报告的叶名。
                suffix="${path##*/}"
                # WHAT: 分离报告 UUID 和扩展部分；HOW: 删除精确的应用名与下划线；WHY: 其他应用名称不能混入 UUID。
                suffix="${suffix#"$name"_}"
                # WHAT: 加入格式明确的旧版崩溃报告；HOW: 要求真实文件和完整 UUID 加 plist 后缀；WHY: 模糊前缀不足以让文件被清理。
                [[ -f "$path" && "$suffix" =~ ^$uuid\.plist$ ]] && add_if_exists user "$path"
                # WHAT: 完成当前名称的旧报告检查；HOW: 闭合文件循环；WHY: 其余名称按同一规则核验。
            done
            # WHAT: 结束旧报告名称循环；HOW: 闭合外层 for；WHY: 下一段只处理精确的最近文件索引。
        done
        # WHAT: 结束旧崩溃目录访问分支；HOW: 闭合条件；WHY: 可选目录无需存在即可完成整体收集。
    fi

    # WHAT: 定位 macOS 的最近文件索引根；HOW: 使用用户 Library 下的固定 sharedfilelist 路径；WHY: 仅清理归属于指定应用的条目。
    local recent="$library/Application Support/com.apple.sharedfilelist"
    # WHAT: 核查索引根可以真实列出；HOW: 借用同一目录安全检查；WHY: 共享根目录的链接和受限位置不进入扫描。
    if can_list_dir "$recent"; then
        # WHAT: 加入匹配的单个索引文件；HOW: 按空字节读取有限遍历的结果；WHY: 只会处置此应用自己的最近文件记录。
        while IFS= read -r -d '' path; do add_if_exists user "$path"; done < <(
            # L1 WHAT: 查找常见版本的实际索引文件；HOW: 限定四层、普通文件且不跟随链接；WHY: 不清理整个共享文件列表目录。
            # L2 WHAT: 精确匹配索引名；HOW: 要求完整主 ID 和 sfl 或末尾单数字的 sfl 后缀；WHY: 不使用应用短名或厂商前缀判断归属。
            /usr/bin/find -P "$recent" -maxdepth 4 -type f \
                \( -iname "$BUNDLE_ID.sfl" -o -iname "$BUNDLE_ID.sfl[0-9]" \) -print0 2>/dev/null
            # WHAT: 完成精确索引候选的输入流；HOW: 关闭进程替换；WHY: 其结果已归入用户级清理候选。
        )
        # WHAT: 结束最近文件索引的收集；HOW: 闭合访问条件；WHY: 不会改动不能安全读取的索引根。
    fi
    # WHAT: 完成所有目标的收集；HOW: 结束函数；WHY: 后续使用已经构建的计划和保留记录。
}

# WHAT: 向废纸篓用户说明共享或未经核实的数据；HOW: 报告同 ID 副本、共享容器和普通同名目录；WHY: 这些线索不能自动变成可移动的路径。
show_trash_preserved_targets() {
    # WHAT: 限定提示范围；HOW: 仅在废纸篓默认范围内继续；WHY: Magpie 限定模式只应报告所选数据。
    [[ "$DISPOSITION" == trash && -z "$MAGPIE_SCOPE" ]] || return 0
    # WHAT: 准备固定 Library 和共享容器目录；HOW: 将位置和循环变量保存在函数内；WHY: 保留项不进入用户及系统目标数组。
    local library="$ORIGINAL_HOME/Library" group="$ORIGINAL_HOME/Library/Group Containers" path id root
    # WHAT: 展示依赖同一身份的安装副本；HOW: 只在检测到第二份安装时打印其路径；WHY: 用户能看到为何只移动一个应用包。
    if [[ -n "$OTHER_INSTALLATION" ]]; then
        # WHAT: 报告同 ID 副本和清理边界；HOW: 显示实际副本完整路径；WHY: 已安装副本需要继续访问共享的应用数据。
        printf '  [SKIPPED] %s（同一 Bundle ID 的其他应用副本及共用数据）\n' "$OTHER_INSTALLATION"
        # WHAT: 结束副本保留报告；HOW: 关闭可选分支；WHY: 可继续独立说明 Group Containers 的边界。
    fi
    # WHAT: 判断共享容器是否可安全枚举；HOW: 仅在真实目录上列出顶层名字；WHY: 不通过链接访问其他用户数据。
    if [[ -d "$group" ]] && physical_target "$group"; then
        # WHAT: 逐一检查共享容器名；HOW: 对 Group Containers 的直接子项使用 glob；WHY: 无需进入共享容器内部。
        for path in "$group/"*; do
            # WHAT: 保证发现项实际可展示；HOW: 检查存在或为链接并拒绝控制字符；WHY: 缺失的 glob 和伪造报告行都不应显示。
            [[ (-e "$path" || -L "$path") && ! "$path" =~ [[:cntrl:]] ]] || continue
            # WHAT: 检查主和辅助标识在共享名称中的位置；HOW: 遍历已核实的完整 ID；WHY: 团队前缀或扩展后缀可能围绕实际 ID。
            for id in "${BUNDLE_IDS[@]}"; do
                # WHAT: 报告可能有关联的共享容器；HOW: 按点分隔的 ID 位置匹配，仅打印路径后退出内层循环；WHY: 名称关联只能作为保留理由。
                case "${path##*/}" in "$id" | *."$id" | "$id".* | *."$id".*)

                    # WHAT: 展示共享数据；HOW: 输出带 SKIPPED 标记的路径；WHY: 其他应用可能仍然依赖此目录。
                    printf '  [SKIPPED] %s（共享容器）\n' "$path"

                    # WHAT: 结束该容器的匹配；HOW: 跳出标识循环；WHY: 避免同一路径多次显示。
                    break

                    # WHAT: 结束共享路径分支；HOW: 闭合匹配规则；WHY: 未命中的共享容器无需报告。
                    ;;

                # WHAT: 完成共享标识识别；HOW: 关闭 case；WHY: 下一次循环检查下一个标识。
                esac
                # WHAT: 结束当前共享名称的 ID 查找；HOW: 闭合内层循环；WHY: 一个路径最多只报告一次。
            done
            # WHAT: 完成共享目录的顶层检查；HOW: 闭合外层循环；WHY: 下方不扫描共享容器的数据。
        done
        # WHAT: 结束共享容器观察；HOW: 闭合真实目录条件；WHY: 可选共享容器不会阻塞明确的应用包处理。
    fi
    # WHAT: 识别需要提示的同名数据；HOW: 要求安全名称，且它不同于已核实短名或 Bundle ID；WHY: 已按精确规则收集的对象不能同时显示为保留。
    [[ -n "$APP_NAME" && "$APP_NAME" != "$PROFILE_NAME" && "$(lower_ascii "$APP_NAME")" != "$(lower_ascii "$BUNDLE_ID")" ]] || return 0
    # WHAT: 查找标准位置的名称线索；HOW: 在固定 Library 目录下拼接准确显示名；WHY: 未核实名字只供查看且不做目录全文匹配。
    for root in "$library/Application Support" "$library/Caches" "$library/Logs" "$SYSTEM_LIBRARY/Application Support" "$SYSTEM_LIBRARY/Logs"; do
        # WHAT: 构造可供核查的位置；HOW: 将应用显示名附到当前固定目录；WHY: 每个候选单独判断是否真的存在。
        path="$root/$APP_NAME"
        # WHAT: 展示实际存在的同名项目；HOW: 核对路径为可检查的物理对象后只输出提示；WHY: 同名不足以授权移动数据。
        [[ -e "$path" ]] && physical_target "$path" && printf '  [SKIPPED] %s（仅名称相同，归属待核实）\n' "$path"
        # WHAT: 完成固定目录核对；HOW: 闭合循环；WHY: 不向更深层或同前缀目录扩展。
    done
    # WHAT: 结束废纸篓保留说明；HOW: 闭合只读函数；WHY: 任何观察到的路径都未加入变更计划。
}

# WHAT: 记录对象身份与状态；HOW: 使用 macOS stat 读取设备号、inode、修改时间、状态变更时间和大小；WHY: 发现预览后替换或修改的项目。
file_fingerprint() { /usr/bin/stat -f '%d:%i:%m:%c:%z' "$1" 2>/dev/null; }

# WHAT: 生成可与网页旧协议逐字核对的清单；HOW: 用空字节串接两个身份字段与每个目标的路径及指纹；WHY: 保持路径边界且无需从终端文字推断。
web_snapshot() {
    # WHAT: 输出应用身份与路径；HOW: 写入 Bundle ID 和应用包路径两个字段；WHY: 可区分卸载本体和只清理残留。
    printf '%s\0%s\0' "$BUNDLE_ID" "$APP_PATH" || return 1
    # WHAT: 遍历已核实的目标；HOW: 用下标同时访问路径和对应指纹；WHY: 两个字段的顺序必须和预览完全一致。
    for ((i = 0; i < ${#TARGETS[@]}; i++)); do
        # WHAT: 输出目标和身份；HOW: 每项写入两个空字节分隔字段；WHY: CGI 已按此格式计数并复查。
        printf '%s\0%s\0' "${TARGETS[$i]}" "${FINGERPRINTS[$i]}" || return 1
        # WHAT: 完成单项目序列化；HOW: 关闭数组遍历；WHY: 空计划也保留前两个应用身份字段。
    done
    # WHAT: 结束网页快照生成；HOW: 闭合共用函数；WHY: 预览和执行按同一方式读写结构。
}

# WHAT: 收集本次变更的候选；HOW: 按已识别的应用身份调用共享规则；WHY: 展示范围之前不能修改文件。
collect_exact_targets
# WHAT: 合并用户和系统清单；HOW: 保序拼接两个数组作为本次固定动作列表；WHY: 网页仍先记录用户路径，再记录系统路径。
TARGETS=("${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}")
# WHAT: 准备目标身份的对应数组；HOW: 每个目标将追加一个指纹；WHY: 同一路径上的替代文件不能继承原授权。
FINGERPRINTS=()
# WHAT: 确定需要记录指纹的模式；HOW: 已请求网页清单或将执行变更时生成；WHY: 普通只读报告不依赖非必要的 stat 查询。
if [[ -n "$WEB_PLAN" || "$MODE" != dry-run ]]; then
    # WHAT: 固定当前列出的每个对象；HOW: 遍历精确清单并提取身份；WHY: 用户确认期间磁盘内容可能被替换。
    for target in "${TARGETS[@]}"; do
        # WHAT: 重新核对物理路径与读取指纹；HOW: 链接、不可读或已消失时立即报错；WHY: 无法建立身份时不能授权变更。
        if ! physical_target "$target" || ! fingerprint="$(file_fingerprint "$target")"; then die 1 "目标已发生变化，请重新预览：$target"; fi
        # WHAT: 保存读取到的身份；HOW: 按目标数组的同一顺序记录；WHY: 对应索引之后可逐项复核。
        FINGERPRINTS+=("$fingerprint")
        # WHAT: 完成所有需要绑定的目标；HOW: 闭合遍历循环；WHY: 无目标时不会尝试读取任何文件的指纹。
    done
    # WHAT: 结束快照准备；HOW: 闭合模式条件；WHY: 接下来只向用户显示已经识别的内容。
fi

# WHAT: 打印得到的应用身份；HOW: 优先使用应用实际显示名，再换用正式名称或 ID；WHY: 用户能辨别正在处理的软件。
printf '已识别：%s\n' "${APP_NAME:-${PROFILE_NAME:-$BUNDLE_ID}}"
# WHAT: 区分应用本体是否进入查找；HOW: 根据最终应用路径的非空状态检查；WHY: 仅残留和卸载已安装应用的范围不同。
if [[ -n "$APP_PATH" ]]; then
    # WHAT: 打印选定的准确应用路径；HOW: 用固定模板输出路径；WHY: 同名软件可能有多个安装位置。
    printf '应用路径：%s\n' "$APP_PATH"
# WHAT: 说明只处理已识别残留；HOW: 在没有应用路径时输出模式提示；WHY: 不会把缺失的应用本体算作已处理项目。
else
    # WHAT: 输出残留模式提醒；HOW: 明确标准应用目录未找到本体；WHY: 可解释计划为何只有数据文件。
    echo "未在标准应用目录找到应用本体，仅处理残留。"
    # WHAT: 结束地址模式说明；HOW: 关闭条件；WHY: 每个模式均显示真实 Bundle ID。
fi
# WHAT: 展示主标识；HOW: 用统一标签打印已验证的 Bundle ID；WHY: 便于确认设置与残留的实际归属。
printf 'Bundle ID：%s\n' "$BUNDLE_ID"
# WHAT: 判断是否有额外组件身份；HOW: 检查 ID 列表是否超过一个元素；WHY: 没有子应用时无需多余标题。
if [[ "${#BUNDLE_IDS[@]}" -gt 1 ]]; then
    # WHAT: 标注辅助组件信息；HOW: 先打印关联子 Bundle 标题；WHY: 用户可区分主程序和辅助组件的归属。
    echo "关联子 Bundle："
    # WHAT: 列出实际读取的子标识；HOW: 从数组下标一开始逐行打印；WHY: 主标识已经在上一段说明。
    printf '  %s\n' "${BUNDLE_IDS[@]:1}"
    # WHAT: 结束子标识报告；HOW: 闭合非空条件；WHY: 接下来显示实际变动计划。
fi
# WHAT: 指明操作及清理范围；HOW: 组合废纸篓动作与 Magpie 限定选项分派标题；WHY: 确认时可看清会如何处理哪些数据。
case "$DISPOSITION:$MAGPIE_SCOPE" in
    # WHAT: 说明废纸篓与仅缓存范围；HOW: 对此组合输出 Magpie 缓存的移动说明；WHY: 核对当前变更的仅是缓存。
    trash:--cache-only) echo "将以下 Magpie 缓存移到废纸篓：" ;;
    # WHAT: 说明废纸篓与整配置范围；HOW: 指明目录包括备份和资源库；WHY: 这是包含资源库的明确选项。
    trash:--purge-magpie-config) echo "将整个 Magpie 配置目录（含设置、备份和资源库）移到废纸篓：" ;;
    # WHAT: 说明一般废纸篓范围；HOW: 将可移动项标注为 NORMAL；WHY: 保留项使用不同标签供用户核对。
    trash:*) echo "将以下 NORMAL 项目移到废纸篓：" ;;
    # WHAT: 标明清单只含待永久清理的 Magpie 缓存；HOW: 在路径前写明范围；WHY: 恢复数据不会被当成本次目标。
    *:--cache-only) echo "将永久清理以下 Magpie 缓存：" ;;
    # WHAT: 标明整目录永久清理的影响；HOW: 明确列出设置、备份和资源库；WHY: 此模式单独授权删除资源库。
    *:--purge-magpie-config) echo "将永久删除整个 Magpie 配置目录（含设置、备份和资源库）：" ;;
    # WHAT: 说明默认永久清理包含持久数据；HOW: 提示设置、数据库与备份都可能入选；WHY: 确认后数据无法从废纸篓还原。
    *) echo "将永久清理以下明确关联项目（含应用专属设置、数据库和备份）：" ;;
        # WHAT: 结束清单标题选择；HOW: 闭合范围分支；WHY: 各模式复用同一组路径输出。
esac
# WHAT: 初始化行级可操作标记；HOW: 永久模式留空；WHY: 保留原有用户与系统分类输出。
normal_label=""
# WHAT: 为废纸篓候选添加明确标记；HOW: 仅在 trash 模式追加 NORMAL 标签；WHY: 可与旧入口的 SKIPPED 路径区分。
[[ "$DISPOSITION" != trash ]] || normal_label='[NORMAL] '
# WHAT: 展示用户路径列表；HOW: 有目标时用统一格式逐行打印；WHY: 用户可以核对每个即将处理的路径。
if [[ "${#USER_TARGETS[@]}" -gt 0 ]]; then
    # WHAT: 输出用户目标；HOW: 标签拼在固定格式中并将路径作为独立参数；WHY: 路径内容不会被解释为 printf 格式。
    printf "  %s[用户] %s\n" "$normal_label" "${USER_TARGETS[0]}"
    # WHAT: 对其余用户路径使用同一标签；HOW: 逐项遍历从第二项起的数组切片；WHY: 每条路径都应对应独立一行。
    for target in "${USER_TARGETS[@]:1}"; do printf '  %s[用户] %s\n' "$normal_label" "$target"; done
# WHAT: 说明用户目标为空；HOW: 进入空数组分支；WHY: 清单应明确展示各范围是否有改动。
else
    # WHAT: 输出用户清单无项目；HOW: 使用固定文本；WHY: 无需传空路径给格式化命令。
    echo "  [用户]（无）"
    # WHAT: 结束用户范围输出；HOW: 闭合非空判断；WHY: 系统范围随后独立打印。
fi
# WHAT: 展示系统范围目标；HOW: 判断系统路径数组是否非空；WHY: 需要清楚告知额外权限边界。
if [[ "${#SYSTEM_TARGETS[@]}" -gt 0 ]]; then
    # WHAT: 输出已知系统路径；HOW: 用循环逐项打印相同标签和路径；WHY: 每个系统目标都需确认。
    for target in "${SYSTEM_TARGETS[@]}"; do printf '  %s[系统] %s\n' "$normal_label" "$target"; done
# WHAT: 说明系统目标为空；HOW: 在没有该类项目时显示占位；WHY: 清单可快速确认执行是否触及系统路径。
else
    # WHAT: 输出系统清单无项目；HOW: 使用固定文本；WHY: 不将空路径误当成项目。
    echo "  [系统]（无）"
    # WHAT: 结束系统范围输出；HOW: 闭合条件；WHY: 接着汇报刻意不处理的路径。
fi
# WHAT: 报告未能核实的路径；HOW: 查看跳过列表是否非空；WHY: 不应静默略过链接、挂载点或权限问题。
if [[ "${#SKIPPED_TARGETS[@]}" -gt 0 ]]; then
    # WHAT: 提供跳过项目的说明；HOW: 列举典型的安全检查失败原因；WHY: 需要人工核对实际路径边界。
    echo "以下路径无法安全检查或删除（如符号链接、挂载点或权限不足）："
    # WHAT: 标注被拒绝的实际项目；HOW: 每个路径附加旧报告的跳过标签；WHY: 未进入操作清单的目标仍可供核实。
    printf '  [跳过] %s\n' "${SKIPPED_TARGETS[@]}"
    # WHAT: 结束异常路径报告；HOW: 闭合非空判断；WHY: 刻意保留的资源应有独立说明。
fi
# WHAT: 显示此任务特意保留的资源；HOW: 检查保留清单非空；WHY: 可区分应用依赖和未处理的权限错误。
if [[ "${#PRESERVED_TARGETS[@]}" -gt 0 ]]; then
    # WHAT: 打印保留的 Magpie 资源库；HOW: 为每个路径添加保留标签；WHY: 用户可明确看到其他 Agent 继续引用的数据。
    printf '  [保留] %s（Magpie 资源库，可能仍被其他 Agent 使用）\n' "${PRESERVED_TARGETS[@]}"
    # WHAT: 结束保留路径输出；HOW: 闭合条件；WHY: 其他应用不输出无关的保留项。
fi
# WHAT: 展示可能共享或仅名称相关的废纸篓路径；HOW: 调用只读的专门报告函数；WHY: 从旧入口执行时可查清保留原因。
show_trash_preserved_targets
# WHAT: 展示同名隐藏目录线索；HOW: 调用原有的只读报告函数；WHY: 部分应用使用自定义数据路径但名称不足以证明归属。
show_unverified_home_targets
# WHAT: 在默认清理 Magpie 时提示接入关系；HOW: 匹配正式 ID 且没有限定范围；WHY: 清理设置和备份前需确保外部 Agent 可恢复。
if [[ "$PROFILE_ID" == com.yetone.magpie && -z "$MAGPIE_SCOPE" ]]; then
    # WHAT: 提醒先还原 Agent 的配置；HOW: 指向 Magpie 官方的断开流程；WHY: 移动或删除本地文件不会撤回它写入其他工具的设置。
    echo "Magpie：如已接入其他 Agent，请先按官方流程断开并恢复其配置，再清理数据。"
    # WHAT: 结束 Magpie 提示；HOW: 闭合条件；WHY: 不影响其他应用的卸载输出。
fi

# WHAT: 绑定网页的预览和执行；HOW: 按模式写入或逐字核对完全一致的快照；WHY: 网页确认仅涵盖其预览中的具体路径和文件。
if [[ -n "$WEB_PLAN" ]]; then
    # WHAT: 拒绝通过网页操作 Apple 系统应用；HOW: 比较实际身份的系统命名空间；WHY: 显式应用路径也不能放宽网页的权限范围。
    case "$(lower_ascii "$BUNDLE_ID")" in com.apple | com.apple.*) die 1 "网页不支持清理 Apple 系统应用。" ;; esac
    # WHAT: 按运行模式处理清单；HOW: 预览创建文件，执行只读比对；WHY: 执行阶段不能覆盖已确认的计划。
    if [[ "$MODE" == dry-run ]]; then
        # WHAT: 保存新快照；HOW: 在子 Shell 设置私有权限及禁止覆盖并重定向；WHY: 避免覆盖已有文件或公开清理路径。
        (

            # WHAT: 保护快照文件；HOW: 将权限掩码设为 077；WHY: 清单只供当前账户读取。
            umask 077

            # WHAT: 阻止重写已有清单；HOW: 开启 Bash 的 noclobber；WHY: 预览不能覆盖历史授权记录。
            set -C

            # WHAT: 写入实际清单；HOW: 将序列化结果重定向到指定位置；WHY: 执行时可以严格比对路径和指纹。
            web_snapshot >"$WEB_PLAN"

            # WHAT: 完成预览快照；HOW: 用子进程状态判断是否成功；WHY: 写入失败必须终止本次任务。
        ) || die 1 "无法创建网页清单。"
    # WHAT: 切换到执行校验；HOW: 进入非预览分支；WHY: 任何已有网页计划都要对比当前对象。
    else
        # WHAT: 要求可作为快照比较的普通文件；HOW: 拒绝链接及非文件路径；WHY: 不会从设备或管道读取所谓授权计划。
        [[ -f "$WEB_PLAN" && ! -L "$WEB_PLAN" ]] || die 1 "卸载清单无效，请重新预览。"
        # WHAT: 逐字节核对完整清单；HOW: 用 cmp 比较当前序列化结果和原始快照；WHY: 停止进程或删除之前必须拒绝变化的范围。
        web_snapshot | /usr/bin/cmp -s "$WEB_PLAN" - || die 1 "卸载清单已变化，请重新预览。"
        # WHAT: 结束网页预览与执行分支；HOW: 关闭条件；WHY: 校验完范围后继续执行确认门槛。
    fi
    # WHAT: 结束网页清单处理；HOW: 关闭外层条件；WHY: 普通命令行入口无需网页文件。
fi

# WHAT: 在只读模式下结束；HOW: 判断 --dry-run 后提前返回；WHY: 不创建废纸篓、停止进程或清理路径。
if [[ "$MODE" == dry-run ]]; then
    # WHAT: 标注结束时文件状态；HOW: 输出只读完成提示；WHY: 用户可区分预览与实际清理。
    echo "预览完成，未做修改。"
    # WHAT: 正常结束预览；HOW: 返回状态零；WHY: 上层可安全读取该模式的报告。
    exit 0
    # WHAT: 结束预览分支；HOW: 闭合条件；WHY: 仅执行模式继续以下流程。
fi
# WHAT: 检查计划中有无可操作对象；HOW: 读取已合并目标数组长度；WHY: 空计划无需读取确认为何或触及文件。
if [[ "${#TARGETS[@]}" -eq 0 ]]; then
    # WHAT: 区分空计划和检查失败；HOW: 若出现无法检查路径则返回明确错误；WHY: 没有可删项不等于没有残留。
    [[ "${#SKIPPED_TARGETS[@]}" -eq 0 ]] || die 1 "仍有残留未清理，请核实以上跳过的路径。"
    # WHAT: 报告无可清理对象；HOW: 打印范围内没有可用项目的结果；WHY: 同一应用重复运行时可确认没有额外改动。
    echo "在检查范围内没有可清理的项目，未做修改。"
    # WHAT: 正常结束空计划；HOW: 退出状态零；WHY: 无需权限或用户确认。
    exit 0
    # WHAT: 结束空计划检查；HOW: 闭合条件；WHY: 下面的确认一定对应具体路径。
fi

# WHAT: 确认废纸篓操作；HOW: 按旧入口方式读取一行并识别肯定答复；WHY: 展示清单本身不表示用户同意移动。
if [[ "$DISPOSITION" == trash ]]; then
    # WHAT: 请求确认移动 NORMAL 路径；HOW: 输出 y/N 提示但不自动加入回车；WHY: 默认留空或其他答复时取消。
    printf '%s' '将 NORMAL 项目移至废纸篓？[y/N] '
    # WHAT: 读取用户的确认行；HOW: 保留字面内容并把读取失败归空；WHY: 输入关闭或缺失时不能擅自继续。
    IFS= read -r answer || answer=""
    # WHAT: 识别明确的肯定答复；HOW: 去首尾空格、忽略 ASCII 大小写并只接受 y 或 yes；WHY: 其他文本和空输入不会触发文件移动。
    case "$(lower_ascii "$(trim "$answer")")" in y | yes) ;; *)

        # WHAT: 提示取消移动；HOW: 打印取消原因；WHY: 用户可确认文件仍在原处。
        echo "已取消，未移动任何文件。"

        # WHAT: 结束未授权操作；HOW: 返回成功状态；WHY: 主动取消属于正常结束。
        exit 0

        # WHAT: 结束拒绝分支；HOW: 关闭默认选项；WHY: 只有肯定答复继续处理。
        ;;

    # WHAT: 完成回答分类；HOW: 关闭 case；WHY: 永久清理仍需独立确认。
    esac
# WHAT: 确认终端永久清理；HOW: 只有 --yes 或服务已传递同一份确认清单时可跳过终端输入；WHY: 单独创建快照或直接调用脚本都不能自动授权。
elif [[ "$ASSUME_YES" -eq 0 && (-z "$WEB_PLAN" || "${HG_WEB_PLAN:-}" != "$WEB_PLAN") ]]; then
    # WHAT: 限定需要手工确认的入口；HOW: 标准输入须为终端，后台调用显式传入 --yes；WHY: 未确认的永久卸载不应默默继续。
    [[ -t 0 ]] || die 2 "永久清理需要明确确认，请在终端输入 DELETE 或在预览后使用 --yes。"
    # WHAT: 读取永久清理确认词；HOW: 显示提示并按原样读取输入行；WHY: 退出终端或空输入均不等于授权。
    IFS= read -r -p '输入 DELETE 永久清理上述项目：' answer || answer=""
    # WHAT: 检查永久删除许可；HOW: 精确比较完整大写词 DELETE；WHY: 不能误把普通输入当成删除确认。
    [[ "$answer" == DELETE ]] || die 1 "已取消，未删除。"
    # WHAT: 结束实际操作确认；HOW: 闭合两种清理方式的分支；WHY: 以下才允许创建废纸篓、停止进程或删除。
fi

# WHAT: 定位废纸篓；HOW: 取已核实用户主目录的 .Trash；WHY: 夹具和真实运行分别使用自己的明确目录。
TRASH_DIR="$ORIGINAL_HOME/.Trash"
# WHAT: 定位同一废纸篓的操作锁；HOW: 使用固定名称的独立目录；WHY: 并行的本脚本不能同时占用相同的备选名。
TRASH_LOCK="$TRASH_DIR/.macos-app-uninstaller.lock"
# WHAT: 释放当前脚本持有的废纸篓锁；HOW: 重新验证路径且仅尝试移除空锁目录；WHY: 退出清理不会误删其他废纸篓项目。
release_trash_lock() { physical_target "$TRASH_LOCK" && /bin/rmdir -- "$TRASH_LOCK"; }

# WHAT: 在权限允许的范围内准备清理；HOW: 废纸篓模式准备目录和锁，永久模式检查写权限；WHY: 敏感行为已经过明确授权。
if [[ "$DISPOSITION" == trash ]]; then
    # WHAT: 核对废纸篓路径真实；HOW: 用同一物理路径检查拒绝现有符号链接；WHY: 移走的文件只能保存到已核实的用户废纸篓。
    physical_target "$TRASH_DIR" || die 1 "废纸篓路径不安全：$TRASH_DIR"
    # WHAT: 创建当前用户可访问的废纸篓目录；HOW: 用 mkdir -p 和私有权限掩码，再核对它是物理目录；WHY: 文件必须可恢复并保持原有隐私边界。
    if ! (

        # WHAT: 限制废纸篓权限；HOW: 在子进程设置掩码 077；WHY: 新建目录仅允许当前用户访问。
        umask 077

        # WHAT: 建立目标目录；HOW: 对已核实的废纸篓调用 mkdir；WHY: 首次使用时该目录可能不存在。
        /bin/mkdir -p -- "$TRASH_DIR"

        # WHAT: 检查创建结果；HOW: 检查目录类型与物理路径；WHY: 防止写入链接或异常目录。
    ) || [[ ! -d "$TRASH_DIR" ]] || ! physical_target "$TRASH_DIR"; then die 1 "无法访问废纸篓：$TRASH_DIR"; fi
    # WHAT: 抢占本脚本使用的废纸篓锁；HOW: 以原子的 mkdir 新建空目录；WHY: 锁已存在时应停止，避免两个进程抢同一个目标名。
    (

        # WHAT: 限制锁目录权限；HOW: 在子进程设置权限掩码；WHY: 只有当前用户可操作临时锁。
        umask 077

        # WHAT: 尝试创建互斥目录；HOW: 使用不带递归参数的 mkdir；WHY: 已存在的锁会让第二次调用失败。
        /bin/mkdir -- "$TRASH_LOCK"

        # WHAT: 验证独占状态；HOW: 检查子进程退出状态；WHY: 未取得锁不能选择重名路径。
    ) || die 1 "废纸篓正在使用或无法加锁：$TRASH_LOCK"
    # WHAT: 安排正常或错误退出时释放锁；HOW: 为 EXIT 设置固定清理函数；WHY: 失败时也不能阻塞下次调用。
    trap release_trash_lock EXIT
    # WHAT: 将中断和终止信号转换成正常退出流程；HOW: 为 INT 和 TERM 设置相应退出码；WHY: Ctrl+C 等退出也触发锁清理。
    trap 'exit 130' INT
    # WHAT: 处理请求终止；HOW: 以状态 143 退出并触发 EXIT 清理；WHY: 终止脚本不能把锁留给下一次执行。
    trap 'exit 143' TERM
# WHAT: 检查永久卸载的系统写入条件；HOW: 遍历所有已确认项目的父目录；WHY: 默认完整卸载应在可预测的权限阻塞前停止。
else
    # WHAT: 逐项检查可写性；HOW: 遍历已冻结的用户及系统目标数组；WHY: 显式应用路径也可能处在需要管理员权限的位置。
    for target in "${TARGETS[@]}"; do
        # WHAT: 拒绝不能写入的上级目录；HOW: 检查父目录权限并给出 Finder 或系统设置的处理方式；WHY: 需授权的操作交由 macOS 原生界面完成。
        [[ -w "${target%/*}" ]] || die 1 "需要管理员权限：$target。请在 Finder 或系统设置中使用 macOS 原生授权处理。"
        # WHAT: 完成当前清理权限核对；HOW: 关闭目标循环；WHY: 不满足权限时，在停止进程或删除任何目标前退出。
    done
    # WHAT: 结束动作准备；HOW: 闭合操作方式分支；WHY: 只有已确认且可准备的动作到达下面。
fi

# WHAT: 停止常规永久卸载涉及的进程和启动项；HOW: 仅在真实系统、默认完整清理且已确认时运行；WHY: 测试、废纸篓和仅清数据模式避免改动运行中的服务。
if [[ "$DISPOSITION" == permanent && -z "$SYSTEM_ROOT" && -z "$MAGPIE_SCOPE" ]]; then
    # WHAT: 告知用户将处理运行中的组件；HOW: 在调用 launchctl 或发送信号前打印提示；WHY: 实际退出应用的动作应可见。
    echo "正在停止相关进程和启动项…"
    # WHAT: 核对可以停止的计划项；HOW: 按清单下标同时访问路径与指纹；WHY: 不能停止预览后替换的组件。
    for ((i = 0; i < ${#TARGETS[@]}; i++)); do
        # WHAT: 提取实际启动项或应用路径；HOW: 使用当前下标读取计划数组；WHY: 后续只匹配确认过的目录。
        target="${TARGETS[$i]}"
        # WHAT: 复核启动项或应用身份；HOW: 比较指纹并确认仍是物理路径；WHY: 文件身份变更时不能发出进程控制请求。
        physical_target "$target" && [[ "$(file_fingerprint "$target")" == "${FINGERPRINTS[$i]}" ]] || continue
        # WHAT: 按目标路径决定停止方式；HOW: 区分系统守护、GUI 服务和本体包；WHY: 对应的进程控制接口和域不同。
        case "$target" in
            # WHAT: 卸载系统 LaunchDaemon；HOW: 用 launchctl bootout 操作系统域内的精确 plist；WHY: 已经停止或未经加载的服务不阻塞旧清理行为。
            /Library/LaunchDaemons/*.plist) /bin/launchctl bootout system "$target" 2>/dev/null || true ;;
            # WHAT: 识别系统或用户的 LaunchAgent；HOW: 匹配标准路径下的 plist；WHY: 这类服务属于当前 GUI 用户域。
            /Library/LaunchAgents/*.plist | "$ORIGINAL_HOME"/Library/LaunchAgents/*.plist)
                # WHAT: 卸载已安装的 GUI 启动项；HOW: 将真实用户 UID 拼成 gui 域并传入完整 plist；WHY: 不调用名称相似的其他服务。
                /bin/launchctl bootout "gui/$TARGET_UID" "$target" 2>/dev/null || true

                # WHAT: 结束用户启动项分支；HOW: 闭合 case 分支；WHY: 其他目标不能进入该启动域。
                ;;
            # WHAT: 处理计划中的实际应用；HOW: 只对完全等于选定 app 路径的对象枚举进程；WHY: 未选应用和已卸载残留不需要发送进程信号。
            "$APP_PATH")
                # WHAT: 读取 PID 与完整命令名；HOW: 让 read 的第二个变量保存余下完整路径；WHY: 应用路径中的空格不会被另行拆分。
                while read -r pid executable; do
                    # WHAT: 仅请求该应用包内的进程退出；HOW: 比较真实 Contents 前缀并发送 TERM；WHY: 同名的其他路径不会收到信号。
                    case "$executable" in "$APP_PATH"/Contents/*) kill -TERM "$pid" 2>/dev/null || true ;; esac
                    # WHAT: 将本机进程列表送入循环；HOW: 用 ps 输出 PID 和可执行文件且不截断；WHY: 避免误比较不完整的路径。
                done < <(/bin/ps -axww -o pid=,comm=)
                # WHAT: 结束处理所选应用进程；HOW: 关闭当前 case 分支；WHY: 其他清单对象无需扫描正在运行的进程。
                ;;
                # WHAT: 结束组件的停止方式匹配；HOW: 闭合 case；WHY: 普通数据项目不会触发任何进程控制操作。
        esac
        # WHAT: 结束已确认启动项和进程核对；HOW: 闭合目标循环；WHY: 接下来对清单中的对象实际处理。
    done
    # WHAT: 结束可停止组件的运行模式；HOW: 闭合环境与范围判断；WHY: 测试夹具和非永久模式无此副作用。
fi

# WHAT: 把一个已验证对象移到废纸篓；HOW: 在同一设备内选无重名路径并调用 macOS mv；WHY: 保持可恢复且不会降级为跨卷复制加删除。
move_to_trash() {
    # WHAT: 保存源文件和其在废纸篓中的名称；HOW: 以局部变量存放安全叶名和候选路径；WHY: 名称冲突只能改变目的地名称。
    local leaf="$1" name="${1##*/}" destination counter=1
    # WHAT: 复核目的地仍安全且在同设备；HOW: 核对物理废纸篓目录和设备号；WHY: 不能通过链接写入其他位置或跨卷删除来源。
    [[ -d "$TRASH_DIR" ]] && physical_target "$TRASH_DIR" && same_device "$leaf" "$TRASH_DIR" || return 1
    # WHAT: 初次尝试使用原始名称；HOW: 将叶名直接接到废纸篓目录；WHY: 没有冲突时可按文件原名找到。
    destination="$TRASH_DIR/$name"
    # WHAT: 避让所有已存在的同名项目；HOW: 同时检查文件与悬空链接；WHY: 断开的链接也占用了目的地名称。
    while [[ -e "$destination" || -L "$destination" ]]; do
        # WHAT: 选择下一个备用路径；HOW: 在原名后追加点和数字；WHY: 延续旧入口处理重名的习惯。
        destination="$TRASH_DIR/$name.$counter"
        # WHAT: 推进冲突计数；HOW: 在算术展开中加一；WHY: 多个同名已存在时固定检查下一个名称。
        counter=$((counter + 1))
        # WHAT: 结束当前名称测试；HOW: 闭合 while；WHY: 找到没有既有文件或链接的目的地后再移动。
    done
    # WHAT: 执行并验证文件移动；HOW: 用不覆盖、不跟随目的链接的 mv，再核对源消失和目标出现；WHY: mv 跳过重名时可能仍返回成功。
    /bin/mv -hn -- "$leaf" "$destination" && [[ ! -e "$leaf" && ! -L "$leaf" && -e "$destination" ]]
    # WHAT: 结束移动函数；HOW: 使用最后一条检查的退出状态；WHY: 失败后主流程可显示原始路径及原生授权提醒。
}

# WHAT: 对单个目标执行已确认的动作；HOW: 在独立子 Shell 中进入其物理父目录并复核身份；WHY: 不在修改时重新沿可变上级路径遍历。
remove_target() (
    # WHAT: 分离父目录、相对叶名及预览身份；HOW: 给叶名添加 ./ 并保存确认时的指纹；WHY: 文件名即使以短横线起首也只作为路径。
    local parent="${1%/*}" leaf="./${1##*/}" expected="$2" current
    # WHAT: 为顶层路径补齐根目录；HOW: 空父路径用斜杠代替；WHY: cd 必须获得实际父目录。
    parent="${parent:-/}"
    # WHAT: 固定已核对的父目录；HOW: cd -P 后比较 pwd，确认叶项不是符号链接；WHY: 从已核实的当前目录执行可以减少上级替换风险。
    CDPATH='' cd -P -- "$parent" && [[ "$(pwd -P)" == "$parent" && ! -L "$leaf" ]] || return 1
    # WHAT: 复核 Magpie 配置父目录的挂载边界；HOW: 删除配置子项前比较当前目录和上一级的设备号；WHY: 不能删除扫描后挂载进配置根的文件。
    [[ "$parent" != "$MAGPIE_CONFIG_ROOT" ]] || same_device . .. || return 1
    # WHAT: 复核目录目标的设备号；HOW: 用当前父目录作为参照；WHY: 不把挂载目录当作普通残留。
    [[ ! -d "$leaf" ]] || same_device . "$leaf" || return 1
    # WHAT: 读取当前文件身份；HOW: 从已固定的父目录用 stat 检查相对叶名；WHY: 丢失或者被替换时不能执行计划操作。
    current="$(file_fingerprint "$leaf")" || return 1
    # WHAT: 复核 Magpie 配置根仍是目录；HOW: 对配置根额外检查目录类型；WHY: 不删除扫描之后替换同一路径的普通文件。
    [[ "$1" != "$MAGPIE_CONFIG_ROOT" || -d "$leaf" ]] || return 1
    # WHAT: 默认仅清理 Magpie 的空配置根；HOW: 用非递归 rmdir 处理默认永久模式的特殊项；WHY: 清完子文件之后也应保留新建的数据。
    if [[ "$1" == "$MAGPIE_CONFIG_ROOT" && "$MAGPIE_SCOPE" != --purge-magpie-config ]]; then
        # WHAT: 在目录内容自然变化的情况下复核目录身份；HOW: 去掉指纹末尾三项并比较设备号与 inode；WHY: 清理已授权子项会改动父目录时间和大小。
        [[ "${current%:*:*:*}" == "${expected%:*:*:*}" ]] || return 1
        # WHAT: 仅在配置根为空时移除；HOW: 从验证过的父目录调用 rmdir；WHY: 非空目录由系统保留且能在复查中报告。
        /bin/rmdir -- "$leaf"
        # WHAT: 把空目录删除结果交给调用者；HOW: 返回紧邻命令的退出状态；WHY: 失败时不能退回到递归删除。
        return
        # WHAT: 结束配置根特例；HOW: 闭合条件；WHY: 其他项目按明确动作移动或删除。
    fi
    # WHAT: 比对单项目的实际身份和状态；HOW: 比较完整指纹；WHY: 同名替代或修改后的文件需要重新预览。
    [[ "$current" == "$expected" ]] || return 1
    # WHAT: 选择废纸篓或永久动作；HOW: 根据明确指定的处理方式分支；WHY: 废纸篓模式始终保留可恢复对象。
    if [[ "$DISPOSITION" == trash ]]; then
        # WHAT: 移动已核实的精确文件；HOW: 将相对叶名交给废纸篓函数；WHY: 不需要再次按应用名称搜索。
        move_to_trash "$leaf"
    # WHAT: 永久删除经过确认的项目；HOW: 只在永久动作分支调用 rm；WHY: 旧卸载模式需要清理应用与专属数据。
    else
        # WHAT: 执行不跨设备的递归删除；HOW: 用 -rfx 处理已确认叶名并检查实际源路径消失；WHY: 不跟随目录链接且不会误报已删除。
        /bin/rm -rfx -- "$leaf" && [[ ! -e "$leaf" && ! -L "$leaf" ]]
        # WHAT: 结束已确认项目的变更分支；HOW: 闭合废纸篓和永久删除条件；WHY: 返回值用于报告成功或失败。
    fi
    # WHAT: 结束固定父目录的工作区；HOW: 关闭函数子 Shell；WHY: 上层当前目录保持不变。
)

# WHAT: 初始化变更成功数；HOW: 从零开始统计已处理对象；WHY: 报告不能把只预览或跳过的项目算入。
removed=0
# WHAT: 初始化变更失败数；HOW: 从零开始记录操作或身份验证失败；WHY: 部分执行失败应有非零退出状态。
failed=0
# WHAT: 遍历同一份确认目标；HOW: 使用连续下标配对路径和指纹；WHY: 删除范围不能在逐项执行中扩大。
for ((i = 0; i < ${#TARGETS[@]}; i++)); do
    # WHAT: 读取当前目标路径；HOW: 使用当前索引访问合并清单；WHY: 用户与系统项都按预览顺序执行。
    target="${TARGETS[$i]}"
    # WHAT: 定位仍在原处的项目；HOW: 检查存在或者是悬空链接；WHY: 已经移除的对象不会重新生成路径并删除邻居。
    [[ -e "$target" || -L "$target" ]] || continue
    # WHAT: 执行确认的单项目；HOW: 把绝对路径和原始指纹交给固定父目录的执行函数；WHY: 不在执行时放宽链接、设备或权限检查。
    if remove_target "$target" "${FINGERPRINTS[$i]}"; then
        # WHAT: 按实际动作报告成功；HOW: 对废纸篓展示已移入，对永久模式展示已删除；WHY: 用户可观察同一个脚本的实际副作用。
        case "$DISPOSITION" in trash) printf '已移至废纸篓：%s\n' "$target" ;; *) printf '已删除：%s\n' "$target" ;; esac
        # WHAT: 计入确认成功的目标；HOW: 在状态为零时加一；WHY: 统计只反映实际移动或永久删除。
        removed=$((removed + 1))
    # WHAT: 继续处理其他目标并保留失败信息；HOW: 在单项失败时走错误分支；WHY: 权限、链接变化或竞争可能只影响部分独立路径。
    else
        # WHAT: 说明实际路径处理失败；HOW: 将路径及可能原因写入标准错误；WHY: 无法处理的目标可在 Finder 核对或使用原生授权。
        printf '处理失败：%s（请核对路径变化、设备或权限；如需授权请使用 Finder 或系统设置。）\n' "$target" >&2
        # WHAT: 累计失败；HOW: 计数加一且继续循环；WHY: 结束时保留部分失败信息。
        failed=$((failed + 1))
        # WHAT: 结束当前目标结果分支；HOW: 闭合条件；WHY: 余下已确认项目仍可独立处理。
    fi
    # WHAT: 完成整份确认目标的执行；HOW: 闭合按下标遍历；WHY: 接下来只进行复查和汇总。
done

# WHAT: 输出执行汇总；HOW: 按动作选择对应文字并报告成功和失败数；WHY: 废纸篓中的文件可以从 Finder 手动移回原路径。
case "$DISPOSITION" in trash) printf '完成：移至废纸篓 %s 项，失败 %s 项。\n' "$removed" "$failed" ;; *) printf '完成：删除 %s 项，失败 %s 项。\n' "$removed" "$failed" ;; esac
# WHAT: 执行后复查已核实目录；HOW: 重新按同一身份与范围收集；WHY: 可发现未移除或被运行中应用重新生成的目标。
collect_exact_targets
# WHAT: 判断是否还有异常残留；HOW: 检查两种范围及无法访问路径数组；WHY: 不能将权限不足、替换和重新生成误报为清理完毕。
if [[ "${#USER_TARGETS[@]}" -gt 0 || "${#SYSTEM_TARGETS[@]}" -gt 0 || "${#SKIPPED_TARGETS[@]}" -gt 0 ]]; then
    # WHAT: 解释复查发现残留的含义；HOW: 在错误输出上标记可能的保留原因；WHY: 上层应将这次清理视为未完全完成。
    echo "复查：仍有残留（未移除、已重新生成或因路径不安全而跳过）：" >&2
    # WHAT: 输出未处理的实际路径；HOW: 按原数组顺序逐行打印；WHY: 用户可核对哪些目录或文件还在。
    printf '  %s\n' "${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}" "${SKIPPED_TARGETS[@]}" >&2
    # WHAT: 报告未能完全清理；HOW: 以非零状态结束；WHY: 调用程序不能把残留报告标成成功。
    exit 1
    # WHAT: 结束残留状态处理；HOW: 闭合复查条件；WHY: 只有范围内没有已识别问题才走成功提示。
fi
# WHAT: 展示复查范围内没有已识别残留；HOW: 明确提示检查范围；WHY: 不能据此推断全盘所有自定义数据的状态。
echo "复查：在检查范围内未发现已识别的残留。"
# WHAT: 返回总体操作状态；HOW: 仅当失败计数为零时返回成功；WHY: 即使复查期间路径消失，也要反馈当时观察到的操作失败。
[[ "$failed" -eq 0 ]]
