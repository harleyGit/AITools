#!/usr/bin/env bash
# WHAT: 声明本库的 Bash 方言；HOW: 使用可移植 Shebang；WHY: 对库本身应用相同的脚本和语法规则。

# WHAT: 解析统一 CLI；HOW: 用显式选项分支记录目标、事件和输出方式；WHY: 参数仅作数据而非指令执行。
dg_args() {
    # WHAT: 初始化公共运行状态；HOW: 将模式、格式、事件、错误及结果置为约定初值；WHY: 各单项入口可共用同一报告器。
    dg_mode=all dg_format=text dg_target='' dg_strict=0 dg_events='' dg_exit=0 dg_checks='' dg_issues='' dg_order='[]' dg_version='' dg_skill=''
    # WHAT: 接收包装器指定的单项模式；HOW: 只在首个参数是内部选择项时取第二参数；WHY: 防止把它当普通用户选项处理。
    if [[ "${1:-}" == --check ]]; then
        # WHAT: 保存单项模式；HOW: 缺值时用空串；WHY: 让统一的白名单报参数错误。
        dg_mode=${2:-}
        # WHAT: 消费包装器参数；HOW: 移除前两个位置参数或报告错误；WHY: 留下的参数可按公共协议解析。
        shift 2 || dg_usage_error
    # WHAT: 结束包装器识别；HOW: 闭合条件；WHY: 直接调用时维持 all 模式。
    fi
    # WHAT: 白名单校验模式；HOW: 匹配实现支持的五项或 all；WHY: 不把外部输入用作函数名。
    case "$dg_mode" in
        # WHAT: 接受已注册模式；HOW: 仅匹配固定字符串；WHY: 后续分派的分支范围明确。
        all | structure | contract | dependencies | shell | comments) ;;
        # WHAT: 拒绝未知模式；HOW: 使用兜底分支调用用法报告；WHY: 无法可靠确定校验范围。
        *) dg_usage_error ;;
            # WHAT: 结束模式筛选；HOW: 闭合 case；WHY: 其余参数只在受支持的模式中解释。
    esac
    # WHAT: 顺序处理选项；HOW: 在位置参数未耗尽时逐个读取；WHY: 保留多次事件选择与路径空格。
    while (($#)); do
        # WHAT: 按选项名区分行为；HOW: 用 case 列出已支持的参数；WHY: 不执行未知选项。
        case "$1" in
            # WHAT: 处理目标、输出格式或任务事件；HOW: 将需要参数的选项合并；WHY: 共用缺值判断。
            --target | --format | --event)
                # WHAT: 拒绝缺少选项值；HOW: 校验第二参数非空且不像选项；WHY: 避免默默吞掉下一开关。
                [[ -n "${2:-}" && "$2" != --* ]] || dg_usage_error
                # WHAT: 写入对应选项；HOW: 按已知名称区分三种值；WHY: 无需反射式变量赋值。
                case "$1" in
                    # WHAT: 保存目标参数；HOW: 直接保留原字符串；WHY: 之后再以物理路径解析。
                    --target) dg_target=$2 ;;
                    # WHAT: 保存输出格式；HOW: 记录原值待统一白名单检查；WHY: 参数顺序不影响结果。
                    --format) dg_format=$2 ;;
                    # WHAT: 记录任务事件；HOW: 只接受小写事件标识并按行累加；WHY: 解析器可一次接收多个事件。
                    --event)
                        # WHAT: 核对事件形状；HOW: 匹配字母、数字和下划线；WHY: 保证事件中不含换行或分隔符。
                        [[ "$dg_mode" == all || "$dg_mode" == dependencies ]] && [[ "$2" =~ ^[a-z][a-z0-9_]*$ ]] || dg_usage_error
                        # WHAT: 附加事件名；HOW: 将标识与换行加入事件列表；WHY: 支持重复传入不同事件。
                        dg_events+="$2"$'\n'
                        # WHAT: 结束事件设值分支；HOW: 用 case 终止符返回外层解析；WHY: 避免落入其他设值。
                        ;;
                        # WHAT: 完成带值选项分发；HOW: 闭合内层 case；WHY: 每个此类选项统一消费两个参数。
                esac
                # WHAT: 消费开关和值；HOW: 移动两项再进入下一轮；WHY: 含空格的目标不会被再次拆词。
                shift 2
                # WHAT: 结束带值分支；HOW: 用分支终止符结束；WHY: 防止继续匹配无值开关。
                ;;
            # WHAT: 打开交付级检查；HOW: 将严格标志置一并消费开关；WHY: 缺少静态工具时必须阻塞。
            --strict)
                # shellcheck disable=SC2034
                # WHAT: 保存严格检查意图；HOW: 用数值标志记录；WHY: 后续只有静态工具缺失需要区分模式。
                dg_strict=1
                # WHAT: 移除已识别开关；HOW: 只移动一项；WHY: 后续参数仍按原顺序读取。
                shift
                # WHAT: 结束严格分支；HOW: 终止当前 case 项；WHY: 不把开关交给其他分支。
                ;;
            # WHAT: 显示 CLI 用法；HOW: 输出后零退出；WHY: 查询帮助不必定位目标或依赖。
            --help)
                # WHAT: 输出简短参数约定；HOW: 用固定格式打印；WHY: 不需要任何外部工具。
                printf '%s\n' '用法：validate-*.sh --target <目录或支持的脚本> [--format text|json] [--strict] [--event <事件>]'
                # WHAT: 正常结束帮助查询；HOW: 返回零；WHY: 用户未请求运行任何检查。
                exit 0
                # WHAT: 声明帮助分支的边界；HOW: 关闭 case 项；WHY: 保持选项处理结构完整。
                ;;
            # WHAT: 拒绝未知参数；HOW: 用兜底分支报用法错误；WHY: 指定了但未识别的约束不能静默跳过。
            *) dg_usage_error ;;
                # WHAT: 收束本轮选项选择；HOW: 闭合 case；WHY: 下轮只处理剩余参数。
        esac
        # WHAT: 完成参数消费；HOW: 闭合 while；WHY: 在初始化前核对最终参数组合。
    done
    # WHAT: 验证目标和输出格式；HOW: 拒绝空目标与未知格式；WHY: 调用者必须得到可预测的输出协议。
    [[ -n "$dg_target" && ("$dg_format" == text || "$dg_format" == json) ]] || dg_usage_error
    # WHAT: 完成参数解析；HOW: 关闭函数；WHY: 后续初始化不再解释 API 参数。
}

# WHAT: 终止无效调用；HOW: 报用法摘要并以二退出；WHY: 不把用户参数错误当成目标违规。
dg_usage_error() {
    # WHAT: 提示查询正确用法；HOW: 把消息写到标准错误；WHY: 非法格式时不承诺 JSON 输出。
    printf '%s\n' '参数错误：需要 --target，格式为 text 或 json；详见 --help。' >&2
    # WHAT: 返回参数错误退出码；HOW: 以二终止入口；WHY: 校验未开始，不产生通过结果。
    exit 2
    # WHAT: 收束参数错误处理；HOW: 结束函数；WHY: 主流程无需自行拼装用法。
}

# WHAT: 准备只读检查需要的路径和工具；HOW: 初始化临时目录并验证定位；WHY: 不向被检查目录写入数据。
dg_init() {
    # WHAT: 检查基础 JSON 工具；HOW: 要求 jq 提供内建 walk 和常用 JSON 操作；WHY: 旧版本不一定支持语法树查询。
    if ! jq -ne 'true|walk(.)' >/dev/null 2>&1; then
        # WHAT: 仍为 JSON 调用输出可解析错误；HOW: 使用不带外部数据的固定 JSON；WHY: 缺 jq 时也不能输出假成功。
        if [[ "$dg_format" == json ]]; then
            # WHAT: 标记初始化阻塞；HOW: 输出固定模式版本与工具错误；WHY: 下游可识别退出前没有运行检查。
            printf '%s\n' '{"schema_version":"1.0.0","framework_version":null,"skill":null,"status":"failed","checks":{"bootstrap":"blocked"},"violations":[{"rule_id":"TOOL","severity":"error","file":"","message":"jq 1.6+ is required."}],"load_order":[]}'
        # WHAT: 为文本调用提供诊断；HOW: 根据模式选择普通消息；WHY: 无需 JSON 解析器。
        else
            # WHAT: 告知缺少的工具；HOW: 写出 jq 的要求；WHY: 用户可安装后重试。
            printf '%s\n' '缺少必要工具：jq 1.6+'
        # WHAT: 完成缺工具的格式选择；HOW: 闭合条件；WHY: 两种分支都必须以相同错误退出。
        fi
        # WHAT: 终止缺工具执行；HOW: 用七退出；WHY: 不接受跳过基础解析。
        exit 7
    # WHAT: 完成基础工具检验；HOW: 闭合分支；WHY: 其余错误可用统一报告器表示。
    fi
    # WHAT: 检查版本文件是否可安全读取；HOW: 要求同目录的可读普通文件且不经符号链接；WHY: 缺框架时不能误读外部内容作为版本。
    if [[ -f "$DG_ROOT/VERSION" && -r "$DG_ROOT/VERSION" && ! -L "$DG_ROOT/VERSION" ]]; then
        # WHAT: 读取本次校验器版本；HOW: 从已确认的文件读第一行；WHY: 报告不可借用消费者声明的版本。
        IFS= read -r dg_version <"$DG_ROOT/VERSION" || dg_version=''
    # WHAT: 保留版本缺失的状态；HOW: 闭合条件且不设置默认版本；WHY: 后续注册表校验可给出真实阻塞原因。
    fi
    # WHAT: 将符号链接本身作为错误目标；HOW: 在路径规范化前检查文件链接；WHY: 不把外部脚本当作受控单文件。
    if [[ -L "$dg_target" && ! -d "$dg_target" ]]; then
        # WHAT: 记录目标不安全；HOW: 添加路径违规并输出结果；WHY: 不读取链接指向的源。
        dg_violate 1 DG-002 "$dg_target" '单文件目标不能是符号链接。'
        # WHAT: 结束该次调用；HOW: 交给统一报告；WHY: 任何后续扫描都会越过目标类型约束。
        dg_finish
    # WHAT: 完成单文件链接处理；HOW: 关闭条件；WHY: 目录入口可用物理路径正规化。
    fi
    # WHAT: 解析目标根；HOW: 目录取真实路径，单文件正规化父目录；WHY: 统一消除相对路径和平台路径差异。
    if [[ -d "$dg_target" ]]; then
        # WHAT: 固定目录根；HOW: 使用物理 cd 与 pwd；WHY: 后续相对路径以实际目标为准。
        dg_target=$(CDPATH='' cd -P -- "$dg_target" && pwd -P) || dg_usage_error
    # WHAT: 接受只检查脚本时的单文件；HOW: 同时要求文件存在与适用模式；WHY: 结构和依赖校验需要目录。
    elif [[ -f "$dg_target" && ("$dg_mode" == shell || "$dg_mode" == comments) ]]; then
        # WHAT: 正规化脚本绝对路径；HOW: 用 dirname 取得父目录并附上文件名；WHY: 不依赖 macOS 没有的 readlink -f。
        local parent
        # WHAT: 取得单文件的物理父路径；HOW: 单独检查 cd 和 pwd 的状态；WHY: 解析失败不能意外退回到根目录。
        parent=$(CDPATH='' cd -P -- "$(dirname -- "$dg_target")" && pwd -P) || dg_usage_error
        # WHAT: 将文件名接回已确认的路径；HOW: 仅取输入的最后一段；WHY: 避免后续分析依赖当前目录。
        dg_target="$parent/${dg_target##*/}"
    # WHAT: 解释其余不可用目标；HOW: 将不存在的声明目标视为解析失败；WHY: 不应关闭依赖校验后继续。
    else
        # WHAT: 说明目标或框架路径不可解析；HOW: 返回依赖失败码并记录目标；WHY: 无入口时不能给出空集合通过。
        dg_violate 4 DG-001 "$dg_target" '目标不存在或不是此模式支持的路径。'
        # WHAT: 结束路径错误的执行；HOW: 由报告器输出本次失败；WHY: 下游不会收到未定义的目录。
        dg_finish
    # WHAT: 固定目标类型；HOW: 结束正规化分支；WHY: 之后路径可用于只读遍历。
    fi
    # WHAT: 初始化报告对象名称；HOW: 先取目标末级名；WHY: 读取清单前也有可定位的对象。
    dg_skill=${dg_target##*/}
    # WHAT: 分配私有临时目录；HOW: 用 mktemp 放在系统认可的临时根；WHY: 不写入项目或共享固定路径。
    dg_tmp=$(mktemp -d "${TMPDIR:-/tmp}/dev-general.XXXXXXXX") || bootstrap_error '不能创建临时目录'
    # WHAT: 注册临时资源释放；HOW: 在退出时调用清理函数；WHY: 成功、失败和提前退出都不留下分析中间文件。
    trap dg_cleanup EXIT
    # WHAT: 对中断保留失败语义；HOW: 将 HUP、INT、TERM 转为非零退出；WHY: 执行退出清理而不是返回成功。
    trap 'exit 8' HUP INT TERM
    # WHAT: 结束初始化；HOW: 关闭函数；WHY: 后续检查只使用准备好的上下文。
}

# WHAT: 删除校验器自己的临时资源；HOW: 只清理 mktemp 返回的私有目录；WHY: 不触及用户目标或共享数据。
dg_cleanup() {
    # WHAT: 限定临时目录存在且路径非空再移除；HOW: 检查约定的末级名称与实际目录；WHY: 避免错误变量扩大清理范围。
    [[ "$dg_tmp" == */dev-general.* && -d "$dg_tmp" ]] && rm -rf -- "$dg_tmp"
    # WHAT: 结束清理回调；HOW: 闭合函数；WHY: 不覆盖正常报告的既有退出码。
}

# WHAT: 累积已观察的违规；HOW: 接收退出码、规则、路径、消息及可选行号；WHY: 机器及人工读到的是同一证据。
dg_violate() {
    # WHAT: 保存首个失败退出码；HOW: 在尚未失败时记录当前值；WHY: 多问题时调用结果稳定。
    if ((dg_exit == 0)); then
        # WHAT: 提升结果为失败；HOW: 保存传入的错误类别；WHY: 不让后续通过的检查清除它。
        dg_exit=$1
    # WHAT: 完成退出码更新；HOW: 关闭条件；WHY: 每条违规仍会独立加入列表。
    fi
    # WHAT: 将路径归一到本次目标；HOW: 去掉目标目录前缀；WHY: 报告可移植且更便于复核。
    local file=${3#"$dg_target"/} entry
    # WHAT: 构造结构化违规行；HOW: 用 jq 参数传值并只在有行号时加入；WHY: 避免路径、换行和消息破坏 JSON。
    entry=$(jq -cn --arg rule "$2" --arg file "$file" --arg msg "$4" --arg line "${5:-}" '{rule_id:$rule,severity:"error",file:$file,message:$msg} + (if $line=="" then {} else {line:($line|tonumber)} end)') || bootstrap_error '无法编码违规'
    # WHAT: 追加一条违规；HOW: 每条 JSON 对象占独立记录；WHY: 所有适用检查可以一起汇报。
    dg_issues+="$entry"$'\n'
    # WHAT: 结束违规记录函数；HOW: 闭合函数；WHY: 检查逻辑可以继续收集其余失败。
}

# WHAT: 保存检查的最终状态；HOW: 追加已知的检查键和状态；WHY: JSON 不会把未运行的项目记为通过。
dg_mark() {
    # WHAT: 记录检查对；HOW: 用空格分隔键值，各检查一行；WHY: 只接收内部受控的名称及状态。
    dg_checks+="$1 $2"$'\n'
    # WHAT: 完成状态记录；HOW: 关闭函数；WHY: 统一报告会转换为对象。
}

# WHAT: 输出本次检查报告并终止；HOW: 按格式选择，同时保留首个退出码；WHY: 自动化调用可可靠区分通过与阻塞。
dg_finish() {
    # WHAT: 汇总文本状态；HOW: 以退出码推导 passed 或 failed；WHY: 不依赖最后一项检查的真假。
    local status=passed
    # WHAT: 处理至少有一项失败的结果；HOW: 非零时将汇总状态置 failed；WHY: 严格模式必检缺失也是失败。
    if ((dg_exit != 0)); then
        # WHAT: 标记汇总失败；HOW: 改写局部状态；WHY: 已记录原因仍保留在 violations 中。
        status=failed
    # WHAT: 完成结果推导；HOW: 闭合条件；WHY: 两种格式输出同一个状态。
    fi
    # WHAT: 构造统一结果对象；HOW: 以 jq 合并临时记录并转换检查状态；WHY: 支持包含 Unicode、空格或换行的路径。
    local report
    # WHAT: 读取并编码已记录的证据；HOW: 将 ndjson 通过管道交给 jq，其他值通过参数传递；WHY: 不让诊断内容成为表达式。
    report=$(printf '%s' "$dg_issues" | jq -cs --arg status "$status" --arg version "$dg_version" --arg skill "$dg_skill" --arg checks "$dg_checks" --argjson order "$dg_order" '{schema_version:"1.0.0",framework_version:($version|select(length>0)//null),skill:($skill|select(length>0)//null),status:$status,checks:($checks|split("\n")|map(select(length>0)|split(" ")|{key:.[0],value:.[1]})|from_entries),violations:.,load_order:$order}') || bootstrap_error '无法汇总结果'
    # WHAT: 选择用户指定的表现形式；HOW: 针对 text 保留简洁状态与定位；WHY: 机器调用仍能读完整的单行 JSON。
    if [[ "$dg_format" == json ]]; then
        # WHAT: 输出统一 JSON；HOW: 使用固定格式将对象写标准输出；WHY: JSON 不掺杂额外文本。
        printf '%s\n' "$report"
    # WHAT: 为终端输出可读结果；HOW: 用同一 JSON 对象生成检查与违规列表；WHY: 两种形式的事实不会分叉。
    else
        # WHAT: 显示状态、定位和加载顺序；HOW: 使用 jq 的格式化表达式；WHY: 路径和消息按值处理而不当作格式参数。
        jq -r '"\(.status) \(.skill // "")", (.checks|to_entries[]|"  \(.key): \(.value)"), (.violations[]|"\(.file)\(if .line then ":\(.line)" else "" end) [\(.rule_id)] \(.message)"), (select(.load_order|length>0)|"  load_order: \(.load_order|join(", "))")' <<<"$report" || bootstrap_error '无法输出文本结果'
    # WHAT: 完成格式选择；HOW: 闭合分支；WHY: 接下来只负责返回 CLI 状态。
    fi
    # WHAT: 返回约定状态码；HOW: 使用累积的首个错误值；WHY: 让脚本和 CI 同样能阻塞。
    exit "$dg_exit"
    # WHAT: 完成报告器；HOW: 闭合函数；WHY: 统一出口防止各入口重复解释退出码。
}
