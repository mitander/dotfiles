{pkgs}: let
  rev = "a7d49eef27d1143b03a4eeb33859f411b9e93490";
  upstream = "https://raw.githubusercontent.com/yamatsum/nonicons/${rev}";
  font = pkgs.fetchurl {
    url = "${upstream}/dist/nonicons.ttf";
    hash = "sha256-C1GGPViiVjDb/cMwSJIv2zQnJfQpbUVe6DTyjhOHJiU=";
  };
  license = pkgs.fetchurl {
    url = "${upstream}/LICENSE";
    hash = "sha256-izyio0lYD2ztQbKeiINWRqJ93T2JfApthSSOz9Fbuvg=";
  };
  plugins = builtins.fromJSON (builtins.readFile ../../nvim/.config/nvim/lazy-lock.json);
  devicons = pkgs.fetchFromGitHub {
    # A new Lazy pin must not reuse a cached fixed-output source under the previous hash.
    name = "nvim-web-devicons-${plugins.nvim-web-devicons.commit}";
    owner = "nvim-tree";
    repo = "nvim-web-devicons";
    rev = plugins.nvim-web-devicons.commit;
    hash = "sha256-qnHuXUWOV/zXDRO6fTHL41x2wt9lUZbrmVh0IgPyWFc=";
  };
  symbols = pkgs.nerd-fonts.symbols-only;
  nerdFont = "${symbols}/share/fonts/truetype/NerdFonts/Symbols/SymbolsNerdFontMono-Regular.ttf";
  nerdLicenses = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/ryanoasis/nerd-fonts/v${symbols.version}/LICENSE";
    hash = "sha256-H2rU7a5keaqs4xEu3lJ5ojKErlSyo022Y1eu9fZN8WA=";
  };
in
  pkgs.runCommand "flume-file-icons-${builtins.substring 0 7 rev}" {
    nativeBuildInputs = [pkgs.neovim (pkgs.python3.withPackages (ps: [ps.fonttools]))];
  } ''
    export HOME="$TMPDIR/home"
    maps="$out/share/file-icons"
    mkdir -p "$HOME" "$maps" "$out/share/fonts/truetype" "$out/share/ghostty"
    nvim --clean --headless -l ${./tool-maps.lua} ${devicons} ${../../nvim/.config/nvim/lua/mitander/icons.lua} "$maps"
    set -- ${font} ${nerdFont} "$maps/codepoints.txt" "$out/share/fonts/truetype/FlumeFileIcons.ttf" "$out/share/ghostty/file-icons"
    python ${./build.py} "$@"
    python ${./check.py} "$@"
    install -Dm644 ${devicons}/LICENSE "$out/share/licenses/flume-file-icons/devicons"
    install -Dm644 ${license} "$out/share/licenses/flume-file-icons/Nonicons"
    install -Dm644 ${nerdLicenses} "$out/share/licenses/flume-file-icons/NerdFonts"
  ''
