#!/bin/bash
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
SCRIPT="$ROOT/scripts/scan_large_files.sh"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/private/tmp}/large-files-test.XXXXXX")"
trap 'rm -rf -- "$TEST_ROOT"' EXIT
mkdir -p "$TEST_ROOT/Library/Caches" "$TEST_ROOT/Documents"
mkdir -p "$TEST_ROOT/HGFiles"
dd if=/dev/zero of="$TEST_ROOT/Library/Caches/large.bin" bs=1048576 count=2 2>/dev/null
dd if=/dev/zero of="$TEST_ROOT/Documents/keep.bin" bs=1048576 count=2 2>/dev/null
dd if=/dev/zero of="$TEST_ROOT/HGFiles/hidden.bin" bs=1048576 count=2 2>/dev/null
printf 'small' > "$TEST_ROOT/Documents/small.bin"
ln -s "$TEST_ROOT/Documents/keep.bin" "$TEST_ROOT/Documents/link.bin"

report="$(/bin/bash "$SCRIPT" --root "$TEST_ROOT" --root "$TEST_ROOT" \
  --exclude "$TEST_ROOT/HGFiles" --threshold-mb 1)"
[[ "$report" == *"$TEST_ROOT/Library/Caches/large.bin"* ]]
[[ "$report" == *"$TEST_ROOT/Documents/keep.bin"* ]]
[[ "$report" != *"$TEST_ROOT/Documents/small.bin"* ]]
[[ "$report" != *"$TEST_ROOT/Documents/link.bin"* ]]
[[ "$report" != *"$TEST_ROOT/HGFiles/hidden.bin"* ]]
[[ "$report" == *"共 2 个文件"* ]]
[[ "$report" == *"用户或其他数据：用途不明，不能自动删除"* ]]
[[ -f "$TEST_ROOT/Library/Caches/large.bin" && -f "$TEST_ROOT/Documents/keep.bin" ]]

mkdir -p "$TEST_ROOT/.Trash"
dd if=/dev/zero of="$TEST_ROOT/.Trash/installer.pkg" bs=1048576 count=2 2>/dev/null
trash_report="$(/bin/bash "$SCRIPT" --root "$TEST_ROOT/.Trash" --threshold-mb 1)"
[[ "$trash_report" == *"回收站文件：已移入回收站，可核实后单项永久删除"* ]]
[[ -f "$TEST_ROOT/.Trash/installer.pkg" ]]

# 稀疏文件只用于触发 find；伪造 du 占用验证 GB 的三位小数，不创建 1 GB 测试数据。
dd if=/dev/zero of="$TEST_ROOT/Documents/huge.bin" bs=1 count=0 seek=2147483648 2>/dev/null
mkdir -p "$TEST_ROOT/bin"
cat > "$TEST_ROOT/bin/du" <<'DU'
#!/bin/bash
printf '1572864\t%s\n' "$2"
DU
chmod +x "$TEST_ROOT/bin/du"
gb_report="$(PATH="$TEST_ROOT/bin:$PATH" /bin/bash "$SCRIPT" --root "$TEST_ROOT/Documents" --threshold-mb 200)"
[[ "$gb_report" == *"1.500 GB | $TEST_ROOT/Documents/huge.bin"* ]]
[[ "$gb_report" == *"共 1 个文件"* ]]

if /bin/bash "$SCRIPT" --root /nonexistent --threshold-mb 1 >/dev/null 2>&1; then
  echo "ERROR: missing scan root was accepted" >&2
  exit 1
fi
if /bin/bash "$SCRIPT" --root /System --root "$TEST_ROOT" \
  --exclude "$TEST_ROOT/HGFiles" --threshold-mb 1 >/dev/null 2>&1; then
  echo "ERROR: alias-prone /System was accepted despite exclusion" >&2
  exit 1
fi
echo "PASS: isolated large-file scanner, safe read-only scan and invalid root."
