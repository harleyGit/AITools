#!/usr/bin/env bash
# WHAT: 指定此测试的解释器；HOW: 让 env 按 PATH 查找 bash；WHY: 断言使用 Bash 的 [[ ]] 和通配符比较语法。
# WHAT: 启用失败和未定义变量检查；HOW: set -e 在普通命令或断言失败时退出，-u 拒绝使用未赋值变量；WHY: 缺少夹具或错误报告不应被视为通过。
set -eu

# WHAT: 确定技能根目录；HOW: 从 $0 提取测试文件目录，向上一级并用 pwd -P 取物理路径；WHY: 均可从任意当前目录找到配套扫描脚本。
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# WHAT: 指定待测大文件扫描器；HOW: 将技能根目录与新版脚本名连接成绝对路径；WHY: 测试必须运行该技能目录中对应的实现。
SCRIPT="$ROOT/scripts/scan-large-files.sh"
# WHAT: 设置排他性的测试目录；HOW: 让 mktemp -d 在 TMPDIR 或 /private/tmp 创建唯一目录；WHY: 同时运行多个测试时也只处理各自的文件。
TEST_ROOT="$(mktemp -d "${TMPDIR:-/private/tmp}/large-files-test.XXXXXX")"
# WHAT: 注册自动回收夹具的处理；HOW: 用 trap 在 EXIT 时删除 mktemp 返回的目录，-- 将目录参数与选项隔开；WHY: 预览失败或断言出错时也能释放临时占用。
trap 'rm -rf -- "$TEST_ROOT"' EXIT
# WHAT: 准备缓存和文档样本目录；HOW: 用 mkdir -p 补齐 Library/Caches 并建立 Documents；WHY: 测试要覆盖可分类的缓存及用途不明的用户文件。
mkdir -p "$TEST_ROOT/Library/Caches" "$TEST_ROOT/Documents"
# WHAT: 建立待排除的样本目录；HOW: 在测试根下创建一级 HGFiles 子目录；WHY: 验证排除整棵子树时仍能扫描邻近目录。
mkdir -p "$TEST_ROOT/HGFiles"
# WHAT: 生成超过 1 MiB 门槛的缓存文件；HOW: 从 /dev/zero 通过 dd 写入两个 1048576 字节的块，同时隐藏进度；WHY: 真实占用样本应进入大文件报告。
dd if=/dev/zero of="$TEST_ROOT/Library/Caches/large.bin" bs=1048576 count=2 2>/dev/null
# WHAT: 生成超过门槛的普通文档样本；HOW: 用相同块大小和数量写入 Documents/keep.bin；WHY: 文件分类应由路径决定，大小相近也需要保留用户数据。
dd if=/dev/zero of="$TEST_ROOT/Documents/keep.bin" bs=1048576 count=2 2>/dev/null
# WHAT: 在排除子树中生成也超过门槛的文件；HOW: 向 HGFiles/hidden.bin 写入两个相同大小的块；WHY: 其缺席应由排除规则导致，不能由文件太小造成。
dd if=/dev/zero of="$TEST_ROOT/HGFiles/hidden.bin" bs=1048576 count=2 2>/dev/null
# WHAT: 准备小于阈值的对照文件；HOW: 用 printf 写入几个字节的文本；WHY: 验证低占用文件不会与大文件一起输出。
printf 'small' >"$TEST_ROOT/Documents/small.bin"
# WHAT: 建立指向大文档的符号链接；HOW: 用 ln -s 新建 link.bin 指向 keep.bin；WHY: 同一目标不能通过符号链接被再次统计。
ln -s "$TEST_ROOT/Documents/keep.bin" "$TEST_ROOT/Documents/link.bin"

# L1 WHAT: 扫描重复指定的同一根目录并保存报告；HOW: 在命令替换里把同一个 --root 传两次；WHY: 验证扫描器会去重，报告中的文件数不翻倍。
# L2 WHAT: 为扫描设置排除路径与门槛；HOW: 传入 --exclude 指向 HGFiles 并将 --threshold-mb 设为 1；WHY: 让几个只有 2 MiB 的样本足以测试大小和路径过滤。
report="$(/bin/bash "$SCRIPT" --root "$TEST_ROOT" --root "$TEST_ROOT" \
    --exclude "$TEST_ROOT/HGFiles" --threshold-mb 1)"
# WHAT: 核对大缓存出现在报告中；HOW: 用通配符在报告中查找缓存文件的完整路径；WHY: 标准缓存目录内符合门槛的文件应能被发现。
[[ "$report" == *"$TEST_ROOT/Library/Caches/large.bin"* ]]
# WHAT: 核对大文档出现在报告中；HOW: 在同一输出中匹配 keep.bin 的完整路径；WHY: 用户也需要知道文档占用了多少空间。
[[ "$report" == *"$TEST_ROOT/Documents/keep.bin"* ]]
# WHAT: 核对小文件被大小条件过滤；HOW: 使用 != 与通配符要求报告不含 small.bin 的完整路径；WHY: 只列出达到扫描门槛的项目。
[[ "$report" != *"$TEST_ROOT/Documents/small.bin"* ]]
# WHAT: 核对指向大文件的链接未进入报告；HOW: 在输出中排除 link.bin 的完整路径；WHY: 扫描器应跳过链接，避免重复计算占用。
[[ "$report" != *"$TEST_ROOT/Documents/link.bin"* ]]
# WHAT: 核对排除子树内的大文件缺席；HOW: 检查报告不包含 HGFiles/hidden.bin 的完整路径；WHY: 指定排除后，目录内部符合大小条件的文件亦不得列出。
[[ "$report" != *"$TEST_ROOT/HGFiles/hidden.bin"* ]]
# WHAT: 核对报告中的结果总数；HOW: 匹配固定文案“共 2 个文件”；WHY: 可以发现重复根目录导致的重复行或漏掉入选项。
[[ "$report" == *"共 2 个文件"* ]]
# WHAT: 核对用户数据的保留提示；HOW: 在报告中匹配描述用途未确认的分类文案；WHY: 用户需要知道普通大文件应由人工判断用途。
[[ "$report" == *"用户或其他数据：用途不明，不能自动删除"* ]]
# WHAT: 核对扫描后两个入选的文件都在；HOW: 用 -f 分别检查缓存和文档样本并以 && 要求两者成功；WHY: 扫描只生成报告，磁盘上的文件应仍可访问。
[[ -f "$TEST_ROOT/Library/Caches/large.bin" && -f "$TEST_ROOT/Documents/keep.bin" ]]

# WHAT: 建立模拟废纸篓目录；HOW: 在 TEST_ROOT 下创建名为 .Trash 的目录；WHY: 验证已放入废纸篓的文件需要专门的分类说明。
mkdir -p "$TEST_ROOT/.Trash"
# WHAT: 创建足够大的废纸篓安装包；HOW: 将两个 1 MiB 的零填充块写入 installer.pkg；WHY: 按门槛扫描时必须能观察到该路径的类别。
dd if=/dev/zero of="$TEST_ROOT/.Trash/installer.pkg" bs=1048576 count=2 2>/dev/null
# WHAT: 单独扫描模拟废纸篓；HOW: 用 --root 将扫描范围限制为 .Trash 并通过命令替换捕获输出；WHY: 专测废纸篓路径的分类行为。
trash_report="$(/bin/bash "$SCRIPT" --root "$TEST_ROOT/.Trash" --threshold-mb 1)"
# WHAT: 核对废纸篓分类和操作提示；HOW: 匹配完整的“回收站文件”说明；WHY: 使用者应能识别已丢入废纸篓并可单项核实的文件。
[[ "$trash_report" == *"回收站文件：已移入回收站，可核实后单项永久删除"* ]]
# WHAT: 核对废纸篓扫描为只读；HOW: 用 -f 检查 installer.pkg 仍在；WHY: 收到可永久删除提示后文件应留待人工处理。
[[ -f "$TEST_ROOT/.Trash/installer.pkg" ]]

# WHAT: 准备能通过 find 大小筛选的大逻辑文件；HOW: dd 用 1 字节块、count=0 和 seek 产生逻辑长度 2 GiB 的稀疏文件；WHY: 无需写满真实磁盘即可让它进入容量格式化用例。
dd if=/dev/zero of="$TEST_ROOT/Documents/huge.bin" bs=1 count=0 seek=2147483648 2>/dev/null
# WHAT: 准备替代程序目录；HOW: 在测试根下创建 bin 子目录；WHY: 仅在本次扫描进程中覆盖 du，方便控制报告占用值。
mkdir -p "$TEST_ROOT/bin"
# L1 WHAT: 写入临时 du 替身；HOW: 用 cat 及带单引号的 DU 标记按原样写入脚本；WHY: 度量结果要固定，脚本中的 $2 留待调用时展开。
# L2 WHAT: 指定替身的解释器；HOW: 在生成文件首行写入系统 /bin/bash；WHY: 扫描器通过 PATH 直接运行 du 时由系统 Bash 执行这个测试替身。
# L3 WHAT: 模拟 1.5 GiB 磁盘占用；HOW: printf 输出 1572864 KiB、制表符和 du 收到的第二个参数即样本路径；WHY: 验证采用 GB 时小数点后三位能准确显示。
# L4 WHAT: 结束替身脚本文本；HOW: 用同名 DU 标记结束 cat 的输入；WHY: 后续 chmod 应由外层测试执行。
cat >"$TEST_ROOT/bin/du" <<'DU'
#!/bin/bash
printf '1572864\t%s\n' "$2"
DU
# WHAT: 允许测试进程直接执行临时 du；HOW: 用 chmod +x 为生成的文件添加执行位；WHY: PATH 查找命令时需要替身文件可执行。
chmod +x "$TEST_ROOT/bin/du"
# WHAT: 使用替身测量大文件并收集输出；HOW: 仅在单次调用前把临时 bin 加到 PATH 首位并设 200 MB 门槛；WHY: 让稀疏大文件使用可重复的占用值，排除小文档。
gb_report="$(PATH="$TEST_ROOT/bin:$PATH" /bin/bash "$SCRIPT" --root "$TEST_ROOT/Documents" --threshold-mb 200)"
# WHAT: 核对大文件报告中的 GB 精度；HOW: 匹配 1.500 GB、分隔符和 huge.bin 的连续文本；WHY: 证明 1.5 GiB 的模拟值以三位小数显示。
[[ "$gb_report" == *"1.500 GB | $TEST_ROOT/Documents/huge.bin"* ]]
# WHAT: 核对高门槛下结果只有一项；HOW: 搜索“共 1 个文件”的计数说明；WHY: 其它普通文档不应被这个容量格式用例误收录。
[[ "$gb_report" == *"共 1 个文件"* ]]

# WHAT: 验证扫描器拒绝不存在的目录；HOW: 在 if 中传入 /nonexistent 并将两路输出重定向到 /dev/null；WHY: 本例只需要判断参数校验的退出状态。
if /bin/bash "$SCRIPT" --root /nonexistent --threshold-mb 1 >/dev/null 2>&1; then
    # WHAT: 报告缺失扫描根被错误接受；HOW: 向标准错误写入描述缺失路径的提示；WHY: 让失败日志指出参数检查问题。
    echo "ERROR: missing scan root was accepted" >&2
    # WHAT: 返回不存在路径用例失败；HOW: 扫描器意外成功时立即以状态 1 退出；WHY: 不存在的根不能被静默当成没有大文件。
    exit 1
    # WHAT: 结束不存在路径的检查；HOW: 用 fi 关闭条件块；WHY: 成功拒绝后继续测试另一个根目录边界。
fi
# L1 WHAT: 验证系统根路径别名保护；HOW: 在条件里同时传入 /System 和合法测试根；WHY: 合法路径不能掩盖另一个需要拒绝的扫描根。
# L2 WHAT: 为系统根拒绝场景加入排除项；HOW: 指定排除 HGFiles 并将标准输出与标准错误丢弃；WHY: 仅检查能否拒绝可能绕开 APFS 目录排除的根路径组合。
if /bin/bash "$SCRIPT" --root /System --root "$TEST_ROOT" \
    --exclude "$TEST_ROOT/HGFiles" --threshold-mb 1 >/dev/null 2>&1; then
    # WHAT: 报告 /System 意外通过校验；HOW: 在标准错误中明确打印受影响的系统目录；WHY: 运行者可识别排除项与扫描根组合的失败。
    echo "ERROR: alias-prone /System was accepted despite exclusion" >&2
    # WHAT: 向调用者返回系统根用例失败；HOW: 调用 exit 1 并触发临时目录清理；WHY: 系统根不安全时不得结束于通过状态。
    exit 1
    # WHAT: 结束根目录别名检查；HOW: 用 fi 关闭意外成功的分支；WHY: 按预期拒绝后可给出完整测试的通过提示。
fi
# WHAT: 输出文件扫描测试的通过提示；HOW: 用 echo 打印固定的 PASS 行；WHY: 读者能确认大小、分类、只读性和参数拒绝用例均已执行。
echo "PASS: isolated large-file scanner, safe read-only scan and invalid root."
