#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
flume=${FLUME_RUNTIME:-${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/flume.nvim}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export XDG_DATA_HOME="$tmp/data" XDG_STATE_HOME="$tmp/state" FLUME_DATA_DIR="$tmp/flume" FLUME_RUNTIME="$flume"
export YAZI_CONFIG_HOME="$tmp/alternate-yazi"
lg="$XDG_CONFIG_HOME/lazygit/icons.yml"
export LG_CONFIG_FILE="$lg"
mkdir -p "$(dirname "$lg")" "$YAZI_CONFIG_HOME/plugins" "$FLUME_DATA_DIR/current"
ln -s "$root/home/file-icons/lazygit.yml" "$lg"
ln -s "$root/yazi/.config/yazi/theme.toml" "$YAZI_CONFIG_HOME/theme.toml"
# shellcheck source=home/file-icons/launch.sh
source "$root/home/file-icons/launch.sh"
# Pause at the exec boundary: inspect exactly the path the wrapped app would open.
selected() {
  configure_file_icons "$1" "$root" nvim "${@:2}" || return 1
  case $1 in
  lazygit) printf '%s\n' "$LG_CONFIG_FILE" ;;
  yazi) printf '%s\n' "$YAZI_CONFIG_HOME" ;;
  esac
}
palette="$FLUME_DATA_DIR/current/palette.json"
for schema in dusk mira mesa opal; do
  cp "$flume/extras/palette/flume-$schema.json" "$palette"
  lg_map=$(selected lazygit)
  yazi_dir=$(selected yazi)
  [[ $lg_map != "$lg" && $yazi_dir/plugins -ef $YAZI_CONFIG_HOME/plugins ]]
  python3 - "$palette" "$lg_map" "$yazi_dir/theme.toml" <<'PY'
import json, sys, tomllib
from pathlib import Path
palette, lg, yazi = map(Path, sys.argv[1:])
colors = json.loads(palette.read_bytes())["colors"]
icons = tomllib.loads(yazi.read_text())["icon"]
for key, glyph, role, section in [("rs", "", "icon_copper", "exts"), ("Cargo.toml", "", "icon_neutral", "files")]:
    assert {"name": key, "text": glyph, "fg": colors[role]} in icons[section]
    lg_key = "." + key if section == "exts" else key
    assert f'"{lg_key}": {{icon: "{glyph}", color: "{colors[role]}"}}' in lg.read_text()
PY
  if [[ $schema == mesa ]]; then cp "$lg_map" "$tmp/mesa.yml"; fi
  if [[ $schema == dusk ]]; then
    first_lg=$lg_map first_yazi=$yazi_dir
    cp "$first_lg" "$tmp/original-lg"
    cp "$first_yazi/theme.toml" "$tmp/original-yazi"
  fi
done
# Start both parents on dusk. A fresh process in either app's shell should select opal
# without changing its parent's map, other Lazygit layers, or an explicit private config.
(
  export LG_CONFIG_FILE="base.yml,$lg,extra.yml"
  cp "$flume/extras/palette/flume-dusk.json" "$palette"
  configure_file_icons lazygit "$root" nvim
  configure_file_icons yazi "$root" nvim
  cp "$flume/extras/palette/flume-opal.json" "$palette"
  bash -eu -c '
    source "$1/home/file-icons/launch.sh"
    configure_file_icons lazygit "$1" nvim
    configure_file_icons yazi "$1" nvim
    [[ $LG_CONFIG_FILE == "base.yml,$2,extra.yml" && $YAZI_CONFIG_HOME == "$3" ]]
  ' -- "$root" "$lg_map" "$yazi_dir"
  [[ $LG_CONFIG_FILE == "base.yml,$first_lg,extra.yml" && $YAZI_CONFIG_HOME == "$first_yazi" ]]
  [[ $(LG_CONFIG_FILE=private.yml selected lazygit) == private.yml ]]
  [[ $(selected lazygit --use-config-file private.yml) == "$LG_CONFIG_FILE" ]]
  [[ $(YAZI_CONFIG_HOME="$tmp/private" selected yazi) == "$tmp/private" ]]
)
# An earlier launch can still open its selected map after another root or palette wins.
cmp "$first_lg" "$tmp/original-lg"
cmp "$first_yazi/theme.toml" "$tmp/original-yazi"
[[ $first_lg != "$lg_map" && $first_yazi != "$yazi_dir" ]]
new_lg=$(XDG_CACHE_HOME="$tmp/other-cache" selected lazygit)
[[ $new_lg == "$tmp/other-cache/"* ]]
cmp "$new_lg" "$lg_map"
for field in schema appearance color version; do
  python3 - "$flume/extras/palette/flume-opal.json" "$field" >"$palette" <<'PY'
import json, sys
from pathlib import Path
p = json.loads(Path(sys.argv[1]).read_bytes())
if sys.argv[2] == 'schema': del p['schema']
elif sys.argv[2] == 'appearance': p['appearance'] = 'invalid'
elif sys.argv[2] == 'color': p['colors']['icon_copper'] = 'invalid'
else: p['format_version'] = 2
print(json.dumps(p))
PY
  if selected lazygit >/dev/null 2>&1; then exit 1; fi
done
[[ $(LG_CONFIG_FILE=private.yml selected lazygit) == private.yml ]]
[[ $(selected lazygit --use-config-file private.yml) == "$lg" ]]
[[ $(YAZI_CONFIG_HOME="$tmp/private" selected yazi) == "$tmp/private" ]]
if [[ -n ${DOTFILES_ICON_BIN:-} ]]; then
  # Bad palette, cold cache: only the managed application launch must fail.
  export XDG_CACHE_HOME="$tmp/cold-cache"
  printf '{}\n' >"$tmp/private.yml"
  LG_CONFIG_FILE="$tmp/private.yml" "$DOTFILES_ICON_BIN/lazygit" --config >/dev/null
  "$DOTFILES_ICON_BIN/lazygit" --use-config-file "$tmp/private.yml" --config >/dev/null
  if "$DOTFILES_ICON_BIN/lazygit" --config >/dev/null 2>&1; then exit 1; fi
  cp "$flume/extras/palette/flume-mesa.json" "$palette"
  "$DOTFILES_ICON_BIN/lazygit" --config >/dev/null
  maps=("$XDG_CACHE_HOME"/dotfiles/file-icons/*/icons.yml)
  [[ ${#maps[@]} == 1 && -f ${maps[0]} ]]
  cmp "${maps[0]}" "$tmp/mesa.yml"
fi
unset FLUME_DATA_DIR
# Before the first sync use Mesa, but a broken state directory is not first use.
fallback=$(selected lazygit)
[[ -f $fallback ]]
state_dir=$(
  nvim --clean --headless -l /dev/stdin <<'LUA'
io.write(vim.fn.stdpath('data') .. '/flume')
LUA
)
mkdir -p "$(dirname "$state_dir")"
touch "$state_dir"
if selected lazygit >/dev/null 2>&1; then exit 1; fi
printf 'PASS: per-launch icon maps, palette validation, overrides and first-use handling\n'
