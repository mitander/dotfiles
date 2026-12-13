#!/usr/bin/env bash
# Validate command routing without running formatters against the live checkout or HOME.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
temporary=$(mktemp -d "${TMPDIR:-/tmp}/format-command.XXXXXX")
trap 'rm -rf "$temporary"' EXIT
mkdir -p "$temporary/checkout/scripts" "$temporary/bin" "$temporary/links" "$temporary/caller"
cp "$ROOT/scripts/format.sh" "$temporary/checkout/scripts/format.sh"
git -C "$temporary/checkout" init -q
printf '\n' >"$temporary/checkout/fixture.toml"
EXPECTED_ROOT=$(cd "$temporary/checkout" && pwd -P)
export EXPECTED_ROOT FORMAT_CALLS="$temporary/calls"
for tool in prettier shfmt fish_indent stylua alejandra taplo ruff shellcheck; do
  # shellcheck disable=SC2016 # Expand fixture paths when the stub runs.
  printf '#!/bin/sh\n[ "$PWD" = "$EXPECTED_ROOT" ] || exit 42\nprintf "%%s\\n" "$0 $*" >> "$FORMAT_CALLS"\n' >"$temporary/bin/$tool"
  chmod +x "$temporary/bin/$tool"
done
export PATH="$temporary/bin:$PATH" FISH_INDENT="$temporary/bin/fish_indent"
ln -s "$temporary/checkout" "$temporary/linked checkout"
ln -s "$temporary/linked checkout/scripts/format.sh" "$temporary/links/absolute"
ln -s absolute "$temporary/links/relative"
ln -s ../links/relative "$temporary/bin/dotfiles-format"
cd "$temporary/caller"
for command in "$temporary/checkout/scripts/format.sh" "$temporary/links/relative" dotfiles-format; do
  : >"$FORMAT_CALLS"
  "$command" check
  grep -q 'prettier --check' "$FORMAT_CALLS"
  grep -q 'ruff format .*--check' "$FORMAT_CALLS"
  "$command" write
  grep -q 'prettier --write' "$FORMAT_CALLS"
done
printf 'PASS: direct and linked formatter commands use their checkout, not the caller or link directory\n'
