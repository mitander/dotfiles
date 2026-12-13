{
  description = "Mitander's cross-platform development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    atuin-nixpkgs.url = "github:NixOS/nixpkgs/e7e2a382e62a3b8370c376c97d78770139eeaf6c";

    ruff-nixpkgs.url = "github:NixOS/nixpkgs/422d1ae605d7fcd9896412b37dc065c456c0eefb";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {
    nixpkgs,
    home-manager,
    ...
  }: let
    inherit (nixpkgs) lib;
    username = "mitander";
    profileForSystem = {
      aarch64-darwin = "${username}@darwin";
      aarch64-linux = "${username}@linux-aarch64";
      x86_64-linux = "${username}@linux-x86_64";
    };
    forAllSystems = lib.genAttrs (builtins.attrNames profileForSystem);
    toolsFor = inputs.ruff-nixpkgs.legacyPackages;

    pkgsFor = forAllSystems (system:
      import nixpkgs {
        inherit system;
        overlays = [
          (final: prev: {
            # Keep Home Manager and checks on the same tmux release across platforms.
            tmux = prev.tmux.overrideAttrs (old: rec {
              version = "3.8";
              buildInputs = old.buildInputs ++ lib.optionals final.stdenv.hostPlatform.isDarwin [final.jemalloc];
              configureFlags = old.configureFlags ++ lib.optionals final.stdenv.hostPlatform.isDarwin ["--enable-jemalloc"];
              src = final.fetchFromGitHub {
                owner = "tmux";
                repo = "tmux";
                tag = version;
                hash = "sha256-pv2wlr3coo+E0pfpb58giJJQn9PGgMFqtVA6nk+9JdE=";
              };
            });
          })
        ];
      });

    mkHome = system:
      home-manager.lib.homeManagerConfiguration {
        pkgs = pkgsFor.${system};
        extraSpecialArgs = {
          pinnedAtuin = inputs.atuin-nixpkgs.legacyPackages.${system}.atuin;
          tools = toolsFor.${system};
        };
        modules = [./home/common.nix {home.username = username;}];
      };
    homes = lib.mapAttrs' (system: profile: lib.nameValuePair profile (mkHome system)) profileForSystem;
  in {
    homeConfigurations = homes;
    packages = forAllSystems (system: {file-icons = import ./home/file-icons {pkgs = pkgsFor.${system};};});

    checks = forAllSystems (
      system: let
        profile = profileForSystem.${system};
        pkgs = pkgsFor.${system};
        tools = toolsFor.${system};
      in {
        home = homes.${profile}.activationPackage;
        default =
          pkgs.runCommand "dotfiles-check" {
            nativeBuildInputs = with pkgs; [
              tools.ruff
              tools.pyright
              tools.shfmt
              tools.shellcheck
              tools.prettier
              tools.taplo
              stylua
              alejandra
              fish
              python3
              git
              bash
              fd
              fzf
              neovim
              nodejs
              ripgrep
              tmux
              tree
              tokei
            ];
          } ''
            export HOME="$TMPDIR/home"
            mkdir -p "$HOME"
            cp -R ${./.} source
            chmod -R u+w source
            patchShebangs source
            cd source
            git init -q
            export FISH_INDENT="${pkgs.fish}/bin/fish_indent"
            bash scripts/check
            touch "$out"
          '';
      }
    );

    devShells = forAllSystems (
      system: let
        pkgs = pkgsFor.${system};
        tools = toolsFor.${system};
      in {
        default = pkgs.mkShellNoCC {
          packages = with pkgs; [
            tools.ruff
            tools.pyright
            alejandra
            deadnix
            statix
          ];
        };
      }
    );

    formatter = forAllSystems (system: pkgsFor.${system}.alejandra);

    apps = forAllSystems (
      system: let
        homeManager = home-manager.packages.${system}.home-manager;
      in {
        home-manager = {
          type = "app";
          program = "${homeManager}/bin/home-manager";
          meta.description = "Home Manager CLI pinned by this flake";
        };
      }
    );
  };
}
