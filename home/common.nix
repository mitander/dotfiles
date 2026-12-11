{
  config,
  lib,
  pkgs,
  pinnedAtuin,
  tools,
  ...
}: let
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  homeRoot =
    if isDarwin
    then "/Users"
    else "/home";
  dotfilesDirectory = "${config.home.homeDirectory}/dotfiles";

  # Keep one format per face so macOS does not register duplicate font identities.
  jetbrainsMono =
    pkgs.runCommand "jetbrains-mono-static-${pkgs.jetbrains-mono.version}" {
      inherit (pkgs.jetbrains-mono) pname version;
    } ''
      mkdir -p "$out/share/fonts/truetype"
      for font in ${pkgs.jetbrains-mono}/share/fonts/truetype/*.ttf; do
        case "$font" in
          *'['*) continue ;;
        esac
        ln -s "$font" "$out/share/fonts/truetype/"
      done
    '';

  fileIcons = import ./file-icons {inherit pkgs;};
  # Select a personal config snapshot before exec, without changing unrelated app configurations.
  withFileIcons = pkg:
    pkgs.symlinkJoin {
      name = "${pkg.name}-file-icons";
      paths = [pkg];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        wrapProgram "$out/bin/${pkg.pname}" --run ${lib.escapeShellArg ''
          source ${./file-icons/launch.sh}
          DOTFILES_ICON_TEMPLATES=${fileIcons}/share/file-icons configure_file_icons ${pkg.pname} ${lib.escapeShellArg dotfilesDirectory} ${pkgs.neovim}/bin/nvim "$@" || exit $?
        ''}
      '';
    };

  live = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesDirectory}/${path}";

  # The macOS host develops Flume from a checkout. Other hosts use Neovim's Lazy install.
  flumeCheckout =
    if isDarwin
    then "${config.home.homeDirectory}/c/p/flume.nvim"
    else null;
  flumeDirectory =
    if flumeCheckout != null
    then flumeCheckout
    else "${config.xdg.dataHome}/nvim/lazy/flume.nvim";
  flume = path: config.lib.file.mkOutOfStoreSymlink "${flumeDirectory}/${path}";

  # Nixpkgs builds Ghostty only for Linux. macOS uses the official app bundle.
  ghostty =
    if isDarwin
    then pkgs.ghostty-bin
    else pkgs.ghostty;
in {
  home = {
    homeDirectory = "${homeRoot}/${config.home.username}";

    # Do not change during routine upgrades.
    stateVersion = "26.05";

    packages = with pkgs;
      [
        # Shell and navigation
        pinnedAtuin
        bat
        direnv
        fd
        fish
        fzf
        lsd
        ripgrep
        tmux
        tree
        tokei
        (withFileIcons yazi)
        python3
        zoxide

        # Image conversion for Neovim's Snacks image viewer
        imagemagick

        # Development tools
        clang-tools
        curl
        delta
        dotnet-sdk_10
        gh
        git
        go
        gotools
        jq
        (withFileIcons lazygit)
        mise
        netcoredbg
        perl
        neovim
        tree-sitter
        unzip
        uv
        zig

        # Language servers. Rust stays with rustup; ZLS follows the project Zig toolchain.
        gopls
        lua-language-server
        marksman
        roslyn-ls
        typescript-language-server
        vscode-langservers-extracted

        # Formatters and diagnostics
        alejandra
        tools.dprint
        tools.prettier
        tools.prettierd
        tools.pyright
        tools.ruff
        tools.shellcheck
        tools.shfmt
        tools.taplo
        tools.typescript
        stylua

        # Fonts
        jetbrainsMono
        maple-mono.truetype
        fileIcons

        # Terminal
        ghostty
      ]
      # Parser builds need a C compiler. macOS uses the Xcode command line tools.
      ++ lib.optionals isLinux [socat stdenv.cc];
  };

  # Platform integration
  fonts.fontconfig.enable = isLinux;

  # Desktop entries and GPU drivers for Nix-built GUI apps such as Ghostty on non-NixOS Linux.
  targets.genericLinux.enable = isLinux;

  programs.home-manager.enable = true;

  launchd.agents = lib.optionalAttrs isDarwin (lib.mapAttrs' (command: schedule:
    lib.nameValuePair "disk-cleanup-${command}" {
      enable = true;
      config = {
        ProgramArguments = [
          "${pkgs.python3}/bin/python3"
          "${dotfilesDirectory}/scripts/disk-cleanup.py"
          command
          "--scheduled"
        ];
        StartCalendarInterval = [schedule];
      };
    }) {
    status = {
      Hour = 9;
      Minute = 0;
    };
    report = {
      Weekday = 0;
      Hour = 10;
      Minute = 0;
    };
  });

  # Checkout validation
  home.activation.checkDotfilesCheckout = lib.hm.dag.entryBefore ["checkLinkTargets"] ''
    dotfiles_expected_checkout=${lib.escapeShellArg dotfilesDirectory}
    if [[ ! -d "$dotfiles_expected_checkout" || ! -f "$dotfiles_expected_checkout/flake.nix" ]]; then
      echo "Expected live-linked dotfiles checkout is missing: $dotfiles_expected_checkout" >&2
      echo "Clone this repository there or activate a profile with the correct path." >&2
      exit 1
    fi
    unset dotfiles_expected_checkout
  '';

  # Live configuration links
  xdg.configFile =
    {
      ".lldbinit".source = live "lldb/.config/.lldbinit";
      "bronson/flume".source = flume "extras";
      "dprint".source = live "dprint/.config/dprint";
      "fish/config.fish".source = live "fish/.config/fish/config.fish";
      "ghostty/config".source = live "ghostty/.config/ghostty/config";
      "ghostty/file-icons".source = "${fileIcons}/share/ghostty/file-icons";
      "lazygit/config.yml".source = live "lazygit/.config/lazygit/config.yml";
      "lazygit/diff.yml".source = live "lazygit/.config/lazygit/diff.yml";
      "lazygit/icons.yml".source = live "home/file-icons/lazygit.yml";
      "lazygit/flume.yml".source = flume "extras/current/lazygit.yml";
      "lsd/config.yaml".source = live "lsd/.config/lsd/config.yaml";
      "mise/config.toml".source = live "mise/.config/mise/config.toml";
      "myran/config.toml".source = live "myran/.config/myran/config.toml";
      "nvim".source = live "nvim/.config/nvim";
      "yazi/yazi.toml".source = live "yazi/.config/yazi/yazi.toml";
      "yazi/keymap.toml".source = live "yazi/.config/yazi/keymap.toml";
      "lsd/icons.yaml".source = "${fileIcons}/share/file-icons/icons.yaml";
      "yazi/theme.toml".source = live "yazi/.config/yazi/theme.toml";
      "stylua/.stylua.toml".source = live "stylua/.config/stylua/.stylua.toml";
    }
    // lib.optionalAttrs (flumeCheckout != null) {
      # Neovim, ltui and the checks find the checkout through this variable.
      "fish/conf.d/flume.fish".text = ''
        set -gx FLUME_RUNTIME ${lib.escapeShellArg flumeCheckout}
      '';
    }
    // lib.optionalAttrs isLinux {
      "ghostty/linux".source = live "ghostty/.config/ghostty/linux";

      # The desktop launcher starts Ghostty through D-Bus, which needs this unit.
      # systemd does not search the Nix profile for user units.
      "systemd/user/app-com.mitchellh.ghostty.service".source = "${ghostty}/share/systemd/user/app-com.mitchellh.ghostty.service";
      # Activation must not restart the running instance and close every terminal window.
      "systemd/user/app-com.mitchellh.ghostty.service.d/overrides.conf".text = ''
        [Unit]
        X-SwitchMethod=keep-old
      '';
    };

  # Command and tmux links
  home.file = {
    ".gitconfig".source = live "git/.gitconfig";
    ".local/bin/disk-cleanup".source = live "scripts/disk-cleanup.py";
    ".local/bin/dotfiles".source = live "scripts/dotfiles";
    ".local/bin/lazygit-diff".source = live "scripts/lazygit-diff";
    ".local/bin/myran-yazi".source = live "scripts/myran-yazi";
    ".local/bin/dotfiles-format".source = live "scripts/format.sh";
    ".local/bin/ltui".source = live "tracker-tui/launch";
    ".local/bin/bronson".source = live "scripts/bronson";
    ".tmux.conf".source = live "tmux/.tmux.conf";
    ".tmux/workspace-status.conf".source = live "tmux/.tmux/workspace-status.conf";
  };

  # Mutable agent state stays unmanaged. The Flume-managed lsd colors file
  # remains linked so theme changes apply without a Home Manager activation.

  # Keep activation builds focused on the environment.
  manual.manpages.enable = false;
}
