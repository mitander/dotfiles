#!/usr/bin/env bash
# Exercise workspace routing and destructive bindings on a private tmux server.
set -euo pipefail
SOURCE_ROOT="${DOTFILES_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/tmux-config-test.XXXXXX")"
TEST_ROOT=$(cd "$TEST_ROOT" && pwd)
SOCKET="tmux-config-test-$$"
tmux_test() { command tmux -L "$SOCKET" "$@"; }
cleanup() {
  tmux_test kill-server >/dev/null 2>&1 || true
  rm -rf "$TEST_ROOT"
}
trap cleanup EXIT
fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}
wait_until() {
  local message="$1" _attempt
  shift
  for _attempt in {1..100}; do
    if "$@"; then return; fi
    sleep 0.05
  done
  fail "$message"
}

# Replay tmux's registered command list without attaching a real terminal.
invoke_binding() {
  local table="$1" key="$2" binding
  binding="$(tmux_test list-keys -T "$table" "$key")"
  binding="${binding#* "$key" }"
  # list-keys escapes command separators for bind-key's outer parser.
  printf '%s\n' "${binding//\\;/;}" | tmux_test source-file -
}

MYRAN_BINARY="${MYRAN_TEST_BINARY:-$(command -v myran)}"
mkdir -p "$TEST_ROOT/bin" "$TEST_ROOT/home/.nix-profile/bin" "$TEST_ROOT/home/.tmux/plugins/tpm" "$TEST_ROOT/state"
ln -s "$(command -v fish)" "$TEST_ROOT/home/.nix-profile/bin/fish"
ln -s "$MYRAN_BINARY" "$TEST_ROOT/bin/myran"
ln -s "$SOURCE_ROOT/scripts/myran-yazi" "$TEST_ROOT/bin/myran-yazi"
export DOTFILES_YAZI_RECORD="$TEST_ROOT/yazi-launch"
cat >"$TEST_ROOT/bin/yazi" <<'SH'
#!/bin/sh
printf '%s\0' "$PWD" "$MYRAN_YAZI_ROOT" "$MYRAN_TMUX_SERVER_ID" > "$DOTFILES_YAZI_RECORD"
exec sleep 300
SH
chmod +x "$TEST_ROOT/bin/yazi"
export PATH="$TEST_ROOT/bin:$PATH"
export XDG_CONFIG_HOME="$TEST_ROOT/home/.config"
export MYRAN_CONFIG_FILE="$XDG_CONFIG_HOME/myran/config.toml"

mkdir -p "$TEST_ROOT/home/dotfiles/extras/tmux" "$TEST_ROOT/home/dotfiles/tmux/.tmux"
cp "$SOURCE_ROOT/tmux/.tmux.conf" "$TEST_ROOT/home/dotfiles/tmux/.tmux.conf"
cp "$SOURCE_ROOT/tmux/.tmux/workspace-status.conf" "$TEST_ROOT/home/dotfiles/tmux/.tmux/"
cp "$SOURCE_ROOT/extras/tmux/colors.conf" "$TEST_ROOT/home/dotfiles/extras/tmux/"
printf '#!/bin/sh\nexit 0\n' >"$TEST_ROOT/home/.tmux/plugins/tpm/tpm"
chmod +x "$TEST_ROOT/home/.tmux/plugins/tpm/tpm"
HOME="$TEST_ROOT/home" XDG_STATE_HOME="$TEST_ROOT/state" TMUX='' \
  tmux_test -f "$TEST_ROOT/home/dotfiles/tmux/.tmux.conf" new-session -d -s smoke 'sleep 300'
myran_ready() { [[ -n "$(tmux_test show-option -gqv @myran.integration.bindings)" ]]; }
wait_until 'Myran setup failed' myran_ready
run_origin="$(tmux_test display-message -p -t smoke: '#{pane_id}')"
run_scope="$(tmux_test display-message -p -t "$run_origin" '#{socket_path},#{pid},#{s/^.//:session_id}')"
run_identity="$(tmux_test show-environment -g MYRAN_TMUX_SERVER_ID)"
run_identity="${run_identity#MYRAN_TMUX_SERVER_ID=}"
tmux_test set-option -t smoke @workspace_root "$TEST_ROOT"

# The browser inherits the session's workspace and server, not the caller's cwd.
invoke_binding prefix y
wait_until 'Yazi binding did not launch' test -s "$DOTFILES_YAZI_RECORD"
printf '%s\0' "$TEST_ROOT" "$TEST_ROOT" "$run_identity" >"$TEST_ROOT/yazi-expected"
cmp "$TEST_ROOT/yazi-expected" "$DOTFILES_YAZI_RECORD"
tmux_test kill-window -t smoke:files

pane_is_gone() { ! tmux_test list-panes -a -F '#{pane_id}' | grep -Fxq "$1"; }
process_is_gone() { ! kill -0 "$1" 2>/dev/null; }
pane_contains() { [[ "$(tmux_test capture-pane -p -t "$1")" == *"$2"* ]]; }
editor_expr() { nvim --server "$TEST_ROOT/nvim.sock" --remote-expr "$1"; }
editor_has_one_window() { [[ "$(editor_expr 'winnr("$")')" == 1 ]]; }
run_myran() {
  HOME="$TEST_ROOT/home" XDG_STATE_HOME="$TEST_ROOT/state" \
    TMUX="$run_scope" TMUX_PANE="$run_origin" MYRAN_TMUX_SERVER_ID="$run_identity" myran "$@"
}

# Load the production mapping without plugins or a real user configuration.
printf '%s\n' \
  "local spec = dofile([[$SOURCE_ROOT/nvim/.config/nvim/lua/mitander/plugins/tmux.lua]])" \
  'for _, mapping in ipairs(spec.keys) do' \
  '  vim.keymap.set(mapping.mode or "n", mapping[1], mapping[2])' \
  'end' >"$TEST_ROOT/editor.lua"
# shellcheck disable=SC2016 # Record the supervised process, not the driver.
printf '%s\n' 'printf "%s\n" "$$" >"$1"' 'exec sleep 300' >"$TEST_ROOT/run.sh"
for table in root prefix; do
  if [[ "$table" == root ]]; then
    key=C-q
    role=shell
  else
    key=q
    role=pi
  fi
  editor="$(tmux_test new-window -P -F '#{pane_id}' -t smoke: -n editor \
    nvim -u "$TEST_ROOT/editor.lua" -i NONE -n --noplugin --listen "$TEST_ROOT/nvim.sock")"
  editor_pid="$(tmux_test display-message -p -t "$editor" '#{pane_pid}')"
  tmux_test set-option -p -t "$editor" @workspace_pane_role vim
  wait_until 'editor did not start' test -S "$TEST_ROOT/nvim.sock"
  editor_expr "execute('split')" >/dev/null
  if [[ "$table" == root ]]; then
    invoke_binding "$table" "$key"
    wait_until 'Ctrl-Q did not close just one split' editor_has_one_window
  fi
  editor_expr "setline(1, 'unsaved text')" >/dev/null
  invoke_binding "$table" "$key"
  wait_until 'close did not prompt about unsaved text' pane_contains "$editor" '(C)ancel'
  tmux_test send-keys -t "$editor" c
  [[ "$(editor_expr 'getline(1)')" == 'unsaved text' ]] || fail 'cancel changed unsaved text'
  [[ "$(editor_expr '&modified')" == 1 ]] || fail 'cancel cleared unsaved changes'
  [[ "$(tmux_test display-message -p '#{pane_id}')" == "$editor" ]] || fail 'close left the editor hidden'
  invoke_binding "$table" "$key"
  wait_until 'close did not prompt again' pane_contains "$editor" '(C)ancel'
  tmux_test send-keys -t "$editor" n
  wait_until 'discard did not close editor pane' pane_is_gone "$editor"
  wait_until 'editor process survived closure' process_is_gone "$editor_pid"
  wait_until 'editor socket did not close' test ! -S "$TEST_ROOT/nvim.sock"

  # Ordinary terminals close only the focused pane, leaving its sibling alive.
  closing="$(tmux_test split-window -h -P -F '#{pane_id}' -t "$run_origin" 'sleep 300')"
  tmux_test set-option -p -t "$closing" @workspace_pane_role "$role"
  tmux_test select-window -t "$closing"
  # The bundled dark fallback reserves the accent for the tab, not the split.
  borders="$(tmux_test display-message -p -t "$closing" '#{E:pane-active-border-style} #{E:pane-border-style}')"
  expected="$(tmux_test display-message -p -t "$closing" 'fg=#{thm_lgray},bg=#{thm_bg} fg=#{thm_gray},bg=#{thm_bg}')"
  [[ "$borders" == "$expected" ]] || fail "unexpected dark split borders: $borders"
  invoke_binding "$table" "$key"
  wait_until 'ordinary pane did not close' pane_is_gone "$closing"
  [[ "$(tmux_test list-panes -t "$run_origin" -F '#{pane_id}')" == "$run_origin" ]] || fail 'close removed a sibling'

  marker="$TEST_ROOT/run-$table.pid"
  run_myran set-default "exec bash '$TEST_ROOT/run.sh' '$marker'" >/dev/null
  run_myran run >/dev/null
  run_pane="$(tmux_test display-message -p -t smoke: '#{pane_id}')"
  wait_until 'Run did not start' test -s "$marker"
  IFS= read -r run_pid <"$marker"
  invoke_binding "$table" "$key"
  wait_until 'Run pane did not close' pane_is_gone "$run_pane"
  wait_until 'Run process survived closure' process_is_gone "$run_pid"
done
printf 'PASS: Yazi workspace, unsaved edits, pane targeting and Run cleanup\n'
