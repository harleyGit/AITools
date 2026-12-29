#!/usr/bin/env bash
# WHAT: 指定此测试的解释器；HOW: 让 env 从 PATH 查找 bash；WHY: 测试使用 Bash 函数、[[ ]] 和 Bash 特有的字符串写法。
# WHAT: 启用失败及未定义变量检查；HOW: set -e 在普通命令失败时退出，-u 禁止读取未赋值的变量；WHY: 夹具准备不全时应停止后续卸载检查。
set -eu

# WHAT: 确定技能根目录；HOW: 从 $0 的目录向上一级，再由 pwd -P 取得物理路径；WHY: 不论从哪里启动测试，都能找到配套脚本。
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# WHAT: 指定待测卸载脚本；HOW: 用技能根目录和新版脚本名组成绝对路径；WHY: 每个用例都应运行当前技能目录内的实现。
SCRIPT="$ROOT/scripts/uninstall-macos-app.sh"
# WHAT: 取得真实临时目录路径；HOW: 进入 TMPDIR 或 /private/tmp 并用 pwd -P 展开路径中的符号链接；WHY: 卸载器要求处理夹具中的物理路径。
TEMP_DIR="$(cd "${TMPDIR:-/private/tmp}" && pwd -P)"
# WHAT: 创建唯一的卸载测试根；HOW: 在临时目录中用 mktemp -d 替换模板里的随机部分；WHY: 将所有允许修改的样本隔离在本轮专用目录。
TEST_ROOT="$(mktemp -d "$TEMP_DIR/app-uninstaller-test.XXXXXX")"
# WHAT: 登记退出时回收夹具；HOW: 用 trap 将 rm -rf 绑定到 EXIT 并用 -- 结束选项；WHY: 无论测试通过还是提前失败，只需清理本轮创建的目录。
trap 'rm -rf -- "$TEST_ROOT"' EXIT
# WHAT: 记录模拟主目录路径；HOW: 将 home 放在本轮测试根下；WHY: 用户级卸载目标应与实际主目录隔开。
HOME_DIR="$TEST_ROOT/home"
# WHAT: 记录模拟系统根路径；HOW: 在测试根中单独设置 system 子目录；WHY: 系统级应用及启动项的测试都应重定向到夹具。
SYSTEM_DIR="$TEST_ROOT/system"
# WHAT: 记录模拟的用户资源库；HOW: 将 Library 接在 HOME_DIR 后面；WHY: 后面可复用同一前缀构造各类标准残留路径。
LIBRARY="$HOME_DIR/Library"
# WHAT: 记录 CC Switch 的专属数据目录；HOW: 在模拟用户目录下使用 .cc-switch；WHY: 默认卸载规则还需要覆盖不以 Bundle ID 命名的隐藏目录。
DATA="$HOME_DIR/.cc-switch"
# WHAT: 设置已知 CC Switch 应用标识；HOW: 将 com.ccswitch.desktop 保存为 ID；WHY: 让夹具名称和卸载器内置规则针对相同身份。
ID="com.ccswitch.desktop"
# WHAT: 构造相似的另一应用标识；HOW: 在精确 ID 末尾追加 .other；WHY: 验证同前缀条目仍会被视为独立应用。
OTHER_ID="$ID.other"
# WHAT: 标记 CC Switch 的支持目录；HOW: 将精确 ID 放在带空格的 Application Support 路径下；WHY: 覆盖需要正确保留路径边界的用户残留。
SUPPORT="$LIBRARY/Application Support/$ID"
# WHAT: 标记 CC Switch 的用户偏好项；HOW: 在 Preferences 中拼接 Bundle ID 和 .plist；WHY: 可核对默认清理同时处理标准偏好文件。
PREF="$LIBRARY/Preferences/$ID.plist"
# WHAT: 标记按 Bundle ID 保存的 WebKit 数据；HOW: 在用户 Library 的 WebKit 目录下拼接 ID；WHY: 让残留回归检查覆盖应用的浏览组件数据。
WEBKIT="$LIBRARY/WebKit/$ID"
# WHAT: 标记待清理的系统启动项；HOW: 将 LaunchDaemons 文件定在模拟系统根下并按 ID 命名；WHY: 用可写夹具验证系统匹配规则。
AGENT="$SYSTEM_DIR/Library/LaunchDaemons/$ID.plist"
# WHAT: 标记一份应用诊断报告；HOW: 用含应用短名和时间的 .ips 文件名模拟崩溃报告；WHY: 验证规则能处理并非直接按 Bundle ID 命名的诊断文件。
REPORT="$LIBRARY/Logs/DiagnosticReports/cc-switch-2026-12-01-123456.ips"
# WHAT: 标记当前主机的偏好样本；HOW: 在 ByHost 内用 Bundle ID 和固定 UUID 组成 .plist 名称；WHY: 验证常见的按主机命名方式也能识别。
BYHOST="$LIBRARY/Preferences/ByHost/$ID.01234567-89ab-cdef-0123-456789abcdef.plist"
# WHAT: 标记链接边界之外的模拟数据目录；HOW: 将 important 放在模拟用户及系统根之外的测试根下；WHY: 可以观察卸载是否误跟随链接访问范围外的数据。
OUTSIDE="$TEST_ROOT/important"

# L1 WHAT: 准备专属数据、支持目录及 WebKit 缓存树；HOW: 用 mkdir -p 同时补齐各目录的父层；WHY: 覆盖卸载器处理整目录与多种残留路径的行为。
# L2 WHAT: 创建目标和相似应用的缓存目录及日志父目录；HOW: 用精确 ID 和 OTHER_ID 分别命名缓存项；WHY: 后面可核对相似的缓存名不会导致误删。
# L3 WHAT: 创建按主机偏好和保存状态的目录；HOW: 补齐 ByHost 并建立按 Bundle ID 命名的 .savedState；WHY: 为使用不同命名布局的残留提供样本。
# L4 WHAT: 创建模拟用户应用根和应保留的目录；HOW: 加入 Applications、两个工具配置目录以及普通 cc-switch 目录；WHY: 候选应用和同名文档须保持明确区分。
# L5 WHAT: 创建模拟系统应用根、后台项和外部数据目录；HOW: 追加 SYSTEM_DIR 下的两个路径与 OUTSIDE；WHY: 后续系统级匹配和符号链接检查都可在夹具内进行。
mkdir -p "$DATA/logs" "$DATA/backups" "$SUPPORT" "$WEBKIT" \
    "$LIBRARY/Caches/$ID" "$LIBRARY/Caches/$OTHER_ID" "$LIBRARY/Logs/DiagnosticReports" \
    "$LIBRARY/Preferences/ByHost" "$LIBRARY/Saved Application State/$ID.savedState" \
    "$HOME_DIR/Applications" "$HOME_DIR/.codex" "$HOME_DIR/.claude" "$HOME_DIR/cc-switch" \
    "$SYSTEM_DIR/Applications" "$SYSTEM_DIR/Library/LaunchDaemons" "$OUTSIDE"
# L1 WHAT: 创建应用日志、数据库和备份样本；HOW: 用 touch 在夹具中生成空文件；WHY: 持久数据可先在预览中保留，再随专属目录整体移除。
# L2 WHAT: 添加两种偏好样本和诊断报告；HOW: 向同一个 touch 传入已准备的用户 Library 路径；WHY: 可同时验证已知残留和其他应用偏好的删除边界。
# L3 WHAT: 创建正确和相似 ID 的后台启动项；HOW: 给模拟系统 LaunchDaemons 下的两个文件名建空文件；WHY: 精确匹配应只清理目标应用的启动项。
# L4 WHAT: 创建其他工具配置和同名文档；HOW: 在保留目录下加入 document、config.toml 和 settings.json；WHY: 可以验证分类清理没有误删用户的其他数据。
touch "$DATA/logs/current.log" "$DATA/cc-switch.db" "$DATA/backups/backup" \
    "$PREF" "$BYHOST" "$LIBRARY/Preferences/$OTHER_ID.plist" "$REPORT" \
    "$AGENT" "$SYSTEM_DIR/Library/LaunchDaemons/$OTHER_ID.plist" \
    "$HOME_DIR/cc-switch/document" "$HOME_DIR/.codex/config.toml" "$HOME_DIR/.claude/settings.json"
# WHAT: 准备链接目标目录与容器父目录；HOW: 用 mkdir -p 在 OUTSIDE 下创建 ID 子目录，并在用户 Library 中创建 Containers；WHY: 接下来要分别测试父路径和末级目标为链接的情况。
mkdir -p "$OUTSIDE/$ID" "$LIBRARY/Containers"
# WHAT: 创建应由链接边界保护的文件；HOW: 在外部 ID 目录中用 touch 建立 document；WHY: 若意外清理外部数据，可通过这个文件检测到。
touch "$OUTSIDE/$ID/document"
# WHAT: 模拟标准残留父目录被迁移；HOW: 用 ln -s 让整个 HTTPStorages 指向 OUTSIDE；WHY: 卸载器不能通过候选路径的父级链接离开用户根。
ln -s "$OUTSIDE" "$LIBRARY/HTTPStorages"
# WHAT: 模拟具体容器被迁移；HOW: 将 Containers 内的精确 ID 项链接到夹具外部区域的同名目录；WHY: 即使最后一段符合 Bundle ID，也不能删除其链接目标。
ln -s "$OUTSIDE/$ID" "$LIBRARY/Containers/$ID"

# WHAT: 定义调用卸载脚本的共同入口；HOW: 将环境设置和透传参数封装到 run；WHY: 所有用例都应遵循同样的隔离条件。
run() {
    # WHAT: 在隔离根内运行当前用例；HOW: 明确指定测试用户和系统目录，传入 --yes 并关闭标准输入；WHY: 仅对临时夹具授权非交互执行，预览仍由 --dry-run 控制。
    TARGET_USER_HOME="$HOME_DIR" TARGET_SYSTEM_ROOT="$SYSTEM_DIR" /bin/bash "$SCRIPT" --yes "$@" </dev/null
    # WHAT: 结束隔离调用；HOW: 闭合函数体，将最后一条命令的退出状态作为返回值；WHY: 预期拒绝的用例需要读取卸载器的真实状态。
}
# WHAT: 定义统一的断言失败入口；HOW: 用 fail 接收失败说明并退出；WHY: 每个自定义断言都能报告具体错误。
fail() {
    # WHAT: 输出测试失败的诊断；HOW: 用 printf 安全地打印接收到的文字并重定向到标准错误；WHY: 诊断与被测脚本的报告分开，路径中的符号也不作为格式解释。
    printf 'FAIL: %s\n' "$*" >&2
    # WHAT: 将断言失败传给调用方；HOW: 使用 exit 1 以非零状态结束整个测试；WHY: 即使是显式错误处理也应触发退出清理并让运行器发现失败。
    exit 1
    # WHAT: 封闭失败处理函数；HOW: 用右花括号结束定义；WHY: 下面的断言函数可以分别调用同一失败入口。
}
# WHAT: 定义检查路径彻底消失的断言；HOW: 提供可接收任意多个路径的 assert_absent；WHY: 默认及选择性清理都需要逐项核对磁盘状态。
assert_absent() {
    # WHAT: 声明单个被检查路径变量；HOW: 用 local 把 path 限制在当前函数；WHY: 循环读取路径时不影响调用方同名变量。
    local path
    # WHAT: 检查调用者传入的每个路径；HOW: 用 for 和 "$@" 按参数遍历，并保留含空格路径；WHY: 像 Application Support 这样的样本也必须单独检查。
    for path in "$@"; do
        # WHAT: 断言路径及符号链接都已不存在；HOW: 合用 ! -e 和 ! -L，任一条件失败就调用 fail；WHY: 悬空链接不满足 -e，却仍是未清理的目录项。
        [[ ! -e "$path" && ! -L "$path" ]] || fail "残留未删除：$path"
        # WHAT: 完成本轮路径断言；HOW: 用 done 关闭循环体；WHY: 每个传入路径都需要满足相同的缺失条件。
    done
    # WHAT: 结束缺失断言函数；HOW: 闭合函数定义；WHY: 后续用例可复用它检查不同组的卸载目标。
}
# WHAT: 定义应拒绝输入的断言；HOW: 让 expect_failure 接收预期错误片段及运行参数；WHY: 参数错误或残留阻塞应同时有准确退出状态和诊断。
expect_failure() {
    # WHAT: 保存期待的诊断片段及待填充的输出；HOW: 将首个参数复制到局部变量 expected，同时声明 output；WHY: 既保留断言所需文本又不影响其他用例。
    local expected="$1" output
    # WHAT: 从卸载参数中移除诊断预期；HOW: 用 shift 将第二个参数移到第一位；WHY: 脚本只应接收到本轮需要测试的命令行参数。
    shift
    # WHAT: 捕获拒绝用例的两路输出；HOW: 在 if 的条件里调用 run，并用 2>&1 合并标准错误；WHY: 预期的非零状态必须可被检查，在这里不会触发 set -e 提前退出。
    if output="$(run "$@" 2>&1)"; then
        # WHAT: 报告本应拒绝的参数被接受；HOW: 若命令退出码为零则调用 fail 并打印请求参数；WHY: 错误场景不能被当作卸载成功。
        fail "不应接受参数：$*"
        # WHAT: 结束意外成功分支；HOW: 用 fi 闭合条件；WHY: 被拒绝后仍应核对错误发生的具体原因。
    fi
    # WHAT: 断言输出包含预期诊断；HOW: 将 expected 引用为字面量并用两侧通配符匹配 output；WHY: 任意失败码不足以证明触发了正确的防护条件。
    [[ "$output" == *"$expected"* ]] || fail "未输出预期提示：$output"
    # WHAT: 结束预期失败断言；HOW: 闭合函数体；WHY: 每次调用都能独立使用自己的参数和诊断结果。
}
# WHAT: 定义生成应用包元数据的夹具函数；HOW: 让 write_plist 接收目标路径和 Bundle ID；WHY: 所有模拟应用和扩展都需要可被 macOS 工具读取的标识。
write_plist() {
    # WHAT: 补齐元数据文件的父目录；HOW: 用 ${1%/*} 移除目标文件名，再以 mkdir -p 建立其父路径；WHY: 嵌套应用和辅助组件也能直接准备完整布局。
    mkdir -p "${1%/*}"
    # L1 WHAT: 生成指定应用或扩展的元数据；HOW: 用 cat 和未引用的 PLIST 标记将下方文本写到第一个参数；WHY: 第二个参数需要在写文件时展开成对应的 ID。
    # L2 WHAT: 声明 XML 版本和编码；HOW: 使用 XML 1.0 的 UTF-8 声明；WHY: 让测试样本符合 macOS 属性列表解析器的文本布局。
    # L3 WHAT: 声明属性列表的文档类型；HOW: 使用 Apple plist 的标准公开标识和 DTD 地址；WHY: 让最小样本有与实际应用一致的结构声明。
    # L4 WHAT: 写入调用者提供的 Bundle ID；HOW: 将 $2 展开为 CFBundleIdentifier 字符串键的值；WHY: 同一函数可生成正常、相似及冲突标识的应用包。
    # L5 WHAT: 结束 XML 夹具文本；HOW: 在行首写单独的 PLIST 标记；WHY: 后面的函数结束符应由 Bash 解析，不能写入文件。
    cat >"$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>$2</string></dict></plist>
PLIST
    # WHAT: 结束元数据生成函数；HOW: 使用右花括号闭合函数体；WHY: 其后的 expect_failure 等调用都属于测试主体。
}

# WHAT: 验证未知应用名被拒绝；HOW: 提交不在模拟应用根及内置列表中的名称并检查诊断；WHY: 缺少身份依据时不能猜测要清理的残留。
expect_failure "unknown-app。已卸载的软件" "unknown-app"
# WHAT: 验证 Bundle ID 不得包含通配符；HOW: 用单引号传入字面值 com.example.*；WHY: ID 必须指向一个精确的软件，避免跨应用匹配。
expect_failure "有效的 Bundle ID" --bundle-id 'com.example.*'
# WHAT: 验证系统应用 ID 受保护；HOW: 用 --bundle-id 指定 Finder 并检查系统应用诊断；WHY: 系统应用不应成为普通卸载的目标。
expect_failure "系统应用" --bundle-id com.apple.finder
# WHAT: 验证不存在的应用包路径被拒绝；HOW: 用一个不存在的绝对 .app 路径并核对已卸载时的提示；WHY: 路径输入不能被当成已验证的残留归属。
expect_failure "Fake.app。已经卸载时" "/not-installed/Fake.app"

# WHAT: 预览已卸载的 CC Switch；HOW: 用 --dry-run 和已知别名调用夹具并捕获标准输出与错误；WHY: 在删除之前核对无应用包时的清理计划。
report="$(run --dry-run cc-switch 2>&1)"
# WHAT: 核对识别出的模式和应用标识；HOW: 同时匹配仅处理残留提示和正确的 Bundle ID；WHY: 别名能否使用必须以应用身份匹配为准。
[[ "$report" == *"仅处理残留"* && "$report" == *"Bundle ID：$ID"* ]] || fail "未识别已卸载的 CC Switch"
# L1 WHAT: 核对预览包含完整专属目录和持久数据；HOW: 对数据根路径追加换行作精确匹配，再检查偏好文件和系统启动项两种分类；WHY: 默认范围应覆盖整目录而不只列其子项目。
# L2 WHAT: 报告任一预览条件不符合；HOW: 在上一行的 || 后调用 fail；WHY: 运行者能定位到预览遗漏了专属目录或其他已识别数据。
[[ "$report" == *"[用户] $DATA"$'\n'* && "$report" == *"[用户] $PREF"* && "$report" == *"[系统] $AGENT"* ]] ||
    fail "默认预览没有列出整目录和持久数据"
# WHAT: 核对预览对文件系统只读；HOW: 用 -f 一并检查数据库、备份、偏好和启动项仍在；WHY: 列出永久删除范围的阶段必须维持现有数据。
[[ -f "$DATA/cc-switch.db" && -f "$DATA/backups/backup" && -f "$PREF" && -f "$AGENT" ]] || fail "预览修改了文件"

# WHAT: 执行隔离清理并检查仍有阻塞残留；HOW: 用带空格的别名运行并要求复查返回非零状态；WHY: 安全跳过的符号链接不能被计作已经清理。
expect_failure "复查：仍有残留" 'CC Switch'
# L1 WHAT: 核对可删除的专属目录与标准残留已移除；HOW: 把数据、偏好、缓存、后台项和诊断等路径交给 assert_absent；WHY: 遇到符号链接阻塞仍应清除其他安全的已识别路径。
# L2 WHAT: 将保存状态目录加入缺失检查；HOW: 在同一条命令的续行追加带空格的 Saved Application State 路径；WHY: 清理也必须移除此应用的会话状态样本。
assert_absent "$DATA" "$SUPPORT" "$PREF" "$WEBKIT" "$BYHOST" "$LIBRARY/Caches/$ID" "$AGENT" "$REPORT" \
    "$LIBRARY/Saved Application State/$ID.savedState"
# WHAT: 核对同前缀应用的三个残留保持；HOW: 检查 OTHER_ID 的缓存目录、偏好文件和启动项；WHY: Bundle ID 精确匹配不应清除匹配同前缀的其他应用。
[[ -d "$LIBRARY/Caches/$OTHER_ID" && -f "$LIBRARY/Preferences/$OTHER_ID.plist" && -f "$SYSTEM_DIR/Library/LaunchDaemons/$OTHER_ID.plist" ]] || fail "误删同前缀应用"
# WHAT: 核对普通目录文档及其他工具配置保持；HOW: 对模拟同名目录、Codex 和 Claude 下的文件分别做 -f 检查；WHY: 应用名相同或配置曾被使用都不足以扩大卸载范围。
[[ -f "$HOME_DIR/cc-switch/document" && -f "$HOME_DIR/.codex/config.toml" && -f "$HOME_DIR/.claude/settings.json" ]] || fail "误删其他工具配置或文档"
# WHAT: 核对两个符号链接及其共同外部数据仍在；HOW: 用 -L 检查链接并用 -f 检查目标下的文档；WHY: 当前卸载规则应跳过可碰到链接的候选。
[[ -f "$OUTSIDE/$ID/document" && -L "$LIBRARY/HTTPStorages" && -L "$LIBRARY/Containers/$ID" ]] || fail "修改了符号链接或其目标"
# WHAT: 复跑并要求继续报告阻塞残留；HOW: 用短名再次断言非零退出并查找提示；WHY: 仍存在的符号链接不能在第二次执行时被忽略。
expect_failure "仍有残留" cc-switch

# WHAT: 在夹具中模拟人工移除父级链接；HOW: 用 unlink 删除 HTTPStorages 条目；WHY: 单独移除链接能解除残留阻塞并保留目标数据。
unlink "$LIBRARY/HTTPStorages"
# WHAT: 模拟人工移除末级容器链接；HOW: 用 unlink 删除 Containers 下的 ID 链接；WHY: 下次由卸载器复查时不再有故意设置的两个链接。
unlink "$LIBRARY/Containers/$ID"
# WHAT: 用旧参数执行空结果复查；HOW: 调用 --purge-data 并捕获成功输出；WHY: 验证旧入口仍兼容，且清理完成后可安全重复运行。
report="$(run --purge-data cc-switch 2>&1)"
# WHAT: 核对重复执行没有清理项；HOW: 在 report 中匹配固定提示，否则调用 fail；WHY: 安全移除链接后应能确认当前范围已经清理完毕。
[[ "$report" == *"没有可清理的项目"* ]] || fail "重复执行未报告无残留"

# WHAT: 设置未内置的测试应用标识；HOW: 使用独立的 com.example.removed；WHY: 验证没有专属配置时也有可用的通用 Bundle ID 规则。
GENERIC_ID="com.example.removed"
# WHAT: 标记通用应用支持目录；HOW: 将测试 ID 与 Application Support 拼接；WHY: 后面要在该目录创建数据并检查整目录删除。
GENERIC_SUPPORT="$LIBRARY/Application Support/$GENERIC_ID"
# WHAT: 标记模拟的共享容器；HOW: 在 Group Containers 下使用与目标相同的 ID；WHY: 即使名称精确匹配，共享路径也应保留。
GROUP_DIR="$LIBRARY/Group Containers/$GENERIC_ID"
# L1 WHAT: 准备通用持久数据、缓存与脚本容器；HOW: 用 mkdir -p 建立三类标准 Library 路径；WHY: 通用清理应覆盖默认应用残留位置。
# L2 WHAT: 准备要删除和要保留的两个 XDG 配置目录；HOW: 在 .config 中同时创建精确 ID 和带 .extra 的相似目录；WHY: 可测试通用规则是否区别精确匹配及前缀匹配。
# L3 WHAT: 准备其他常用的 XDG 数据、状态及缓存目录；HOW: 追加 .local/share、.local/state 和 .cache 下的精确 ID 路径；WHY: 它们都可能在已卸载应用的主目录中留下数据。
# L4 WHAT: 准备隐藏目录样本和共享容器；HOW: 创建带点的精确 ID 及 .removed 短名，再加上 GROUP_DIR；WHY: 仅精确匹配且在清理范围内的隐藏目录应删除。
mkdir -p "$GENERIC_SUPPORT/backups" "$LIBRARY/Caches/$GENERIC_ID" "$LIBRARY/Application Scripts/$GENERIC_ID" \
    "$HOME_DIR/.config/$GENERIC_ID" "$HOME_DIR/.config/$GENERIC_ID.extra" \
    "$HOME_DIR/.local/share/$GENERIC_ID" "$HOME_DIR/.local/state/$GENERIC_ID" "$HOME_DIR/.cache/$GENERIC_ID" \
    "$HOME_DIR/.$GENERIC_ID" "$HOME_DIR/.removed" "$GROUP_DIR"
# WHAT: 填充通用应用持久数据与偏好；HOW: 用 touch 创建 store.db、备份文件和标准 plist；WHY: 可验证默认规则不仅删除空目录，也会处理已识别的持久数据。
touch "$GENERIC_SUPPORT/store.db" "$GENERIC_SUPPORT/backups/backup" "$LIBRARY/Preferences/$GENERIC_ID.plist"
# WHAT: 按通用 Bundle ID 清理隔离残留；HOW: 不传应用路径，使用 --bundle-id 并捕获标准输出；WHY: 应用已经不存在时仍可使用已核实的标识。
report="$(run --bundle-id "$GENERIC_ID")"
# WHAT: 核对通用残留清理报告复查成功；HOW: 按顺序匹配复查标记和未发现已识别残留的文案；WHY: 删除后的再检查应确认识别范围已清空。
[[ "$report" == *"复查："*"未发现已识别的残留"* ]] || fail "清理后未报告复查成功"
# L1 WHAT: 核对三种标准通用残留都被移除；HOW: 把支持目录、缓存和偏好路径传给 assert_absent；WHY: 仅清理其中一种无法达到默认的完整清理范围。
# L2 WHAT: 核对应用脚本、配置及数据目录都不存在；HOW: 追加 Library 与 XDG 下的三个精确 ID 路径；WHY: 验证默认规则同样适用于这些位置。
# L3 WHAT: 核对状态、缓存和隐藏 ID 数据都不存在；HOW: 追加其余三个精确匹配路径；WHY: 使用通用 ID 清理时也需覆盖这些隐藏位置。
assert_absent "$GENERIC_SUPPORT" "$LIBRARY/Caches/$GENERIC_ID" "$LIBRARY/Preferences/$GENERIC_ID.plist" \
    "$LIBRARY/Application Scripts/$GENERIC_ID" "$HOME_DIR/.config/$GENERIC_ID" "$HOME_DIR/.local/share/$GENERIC_ID" \
    "$HOME_DIR/.local/state/$GENERIC_ID" "$HOME_DIR/.cache/$GENERIC_ID" "$HOME_DIR/.$GENERIC_ID"
# L1 WHAT: 核对三个规则范围外的目录仍保留；HOW: 一次检查共享容器、带 .extra 的相似 ID 和 .removed 短名目录；WHY: 未知应用不能依据可能共享的目录或模糊名称扩展删除范围。
# L2 WHAT: 报告通用规则的删除范围越界；HOW: 若前一行的检查失败则调用 fail；WHY: 运行者可以区分保护失败和标准残留漏删。
[[ -d "$GROUP_DIR" && -d "$HOME_DIR/.config/$GENERIC_ID.extra" && -d "$HOME_DIR/.removed" ]] ||
    fail "误删共享容器、同前缀目录或同名隐藏目录"

# L1 WHAT: 准备 VS Code 正式版的专属路径；HOW: 用 mkdir -p 建立扩展和用户设置目录；WHY: 正式版专属路径的命名不依赖 Bundle ID。
# L2 WHAT: 准备需要保留的 VS Code 相邻目录；HOW: 一起创建共享目录和 Insiders 目录；WHY: 用相近名称验证正式版规则不会跨版本删除。
mkdir -p "$HOME_DIR/.vscode/extensions" "$LIBRARY/Application Support/Code/User" \
    "$HOME_DIR/.vscode-shared" "$HOME_DIR/.vscode-insiders"
# WHAT: 向正式版用户目录加入持久数据；HOW: 用 touch 生成 settings.json；WHY: 模拟有设置内容的应用支持目录，以检查整个目录的删除结果。
touch "$LIBRARY/Application Support/Code/User/settings.json"
# WHAT: 按 Bundle ID 应用正式版专属清理规则；HOW: 传 com.microsoft.VSCode 并把两路输出写到夹具日志；WHY: 核对没有应用包的正式版数据仍能被定位清理。
run --bundle-id com.microsoft.VSCode >"$TEST_ROOT/output" 2>&1
# WHAT: 检查正式版的扩展和设置根已删除；HOW: 将 .vscode 和 Application Support/Code 交给 assert_absent；WHY: 正式版规则需要覆盖两处不同的专属路径。
assert_absent "$HOME_DIR/.vscode" "$LIBRARY/Application Support/Code"
# WHAT: 检查共享和 Insiders 数据仍在；HOW: 用两个 -d 同时检查对应目录；WHY: 正式版的身份不能用于清理其他版本或共享位置。
[[ -d "$HOME_DIR/.vscode-shared" && -d "$HOME_DIR/.vscode-insiders" ]] || fail "误删其他 VS Code 版本或共享数据"

# WHAT: 记录一个与 CC Switch 同名的测试应用包；HOW: 在模拟用户 Applications 下使用包含空格的 CC Switch.app 名称；WHY: 后续以不同 ID 检验名称与真实归属的区分。
FOREIGN_APP="$HOME_DIR/Applications/CC Switch.app"
# WHAT: 给同名应用写入不同的身份；HOW: 通过 write_plist 将 cc-switch.app 作为 Bundle ID；WHY: 即使应用路径同名也不能借用 CC Switch 的专属规则。
write_plist "$FOREIGN_APP/Contents/Info.plist" 'cc-switch.app'
# WHAT: 恢复 CC Switch 的备份目录样本；HOW: 用 mkdir -p 重新建立先前删除的 DATA 子目录；WHY: 接下来需要观察真正属于 CC Switch 的路径能否免于误删。
mkdir -p "$DATA/backups"
# WHAT: 填充需保留的数据库及备份；HOW: 使用 touch 在专属路径写入两个文件；WHY: 可以具体检查同名应用卸载有没有损坏其他应用的数据。
touch "$DATA/cc-switch.db" "$DATA/backups/backup"
# WHAT: 通过显式路径卸载同名夹具应用；HOW: 用完整的 FOREIGN_APP 路径调用 run，并保存两路输出；WHY: 路径入口应按自己的 plist 识别软件归属。
run "$FOREIGN_APP" >"$TEST_ROOT/output" 2>&1
# WHAT: 确认明确指定的应用包已移除；HOW: 对 FOREIGN_APP 执行缺失检查；WHY: 因名称相似而保留其他应用数据时仍须能清理目标应用本身。
assert_absent "$FOREIGN_APP"
# WHAT: 核对 CC Switch 的数据库和备份都在；HOW: 用两个 -f 检查 DATA 下的文件；WHY: 相似的应用标识不能激活该专属删除规则。
[[ -f "$DATA/cc-switch.db" && -f "$DATA/backups/backup" ]] || fail "相似 ID 错用了 CC Switch 专属目录"

# WHAT: 记录用于权限拒绝测试的父目录；HOW: 在模拟主目录下选 .local/state；WHY: 通用规则应能够发现这个潜在残留位置无法访问。
BLOCKED_PARENT="$HOME_DIR/.local/state"
# WHAT: 在将被限制的父目录下创建实际残留；HOW: 用 mkdir -p 建立 Bundle ID 子目录；WHY: 查询会遇到权限限制时，磁盘上的目标确实存在。
mkdir -p "$BLOCKED_PARENT/$GENERIC_ID"
# WHAT: 仅在普通用户下触发访问受限场景；HOW: 用 id -u 获取当前有效 UID 并与零比较；WHY: root 可能不受普通权限位限制，无法证明这里的拒绝行为。
if [[ "$(/usr/bin/id -u)" -ne 0 ]]; then
    # WHAT: 临时阻止扫描残留的父目录；HOW: 用 chmod 000 清除这个夹具目录的权限位；WHY: 卸载器不能把遍历受阻当成未发现残留。
    chmod 000 "$BLOCKED_PARENT"
    # WHAT: 初始化本轮命令状态；HOW: 先赋值零，稍后仅在运行失败时覆盖；WHY: 可以判断卸载器究竟返回成功还是拒绝。
    status=0
    # WHAT: 记录权限受限时的提示和退出值；HOW: 合并两路输出并用 || 将失败时的 $? 保存到 status；WHY: 即使失败也要继续执行权限恢复和诊断断言。
    report="$(run --bundle-id "$GENERIC_ID" 2>&1)" || status=$?
    # WHAT: 恢复模拟父目录的访问权限；HOW: 用 chmod 700 重新给拥有者读写与进入权限；WHY: 后续正常清理和退出回收都必须能访问此前封闭的目录。
    chmod 700 "$BLOCKED_PARENT"
    # WHAT: 核对受限路径引发非零退出和跳过提示；HOW: 同时匹配 status 与包含实际父路径的报告；WHY: 返回码和诊断都应明确说明清理没有全部完成。
    [[ "$status" -ne 0 && "$report" == *"[跳过] $BLOCKED_PARENT"* ]] || fail "无法读取的残留路径被误报为已清理"
    # WHAT: 结束依赖普通用户权限的分支；HOW: 用 fi 关闭条件并继续执行通用路径清理；WHY: 带访问权限的路径在两种运行身份下都可测试。
fi
# WHAT: 清理权限已正常的状态目录残留；HOW: 用同一 --bundle-id 再执行并捕获两路输出；WHY: 解除阻塞或跳过权限分支后，应能完成常规清理。
run --bundle-id "$GENERIC_ID" >"$TEST_ROOT/output" 2>&1
# WHAT: 核对状态目录中不再有这个应用的路径；HOW: 对 BLOCKED_PARENT 下的精确 ID 调用 assert_absent；WHY: 先前的权限限制不得导致可以访问的残留被永久遗漏。
assert_absent "$BLOCKED_PARENT/$GENERIC_ID"

# WHAT: 设置带空格和方括号的应用包路径；HOW: 将 Example [Lab].app 放在模拟用户应用目录；WHY: 可以检验名称和路径中的特殊字符是否被当作字面字符。
APP="$HOME_DIR/Applications/Example [Lab].app"
# WHAT: 为模拟主应用写入通用标识；HOW: 在该 .app 的 Contents 下用 write_plist 写入 GENERIC_ID；WHY: 路径模式应从真正的应用元数据确定清理归属。
write_plist "$APP/Contents/Info.plist" "$GENERIC_ID"
# WHAT: 在主应用内创建有已知关系的扩展；HOW: 在 PlugIns 下写入 ID 带 .helper 后缀的 .appex 元数据；WHY: 扩展的偏好应随其所属主应用处理。
write_plist "$APP/Contents/PlugIns/Test.appex/Contents/Info.plist" "$GENERIC_ID.helper"
# WHAT: 创建主应用及扩展的用户偏好样本；HOW: 在用户 Preferences 中按两个精确 ID 建文件；WHY: 卸载后可分别验证两个 Bundle 的数据是否被清理。
touch "$LIBRARY/Preferences/$GENERIC_ID.plist" "$LIBRARY/Preferences/$GENERIC_ID.helper.plist"
# WHAT: 构造同名路径和前缀相同的邻居；HOW: 在测试配置根下创建名为 Example [Lab] 和带 -extra 后缀的两个目录；WHY: 验证名字线索不会扩大匹配或删除范围。
mkdir -p "$HOME_DIR/.config/Example [Lab]" "$HOME_DIR/.config/Example [Lab]-extra"
# WHAT: 验证现有应用不能走残留清理入口；HOW: 使用已安装应用的精确 Bundle ID 调用 --bundle-id；WHY: 应用包存在时应要求选择正确的卸载路径。
expect_failure "仍有 .app" --bundle-id "$GENERIC_ID"
# WHAT: 验证名称查找不进行通配符扩展；HOW: 用单引号把含星号的 Example * 传给脚本并要求失败；WHY: 模糊输入不能误选带方括号的应用包。
expect_failure "未在" 'Example *'
# WHAT: 用不同大小写的名称预览卸载；HOW: 把 'example [lab]' 传给 --dry-run 并捕获报告；WHY: 应用名称查找应支持大小写差异，又要保留方括号的字面含义。
report="$(run --dry-run 'example [lab]')"
# WHAT: 核对正常预览显示应用及子 Bundle 且保留包；HOW: 合并检查完整应用路径、关联子 Bundle 提示和目录的实际存在性；WHY: 预览需要准确列出关联项并保持只读。
[[ "$report" == *"$APP"* && "$report" == *"关联子 Bundle"* && -d "$APP" ]] || fail "正常卸载预览不正确"
# WHAT: 核对同名隐藏数据的报告边界；HOW: 用换行限定精确路径的待核实行，同时排除带 -extra 的路径；WHY: 仅展示完全同名的线索，避免错误推断附近应用的数据归属。
[[ "$report" == *"[待核实] $HOME_DIR/.config/Example [Lab]"$'\n'* && "$report" != *"$HOME_DIR/.config/Example [Lab]-extra"* ]] || fail "同名 XDG 路径应精确列为待核实"
# WHAT: 执行模拟应用的正常卸载；HOW: 把包含空格和方括号的完整 APP 作为单个参数传给 run；WHY: 以显式路径卸载时应处理应用包和已核实的软件数据。
run "$APP" >"$TEST_ROOT/output" 2>&1
# WHAT: 核对包及主程序和扩展的偏好都已删除；HOW: 用三个 ! -e 检查预先创建的路径；WHY: 如果仅删除应用本体，子 Bundle 的清理也应判定为不完整。
[[ ! -e "$APP" && ! -e "$LIBRARY/Preferences/$GENERIC_ID.plist" && ! -e "$LIBRARY/Preferences/$GENERIC_ID.helper.plist" ]] || fail "正常卸载或子 Bundle 清理失败"
# WHAT: 核对同名和前缀目录都保留；HOW: 执行卸载后分别通过 -d 验证两个模拟 .config 目录；WHY: 尚待核实和仅前缀相同的数据都不属于可删除范围。
[[ -d "$HOME_DIR/.config/Example [Lab]" && -d "$HOME_DIR/.config/Example [Lab]-extra" ]] || fail "误删待核实的 XDG 数据"

# WHAT: 设置模拟的系统级 CC Switch 包路径；HOW: 在 SYSTEM_DIR 的 Applications 下选用带空格的应用名；WHY: 可验证已安装应用也能在模拟系统根中通过内置别名发现。
CC_APP="$SYSTEM_DIR/Applications/CC Switch.app"
# WHAT: 给系统应用写入与别名预期不符的标识；HOW: 用通用 GENERIC_ID 生成 Info.plist；WHY: 构造包名匹配而身份不符的情形。
write_plist "$CC_APP/Contents/Info.plist" "$GENERIC_ID"
# WHAT: 核对别名拒绝具有不同标识的包；HOW: 用 cc-switch 调用卸载并检查包含实际和预期 ID 的错误；WHY: 已知名称不足以判定专属路径的归属。
expect_failure "${GENERIC_ID}）与已知 ID（${ID}）" cc-switch
# WHAT: 将模拟系统应用恢复为正确身份；HOW: 用 write_plist 把 Info.plist 中的 ID 改成 CC Switch 的已知标识；WHY: 后续正常路径应使用已经核实的 Bundle ID。
write_plist "$CC_APP/Contents/Info.plist" "$ID"
# WHAT: 按 CC Switch 别名预览已安装的应用；HOW: 传 --dry-run 并合并标准输出和标准错误；WHY: 需验证应用包能被定位为卸载对象。
report="$(run --dry-run cc-switch 2>&1)"
# WHAT: 核对预览确认已安装应用的位置；HOW: 同时检查模拟系统包路径的标签和仅处理残留提示缺席；WHY: 按别名调用时应进入正确的卸载模式。
[[ "$report" == *"应用路径：$CC_APP"* && "$report" != *"仅处理残留"* ]] || fail "未按别名识别已安装的 .app"
# WHAT: 在模拟用户应用根创建第二个匹配包；HOW: 用另一个已知别名作为包名，并写入相同的 Bundle ID；WHY: 可以验证别名跨用户与系统根找到多个候选时的行为。
write_plist "$HOME_DIR/Applications/ccswitch.app/Contents/Info.plist" "$ID"
# WHAT: 验证存在多个候选时提示冲突；HOW: 用同一别名要求脚本失败并查找“多个候选”；WHY: 不能擅自选择删除其中一个应用。
expect_failure "多个候选" cc-switch
# WHAT: 在隔离主目录恢复专属日志父路径；HOW: 用 mkdir -p 创建 DATA 下的 logs；WHY: 让后续显式应用路径用例拥有可删除的专属目录。
mkdir -p "$DATA/logs"
# WHAT: 填充再次卸载需要的持久数据样本；HOW: 在 DATA 中生成数据库并重建标准偏好文件；WHY: 明确指定应用包时也要验证关联数据被处理。
touch "$DATA/cc-switch.db" "$PREF"
# WHAT: 以显式系统包路径消解候选冲突；HOW: 将 CC_APP 交给隔离的 run 并保存两路输出；WHY: 明确选择的应用包应能正常卸载，即使还有另一匹配包存在。
run "$CC_APP" >"$TEST_ROOT/output" 2>&1
# WHAT: 检查明确指定的包及相关数据已删除；HOW: 用 assert_absent 一次检查 CC_APP、DATA 和 PREF；WHY: 路径入口应执行与应用身份相符的完整清理。
assert_absent "$CC_APP" "$DATA" "$PREF"

# WHAT: 模拟另一个匹配包被迁移并改名；HOW: 用 mv 将用户应用根中的 ccswitch.app 移到 OUTSIDE 下的 Renamed.app；WHY: 考察应用入口改名或位于标准根之外时如何判断残留。
mv "$HOME_DIR/Applications/ccswitch.app" "$OUTSIDE/Renamed.app"
# WHAT: 在标准根下留下指向迁移应用的链接；HOW: 用 ln -s 把用户 Applications 内的 Renamed.app 指向夹具中的外部包；WHY: 模拟仍可发现安装痕迹但不能直接安全处理的应用。
ln -s "$OUTSIDE/Renamed.app" "$HOME_DIR/Applications/Renamed.app"
# WHAT: 核对按 ID 仍会被已存在的应用挡住；HOW: 使用 CC Switch 标识调用 --bundle-id 并匹配仍有 .app 的诊断；WHY: 包名改变或入口为链接时不能把应用简单视作已经卸载。
expect_failure "仍有 .app" --bundle-id "$ID"
# WHAT: 核对别名遇到迁移应用链接时返回校验错误；HOW: 按 cc-switch 调用并断言非零状态和 Info.plist 诊断；WHY: 自动定位不能绕过对可安全读取的应用包的验证。
expect_failure "Info.plist" cc-switch

# WHAT: 设置 Magpie 的已核实标识；HOW: 使用真实的 Bundle ID；WHY: 区分正式应用与其他同名软件。
MAGPIE_ID="com.yetone.magpie"
# WHAT: 设置系统应用包夹具；HOW: 放在隔离系统根下的 Applications；WHY: 覆盖已安装应用的名称和路径入口。
MAGPIE_APP="$SYSTEM_DIR/Applications/magpie.app"
# WHAT: 设置持久数据夹具；HOW: 使用实际的短名配置目录；WHY: 复现未使用 Bundle ID 命名的遗漏。
MAGPIE_CONFIG="$HOME_DIR/.config/magpie"
# WHAT: 设置应用缓存夹具；HOW: 使用默认短名缓存路径；WHY: 验证配置和缓存分别纳入检测。
MAGPIE_CACHE="$HOME_DIR/.cache/magpie"
# WHAT: 设置后台服务夹具；HOW: 选用源代码中声明的服务文件名；WHY: 服务没有独立的应用包可供发现。
MAGPIE_AGENT="$LIBRARY/LaunchAgents/$MAGPIE_ID.serve.plist"
# L1 WHAT: 创建资源库、备份和缓存；HOW: 在测试主目录建立短名和标准缓存路径；WHY: 能区分要清理的数据与需要继续使用的资源库。
# L2 WHAT: 准备日志、启动项及邻居；HOW: 追加服务父目录、同前缀目录和其他工具的配置根；WHY: 验证专属路径不会扩大到其他应用。
mkdir -p "$MAGPIE_CONFIG/library/skills" "$MAGPIE_CONFIG/auto-backups" "$MAGPIE_CACHE" "$LIBRARY/Caches/magpie" \
    "$LIBRARY/Logs/magpie" "${MAGPIE_AGENT%/*}" "$HOME_DIR/.config/magpie-beta" "$HOME_DIR/.config/opencode"
# L1 WHAT: 填充专属数据和保留样本；HOW: 用空文件模拟配置、备份、隐藏状态和技能；WHY: 测试不读取真实用户数据。
# L2 WHAT: 添加日志与后台启动项样本；HOW: 追加精确服务文件和同前缀邻居；WHY: 能同时核对清理项与保留项。
touch "$MAGPIE_CONFIG/settings.json" "$MAGPIE_CONFIG/.state" "$MAGPIE_CONFIG/auto-backups/backup" "$MAGPIE_CONFIG/library/skills/SKILL.md" \
    "$LIBRARY/Logs/magpie/app.log" "$MAGPIE_AGENT" "$LIBRARY/LaunchAgents/$MAGPIE_ID.other.plist"
# WHAT: 模拟 OpenCode 跨工具引用；HOW: 建立指向测试资源库的符号链接；WHY: 验证删除应用后使用方仍能访问技能。
ln -s "$MAGPIE_CONFIG/library/skills" "$HOME_DIR/.config/opencode/skills"
# WHAT: 创建同名不同标识的应用；HOW: 给同一个包路径写入通用测试 ID；WHY: 确认不能仅凭名字套用 Magpie 清理规则。
write_plist "$MAGPIE_APP/Contents/Info.plist" "$GENERIC_ID"
# WHAT: 断言按名字拒绝不符的包；HOW: 查找身份错误和已知 ID；WHY: 防止同名应用触发 Magpie 数据删除。
expect_failure "与已知 ID（${MAGPIE_ID}）不符" magpie
# WHAT: 恢复正确的应用身份；HOW: 在夹具中写入 Magpie ID；WHY: 后面的正常流程使用已核实的身份。
write_plist "$MAGPIE_APP/Contents/Info.plist" "$MAGPIE_ID"
# WHAT: 核对仅缓存模式拒绝已安装应用；HOW: 在测试应用还原正式标识后按 ID 运行；WHY: 仅处理已卸载应用的残留。
expect_failure "仍有 .app" --cache-only --bundle-id "$MAGPIE_ID"
# WHAT: 核对整配置目录模式拒绝已安装应用；HOW: 在隔离应用仍存在时按 ID 调用专用模式；WHY: 此模式只处理已卸载应用的指定目录。
expect_failure "仍有 .app" --purge-magpie-config --bundle-id "$MAGPIE_ID"
# WHAT: 预览安装状态下的卸载；HOW: 用混合大小写的名字调用脚本；WHY: 验证常用输入和应用定位。
report="$(run --dry-run Magpie)"
# WHAT: 核对应用、短名路径和后台服务；HOW: 从预览检查路径和分类；WHY: 确保新规则覆盖真实磁盘位置。
[[ "$report" == *"应用路径：$MAGPIE_APP"* && "$report" == *"[用户] $MAGPIE_CONFIG/settings.json"* && "$report" == *"[用户] $MAGPIE_CACHE"* && "$report" == *"[用户] $MAGPIE_AGENT"* ]] || fail "Magpie 预览缺少应清理的项目"
# WHAT: 核对资源库分类和预览只读；HOW: 验证保留提示以及配置和备份仍在；WHY: 诊断不会提前删除持久数据。
[[ "$report" == *"[保留] $MAGPIE_CONFIG/library"* && -f "$MAGPIE_CONFIG/settings.json" && -f "$MAGPIE_CONFIG/auto-backups/backup" ]] || fail "未保留 Magpie 资源库或预览修改了数据"
# WHAT: 卸载隔离的 Magpie 应用；HOW: 用完整应用路径调用执行模式；WHY: 覆盖从 plist 识别专属规则的路径入口。
run "$MAGPIE_APP" >"$TEST_ROOT/output" 2>&1
# L1 WHAT: 检查本体和短名目录的数据已清理；HOW: 核对应用包、设置、隐藏状态、备份和缓存都不存在；WHY: 避免只删 .app 的旧问题。
# L2 WHAT: 核对原生缓存日志和后台项；HOW: 追加 Library 中的三个已知目标；WHY: 避免漏掉短名日志或服务文件。
assert_absent "$MAGPIE_APP" "$MAGPIE_CONFIG/settings.json" "$MAGPIE_CONFIG/.state" "$MAGPIE_CONFIG/auto-backups" "$MAGPIE_CACHE" \
    "$LIBRARY/Caches/magpie" "$LIBRARY/Logs/magpie" "$MAGPIE_AGENT"
# WHAT: 检查保留数据仍可使用；HOW: 通过测试链接访问技能并核对前缀类似的邻居；WHY: 不能误伤依赖 Magpie 资源库的工具或其他应用。
[[ -f "$HOME_DIR/.config/opencode/skills/SKILL.md" && -d "$HOME_DIR/.config/magpie-beta" && -f "$LIBRARY/LaunchAgents/$MAGPIE_ID.other.plist" ]] || fail "误删 Magpie 资源库或相似名称数据"
# WHAT: 复查只剩资源库的情况；HOW: 在移除应用后按名称重复执行；WHY: 刻意保留的数据不能导致后续卸载失败。
report="$(run magpie)"
# WHAT: 确认保留资源库且没有删除候选；HOW: 同时核对保留和无可清理项目的提示；WHY: 验证复查没有将保留项当成漏删。
[[ "$report" == *"[保留] $MAGPIE_CONFIG/library"* && "$report" == *"没有可清理的项目"* ]] || fail "重复执行误报 Magpie 资源库为未清理项"

# L1 WHAT: 准备 Magpie 的两类用户缓存；HOW: 在隔离 XDG 和 Library 下创建短名项；WHY: 复现不同目录的同一应用缓存。
# L2 WHAT: 准备 Bundle ID 缓存及持久数据；HOW: 创建两个精确 ID 目录、一个相似目录及备份和日志根；WHY: 验证选择性清理不会扩大到其他应用或持久数据。
mkdir -p "$MAGPIE_CACHE" "$LIBRARY/Caches/magpie" "$HOME_DIR/.cache/$MAGPIE_ID" \
    "$LIBRARY/Caches/$MAGPIE_ID" "$LIBRARY/Caches/$MAGPIE_ID.extra" "$MAGPIE_CONFIG/auto-backups" "$LIBRARY/Logs/magpie"
# WHAT: 填充本轮不应清理的项目；HOW: 用空文件模拟设置、恢复备份、日志和启动项；WHY: 断开外部 Agent 前必须可以保留这些数据。
touch "$MAGPIE_CONFIG/settings.json" "$MAGPIE_CONFIG/auto-backups/backup" "$LIBRARY/Logs/magpie/app.log" "$MAGPIE_AGENT"
# WHAT: 拒绝其他应用使用 Magpie 缓存规则；HOW: 以通用 ID 请求仅缓存；WHY: 错误目标不能回退到通用完整清理。
expect_failure "--cache-only 仅与 --bundle-id com.yetone.magpie" --cache-only --bundle-id "$GENERIC_ID"
# WHAT: 拒绝冲突的清理范围；HOW: 同时传入仅缓存和显式完整清理；WHY: 不能任选一个范围后进行删除。
expect_failure "不可与 --purge-data 同用" --cache-only --bundle-id "$MAGPIE_ID" --purge-data
# WHAT: 预览仅缓存的清理范围；HOW: 同时提供只读选项、缓存选项和正式标识；WHY: 在执行之前验证计划和磁盘均未改变。
report="$(run --dry-run --cache-only --bundle-id "$MAGPIE_ID")"
# L1 WHAT: 核对 XDG 缓存显示在计划中；HOW: 检查短名和精确 ID 两个标签；WHY: 两种命名的缓存都应处理。
# L2 WHAT: 核对 Library 的两种缓存；HOW: 检查计划包含对应路径；WHY: 仅缓存不能遗漏 macOS 的默认缓存位置。
# L3 WHAT: 核对计划没有非缓存数据；HOW: 对照配置、启动项和日志路径不出现；WHY: 预览应准确说明即将删除的边界。
[[ "$report" == *"[用户] $MAGPIE_CACHE"* && "$report" == *"[用户] $HOME_DIR/.cache/$MAGPIE_ID"* &&
    "$report" == *"[用户] $LIBRARY/Caches/magpie"* && "$report" == *"[用户] $LIBRARY/Caches/$MAGPIE_ID"* &&
    "$report" != *"$MAGPIE_CONFIG"* && "$report" != *"$MAGPIE_AGENT"* && "$report" != *"$LIBRARY/Logs/magpie"* ]] || fail "Magpie 仅缓存预览范围不正确"
# WHAT: 核对仅缓存预览保留目录；HOW: 执行前检查缓存仍存在；WHY: dry-run 不得提前触碰目标。
[[ -d "$MAGPIE_CACHE" ]] || fail "仅缓存预览修改了文件"
# WHAT: 执行缓存清理；HOW: 在隔离系统中去掉只读选项；WHY: 验证实际行为与预览一致。
run --cache-only --bundle-id "$MAGPIE_ID" >"$TEST_ROOT/output" 2>&1
# WHAT: 检查四个缓存目标已移除；HOW: 用同一缺失断言检查短名和精确 ID 路径；WHY: 缓存模式需真正完成清理。
assert_absent "$MAGPIE_CACHE" "$LIBRARY/Caches/magpie" "$HOME_DIR/.cache/$MAGPIE_ID" "$LIBRARY/Caches/$MAGPIE_ID"
# L1 WHAT: 核对配置、备份和资源库仍在；HOW: 检查设置文件、恢复样本和原有技能链接；WHY: 仅缓存模式不能妨碍 Agent 恢复和使用技能。
# L2 WHAT: 核对启动项、日志和邻居保留；HOW: 检查原对象和非精确 ID 目录；WHY: 不把其他残留和相似应用一并删除。
[[ -f "$MAGPIE_CONFIG/settings.json" && -f "$MAGPIE_CONFIG/auto-backups/backup" && -f "$HOME_DIR/.config/opencode/skills/SKILL.md" &&
    -f "$MAGPIE_AGENT" && -f "$LIBRARY/Logs/magpie/app.log" && -d "$LIBRARY/Caches/$MAGPIE_ID.extra" ]] || fail "仅缓存模式修改了其他数据"

# WHAT: 模拟已卸载应用的资源库被移走；HOW: 用 mv 将 library 转移到夹具里的 OUTSIDE；WHY: 后续可验证配置根清理后能成为空目录并被移除。
mv "$MAGPIE_CONFIG/library" "$OUTSIDE/magpie-library"
# WHAT: 恢复一个待清理设置文件；HOW: 仅在临时配置目录创建；WHY: 测试只清理数据时无需应用包。
touch "$MAGPIE_CONFIG/settings.json"
# WHAT: 用已核实 ID 预览残留；HOW: 调用 --bundle-id 且不传应用路径；WHY: 验证应用缺失后仍能加载短名规则。
report="$(run --dry-run --bundle-id "$MAGPIE_ID")"
# WHAT: 核对独立残留模式；HOW: 检查模式提示和配置文件；WHY: 避免退回只检查以 Bundle ID 命名的目录。
[[ "$report" == *"仅处理残留"* && "$report" == *"[用户] $MAGPIE_CONFIG/settings.json"* ]] || fail "Bundle ID 模式遗漏了 Magpie 的短名目录"
# WHAT: 通过名字清理已卸载应用的数据；HOW: 用内置别名运行执行模式；WHY: 验证没有 .app 时仍能识别 Magpie。
run magpie >"$TEST_ROOT/output" 2>&1
# WHAT: 确认无资源库时能移除配置根；HOW: 检查配置根已不存在；WHY: 避免留下空目录被误认为未清理。
assert_absent "$MAGPIE_CONFIG"
# WHAT: 模拟配置迁移到其他位置；HOW: 让两个默认短名路径指向隔离区中的同一个目标；WHY: 验证专属规则也不能删除链接或访问链接后的数据。
ln -s "$OUTSIDE/magpie-library" "$MAGPIE_CONFIG"
# WHAT: 模拟迁移后的缓存链接；HOW: 将默认缓存位置链接到隔离目标；WHY: 确保缓存适用相同的符号链接边界。
ln -s "$OUTSIDE/magpie-library" "$MAGPIE_CACHE"
# WHAT: 核对链接数据未清理时的返回状态；HOW: 断言命令失败且报告残留；WHY: 不能把跳过路径当作彻底清理。
expect_failure "仍有残留" magpie
# WHAT: 核对缓存模式同样不跟随链接；HOW: 在短名缓存指向隔离目标时要求返回失败；WHY: 选用缓存模式也不能越过物理路径边界。
expect_failure "仍有残留" --cache-only --bundle-id "$MAGPIE_ID"
# WHAT: 核对保留实际目录和两个链接；HOW: 验证目标文件和链接类型不变；WHY: 确保没有误删迁移后的数据。
[[ -L "$MAGPIE_CONFIG" && -L "$MAGPIE_CACHE" && -f "$OUTSIDE/magpie-library/skills/SKILL.md" ]] || fail "修改了 Magpie 的链接或目标数据"

# WHAT: 检查显式整目录模式的链接边界；HOW: 在配置根为链接时要求失败；WHY: 明确授权删除默认目录也不意味着授权删除迁移数据。
expect_failure "仍有残留" --purge-magpie-config --bundle-id "$MAGPIE_ID"
# WHAT: 拒绝同时选择仅缓存与整配置目录；HOW: 传入两个限定范围选项；WHY: 避免后一个参数意外扩大删除范围。
expect_failure "不可同用" --cache-only --purge-magpie-config --bundle-id "$MAGPIE_ID"
# WHAT: 拒绝把配置专用模式用于其他应用；HOW: 提供通用夹具的 Bundle ID；WHY: 同名配置目录不属于其他应用的清理范围。
expect_failure "--purge-magpie-config 仅与 --bundle-id com.yetone.magpie" --purge-magpie-config --bundle-id "$GENERIC_ID"
# WHAT: 恢复真实配置目录夹具；HOW: 只移除测试配置链接；WHY: 保留外部真实目录供后续边界断言。
unlink "$MAGPIE_CONFIG"
# WHAT: 创建含资源库及备份的真实测试配置目录；HOW: 在隔离用户目录中建立直接子树；WHY: 验证明确授权时资源库可以随目录删除。
mkdir -p "$MAGPIE_CONFIG/library/skills" "$MAGPIE_CONFIG/auto-backups"
# WHAT: 填充本轮批准删除的配置数据；HOW: 只创建空白设置、备份和技能文件；WHY: 不将实际用户数据引入测试。
touch "$MAGPIE_CONFIG/settings.json" "$MAGPIE_CONFIG/auto-backups/backup" "$MAGPIE_CONFIG/library/skills/SKILL.md"
# WHAT: 模拟目录内部指向外部资源的链接；HOW: 在测试资源库中添加指向隔离外部目录的链接；WHY: 递归删除不能跟随内部链接目标。
ln -s "$OUTSIDE/magpie-library" "$MAGPIE_CONFIG/library/external"
# WHAT: 预览整个配置目录的清理；HOW: 对已核实 Magpie 标识使用专用只读命令；WHY: 整个目录必须显示为单个明确的目标。
report="$(run --dry-run --purge-magpie-config --bundle-id "$MAGPIE_ID")"
# WHAT: 核对预览的范围和只读性；HOW: 要求仅列配置根且技能文件仍在；WHY: 缓存与其他 Agent 的文件不属于此操作。
[[ "$report" == *"[用户] $MAGPIE_CONFIG"$'\n'* && "$report" != *"[保留]"* && "$report" != *"$MAGPIE_CACHE"* && -f "$MAGPIE_CONFIG/library/skills/SKILL.md" ]] || fail "Magpie 整配置目录预览范围不正确"
# WHAT: 执行明确授权范围的整目录清理；HOW: 用测试目标调用 --purge-magpie-config；WHY: 核对真实删除行为与预览一致。
run --purge-magpie-config --bundle-id "$MAGPIE_ID" >"$TEST_ROOT/output" 2>&1
# WHAT: 检查配置根已删除；HOW: 检查路径和链接均不存在；WHY: 确保包括原来保留的资源库在内都不再留在根下。
assert_absent "$MAGPIE_CONFIG"
# WHAT: 核对目录外对象均保留；HOW: 验证缓存链接、外部技能及其他工具的技能链接仍存在；WHY: 整目录清理只能触及明确批准的目录。
[[ -L "$MAGPIE_CACHE" && -f "$OUTSIDE/magpie-library/skills/SKILL.md" && -L "$HOME_DIR/.config/opencode/skills" ]] || fail "Magpie 整配置目录清理越界"
# WHAT: 核对重复执行结果；HOW: 对已删除配置再次运行并检查无候选；WHY: 其他范围的缓存链接不应阻挡本模式完成。
report="$(run --purge-magpie-config --bundle-id "$MAGPIE_ID")"
# WHAT: 断言仅配置模式成功复查；HOW: 匹配没有可清理项目的提示；WHY: 避免在配置根不存在时误报失败或触及别处。
[[ "$report" == *"没有可清理的项目"* ]] || fail "Magpie 整配置目录清理重复执行不正确"

# WHAT: 定位旧版废纸篓入口；HOW: 从技能目录拼接独立脚本路径；WHY: 验证旧入口和主卸载器使用同一套规则。
TRASH_SCRIPT="$ROOT/scripts/delete-mac-app.sh"
# WHAT: 设置模拟安装位置；HOW: 使用隔离用户目录中的应用包；WHY: 无需触及本机真实应用。
TRASH_APP="$HOME_DIR/Applications/Example Trash.app"
# WHAT: 标记测试应用身份；HOW: 指定一个虚构的 Bundle ID；WHY: 避免使用其他测试已经清理过的标识。
TRASH_ID=com.example.trash
# WHAT: 创建应用身份信息；HOW: 调用已有 plist 夹具函数；WHY: 应用包和缓存路径可以精确匹配。
write_plist "$TRASH_APP/Contents/Info.plist" "$TRASH_ID"
# WHAT: 模拟同名废纸篓文件和共享数据；HOW: 创建已有应用目录、缓存和共享容器；WHY: 确认新目标不会覆盖旧文件或移动共享内容。
mkdir -p "$HOME_DIR/.Trash/Example Trash.app" "$LIBRARY/Caches/$TRASH_ID" "$LIBRARY/Group Containers/$TRASH_ID"
# WHAT: 标记已有内容；HOW: 在原来废纸篓的同名目录添加文件；WHY: 验证旧内容未被覆盖。
touch "$HOME_DIR/.Trash/Example Trash.app/keep"
# WHAT: 验证未授权的永久卸载；HOW: 在临时根目录中省略 --yes 并关闭标准输入；WHY: 没有实际确认时不能删除应用。
if TARGET_USER_HOME="$HOME_DIR" TARGET_SYSTEM_ROOT="$SYSTEM_DIR" /bin/bash "$SCRIPT" "$TRASH_APP" </dev/null >/dev/null 2>&1; then
    # WHAT: 报告确认错误；HOW: 意外成功时触发测试失败；WHY: 防止永久卸载绕开确认条件。
    fail '非交互卸载缺少授权仍然成功'
# WHAT: 结束非交互测试；HOW: 闭合条件；WHY: 之后可以验证独立废纸篓入口。
fi
# WHAT: 验证废纸篓预览；HOW: 用名称片段和 --dry-run 执行旧入口；WHY: 确认保留原有的应用名称查找能力。
report="$(TARGET_USER_HOME="$HOME_DIR" TARGET_SYSTEM_ROOT="$SYSTEM_DIR" /bin/bash "$TRASH_SCRIPT" --dry-run 'Example Trash')"
# WHAT: 核对共享目录状态；HOW: 从报告中检查 SKIPPED 和共享路径；WHY: 共享项目只能供用户核实。
[[ "$report" == *'[SKIPPED]'*"$LIBRARY/Group Containers/$TRASH_ID"* ]] || fail '废纸篓预览未标注共享容器'
# WHAT: 模拟取消操作；HOW: 通过标准输入发送空行并使用独立入口；WHY: 回车取消不能移动任何项目。
printf '\n' | TARGET_USER_HOME="$HOME_DIR" TARGET_SYSTEM_ROOT="$SYSTEM_DIR" /bin/bash "$TRASH_SCRIPT" "$TRASH_APP" >/dev/null
# WHAT: 验证取消后的路径；HOW: 确认应用和缓存目录仍然存在；WHY: 拒绝操作时用户数据不得变化。
[[ -d "$TRASH_APP" && -d "$LIBRARY/Caches/$TRASH_ID" ]] || fail '取消后仍移动了应用或缓存'
# WHAT: 模拟确认操作；HOW: 在测试夹具中向旧入口输入 yes；WHY: 检查明确授权后可以执行可恢复的移动。
printf 'yes\n' | TARGET_USER_HOME="$HOME_DIR" TARGET_SYSTEM_ROOT="$SYSTEM_DIR" /bin/bash "$TRASH_SCRIPT" "$TRASH_APP" >/dev/null
# WHAT: 检查移动结果；HOW: 验证原位置消失及新目录后缀；WHY: 同名应用必须分别保存在废纸篓中。
assert_absent "$TRASH_APP" "$LIBRARY/Caches/$TRASH_ID"
# WHAT: 验证同名文件保护；HOW: 同时检查旧标记和新应用包中的 plist；WHY: 移动操作不得覆盖旧内容。
[[ -f "$HOME_DIR/.Trash/Example Trash.app/keep" && -f "$HOME_DIR/.Trash/Example Trash.app.1/Contents/Info.plist" ]] || fail '废纸篓同名保护失败'
# WHAT: 核对缓存及共享状态；HOW: 比较废纸篓中的缓存和原有共享路径；WHY: 只处理已确认的应用专属项目。
[[ -d "$HOME_DIR/.Trash/$TRASH_ID" && -d "$LIBRARY/Group Containers/$TRASH_ID" ]] || fail '废纸篓范围不正确'
# WHAT: 输出卸载回归测试的通过提示；HOW: 让 echo 在全部断言通过后打印固定的 PASS 行；WHY: 单独运行时可确认卸载、残留复查和路径保护均已覆盖。
echo "PASS: 已卸载残留、完整清理、正常卸载及目标边界。"
