#!/usr/bin/env bash
# WHAT: 指定此测试的解释器；HOW: 让 env 从 PATH 查找 bash；WHY: 路径比较使用 Bash 的 [[ ]] 模式匹配。
# WHAT: 启用失败和未定义变量检查；HOW: set -e 在普通命令失败时退出，-u 阻止使用未赋值的变量；WHY: 夹具准备或断言失败后不应报告通过。
set -eu

# WHAT: 确定技能根目录；HOW: 从 $0 的目录上一层执行 pwd -P 取物理路径；WHY: 扫描脚本的位置由测试文件所在目录确定。
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# WHAT: 设置目录占用扫描器的路径；HOW: 将根目录与新版脚本名拼接为绝对路径；WHY: 测试需要运行当前技能内的实现。
SCRIPT="$ROOT/scripts/scan-large-dirs.sh"
# WHAT: 创建独立测试空间；HOW: 让 mktemp -d 在 TMPDIR 或 /private/tmp 内创建唯一目录；WHY: 容量统计只接触本次新建的样本。
FIXTURE="$(mktemp -d "${TMPDIR:-/private/tmp}/large-dirs-test.XXXXXX")"
# WHAT: 退出时回收测试目录；HOW: 用 trap 将 rm -rf 绑定到 EXIT 并用 -- 结束选项；WHY: 即使某项路径检查失败也能移除本轮生成的文件。
trap 'rm -rf -- "$FIXTURE"' EXIT
# WHAT: 设置模拟主目录路径；HOW: 在本次夹具下用 home 子目录作为扫描根；WHY: HOME 环境变量和实际扫描范围可以一致指向隔离数据。
HOME_ROOT="$FIXTURE/home"
# WHAT: 准备需要排除及需要扫描的目录；HOW: 用 mkdir -p 一次建立 HGFiles/private、缓存和文档目录；WHY: 三组样本可验证排除项和两类允许项都按预期处理。
mkdir -p "$HOME_ROOT/HGFiles/private" "$HOME_ROOT/Library/Caches/large" "$HOME_ROOT/Documents/large"
# WHAT: 填充被排除的目录；HOW: 让 dd 从 /dev/zero 写入三个 1 MiB 块并隐藏进度；WHY: 文件超过门槛，缺席报告应来自目录排除条件。
dd if=/dev/zero of="$HOME_ROOT/HGFiles/private/hidden.bin" bs=1048576 count=3 2>/dev/null
# WHAT: 制造超过门槛的缓存目录；HOW: 用 dd 写入两个 1 MiB 块到 cache.bin；WHY: 测试需要能被扫描器列出的真实占用样本。
dd if=/dev/zero of="$HOME_ROOT/Library/Caches/large/cache.bin" bs=1048576 count=2 2>/dev/null
# WHAT: 制造超过门槛的用户文档目录；HOW: 用同样的块大小和数量填充用户数据样本；WHY: 检查容量扫描不限于缓存分类。
dd if=/dev/zero of="$HOME_ROOT/Documents/large/user.bin" bs=1048576 count=2 2>/dev/null
# WHAT: 创建指向排除子树的别名路径；HOW: 在可扫描的 Library 下用 ln -s 链接到 HGFiles；WHY: 验证通过符号链接也无法重新进入已排除的数据。
ln -s "$HOME_ROOT/HGFiles" "$HOME_ROOT/Library/linked-private"

# L1 WHAT: 调用目录扫描并收集报告；HOW: 在命令替换中为单次调用设置 HOME，同时把 --root 指向模拟主目录；WHY: HOME 相关分类和遍历都要基于本次样本。
# L2 WHAT: 指定排除项和大小门槛；HOW: 将 HGFiles 作为 --exclude 的值并使用 --threshold-mb 1；WHY: 剩余两个大目录应出现，整个被排除子树都应跳过。
report="$(HOME="$HOME_ROOT" /bin/bash "$SCRIPT" --root "$HOME_ROOT" \
    --exclude "$HOME_ROOT/HGFiles" --threshold-mb 1)"
# WHAT: 核对缓存大目录在结果中；HOW: 对报告做完整路径的包含匹配；WHY: 路径排除不应影响旁边可访问的 Library 子树。
[[ "$report" == *"$HOME_ROOT/Library/Caches/large"* ]]
# WHAT: 核对用户大目录在结果中；HOW: 搜索模拟 Documents 下的占用路径；WHY: 普通用户目录同样属于只读扫描范围。
[[ "$report" == *"$HOME_ROOT/Documents/large"* ]]
# WHAT: 核对排除目录的深层子目录缺席；HOW: 用 != 与通配符检查 HGFiles/private 不出现在报告；WHY: 排除整个一级目录也必须覆盖其后代。
[[ "$report" != *"$HOME_ROOT/HGFiles/private"* ]]
# WHAT: 核对符号链接路径未出现；HOW: 比对报告中是否包含 Library/linked-private；WHY: 不能借链接绕开对 HGFiles 的排除。
[[ "$report" != *"$HOME_ROOT/Library/linked-private"* ]]
# WHAT: 核对被排除的文件仍保留；HOW: 用 -f 检查 private 中的原文件；WHY: 只读扫描及路径过滤都不得删除夹具数据。
[[ -f "$HOME_ROOT/HGFiles/private/hidden.bin" ]]

# L1 WHAT: 尝试对根目录提交过深的排除项；HOW: 在 if 中用系统 Bash 运行扫描器并继续固定 HOME 和根目录；WHY: 此处预期脚本失败，条件内部可直接检查其退出状态。
# L2 WHAT: 传入无法在首层排除的缓存目录；HOW: 用 --exclude 选 Library/Caches 并丢弃本次两路输出；WHY: 该用例只要求脚本在无法保证过滤边界时拒绝运行。
if HOME="$HOME_ROOT" /bin/bash "$SCRIPT" --root "$HOME_ROOT" \
    --exclude "$HOME_ROOT/Library/Caches" --threshold-mb 1 >/dev/null 2>&1; then
    # WHAT: 指出过深排除项被意外接受；HOW: 用 echo 向标准错误输出明确的失败场景；WHY: 失败日志必须说明可能被遍历的是哪类路径。
    echo "ERROR: nested exclusion was accepted and might be scanned" >&2
    # WHAT: 返回排除边界回归错误；HOW: 在扫描器意外成功时以状态 1 结束测试；WHY: 不应继续运行并打印通过提示。
    exit 1
    # WHAT: 结束过深排除项的检查；HOW: 用 fi 关闭条件块；WHY: 脚本正确拒绝后要继续检查系统别名路径。
fi
# L1 WHAT: 尝试传入可能重入数据卷的系统根；HOW: 对固定夹具 HOME 同时传入 --root /System 与测试根；WHY: 即使请求还有合法根，也必须拒绝有别名风险的输入组合。
# L2 WHAT: 带排除参数完成危险根路径的拒绝检查；HOW: 排除 HGFiles，同时将标准输出和错误重定向到 /dev/null；WHY: 重点是脚本必须返回错误，避免 APFS 别名路径绕过正常排除规则。
if HOME="$HOME_ROOT" /bin/bash "$SCRIPT" --root /System --root "$HOME_ROOT" \
    --exclude "$HOME_ROOT/HGFiles" --threshold-mb 1 >/dev/null 2>&1; then
    # WHAT: 报告 /System 被意外接受；HOW: 将含有根路径和排除条件的说明写入标准错误；WHY: 让失败定位到系统路径拒绝规则。
    echo "ERROR: alias-prone /System was accepted despite exclusion" >&2
    # WHAT: 阻止危险根用例误报通过；HOW: 调用 exit 1 向外返回失败；WHY: 接受该根即违反预期扫描边界。
    exit 1
    # WHAT: 结束系统根拒绝分支；HOW: 以 fi 闭合最后一项条件检查；WHY: 路径过滤和拒绝测试全部完成后可输出结果。
fi
# WHAT: 打印目录扫描测试通过的结果；HOW: 用 echo 输出固定的 PASS 信息；WHY: 方便运行者确认正常目录、排除及拒绝场景都通过了。
echo "PASS: cumulative directory scan excludes exact subtree before traversal."
