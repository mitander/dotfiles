# dotfiles

My configuration for Apple Silicon macOS and Linux (ARM64/x86-64) managed with Nix.

## Install

Install Nix and Git first, plus the Xcode command line tools on macOS. Nix installs Ghostty, so
remove any separately installed copy before applying.

Keep the checkouts at these paths. Home Manager links configuration files directly to `~/dotfiles`.

```sh
mkdir -p ~/c/p
git clone https://github.com/mitander/flume.nvim.git ~/c/p/flume.nvim
git clone --branch flume-personal https://github.com/mitander/ltui.git ~/c/p/ltui
git clone https://github.com/mitander/dotfiles.git ~/dotfiles

cd ~/dotfiles
./scripts/dotfiles doctor
./scripts/dotfiles build
./scripts/dotfiles apply
./scripts/setup-trackers
```

On Linux, run the `non-nixos-gpu-setup` command printed by `apply` with `sudo` to set up Ghostty's
GPU drivers. Log out and back in so the desktop finds its launcher.

On the first Neovim launch, let Lazy install the locked plugins. Then run `:TSInstallConfigured`,
`:FlumeSync` and `:FlumeInstallExtras`, in that order.

## After editing

Most edits don't need a Nix rebuild. Run `dotfiles reload` for Fish or tmux, restart Neovim for
editor changes, or run `:FlumeSync` in Neovim for palette changes. Use `dotfiles apply` when Nix
packages or managed links change.

Set Myran tools and shortcuts in [config.toml](myran/.config/myran/config.toml). Home Manager links
this file but doesn't install `myran` or `pi-mobile`. Both need to be on tmux's `PATH`. After
changing shortcuts, run `dotfiles reload` inside tmux. Tool changes apply to new launches.

Run `dotfiles check` for formatting and isolated tests, or `dotfiles` for the full command guide.
