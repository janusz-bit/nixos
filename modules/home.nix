# Niezależna konfiguracja standalone Home Managera (analityk danych / programista aplikacji)
# dla innych dystrybucji Linuksa. Hosty NixOS z tego flake'a z niej nie korzystają.
#
# Pierwsze uruchomienie na innym Linuksie:
#   nix --extra-experimental-features 'nix-command flakes' \
#     run github:nix-community/home-manager -- switch -b backup \
#     --flake github:janusz-bit/nixos#dinosaur
{ inputs, ... }:
let
  system = "x86_64-linux";
  username = "dinosaur";
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
in
{
  flake.homeConfigurations.${username} = inputs.home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    modules = [
      (
        { lib, ... }:
        let
          pythonData = pkgs.python3.withPackages (
            ps: with ps; [
              pip
              ipykernel
              jupyterlab
              numpy
              pandas
              polars
              pyarrow
              duckdb
              matplotlib
              seaborn
              plotly
              scipy
              scikit-learn
              openpyxl
              sqlalchemy
              psycopg
            ]
          );
        in
        {
          targets.genericLinux.enable = true;

          home = {
            inherit username;
            homeDirectory = "/home/${username}";
            stateVersion = "26.05";

            sessionPath = [ "$HOME/.local/bin" ];
            sessionVariables = {
              VISUAL = "micro";
              EDITOR = "micro";
              NIXOS_OZONE_WL = "1";
              DO_NOT_TRACK = "1";
              PI_TELEMETRY = "0";
              PI_SKIP_VERSION_CHECK = "1";
            };

            packages = [
              pythonData
            ]
            ++ (with pkgs; [
              # Analiza danych i bazy SQL
              duckdb
              sqlite
              postgresql
              visidata
              miller
              jq
              yq-go
              uv
              ruff
              basedpyright

              # Programowanie aplikacji (web, Rust, C/C++, edytor, narzędzia)
              zed-editor
              nodejs
              pnpm
              rustc
              cargo
              clippy
              rustfmt
              rust-analyzer
              gcc
              cmake
              ninja
              gnumake
              pkg-config
              xh
              ffmpeg

              # Agenci AI i narzędzia Nix
              claude-code
              codex
              pi-coding-agent
              nixd
              nixfmt
              statix
              deadnix

              # Terminal i podstawowe CLI
              micro-full
              gh
              ripgrep
              fd
              fzf
              eza
              bat
              htop
              btop
              fastfetch
              tlrc
              tree
              curl
              wget
              unzip
            ]);
          };

          programs = {
            home-manager.enable = true;

            direnv = {
              enable = true;
              nix-direnv.enable = true;
            };

            git = {
              enable = true;
              settings = {
                user = {
                  name = "janusz-bit";
                  email = "janusz-bit@proton.me";
                };
                init.defaultBranch = "main";
                url."https://github.com/".insteadOf = [
                  "gh:"
                  "github:"
                ];
              };
            };

            delta = {
              enable = true;
              enableGitIntegration = true;
            };

            bash = {
              enable = true;
              initExtra = lib.mkAfter ''
                if [[ $(${lib.getExe' pkgs.procps "ps"} --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} ]]; then
                  shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
                  exec ${lib.getExe pkgs.fish} $LOGIN_OPTION
                fi
              '';
            };

            fish = {
              enable = true;
              shellAliases = {
                ls = "eza -al --color=always --group-directories-first --icons=always";
                la = "eza -a --color=always --group-directories-first --icons=always";
                ll = "eza -l --color=always --group-directories-first --icons=always";
                lt = "eza -aT --color=always --group-directories-first --icons=always";
                "l." = "eza -a | grep -e '^\\.'";
                ".." = "cd ..";
                "..." = "cd ../..";
                "...." = "cd ../../..";
                grep = "grep --color=auto";
                cat = "bat";
                update-home = "home-manager switch --flake github:janusz-bit/nixos#${username} --refresh";
              };
              interactiveShellInit = ''
                function fish_greeting; fastfetch; end
                set -x MANROFFOPT "-c"
                set -x MANPAGER "sh -c 'col -bx | bat -l man -p'"
              '';
            };

            tmux = {
              enable = true;
              keyMode = "vi";
              mouse = true;
              historyLimit = 100000;
              terminal = "tmux-256color";
              extraConfig = "set -as terminal-features ',xterm-256color:sixel'\n";
            };
          };
        }
      )
    ];
  };
}
