# paths
set -q DOTFILES_DIR; or set -gx DOTFILES_DIR "$HOME/dotfiles"

if test -x /opt/homebrew/bin/brew
    if not set -q HOMEBREW_PREFIX; or not contains -- /opt/homebrew/bin $PATH
        eval (/opt/homebrew/bin/brew shellenv fish)
    end
end

# prefer Nix over Homebrew
for nix_bin in /nix/var/nix/profiles/default/bin $HOME/.nix-profile/bin
    if test -d $nix_bin
        while set -l path_index (contains -i -- $nix_bin $PATH)
            set -e PATH[$path_index]
        end
        set -p PATH $nix_bin
    end
end
set -gx PATH $PATH

# nvim
# Remove this compatibility lookup once all hosts have `myran workspace matches`.
function __myran_legacy_match
    set -l target
    test -n "$TMUX_PANE"; and set target -t "$TMUX_PANE"
    set -l session (command tmux display-message -p $target '#{session_id}')
    or return $status
    set -l root (command tmux show-options -qv -t "$session" @workspace_root)
    or return $status
    if test -z "$root"
        set root (command tmux show-options -qv -t "$session" @project_root)
        or return $status
    end

    set -l cwd (path resolve -- .)
    or return $status
    set -l project "$cwd"
    while not test -e "$project/.git"
        if test "$project" = /
            set project "$cwd"
            break
        end
        set project (path dirname -- "$project")
        or return $status
    end
    test "$root" = "$project"; and echo yes; or echo no
end

function nvim
    if test -z "$TMUX"; or test -n "$NVIM"; or test -n "$TMUX_EDIT_BYPASS"; or not command -q myran
        command nvim $argv
        return $status
    end

    set -l matched (command myran workspace matches 2>&1)
    set -l result $status
    if test $result -ne 0
        if test $result -ne 1; or test "$matched" != 'myran: workspace requires open [path], switch or forget <path>'
            printf '%s\n' $matched >&2
            return $result
        end
        set matched (__myran_legacy_match)
        or return $status
    end
    if test "$matched" = no
        command nvim $argv
        return $status
    end
    if test "$matched" != yes
        echo 'Unexpected response from myran workspace matches.' >&2
        return 1
    end

    set -l paths
    set -l literal 0
    for arg in $argv
        if test $literal = 0; and test "$arg" = --
            set literal 1
            continue
        end
        if test $literal = 0; and string match -qr '^[+-]' -- "$arg"
            echo 'Use command nvim for startup flags or +commands (myran open accepts paths only).' >&2
            return 2
        end
        set -a paths "$arg"
    end
    command myran open -- $paths
end

function vim
    nvim $argv
end

# reload
alias so 'source "$XDG_CONFIG_HOME/fish/config.fish"'

function dotfiles
    command dotfiles $argv
    or return
    contains -- "$argv[1]" reload apply; or return 0

    # reload the theme without running all of conf.d again
    set -l fish_dir ~/.config/fish
    set -q XDG_CONFIG_HOME; and set fish_dir "$XDG_CONFIG_HOME/fish"
    for fragment in "$fish_dir"/conf.d/{flume,flume-tools}.fish
        test -f "$fragment"; and source "$fragment"
    end
    source "$fish_dir/config.fish"
    return 0
end

# aliases
alias :q exit
if command -q tree
    alias tree "tree --gitignore"
end

function lt --description 'Tree with aligned per-file lines of code'
    python3 "$DOTFILES_DIR/scripts/loc-tree.py" $argv
end

test -x ./zig/zig; and alias zig "./zig/zig"

command -q bat; and alias cat bat
command -q lsd; and alias ls lsd
alias l "ls -l"
alias la "ls -a"
alias lla "ls -la"

# tmux
function tn
    myran workspace open $argv
end
alias ta "tmux attach-session -t "
function tm
    myran workspace switch $argv
end
alias tls "tmux ls"

# lazygit: only append to Flume's default config list
set -l lg_dir "$HOME/.config/lazygit"
set -q XDG_CONFIG_HOME; and set lg_dir "$XDG_CONFIG_HOME/lazygit"
set -l lg_files (string split , -- "$LG_CONFIG_FILE")
if test (count $lg_files) -eq 2; and test "$lg_files[1]" = "$lg_dir/config.yml"; and test -f "$lg_dir/flume.yml"; and test (path resolve -- "$lg_files[2]") = (path resolve -- "$lg_dir/flume.yml")
    if test -L "$lg_dir/icons.yml"
        set -gx LG_CONFIG_FILE "$LG_CONFIG_FILE,$lg_dir/icons.yml"
    end
    if test -f "$lg_dir/diff.yml"
        set -gx LG_CONFIG_FILE "$LG_CONFIG_FILE,$lg_dir/diff.yml"
    end
end

# git
function gg
    if test -n "$TMUX"
        myran role open git $argv
    else
        lazygit $argv
    end
end

function gs
    git add -N .
    git diff --summary --stat

    for file in (git ls-files --others --exclude-standard)
        git diff --no-index --stat /dev/null "$file"; or true
    end
end

alias gl "git log --oneline --graph --color=always --abbrev-commit --date=short | less -REX"
alias gc "git commit"
alias ga "git add"
alias gaa "git add ."
alias gp "git push"
alias gpp "git push --force"
alias gr "git rebase -i"
alias ge "git commit --amend --no-edit"
alias gx "git commit --no-verify"

# docker
alias dc "docker compose"
alias dcd "docker compose down"
alias dcu "docker compose up"
alias dl "docker logs"
alias dps "docker ps"
alias dpp "docker compose pull"

# keyboard repeat
if status is-interactive; and test -n "$DISPLAY"; and command -q xset; and test (uname) = Linux
    xset r rate 275 40
end

set fish_greeting

# vi bindings
if status is-interactive
    fish_vi_key_bindings
end

function fish_mode_prompt
    # hide the mode indicator
end

# prompt
function __dotfiles_prompt_metadata_color
    set_color normal
    if set -q fish_pager_color_description[1]
        set_color $fish_pager_color_description
    end
end

function fish_prompt
    set -l last_status $status

    __dotfiles_prompt_metadata_color
    echo -n "[$hostname] "
    set_color --bold blue
    echo -n (prompt_pwd)

    set_color normal
    fish_git_prompt ' [%s]'
    set_color normal
    echo -n " "

    if test $last_status -ne 0
        set_color red
    end
    echo -n '$'
    set_color normal
    echo -n " "
end

function fish_right_prompt
    __dotfiles_prompt_metadata_color
    echo -n $(date +%H:%M:%S)
    set_color normal
end

# sync history between panes
set -gx fish_history default
function fish_preexec --on-event fish_preexec
    history merge
end

function fish_postexec --on-event fish_postexec
    history save
end

# tmux pane navigation
function __workspace_navigation_set
    test -n "$TMUX_PANE"; or return
    command -q tmux; or return
    command tmux set-option -pq -t "$TMUX_PANE" @workspace_navigation application
end

function __workspace_navigation_postexec --on-event fish_postexec
    test -n "$TMUX_PANE"; or return
    command -q tmux; or return
    command tmux set-option -pu -t "$TMUX_PANE" @workspace_navigation >/dev/null 2>&1
end

# fzf
if command -q rg
    set -gx FZF_DEFAULT_COMMAND "rg --files --hidden -g '!{.git,vendor,.vscode,.gitlab,*cache*}/*'"
end

# ctrl-t starts in the directory typed so far
function __dotfiles_fzf_files
    set -l root .
    if test -n "$dir"
        # the slash protects trailing newlines in the directory name
        set root (string unescape -- "$dir/" | string collect)
    end

    if command -q fd
        command fd --print0 --color=never --type f --type d --hidden --follow --exclude .git -- . "$root"
    else
        command rg --files --null --hidden -g '!.git' -- "$root"
    end
end

set -gx FZF_CTRL_T_COMMAND 'fish -c __dotfiles_fzf_files'
# --read0 might be part of a query. remember what we added across reloads
if not set -q __dotfiles_fzf_ctrl_t_options; or test "$FZF_CTRL_T_OPTS" != "$__dotfiles_fzf_ctrl_t_options"
    set -gx FZF_CTRL_T_OPTS "$FZF_CTRL_T_OPTS --read0"
    set -gx __dotfiles_fzf_ctrl_t_options "$FZF_CTRL_T_OPTS"
end

# editor and pager
set -gx EDITOR nvim
set -gx TERMINAL ghostty
set -gx PAGER "less -RF"
set -gx MANPAGER "$PAGER"
set -gx MANWIDTH 999
set -gx KEYTIMEOUT 1
# MSBuild otherwise keeps a worker per core alive for minutes after every build.
set -gx MSBUILDDISABLENODEREUSE 1

# man pages
set -gx LESS_TERMCAP_mb (printf "\e[1;34m")
set -gx LESS_TERMCAP_md (printf "\e[1;34m")
set -gx LESS_TERMCAP_me (printf "\e[0m")
set -gx LESS_TERMCAP_se (printf "\e[0m")
set -gx LESS_TERMCAP_ue (printf "\e[0m")
set -gx LESS_TERMCAP_us (printf "\e[4;32m")

# xdg
test -n "$XDG_DATA_HOME"; or set -gx XDG_DATA_HOME $HOME/.local/share
test -n "$XDG_CONFIG_HOME"; or set -gx XDG_CONFIG_HOME $HOME/.config
test -n "$XDG_CACHE_HOME"; or set -gx XDG_CACHE_HOME $HOME/.cache
test -n "$XDG_DOWNLOAD_DIR"; or set -gx XDG_DOWNLOAD_DIR $HOME/Downloads

# extra paths
contains ~/.local/bin $PATH
or set PATH ~/.local/bin $PATH

fish_add_path --path --append ~/.dprint/bin

if status is-login
    contains /usr/bin $PATH
    or set PATH /usr/bin $PATH

    contains /usr/local/bin $PATH
    or set PATH /usr/local/bin $PATH
end

# local overrides
test -r $HOME/.custom.fish; and source $HOME/.custom.fish

test -f "$XDG_CONFIG_HOME/fish/scripts/fish-autosuggestions.fish"; and source "$XDG_CONFIG_HOME/fish/scripts/fish-autosuggestions.fish"

status is-interactive; or return 0

# fzf bindings
if command -q fzf
    command fzf --fish 2>/dev/null | source

    function fzf
        __workspace_navigation_set
        command fzf $argv
        set -l fzf_status $status
        __workspace_navigation_postexec
        return $fzf_status
    end
end

command -q atuin; and atuin init fish --disable-up-arrow | source
command -q zoxide; and zoxide init fish | source
# Select each project's pinned tools from .tool-versions or mise.toml. Installs stay explicit.
command -q mise; and mise activate fish | source

# bind last so plugins don't override tab
for key in tab ctrl-i
    bind -M insert $key '
        if commandline --search-field >/dev/null
            commandline -f complete
        else
            commandline -f complete-and-search
        end
    '
end
bind -M insert ctrl-n down-or-search
bind -M insert ctrl-p up-or-search
