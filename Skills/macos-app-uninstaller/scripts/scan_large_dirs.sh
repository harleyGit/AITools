#!/bin/bash
# macOS /bin/bash 3.2；按目录累计磁盘占用只读扫描，不跨文件系统或跟随符号链接。
set -o pipefail

usage() {
  cat <<'EOF'
用法：
  bash scripts/scan_large_dirs.sh --exclude "$HOME/HGFiles"
  bash scripts/scan_large_dirs.sh --root /绝对目录 --exclude /根目录/直接子目录
  bash scripts/scan_large_dirs.sh --threshold-mb 200

默认覆盖当前用户主目录的各一级子目录，以及 /Applications、/Library、
/System/Applications、/System/Library、/usr、/opt、/private。
不以 /System 为扫描根目录，避免 APFS firmlink 再次进入被排除的数据卷。
--exclude 必须是扫描根目录本身或其直接子目录；真正跳过遍历，而不是事后过滤。
不扫描其他账户、外接卷、无权限目录，不会删除文件或写入桌面日志。
EOF
}

die() { printf '错误：%s\n' "$*" >&2; exit 2; }
THRESHOLD=200
ROOTS=()
EXCLUDES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --threshold-mb)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || die "--threshold-mb 需要正整数"
      THRESHOLD="$2"; shift 2 ;;
    --root)
      [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] || die "--root 需要真实绝对目录"
      ROOTS+=("$(cd "$2" && pwd -P)") || exit 2
      shift 2 ;;
    --exclude)
      [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] || die "--exclude 需要真实绝对目录"
      EXCLUDES+=("$(cd "$2" && pwd -P)") || exit 2
      shift 2 ;;
    *) die "未知参数：$1" ;;
  esac
done

if [[ "${#ROOTS[@]}" -eq 0 ]]; then
  ROOTS=(/Applications /Library /System/Applications /System/Library /usr /opt /private "$HOME")
fi
TARGETS=()
for root in "${ROOTS[@]}"; do
  [[ -d "$root" && ! -L "$root" ]] || continue
  if [[ "${#EXCLUDES[@]}" -gt 0 ]]; then
    case "$root" in
      /|/System|/System/Volumes|/System/Volumes/Data)
        die "根目录可能通过 APFS firmlink 再次进入被排除路径，拒绝扫描：$root" ;;
    esac
  fi
  skip_root=0
  split_root=0
  for excluded in "${EXCLUDES[@]}"; do
    if [[ "$excluded" == "$root" ]]; then
      skip_root=1
    elif [[ "$excluded" == "$root/"* ]]; then
      child="${excluded#"$root"/}"
      [[ "$child" != */* ]] || die "排除项不是扫描根目录的直接子目录，拒绝可能误扫的范围：$excluded"
      split_root=1
    fi
  done
  [[ "$skip_root" -eq 0 ]] || continue
  if [[ "$split_root" -eq 1 || "$root" == "$HOME" ]]; then
    for child in "$root"/* "$root"/.[!.]* "$root"/..?*; do
      [[ -d "$child" && ! -L "$child" ]] || continue
      skip_child=0
      for excluded in "${EXCLUDES[@]}"; do
        [[ "$child" == "$excluded" ]] && skip_child=1
      done
      [[ "$skip_child" -eq 0 ]] && TARGETS+=("$child")
    done
  else
    TARGETS+=("$root")
  fi
done
for excluded in "${EXCLUDES[@]}"; do
  covered=0
  for root in "${ROOTS[@]}"; do
    [[ "$excluded" == "$root" || "$excluded" == "$root/"* ]] && covered=1
  done
  [[ "$covered" -eq 1 ]] || die "排除路径不属于任何扫描根目录：$excluded"
done
[[ "${#TARGETS[@]}" -gt 0 ]] || die "排除后没有可扫描的目录"

printf '文件夹累计占用 > %s MB（只读；子目录与父目录会重复计入，不可相加）：\n' "$THRESHOLD"
printf '明确排除：'
if [[ "${#EXCLUDES[@]}" -eq 0 ]]; then
  printf '无\n'
else
  printf '%s ' "${EXCLUDES[@]}"
  printf '\n'
fi
printf '| 累计大小 | 文件夹路径 | 保留原因 |\n|---:|---|---|\n'

du -k -x "${TARGETS[@]}" 2> >(awk 'END {
  if (NR) printf "注意：扫描 %d 处目录时权限不足或出错，结果可能不完整。\n", NR > "/dev/stderr"
}') | sort -nr | awk -F '\t' -v threshold="$((THRESHOLD * 1024))" '
function reason(path) {
  if (path ~ /\/\.git(\/|$)/) return "Git 历史/对象：不能直接删除"
  if (path ~ /\/Library\/Caches(\/|$)/) return "应用/构建缓存：需核实依赖和重建成本"
  if (path ~ /\/Library\/Developer(\/|$)/ || path ~ /\/\.android\/avd(\/|$)/)
    return "开发或模拟器数据：需用对应工具核实"
  if (path ~ /^\/Applications(\/|$)/) return "应用程序：不能凭体积卸载"
  if (path ~ /^\/System(\/|$)/ || path ~ /^\/Library(\/|$)/ ||
      path ~ /^\/private(\/|$)/ || path ~ /^\/usr(\/|$)/)
    return "系统/共享目录：不能自动删除"
  return "用户/应用数据：用途未确认，不自动删除"
}
$1 ~ /^[0-9]+$/ && $1 > threshold {
  path = $0
  sub(/^[0-9]+\t/, "", path)
  gsub(/\|/, "\\|", path)
  if ($1 >= 1048576) size = sprintf("%.3f GB", $1 / 1048576)
  else size = sprintf("%.1f MB", $1 / 1024)
  printf "| %s | %s | %s |\n", size, path, reason(path)
  count++
}
END { printf "共 %d 个文件夹（父子目录累计大小有重叠）。\n", count }
'
echo "未扫描其他账户、外接/网络卷或权限不足的目录；结果不等于可释放空间。"
