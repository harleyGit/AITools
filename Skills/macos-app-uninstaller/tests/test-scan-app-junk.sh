#!/usr/bin/env bash
# WHAT: 指定此测试的解释器；HOW: 让 env 从 PATH 查找 bash；WHY: 测试的函数和 [[ ]] 条件使用 Bash 语法。
# WHAT: 启用失败和未定义变量检查；HOW: set -e 在普通命令失败时退出，-u 阻止读取未赋值变量；WHY: 夹具创建或断言失败后应立即停止。
set -eu

# WHAT: 定位技能根目录；HOW: 从 $0 取得测试文件的目录，向上一层并用 pwd -P 取物理路径；WHY: 从其他工作目录调用测试也能找到同一套脚本。
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# WHAT: 记录待测应用垃圾扫描器；HOW: 把根目录和新版脚本名拼成绝对路径；WHY: 测试应调用同一技能目录下的扫描器。
SCRIPT="$ROOT/scripts/scan-app-junk.sh"
# WHAT: 创建独立测试目录；HOW: mktemp -d 在 TMPDIR 或默认的 /private/tmp 下生成唯一目录；WHY: 每次运行都用新样本，避免接触真实主目录。
TEST_ROOT="$(mktemp -d "${TMPDIR:-/private/tmp}/app-junk-test.XXXXXX")"
# WHAT: 注册临时目录清理；HOW: 在 EXIT 时让 rm -rf 递归删除本次 mktemp 创建的目录，并用 -- 结束选项；WHY: 测试失败退出时也能回收模拟数据。
trap 'rm -rf -- "$TEST_ROOT"' EXIT
# WHAT: 设置模拟用户主目录；HOW: 在 TEST_ROOT 下取 home 子路径；WHY: 扫描人造缓存、日志与下载文件需要统一的数据根。
HOME_DIR="$TEST_ROOT/home"
# WHAT: 设置模拟应用索引根；HOW: 将 Applications 目录放在 TEST_ROOT 下；WHY: 只用测试应用判断数据归属，避免受机器已安装软件影响。
APP_DIR="$TEST_ROOT/Applications"
# L1 WHAT: 创建主应用包目录；HOW: 用 mkdir -p 一并创建 Example.app 及 Contents 父子目录；WHY: 后面要写入可供扫描器读取的应用标识。
# L2 WHAT: 创建嵌入式扩展目录；HOW: 在 PlugIns 下准备 Helper.appex 的 Contents；WHY: 测试扫描器能识别子 Bundle 的数据归属。
# L3 WHAT: 准备用户缓存与日志目录；HOW: 追加模拟 Library 下的两个标准目录作为 mkdir 参数；WHY: 让扫描器命中与 macOS 用户目录相同的布局。
# L4 WHAT: 准备应用数据和下载目录；HOW: 追加带空格的 Application Support 路径及 Downloads，并分别加引号；WHY: 后续用这些位置区分持久数据与安装包。
mkdir -p "$APP_DIR/Example.app/Contents" \
    "$APP_DIR/Example.app/Contents/PlugIns/Helper.appex/Contents" \
    "$HOME_DIR/Library/Caches" "$HOME_DIR/Library/Logs" \
    "$HOME_DIR/Library/Application Support" "$HOME_DIR/Downloads"

# L1 WHAT: 生成主应用的 Info.plist；HOW: 用 cat 将带引号的 PLIST 文本写入应用包；WHY: 固定输入不做 Shell 展开，便于稳定识别主应用。
# L2 WHAT: 声明 XML 版本及字符编码；HOW: 在开头写 XML 1.0 的 UTF-8 声明；WHY: 让 plist 解析器按应用包常用的文本格式读取样本。
# L3 WHAT: 声明 plist 文档类型；HOW: 使用 Apple 的标准公开标识和 DTD 地址；WHY: 让测试样本具备标准应用 plist 的结构。
# L4 WHAT: 写入主应用的 Bundle ID；HOW: 在 plist 字典的 CFBundleIdentifier 键下存入 com.example.active；WHY: 让索引将主应用的数据标记为有归属。
# L5 WHAT: 结束主应用的 plist 文本；HOW: 在行首写与起始标记一致的 PLIST；WHY: 随后的扩展元数据需要写到另一个文件。
cat >"$APP_DIR/Example.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.active</string></dict></plist>
PLIST
# L1 WHAT: 生成嵌入式扩展的 Info.plist；HOW: 将另一段 PLIST 原文写入 Helper.appex 的 Contents；WHY: 扩展需要有可独立索引的身份。
# L2 WHAT: 声明扩展元数据的编码；HOW: 用 XML 1.0 声明指定 UTF-8；WHY: 系统工具应能像读取主应用一样读取扩展样本。
# L3 WHAT: 描述扩展元数据类型；HOW: 使用与主应用相同的 Apple plist DTD 声明；WHY: 仅用包的位置和标识区分两个样本，避免引入格式差异。
# L4 WHAT: 写入扩展的 Bundle ID；HOW: 给 CFBundleIdentifier 键赋值 com.example.helper；WHY: 让测试能单独核对扩展的数据是否受保护。
# L5 WHAT: 结束扩展的 plist 文本；HOW: 以独占一行的 PLIST 收束 cat 的输入；WHY: 后面的路径定义须作为 Shell 语句执行。
cat >"$APP_DIR/Example.app/Contents/PlugIns/Helper.appex/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.helper</string></dict></plist>
PLIST
# WHAT: 标记旧普通缓存的路径；HOW: 在模拟用户的 Library/Caches 下指定 com.example.old；WHY: 用它验证满足时间条件的正常清理。
OLD_CACHE="$HOME_DIR/Library/Caches/com.example.old"
# WHAT: 标记近期普通缓存的路径；HOW: 在同一缓存目录选用 com.example.recent；WHY: 同类型的新旧样本可单独验证 --days 的影响。
RECENT_CACHE="$HOME_DIR/Library/Caches/com.example.recent"
# WHAT: 标记主应用的数据路径；HOW: 在 Application Support 下使用主应用的 Bundle ID 作为文件名；WHY: 查明索引已匹配的持久数据是否会从候选中排除。
ACTIVE_DATA="$HOME_DIR/Library/Application Support/com.example.active"
# WHAT: 标记嵌入式扩展的数据路径；HOW: 用另一个 Bundle ID 命名 Application Support 下的样本；WHY: 可独立验证子 Bundle 的数据保护。
HELPER_DATA="$HOME_DIR/Library/Application Support/com.example.helper"
# WHAT: 标记未匹配索引的数据路径；HOW: 使用两个 plist 均未声明的 com.example.uninstalled；WHY: 未确认归属的数据应交由人工核实。
OLD_DATA="$HOME_DIR/Library/Application Support/com.example.uninstalled"
# WHAT: 标记下载的安装包路径；HOW: 在模拟 Downloads 下指定 Example.dmg；WHY: 文件扩展名和位置应让扫描器识别为需核实的安装包。
INSTALLER="$HOME_DIR/Downloads/Example.dmg"
# WHAT: 标记符号链接的目标文件；HOW: 将它置于 TEST_ROOT 下且在模拟主目录之外；WHY: 可以检查扫描及删除是否越出指定主目录。
OUTSIDE="$TEST_ROOT/important"
# WHAT: 标记需要核实的开发依赖缓存；HOW: 在用户缓存下选用 CocoaPods 作为测试文件名；WHY: 用已知高风险名称验证它不会作为普通缓存自动删除。
REVIEW="$HOME_DIR/Library/Caches/CocoaPods"
# WHAT: 写入普通旧缓存样本；HOW: 用 printf 将短文本重定向到 OLD_CACHE；WHY: 扫描要有实际文件可统计，后面再回设修改时间。
printf 'old' >"$OLD_CACHE"
# WHAT: 写入近期缓存样本；HOW: 创建文件并保留当前时间；WHY: 验证近 30 天内的普通缓存不会出现在有时间限制的结果里。
printf 'recent' >"$RECENT_CACHE"
# WHAT: 填充主应用的持久数据；HOW: 将短文本写入以应用 ID 命名的文件；WHY: 用可读的普通文件断言清理过程中它仍存在。
printf 'active' >"$ACTIVE_DATA"
# WHAT: 填充扩展的持久数据；HOW: 将文本写到以辅助组件 ID 命名的样本；WHY: 后面可检验扫描器是否把扩展误判为未匹配应用。
printf 'helper' >"$HELPER_DATA"
# WHAT: 填充未匹配索引的数据文件；HOW: 把 data 写到 OLD_DATA；WHY: 测试人工核实和无人值守拒绝都针对实际存在的路径。
printf 'data' >"$OLD_DATA"
# WHAT: 填充模拟 DMG；HOW: 创建以 .dmg 结尾的短文本文件；WHY: 测试只关心文件位置和名称，无需挂载真实安装包。
printf 'installer' >"$INSTALLER"
# WHAT: 创建指向主目录外部的链接目标；HOW: 向 OUTSIDE 写入 keep；WHY: 若清理误跟随链接，检查文件存在时会失败。
printf 'keep' >"$OUTSIDE"
# WHAT: 填充需要人工核实的缓存；HOW: 将短文本写到名为 CocoaPods 的缓存样本；WHY: 无需真实依赖文件也能验证高风险名称的保护规则。
printf 'offline dependency cache' >"$REVIEW"
# WHAT: 模拟缓存目录中的符号链接；HOW: 用 ln -s 将 com.example.link 指向 OUTSIDE；WHY: 正常扫描应跳过链接入口，避免将外部文件当作可清理项。
ln -s "$OUTSIDE" "$HOME_DIR/Library/Caches/com.example.link"
# WHAT: 将需要参与旧文件扫描的样本设为历史时间；HOW: touch -t 给列出的五个路径设置 2020 年 1 月 1 日的时间戳；WHY: 对照组和候选项都应有足够的年龄来考察索引、类型及时间过滤。
touch -t 202001010000 "$OLD_CACHE" "$ACTIVE_DATA" "$HELPER_DATA" "$OLD_DATA" "$INSTALLER"

# WHAT: 定义隔离扫描的调用入口；HOW: 用函数统一传递模拟主目录和应用根，调用方只提供本轮选项；WHY: 每个用例都会限制在同一测试夹具内。
scan() {
    # WHAT: 运行扫描器并传入本轮选项；HOW: 用系统 Bash 调用脚本并以 "$@" 保留每个参数边界；WHY: 含空格的路径和选项值应原样送入解析器。
    /bin/bash "$SCRIPT" --home "$HOME_DIR" --app-root "$APP_DIR" "$@"
    # WHAT: 结束调用函数；HOW: 闭合函数体并保留最后一条命令的退出状态；WHY: 后续用例据此判定脚本是否接受清理请求。
}

# WHAT: 获取按 30 天未更新条件筛选的预览；HOW: 用命令替换保存带 --days 30 的扫描报告；WHY: 后面可以对同一份输出核对哪些旧项目入选、哪些近期项目保留。
report="$(scan --days 30)"
# WHAT: 核对旧普通缓存进入预览；HOW: 在报告中以通配符包含匹配 OLD_CACHE 的完整路径；WHY: 确认年龄超过门槛的缓存可被发现。
[[ "$report" == *"$OLD_CACHE"* ]]
# WHAT: 核对预览显示未匹配索引的旧数据；HOW: 搜索 OLD_DATA 的完整路径；WHY: 用户仍需看到可供排查的持久数据线索。
[[ "$report" == *"$OLD_DATA"* ]]
# WHAT: 核对未匹配数据带有待核实说明；HOW: 在报告中要求分类标签出现在 OLD_DATA 之前；WHY: 无索引匹配时应提醒用户尚不能确定应用已卸载。
[[ "$report" == *"[待核实应用数据（未匹配应用索引，不代表已卸载）]"*"$OLD_DATA"* ]]
# WHAT: 核对旧 DMG 在报告中可见；HOW: 用 INSTALLER 的完整路径匹配扫描结果；WHY: 下载目录中的安装包应可以供用户核实。
[[ "$report" == *"$INSTALLER"* ]]
# WHAT: 核对开发依赖缓存被提示人工核实；HOW: 断言重要缓存分类标签和 REVIEW 路径按顺序出现；WHY: 离线依赖缓存的清理需要与普通缓存分开处理。
[[ "$report" == *"[重要或大体积缓存/诊断（需人工核实）]"*"$REVIEW"* ]]
# WHAT: 核对已安装主应用的数据不进候选；HOW: 用 != 和通配符排除 ACTIVE_DATA 的完整路径；WHY: 已识别归属的持久数据应留给正在使用的应用。
[[ "$report" != *"$ACTIVE_DATA"* ]]
# WHAT: 核对已安装扩展的数据不进候选；HOW: 检查报告未出现 HELPER_DATA 的完整路径；WHY: 归属索引应包含应用包里的 .appex。
[[ "$report" != *"$HELPER_DATA"* ]]
# WHAT: 核对近期缓存不在按天筛选的预览中；HOW: 检查 RECENT_CACHE 的完整路径未出现；WHY: 相同目录下近期更新的普通缓存尚未达到筛选门槛。
[[ "$report" != *"$RECENT_CACHE"* ]]
# WHAT: 核对缓存软链接未入报告；HOW: 搜索整个输出并要求不存在链接名 com.example.link；WHY: 即使链接位于标准目录也不应将目标当作缓存。
[[ "$report" != *"com.example.link"* ]]
# WHAT: 核对预览未删除旧缓存；HOW: 用 -f 检查 OLD_CACHE 仍解析到普通文件；WHY: 列出可清理项时需要保留原数据。
[[ -f "$OLD_CACHE" ]]
# WHAT: 核对报告为旧缓存显示占用单位；HOW: 匹配 MB、分隔符和完整路径的连续文本；WHY: 用户应能从候选行看到文件大小的单位。
[[ "$report" == *"MB | $OLD_CACHE"* ]]

# WHAT: 对旧普通缓存执行非交互清理；HOW: 同时传入 --days 30、--execute 与 --yes，并将输出写入夹具；WHY: 验证按天筛选的候选能实际删除。
scan --days 30 --execute --yes >"$TEST_ROOT/output"
# WHAT: 核对被选中的旧缓存已移除；HOW: 用 ! -e 检查缓存路径不存在；WHY: 成功退出也必须对应文件系统上的清理结果。
[[ ! -e "$OLD_CACHE" ]]
# WHAT: 核对未授权的数据与近期缓存仍在；HOW: 用 && 连接五个 -f 检查，使每个路径都必须存在；WHY: 普通按天清理只应处理满足年龄条件的低风险项。
[[ -f "$RECENT_CACHE" && -f "$ACTIVE_DATA" && -f "$OLD_DATA" && -f "$INSTALLER" && -f "$REVIEW" ]]
# WHAT: 核对主目录之外的链接目标仍在；HOW: 检查 OUTSIDE 仍解析到普通文件；WHY: 正常清理只能影响扫描范围内的候选。
[[ -f "$OUTSIDE" ]]

# WHAT: 在不限天数时单项清理近期缓存；HOW: 省略 --days，使用 --select 指定 RECENT_CACHE 和 --yes 确认；WHY: 普通缓存即使刚更新也应能按指定路径处理。
scan --execute --yes --select "$RECENT_CACHE" >"$TEST_ROOT/output"
# WHAT: 核对近期缓存按选项删除；HOW: 对 RECENT_CACHE 执行 ! -e 检查；WHY: 不传 --days 时不应沿用前一次的 30 天筛选条件。
[[ ! -e "$RECENT_CACHE" ]]
# WHAT: 核对单选其它缓存未影响受保护的数据；HOW: 用 && 要求 OLD_DATA 和 REVIEW 都仍解析到普通文件；WHY: 不限时间依旧需要遵守显式选择及数据保护边界。
[[ -f "$OLD_DATA" && -f "$REVIEW" ]]

# WHAT: 验证高风险缓存拒绝普通确认方式；HOW: 在 if 条件中试用 --yes 和 --select，收集两类输出；WHY: 若返回成功，测试应独立报告缺少人工核实入口的问题。
if scan --execute --yes --select "$REVIEW" >"$TEST_ROOT/output" 2>&1; then
    # WHAT: 报告高风险缓存请求意外获准；HOW: 用 >&2 将失败说明写到标准错误；WHY: 测试输出应说明是哪一种清理越过了权限边界。
    echo "ERROR: high-risk cache was accepted without explicit review" >&2
    # WHAT: 将意外接受标记为测试失败；HOW: 使用 exit 1 返回非零状态；WHY: 退出状态让自动运行器能识别清理保护失败。
    exit 1
    # WHAT: 结束高风险缓存拒绝检查；HOW: 用 fi 闭合只在意外成功时执行的分支；WHY: 得到预期拒绝后仍应继续测试其他限制。
fi

# WHAT: 验证持久数据不会被无人值守删除；HOW: 在条件中用 --include-data 和 --select 选中 OLD_DATA，并传 --yes 尝试执行；WHY: 数据即使可见也需要更明确的人工确认。
if scan --execute --yes --include-data --select "$OLD_DATA" >"$TEST_ROOT/output" 2>&1; then
    # WHAT: 报告无人值守数据删除意外获准；HOW: 将对应错误写到标准错误；WHY: 失败时可以分辨是数据确认条件失效。
    echo "ERROR: unattended data deletion was accepted" >&2
    # WHAT: 返回持久数据测试失败；HOW: 在扫描器意外返回成功时以状态 1 退出；WHY: 拒绝用户数据删除是本用例的验收条件。
    exit 1
    # WHAT: 关闭持久数据拒绝分支；HOW: 用 fi 结束条件；WHY: 预期的非零状态已经在 if 中消化，可继续验证安装包。
fi
# WHAT: 验证下载的安装包需要交互确认；HOW: 用 --include-downloads 和 --select 指定模拟 DMG，并把输出重定向到测试目录；WHY: 非交互调用不应删除已选中的下载文件。
if scan --execute --include-downloads --select "$INSTALLER" >"$TEST_ROOT/output" 2>&1; then
    # WHAT: 报告安装包删除意外获准；HOW: 用 echo 向标准错误输出该场景；WHY: 调试时可立即定位未要求人工确认的选项。
    echo "ERROR: unattended installer deletion was accepted" >&2
    # WHAT: 以失败状态结束安装包用例；HOW: 执行 exit 1；WHY: 如果卸载保护失效，测试不能抵达通过提示。
    exit 1
    # WHAT: 关闭安装包拒绝分支；HOW: 用 fi 结束条件并继续执行后置断言；WHY: 还要核对刚才被拒绝的操作确实没有移除文件。
fi
# WHAT: 核对两类需确认的文件均保留；HOW: 连续使用 -f 检查 OLD_DATA 和 INSTALLER；WHY: 拒绝请求的退出码之外，还需要验证磁盘状态未被提前修改。
[[ -f "$OLD_DATA" && -f "$INSTALLER" ]]
# WHAT: 输出本测试的通过提示；HOW: 用 echo 打印固定的 PASS 行；WHY: 运行者能确认扫描、筛选、删除和拒绝路径都执行至结尾。
echo "PASS: shell scanner, optional days, safe execution and review gates."
