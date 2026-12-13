#!/usr/bin/env bash
set -euo pipefail
ROOT="${DOTFILES_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/myran-open-test.XXXXXX")
trap 'rm -rf "$TEST_ROOT"' EXIT
TEST_ROOT=$(cd "$TEST_ROOT" && pwd)
export HOME="$TEST_ROOT/home" TMUX_TMPDIR="$TEST_ROOT"
mkdir -p "$HOME/.local/bin"

# Finder has no shell profile. Record the exact process and argv handed to Myran.
printf '#!%s\n' "$(command -v bash)" >"$HOME/.local/bin/myran"
cat >>"$HOME/.local/bin/myran" <<'SH'
set -eu
printf '%s\0' "$$" "$@" >>"$HOME/received"
if [[ -n ${FAIL_OPEN:-} ]]; then
  echo 'Workspace changed' >&2
  exit 42
fi
SH
chmod +x "$HOME/.local/bin/myran"

bridge="$ROOT/scripts/myran-open-files"
first="$TEST_ROOT/a b's \$(touch BAD); +42.md"
second="$TEST_ROOT/"$'line\nbreak%20.patch:4'
cd "$TEST_ROOT"
PATH=/usr/bin:/bin "$bridge" "$first" "$second" &
helper=$!
wait "$helper"
printf '%s\0' "$helper" desktop-open "$first" "$second" >expected
cmp expected "$HOME/received"
[[ ! -e BAD ]]

# A rejected range request must reach the app once, with the original error and status.
: >"$HOME/received"
FAIL_OPEN=1 "$bridge" --at 352-596 -- "$first" >out 2>error &
helper=$!
status=0
wait "$helper" || status=$?
[[ $status == 42 && ! -s out && $(<error) == 'Workspace changed' ]]
printf '%s\0' "$helper" desktop-open --at 352-596 -- "$first" >expected
cmp expected "$HOME/received"
printf 'PASS: Finder helper preserves Myran process, literal documents, ranges and failures\n'
