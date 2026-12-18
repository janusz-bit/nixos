# Wspólna podstawa każdego hosta (implementacja — opcje w modules/impl/options.nix):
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

      # Sekrety wstrzykiwane per proces zamiast globalnych exportów.
      primeAgentFish = pkgs.writeTextDir "share/fish/vendor_functions.d/prime-agent.fish" (
        ''
          function prime-agent --description 'prime-agent z kluczami z agenix'
          set -l __sec ${lib.escapeShellArg config.age.secrets.ollama-api-key.path}
          test -r "$__sec"; or begin; echo "prime-agent: brak dostępu do $__sec" >&2; return 1; end
          set -lx OLLAMA_API_KEY (command cat "$__sec")
          set -l __sec ${lib.escapeShellArg config.age.secrets.openrouter-api-key.path}
          test -r "$__sec"; or begin; echo "prime-agent: brak dostępu do $__sec" >&2; return 1; end
          set -lx OPENROUTER_API_KEY (command cat "$__sec")
        ''
        + lib.optionalString (config.age.secrets ? trilium-etapi) ''
          set -l __sec ${lib.escapeShellArg config.age.secrets.trilium-etapi.path}
          test -r "$__sec"; or begin; echo "prime-agent: brak dostępu do $__sec" >&2; return 1; end
          set -lx TRILIUM_ETAPI_TOKEN (command cat "$__sec")
        ''
        + ''
          command prime-agent $argv
          end
        ''
      );

      piFish = pkgs.writeTextDir "share/fish/vendor_functions.d/pi.fish" ''
        function pi --description 'pi z kluczami z agenix'
        set -l __sec ${lib.escapeShellArg config.age.secrets.ollama-api-key.path}
        test -r "$__sec"; or begin; echo "pi: brak dostępu do $__sec" >&2; return 1; end
        set -lx OLLAMA_API_KEY (command cat "$__sec")
        set -l __sec ${lib.escapeShellArg config.age.secrets.openrouter-api-key.path}
        test -r "$__sec"; or begin; echo "pi: brak dostępu do $__sec" >&2; return 1; end
        set -lx OPENROUTER_API_KEY (command cat "$__sec")
        command pi $argv
        end
      '';

      oppiFish = pkgs.writeTextDir "share/fish/vendor_functions.d/oppi.fish" ''
        function oppi --description 'oppi z kluczami z agenix'
        set -l __sec ${lib.escapeShellArg config.age.secrets.ollama-api-key.path}
        test -r "$__sec"; or begin; echo "oppi: brak dostępu do $__sec" >&2; return 1; end
        set -lx OLLAMA_API_KEY (command cat "$__sec")
        set -l __sec ${lib.escapeShellArg config.age.secrets.openrouter-api-key.path}
        test -r "$__sec"; or begin; echo "oppi: brak dostępu do $__sec" >&2; return 1; end
        set -lx OPENROUTER_API_KEY (command cat "$__sec")
        command oppi $argv
        end
      '';

      opencode2Fish = pkgs.writeTextDir "share/fish/vendor_functions.d/opencode2.fish" ''
        function opencode2 --description 'opencode2 z kluczami z agenix'
        set -l __sec ${lib.escapeShellArg config.age.secrets.llmgateway-api-key-shared.path}
        test -r "$__sec"; or begin; echo "opencode2: brak dostępu do $__sec" >&2; return 1; end
        set -lx LLMGATEWAY_API_KEY (command cat "$__sec" | string split -m1 -f2 '=')
        set -l __sec ${lib.escapeShellArg config.age.secrets.ollama-api-key.path}
        test -r "$__sec"; or begin; echo "opencode2: brak dostępu do $__sec" >&2; return 1; end
        set -lx OLLAMA_API_KEY (command cat "$__sec")
        set -l __sec ${lib.escapeShellArg config.age.secrets.opencode.path}
        test -r "$__sec"; or begin; echo "opencode2: brak dostępu do $__sec" >&2; return 1; end
        set -lx OPENCODE_GO_API_KEY (command cat "$__sec")
        command opencode2 $argv
        end
      '';

      ollamaServe = pkgs.writeShellApplication {
        name = "ollama-serve";
        text = ''
          OLLAMA_API_KEY="$(<"$CREDENTIALS_DIRECTORY/ollama-api-key")"
          export OLLAMA_API_KEY
          exec ${lib.getExe config.services.ollama.package} serve
        '';
      };
      ollamaRule = "OUTPUT -o lo -p tcp --dport ${toString config.services.ollama.port} -m owner ! --uid-owner root -m owner ! --uid-owner ${lib.escapeShellArg user} -j REJECT";

      t3Policy = (pkgs.formats.json { }).generate "t3code-policy.json" {
        schemaVersion = 1;
        organization = "github:${site.owner}/${site.repo.name}";
        limits.telemetry = false;
      };
    in
    {
      imports = [ inputs.agenix.nixosModules.default ];

      assertions = lib.optional (config.services.ollama.enable && config.networking.firewall.enable) {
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
          update = "nixos-rebuild switch --flake ${site.repo.flake}#${host.flakeTarget} --refresh --sudo";
          update-boot = "nixos-rebuild boot --flake ${site.repo.flake}#${host.flakeTarget} --refresh --sudo";
          update-reboot = "sudo sh -c 'nixos-rebuild boot --flake ${site.repo.flake}#${host.flakeTarget} --refresh && systemctl reboot'";
          update-local = "nixos-rebuild switch --flake ${site.repo.path}#${host.flakeTarget} --sudo";
          update-local-boot = "nixos-rebuild boot --flake ${site.repo.path}#${host.flakeTarget} --sudo";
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
          ++ [
            inputs.agenix.packages.${system}.default
            primeAgentFish
            piFish
            oppiFish
            opencode2Fish
          ];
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
          ollama-api-key = {
            file = site.secretsDir + "/ollama-api-key.age";
            owner = user;
            mode = lib.mkDefault "0400";
          };
          github-token = {
            file = site.secretsDir + "/GITHUB_TOKEN.age";
            owner = user;
            mode = lib.mkDefault "0400";
          };
          trilium-etapi = lib.mkIf (host.triliumMcpUrl != null) {
            file = site.secretsDir + "/trilium-etapi.age";
            owner = user;
            mode = lib.mkDefault "0400";
          };
          opencode = {
            file = site.secretsDir + "/opencode.age";
            owner = user;
            mode = lib.mkDefault "0400";
          };
          llmgateway-api-key-shared = {
            file = site.secretsDir + "/llmgateway-api-key.age";
            owner = user;
            mode = lib.mkDefault "0400";
          };
          openrouter-api-key = {
            file = site.secretsDir + "/openrouter-api-key.age";
            owner = user;
            mode = lib.mkDefault "0400";
          };
        };
      };

      systemd = {
        services.ollama = lib.mkIf config.services.ollama.enable {
          serviceConfig = {
            LoadCredential = [ "ollama-api-key:${config.age.secrets.ollama-api-key.path}" ];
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
            printf 'access-tokens = github.com=%s\n' "$(cat ${lib.escapeShellArg config.age.secrets.github-token.path})" > "$tmp"
            chmod 600 "$tmp" && mv -f "$tmp" "$conf_dir/nix.conf"
          '';
        };
      };

      networking.firewall =
        lib.mkIf (config.services.ollama.enable && config.networking.firewall.enable)
          {
            extraCommands = ''
              iptables -D ${ollamaRule} 2>/dev/null || true
              iptables -A ${ollamaRule}
              ip6tables -D ${ollamaRule} 2>/dev/null || true
              ip6tables -A ${ollamaRule}
            '';
            extraStopCommands = ''
              iptables -D ${ollamaRule} 2>/dev/null || true
              ip6tables -D ${ollamaRule} 2>/dev/null || true
            '';
          };
    };
}
