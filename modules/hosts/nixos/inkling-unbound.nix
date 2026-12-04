# Inkling 2 Mini Unbound v3.1 (fine-tune nokeepai bez odmów, GGUF Q4_K_M,
# okno 131072 tokeny) jako usługa na żądanie w układzie nixos-looped-bonsai:
# port ai.providers.ninfer-inkling nasłuchuje zawsze, pierwsze połączenie
# ładuje model na GPU (ok. 6 s), a po 30 minutach bez połączeń serwer kończy
# pracę i zwalnia VRAM i przypiętą RAM.
#
# Czym różni się od looped-bonsai:
# - Wagi powstają na hoście. NInfer czyta Inkling 2 tylko z własnej konwersji
#   GGUF, a artefaktu Unbound w tym formacie nikt nie publikuje (ten na
#   Hugging Face jest dla NInfer Neroueda). inkling-unbound-weights pobiera
#   więc GGUF i metadane wydania z przypiętych rewizji, sprawdza sumy
#   i przepisuje bloki GGUF konwerterem silnika, bez ponownej kwantyzacji.
#   Konwerter to Python z torch na CPU: 1,7 GiB w domknięciu systemu, całość
#   z cache.nixos.org. GGUF (17,8 GB) znika po konwersji, zostaje artefakt
#   tej samej wielkości w /var/lib/inkling-unbound.
# - Wagi nie mieszczą się w 8 GiB VRAM, więc eksperci MoE leżą w przypiętej
#   RAM (15,2 GiB), a karta trzyma resztę modelu i cache najczęściej
#   wybieranych ekspertów (1,8 GiB po starcie). KV rośnie z rozmową do 2,5 GiB
#   przy pełnym oknie i zabiera wtedy miejsce temu cache'owi, więc dekodowanie
#   zwalnia z głębokością kontekstu (40 tok/s na krótkim prompcie,
#   2026-12-04). Większego okna silnik nie przyjmuje.
# - Serwer zajmuje 7,2 z 8 GiB VRAM i ok. 19 GiB RAM, czyli nie mieści się
#   obok looped-bonsai. Conflicts= zatrzymuje więc tamten model, gdy przyjdzie
#   zapytanie do tego, i odwrotnie (zależność działa w obie strony); trwająca
#   odpowiedź zatrzymywanego modelu zostaje przerwana. Strata i gry nie są
#   jednostkami systemd: przy zajętym VRAM start kończy się błędem jak tam.
#
# Jednostki jak w looped-bonsai: inkling-unbound-weights (oneshot z timerem
# przy starcie i po zmianie pinów; pierwszy przebieg to ok. 5 min pobierania
# 18 GB i pół minuty konwersji), inkling-unbound (ninfer-serve na porcie
# wewnętrznym, gotowy, gdy /health odpowiada 200; pierwszy start kalibruje
# profil GPU przez ok. 5 min, wynik w /var/cache/inkling-unbound)
# i inkling-unbound-proxy (.socket + systemd-socket-proxyd na porcie
# publicznym, FlushPending z tego samego powodu). Port 8082 zostaje dla
# ręcznie uruchamianego ~/workspace/bonsai/inkling.sh.
#
# Flagi serwera to tryb `unbound` tego skryptu: temperatura 0,6, top_p 1,0
# i limit 4096 tokenów rozumowania z karty modelu (ucina zapętlone myślenie),
# bez draftera (przy ekspertach w RAM nie przyspiesza na tej karcie) i 2 GiB
# cache prefiksów w RAM zamiast domyślnych 8.
#
# Sprawdzenie: `systemctl status inkling-unbound-proxy.socket`, `journalctl -fu
# inkling-unbound-weights` (pobranie i konwersja), `curl
# http://127.0.0.1:8083/v1/models` (ładuje model), `nvidia-smi` i `systemctl
# status inkling-unbound looped-bonsai` (działa najwyżej jeden); zwolnienie
# GPU od razu: `sudo systemctl stop inkling-unbound-proxy.service`.
_: {
  flake.modules.nixos.nixos-inkling-unbound =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      model = config.ai.models.inkling-2-mini-unbound;
      port = 8083;
      backendPort = 18083;
      stateDir = "/var/lib/inkling-unbound";

      # Commit wydania pkgs.ninfer (skrót w nazwie jego archiwum): artefakt
      # pisze konwerter z tej samej rewizji co silnik, który go czyta.
      converterRev = "7c5553000779eec3f0a3f79f3cb7c6a1b9b98453";
      converter = pkgs.fetchFromGitHub {
        owner = "iamwavecut";
        repo = "ninfer-all";
        rev = converterRev;
        # Konwerter importuje tylko te dwa pakiety; reszta tools/ to 35 MB
        # korpusów i narzędzi pomiarowych.
        sparseCheckout = [
          "tools/convert"
          "tools/artifact"
        ];
        hash = "sha256-mJFQGs99BvuE2M0WvO0j36sGkzQdOHmPLu69X4Un+3o=";
      };
      converterPython = pkgs.python3.withPackages (ps: [
        ps.torch
        ps.numpy
        ps.gguf
        ps.safetensors
      ]);

      # Rewizja repozytorium w adresie: `resolve/main` zmienia się bez ostrzeżenia.
      # Sumy plików LFS to ich oid, pozostałych sha256sum pobranego pliku.
      # Pierwszy wpis to GGUF z wagami, reszta to metadane wydania.
      ggufRepo = "https://huggingface.co/nokeepai/Inkling-2-Mini-Unbound-GGUF/resolve/6b0dba38f61bee699689542ec2a9a82750f04341";
      releaseRepo = "https://huggingface.co/nokeepai/Inkling-2-Mini-Unbound/resolve/6966abffd2f447d3cf32d746a465a0fbdcb0de1e";
      sources = [
        {
          url = "${ggufRepo}/Inkling-2-Mini-Unbound-v3.1-Q4_K_M.gguf";
          sha256 = "8234fa1ac69423f6370e4d32684b103b56286bb9ade33cdfd73fea1475ff99df";
        }
        {
          url = "${releaseRepo}/config.json";
          sha256 = "a7a349601f0984c4abf999c480ef775d8567d21f5f84b4e8a3e035b44f288dc2";
        }
        {
          url = "${releaseRepo}/tokenizer.json";
          sha256 = "7f332727f9a3f093dd452a39cc978e6757627e5dad1b0673aa4e75174f236dd6";
        }
        {
          url = "${releaseRepo}/tokenizer_config.json";
          sha256 = "bf09342d285139fd37ce10c70878af1d52cb390e9901e10248654293a80ee636";
        }
        {
          url = "${releaseRepo}/chat_template.jinja";
          sha256 = "53a9035f3255945704b5857657cfb00c1165090c0641c4f782a0cbf268cc16dc";
        }
        {
          url = "${releaseRepo}/generation_config.json";
          sha256 = "a08737c07a65a8fdf69f7cf086576210e5aad4b241437090b26d7b0c4f7905f7";
        }
      ];

      artifactName = "Inkling-2-Mini-Unbound-v3.1-Q4_K_M";
      # Skrót wszystkiego, z czego powstaje artefakt: zmiana pinu albo
      # konwertera daje nową nazwę pliku, czyli nową konwersję.
      artifactKey = builtins.substring 0 16 (
        builtins.hashString "sha256" (
          builtins.toJSON {
            inherit sources;
            converter = converter.outputHash;
          }
        )
      );
      artifact = "${artifactKey}-${artifactName}.ninfer";

      prepareWeights = pkgs.writeShellApplication {
        name = "inkling-unbound-prepare-weights";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          converterPython
        ];
        text = builtins.readFile ./_inkling-unbound/prepare-weights.sh;
      };
      prepareCommand = utils.escapeSystemdExecArgs (
        [
          (lib.getExe prepareWeights)
          artifact
          artifactName
          converter
        ]
        ++ lib.concatMap (source: [
          source.sha256
          source.url
        ]) sources
      );

      waitReady = pkgs.writeShellApplication {
        name = "inkling-unbound-wait-ready";
        runtimeInputs = with pkgs; [
          coreutils
          curl
        ];
        # /health odpowiada 503, dopóki model się ładuje.
        text = ''
          until curl --fail --silent --output /dev/null --max-time 2 \
            ${lib.escapeShellArg "http://127.0.0.1:${toString backendPort}/health"}; do
            kill -0 "$MAINPID" 2>/dev/null || exit 1
            sleep 1
          done
        '';
      };

      hardening = {
        DynamicUser = true;
        CapabilityBoundingSet = "";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        NoNewPrivileges = true;
        PrivateTmp = true;
        PrivateUsers = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        ProtectSystem = "strict";
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [
          "@system-service @resources"
          "~@privileged"
        ];
        UMask = "0077";
      };
      # Wspólne konto dynamiczne: serwer czyta artefakt zapisany przez konwersję.
      weightsAccess = {
        User = "inkling-unbound";
        StateDirectory = "inkling-unbound";
      };
      localhostOnly = {
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    {
      assertions = [
        {
          assertion = config.ai.providers.ninfer-inkling.baseUrl == "http://127.0.0.1:${toString port}/v1";
          message = "nixos-inkling-unbound: gniazdo nasłuchuje na 127.0.0.1:${toString port}, a ai.providers.ninfer-inkling.baseUrl wskazuje inny adres.";
        }
        {
          assertion = lib.hasInfix (builtins.substring 0 12 converterRev) pkgs.ninfer.src.url;
          message = "nixos-inkling-unbound: konwerter (converterRev) jest z innej rewizji niż pkgs.ninfer ${pkgs.ninfer.version}; ustaw converterRev na commit tego wydania i odśwież hash źródeł.";
        }
      ];

      systemd = {
        timers.inkling-unbound-weights = {
          description = "Przygotowanie wag Inkling 2 Mini Unbound w tle";
          wantedBy = [ "timers.target" ];
          timerConfig.OnActiveSec = 0;
          # Restart timera po zmianie pinów uruchamia pobranie od razu po
          # przełączeniu konfiguracji, a nie dopiero przy pierwszym zapytaniu.
          restartTriggers = [ prepareCommand ];
        };

        services = {
          inkling-unbound-weights = {
            description = "Wagi Inkling 2 Mini Unbound v3.1 w ${stateDir}";
            serviceConfig =
              hardening
              // weightsAccess
              // {
                Type = "oneshot";
                ExecStart = prepareCommand;
                PrivateDevices = true;
                # Bez sieci przy starcie (laptop): ponawia, zamiast czekać na
                # network-online, które wstrzymywałoby też start z gotowym artefaktem.
                Restart = "on-failure";
                RestartSec = "1min";
                TimeoutStartSec = "infinity";
              };
          };

          inkling-unbound = {
            description = "Inkling 2 Mini Unbound v3.1 (ninfer-serve)";
            requires = [ "inkling-unbound-weights.service" ];
            # Kolejność względem looped-bonsai: systemd kończy zatrzymywanie
            # jednego modelu, zanim zacznie ładować drugi w zwolniony VRAM.
            after = [
              "inkling-unbound-weights.service"
              "looped-bonsai.service"
            ];
            conflicts = [ "looped-bonsai.service" ];
            unitConfig.StopWhenUnneeded = true;
            # Profil GPU z kalibracji: $XDG_CACHE_HOME/ninfer/device-profiles.json.
            environment.XDG_CACHE_HOME = "/var/cache/inkling-unbound";
            serviceConfig =
              hardening
              // weightsAccess
              // localhostOnly
              // {
                Type = "exec";
                ExecStart = utils.escapeSystemdExecArgs [
                  (lib.getExe' pkgs.ninfer "ninfer-serve")
                  "${stateDir}/${artifact}"
                  "--host"
                  "127.0.0.1"
                  "--port"
                  (toString backendPort)
                  "--model-id"
                  model.id
                  "--max-context"
                  (toString model.context)
                  "--max-concurrency"
                  "1"
                  "--expert-residency"
                  "host"
                  "--spec"
                  "none"
                  "--host-cache-mib"
                  "2048"
                  "--temperature"
                  "0.6"
                  "--top-p"
                  "1.0"
                  "--default-thinking-budget"
                  "4096"
                ];
                ExecStartPost = lib.getExe waitReady;
                TimeoutStartSec = "15min";
                CacheDirectory = "inkling-unbound";
                # Urządzenia CUDA jak w services.ollama; nazwy klas z /proc/devices.
                PrivateDevices = false;
                DevicePolicy = "closed";
                DeviceAllow = [
                  "char-nvidia"
                  "char-nvidiactl"
                  "char-nvidia-caps"
                  "char-nvidia-uvm"
                ];
              };
          };

          inkling-unbound-proxy = {
            description = "Inkling 2 Mini Unbound: port ${toString port} -> ninfer-serve";
            requires = [ "inkling-unbound.service" ];
            after = [ "inkling-unbound.service" ];
            serviceConfig =
              hardening
              // localhostOnly
              // {
                ExecStart = utils.escapeSystemdExecArgs [
                  "${config.systemd.package}/lib/systemd/systemd-socket-proxyd"
                  "--exit-idle-time=30min"
                  "127.0.0.1:${toString backendPort}"
                ];
                PrivateDevices = true;
              };
          };
        };

        sockets.inkling-unbound-proxy = {
          description = "Inkling 2 Mini Unbound v3.1 (API OpenAI, na żądanie)";
          wantedBy = [ "sockets.target" ];
          listenStreams = [ "127.0.0.1:${toString port}" ];
          socketConfig.FlushPending = true;
        };
      };
    };
}
