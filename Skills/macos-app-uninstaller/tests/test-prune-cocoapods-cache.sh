#!/usr/bin/env bash
# WHAT: 指定这个测试的解释器；HOW: 让 env 按 PATH 查找 bash；WHY: 测试用 [[ ]] 检查缓存及 podspec 文件的状态。
# WHAT: 启用失败和未定义变量检查；HOW: set -e 在普通命令或断言失败时退出，-u 拒绝读取未赋值变量；WHY: 删除场景必须基于完整的测试夹具。
set -eu
# WHAT: 确定技能根目录；HOW: 从 $0 取得测试文件目录，向上一级并读取物理路径；WHY: 从不同目录独立执行仍能找到同一清理器。
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# WHAT: 创建隔离的测试空间；HOW: mktemp -d 在 TMPDIR 或 /private/tmp 下建立唯一目录；WHY: 样本和清理日志都可与真实开发缓存分开。
TEMP="$(mktemp -d "${TMPDIR:-/private/tmp}/cocoapods-prune-test.XXXXXX")"
# WHAT: 登记测试结束时的清理；HOW: 用 trap 在 EXIT 事件中执行 rm -rf，并用 -- 隔开路径与参数；WHY: 通过和失败时都只回收本次生成的目录。
trap 'rm -rf -- "$TEMP"' EXIT
# WHAT: 设置模拟 Pods 缓存根；HOW: 将 Pods 子目录拼接到 TEMP；WHY: 通过 --cache 显式指定路径后，清理器只会处理本次创建的样本缓存。
CACHE="$TEMP/Pods"
# L1 WHAT: 建立发布和外部依赖的缓存组；HOW: 用 mkdir -p 同时创建 Release/Foo、Release/New 和 External/Bar；WHY: 需要分别覆盖老版本、近期条目及外部依赖快照。
# L2 WHAT: 建立 podspec 的对应目录；HOW: 将 Specs 下的 Release/Foo 和 External/Bar 作为额外参数；WHY: 释放缓存空间时要核对每个匹配的描述文件也得到处理。
mkdir -p "$CACHE/Release/Foo" "$CACHE/Release/New" "$CACHE/External/Bar" \
    "$CACHE/Specs/Release/Foo" "$CACHE/Specs/External/Bar"

# L1 WHAT: 枚举旧发布缓存的前两个样本；HOW: 用 for 逐项读取格式为版本后缀:时间戳的字符串；WHY: 版本和修改时间都固定，测试可以预测清理时的先后顺序。
# L2 WHAT: 加入另外两个旧发布缓存样本；HOW: 继续列出三月和四月的条目，并用 do 开始循环体；WHY: 总数足以区分最少保留三项和保留两项的结果。
for entry in "1.0-aaaa:202501010000" "2.0-bbbb:202502010000" \
    "3.0-cccc:202503010000" "4.0-dddd:202504010000"; do
    # WHAT: 提取本次迭代的版本目录名；HOW: 用 %%:* 删除冒号及之后的时间戳；WHY: 目录名和 podspec 文件名都要使用同一个版本标识。
    version="${entry%%:*}"
    # WHAT: 提取版本样本的修改时间；HOW: 用 #*: 去掉到第一个冒号为止的前缀；WHY: 将时间戳直接交给 touch 便可构造有序缓存。
    date="${entry#*:}"
    # WHAT: 创建当前版本的缓存目录；HOW: 在已有 Release/Foo 下用 mkdir 建立指定版本；WHY: 清理器应能逐版本计算保留或删除。
    mkdir "$CACHE/Release/Foo/$version"
    # WHAT: 填充当前版本的目录；HOW: 将短文本重定向到其 file 文件；WHY: 后续可通过文件和父目录的共同时间判断实际改动日期。
    printf 'cache' >"$CACHE/Release/Foo/$version/file"
    # WHAT: 创建和版本对应的描述文件；HOW: 用相同的版本名生成 .podspec.json 并写入空 JSON 对象；WHY: 验证删除时能找到位置正确的配对文件。
    printf '{}' >"$CACHE/Specs/Release/Foo/$version.podspec.json"
    # L1 WHAT: 回设缓存文件及其目录的历史时间；HOW: 用 touch -t 给两个路径赋同一个时间戳；WHY: 防止新建的文件时间让旧目录被当作近期缓存保留。
    # L2 WHAT: 回设配套描述文件的时间；HOW: 把对应 podspec 作为同一次 touch 的第三个路径；WHY: 让版本相关的元数据与缓存样本具有一致的日期。
    touch -t "$date" "$CACHE/Release/Foo/$version/file" "$CACHE/Release/Foo/$version" \
        "$CACHE/Specs/Release/Foo/$version.podspec.json"
    # WHAT: 结束当前版本的夹具创建；HOW: 用 done 关闭 for 并让循环继续到下一个 entry；WHY: 四个目录都应在预览开始前准备完毕。
done
# WHAT: 创建包含近期文件的额外发布版本；HOW: 在 Release/Foo 下增加 5.0-eeee 目录；WHY: 用来验证即使父目录较旧，最近改动的内容仍要优先保留。
mkdir "$CACHE/Release/Foo/5.0-eeee"
# WHAT: 填充 5.0 版本的文件；HOW: 将 recent 写入缓存文件；WHY: 后续可用这个文件的修改时间模拟旧目录中的近期写入。
printf 'recent' >"$CACHE/Release/Foo/5.0-eeee/file"
# WHAT: 将 5.0 版父目录改为历史时间；HOW: 用 touch -t 将目录时间设为 2024 年 1 月 1 日；WHY: 仅查看父目录时会将此版本误判为旧缓存。
touch -t 202401010000 "$CACHE/Release/Foo/5.0-eeee"
# WHAT: 更新 5.0 版内部文件的时间；HOW: 用无 -t 的 touch 将 file 设为当前时间；WHY: 应按新近改动的后代判断整项仍需保留。
touch "$CACHE/Release/Foo/5.0-eeee/file"
# WHAT: 枚举另一个 Pod 的四个近期条目；HOW: 用 for 依次绑定 a、b、c、d；WHY: 近期项数量超过常设保留数时仍应全部保留。
for item in a b c d; do
    # WHAT: 创建一个近期发布缓存目录；HOW: 把循环后缀附加到 1.0- 再用 mkdir 写入 Release/New；WHY: 同一 Pod 需要四个独立的缓存样本。
    mkdir "$CACHE/Release/New/1.0-$item"
    # WHAT: 在近期目录中写入文件；HOW: 用 printf 填充后保留当前修改时间；WHY: 不改时间的对照组用于验证最近 15 天的默认保护期限。
    printf 'recent' >"$CACHE/Release/New/1.0-$item/file"
    # WHAT: 完成近期缓存组的循环体；HOW: 用 done 结合同一目录前缀处理剩余后缀；WHY: 后续断言可以逐项确认近期样本都没被删。
done

# WHAT: 枚举外部依赖的四个哈希样本；HOW: 将 a 到 d 用作目录名末尾；WHY: External 依赖也要按时间和保留条目数处理。
for item in a b c d; do
    # WHAT: 创建一个外部快照目录；HOW: 用 mkdir 将 hash- 和当前后缀拼接到 External/Bar；WHY: 模拟外部源码快照使用哈希命名的布局。
    mkdir "$CACHE/External/Bar/hash-$item"
    # WHAT: 填充外部快照文件；HOW: 用 printf 写入少量文本以形成可度量的缓存；WHY: 清理器需要处理含文件的快照目录。
    printf 'external' >"$CACHE/External/Bar/hash-$item/file"
    # WHAT: 创建配对的外部依赖 podspec；HOW: 将相同的哈希后缀写到描述文件路径并填入空对象；WHY: 测试外部快照和描述文件的配对删除。
    printf '{}' >"$CACHE/Specs/External/Bar/hash-$item.podspec.json"
    # L1 WHAT: 统一将外部快照内部文件标为历史数据；HOW: 用 touch -t 设在 2025 年 1 月 1 日；WHY: 随后可仅改变目录时间就分出外部快照的新旧顺序。
    # L2 WHAT: 同时回设快照根及对应 podspec 的时间；HOW: 为 touch 追加两个同一哈希的路径；WHY: 写入样本时产生的当前时间不能妨碍预定的排序。
    touch -t 202501010000 "$CACHE/External/Bar/hash-$item/file" \
        "$CACHE/External/Bar/hash-$item" "$CACHE/Specs/External/Bar/hash-$item.podspec.json"
    # WHAT: 结束外部快照的批量准备；HOW: 用 done 关闭循环；WHY: 四个缓存先拥有同样的基础时间，再逐个调整其中三个。
done
# WHAT: 标记最新的外部快照；HOW: 将 hash-d 目录的修改时间设在 2025 年 4 月；WHY: 在按日期排序时该项应优先得到保留。
touch -t 202504010000 "$CACHE/External/Bar/hash-d"
# WHAT: 设置第二新的外部快照；HOW: 将 hash-c 目录的时间设在 2025 年 3 月；WHY: 提供另一项可用的保留样本。
touch -t 202503010000 "$CACHE/External/Bar/hash-c"
# WHAT: 设置第三新的外部快照；HOW: 将 hash-b 目录的时间设在 2025 年 2 月；WHY: 保留三项时最早的 hash-a 应成为删除候选。
touch -t 202502010000 "$CACHE/External/Bar/hash-b"
# WHAT: 记录缓存外部目标的路径；HOW: 将 important 文件放在 TEMP 下、Pods 同层；WHY: 用该文件检测清理是否跟随链接离开缓存根。
OUTSIDE="$TEMP/important"
# WHAT: 创建应保持完好的外部目标；HOW: 将 keep 写入 OUTSIDE 路径；WHY: 删除闯入缓存根之外会使这个存在性断言失败。
printf 'keep' >"$OUTSIDE"
# WHAT: 模拟版本列表中指向缓存外的链接；HOW: 用 ln -s 生成形似版本目录的 0.0-symlink；WHY: 验证清理旧版本时不会沿链接删除外部目标。
ln -s "$OUTSIDE" "$CACHE/Release/Foo/0.0-symlink"
# WHAT: 创建 CocoaPods 的版本标记；HOW: 将标记文字写到缓存根的 VERSION 文件；WHY: 版本清理不能移除缓存结构中的元数据文件。
printf 'version-marker' >"$CACHE/VERSION"
# WHAT: 指定隔离报告路径；HOW: 将 report.log 放在 TEMP 内；WHY: 每轮预览或执行的日志都有固定位置，便于 grep 断言。
REPORT="$TEMP/report.log"
# WHAT: 记录待测缓存清理器的路径；HOW: 将技能根目录与新版文件名拼接；WHY: 一次定义即可复用同一个清理器执行预览和删除。
script="$ROOT/scripts/prune-cocoapods-cache.sh"

# WHAT: 运行默认的只读预览；HOW: 传入模拟缓存和报告路径并丢弃标准输出；WHY: 计划可从夹具报告读取，且真实 CocoaPods 缓存不参与测试。
/bin/bash "$script" --cache "$CACHE" --report "$REPORT" >/dev/null
# WHAT: 核对预览留下缓存和保护文件；HOW: 用 -d 检查最旧发布目录，并用 -f 检查外部目标与 VERSION；WHY: 只读预览不能改变被评估的缓存或无关数据。
[[ -d "$CACHE/Release/Foo/1.0-aaaa" && -f "$OUTSIDE" && -f "$CACHE/VERSION" ]]
# WHAT: 核对最旧的发布版本进入待删计划；HOW: grep -q 通过状态码检查同一行含“待删”和 1.0-aaaa；WHY: 执行前能确认这个旧版本会被选中。
grep -q '待删.*1.0-aaaa' "$REPORT"
# WHAT: 核对次旧发布版本也进入待删计划；HOW: 用第二条 grep 匹配报告中的 2.0-bbbb 状态；WHY: 保留三项的默认策略应在五个版本中清掉两个旧条目。
grep -q '待删.*2.0-bbbb' "$REPORT"

# WHAT: 对模拟缓存执行默认保留数清理；HOW: 给相同路径增加 --execute 和 --yes 并保留报告；WHY: 需要用实际删除验证预览选择的版本。
/bin/bash "$script" --cache "$CACHE" --report "$REPORT" --execute --yes >/dev/null
# WHAT: 核对两个旧发布版本已删除；HOW: 对 1.0 和 2.0 的目录分别执行 ! -e 检查；WHY: 执行结果要与预览中的两个待删版本一致。
[[ ! -e "$CACHE/Release/Foo/1.0-aaaa" && ! -e "$CACHE/Release/Foo/2.0-bbbb" ]]
# WHAT: 核对保留数保护了另外两个旧版本；HOW: 用 -d 检查 3.0 和 4.0 仍为目录；WHY: 仅有一个近期版本时还需从旧版本中补足默认保留数。
[[ -d "$CACHE/Release/Foo/3.0-cccc" && -d "$CACHE/Release/Foo/4.0-dddd" ]]
# WHAT: 核对近期发布目录和最旧外部快照的不同结果；HOW: 检查 5.0-eeee 存在且 hash-a 不存在；WHY: 近期文件应获保护，外部快照也要删除多余旧项。
[[ -d "$CACHE/Release/Foo/5.0-eeee" && ! -e "$CACHE/External/Bar/hash-a" ]]
# WHAT: 检查每个近期发布缓存；HOW: 让 for 依次访问 Release/New 的四个后缀；WHY: 近期条目超过保留数时仍应全部存在。
for item in a b c d; do
    # WHAT: 确认本轮访问的近期目录存在；HOW: 用 -d 检查带该后缀的完整路径；WHY: 避免只看总数而遗漏误删的单个近期缓存。
    [[ -d "$CACHE/Release/New/1.0-$item" ]]
    # WHAT: 结束默认保留数的近期样本核对；HOW: 使用 done 依次完成四次目录断言；WHY: 后面的 podspec 检查只需做一次。
done
# WHAT: 确认被保留版本的描述文件还在；HOW: 对 3.0 的 .podspec.json 使用 -f；WHY: 清理时不应误删其他版本的 podspec。
[[ -f "$CACHE/Specs/Release/Foo/3.0-cccc.podspec.json" ]]
# WHAT: 确认被删除版本的描述文件也移除；HOW: 对 1.0 的配对文件检查 ! -e；WHY: 删除版本缓存时应同步清掉对应的描述文件。
[[ ! -e "$CACHE/Specs/Release/Foo/1.0-aaaa.podspec.json" ]]
# WHAT: 核对执行后外部目标和版本标记均存在；HOW: 通过两个 -f 断言检查 OUTSIDE 和 VERSION；WHY: 实际删除只能影响可清理的版本及其对应文件。
[[ -f "$OUTSIDE" && -f "$CACHE/VERSION" ]]
# WHAT: 核对报告的执行汇总；HOW: 用 grep -q 匹配三个缓存项及三个 podspec 的删除计数；WHY: 人可从执行日志核对磁盘变化数量。
grep -q '执行汇总：删除 3 项缓存和 3 个对应 podspec' "$REPORT"
# WHAT: 以更低的保留数再次执行清理；HOW: 传入 --keep 2、--execute 和 --yes；WHY: 已清理过的缓存应按新的保留数重新计算可移除版本。
/bin/bash "$script" --cache "$CACHE" --report "$REPORT" --keep 2 --execute --yes >/dev/null
# WHAT: 核对旧版本 3.0 这次被移除；HOW: 用 ! -e 检查其目录已不存在；WHY: 保留数从三项降到两项后，最旧的剩余发布版本可被清理。
[[ ! -e "$CACHE/Release/Foo/3.0-cccc" ]]
# WHAT: 核对保留的两个发布版本；HOW: 用 -d 确认 4.0 和最近改动的 5.0 都仍是目录；WHY: --keep 2 应容许且保护两项同时存在。
[[ -d "$CACHE/Release/Foo/4.0-dddd" && -d "$CACHE/Release/Foo/5.0-eeee" ]]
# WHAT: 再次检查四个近期缓存；HOW: 用 for 遍历 Release/New 的 a 到 d 版本后缀；WHY: 保留数降低后仍不能突破最近 15 天的保护。
for item in a b c d; do
    # WHAT: 核对指定的近期样本仍存在；HOW: 用 -d 断言目录还在；WHY: 防止第二次执行只按保留数删除仍然处于保护期的缓存。
    [[ -d "$CACHE/Release/New/1.0-$item" ]]
    # WHAT: 结束第二轮近期样本验证；HOW: 用 done 关闭 for 循环；WHY: 全部样本都通过后才可以输出结果。
done
# WHAT: 输出缓存测试通过的提示；HOW: 用 echo 打印固定的 PASS 行；WHY: 供单独运行时确认保留规则、配对和实际删除都已核对。
echo "PASS: CocoaPods 15-day priority, 2/3-item floors, recent surplus, spec pairing and real deletion."
