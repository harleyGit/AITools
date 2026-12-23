#!/bin/bash

set -o pipefail

usage() {
  # L1 WHAT: 开始打印帮助；HOW: 使用字面定界符把文案交给 cat；WHY: 保留示例和路径的原样。
  # L2 WHAT: 标出调用说明；HOW: 输出用法标题；WHY: 便于定位参数示例。
  # L3 WHAT: 说明名称模式；HOW: 展示单个软件名参数；WHY: 区分默认执行和只读预览。
  # L4 WHAT: 说明路径模式；HOW: 展示带引号的应用路径；WHY: 支持文件名含空格的应用。
  # L5 WHAT: 说明只读预览；HOW: 展示 --dry-run；WHY: 删除前能先核对具体路径。
  # L6 WHAT: 说明按标识定位残留；HOW: 展示 --bundle-id；WHY: 应用包已删除时仍需核实身份。
  # L7 WHAT: 说明旧参数兼容性；HOW: 列出 --purge-data 的等效用法；WHY: 避免误以为默认保留数据。
  # L8 WHAT: 说明交互入口；HOW: 展示不带参数的形式；WHY: 终端用户可以输入应用名。
  # L9 WHAT: 说明 Magpie 缓存模式；HOW: 展示缓存选项与已核实标识的组合；WHY: 在恢复 Agent 前可以单独清理可重建数据。
  # L10 WHAT: 说明 Magpie 配置目录模式；HOW: 展示只删除该目录的显式参数；WHY: 包含资源库的永久删除需要单独选择。
  # L12 WHAT: 说明默认删除内容；HOW: 列举设置与备份等专属数据；WHY: 清理会影响重新安装后的状态。
  # L13 WHAT: 说明删除不可撤销；HOW: 提示备份和预览；WHY: 删除不会经过废纸篓。
  # L14 WHAT: 提示 Magpie 的依赖关系；HOW: 提醒完整清理前恢复接入的工具且默认保留资源库；WHY: 恢复 Agent 配置可能需要原有设置。
  # L15 WHAT: 解释待核实项；HOW: 标明同名路径不随卸载删除；WHY: 名称不能证明数据归属。
  # L16 WHAT: 说明权限对话框；HOW: 指出由 macOS 发起授权；WHY: 用户能识别系统级操作的提示。
  # L17 WHAT: 结束帮助正文；HOW: 使用匹配的定界符；WHY: 隔离后续 Shell 代码和文案。
  cat <<'EOF'
用法：
  uninstall_macos_app.sh "软件名"                 卸载并完整清理已识别的应用数据
  uninstall_macos_app.sh "/路径/软件.app"         按应用路径卸载
  uninstall_macos_app.sh --dry-run "软件名"       只预览，不删除
  uninstall_macos_app.sh --bundle-id ID           完整清理已卸载应用的残留；ID 必须已核实
  uninstall_macos_app.sh --purge-data "软件名"    兼容旧命令，与默认完整清理相同
  uninstall_macos_app.sh                         交互输入软件名
  uninstall_macos_app.sh --cache-only --bundle-id com.yetone.magpie   仅清理已卸载 Magpie 的缓存
  uninstall_macos_app.sh --purge-magpie-config --bundle-id com.yetone.magpie   只删除整个 ~/.config/magpie（含资源库）

默认永久删除已识别的应用专属设置、数据库、备份和缓存（例如整个 ~/.cc-switch）。
不经过废纸篓；如需保留数据，请先备份并用 --dry-run 核对清单。
Magpie：完整清理前先断开已接入的 Agent 并恢复其配置；默认保留 Magpie 资源库。
仅凭名称发现的隐藏目录标为「待核实」，不会随卸载删除。
需要删除系统文件时会弹出 macOS 管理员授权窗口。
EOF
}

die() { printf '错误：%s\n' "$2" >&2; exit "$1"; }
canonical_dir() { CDPATH= cd -P -- "$1" && pwd -P; }
valid_bundle_id() { [[ "$1" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]]; }
lower_ascii() { printf '%s' "$1" | LC_ALL=C /usr/bin/tr '[:upper:]' '[:lower:]'; }

MODE="execute"
REQUESTED_ID=""
# WHAT: 初始化 Magpie 的限定清理范围；HOW: 留空代表沿用默认范围；WHY: 只有显式选项才限制到缓存或整个配置目录。
MAGPIE_SCOPE=""
# WHAT: 记录是否显式请求完整清理；HOW: 单独跟踪旧参数；WHY: 不能同时接受相互冲突的清理范围。
PURGE_DATA=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) MODE="dry-run"; shift ;;
    # WHAT: 识别两个 Magpie 限定范围选项；HOW: 用独立分支接收准确的参数名；WHY: 缓存模式和整目录模式不能扩大为同一次清理。
    --cache-only|--purge-magpie-config)
      # WHAT: 拒绝在同一调用选择两个范围；HOW: 只允许首次选择或重复相同参数；WHY: 不能因参数顺序意外删除资源库。
      [[ -z "$MAGPIE_SCOPE" || "$MAGPIE_SCOPE" == "$1" ]] || die 2 "--cache-only 与 --purge-magpie-config 不可同用。"
      # WHAT: 保存调用者选择的范围；HOW: 记录当前选项并移动参数指针；WHY: 预览、执行和复查必须采用同一范围。
      MAGPIE_SCOPE="$1"
      # WHAT: 继续读取其余选项；HOW: 消耗已识别的范围参数；WHY: Bundle ID 和预览选项仍需正常解析。
      shift
      # WHAT: 完成限定范围选项处理；HOW: 结束此分支；WHY: 不落入其他清理选项。
      ;;
    # WHAT: 保留完整清理参数的兼容性；HOW: 记录是否传入后继续解析；WHY: 默认效果不变，同时可拒绝与限定范围混用。
    --purge-data) PURGE_DATA=1; shift ;;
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

# WHAT: 校验限定模式的范围和目标；HOW: 要求确切 Magpie Bundle ID 且未传入完整清理选项；WHY: 避免误处理其他应用或扩大范围。
if [[ -n "$MAGPIE_SCOPE" ]]; then
  # WHAT: 拒绝不支持的组合；HOW: 比较标准化的请求 ID 和完整清理开关；WHY: 在扫描前明确目标身份与清理范围。
  [[ "$PURGE_DATA" -eq 0 && "$(lower_ascii "$REQUESTED_ID")" == com.yetone.magpie ]] ||
    # WHAT: 给出限定模式的合法用法；HOW: 以参数错误退出并列出当前选项要求；WHY: 不能在范围不明时继续执行。
    die 2 "$MAGPIE_SCOPE 仅与 --bundle-id com.yetone.magpie 同用，不可与 --purge-data 同用。"
  # WHAT: 结束范围校验；HOW: 关闭条件；WHY: 后续沿用按 ID 拒绝已安装应用的检查。
fi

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
    # WHAT: 选中 Magpie 的已核实规则；HOW: 匹配标准化后的完整 Bundle ID；WHY: 同名应用不共享此规则。
    com.yetone.magpie)
      # WHAT: 记录正式 Bundle ID；HOW: 使用 Magpie 的 macOS 标识；WHY: 应用卸载后也能确认数据归属。
      PROFILE_ID="com.yetone.magpie"
      # WHAT: 提供 Magpie 的标准名称；HOW: 使用官方的短名；WHY: 应用包不在时仍能识别同名的日志和 Library 缓存。
      PROFILE_NAME="magpie"
      # WHAT: 提供已知应用包文件名；HOW: 由官方短名生成别名；WHY: 预览和执行沿用相同的应用查找入口。
      PROFILE_ALIASES=("$PROFILE_NAME.app")
      # WHAT: 结束 Magpie 映射；HOW: 结束此 case 分支；WHY: 防止通用分支清空匹配结果。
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
    # WHAT: 识别 Magpie 的名称输入；HOW: 把标准化后的短名映射到核实的 ID；WHY: 没有 .app 时也可仅检查残留。
    magpie) load_profile com.yetone.magpie ;;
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

# WHAT: 默认不指定 Magpie 配置根；HOW: 将根路径初始化为空；WHY: 其他应用沿用现有的删除规则。
MAGPIE_CONFIG_ROOT=""
# WHAT: 为已核实的 Magpie 设置配置根；HOW: 只在匹配正式 ID 时选用默认短名路径；WHY: 自定义位置和同名应用的数据不应进入删除计划。
[[ "$PROFILE_ID" != com.yetone.magpie ]] || MAGPIE_CONFIG_ROOT="$ORIGINAL_HOME/.config/magpie"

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

# WHAT: 检查两条路径是否位于同一设备；HOW: 比较 macOS stat 返回的设备号；WHY: 不把挂载的外部数据当作目标应用目录处理。
same_device() {
    # WHAT: 准备两个设备号；HOW: 使用函数内局部变量；WHY: 不影响其他路径检查的状态。
    local first_device second_device
    # WHAT: 读取并核对设备号是否可用；HOW: 用 stat 依次读取两条路径，读取失败即拒绝；WHY: 不能确认边界时不能允许删除。
    first_device="$(/usr/bin/stat -f %d "$1")" && second_device="$(/usr/bin/stat -f %d "$2")" || return 1
    # WHAT: 确认与参照路径同设备；HOW: 比较两个设备编号；WHY: 访问的是挂载边界内的常规路径时才通过。
    [[ "$first_device" == "$second_device" ]]
    # WHAT: 结束设备比较；HOW: 关闭函数体；WHY: 返回最终比较结果给遍历或删除步骤。
}

# WHAT: 收集 Magpie 自身的配置；HOW: 检查物理路径后按模式收集整目录或直接子项；WHY: 只有显式指定的整目录模式才会删除资源库。
collect_magpie_config_targets() {
    # WHAT: 保存配置根和当前候选；HOW: 读取已核实的默认根并记录已有跳过数；WHY: 有任何配置子项被跳过时不尝试删除其父目录。
    local config="$MAGPIE_CONFIG_ROOT" path skipped_count="${#SKIPPED_TARGETS[@]}"
    # WHAT: 判断父目录能否访问；HOW: 沿用检查不可达祖先的函数；WHY: 不能把权限故障误报为无残留。
    target_parent_is_checkable "$config" || return 0
    # WHAT: 判断配置根是否仍存在；HOW: 同时检查普通路径和链接；WHY: 即使链接已经断开也应报告跳过。
    [[ -e "$config" || -L "$config" ]] || return 0
    # WHAT: 核对配置根可安全枚举；HOW: 要求是真实可列目录且与父目录同设备；WHY: 避免进入迁移后的链接或独立挂载。
    if ! can_list_dir "$config" || ! same_device "$config" "${config%/*}"; then
        # WHAT: 标注无法安全检查的配置根；HOW: 保存精确路径到跳过清单；WHY: 不用探测链接目标就能解释为何未清理。
        remember_blocked "$config"
        # WHAT: 停止扫描该目录；HOW: 从当前收集函数返回；WHY: 其余独立路径仍可按规则处理。
        return 0
        # WHAT: 结束访问边界检查；HOW: 关闭提前返回分支；WHY: 以下只枚举通过检查的目录。
    fi
    # WHAT: 处理显式的 Magpie 整目录清理；HOW: 仅在专用模式下走此分支；WHY: 默认行为继续保留资源库。
    if [[ "$MAGPIE_SCOPE" == --purge-magpie-config ]]; then
        # WHAT: 收集整个已核实的配置目录；HOW: 只加入配置根这一条路径；WHY: 清单准确反映包含设置、备份和资源库的范围。
        add_if_exists user "$config"
        # WHAT: 结束本次配置扫描；HOW: 提前成功返回；WHY: 无需枚举目录内的数据文件。
        return 0
        # WHAT: 结束整目录模式分支；HOW: 闭合条件；WHY: 只有默认清理继续逐项收集。
    fi
    # WHAT: 枚举普通和隐藏的直接子项；HOW: 使用限定在当前目录的 glob 并排除点和双点；WHY: 原子写入和历史版本都可能留下隐藏状态。
    for path in "$config/"* "$config/".[^.]* "$config/"..?*; do
        # WHAT: 排除未匹配的 glob；HOW: 只处理存在的项目或链接；WHY: 空目录不会产生虚构的删除候选。
        [[ -e "$path" || -L "$path" ]] || continue
        # WHAT: 避免将控制字符的文件名写到报告；HOW: 只记录其父目录是跳过项；WHY: 保留该文件且不让名字干扰终端输出。
        if [[ "$path" =~ [[:cntrl:]] ]]; then
            # WHAT: 标注配置根有不可报告项目；HOW: 对父路径去重后记录；WHY: 删除后复查不能把该目录误报为已清理。
            remember_blocked "$config"
            # WHAT: 检查下一个直接子项；HOW: 跳过当前包含控制字符的候选；WHY: 不将其加入删除清单。
            continue
            # WHAT: 结束异常文件名分支；HOW: 关闭条件后继续分类；WHY: 其余安全路径仍可正常处理。
        fi
        # WHAT: 按直接子项名称区分资源库；HOW: 精确比较支持大小写差异的 library；WHY: macOS 上不同大小写也可能指向同一资源库。
        case "${path##*/}" in
            # WHAT: 保留资源库及里面的技能和服务器；HOW: 进入单独的保留列表；WHY: 其他 Agent 可能通过链接直接使用这些资源。
            [Ll][Ii][Bb][Rr][Aa][Rr][Yy]) PRESERVED_TARGETS+=("$path") ;;
            # WHAT: 收集 Magpie 的其他专属数据；HOW: 沿用按物理路径检查和去重的入口；WHY: 符号链接或不可达项不进入删除计划。
            *) add_if_exists user "$path" ;;
            # WHAT: 结束单个子项的分类；HOW: 闭合 case；WHY: 循环可继续检查下一个路径。
        esac
        # WHAT: 结束顶层扫描；HOW: 关闭单层遍历循环；WHY: 资源库及其他子目录没有被额外读取。
    done
    # WHAT: 安排移除清理后可为空的配置根；HOW: 仅在没有保留和跳过子项时最后加入；WHY: 执行只会尝试移除空目录。
    if [[ "${#PRESERVED_TARGETS[@]}" -eq 0 && "${#SKIPPED_TARGETS[@]}" -eq "$skipped_count" ]]; then
        # WHAT: 把配置根排在已识别的子项之后；HOW: 通过同一收集入口加入用户计划；WHY: 遍历期间新增的文件会由 rmdir 安全保留。
        add_if_exists user "$config"
        # WHAT: 结束空目录收集判断；HOW: 闭合条件；WHY: 有意保留和无法处理的目录不会全量删除。
    fi
    # WHAT: 结束 Magpie 配置收集；HOW: 关闭函数体；WHY: 预览、执行计划和复查复用相同规则。
}

# WHAT: 展示未核实的同名 XDG 目录；HOW: 仅按已安装应用的名称核对四个默认目录；WHY: 名称只提供排查线索，不授予删除资格。
show_unverified_home_targets() {
    # WHAT: 限定到没有内置规则的已安装应用；HOW: 要求有安全的应用名称且没有专属配置；WHY: 无法从已卸载应用的 ID 推断短名，也无需重复报告内置规则。
    [[ -n "$APP_NAME" && -z "$PROFILE_ID" ]] || return 0
    # WHAT: 准备候选清单；HOW: 使用函数内的路径变量和数组；WHY: 保持待核实路径与删除计划完全独立。
    local root path candidates=()
    # WHAT: 遍历四类默认 XDG 目录；HOW: 在当前用户主目录下使用固定相对路径；WHY: 不扫描整个主目录或自定义位置。
    for root in .config .cache .local/share .local/state; do
        # WHAT: 拼出一个精确同名候选；HOW: 原样使用已安全处理的应用名称；WHY: 不按关键词和前缀匹配邻居。
        path="$ORIGINAL_HOME/$root/$APP_NAME"
        # WHAT: 收集真实的同名目录；HOW: 核对目录类型和物理路径；WHY: 空缺路径和符号链接不是可自动归属的线索。
        [[ -d "$path" ]] && physical_target "$path" && candidates+=("$path")
        # WHAT: 结束固定目录遍历；HOW: 关闭循环；WHY: 一次输出全部找到的候选。
    done
    # WHAT: 有候选时提示用户核实；HOW: 检查只读清单非空；WHY: 无线索时不打印空分类。
    if [[ "${#candidates[@]}" -gt 0 ]]; then
        # WHAT: 说明此分类的处理边界；HOW: 在清单前声明不会自动删除；WHY: 避免被误读为执行计划的一部分。
        echo "以下隐藏目录仅与应用名称相同，不会自动删除："
        # WHAT: 打印待核实的精确路径；HOW: 每项加独立标签；WHY: 用户可以按路径查阅应用官方存储规则。
        printf '  [待核实] %s\n' "${candidates[@]}"
        # WHAT: 结束可选报告；HOW: 闭合非空判断；WHY: 不改变后续卸载流程。
    fi
    # WHAT: 完成只读同名核对；HOW: 结束函数；WHY: 函数不会修改任何删除列表。
}

collect_exact_targets() {
  local library="$ORIGINAL_HOME/Library" system="$SYSTEM_LIBRARY"
  local path current_id suffix name byhost="$ORIGINAL_HOME/Library/Preferences/ByHost"
  local report_names=("$BUNDLE_ID")
  local uuid='[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}'
  USER_TARGETS=()
  SYSTEM_TARGETS=()
  SKIPPED_TARGETS=()
  # WHAT: 重新收集刻意保留的资源；HOW: 每次扫描前清空保留列表；WHY: 复查以当前磁盘状态为准。
  PRESERVED_TARGETS=()

  # WHAT: 限定 Magpie 整目录模式的扫描；HOW: 根据专用选项只调用配置收集；WHY: 目录之外的缓存、日志和启动项不应进入计划。
  if [[ "$MAGPIE_SCOPE" == --purge-magpie-config ]]; then
    # WHAT: 检查唯一获准的配置目录；HOW: 复用配置收集函数的权限和物理路径验证；WHY: 自定义位置、符号链接和挂载点不应被递归删除。
    collect_magpie_config_targets
    # WHAT: 完成限定的配置扫描；HOW: 初始化清单后直接返回；WHY: 删除后复查也只覆盖该目录。
    return 0
    # WHAT: 结束整目录模式的分发；HOW: 闭合条件；WHY: 其他模式继续收集各自的目标。
  fi

  # WHAT: 收集两种 Magpie 清理范围共有的缓存；HOW: 只在正式 ID 匹配后检查默认用户路径；WHY: 缓存模式无需枚举配置、日志或后台服务。
  if [[ "$PROFILE_ID" == com.yetone.magpie ]]; then
    # L1 WHAT: 收集 XDG 缓存；HOW: 检查短名和精确 Bundle ID 的两个路径；WHY: 两种命名方式均已在完整清理范围内。
    # L2 WHAT: 收集 Library 缓存；HOW: 追加两个精确的用户缓存目录；WHY: Magpie 和 macOS 可能分别在此写入缓存。
    add_if_exists user "$ORIGINAL_HOME/.cache/$PROFILE_NAME" "$ORIGINAL_HOME/.cache/$PROFILE_ID" \
      "$library/Caches/$PROFILE_NAME" "$library/Caches/$PROFILE_ID"
    # WHAT: 限定仅缓存模式的收集；HOW: 收集缓存后立即成功返回；WHY: 设置、日志、启动项和系统路径不能进入这个删除清单。
    [[ "$MAGPIE_SCOPE" != --cache-only ]] || return 0
    # WHAT: 结束 Magpie 缓存收集；HOW: 闭合分支；WHY: 完整清理与其他应用继续原有规则。
  fi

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
    # WHAT: 应用 Magpie 的短名路径规则；HOW: 仅使用已匹配的正式 Bundle ID；WHY: 通用 Bundle ID 路径不会命中这些数据。
    com.yetone.magpie)
      # WHAT: 收集默认配置和应用状态；HOW: 使用保留资源库的专属收集函数；WHY: 资源库可继续被其他 Agent 引用。
      collect_magpie_config_targets
      # WHAT: 收集 Magpie 的可选后台服务；HOW: 使用官方 launchd 的精确路径；WHY: 不能依靠应用包内的子 Bundle 发现该启动项。
      add_if_exists user "$library/LaunchAgents/com.yetone.magpie.serve.plist"
      # WHAT: 结束 Magpie 专属处理；HOW: 退出 case 分支；WHY: 后续精确 ID 路径由通用规则收集。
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
# WHAT: 按选择显示清理范围；HOW: 按范围参数选择清单标题；WHY: 用户能区分仅缓存、仅配置目录和默认清理。
case "$MAGPIE_SCOPE" in
  # WHAT: 标明清单只含 Magpie 缓存；HOW: 在列出路径前写明范围；WHY: 恢复数据不会被当成本次目标。
  --cache-only) echo "将永久清理以下 Magpie 缓存：" ;;
  # WHAT: 标明整目录包含资源库；HOW: 在路径前明确列出设置、备份和资源库；WHY: 此模式与默认保留资源库的处理不同。
  --purge-magpie-config) echo "将永久删除整个 Magpie 配置目录（含设置、备份和资源库）：" ;;
  # WHAT: 说明默认清理包含专属持久数据；HOW: 保留原有清单标题；WHY: 现有调用的行为和提示保持一致。
  *) echo "将永久清理以下明确关联项目（含应用专属设置、数据库和备份）：" ;;
  # WHAT: 结束清单标题选择；HOW: 闭合范围分支；WHY: 各模式复用路径输出。
esac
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
# WHAT: 显示此任务特意保留的资源；HOW: 检查保留清单非空；WHY: 区分应用依赖和未处理的权限错误。
if [[ "${#PRESERVED_TARGETS[@]}" -gt 0 ]]; then
  # WHAT: 打印保留的 Magpie 资源库；HOW: 为每个路径添加保留标签；WHY: 用户可明确看到哪些内容不会删除。
  printf '  [保留] %s（Magpie 资源库，可能仍被其他 Agent 使用）\n' "${PRESERVED_TARGETS[@]}"
  # WHAT: 结束保留路径输出；HOW: 闭合条件；WHY: 其他应用不输出无关的保留项。
fi
# WHAT: 给出其他应用的同名隐藏目录线索；HOW: 调用独立的只读报告函数；WHY: 用户能核实潜在残留而不会误删同名数据。
show_unverified_home_targets
# WHAT: 在默认清理 Magpie 时提示接入关系；HOW: 匹配正式 ID 且没有限定范围；WHY: 删除设置和备份前需确保外部 Agent 可恢复。
if [[ "$PROFILE_ID" == com.yetone.magpie && -z "$MAGPIE_SCOPE" ]]; then
  # WHAT: 提醒先还原 Agent 的配置；HOW: 指向 Magpie 官方的断开流程；WHY: 删除本地文件不会撤回它写入其他工具的设置。
  echo "Magpie：如已接入其他 Agent，请先按官方流程断开并恢复其配置，再清理数据。"
  # WHAT: 结束 Magpie 提示；HOW: 闭合条件；WHY: 不影响其他应用的卸载输出。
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

# WHAT: 限定停止进程和启动项的模式；HOW: 只在真实系统的默认清理中执行；WHY: 限定范围只处理已卸载应用的指定用户目录。
if [[ -z "$SYSTEM_ROOT" && -z "$MAGPIE_SCOPE" ]]; then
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
  # WHAT: 保存待删除项的父路径和叶名；HOW: 将叶路径显式加上相对前缀；WHY: 删除始终从核实后的父目录执行。
  local parent="${1%/*}" leaf="./${1##*/}"
  parent="${parent:-/}"
  # 从已核对的父目录执行，避免删除时再次沿绝对路径经过被替换的上级目录。
  CDPATH= cd -P -- "$parent" && [[ "$(pwd -P)" == "$parent" && ! -L "$leaf" ]] || return 1
  # WHAT: 复核 Magpie 配置父目录的挂载边界；HOW: 删除配置子项前比较当前目录和上一级的设备号；WHY: 不能删除扫描后挂载进配置根的文件。
  [[ "$parent" != "$MAGPIE_CONFIG_ROOT" ]] || same_device . .. || return 1
  # WHAT: 复核所有目录目标的设备号；HOW: 用当前父目录作为参照；WHY: 不把挂载目录当作普通残留交给 rm。
  [[ ! -d "$leaf" ]] || same_device . "$leaf" || return 1
  # WHAT: 复核 Magpie 配置根仍是目录；HOW: 对已核实的配置根要求目录类型；WHY: 不删除扫描之后替换同一路径的普通文件。
  [[ "$1" != "$MAGPIE_CONFIG_ROOT" || -d "$leaf" ]] || return 1
  # WHAT: 默认只移除为空的 Magpie 配置根；HOW: 对非整目录模式改用非递归删除；WHY: 除非明确授权，新增的资源也不会随配置根消失。
  if [[ "$1" == "$MAGPIE_CONFIG_ROOT" && "$MAGPIE_SCOPE" != --purge-magpie-config ]]; then
    # WHAT: 仅在配置根为空时移除；HOW: 从验证过的父目录调用 rmdir；WHY: 非空目录由系统拒绝且能在复查中报告。
    /bin/rmdir -- "$leaf"
    # WHAT: 把空目录删除结果交给调用者；HOW: 返回紧邻命令的退出状态；WHY: 失败时不能退回到递归删除。
    return
    # WHAT: 结束配置根特例；HOW: 闭合条件；WHY: 其他项目适用原有递归清理规则。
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
