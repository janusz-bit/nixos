# Agenix — sekrety użytkownika (base-secrets) BEZ globalnych exportów,
# wstrzykiwane per proces. Opcjonalny: importują go nixos i raspberry-pi-4;
# WSL nie jest odbiorcą agenix.
#
# Export w environment.shellInit trafiłby przez import-environment do całej
# sesji KDE, czyli do każdej aplikacji i każdego agenta AI. Dlatego klucz
# dostaje tylko zawijany proces: funkcje fish z vendor_functions.d robią
# `set -lx` + `command …`, a token nix renderuje do ~/.config/nix/nix.conf
# (0600) jednostka --user nix-access-tokens. W store są tylko ścieżki plików.
#
# Granica: to chroni przed PRZYPADKOWYM wyciekiem przez env (logi, procesy
# potomne). Pliki należą do customBot.defaultUser (0400), więc proces tego
# użytkownika nadal może je przeczytać wprost.
{ inputs, self, ... }:
{
  flake.modules.nixos.base-agenix =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      user = config.customBot.defaultUser;
      secretPath =
        name:
        (config.age.secrets.${name}
          or (throw "base-agenix: brak sekreta 'age.secrets.${name}' — zdefiniuj go w modules/hosts/base/secrets.nix")
        ).path;

      # envFromSecret ZMIENNA SEKRET: ZMIENNA z pliku age.secrets.SEKRET (nazwy
      # sekretów z base-secrets).
      envFromSecret = var: secret: { inherit var secret; };

      # name: nazwa funkcji fish i zawijanego polecenia.
      fishWrappers = [
        {
          name = "prime-agent";
          description = "prime-agent z kluczami API z agenix";
          # Tych nazw zmiennych używają models.json i settings.json (base-prime-agent).
          vars = [
            (envFromSecret "OLLAMA_API_KEY" "ollama-api-key")
            (envFromSecret "OPENROUTER_API_KEY" "openrouter-api-key")
          ]
          # Token jest tylko na hoście z Trilium (base/secrets.nix).
          ++ lib.optional (config.age.secrets ? trilium-etapi) (
            envFromSecret "TRILIUM_ETAPI_TOKEN" "trilium-etapi"
          );
        }
        {
          name = "pi";
          description = "pi z kluczami API z agenix";
          # Zmienne z apiKeyEnv providerów w models.json (ai-harness).
          vars = [
            (envFromSecret "OLLAMA_API_KEY" "ollama-api-key")
            (envFromSecret "OPENROUTER_API_KEY" "openrouter-api-key")
          ];
        }
        {
          name = "opencode2";
          description = "opencode2 z kluczami API z agenix";
          vars = [
            (envFromSecret "OLLAMA_API_KEY" "ollama-api-key")
            (envFromSecret "OPENCODE_GO_API_KEY" "opencode")
            # Plik env ("KLUCZ=wartość"): wartość to wszystko za pierwszym '='.
            (
              envFromSecret "LLMGATEWAY_API_KEY" "llmgateway-api-key-shared"
              // {
                valueFilter = "string split -m1 -f2 '='";
              }
            )
          ];
        }
      ];

      # `command cat` omija alias cat → bat z base-shell.
      loadVar =
        name:
        {
          var,
          secret,
          valueFilter ? null,
        }:
        let
          read = "command cat \"$__sec\"" + lib.optionalString (valueFilter != null) " | ${valueFilter}";
        in
        ''
          set -l __sec ${lib.escapeShellArg (secretPath secret)}
          if not test -r "$__sec"
            echo "${name}: nie mogę odczytać sekreta: $__sec" >&2
            return 1
          end
          set -lx ${var} (${read})
        '';

      mkSecretWrapper =
        {
          name,
          description,
          vars,
        }:
        ''
          # Wygenerowane automatycznie (modules/hosts/base/agenix.nix) — NIE edytuj.
          function ${name} --description ${lib.escapeShellArg description}
          ${lib.concatMapStrings (loadVar name) vars}
          command ${name} $argv
          end
        '';

      # Modele `:cloud` przez lokalnego demona Ollama bez klucza dają 401.
      # ollama-api-key.age to surowa wartość (bez KEY=), której EnvironmentFile
      # nie czyta — stąd LoadCredential i wrapper.
      ollamaServe = pkgs.writeShellApplication {
        name = "ollama-serve";
        text = ''
          OLLAMA_API_KEY="$(<"$CREDENTIALS_DIRECTORY/ollama-api-key")"
          export OLLAMA_API_KEY
          exec ${lib.getExe config.services.ollama.package} serve
        '';
      };

      # Demon Ollama trzyma w pamięci OLLAMA_API_KEY: bez reguły owner inne
      # konta lokalne (np. t3code na RPi, które z założenia nie ma sekretów)
      # mogłyby wywoływać modele `:cloud` na localhost:11434.
      ollamaOwnerRule = "OUTPUT -o lo -p tcp --dport ${toString config.services.ollama.port} -m owner ! --uid-owner root -m owner ! --uid-owner ${lib.escapeShellArg user} -j REJECT";
      ipTablesCmds = [
        "iptables"
        "ip6tables"
      ];
    in
    {
      imports = [ self.modules.nixos.base-secrets ];

      assertions = lib.optional (config.services.ollama.enable && config.networking.firewall.enable) {
        assertion = !config.networking.nftables.enable;
        message = "base-agenix ogranicza dostęp lokalny do Ollama regułami iptables (OUTPUT owner): wymaga wyłączonego networking.nftables.enable.";
      };

      programs.fish = {
        # Bez tego fish nie szuka funkcji w <profil>/share/fish/vendor_functions.d.
        # Funkcja o tej samej nazwie w ~/.config/fish/functions wygrywa z wrapperem.
        vendor.functions.enable = true;
      };
      environment.systemPackages = [
        inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
      ]
      ++ map (
        w: pkgs.writeTextDir "share/fish/vendor_functions.d/${w.name}.fish" (mkSecretWrapper w)
      ) fishWrappers;

      systemd = {
        services.ollama = lib.mkIf config.services.ollama.enable {
          serviceConfig = {
            LoadCredential = [ "ollama-api-key:${secretPath "ollama-api-key"}" ];
            # mkForce: zastępuje ExecStart modułu nixpkgs (`ollama serve`) tym
            # samym poleceniem w opakowaniu ustawiającym klucz z LoadCredential.
            ExecStart = lib.mkForce (lib.getExe ollamaServe);
          };
        };

        user.services.nix-access-tokens = {
          description = "Render ~/.config/nix/nix.conf z access-tokensem z agenix (0600)";
          wantedBy = [ "default.target" ];
          # Tylko główny użytkownik: inaczej user@0.service przy `ssh root@RPi`
          # też uruchamia usługę i zapisuje /root/.config/nix/nix.conf.
          unitConfig.ConditionUser = user;
          # Retry zamiast porażki przy pierwszym logowaniu po instalacji.
          serviceConfig = {
            Type = "oneshot";
            UMask = "0077";
            Restart = "on-failure";
            RestartSec = "5s";
          };
          script = ''
            set -euo pipefail
            conf_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/nix"
            mkdir -p "$conf_dir"
            chmod 700 "$conf_dir"
            # render atomowo (tmp + chmod + mv), żeby nix nigdy nie przeczytał
            # połówki pliku i żeby token nie lądował w pliku z luźnym trybem
            tmp="$(mktemp "$conf_dir/.nix.conf.XXXXXX")"
            trap 'rm -f "$tmp"' EXIT
            printf 'access-tokens = github.com=%s\n' "$(cat ${lib.escapeShellArg (secretPath "github-token")})" > "$tmp"
            chmod 600 "$tmp"
            mv -f "$tmp" "$conf_dir/nix.conf"
          '';
        };
      };

      networking.firewall =
        lib.mkIf (config.services.ollama.enable && config.networking.firewall.enable)
          {
            extraCommands = lib.concatMapStrings (cmd: ''
              ${cmd} -D ${ollamaOwnerRule} 2>/dev/null || true
              ${cmd} -A ${ollamaOwnerRule}
            '') ipTablesCmds;
            extraStopCommands = lib.concatMapStrings (cmd: ''
              ${cmd} -D ${ollamaOwnerRule} 2>/dev/null || true
            '') ipTablesCmds;
          };

      # Demon z OLLAMA_API_KEY wykonuje połączenia wychodzące do ollama.com.
      customBot.lockdownServices = lib.optional config.services.ollama.enable "ollama";
    };
}
