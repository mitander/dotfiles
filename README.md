# dotfiles

My Fish, Neovim, tmux and Ghostty configuration for Apple Silicon macOS and Linux (ARM64/x86-64).
Managed with Nix. Also depends on my private myran and bronson projects.

## Install

With Nix and Git installed (plus Xcode command line tools on macOS):

```sh
mkdir -p ~/c/p
git clone https://github.com/mitander/flume.nvim.git ~/c/p/flume.nvim
git clone --branch flume-personal https://github.com/mitander/ltui.git ~/c/p/ltui
git clone https://github.com/mitander/dotfiles.git ~/dotfiles

cd ~/dotfiles
./scripts/dotfiles doctor
./scripts/dotfiles build
./scripts/dotfiles apply
./scripts/setup-trackers  # Python 3.11+
```

### Ghostty

Nix installs Ghostty on both platforms: the source build on Linux and the official app bundle
(`ghostty-bin`) on macOS. Upgrade it with `nix flake update nixpkgs`, then `dotfiles apply`. Remove
any copy installed by apt, Homebrew or a downloaded `.dmg` first.

Ghostty uses Maple Mono for text and **Flume File Icons** for the file and folder column. The font
fits both [Nonicons](https://github.com/yamatsum/nonicons) and Nerd Fonts artwork inside the same
cell. Neovim, Lazygit, Yazi and icon-enabled `lsd` keep their own colors and spacing. After
`dotfiles apply`, open a new Ghostty window. `ghostty +show-face --string='A'` should report
Maple Mono for `A` and Flume File Icons for Lua, settings and Nix.

[Personal overrides](nvim/.config/nvim/lua/mitander/icons.lua) select only the glyphs that differ
from `nvim-web-devicons`. `nix build .#file-icons` uses the revision in `lazy-lock.json` plus the
[CLI filename aliases](home/file-icons/tool-maps.lua) to generate the font inventory and tool maps.
When updating that plugin, update its Nix source hash in `home/file-icons/default.nix` too. The font
build rejects missing or oversized artwork. Flume supplies colors, not glyphs. On launch the managed
Lazygit and Yazi binaries resolve their generated maps against `current/palette.json` in Flume's
data directory. Reopen the app after `:FlumeSync` to pick up a switch. Before the first sync they
use Mesa, like Neovim. Each launch selects a config snapshot under
`$XDG_CACHE_HOME/dotfiles/file-icons` (default: `~/.cache/dotfiles/file-icons`). Concurrent launches
do not overwrite each other's maps. Private app configs bypass this setup.

To inspect the whole column at your actual terminal size, run
`nvim --clean -c 'luafile tests/nvim-devicons-preview.lua'` from this checkout. `]` advances through
the catalog and `Tab` changes palette. The marked cell above each icon column shows its target
width. Stroke weight and rasterization still vary by terminal.

On Linux, the first `dotfiles apply` prints a `non-nixos-gpu-setup` command. Run it once with
`sudo`. It links Nix's Mesa drivers into `/run/opengl-driver` on every boot. Home Manager prints it
again when the drivers change. Log out and back in once so the desktop finds Ghostty's launcher.

Keep the checkouts at these paths. On the first Neovim launch, let Lazy install the locked plugins,
then run `:TSInstallConfigured`, `:FlumeSync` and `:FlumeInstallExtras`. Parser installation is
explicit, not part of ordinary startup. Nix supplies the Tree-sitter CLI, a Linux C compiler,
Marksman, Go and `goimports`. Rust stays with rustup, and project-specific Gleam, Zig/ZLS and
JavaScript lint tools stay with their projects.

## Commands

```sh
dotfiles              # show which refresh command to use
dotfiles reload       # reread tmux, this Fish shell and installed Flume fragments
dotfiles build        # build package/link changes without activating
dotfiles apply        # install/activate Nix packages and managed links, then reload
dotfiles check        # formatting, types and isolated tests
dotfiles doctor       # check the selected profile and checkout
dotfiles eval         # evaluate all supported systems
dotfiles generations  # list Home Manager history
```

To check the Tmux color composition against all four Flume palettes:

```sh
FLUME_RUNTIME=~/c/p/flume.nvim bash tests/tmux-run-borders.sh
```

This uses a private server and attached terminal client. It checks rendered normal messages, vi
command-mode prompts, inactive labels, unfilled scroll positions, quiet active tabs with teal focus
text, and filled zoom badges. The ordinary gate checks the tracked fallback composition without
requiring a Flume checkout. `FLUME_RUNTIME=~/c/p/flume.nvim ./scripts/check yazi` also checks the
real file picker's selection slots against all four terminal palettes. Yazi uses reversed terminal
magenta and the canvas rather than ANSI black as filled-label text. Its named-slot configuration
follows the terminal palette, not a separate RGB theme.

## Checks

`dotfiles check` runs offline fixture tests without installed plugins or live sessions. The Nix CI
runs that gate and builds the Home Manager environment on macOS ARM64 and Linux ARM64/x86-64. It
does not activate either environment.

After installing plugins and parsers, check their real integration separately:

```sh
./scripts/check nvim-startup  # activation, completion, textobjects, quickfix and review panels
./scripts/check files         # Oil/tree navigation and quit safeguards
./scripts/check icons         # packaged tool maps and installed devicons consumers
./scripts/check fzf
./scripts/check preview
./scripts/check formatters
./scripts/check luals
./scripts/check rust          # requires rustup's tools
./scripts/check yazi
./scripts/check myran         # requires installed Myran and tmux plugins
./scripts/check myran-editor  # macOS only, disposable app and HOME
```

These checks use disposable files and private tmux servers. The startup check records timings but
stubs language-server starts, so it does not measure server latency. Keep the native Linux and macOS
runs distinct from cross-system Nix evaluation. `dotfiles-format check` checks this checkout's style
from any working directory, including when invoked through its Home Manager link.

## Neovim ownership

Nix owns the editor and shared executables. `lazy-lock.json` owns plugin revisions. Lazy handles
command/filetype loading, so switching to the native package manager would also require replacing
those loading rules. `init.lua` owns common options and mappings. Filetype-only overrides belong in
`after/ftplugin/`, after Neovim's defaults, with `undo_ftplugin` cleanup. Shared language
indentation stays in one FileType rule rather than five identical files.

| Workflow                                     | Owner                                                                |
| -------------------------------------------- | -------------------------------------------------------------------- |
| Edit directories with `-`                    | Oil                                                                  |
| Project tree with `<C-n>`                    | nvim-tree, loaded on demand                                          |
| Search and selection                         | fzf-lua. Snacks supplies image previews, not another picker          |
| Inline Git feedback                          | Gitsigns                                                             |
| Editable diff/merge review with `<leader>gd` | DiffBandit, including review close and commit panels                 |
| Repository operations with `<leader>gg`      | LazyGit, routed through Myran inside tmux                            |
| Quickfix preview and Enter-to-open-and-close | bqf. The qf ftplugin owns only close keys                            |
| Undo history with `<leader>u`                | Undotree, retained for its diff panel beyond the native textual tree |

The configuration uses native LSP configuration, diagnostics, inlay hints and Treesitter APIs. Blink
retains the shared completion interface for LSP, snippets, paths, buffer words and commands. Native
additions are useful when they replace a responsibility without losing these workflows.

## Refresh after editing

| Changed                                  | Action                                                                                           |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Fish or tmux configuration               | `dotfiles reload`                                                                                |
| Neovim configuration                     | Restart Neovim                                                                                   |
| Flume palette or source                  | `:FlumeSync` in Neovim. This setup enables `dev = true`, so source and exports refresh together. |
| ltui or bronson source                   | Quit and reopen that app. Both run from editable checkouts.                                      |
| Nix packages or managed links in `home/` | `dotfiles apply`                                                                                 |

Config files are live-linked, but running applications must reread them. `reload` uses no Nix. In
Fish it refreshes only the calling shell, including installed Flume color/tool fragments. Other
existing shells keep their loaded settings. Ghostty's reload shortcut only reloads Ghostty.

Flume sync requests Ghostty and tmux reloads and notifies Pi when configured. Reopen other running
apps if their colors are stale. Existing Fish shells can use `dotfiles reload`. Normal Flume users
without dev mode sync bundled palettes without source regeneration.

Python dependency changes need environment setup, not Nix activation. For ltui, run
`./scripts/setup-trackers`. Ordinary Python source edits only need an app restart. Before
activation, use `./scripts/dotfiles` if the command is not installed yet.
