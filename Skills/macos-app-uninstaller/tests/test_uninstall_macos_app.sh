#!/bin/bash
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
SCRIPT="$ROOT/scripts/uninstall_macos_app.sh"
TEMP_DIR="$(cd "${TMPDIR:-/private/tmp}" && pwd -P)"
TEST_ROOT="$(mktemp -d "$TEMP_DIR/app-uninstaller-test.XXXXXX")"
trap 'rm -rf -- "$TEST_ROOT"' EXIT
HOME_DIR="$TEST_ROOT/home"
SYSTEM_DIR="$TEST_ROOT/system"
LIBRARY="$HOME_DIR/Library"
DATA="$HOME_DIR/.cc-switch"
ID="com.ccswitch.desktop"
OTHER_ID="$ID.other"
SUPPORT="$LIBRARY/Application Support/$ID"
PREF="$LIBRARY/Preferences/$ID.plist"
WEBKIT="$LIBRARY/WebKit/$ID"
AGENT="$SYSTEM_DIR/Library/LaunchDaemons/$ID.plist"
REPORT="$LIBRARY/Logs/DiagnosticReports/cc-switch-2026-12-01-123456.ips"
BYHOST="$LIBRARY/Preferences/ByHost/$ID.01234567-89ab-cdef-0123-456789abcdef.plist"
OUTSIDE="$TEST_ROOT/important"

mkdir -p "$DATA/logs" "$DATA/backups" "$SUPPORT" "$WEBKIT" \
  "$LIBRARY/Caches/$ID" "$LIBRARY/Caches/$OTHER_ID" "$LIBRARY/Logs/DiagnosticReports" \
  "$LIBRARY/Preferences/ByHost" "$LIBRARY/Saved Application State/$ID.savedState" \
  "$HOME_DIR/Applications" "$HOME_DIR/.codex" "$HOME_DIR/.claude" "$HOME_DIR/cc-switch" \
  "$SYSTEM_DIR/Applications" "$SYSTEM_DIR/Library/LaunchDaemons" "$OUTSIDE"
touch "$DATA/logs/current.log" "$DATA/cc-switch.db" "$DATA/backups/backup" \
  "$PREF" "$BYHOST" "$LIBRARY/Preferences/$OTHER_ID.plist" "$REPORT" \
  "$AGENT" "$SYSTEM_DIR/Library/LaunchDaemons/$OTHER_ID.plist" \
  "$HOME_DIR/cc-switch/document" "$HOME_DIR/.codex/config.toml" "$HOME_DIR/.claude/settings.json"
mkdir -p "$OUTSIDE/$ID" "$LIBRARY/Containers"
touch "$OUTSIDE/$ID/document"
ln -s "$OUTSIDE" "$LIBRARY/HTTPStorages"
ln -s "$OUTSIDE/$ID" "$LIBRARY/Containers/$ID"

run() {
  TARGET_USER_HOME="$HOME_DIR" TARGET_SYSTEM_ROOT="$SYSTEM_DIR" /bin/bash "$SCRIPT" "$@" </dev/null
}
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert_absent() {
  local path
  for path in "$@"; do
    [[ ! -e "$path" && ! -L "$path" ]] || fail "残留未删除：$path"
  done
}
expect_failure() {
  local expected="$1" output
  shift
  if output="$(run "$@" 2>&1)"; then fail "不应接受参数：$*"; fi
  [[ "$output" == *"$expected"* ]] || fail "未输出预期提示：$output"
}
write_plist() {
  mkdir -p "${1%/*}"
  cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>$2</string></dict></plist>
PLIST
}

expect_failure "unknown-app。已卸载的软件" "unknown-app"
expect_failure "有效的 Bundle ID" --bundle-id 'com.example.*'
expect_failure "系统应用" --bundle-id com.apple.finder
expect_failure "Fake.app。已经卸载时" "/not-installed/Fake.app"

# 已卸载的 CC Switch：默认预览和删除都覆盖整个专属数据目录。
report="$(run --dry-run cc-switch 2>&1)"
[[ "$report" == *"仅处理残留"* && "$report" == *"Bundle ID：$ID"* ]] || fail "未识别已卸载的 CC Switch"
[[ "$report" == *"[用户] $DATA"$'\n'* && "$report" == *"[用户] $PREF"* && "$report" == *"[系统] $AGENT"* ]] ||
  fail "默认预览没有列出整目录和持久数据"
[[ -f "$DATA/cc-switch.db" && -f "$DATA/backups/backup" && -f "$PREF" && -f "$AGENT" ]] || fail "预览修改了文件"

# 同前缀应用、普通目录、外部链接目标都保留；存在无法删除的残留时不能报告成功。
expect_failure "复查：仍有残留" 'CC Switch'
assert_absent "$DATA" "$SUPPORT" "$PREF" "$WEBKIT" "$BYHOST" "$LIBRARY/Caches/$ID" "$AGENT" "$REPORT" \
  "$LIBRARY/Saved Application State/$ID.savedState"
[[ -d "$LIBRARY/Caches/$OTHER_ID" && -f "$LIBRARY/Preferences/$OTHER_ID.plist" && -f "$SYSTEM_DIR/Library/LaunchDaemons/$OTHER_ID.plist" ]] || fail "误删同前缀应用"
[[ -f "$HOME_DIR/cc-switch/document" && -f "$HOME_DIR/.codex/config.toml" && -f "$HOME_DIR/.claude/settings.json" ]] || fail "误删其他工具配置或文档"
[[ -f "$OUTSIDE/$ID/document" && -L "$LIBRARY/HTTPStorages" && -L "$LIBRARY/Containers/$ID" ]] || fail "修改了符号链接或其目标"
expect_failure "仍有残留" cc-switch

# 模拟人工核实并移除符号链接后，再运行应无可清理项；旧 --purge-data 参数仍可用。
unlink "$LIBRARY/HTTPStorages"
unlink "$LIBRARY/Containers/$ID"
report="$(run --purge-data cc-switch 2>&1)"
[[ "$report" == *"没有可清理的项目"* ]] || fail "重复执行未报告无残留"

# 未内置的软件同样默认删除标准和 Bundle ID 精确匹配的隐蔽目录。
GENERIC_ID="com.example.removed"
GENERIC_SUPPORT="$LIBRARY/Application Support/$GENERIC_ID"
GROUP_DIR="$LIBRARY/Group Containers/$GENERIC_ID"
mkdir -p "$GENERIC_SUPPORT/backups" "$LIBRARY/Caches/$GENERIC_ID" "$LIBRARY/Application Scripts/$GENERIC_ID" \
  "$HOME_DIR/.config/$GENERIC_ID" "$HOME_DIR/.config/$GENERIC_ID.extra" \
  "$HOME_DIR/.local/share/$GENERIC_ID" "$HOME_DIR/.local/state/$GENERIC_ID" "$HOME_DIR/.cache/$GENERIC_ID" \
  "$HOME_DIR/.$GENERIC_ID" "$HOME_DIR/.removed" "$GROUP_DIR"
touch "$GENERIC_SUPPORT/store.db" "$GENERIC_SUPPORT/backups/backup" "$LIBRARY/Preferences/$GENERIC_ID.plist"
report="$(run --bundle-id "$GENERIC_ID")"
[[ "$report" == *"复查："*"未发现已识别的残留"* ]] || fail "清理后未报告复查成功"
assert_absent "$GENERIC_SUPPORT" "$LIBRARY/Caches/$GENERIC_ID" "$LIBRARY/Preferences/$GENERIC_ID.plist" \
  "$LIBRARY/Application Scripts/$GENERIC_ID" "$HOME_DIR/.config/$GENERIC_ID" "$HOME_DIR/.local/share/$GENERIC_ID" \
  "$HOME_DIR/.local/state/$GENERIC_ID" "$HOME_DIR/.cache/$GENERIC_ID" "$HOME_DIR/.$GENERIC_ID"
[[ -d "$GROUP_DIR" && -d "$HOME_DIR/.config/$GENERIC_ID.extra" && -d "$HOME_DIR/.removed" ]] ||
  fail "误删共享容器、同前缀目录或同名隐藏目录"

# 已核实的其他应用规则：只删 VS Code 正式版专属目录，保留共享及 Insiders 数据。
mkdir -p "$HOME_DIR/.vscode/extensions" "$LIBRARY/Application Support/Code/User" \
  "$HOME_DIR/.vscode-shared" "$HOME_DIR/.vscode-insiders"
touch "$LIBRARY/Application Support/Code/User/settings.json"
run --bundle-id com.microsoft.VSCode > "$TEST_ROOT/output" 2>&1
assert_absent "$HOME_DIR/.vscode" "$LIBRARY/Application Support/Code"
[[ -d "$HOME_DIR/.vscode-shared" && -d "$HOME_DIR/.vscode-insiders" ]] || fail "误删其他 VS Code 版本或共享数据"

# 相同应用名不是归属依据：别的 Bundle ID 不得套用此应用的专属路径。
FOREIGN_APP="$HOME_DIR/Applications/CC Switch.app"
write_plist "$FOREIGN_APP/Contents/Info.plist" 'cc-switch.app'
mkdir -p "$DATA/backups"
touch "$DATA/cc-switch.db" "$DATA/backups/backup"
run "$FOREIGN_APP" > "$TEST_ROOT/output" 2>&1
assert_absent "$FOREIGN_APP"
[[ -f "$DATA/cc-switch.db" && -f "$DATA/backups/backup" ]] || fail "相似 ID 错用了 CC Switch 专属目录"

# 父目录不可进入时，即使检查不到文件，也不能报告无残留。
BLOCKED_PARENT="$HOME_DIR/.local/state"
mkdir -p "$BLOCKED_PARENT/$GENERIC_ID"
if [[ "$(/usr/bin/id -u)" -ne 0 ]]; then
  chmod 000 "$BLOCKED_PARENT"
  status=0
  report="$(run --bundle-id "$GENERIC_ID" 2>&1)" || status=$?
  chmod 700 "$BLOCKED_PARENT"
  [[ "$status" -ne 0 && "$report" == *"[跳过] $BLOCKED_PARENT"* ]] || fail "无法读取的残留路径被误报为已清理"
fi
run --bundle-id "$GENERIC_ID" > "$TEST_ROOT/output" 2>&1
assert_absent "$BLOCKED_PARENT/$GENERIC_ID"

APP="$HOME_DIR/Applications/Example [Lab].app"
write_plist "$APP/Contents/Info.plist" "$GENERIC_ID"
write_plist "$APP/Contents/PlugIns/Test.appex/Contents/Info.plist" "$GENERIC_ID.helper"
touch "$LIBRARY/Preferences/$GENERIC_ID.plist" "$LIBRARY/Preferences/$GENERIC_ID.helper.plist"
# WHAT: 构造同名路径和前缀相同的邻居；HOW: 在测试配置根下创建两个目录；WHY: 验证名字线索不会扩大匹配或删除范围。
mkdir -p "$HOME_DIR/.config/Example [Lab]" "$HOME_DIR/.config/Example [Lab]-extra"
expect_failure "仍有 .app" --bundle-id "$GENERIC_ID"
expect_failure "未在" 'Example *'
report="$(run --dry-run 'example [lab]')"
[[ "$report" == *"$APP"* && "$report" == *"关联子 Bundle"* && -d "$APP" ]] || fail "正常卸载预览不正确"
# WHAT: 核对同名隐藏数据的报告边界；HOW: 比较精确候选行和前缀目录；WHY: 确保仅展示同名线索，不推断同前缀项目。
[[ "$report" == *"[待核实] $HOME_DIR/.config/Example [Lab]"$'\n'* && "$report" != *"$HOME_DIR/.config/Example [Lab]-extra"* ]] || fail "同名 XDG 路径应精确列为待核实"
run "$APP" > "$TEST_ROOT/output" 2>&1
[[ ! -e "$APP" && ! -e "$LIBRARY/Preferences/$GENERIC_ID.plist" && ! -e "$LIBRARY/Preferences/$GENERIC_ID.helper.plist" ]] || fail "正常卸载或子 Bundle 清理失败"
# WHAT: 核对同名和前缀目录都存续；HOW: 在实际执行测试后验证两个目录仍存在；WHY: 待核实线索不属于卸载计划。
[[ -d "$HOME_DIR/.config/Example [Lab]" && -d "$HOME_DIR/.config/Example [Lab]-extra" ]] || fail "误删待核实的 XDG 数据"

CC_APP="$SYSTEM_DIR/Applications/CC Switch.app"
write_plist "$CC_APP/Contents/Info.plist" "$GENERIC_ID"
expect_failure "${GENERIC_ID}）与已知 ID（${ID}）" cc-switch
write_plist "$CC_APP/Contents/Info.plist" "$ID"
report="$(run --dry-run cc-switch 2>&1)"
[[ "$report" == *"应用路径：$CC_APP"* && "$report" != *"仅处理残留"* ]] || fail "未按别名识别已安装的 .app"
write_plist "$HOME_DIR/Applications/ccswitch.app/Contents/Info.plist" "$ID"
expect_failure "多个候选" cc-switch
mkdir -p "$DATA/logs"
touch "$DATA/cc-switch.db" "$PREF"
run "$CC_APP" > "$TEST_ROOT/output" 2>&1
assert_absent "$CC_APP" "$DATA" "$PREF"

mv "$HOME_DIR/Applications/ccswitch.app" "$OUTSIDE/Renamed.app"
ln -s "$OUTSIDE/Renamed.app" "$HOME_DIR/Applications/Renamed.app"
expect_failure "仍有 .app" --bundle-id "$ID"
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
run "$MAGPIE_APP" > "$TEST_ROOT/output" 2>&1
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
run --cache-only --bundle-id "$MAGPIE_ID" > "$TEST_ROOT/output" 2>&1
# WHAT: 检查四个缓存目标已移除；HOW: 用同一缺失断言检查短名和精确 ID 路径；WHY: 缓存模式需真正完成清理。
assert_absent "$MAGPIE_CACHE" "$LIBRARY/Caches/magpie" "$HOME_DIR/.cache/$MAGPIE_ID" "$LIBRARY/Caches/$MAGPIE_ID"
# L1 WHAT: 核对配置、备份和资源库仍在；HOW: 检查设置文件、恢复样本和原有技能链接；WHY: 仅缓存模式不能妨碍 Agent 恢复和使用技能。
# L2 WHAT: 核对启动项、日志和邻居保留；HOW: 检查原对象和非精确 ID 目录；WHY: 不把其他残留和相似应用一并删除。
[[ -f "$MAGPIE_CONFIG/settings.json" && -f "$MAGPIE_CONFIG/auto-backups/backup" && -f "$HOME_DIR/.config/opencode/skills/SKILL.md" &&
    -f "$MAGPIE_AGENT" && -f "$LIBRARY/Logs/magpie/app.log" && -d "$LIBRARY/Caches/$MAGPIE_ID.extra" ]] || fail "仅缓存模式修改了其他数据"

# WHAT: 模拟资源库已移走以及应用已卸载后仍有设置；HOW: 在夹具内转移资源库并补写配置；WHY: 覆盖可移除整份空配置目录的情况。
mv "$MAGPIE_CONFIG/library" "$OUTSIDE/magpie-library"
# WHAT: 恢复一个待清理设置文件；HOW: 仅在临时配置目录创建；WHY: 测试只清理数据时无需应用包。
touch "$MAGPIE_CONFIG/settings.json"
# WHAT: 用已核实 ID 预览残留；HOW: 调用 --bundle-id 且不传应用路径；WHY: 验证应用缺失后仍能加载短名规则。
report="$(run --dry-run --bundle-id "$MAGPIE_ID")"
# WHAT: 核对独立残留模式；HOW: 检查模式提示和配置文件；WHY: 避免退回只检查以 Bundle ID 命名的目录。
[[ "$report" == *"仅处理残留"* && "$report" == *"[用户] $MAGPIE_CONFIG/settings.json"* ]] || fail "Bundle ID 模式遗漏了 Magpie 的短名目录"
# WHAT: 通过名字清理已卸载应用的数据；HOW: 用内置别名运行执行模式；WHY: 验证没有 .app 时仍能识别 Magpie。
run magpie > "$TEST_ROOT/output" 2>&1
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
run --purge-magpie-config --bundle-id "$MAGPIE_ID" > "$TEST_ROOT/output" 2>&1
# WHAT: 检查配置根已删除；HOW: 检查路径和链接均不存在；WHY: 确保包括原来保留的资源库在内都不再留在根下。
assert_absent "$MAGPIE_CONFIG"
# WHAT: 核对目录外对象均保留；HOW: 验证缓存链接、外部技能及其他工具的技能链接仍存在；WHY: 整目录清理只能触及明确批准的目录。
[[ -L "$MAGPIE_CACHE" && -f "$OUTSIDE/magpie-library/skills/SKILL.md" && -L "$HOME_DIR/.config/opencode/skills" ]] || fail "Magpie 整配置目录清理越界"
# WHAT: 核对重复执行结果；HOW: 对已删除配置再次运行并检查无候选；WHY: 其他范围的缓存链接不应阻挡本模式完成。
report="$(run --purge-magpie-config --bundle-id "$MAGPIE_ID")"
# WHAT: 断言仅配置模式成功复查；HOW: 匹配没有可清理项目的提示；WHY: 避免在配置根不存在时误报失败或触及别处。
[[ "$report" == *"没有可清理的项目"* ]] || fail "Magpie 整配置目录清理重复执行不正确"

echo "PASS: 已卸载残留、完整清理、正常卸载及目标边界。"
