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
expect_failure "仍有 .app" --bundle-id "$GENERIC_ID"
expect_failure "未在" 'Example *'
report="$(run --dry-run 'example [lab]')"
[[ "$report" == *"$APP"* && "$report" == *"关联子 Bundle"* && -d "$APP" ]] || fail "正常卸载预览不正确"
run "$APP" > "$TEST_ROOT/output" 2>&1
[[ ! -e "$APP" && ! -e "$LIBRARY/Preferences/$GENERIC_ID.plist" && ! -e "$LIBRARY/Preferences/$GENERIC_ID.helper.plist" ]] || fail "正常卸载或子 Bundle 清理失败"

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

echo "PASS: 已卸载残留、完整清理、正常卸载及目标边界。"
