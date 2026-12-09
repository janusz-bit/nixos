# Wspólna podstawa każdego hosta (implementacja — opcje w modules/options.nix):
# Nix/nixpkgs, CLI, powłoka (bash -> fish, tmux), git, SSH, fail2ban, polityka
# T3 Code bez telemetrii, aliasy update oraz agenix z per-process wrapperami.
{ inputs, self, ... }:
{
  flake.modules.nixos.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.my) site host;
      user = host.defaultUser;
      inherit (pkgs.stdenv.hostPlatform) system;

      secretPath = name: (config.age.secrets.${name} or (throw "base: brak age.secrets.${name}")).path;
      userSecret = file: {
        file = site.secretsDir + "/${file}";
        owner = user;
        mode = lib.mkDefault "0400";
      };

      # Sekrety wstrzykiwane per proces zamiast globalnych exportów.
      mkWrapper =
        name: vars:
        pkgs.writeTextDir "share/fish/vendor_functions.d/${name}.fish" ''
          function ${name} --description ${lib.escapeShellArg "${name} z kluczami z agenix"}
          ${
            lib.concatStrings (
              lib.mapAttrsToList (
                var: spec:
                let
                  sec = if builtins.isString spec then spec else spec.secret;
                  flt = if builtins.isString spec then "" else spec.filter;
                in
                ''
                  set -l __sec ${lib.escapeShellArg (secretPath sec)}
                  test -r "$__sec"; or begin; echo "${name}: brak dostępu do $__sec" >&2; return 1; end
                  set -lx ${var} (command cat "$__sec"${flt})
                ''
              ) vars
            )
          }command ${name} $argv
          end
        '';

      commonKeys = {
        OLLAMA_API_KEY = "ollama-api-key";
        OPENROUTER_API_KEY = "openrouter-api-key";
      };
      fishWrappers = {
        prime-agent =
          commonKeys
          // lib.optionalAttrs (config.age.secrets ? trilium-etapi) {
            TRILIUM_ETAPI_TOKEN = "trilium-etapi";
          };
        pi = commonKeys;
        opencode2 = {
          OLLAMA_API_KEY = "ollama-api-key";
          OPENCODE_GO_API_KEY = "opencode";
          LLMGATEWAY_API_KEY = {
            secret = "llmgateway-api-key-shared";
            filter = " | string split -m1 -f2 '='";
          };
        };
      };

      ollamaServe = pkgs.writeShellApplication {
        name = "ollama-serve";
        text = ''
          OLLAMA_API_KEY="$(<"$CREDENTIALS_DIRECTORY/ollama-api-key")"
          export OLLAMA_API_KEY
          exec ${lib.getExe config.services.ollama.package} serve
        '';
      };
      ipTables =
        f:
        lib.concatMapStrings f [
          "iptables"
          "ip6tables"
        ];
      ollamaRule = "OUTPUT -o lo -p tcp --dport ${toString config.services.ollama.port} -m owner ! --uid-owner root -m owner ! --uid-owner ${lib.escapeShellArg user} -j REJECT";

      t3Policy = (pkgs.formats.json { }).generate "t3code-policy.json" {
        schemaVersion = 1;
        organization = "github:${site.owner}/${site.repo.name}";
        limits.telemetry = false;
      };
      rebuild =
        mode: ref:
        "${mode} --flake ${ref}#${host.flakeTarget}"
        + lib.optionalString (ref == site.repo.flake) " --refresh";
      ezaAlias = flags: "eza ${flags} --color=always --group-directories-first --icons=always";
    in
    {
      imports = [ inputs.agenix.nixosModules.default ];

      assertions = [
        {
          assertion = config.my.tailscale.serve == { } || config.services.tailscale.enable;
          message = "my.tailscale.serve wymaga my.tailscale.enable = true.";
        }
      ]
      ++ lib.optional (config.services.ollama.enable && config.networking.firewall.enable) {
        assertion = !config.networking.nftables.enable;
        message = "base: reguły owner dla Ollama wymagają wyłączonego nftables.";
      };

      nixpkgs = {
        config.allowUnfree = true;
        overlays = [ self.overlays.local-packages ];
      };

      nix = {
        settings.experimental-features = [
          "nix-command"
          "flakes"
        ];
        gc = {
          automatic = true;
          dates = lib.mkDefault "weekly";
          options = lib.mkDefault "--delete-older-than 7d";
        };
        optimise.automatic = true;
      };

      networking.nameservers = [
        "9.9.9.9"
        "149.112.112.112"
        "2620:fe::fe"
        "2620:fe::9"
      ];
      boot.zfs.forceImportRoot = false;

      environment = {
        localBinInPath = true;
        sessionVariables = {
          VISUAL = "micro";
          EDITOR = "micro";
        };
        shellAliases = {
          update = "nixos-rebuild ${rebuild "switch" site.repo.flake} --sudo";
          update-boot = "nixos-rebuild ${rebuild "boot" site.repo.flake} --sudo";
          update-reboot = "sudo sh -c 'nixos-rebuild ${rebuild "boot" site.repo.flake} && systemctl reboot'";
          update-local = "nixos-rebuild ${rebuild "switch" site.repo.path} --sudo";
          update-local-boot = "nixos-rebuild ${rebuild "boot" site.repo.path} --sudo";
        };
        etc."t3code/policy.json".source = pkgs.runCommand "t3code-policy.json" { } ''
          HOME=$TMPDIR ${
            lib.getExe' inputs.llm-agents.packages.${system}.t3code.unwrapped "t3"
          } policy check ${t3Policy}
          cp ${t3Policy} $out
        '';
        systemPackages =
          (with pkgs; [
            micro-full
            nixd
            nixfmt-tree
            uv
            statix
            nix-update
            tlrc
            fzf
            htop
            eza
            bat
            fastfetch
            gh
          ])
          ++ [ inputs.agenix.packages.${system}.default ]
          ++ lib.mapAttrsToList mkWrapper fishWrappers;
      };

      programs = {
        nix-ld.enable = true;
        direnv.enable = true;
        gnupg.agent.enable = true;
        ssh.enableAskPassword = lib.mkDefault true;

        git = {
          enable = true;
          config = {
            user = {
              name = site.owner;
              inherit (site) email;
            };
            init.defaultBranch = "main";
            url."https://github.com/".insteadOf = [
              "gh:"
              "github:"
            ];
          };
        };

        bash.interactiveShellInit = ''
          if [[ $(${lib.getExe' pkgs.procps "ps"} --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} ]]; then
            shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
            exec ${lib.getExe pkgs.fish} $LOGIN_OPTION
          fi
        '';

        fish = {
          enable = true;
          vendor.functions.enable = true;
          shellAliases = {
            ls = ezaAlias "-al";
            la = ezaAlias "-a";
            ll = ezaAlias "-l";
            lt = ezaAlias "-aT";
            "l." = "eza -a | grep -e '^\\.'";
            ".." = "cd ..";
            "..." = "cd ../..";
            "...." = "cd ../../..";
            grep = "grep --color=auto";
            cat = "bat";
            update-my-pkgs = "nix run ${site.repo.path}#flake-update";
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
          historyLimit = 100000;
          terminal = "tmux-256color";
          extraConfig = "set -g mouse on\nset -as terminal-features ',xterm-256color:sixel'\n";
        };
      };

      services = {
        openssh = {
          enable = true;
          openFirewall = lib.mkDefault false;
          settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = lib.mkDefault "no";
          };
        };
        fail2ban = {
          enable = true;
          maxretry = 5;
        };
      };

      age = {
        identityPaths = [ "/root/.ssh/id_ed25519" ];
        secrets = {
          ollama-api-key = userSecret "ollama-api-key.age";
          github-token = userSecret "GITHUB_TOKEN.age";
          trilium-etapi = lib.mkIf (host.triliumMcpUrl != null) (userSecret "trilium-etapi.age");
          opencode = userSecret "opencode.age";
          llmgateway-api-key-shared = userSecret "llmgateway-api-key.age";
          openrouter-api-key = userSecret "openrouter-api-key.age";
        };
      };

      systemd = {
        services.ollama = lib.mkIf config.services.ollama.enable {
          serviceConfig = {
            LoadCredential = [ "ollama-api-key:${secretPath "ollama-api-key"}" ];
            # Nadpisuje ExecStart modułu ollama z nixpkgs, żeby wstrzyknąć OLLAMA_API_KEY z LoadCredential.
            ExecStart = lib.mkForce (lib.getExe ollamaServe);
          };
        };

        user.services.nix-access-tokens = {
          description = "Render ~/.config/nix/nix.conf z github-token z agenix (0600)";
          wantedBy = [ "default.target" ];
          unitConfig.ConditionUser = user;
          serviceConfig = {
            Type = "oneshot";
            UMask = "0077";
            Restart = "on-failure";
            RestartSec = "5s";
          };
          script = ''
            set -euo pipefail
            conf_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/nix"
            mkdir -p "$conf_dir" && chmod 700 "$conf_dir"
            tmp="$(mktemp "$conf_dir/.nix.conf.XXXXXX")"
            trap 'rm -f "$tmp"' EXIT
            printf 'access-tokens = github.com=%s\n' "$(cat ${lib.escapeShellArg (secretPath "github-token")})" > "$tmp"
            chmod 600 "$tmp" && mv -f "$tmp" "$conf_dir/nix.conf"
          '';
        };
      };

      networking.firewall =
        lib.mkIf (config.services.ollama.enable && config.networking.firewall.enable)
          {
            extraCommands = ipTables (
              cmd: "${cmd} -D ${ollamaRule} 2>/dev/null || true\n${cmd} -A ${ollamaRule}\n"
            );
            extraStopCommands = ipTables (cmd: "${cmd} -D ${ollamaRule} 2>/dev/null || true\n");
          };
    };
}
