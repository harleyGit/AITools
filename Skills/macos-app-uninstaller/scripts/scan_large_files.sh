#!/bin/bash
# 只读扫描本机内置系统卷和数据卷；不跟随符号链接或跨越挂载点。
set -o pipefail

usage() {
  cat <<'EOF'
用法：
  bash scripts/scan_large_files.sh                  扫描本机可访问的超过 200 MB 的文件
  bash scripts/scan_large_files.sh --threshold-mb 200
  bash scripts/scan_large_files.sh --root /绝对目录   仅扫描指定目录（可重复；适合测试）
  bash scripts/scan_large_files.sh --exclude "$HOME/HGFiles"

只报告实际磁盘占用超过阈值的普通文件，不删除任何文件；不扫描外接磁盘、
网络卷或无权限目录。排除路径在遍历前跳过。目录累计大小请用 scan_large_dirs.sh。
EOF
}

THRESHOLD=200
ROOTS=()
EXCLUDES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --threshold-mb)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || { echo "阈值必须为正整数 MB" >&2; exit 2; }
      THRESHOLD="$2"; shift 2 ;;
    --root)
      [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] ||
        { echo "扫描根目录必须是存在的绝对目录，不能为符号链接" >&2; exit 2; }
      ROOTS+=("$(cd "$2" && pwd -P)") || exit 2
      shift 2 ;;
    --exclude)
      [[ $# -ge 2 && "$2" == /* && -d "$2" && ! -L "$2" ]] ||
        { echo "排除路径必须是存在的绝对目录" >&2; exit 2; }
      EXCLUDES+=("$(cd "$2" && pwd -P)") || exit 2
      shift 2 ;;
    *) printf '未知参数：%s\n' "$1" >&2; exit 2 ;;
  esac
done
if [[ "${#ROOTS[@]}" -eq 0 ]]; then
  ROOTS=(/Applications /Library /System/Applications /System/Library /usr /opt /private "$HOME")
fi
PRUNE_EXPR=()
for excluded in "${EXCLUDES[@]}"; do
  [[ "${#PRUNE_EXPR[@]}" -eq 0 ]] || PRUNE_EXPR+=(-o)
  PRUNE_EXPR+=(-path "$excluded")
done

reason_for() {
  case "$1" in
    */.Trash/*) echo "回收站文件：已移入回收站，可核实后单项永久删除" ;;
    */.git/objects/*|*/.git/lfs/*) echo "Git 历史或 LFS 对象：删除会破坏仓库，必须保留" ;;
    */Library/Application\ Support/*/auto-updater/*|*/Library/Application\ Support/*/GoogleUpdater/crx_cache/*|*/Library/Containers/*/QQ/versions/*)
      echo "应用更新缓存：可能仍在等待安装，需核实版本与更新状态" ;;
    */Library/Caches/*|*/Library/Logs/*) echo "缓存/日志：大文件可能含依赖或诊断信息，需逐项核实" ;;
    */Library/Developer/CoreSimulator/*|*/.android/avd/*)
      echo "模拟器数据/运行时：需先通过对应开发工具核实和清理" ;;
    */Library/Containers/com.docker.docker/*/Docker.raw)
      echo "Docker 虚拟磁盘：直接删除会丢失容器、镜像和数据" ;;
    */Downloads/*) echo "下载文件：可能是安装包或用户数据，需确认不再使用" ;;
    */Applications/*|*.app/*) echo "应用程序文件：不能按大小判断是否可删除" ;;
    /Users/*) echo "用户或项目数据：用途不明，不能自动删除" ;;
    /System/*|/usr/*|/Library/*|/private/*|/System/Volumes/Data/System/*|/System/Volumes/Data/usr/*|/System/Volumes/Data/Library/*|/System/Volumes/Data/private/*)
      echo "系统或共享文件：不能自动删除" ;;
    *) echo "用户或其他数据：用途不明，不能自动删除" ;;
  esac
}

printf '本机大文件扫描（磁盘实际占用 > %s MB；只读）：\n' "$THRESHOLD"
printf '| 大小 | 路径 | 保留原因 |\n|---:|---|---|\n'
count=0
total_kb=0
seen_ids=$'\n'
for root in "${ROOTS[@]}"; do
  [[ -d "$root" ]] || { printf '跳过不存在的根目录：%s\n' "$root" >&2; continue; }
  if [[ "${#EXCLUDES[@]}" -gt 0 ]]; then
    case "$root" in
      /|/System|/System/Volumes|/System/Volumes/Data)
        printf '错误：根目录可能通过 APFS firmlink 再次进入排除路径：%s\n' "$root" >&2
        exit 2 ;;
    esac
  fi
  skip_root=0
  for excluded in "${EXCLUDES[@]}"; do
    [[ "$root" == "$excluded" ]] && skip_root=1
  done
  [[ "$skip_root" -eq 0 ]] || continue
  while IFS= read -r -d '' path; do
    [[ -f "$path" && ! -L "$path" ]] || continue
    identity="$(stat -f '%d:%i' "$path" 2>/dev/null)" || continue
    case "$seen_ids" in *$'\n'"$identity"$'\n'*) continue ;; esac
    seen_ids="${seen_ids}${identity}"$'\n'
    kb="$(du -sk "$path" 2>/dev/null | awk 'NR==1 {print $1}')" || continue
    [[ "$kb" =~ ^[0-9]+$ && "$kb" -gt $((THRESHOLD * 1024)) ]] || continue
    if [[ "$kb" -ge 1048576 ]]; then
      size="$(awk -v kb="$kb" 'BEGIN {printf "%.3f GB", kb/1048576}')"
    else
      size="$(awk -v kb="$kb" 'BEGIN {printf "%.1f MB", kb/1024}')"
    fi
    # 数据卷的 firmlink 与根目录路径可能是同一个 inode，优先展示用户熟悉的短路径。
    shown="$path"
    if [[ "$path" == /System/Volumes/Data/* ]]; then
      logical="${path#/System/Volumes/Data}"
      if [[ -f "$logical" && ! -L "$logical" && "$(stat -f '%d:%i' "$logical" 2>/dev/null)" == "$identity" ]]; then
        shown="$logical"
      fi
    fi
    classified="${shown#/System/Volumes/Data}"
    escaped="${shown//|/\\|}"
    escaped="${escaped//$'\n'/\\n}"
    printf '| %s | %s | %s |\n' "$size" "$escaped" "$(reason_for "$classified")"
    count=$((count + 1))
    total_kb=$((total_kb + kb))
  done < <(
    if [[ "${#PRUNE_EXPR[@]}" -gt 0 ]]; then
      find "$root" -xdev \( "${PRUNE_EXPR[@]}" \) -prune -o \
        -type f -size "+${THRESHOLD}M" -print0 2>/dev/null
    else
      find "$root" -xdev -type f -size "+${THRESHOLD}M" -print0 2>/dev/null
    fi
  )
done
if [[ "$total_kb" -ge 1048576 ]]; then
  printf '共 %s 个文件，合计 %.3f GB（按文件磁盘占用估算）。\n' \
    "$count" "$(awk -v kb="$total_kb" 'BEGIN {printf "%.3f", kb/1048576}')"
else
  printf '共 %s 个文件，合计 %.1f MB（按文件磁盘占用估算）。\n' \
    "$count" "$(awk -v kb="$total_kb" 'BEGIN {printf "%.1f", kb/1024}')"
fi
echo "仅覆盖可访问的本机内置卷文件；权限受限目录、其他账户、外接/网络卷及目录累计大小不在本表中。"
