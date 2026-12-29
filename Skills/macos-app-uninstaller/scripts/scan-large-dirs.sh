#!/usr/bin/env bash
# WHAT: 用 Bash 执行大目录扫描；HOW: 由 env 查找 bash；WHY: macOS 自带 Bash 3.2 即可运行只读功能。

# WHAT: 检查管道状态；HOW: 开启 pipefail；WHY: 扫描失败时保留上游错误。
set -o pipefail

# WHAT: 定义帮助入口；HOW: 集中输出命令示例；WHY: 查询用法不需要遍历磁盘。
usage() {

    # L1 WHAT: 开始帮助文本；HOW: 单引号包裹 EOF 定界符；WHY: 防止示例变量被展开。
    # L2 WHAT: 介绍参数格式；HOW: 输出用法标题；WHY: 区分说明和扫描报告。
    # L3 WHAT: 演示排除目录；HOW: 给出用户目录下的路径；WHY: 可在遍历前跳过大型项目。
    # L4 WHAT: 展示限制根目录；HOW: 说明直接子目录的写法；WHY: 避免排除更深路径失败。
    # L5 WHAT: 展示阈值配置；HOW: 给出 200 MB 示例；WHY: 了解如何调整扫描范围。
    # L7 WHAT: 说明默认位置；HOW: 列出用户一级目录和系统目录；WHY: 便于核对默认扫描范围。
    # L8 WHAT: 补齐系统路径；HOW: 列出常见安装目录；WHY: 明确可访问的根目录。
    # L9 WHAT: 说明卷映射限制；HOW: 排除整个系统目录作为根；WHY: 避免通过映射回到已排除位置。
    # L10 WHAT: 说明排除规则；HOW: 要求根或其直接子目录；WHY: 保证排除发生在进入目录前。
    # L11 WHAT: 说明权限和副作用；HOW: 明确跳过的范围及只读特性；WHY: 避免把扫描误认为清理。
    # L12 WHAT: 结束帮助文本；HOW: 使用 EOF 定界符；WHY: 后续脚本恢复正常执行。
    cat <<'EOF'
用法：
  bash scripts/scan-large-dirs.sh --exclude "$HOME/HGFiles"
  bash scripts/scan-large-dirs.sh --root /绝对目录 --exclude /根目录/直接子目录
  bash scripts/scan-large-dirs.sh --threshold-mb 200

默认覆盖当前用户主目录的各一级子目录，以及 /Applications、/Library、
/System/Applications、/System/Library、/usr、/opt、/private。
不以 /System 为扫描根目录，避免 APFS firmlink 再次进入被排除的数据卷。
--exclude 必须是扫描根目录本身或其直接子目录；真正跳过遍历，而不是事后过滤。
不扫描其他账户、外接卷、无权限目录，不会删除文件或写入桌面日志。
EOF

    # WHAT: 完成帮助定义；HOW: 闭合函数体；WHY: 参数解析器可以调用该入口。
}

# WHAT: 定义错误处理；HOW: 集中用一个函数接受参数错误；WHY: 统一消息和退出码。
die() {

    # WHAT: 输出错误原因；HOW: 将消息写入标准错误；WHY: 扫描表格无需混入诊断。
    printf '错误：%s\n' "$*" >&2

    # WHAT: 终止错误调用；HOW: 返回状态二；WHY: 区分参数错误和正常结果。
    exit 2

    # WHAT: 完成错误函数；HOW: 闭合函数体；WHY: 所有校验共用相同出口。
}

# WHAT: 设定默认阈值；HOW: 将数值设为二百；WHY: 直接运行时筛选大目录。
THRESHOLD=200

# WHAT: 准备扫描根列表；HOW: 创建空数组；WHY: 允许多次指定根目录。
ROOTS=()

# WHAT: 准备排除列表；HOW: 创建空数组；WHY: 保存每个要跳过的目录。
EXCLUDES=()

# WHAT: 遍历命令行参数；HOW: 在剩余参数非空时继续；WHY: 按顺序消费开关和值。
while [[ $# -gt 0 ]]; do

    # WHAT: 识别参数种类；HOW: 对第一个参数执行 case；WHY: 每个选项都有独立校验。
    case "$1" in

        # WHAT: 处理帮助选项；HOW: 匹配短参数和长参数；WHY: 兼容常见终端习惯。
        --help | -h)

            # WHAT: 输出说明；HOW: 调用 usage；WHY: 不读取用户资料即可查看用法。
            usage

            # WHAT: 完成帮助请求；HOW: 返回成功状态；WHY: 无需执行后面的扫描。
            exit 0

            # WHAT: 结束说明选项；HOW: 闭合当前分支；WHY: 其他选项可以继续匹配。
            ;;

        # WHAT: 接收大小阈值；HOW: 匹配指定的 MB 选项；WHY: 允许用户覆盖默认值。
        --threshold-mb)

            # WHAT: 验证数字；HOW: 要求存在第二个参数且为正整数；WHY: 避免空阈值或负值影响计算。
            [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "--threshold-mb 需要正整数"

            # WHAT: 保存阈值；HOW: 记录第二个参数；WHY: 后续统一换算为 KB。
            THRESHOLD="$2"

            # WHAT: 取下数值选项；HOW: 移动参数指针两位；WHY: 避免将数字识别为开关。
            shift 2

            # WHAT: 完成阈值处理；HOW: 结束匹配分支；WHY: 下一轮处理其他参数。
            ;;

        # WHAT: 接收扫描根；HOW: 匹配根目录开关；WHY: 支持指定单独扫描位置。
        --root)

            # WHAT: 校验目录；HOW: 要求绝对路径和真实目录；WHY: 避免链接改变扫描边界。
            [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] || die "--root 需要真实绝对目录"

            # WHAT: 记录物理路径；HOW: 使用 cd 和 pwd 获取实际目录；WHY: 后续排除比较使用统一路径。
            ROOTS+=("$(cd "$2" && pwd -P)") || exit 2

            # WHAT: 消耗目录参数；HOW: 跳过选项和值；WHY: 下一项可继续解析。
            shift 2

            # WHAT: 完成根目录设置；HOW: 关闭匹配分支；WHY: 支持后续追加根目录。
            ;;

        # WHAT: 接收排除项；HOW: 匹配 exclude 选项；WHY: 明确需要跳过的子树。
        --exclude)

            # WHAT: 核验排除路径；HOW: 检查实参、绝对路径及目录类型；WHY: 拒绝不存在或指向链接的位置。
            [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] || die "--exclude 需要真实绝对目录"

            # WHAT: 保存排除项；HOW: 记录排除目录物理路径；WHY: 与扫描根使用相同的比较规则。
            EXCLUDES+=("$(cd "$2" && pwd -P)") || exit 2

            # WHAT: 消耗排除参数；HOW: 移动两次参数指针；WHY: 保留剩余选项。
            shift 2

            # WHAT: 完成排除选项；HOW: 结束分支；WHY: 下一次循环可继续读取路径。
            ;;

        # WHAT: 拒绝未知参数；HOW: 按原样打印无效开关；WHY: 拼错的排除规则不能被忽略。
        *) die "未知参数：$1" ;;

            # WHAT: 完成选项匹配；HOW: 关闭 case；WHY: 回到参数循环。
    esac

    # WHAT: 完成解析；HOW: 闭合 while；WHY: 下面可以构造完整扫描范围。
done

# WHAT: 检查默认范围；HOW: 查看根目录数组长度；WHY: 无显式设置时使用常见位置。
if [[ "${#ROOTS[@]}" -eq 0 ]]; then

    # WHAT: 载入默认根；HOW: 列出各系统目录和用户主目录；WHY: 在同一运行中覆盖常用位置。
    ROOTS=(/Applications /Library /System/Applications /System/Library /usr /opt /private "$HOME")

# WHAT: 完成默认配置；HOW: 关闭判断；WHY: 自定义根仍按原顺序使用。
fi

# WHAT: 准备实际目标数组；HOW: 创建空列表；WHY: 只有完成排除处理的目录才会传给 du。
TARGETS=()

# WHAT: 遍历所有根；HOW: 依次读取目录数组；WHY: 每个根分别判断排除条件。
for root in "${ROOTS[@]}"; do

    # WHAT: 跳过缺失或链接目录；HOW: 检查目录类型并继续下一项；WHY: 默认系统路径在部分设备上不存在。
    [[ -d "$root" && ! -L "$root" ]] || continue

    # WHAT: 检查卷映射风险；HOW: 仅在有排除项时评估扫描根；WHY: 防止通过别名重新进入已排除子树。
    if [[ "${#EXCLUDES[@]}" -gt 0 ]]; then

        # WHAT: 分类扫描根；HOW: 用 case 匹配物理路径；WHY: 识别存在重复入口的系统卷。
        case "$root" in

            # WHAT: 匹配易绕回的根；HOW: 列出系统根和数据卷入口；WHY: 这些路径可能同时别名到用户目录。
            / | /System | /System/Volumes | /System/Volumes/Data)

                # WHAT: 拒绝有风险的扫描；HOW: 输出具体的冲突位置；WHY: 阻止遗漏用户的排除要求。
                die "根目录可能通过 APFS firmlink 再次进入被排除路径，拒绝扫描：$root"

                # WHAT: 结束冲突分支；HOW: 闭合路径匹配；WHY: 其他目录继续处理。
                ;;

                # WHAT: 完成卷入口判断；HOW: 结束 case；WHY: 可以处理普通目录的排除规则。
        esac

    # WHAT: 完成冲突评估；HOW: 关闭条件分支；WHY: 没有排除项时也能继续扫描。
    fi

    # WHAT: 初始化跳过标记；HOW: 将标记设为零；WHY: 每个根需要独立判断。
    skip_root=0

    # WHAT: 初始化分拆标记；HOW: 将标记设为零；WHY: 只有直接子目录需排除时才拆分。
    split_root=0

    # WHAT: 遍历排除位置；HOW: 逐个读取规范化路径；WHY: 同一根可能包含多个排除目录。
    for excluded in "${EXCLUDES[@]}"; do

        # WHAT: 比较完整根路径；HOW: 用字符串等值匹配；WHY: 整个根被排除时无需打开子目录。
        if [[ "$excluded" == "$root" ]]; then

            # WHAT: 记录跳过状态；HOW: 把标记设为一；WHY: 后续不向目标数组添加该目录。
            skip_root=1

        # WHAT: 检查子树位置；HOW: 按根目录加斜杠作为开头匹配；WHY: 排除项必须确实位于扫描根之下。
        elif [[ "$excluded" == "$root/"* ]]; then

            # WHAT: 提取相对路径；HOW: 去掉根目录前缀；WHY: 判断是否为直接子目录。
            child="${excluded#"$root"/}"

            # WHAT: 检查目录深度；HOW: 拒绝仍含斜杠的相对路径；WHY: 避免实际遍历已声明排除的深层目录。
            [[ "$child" != */* ]] || die "排除项不是扫描根目录的直接子目录，拒绝可能误扫的范围：$excluded"

            # WHAT: 标记需要拆分；HOW: 设置分拆标志；WHY: 后续逐项选择根下的目录。
            split_root=1

        # WHAT: 完成单项判断；HOW: 关闭路径条件；WHY: 下一项排除规则仍可生效。
        fi

        # WHAT: 完成排除匹配；HOW: 结束循环；WHY: 可以按最终标记构建范围。
    done

    # WHAT: 跳过排除根；HOW: 使用 continue 进入下一轮；WHY: 已排除的整个目录不会被读取。
    [[ "$skip_root" -eq 0 ]] || continue

    # WHAT: 选择拆分策略；HOW: 检查分拆标志和主目录；WHY: 用户目录按一级子目录展示。
    if [[ "$split_root" -eq 1 || "$root" == "$HOME" ]]; then

        # WHAT: 枚举子目录；HOW: 用普通和隐藏路径模式列出候选；WHY: 隐藏缓存也应纳入统计。
        for child in "$root"/* "$root"/.[!.]* "$root"/..?*; do

            # WHAT: 排除无效子项；HOW: 要求实际目录而且不是链接；WHY: 防止统计其他位置的文件。
            [[ -d "$child" && ! -L "$child" ]] || continue

            # WHAT: 重置子目录标记；HOW: 把跳过标识设为零；WHY: 上个子目录不影响本项。
            skip_child=0

            # WHAT: 检查排除列表；HOW: 逐个比较同时配置的排除目录；WHY: 允许跳过多个一级子目录。
            for excluded in "${EXCLUDES[@]}"; do

                # WHAT: 记录被排除的子目录；HOW: 在路径完全相同时设置跳过标记；WHY: 不能仅靠名称前缀判断。
                [[ "$child" == "$excluded" ]] && skip_child=1

                # WHAT: 完成子目录匹配；HOW: 关闭内层循环；WHY: 按最终结果决定是否添加。
            done

            # WHAT: 追加允许的子目录；HOW: 标志为零时保存物理路径；WHY: du 不会遍历已排除目录。
            [[ "$skip_child" -eq 0 ]] && TARGETS+=("$child")

            # WHAT: 完成一级子目录遍历；HOW: 闭合循环；WHY: 当前扫描根已处理完毕。
        done

    # WHAT: 处理无需拆分的根；HOW: 走普通目录分支；WHY: 没有子树排除时可整体扫描。
    else

        # WHAT: 添加整个目录；HOW: 将根路径压入目标列表；WHY: 由 du 计算完整目录占用。
        TARGETS+=("$root")

    # WHAT: 完成扫描范围选择；HOW: 闭合判断；WHY: 下一根目录按自己的条件处理。
    fi

    # WHAT: 完成根目录遍历；HOW: 关闭外层循环；WHY: 可以检查所有排除项是否有对应根。
done

# WHAT: 复核排除项；HOW: 遍历已知排除位置；WHY: 防止用户误以为无关目录被排除。
for excluded in "${EXCLUDES[@]}"; do

    # WHAT: 初始化覆盖状态；HOW: 清零匹配标识；WHY: 每个排除项单独核对。
    covered=0

    # WHAT: 遍历全部扫描根；HOW: 取原始根列表逐项判断；WHY: 已排除的根仍属于指定范围。
    for root in "${ROOTS[@]}"; do

        # WHAT: 确认排除项归属；HOW: 匹配根目录或其子树；WHY: 确保没有遗漏配置。
        [[ "$excluded" == "$root" || "$excluded" == "$root/"* ]] && covered=1

        # WHAT: 完成根列表比较；HOW: 结束内层循环；WHY: 全部扫描位置已检查。
    done

    # WHAT: 拒绝未覆盖的排除项；HOW: 标记仍为零时报告路径；WHY: 显示出扫描范围和排除范围的冲突。
    [[ "$covered" -eq 1 ]] || die "排除路径不属于任何扫描根目录：$excluded"

    # WHAT: 完成归属核对；HOW: 闭合排除项循环；WHY: 可以开始实际扫描。
done

# WHAT: 确认目标非空；HOW: 检查实际目录数组长度；WHY: 避免空参数令 du 扫描当前目录。
[[ "${#TARGETS[@]}" -gt 0 ]] || die "排除后没有可扫描的目录"

# WHAT: 输出报告标题；HOW: 传入当前阈值并提示重复计量；WHY: 读者能正确理解占用数字。
printf '文件夹累计占用 > %s MB（只读；子目录与父目录会重复计入，不可相加）：\n' "$THRESHOLD"

# WHAT: 显示排除清单标题；HOW: 先打印提示文字；WHY: 清单顺接在同一行。
printf '明确排除：'

# WHAT: 判断是否有排除项；HOW: 比较列表长度；WHY: 明确区分未设置和已设置。
if [[ "${#EXCLUDES[@]}" -eq 0 ]]; then

    # WHAT: 说明没有排除项；HOW: 输出无并换行；WHY: 空列表也有清晰说明。
    printf '无\n'

# WHAT: 进入排除列表分支；HOW: 处理非空列表；WHY: 展示用户实际提供的目录。
else

    # WHAT: 列出已排除路径；HOW: 逐个打印路径和空格；WHY: 确认扫描范围符合预期。
    printf '%s ' "${EXCLUDES[@]}"

    # WHAT: 结束排除清单；HOW: 输出换行；WHY: 下一行可以打印表头。
    printf '\n'

# WHAT: 完成排除报告；HOW: 关闭条件；WHY: 结果格式保持一致。
fi

# WHAT: 输出表格标题；HOW: 打印名称列、大小列及说明；WHY: 报告可以作为 Markdown 查看。
printf '| 累计大小 | 文件夹路径 | 保留原因 |\n|---:|---|---|\n'

# L1 WHAT: 统计实际占用；HOW: 用 du 按 KB 统计并限制在同一卷；WHY: 避免跨入外接磁盘。
# L2 WHAT: 汇总访问错误；HOW: 按标准错误行数报告权限不足；WHY: 允许用户判断结果是否完整。
# L3 WHAT: 排序并传递阈值；HOW: 按数字倒序处理并传入 KB 阈值；WHY: 把较大的目录优先展示。
# L4 WHAT: 定义目录用途函数；HOW: 以路径作为参数；WHY: 不同位置采用不同保留理由。
# L5 WHAT: 识别版本库；HOW: 检查路径中的 Git 目录段；WHY: 历史和对象文件属于仓库。
# L6 WHAT: 识别缓存目录；HOW: 匹配 Library 下的 Caches；WHY: 先核实重建成本和来源。
# L7 WHAT: 识别模拟器路径；HOW: 检查开发工具与安卓虚拟机目录；WHY: 相应数据需要由开发工具管理。
# L8 WHAT: 解释开发目录用途；HOW: 返回开发数据说明；WHY: 用户可以区分缓存和开发环境。
# L9 WHAT: 分类应用程序；HOW: 匹配安装目录；WHY: 占用大小不能判断是否需要卸载。
# L10 WHAT: 确认系统目录；HOW: 匹配系统和公共资源位置；WHY: 共享文件可能被多个应用使用。
# L11 WHAT: 补充系统路径；HOW: 检查私有数据和工具目录；WHY: 避免将系统文件列为普通个人文件。
# L12 WHAT: 标注共享目录；HOW: 返回保留理由；WHY: 用户可识别需谨慎处理的目录。
# L13 WHAT: 处理未知路径；HOW: 使用通用用途说明；WHY: 未知数据应由用户核实。
# L14 WHAT: 完成分类函数；HOW: 闭合函数体；WHY: 每个路径只输出一种分类。
# L15 WHAT: 按阈值筛选；HOW: 仅接收首列数字大于阈值的行；WHY: 跳过无效记录和较小目录。
# L16 WHAT: 提取完整记录；HOW: 把当前行复制到路径变量；WHY: 保留名称里的空格。
# L17 WHAT: 截去数字前缀；HOW: 删除开头的 KB 数和制表符；WHY: 获得目录本身的路径。
# L18 WHAT: 转义表格字符；HOW: 替换路径里的竖线；WHY: 避免额外生成表格列。
# L19 WHAT: 格式化大容量；HOW: 对至少一 GB 的目录显示三位小数；WHY: 便于阅读较大的结果。
# L20 WHAT: 格式化普通容量；HOW: 按 MB 显示一位小数；WHY: 较小条目仍有合适的精度。
# L21 WHAT: 打印目录记录；HOW: 逐列输出大小、路径和保留理由；WHY: 明确每个目录的用途。
# L22 WHAT: 统计符合条件的行；HOW: 每打印一行就增加计数；WHY: 摘要与表内项目一致。
# L23 WHAT: 结束逐行处理；HOW: 闭合筛选条件；WHY: 下一行仍按相同规则处理。
# L24 WHAT: 打印统计数；HOW: 在 END 中输出数量及重叠提醒；WHY: 防止把父子列表相加。
# L25 WHAT: 完成输出程序；HOW: 闭合 awk 的单引号；WHY: 后续代码返回 Bash 执行。
du -k -x "${TARGETS[@]}" 2> >(awk 'END {
  if (NR) printf "注意：扫描 %d 处目录时权限不足或出错，结果可能不完整。\n", NR > "/dev/stderr"
}') | sort -nr | awk -F '\t' -v threshold="$((THRESHOLD * 1024))" '
function reason(path) {
  if (path ~ /\/\.git(\/|$)/) return "Git 历史/对象：不能直接删除"
  if (path ~ /\/Library\/Caches(\/|$)/) return "应用/构建缓存：需核实依赖和重建成本"
  if (path ~ /\/Library\/Developer(\/|$)/ || path ~ /\/\.android\/avd(\/|$)/)
    return "开发或模拟器数据：需用对应工具核实"
  if (path ~ /^\/Applications(\/|$)/) return "应用程序：不能凭体积卸载"
  if (path ~ /^\/System(\/|$)/ || path ~ /^\/Library(\/|$)/ ||
      path ~ /^\/private(\/|$)/ || path ~ /^\/usr(\/|$)/)
    return "系统/共享目录：不能自动删除"
  return "用户/应用数据：用途未确认，不自动删除"
}
$1 ~ /^[0-9]+$/ && $1 > threshold {
  path = $0
  sub(/^[0-9]+\t/, "", path)
  gsub(/\|/, "\\|", path)
  if ($1 >= 1048576) size = sprintf("%.3f GB", $1 / 1048576)
  else size = sprintf("%.1f MB", $1 / 1024)
  printf "| %s | %s | %s |\n", size, path, reason(path)
  count++
}
END { printf "共 %d 个文件夹（父子目录累计大小有重叠）。\n", count }
'

# WHAT: 补充范围限制；HOW: 说明权限和磁盘范围；WHY: 扫描占用不能直接推断可释放空间。
echo "未扫描其他账户、外接/网络卷或权限不足的目录；结果不等于可释放空间。"
