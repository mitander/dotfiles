# dotfiles

Dotfiles for macOS (Apple Silicon) and Linux (ARM64 and x86-64), managed with Nix and Home Manager.

## Install

You'll need Nix and Git. On macOS, you'll also need the Xcode Command Line Tools. If you've already
installed Ghostty, remove it first. Nix will install its own copy.

Clone the repos into the directories below. The paths matter because Home Manager links directly to
the files in `~/dotfiles`.

```sh
mkdir -p ~/c/p
git clone --branch flume-personal https://github.com/mitander/ltui.git ~/c/p/ltui
git clone https://github.com/mitander/dotfiles.git ~/dotfiles

cd ~/dotfiles
./scripts/dotfiles doctor
./scripts/dotfiles build
./scripts/dotfiles apply
./scripts/setup-trackers
```

On Linux, `apply` prints a `non-nixos-gpu-setup` command. Run it with `sudo` so Ghostty can use your
GPU drivers. Log out and back in to see Ghostty in your app launcher.

The first time you open Neovim, wait for Lazy to install the plugins. Then run
`:TSInstallConfigured`, `:FlumeSync` and `:FlumeInstallExtras` in that order.

Lazy installs flume.nvim from the commit in `lazy-lock.json`. On macOS, Home Manager points
`FLUME_RUNTIME` at a checkout in `~/c/p/flume.nvim` instead, so clone it there before `apply`. Lazy
keeps no lock entry for a local checkout, so don't commit a lockfile from macOS that drops
flume.nvim.

Projects pin their Node, pnpm and other tool versions in `.tool-versions` or `mise.toml`. Run
`mise install` in a new checkout. Entering a directory never downloads anything.
