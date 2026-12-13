#!/usr/bin/env bash
# shellcheck disable=SC2016 # Fish snippets must retain their literal variables.
set -euo pipefail
ROOT="${DOTFILES_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/fish-config-test.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT
export HOME="$TEST_ROOT/home" XDG_CONFIG_HOME="$TEST_ROOT/home/.config"
export XDG_DATA_HOME="$TEST_ROOT/home/.local/share" XDG_CACHE_HOME="$TEST_ROOT/home/.cache"
export DOTFILES_TEST_CONFIG="$ROOT/fish/.config/fish/config.fish" DOTFILES_DIR="$ROOT"
export TMUX='' TMUX_PANE='' DISPLAY='' HOMEBREW_PREFIX=/opt/homebrew
export PATH="$TEST_ROOT/bin:$PATH:/opt/homebrew/bin"
mkdir -p "$XDG_CONFIG_HOME/fish/conf.d" "$TEST_ROOT/bin" "$TEST_ROOT/project"
ln -s "$DOTFILES_TEST_CONFIG" "$XDG_CONFIG_HOME/fish/config.fish"
FISH="$(command -v fish)"

# A Flume-managed list keeps the live theme but gives the personal renderer precedence.
mkdir -p "$XDG_CONFIG_HOME/lazygit"
: >"$TEST_ROOT/theme.yml"
: >"$XDG_CONFIG_HOME/lazygit/diff.yml"
ln -s "$TEST_ROOT/theme.yml" "$XDG_CONFIG_HOME/lazygit/flume.yml"
# The launcher fills this personal map on first use, so its target can still be absent.
ln -s "$TEST_ROOT/icon-cache" "$XDG_CONFIG_HOME/lazygit/icons.yml"
"$FISH" --no-config -c 'set -l base "$XDG_CONFIG_HOME/lazygit/config.yml"
    set -gx LG_CONFIG_FILE "$base,$argv[1]"
    source "$DOTFILES_TEST_CONFIG"
    source "$DOTFILES_TEST_CONFIG"
    test "$LG_CONFIG_FILE" = "$base,$argv[1],$XDG_CONFIG_HOME/lazygit/icons.yml,$XDG_CONFIG_HOME/lazygit/diff.yml"' -- "$TEST_ROOT/theme.yml"

# Failed commands must leave the calling shell alone. Never run unrelated startup hooks.
printf 'set -g refreshed yes\n' >"$XDG_CONFIG_HOME/fish/conf.d/flume.fish"
printf 'exit 99\n' >"$XDG_CONFIG_HOME/fish/conf.d/unrelated.fish"
printf '#!/bin/sh\nexit "${DOTFILES_TEST_STATUS:-0}"\n' >"$TEST_ROOT/bin/dotfiles"
chmod +x "$TEST_ROOT/bin/dotfiles"
"$FISH" --no-config -c 'source "$DOTFILES_TEST_CONFIG"
    for action in reload apply
        test (command -s dotfiles) = "$argv[1]"; or exit 1
        set -g refreshed no
        set -gx DOTFILES_TEST_STATUS 42
        dotfiles $action
        test $status -eq 42; or exit 1
        test "$refreshed" = no; or exit 1
        set -e DOTFILES_TEST_STATUS
        dotfiles $action; or exit 1
        test "$refreshed" = yes; or exit 1
    end' -- "$TEST_ROOT/bin/dotfiles"
rm "$XDG_CONFIG_HOME/fish/conf.d/"*.fish

# Only the .rs file under the typed root should reach fzf, with both newlines intact.
cd "$TEST_ROOT/project"
prefix='source dir;$(touch BAD)'$'\n'
mkdir -p "$prefix"
newline_file="$prefix/name"$'\n''newline.rs'
touch outside.rs "$newline_file"
for options in '--query --read0' '--read0 --no-read0'; do
  "$FISH" --no-config -c 'source "$DOTFILES_TEST_CONFIG"
    set -gx FZF_CTRL_T_OPTS "$argv[2]"
    source "$DOTFILES_TEST_CONFIG"
    set -gx dir (string escape -n -- "$argv[1]")
    set -gx FZF_DEFAULT_OPTS "$FZF_CTRL_T_OPTS"; set -e FZF_DEFAULT_OPTS_FILE
    eval $FZF_CTRL_T_COMMAND | command fzf --print0 --filter=.rs' -- "$prefix" "$options" >"$TEST_ROOT/selection"
  printf '%s\0' "$newline_file" >"$TEST_ROOT/expected"
  cmp "$TEST_ROOT/expected" "$TEST_ROOT/selection"
  [[ ! -e BAD ]]
done
printf 'PASS: Fish reload, Lazygit integration and literal Ctrl-T paths\n'
