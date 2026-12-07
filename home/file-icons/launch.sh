#!/usr/bin/env bash
# Sourced by the Nix wrapper. Only change the configuration of this invocation.
configure_file_icons() {
  local app=$1 root=$2 nvim=$3
  shift 3
  local config_home=${XDG_CONFIG_HOME:-$HOME/.config} arg path layer marker selected
  case ${1:-} in --version | -V | -v | --help | -h | --print-config-dir) return 0 ;; esac
  case $app in
  lazygit)
    # Explicit config flags take precedence over the environment. Leave those launches alone.
    for arg in "$@"; do
      case $arg in --) break ;; -ucf | --use-config-file | -ucd | --use-config-dir | -ucf=* | --use-config-file=* | -ucd=* | --use-config-dir=*) return 0 ;; esac
    done
    marker="$config_home/lazygit/icons.yml"
    if [[ ,${LG_CONFIG_FILE:-}, != *",$marker,"* || ! $marker -ef $root/home/file-icons/lazygit.yml ]]; then
      # An app shell inherits the selected map instead of the original marker.
      marker=${DOTFILES_LAZYGIT_ICON_MAP:-}
      [[ -n $marker && ,${LG_CONFIG_FILE:-}, == *",$marker,"* ]] || return 0
    fi
    path=$("$nvim" --clean --headless -l "$root/home/file-icons/render.lua" lazygit) || return 1
    # Replace the personal layer without changing the order of the caller's other layers.
    local -a layers
    IFS=, read -r -a layers <<<"$LG_CONFIG_FILE"
    selected=''
    for layer in "${layers[@]}"; do
      [[ $layer != "$marker" ]] || layer=$path
      selected+="${selected:+,}$layer"
    done
    export LG_CONFIG_FILE="$selected" DOTFILES_LAZYGIT_ICON_MAP="$path"
    ;;
  yazi)
    local config=${YAZI_CONFIG_HOME:-$config_home/yazi}
    if [[ $config == "${DOTFILES_YAZI_ICON_SNAPSHOT:-}" && -n ${DOTFILES_YAZI_ICON_SOURCE:-} ]]; then
      config=$DOTFILES_YAZI_ICON_SOURCE
    fi
    [[ $config/theme.toml -ef $root/yazi/.config/yazi/theme.toml ]] || return 0
    config=$(cd -P -- "$config" && pwd -P) || return 1
    path=$("$nvim" --clean --headless -l "$root/home/file-icons/render.lua" yazi "$config") || return 1
    export YAZI_CONFIG_HOME="$path" DOTFILES_YAZI_ICON_SNAPSHOT="$path" DOTFILES_YAZI_ICON_SOURCE="$config"
    ;;
  esac
}
