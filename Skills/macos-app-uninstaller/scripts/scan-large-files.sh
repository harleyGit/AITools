#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 由 env 从 PATH 查找 bash；WHY: macOS 自带 Bash 3.2 即可运行只读扫描。

# WHAT: 保留管道中任一命令的失败；HOW: 启用 pipefail；WHY: du 失败后即使 awk 正常退出也不能计入文件。
set -o pipefail

# WHAT: 展示大文件扫描参数；HOW: 由 --help 或 -h 调用此函数；WHY: 调用者可以先核对扫描范围再运行。
usage() {
    # L1 WHAT: 输出多行帮助；HOW: 使用带单引号的定界符；WHY: 示例中的 HOME 变量保持原样。
    # L2 WHAT: 标出脚本用法；HOW: 打印说明标题；WHY: 方便区分命令与扫描备注。
    # L3 WHAT: 演示默认扫描；HOW: 列出无参数命令；WHY: 无需指定路径即可扫描常见位置。
    # L4 WHAT: 演示指定阈值；HOW: 传入正整数 MB；WHY: 可按实际磁盘占用调整筛选。
    # L5 WHAT: 演示限定根目录；HOW: 传入实际存在的绝对目录；WHY: 可重复指定范围或使用夹具。
    # L6 WHAT: 演示排除子树；HOW: 引用带 HOME 的路径；WHY: 排除指定子树可节省扫描时间。
    # L8 WHAT: 说明只读筛选规则；HOW: 明确阈值依据为文件磁盘占用；WHY: 文件的逻辑长度不能代替实际占用。
    # L9 WHAT: 说明扫描边界；HOW: 列出被排除的卷及累计目录入口；WHY: 限定结果的解释范围。
    # L10 WHAT: 结束帮助正文；HOW: 放置同名定界符；WHY: 后续 Bash 语句不应变成帮助的一部分。
    cat <<'EOF'
用法：
  bash scan-large-files.sh                         扫描本机可访问的超过 200 MB 的文件
  bash scan-large-files.sh --threshold-mb 200
  bash scan-large-files.sh --root /绝对目录          仅扫描指定目录（可重复；适合测试）
  bash scan-large-files.sh --exclude "$HOME/HGFiles"

只报告实际磁盘占用超过阈值的普通文件。排除路径在遍历前跳过；默认范围内仅扫描相应文件系统。
指定 --root 会从该目录所在的文件系统开始扫描。累计目录占用请用 scan-large-dirs.sh。
EOF
    # WHAT: 完成帮助输出；HOW: 闭合函数体；WHY: 帮助与扫描流程可以分别调用。
}

# WHAT: 设置默认文件占用阈值；HOW: 使用整数 200 表示 MB；WHY: 默认聚焦占用比较大的文件。
THRESHOLD=200
# WHAT: 准备保存扫描位置；HOW: 初始化 Bash 数组；WHY: 多个扫描根及其空格应独立保留。
ROOTS=()
# WHAT: 准备保存排除位置；HOW: 初始化独立数组；WHY: 排除路径将在遍历前转换成 find 条件。
EXCLUDES=()
# WHAT: 逐项读取命令行选项；HOW: 检查剩余参数个数；WHY: 每个合法分支处理参数后继续检查余下选项。
while [[ $# -gt 0 ]]; do
    # WHAT: 选择参数的处理方式；HOW: 按当前参数字面值匹配 case；WHY: 避免相似选项误改变扫描范围。
    case "$1" in
        # WHAT: 打印帮助并退出；HOW: 识别长短两种帮助选项；WHY: 查看帮助无需遍历磁盘。
        --help | -h)

            # WHAT: 输出帮助；HOW: 调用 usage；WHY: 帮助查询不需要扫描磁盘。
            usage

            # WHAT: 返回成功；HOW: 使用退出码零；WHY: 使终端能辨别帮助与参数错误。
            exit 0

            # WHAT: 结束帮助分支；HOW: 终止本次 case 处理；WHY: 后续选项继续独立匹配。
            ;;
        # WHAT: 接收用户指定的大小阈值；HOW: 读取选项后紧随的 MB 数值；WHY: 调整筛选不能依赖全局环境变量。
        --threshold-mb)
            # WHAT: 校验阈值；HOW: 要求后面有参数且为正整数；WHY: 避免空值或非数字改变大小计算。
            [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || {

                # WHAT: 报告阈值问题；HOW: 在标准错误显示单位和限制；WHY: 便于用户更正非正整数输入。
                echo "阈值必须为正整数 MB" >&2

                # WHAT: 拒绝错误阈值；HOW: 返回参数错误码二；WHY: 不以错误大小继续扫描。
                exit 2

                # WHAT: 结束阈值错误处理；HOW: 闭合命令组；WHY: 只有合法数字能赋给阈值变量。
            }
            # WHAT: 保存阈值并消耗参数；HOW: 读第二个参数后移除两个词；WHY: 继续支持同时使用多个扫描选项。
            THRESHOLD="$2"

            # WHAT: 消耗阈值及数值；HOW: 用 shift 2 去掉两项；WHY: 下个参数可以独立解析。
            shift 2

            # WHAT: 完成阈值选项；HOW: 结束 case 分支；WHY: 其他参数不改变本次赋值。
            ;;
        # WHAT: 读取扫描根或排除路径；HOW: 共用两个选项的路径验证；WHY: 都需要存在的绝对目录。
        --root | --exclude)
            # WHAT: 拒绝非绝对路径、缺失目录和叶链接；HOW: 联合数量、路径格式与文件类型检查；WHY: 显式范围不能被无效路径替代。
            [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] || {

                # WHAT: 说明目录要求；HOW: 按接收的选项名输出错误；WHY: 用户可以定位出错的 root 或 exclude。
                printf '%s 需要真实绝对目录\n' "$1" >&2

                # WHAT: 终止非法目录扫描；HOW: 返回参数错误码二；WHY: 拒绝使用不完整的路径。
                exit 2

                # WHAT: 结束目录错误处理；HOW: 关闭命令组；WHY: 后续只解析真实目录。
            }
            # WHAT: 读取目录物理位置；HOW: 用 cd -P 与 pwd -P 输出绝对路径；WHY: 扫描根和排除项应使用同一种路径表示。
            resolved="$(CDPATH='' cd -P -- "$2" && pwd -P)" || exit 2
            # WHAT: 保存规范化后的路径；HOW: 按选项追加至对应数组；WHY: 同一命令可以指定多个根或排除目录。
            case "$1" in --root) ROOTS+=("$resolved") ;; --exclude) EXCLUDES+=("$resolved") ;; esac
            # WHAT: 消耗路径选项及其值；HOW: 使用 shift 2 后结束分支；WHY: 下一轮读取新的选项。
            shift 2

            # WHAT: 完成目录选项；HOW: 关闭本次分支；WHY: 继续识别其余参数。
            ;;
        # WHAT: 拒绝不认识的参数；HOW: 把参数原文写到错误输出并退出；WHY: 拼错排除参数时不能静默开始扫描。
        *)

            # WHAT: 输出未知参数；HOW: 将当前开关写入标准错误；WHY: 指出拼写错误的具体位置。
            printf '未知参数：%s\n' "$1" >&2

            # WHAT: 返回失败状态；HOW: 使用参数错误码二；WHY: 不忽略用户传入的限制。
            exit 2

            # WHAT: 关闭未知参数处理；HOW: 结束 case 分支；WHY: 合法参数使用前面的独立分支。
            ;;
            # WHAT: 结束选项分派；HOW: 闭合 case；WHY: 循环会检查是否还有参数。
    esac
    # WHAT: 完成参数读取；HOW: 关闭 while；WHY: 后续使用最终扫描范围。
done
# WHAT: 在没有显式扫描根时应用默认范围；HOW: 检查根数组是否为空；WHY: 显式夹具扫描不会退回整机默认路径。
if [[ "${#ROOTS[@]}" -eq 0 ]]; then
    # WHAT: 设定默认系统及用户扫描位置；HOW: 将各目录加入数组；WHY: 明确范围可避开系统卷与数据卷间的重复入口。
    ROOTS=(/Applications /Library /System/Applications /System/Library /usr /opt /private "$HOME")
    # WHAT: 结束默认范围设置；HOW: 闭合判空分支；WHY: 下面同样处理自定义范围。
fi
# WHAT: 准备 find 的剪枝表达式；HOW: 将选项与路径保存在数组中；WHY: 目录名的空格或符号不能被当作 find 的选项。
PRUNE_EXPR=()
# WHAT: 为每个排除目录构造剪枝条件；HOW: 按提供顺序遍历路径；WHY: 所有指定子树都要在遍历前排除。
for excluded in "${EXCLUDES[@]}"; do
    # WHAT: 连接已有的排除条件；HOW: 已有条件时插入 find 的 -o；WHY: 任何一个路径匹配都应剪枝。
    [[ "${#PRUNE_EXPR[@]}" -eq 0 ]] || PRUNE_EXPR+=(-o)
    # WHAT: 转义路径中的反斜杠；HOW: 用参数替换把每个反斜杠加倍；WHY: find 的路径匹配把反斜杠当成转义符。
    pattern="${excluded//\\/\\\\}"
    # WHAT: 按字面匹配排除的星号；HOW: 给所有星号加反斜杠；WHY: 名称中的星号不应排除其他文件夹。
    pattern="${pattern//\*/\\*}"
    # WHAT: 按字面匹配排除的问号；HOW: 给所有问号加反斜杠；WHY: 目录名不是单字符通配模式。
    pattern="${pattern//\?/\\?}"
    # WHAT: 按字面匹配排除的左中括号；HOW: 用反斜杠关闭字符组含义；WHY: 带中括号的精确目录不能被错误扫描。
    pattern="${pattern//\[/\\[}"
    # WHAT: 加入一个精确排除条件；HOW: 将 -path 与已转义参数作为两个元素追加；WHY: 不用动态解释 Shell 表达式即可剪枝。
    PRUNE_EXPR+=(-path "$pattern")
    # WHAT: 完成排除条件组装；HOW: 闭合循环；WHY: 遍历所有扫描根时可复用同一表达式。
done

# WHAT: 根据文件位置说明业务影响；HOW: 按路径特征选择现有类别；WHY: 大小报告也需要提供判断用途的线索。
reason_for() {
    # WHAT: 识别常见大文件类别；HOW: 用 case 从较具体的路径分支往下匹配；WHY: 系统、应用和用户数据的处置理由不同。
    case "$1" in
        # WHAT: 标记废纸篓内文件；HOW: 匹配 .Trash 子树；WHY: 已移动的文件仍计入磁盘占用。
        */.Trash/*) echo "回收站文件：已移入回收站，可核实后单项永久删除" ;;
        # WHAT: 识别 Git 对象和 LFS；HOW: 匹配两个仓库元数据子树；WHY: 手动删除对象会破坏历史和检出内容。
        */.git/objects/* | */.git/lfs/*) echo "Git 历史或 LFS 对象：删除会破坏仓库，必须保留" ;;
        # WHAT: 识别常见应用更新缓存；HOW: 比较已知更新器路径形状；WHY: 更新资源可能正等待应用安装。
        */Library/Application\ Support/*/auto-updater/* | */Library/Application\ Support/*/GoogleUpdater/crx_cache/* | */Library/Containers/*/QQ/versions/*)
            # WHAT: 解释更新缓存的保留理由；HOW: 提醒复核版本和更新状态；WHY: 下载完成的资源也可能仍在使用。
            echo "应用更新缓存：可能仍在等待安装，需核实版本与更新状态"

            # WHAT: 完成更新缓存分类；HOW: 结束当前路径模式；WHY: 同一文件只能报告一条用途说明。
            ;;
        # WHAT: 识别缓存和日志；HOW: 比较 Library 中的 Caches 或 Logs 目录；WHY: 大文件可能保存离线依赖与重要诊断。
        */Library/Caches/* | */Library/Logs/*) echo "缓存/日志：大文件可能含依赖或诊断信息，需逐项核实" ;;
        # WHAT: 识别常见模拟器数据；HOW: 匹配 CoreSimulator 与 Android AVD；WHY: 这些文件有专属工具管理。
        */Library/Developer/CoreSimulator/* | */.android/avd/*) echo "模拟器数据/运行时：需先通过对应开发工具核实和清理" ;;
        # WHAT: 识别 Docker 的虚拟磁盘；HOW: 匹配 Docker 容器中的 Docker.raw；WHY: 虚拟磁盘可能承载整个容器环境。
        */Library/Containers/com.docker.docker/*/Docker.raw) echo "Docker 虚拟磁盘：直接删除会丢失容器、镜像和数据" ;;
        # WHAT: 识别下载文件；HOW: 匹配 Downloads 子树；WHY: 其中可能混有安装介质及个人数据。
        */Downloads/*) echo "下载文件：可能是安装包或用户数据，需确认不再使用" ;;
        # WHAT: 标注应用包内部文件；HOW: 比较 Applications 或 .app 子树；WHY: 应用卸载需要应用身份和安装方式判断。
        */Applications/* | *.app/*) echo "应用程序文件：不能按大小判断是否可删除" ;;
        # WHAT: 标注用户目录内的文件；HOW: 匹配 /Users 的下级路径；WHY: 项目、普通文档或用户状态不可按大小判定用途。
        /Users/*) echo "用户或项目数据：用途不明，不能自动删除" ;;
        # WHAT: 标注系统和共享文件；HOW: 匹配常见系统路径与对应数据卷路径；WHY: 大体积是系统文件的正常属性之一。
        /System/* | /usr/* | /Library/* | /private/*)
            # WHAT: 输出系统文件的保留原因；HOW: 用同一文字标注受保护位置；WHY: 报表不能暗示该内容可清理。
            echo "系统或共享文件：不能自动删除"

            # WHAT: 完成系统目录分类；HOW: 终止系统路径分支；WHY: 避免再输出通用文件提示。
            ;;
        # WHAT: 处理没有识别出用途的大文件；HOW: 输出通用用户数据说明；WHY: 未知位置不可被默认归类为缓存。
        *) echo "用户或其他数据：用途不明，不能自动删除" ;;
            # WHAT: 结束用途分类；HOW: 关闭 case；WHY: 每个文件只输出一个解释。
    esac
    # WHAT: 结束用途函数；HOW: 闭合大括号；WHY: 渲染文件行时可独立调用。
}

# WHAT: 打印本次扫描标题；HOW: 把指定阈值传给 printf；WHY: 报告可清楚说明什么文件会列出。
printf '本机大文件扫描（磁盘实际占用 > %s MB；只读）：\n' "$THRESHOLD"
# WHAT: 输出文件结果表头；HOW: 以 Markdown 表格格式写两行；WHY: 路径、大小与用途可整齐呈现。
printf '| 大小 | 路径 | 保留原因 |\n|---:|---|---|\n'
# WHAT: 初始化唯一文件计数；HOW: 从零开始累计打印的行数；WHY: 最终摘要不把重复 inode 算作独立项目。
count=0
# WHAT: 初始化磁盘占用汇总；HOW: 用整数 KB 累加；WHY: 降低在循环中计算小数产生的误差。
total_kb=0
# WHAT: 准备用于排重的身份集合；HOW: 以换行作为设备号和 inode 的边界；WHY: Bash 3.2 不需要关联数组就能精确查重。
seen_ids=$'\n'
# WHAT: 按根目录顺序扫描；HOW: 逐项遍历已验证的根数组；WHY: 用户可在一次运行组合多个位置。
for root in "${ROOTS[@]}"; do
    # WHAT: 跳过不存在的根；HOW: 检查目录并在错误输出上说明；WHY: macOS 系统路径在不同机器上不完全相同。
    [[ -d "$root" && ! -L "$root" ]] || {

        # WHAT: 说明扫描根被跳过；HOW: 向标准错误列出当前路径；WHY: 用户可以判断扫描覆盖范围。
        printf '跳过不存在或不是物理目录的根：%s\n' "$root" >&2

        # WHAT: 跳到下一个扫描根；HOW: 使用 continue；WHY: 跳过失效或不安全目录。
        continue

        # WHAT: 完成根目录检查；HOW: 闭合命令组；WHY: 存在的物理路径继续检查排除项。
    }
    # WHAT: 启用可能绕回排除路径的检查；HOW: 只在明确提供排除项时判断顶层根；WHY: APFS 双入口能让简单的路径排除失效。
    if [[ "${#EXCLUDES[@]}" -gt 0 ]]; then
        # WHAT: 检查有 APFS firmlink 风险的根；HOW: 匹配系统及卷根位置；WHY: 不在存在同一目录多重入口时承诺排除。
        case "$root" in
            # WHAT: 确认当前根属于需要拒绝的路径；HOW: 列出根、系统根和数据卷入口；WHY: 这些位置可能绕回被排除目录。
            / | /System | /System/Volumes | /System/Volumes/Data)
                # WHAT: 报告排除规则无法保证；HOW: 输出冲突根目录到标准错误；WHY: 提醒调用者缩小根范围。
                printf '错误：根目录可能通过 APFS firmlink 再次进入排除路径：%s\n' "$root" >&2
                # WHAT: 中止存在冲突的扫描；HOW: 返回参数错误状态；WHY: 不继续扫入调用者排除的目录。
                exit 2

                # WHAT: 结束卷入口冲突处理；HOW: 关闭匹配分支；WHY: 其他扫描根继续使用明确的排除规则。
                ;;
                # WHAT: 结束系统根判定；HOW: 关闭 case；WHY: 其他位置可正常应用精确剪枝。
        esac
        # WHAT: 结束排除冲突验证；HOW: 关闭条件；WHY: 后续始终检查根是否被完整排除。
    fi
    # WHAT: 初始化根目录的跳过标志；HOW: 将标志清零；WHY: 每个根独立与排除列表比较。
    skip_root=0
    # WHAT: 比较整个扫描根是否应跳过；HOW: 逐一读取排除项；WHY: 根自身被排除时无需启动 find。
    for excluded in "${EXCLUDES[@]}"; do
        # WHAT: 记录排除命中；HOW: 两条精确路径相等时将标记置一；WHY: 不误将同前缀的其他路径排除。
        [[ "$root" == "$excluded" ]] && skip_root=1
        # WHAT: 结束排除项核对；HOW: 闭合循环；WHY: 使用最终标记决定是否扫描。
    done
    # WHAT: 直接跳过被排除的根；HOW: 标记非零时继续下一轮；WHY: 排除在磁盘遍历之前生效。
    [[ "$skip_root" -eq 0 ]] || continue
    # WHAT: 逐条取得可计量的文件；HOW: 用 read 的空字节分隔模式接收 find 输出；WHY: 文件名中的空格和换行仍保留。
    while IFS= read -r -d '' path; do
        # WHAT: 复核文件仍是普通文件；HOW: 检查类型且拒绝叶链接；WHY: 遍历和查询占用之间路径可能已变化。
        [[ -f "$path" && ! -L "$path" ]] || continue
        # WHAT: 读取文件的唯一身份；HOW: 用 stat 获取设备号和 inode；WHY: 硬链接和 APFS 双重路径不应重复统计。
        identity="$(stat -f '%d:%i' "$path" 2>/dev/null)" || continue
        # WHAT: 跳过已报告的同一文件；HOW: 用两侧换行锚定身份字符串；WHY: 相似号码不等于同一个 inode。
        case "$seen_ids" in *$'\n'"$identity"$'\n'*) continue ;; esac
        # WHAT: 保存已扫描的身份；HOW: 把身份和换行追加到集合字符串；WHY: 其他根的后续候选能够去重。
        seen_ids="${seen_ids}${identity}"$'\n'
        # WHAT: 读取实际占用 KB；HOW: 用 du -sk 取块大小并由 awk 取首字段；WHY: 大逻辑文件可能是稀疏文件。
        kb="$(du -sk "$path" 2>/dev/null | awk 'NR==1 {print $1}')" || continue
        # WHAT: 按实际占用筛选；HOW: 校验读数并与 MB 换算出的 KB 比较；WHY: 只展示严格大于指定阈值的文件。
        [[ "$kb" =~ ^[0-9]+$ && "$kb" -gt $((THRESHOLD * 1024)) ]] || continue
        # WHAT: 决定显示单位；HOW: 用 1048576 KB 判断是否达到一 GB；WHY: 大文件报告适合使用更紧凑的单位。
        if [[ "$kb" -ge 1048576 ]]; then
            # WHAT: 格式化 GB 用量；HOW: 将 KB 除以 1048576 并留三位小数；WHY: 大文件仍可显示足够的变化精度。
            size="$(awk -v kb="$kb" 'BEGIN {printf "%.3f GB", kb/1048576}')"
        # WHAT: 选择 MB 显示；HOW: 当前用量低于 GB 时走此分支；WHY: 小项避免显示成难读的 GB 小数。
        else
            # WHAT: 格式化 MB 用量；HOW: 将 KB 除以 1024 并留一位小数；WHY: 对较小用量保持一致的展示精度。
            size="$(awk -v kb="$kb" 'BEGIN {printf "%.1f MB", kb/1024}')"
            # WHAT: 结束单位格式化；HOW: 关闭条件分支；WHY: 每个文件只选择一种显示单位。
        fi
        # WHAT: 初始化要展示的路径；HOW: 先使用 find 返回的原路径；WHY: 优先保留已证实存在的地址。
        shown="$path"
        # WHAT: 查找数据卷路径的短写；HOW: 仅对数据卷根下的路径尝试转换；WHY: 用户通常从根目录视图访问同一文件。
        if [[ "$path" == /System/Volumes/Data/* ]]; then
            # WHAT: 计算普通根视图的路径；HOW: 删除数据卷前缀；WHY: 两种系统入口可能指向同一个 inode。
            logical="${path#/System/Volumes/Data}"
            # WHAT: 检验短路径确实是同一个文件；HOW: 复核类型、链接和设备 inode；WHY: 不根据字符串猜测另一份数据的归属。
            if [[ -f "$logical" && ! -L "$logical" && "$(stat -f '%d:%i' "$logical" 2>/dev/null)" == "$identity" ]]; then
                # WHAT: 使用更常见的短路径显示；HOW: 用确认过的逻辑位置替换原显示文本；WHY: 输出路径可在 Finder 中直接定位。
                shown="$logical"
                # WHAT: 结束短地址校验；HOW: 闭合条件；WHY: 不匹配时继续保留原路径。
            fi
            # WHAT: 结束数据卷路径转换；HOW: 闭合根前缀检查；WHY: 普通路径无需额外 stat。
        fi
        # WHAT: 取得用于类别判断的路径；HOW: 去掉可能存在的数据卷前缀；WHY: 相同逻辑位置的文件使用一致的保留原因。
        classified="${shown#/System/Volumes/Data}"
        # WHAT: 在表格中转义竖线；HOW: 用反斜杠保护文件名里的分栏字符；WHY: 路径不能破坏表格结构。
        escaped="${shown//|/\\|}"
        # WHAT: 转义名称内的换行；HOW: 用可见的反斜杠和 n 替换实际换行；WHY: 每个文件只占报告一行。
        escaped="${escaped//$'\n'/\\n}"
        # WHAT: 打印当前文件的结果；HOW: 将大小、转义后的路径和保留理由作为三个参数；WHY: 文件名不应作为格式字符串处理。
        printf '| %s | %s | %s |\n' "$size" "$escaped" "$(reason_for "$classified")"
        # WHAT: 累加已显示的文件数；HOW: 在算术展开中加一；WHY: 汇总只统计通过筛选的文件。
        count=$((count + 1))
        # WHAT: 累计实际磁盘用量；HOW: 把本次 KB 用量加到汇总；WHY: 最后可以换算为适合阅读的总计。
        total_kb=$((total_kb + kb))
        # WHAT: 把 find 的候选接给读取循环；HOW: 使用进程替换；WHY: 主循环中的去重和累计变量保留在当前 Shell。
    done < <(
        # WHAT: 判断是否需要排除子树；HOW: 检查是否已组装剪枝表达式；WHY: find 不接受空的括号条件。
        if [[ "${#PRUNE_EXPR[@]}" -gt 0 ]]; then
            # L1 WHAT: 在遍历前应用排除；HOW: 用 -xdev、括号内匹配以及 -prune；WHY: 排除路径不会被继续深入且扫描不跨设备。
            # L2 WHAT: 输出剩余大文件候选；HOW: 先按普通文件和逻辑大小预筛，再用空字节打印；WHY: 随后用 du 确认实际磁盘占用。
            find "$root" -xdev \( "${PRUNE_EXPR[@]}" \) -prune -o \
                -type f -size "+${THRESHOLD}M" -print0 2>/dev/null
        # WHAT: 运行无排除条件的扫描；HOW: 省略剪枝分支；WHY: 仍应使用同一大小阈值与设备边界。
        else
            # WHAT: 从单一根获得大文件候选；HOW: 只找同设备内满足大小的普通文件；WHY: 不跟随目录链接和挂载卷。
            find "$root" -xdev -type f -size "+${THRESHOLD}M" -print0 2>/dev/null
            # WHAT: 结束按排除条件选择的扫描；HOW: 闭合条件；WHY: 结果统一进入同一只读统计循环。
        fi
        # WHAT: 完成当前根的读取；HOW: 关闭进程替换；WHY: 上层循环接着扫描下一个根。
    )
    # WHAT: 完成全部扫描根；HOW: 闭合根目录循环；WHY: 结果统计值现在可用于汇总。
done
# WHAT: 选择总占用显示尺度；HOW: 比较汇总 KB 与 GB 切换点；WHY: 让总计与单文件的显示规则一致。
if [[ "$total_kb" -ge 1048576 ]]; then
    # L1 WHAT: 输出文件数和总量；HOW: 用统一格式容纳文件数和换算结果；WHY: 读者可以区分计数与占用估算。
    # L2 WHAT: 计算以 GB 表示的汇总；HOW: 用 awk 将 KB 除以 1048576 并保留三位小数；WHY: 大数值仍方便核对。
    printf '共 %s 个文件，合计 %s（按文件磁盘占用估算）。\n' \
        "$count" "$(awk -v kb="$total_kb" 'BEGIN {printf "%.3f GB", kb/1048576}')"
# WHAT: 处理小于一 GB 的总量；HOW: 进入较小单位分支；WHY: 以 MB 展示更便于理解。
else
    # L1 WHAT: 输出较小扫描结果的汇总；HOW: 使用同样的计数与大小模板；WHY: 小扫描和大扫描的报告结构保持一致。
    # L2 WHAT: 计算以 MB 表示的汇总；HOW: 用 awk 将 KB 除以 1024 并保留一位小数；WHY: 与单个较小文件的单位相同。
    printf '共 %s 个文件，合计 %.1f MB（按文件磁盘占用估算）。\n' \
        "$count" "$(awk -v kb="$total_kb" 'BEGIN {printf "%.1f", kb/1024}')"
    # WHAT: 结束最终占用格式化；HOW: 闭合分支；WHY: 报告最后统一给出覆盖边界。
fi
# WHAT: 说明结果覆盖范围；HOW: 提醒默认卷、权限及目录口径；WHY: 不能把列表当成整机可释放空间。
echo "仅覆盖指定根所在文件系统的可访问文件；权限受限位置及目录累计大小不在本表中。"
