#!/bin/bash

set -o pipefail

usage() {
  cat <<'EOF'
用法：
  uninstall_macos_app.sh "软件名"                 卸载并完整清理已识别的应用数据
  uninstall_macos_app.sh "/路径/软件.app"         按应用路径卸载
  uninstall_macos_app.sh --dry-run "软件名"       只预览，不删除
  uninstall_macos_app.sh --bundle-id ID           完整清理已卸载应用的残留；ID 必须已核实
  uninstall_macos_app.sh --purge-data "软件名"    兼容旧命令，与默认完整清理相同
  uninstall_macos_app.sh                         交互输入软件名

默认永久删除已识别的应用专属设置、数据库、备份和缓存（例如整个 ~/.cc-switch）。
不经过废纸篓；如需保留数据，请先备份并用 --dry-run 核对清单。
需要删除系统文件时会弹出 macOS 管理员授权窗口。
EOF
}

die() { printf '错误：%s\n' "$2" >&2; exit "$1"; }
canonical_dir() { CDPATH= cd -P -- "$1" && pwd -P; }
valid_bundle_id() { [[ "$1" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]]; }
lower_ascii() { printf '%s' "$1" | LC_ALL=C /usr/bin/tr '[:upper:]' '[:lower:]'; }

MODE="execute"
REQUESTED_ID=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) MODE="dry-run"; shift ;;
    --purge-data) shift ;;
    --bundle-id)
      [[ -z "$REQUESTED_ID" ]] && valid_bundle_id "${2:-}" || die 2 "--bundle-id 需要一个有效的 Bundle ID。"
      REQUESTED_ID="$2"
      shift 2
      ;;
    --help|-h) usage; exit 0 ;;
    --) shift; break ;;
    -*) die 2 "未知选项：$1" ;;
    *) break ;;
  esac
done

[[ $# -le 1 ]] || die 2 "请只传入一个软件名或 .app 路径，选项应放在名称前。"
QUERY="${1:-}"
if [[ -n "$REQUESTED_ID" ]]; then
  [[ $# -eq 0 ]] || die 2 "--bundle-id 不可与软件名或 .app 路径一起使用。"
else
  if [[ $# -eq 0 ]]; then
    [[ -t 0 ]] || die 2 "非交互环境必须提供软件名、.app 路径或 --bundle-id。"
    read -r -p "请输入要卸载的软件名或 .app 路径：" QUERY
  fi
  [[ -n "$QUERY" && ! "$QUERY" =~ [[:cntrl:]] ]] || die 2 "软件名为空或包含控制字符。"
fi

ORIGINAL_HOME="$(canonical_dir "${TARGET_USER_HOME:-$HOME}" 2>/dev/null)" &&
  [[ "$ORIGINAL_HOME" != / ]] || die 2 "无法确定用户主目录。"
TARGET_UID="${TARGET_USER_UID:-$(/usr/bin/stat -f %u "$ORIGINAL_HOME" 2>/dev/null || /usr/bin/id -u)}"
[[ "$TARGET_UID" =~ ^[0-9]+$ ]] || die 2 "无效的用户 UID。"

# 测试时替换系统目录，不发起提权，也不停止真实进程和启动项。
SYSTEM_ROOT=""
if [[ -n "${TARGET_SYSTEM_ROOT:-}" ]]; then
  [[ -n "${TARGET_USER_HOME:-}" ]] || die 2 "使用测试根目录时必须显式指定测试用户目录。"
  SYSTEM_ROOT="$(canonical_dir "$TARGET_SYSTEM_ROOT" 2>/dev/null)" &&
    [[ "$SYSTEM_ROOT" != / ]] || die 2 "无效的测试根目录。"
fi
SYSTEM_APPS="$SYSTEM_ROOT/Applications"
SYSTEM_LIBRARY="$SYSTEM_ROOT/Library"

# 仅验证已限定的路径；残留目标及其上级目录不能通过符号链接指向别处。
physical_target() {
  local path="$1" parent resolved
  [[ "$path" == /* && ! -L "$path" && ! "$path" =~ [[:cntrl:]] ]] || return 1
  parent="${path%/*}"
  parent="${parent:-/}"
  resolved="$(canonical_dir "$parent" 2>/dev/null)" || return 1
  [[ "$resolved" == "$parent" ]]
}

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null
}

# 已知的 cask 名称/别名只用于定位应用；专属路径规则随后仅按实际或已核实的 ID 启用。
load_profile() {
  case "$(lower_ascii "$1")" in
    com.ccswitch.desktop)
      PROFILE_ID="com.ccswitch.desktop"
      PROFILE_NAME="CC Switch"
      PROFILE_ALIASES=("$PROFILE_NAME.app" cc-switch.app ccswitch.app "$PROFILE_ID.app")
      ;;
    com.microsoft.vscode)
      PROFILE_ID="com.microsoft.VSCode"
      PROFILE_NAME="Visual Studio Code"
      PROFILE_ALIASES=("$PROFILE_NAME.app")
      ;;
    *)
      PROFILE_ID=""
      PROFILE_NAME=""
      PROFILE_ALIASES=()
      ;;
  esac
}

EXPECTED_ID="$REQUESTED_ID"
WANTED_APPS=()
if [[ -n "$REQUESTED_ID" ]]; then
  load_profile "$REQUESTED_ID"
  EXPECTED_ID="${PROFILE_ID:-$REQUESTED_ID}"
elif [[ -n "$QUERY" && "$QUERY" != */* ]]; then
  app_query="${QUERY%.[aA][pP][pP]}"
  case "$(lower_ascii "$app_query")" in
    cc-switch|"cc switch"|ccswitch) load_profile com.ccswitch.desktop ;;
    visual-studio-code|"visual studio code"|"vs code") load_profile com.microsoft.VSCode ;;
    *) load_profile "$app_query" ;;
  esac
  if [[ -n "$PROFILE_ID" ]]; then
    EXPECTED_ID="$PROFILE_ID"
    WANTED_APPS=("${PROFILE_ALIASES[@]}" "$app_query.app")
  else
    WANTED_APPS=("${QUERY%.[aA][pP][pP]}.app")
  fi
fi

find_apps() (
  local root candidate wanted plist name_matches
  shopt -s nocasematch
  while IFS= read -r -d '' candidate; do
    name_matches=0
    for wanted in "${WANTED_APPS[@]}"; do
      [[ "${candidate##*/}" != "$wanted" ]] || { name_matches=1; break; }
    done
    # 链接指向的应用也可能仍在使用；仅用其 plist 识别，不将链接或目标加入删除清单。
    plist="$candidate/Contents/Info.plist"
    if [[ "$name_matches" -eq 1 ]] ||
      { [[ -n "$EXPECTED_ID" && -f "$plist" ]] && [[ "$(plist_value "$plist" CFBundleIdentifier)" == "$EXPECTED_ID" ]]; }; then
      printf '%s\0' "$candidate"
    fi
  done < <(
    for root in "$SYSTEM_APPS" "$ORIGINAL_HOME/Applications"; do
      [[ -d "$root" ]] && physical_target "$root" || continue
      /usr/bin/find -P "$root" -mindepth 1 -maxdepth 3 \
        \( -type d -o -type l \) -iname '*.app' -prune -print0 2>/dev/null
    done
  )
)

APP_PATH=""
APP_CANDIDATES=()
if [[ "$QUERY" == */* || ( "$QUERY" == *.[aA][pP][pP] && ( -e "$QUERY" || -L "$QUERY" ) ) ]]; then
  path="${QUERY%/}"
  [[ "$path" == *.[aA][pP][pP] && -d "$path" && ! -L "$path" ]] ||
    die 1 "不是可卸载的 .app 目录：${QUERY}。已经卸载时请用软件名或 --bundle-id。"
  parent="$(canonical_dir "$(/usr/bin/dirname -- "$path")" 2>/dev/null)" || die 1 "无法访问应用路径：$QUERY"
  APP_PATH="${parent%/}/${path##*/}"
else
  while IFS= read -r -d '' path; do APP_CANDIDATES+=("$path"); done < <(find_apps)
  if [[ -n "$REQUESTED_ID" && "${#APP_CANDIDATES[@]}" -gt 0 ]]; then
    printf '  %s\n' "${APP_CANDIDATES[@]}" >&2
    die 1 "该 Bundle ID 在应用目录中仍有 .app，请先按完整 .app 路径卸载。"
  fi
  if [[ "${#APP_CANDIDATES[@]}" -gt 1 ]]; then
    if [[ ! -t 0 ]]; then
      printf '  %s\n' "${APP_CANDIDATES[@]}" >&2
      die 1 "找到多个候选，请改用完整 .app 路径。"
    fi
    echo "找到多个应用："
    select selected in "${APP_CANDIDATES[@]}"; do
      [[ -n "$selected" ]] && { APP_PATH="$selected"; break; }
    done
    [[ -n "$APP_PATH" ]] || die 1 "未选择应用，操作已取消。"
  else
    APP_PATH="${APP_CANDIDATES[0]}"
  fi
fi

APP_NAME=""
BUNDLE_IDS=()
if [[ -n "$APP_PATH" ]]; then
  INFO_PLIST="$APP_PATH/Contents/Info.plist"
  [[ -f "$INFO_PLIST" ]] && physical_target "$INFO_PLIST" ||
    die 1 "应用缺少可安全读取的 Info.plist：$APP_PATH"
  BUNDLE_ID="$(plist_value "$INFO_PLIST" CFBundleIdentifier)"
  valid_bundle_id "$BUNDLE_ID" || die 1 "无法读取有效的 Bundle ID：$APP_PATH"
  [[ -z "$EXPECTED_ID" || "$(lower_ascii "$BUNDLE_ID")" == "$(lower_ascii "$EXPECTED_ID")" ]] ||
    die 1 "应用的 Bundle ID（${BUNDLE_ID}）与已知 ID（${EXPECTED_ID}）不符，已中止。"

  APP_NAME="$(plist_value "$INFO_PLIST" CFBundleDisplayName)"
  [[ -n "$APP_NAME" ]] || APP_NAME="$(plist_value "$INFO_PLIST" CFBundleName)"
  [[ -n "$APP_NAME" ]] || APP_NAME="${APP_PATH##*/}"
  APP_NAME="${APP_NAME%.[aA][pP][pP]}"
  # 不用不安全的显示名称拼接路径，仍可按已核实的 ID 收集。
  case "$APP_NAME" in .|..|*/*) APP_NAME="" ;; esac
  [[ ! "$APP_NAME" =~ [[:cntrl:]] ]] || APP_NAME=""

  while IFS= read -r -d '' child_plist; do
    child_id="$(plist_value "$child_plist" CFBundleIdentifier)"
    [[ "$child_id" == "$BUNDLE_ID".* ]] && valid_bundle_id "$child_id" || continue
    duplicate=0
    for known_id in "${BUNDLE_IDS[@]}"; do
      [[ "$known_id" == "$child_id" ]] && duplicate=1
    done
    [[ "$duplicate" -eq 1 ]] || BUNDLE_IDS+=("$child_id")
  done < <(/usr/bin/find -P "$APP_PATH/Contents" -maxdepth 8 -type f -name Info.plist -print0 2>/dev/null)
else
  [[ -n "$EXPECTED_ID" ]] || die 1 "未在 /Applications 或 ~/Applications 找到应用：${QUERY}。已卸载的软件请用 --bundle-id 指定已核实的 Bundle ID。"
  BUNDLE_ID="$EXPECTED_ID"
  case "$(lower_ascii "$BUNDLE_ID")" in com.apple|com.apple.*) die 1 "不按 Bundle ID 清理 macOS 系统应用数据。" ;; esac
fi
BUNDLE_IDS=("$BUNDLE_ID" "${BUNDLE_IDS[@]}")
load_profile "$BUNDLE_ID"

remember_blocked() {
  local blocked
  for blocked in "${SKIPPED_TARGETS[@]}"; do
    [[ "$blocked" != "$1" ]] || return 0
  done
  SKIPPED_TARGETS+=("$1")
}

target_parent_is_checkable() {
  local parent="${1%/*}"
  parent="${parent:-/}"
  if [[ ! -e "$parent" && ! -L "$parent" ]]; then
    # 覆盖祖先目录无法进入时，test -e 将“无法访问”误判为“不存在”的情况。
    while [[ "$parent" != / && ! -e "$parent" && ! -L "$parent" ]]; do
      parent="${parent%/*}"
      parent="${parent:-/}"
    done
    [[ -d "$parent" && -x "$parent" ]] || { remember_blocked "$parent"; return 1; }
    return 1
  fi
  if [[ ! -d "$parent" || ! -x "$parent" ]]; then
    remember_blocked "$parent"
    return 1
  fi
  # 符号链接父目录下只识别精确候选；存在时由 physical_target 拒绝删除。
  return 0
}

add_if_exists() {
  local scope="$1" path existing duplicate
  shift
  for path in "$@"; do
    target_parent_is_checkable "$path" || continue
    [[ -e "$path" || -L "$path" ]] || continue
    duplicate=0
    for existing in "${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}" "${SKIPPED_TARGETS[@]}"; do
      [[ "$existing" != "$path" ]] || { duplicate=1; break; }
    done
    [[ "$duplicate" -eq 0 ]] || continue
    if ! physical_target "$path"; then
      remember_blocked "$path"
    elif [[ "$scope" == user ]]; then
      USER_TARGETS+=("$path")
    else
      SYSTEM_TARGETS+=("$path")
    fi
  done
}

can_list_dir() {
  target_parent_is_checkable "$1" || return 1
  if [[ -d "$1" ]]; then
    [[ -r "$1" && -x "$1" ]] && physical_target "$1" && return 0
    remember_blocked "$1"
  fi
  return 1
}

collect_exact_targets() {
  local library="$ORIGINAL_HOME/Library" system="$SYSTEM_LIBRARY"
  local path current_id suffix name byhost="$ORIGINAL_HOME/Library/Preferences/ByHost"
  local report_names=("$BUNDLE_ID")
  local uuid='[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}'
  USER_TARGETS=()
  SYSTEM_TARGETS=()
  SKIPPED_TARGETS=()

  if [[ "$APP_PATH" == "$SYSTEM_APPS"/* || "$APP_PATH" == "$SYSTEM_LIBRARY"/* ]]; then
    add_if_exists system "$APP_PATH"
  elif [[ -n "$APP_PATH" ]]; then
    add_if_exists user "$APP_PATH"
  fi

  for name in "$APP_NAME" "$PROFILE_NAME"; do
    [[ -n "$name" ]] || continue
    report_names+=("$name")
    add_if_exists user "$library/Application Support/$name" "$library/Caches/$name" "$library/Logs/$name"
    add_if_exists system "$system/Application Support/$name" "$system/Logs/$name"
  done

  case "$PROFILE_ID" in
    com.ccswitch.desktop)
      # Homebrew Cask 的 macOS zap 清单明确列出此应用专属目录。
      add_if_exists user "$ORIGINAL_HOME/.cc-switch"
      report_names+=(cc-switch)
      ;;
    com.microsoft.VSCode)
      # 正式版的专属数据；不碰 .vscode-shared、Insiders 和项目内的 .vscode。
      add_if_exists user "$ORIGINAL_HOME/.vscode" "$library/Application Support/Code"
      ;;
  esac

  for current_id in "${BUNDLE_IDS[@]}"; do
    add_if_exists user \
      "$library/Caches/$current_id" "$library/Logs/$current_id" \
      "$library/Saved Application State/$current_id.savedState" \
      "$library/LaunchAgents/$current_id.plist"
    add_if_exists system \
      "$system/Caches/$current_id" "$system/Logs/$current_id" \
      "$system/LaunchAgents/$current_id.plist" "$system/LaunchDaemons/$current_id.plist" \
      "$system/PrivilegedHelperTools/$current_id"
    add_if_exists user \
      "$library/Application Support/$current_id" "$library/Preferences/$current_id.plist" \
      "$library/HTTPStorages/$current_id" "$library/HTTPStorages/$current_id.binarycookies" \
      "$library/WebKit/$current_id" "$library/Containers/$current_id" \
      "$library/Application Scripts/$current_id" "$library/Cookies/$current_id.binarycookies"
    # 不从系统命名空间的 App（例如 App Store 中的 Apple 软件）推导主目录内的路径。
    case "$(lower_ascii "$current_id")" in
      com.apple|com.apple.*) ;;
      *)
        add_if_exists user "$ORIGINAL_HOME/.config/$current_id" "$ORIGINAL_HOME/.cache/$current_id" \
          "$ORIGINAL_HOME/.local/share/$current_id" "$ORIGINAL_HOME/.local/state/$current_id" \
          "$ORIGINAL_HOME/.$current_id"
        ;;
    esac
    add_if_exists system \
      "$system/Application Support/$current_id" "$system/Preferences/$current_id.plist"

    # 只匹配真实的 ByHost 后缀，不按 ID 前缀删除其他应用的偏好。
    if can_list_dir "$byhost"; then
      for path in "$byhost/$current_id".*.plist; do
        suffix="${path##*/}"
        suffix="${suffix#"$current_id".}"
        [[ "$suffix" =~ ^($uuid|[[:xdigit:]]{12})\.plist$ ]] && add_if_exists user "$path"
      done
    fi
  done

  if can_list_dir "$library/Logs/DiagnosticReports"; then
    for name in "${report_names[@]}"; do
      for path in "$library/Logs/DiagnosticReports/$name"[-_][0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*; do
        [[ -f "$path" ]] || continue
        case "$path" in *.ips|*.crash|*.hang|*.spin|*.diag) add_if_exists user "$path" ;; esac
      done
    done
  fi
  if can_list_dir "$library/Application Support/CrashReporter"; then
    for name in "${report_names[@]}"; do
      for path in "$library/Application Support/CrashReporter/$name"_*.plist; do
        suffix="${path##*/}"
        suffix="${suffix#"$name"_}"
        [[ -f "$path" && "$suffix" =~ ^$uuid\.plist$ ]] && add_if_exists user "$path"
      done
    done
  fi

  local recent="$library/Application Support/com.apple.sharedfilelist"
  if can_list_dir "$recent"; then
    while IFS= read -r -d '' path; do add_if_exists user "$path"; done < <(
      /usr/bin/find -P "$recent" -maxdepth 4 -type f \
        \( -iname "$BUNDLE_ID.sfl" -o -iname "$BUNDLE_ID.sfl[0-9]" \) -print0 2>/dev/null
    )
  fi
}

collect_exact_targets

printf '已识别：%s\n' "${APP_NAME:-${PROFILE_NAME:-$BUNDLE_ID}}"
if [[ -n "$APP_PATH" ]]; then
  printf '应用路径：%s\n' "$APP_PATH"
else
  echo "未在标准应用目录找到应用本体，仅处理残留。"
fi
printf 'Bundle ID：%s\n' "$BUNDLE_ID"
if [[ "${#BUNDLE_IDS[@]}" -gt 1 ]]; then
  echo "关联子 Bundle："
  printf '  %s\n' "${BUNDLE_IDS[@]:1}"
fi
echo "将永久清理以下明确关联项目（含应用专属设置、数据库和备份）："
if [[ "${#USER_TARGETS[@]}" -gt 0 ]]; then
  printf '  [用户] %s\n' "${USER_TARGETS[@]}"
else
  echo "  [用户]（无）"
fi
if [[ "${#SYSTEM_TARGETS[@]}" -gt 0 ]]; then
  printf '  [系统] %s\n' "${SYSTEM_TARGETS[@]}"
else
  echo "  [系统]（无）"
fi
if [[ "${#SKIPPED_TARGETS[@]}" -gt 0 ]]; then
  echo "以下路径无法安全检查或删除（如符号链接或权限不足）："
  printf '  [跳过] %s\n' "${SKIPPED_TARGETS[@]}"
fi

if [[ "$MODE" == "dry-run" ]]; then
  echo "预览完成，未做修改。"
  exit 0
fi
if [[ "${#USER_TARGETS[@]}" -eq 0 && "${#SYSTEM_TARGETS[@]}" -eq 0 ]]; then
  [[ "${#SKIPPED_TARGETS[@]}" -eq 0 ]] || die 1 "仍有残留未清理，请核实以上跳过的路径。"
  echo "在检查范围内没有可清理的项目，未做修改。"
  exit 0
fi

NEEDS_ADMIN=0
if [[ "$(/usr/bin/id -u)" -ne 0 ]]; then
  for target in "${SYSTEM_TARGETS[@]}"; do
    if [[ ! -w "${target%/*}" ]]; then
      NEEDS_ADMIN=1
      break
    fi
  done
fi

if [[ "$NEEDS_ADMIN" -eq 1 ]]; then
  [[ -z "$SYSTEM_ROOT" ]] || die 1 "测试根目录不允许提权。"
  script_dir="$(canonical_dir "$(/usr/bin/dirname -- "$0")")" || exit 1
  if [[ -n "$APP_PATH" ]]; then
    retry_args=(-- "$APP_PATH")
  else
    retry_args=(--bundle-id "$BUNDLE_ID")
  fi
  echo "需要管理员权限，正在请求 macOS 授权窗口…"
  /usr/bin/osascript - "$script_dir/${0##*/}" "$ORIGINAL_HOME" "$TARGET_UID" "${retry_args[@]}" <<'APPLESCRIPT'
on run argv
  set commandText to "/usr/bin/env TARGET_USER_HOME=" & quoted form of (item 2 of argv) & " TARGET_USER_UID=" & quoted form of (item 3 of argv) & " /bin/bash " & quoted form of (item 1 of argv)
  repeat with i from 4 to (count argv)
    set commandText to commandText & " " & quoted form of (item i of argv)
  end repeat
  do shell script commandText with administrator privileges
end run
APPLESCRIPT
  exit $?
fi

if [[ -z "$SYSTEM_ROOT" ]]; then
  echo "正在停止相关进程和启动项…"
  for target in "${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}"; do
    physical_target "$target" || continue
    case "$target" in
      /Library/LaunchDaemons/*.plist) /bin/launchctl bootout system "$target" 2>/dev/null || true ;;
      /Library/LaunchAgents/*.plist|"$ORIGINAL_HOME"/Library/LaunchAgents/*.plist)
        /bin/launchctl bootout "gui/$TARGET_UID" "$target" 2>/dev/null || true ;;
    esac
  done
  if [[ -n "$APP_PATH" ]]; then
    while read -r pid executable; do
      case "$executable" in
        "$APP_PATH"/Contents/*) kill -TERM "$pid" 2>/dev/null || true ;;
      esac
  done < <(/bin/ps -axww -o pid=,comm=)
  fi
fi

remove_target() (
  local parent="${1%/*}" leaf="./${1##*/}" parent_device target_device
  parent="${parent:-/}"
  # 从已核对的父目录执行，避免删除时再次沿绝对路径经过被替换的上级目录。
  CDPATH= cd -P -- "$parent" && [[ "$(pwd -P)" == "$parent" && ! -L "$leaf" ]] || return 1
  if [[ -d "$leaf" ]]; then
    parent_device="$(/usr/bin/stat -f %d .)" && target_device="$(/usr/bin/stat -f %d "$leaf")" || return 1
    [[ "$parent_device" == "$target_device" ]] || return 1
  fi
  /bin/rm -rfx -- "$leaf" && [[ ! -e "$leaf" && ! -L "$leaf" ]]
)

deleted=0
failed=0
for target in "${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}"; do
  [[ -e "$target" || -L "$target" ]] || continue
  if remove_target "$target"; then
    echo "已删除：$target"
    deleted=$((deleted + 1))
  else
    echo "删除失败：$target" >&2
    failed=$((failed + 1))
  fi
done

echo "完成：删除 $deleted 项，失败 $failed 项。"
collect_exact_targets
if [[ "${#USER_TARGETS[@]}" -gt 0 || "${#SYSTEM_TARGETS[@]}" -gt 0 || "${#SKIPPED_TARGETS[@]}" -gt 0 ]]; then
  echo "复查：仍有残留（未删除、已重新生成或因路径不安全而跳过）：" >&2
  printf '  %s\n' "${USER_TARGETS[@]}" "${SYSTEM_TARGETS[@]}" "${SKIPPED_TARGETS[@]}" >&2
  exit 1
fi
echo "复查：在检查范围内未发现已识别的残留。"
[[ "$failed" -eq 0 ]]
