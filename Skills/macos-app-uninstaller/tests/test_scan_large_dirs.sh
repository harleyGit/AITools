#!/bin/bash
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
SCRIPT="$ROOT/scripts/scan_large_dirs.sh"
FIXTURE="$(mktemp -d "${TMPDIR:-/private/tmp}/large-dirs-test.XXXXXX")"
trap 'rm -rf -- "$FIXTURE"' EXIT
HOME_ROOT="$FIXTURE/home"
mkdir -p "$HOME_ROOT/HGFiles/private" "$HOME_ROOT/Library/Caches/large" "$HOME_ROOT/Documents/large"
dd if=/dev/zero of="$HOME_ROOT/HGFiles/private/hidden.bin" bs=1048576 count=3 2>/dev/null
dd if=/dev/zero of="$HOME_ROOT/Library/Caches/large/cache.bin" bs=1048576 count=2 2>/dev/null
dd if=/dev/zero of="$HOME_ROOT/Documents/large/user.bin" bs=1048576 count=2 2>/dev/null
ln -s "$HOME_ROOT/HGFiles" "$HOME_ROOT/Library/linked-private"

report="$(HOME="$HOME_ROOT" /bin/bash "$SCRIPT" --root "$HOME_ROOT" \
  --exclude "$HOME_ROOT/HGFiles" --threshold-mb 1)"
[[ "$report" == *"$HOME_ROOT/Library/Caches/large"* ]]
[[ "$report" == *"$HOME_ROOT/Documents/large"* ]]
[[ "$report" != *"$HOME_ROOT/HGFiles/private"* ]]
[[ "$report" != *"$HOME_ROOT/Library/linked-private"* ]]
[[ -f "$HOME_ROOT/HGFiles/private/hidden.bin" ]]

if HOME="$HOME_ROOT" /bin/bash "$SCRIPT" --root "$HOME_ROOT" \
  --exclude "$HOME_ROOT/Library/Caches" --threshold-mb 1 >/dev/null 2>&1; then
  echo "ERROR: nested exclusion was accepted and might be scanned" >&2
  exit 1
fi
if HOME="$HOME_ROOT" /bin/bash "$SCRIPT" --root /System --root "$HOME_ROOT" \
  --exclude "$HOME_ROOT/HGFiles" --threshold-mb 1 >/dev/null 2>&1; then
  echo "ERROR: alias-prone /System was accepted despite exclusion" >&2
  exit 1
fi
echo "PASS: cumulative directory scan excludes exact subtree before traversal."
