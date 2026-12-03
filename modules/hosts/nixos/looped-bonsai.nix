# Looped Ternary Bonsai 2.5 27B (PTQ1_0, adapter pętli v3.1.2: T=3 + LoopCD,
# drafty MTP, okno 131072 tokeny) jako usługa na żądanie: port ai.providers.ninfer
# nasłuchuje zawsze, pierwsze połączenie ładuje model na GPU (ok. 8 s), a po
# 30 minutach bez połączeń serwer kończy pracę i zwalnia VRAM i przypiętą RAM.
# Wagi pobiera osobna usługa z przypiętych rewizji Hugging Face, nie /nix/store.
#
# Dlaczego na żądanie, a nie stale: serwer zajmuje 7,3 z 8 GiB VRAM i ok. 13 GiB
# przypiętej RAM, więc działający bez przerwy blokowałby Stratę (ai.providers.strata),
# gry i usypianie dGPU. Dlaczego wagi poza store: 6,9 GiB w domknięciu systemu
# trafiałoby do cachixa przy każdym `push` i buildzie CI.
#
# Jednostki:
# - looped-bonsai-weights (oneshot, uruchamiany timerem przy starcie i po zmianie
#   pinów): pobiera brakujące pliki do /var/lib/looped-bonsai pod nazwą
#   <sha256>-<plik>, sprawdza sumę przed nadaniem tej nazwy i usuwa pliki spoza
#   listy. Timer zamiast wantedBy: pobranie nie wstrzymuje rozruchu ani
#   `nixos-rebuild switch`.
# - looped-bonsai: ninfer-serve na porcie wewnętrznym; jednostka jest gotowa
#   dopiero, gdy /health odpowiada 200. Pierwszy start kalibruje profil GPU
#   (1-3 min, wynik w /var/cache/looped-bonsai).
# - looped-bonsai-proxy (.socket + systemd-socket-proxyd): port publiczny.
#   FlushPending odrzuca oczekujące połączenie, gdy backend nie wstał (np. VRAM
#   zajęty przez grę) — bez tego gniazdo ponawiałoby start w pętli co sekundę;
#   klient dostaje błąd, a następne połączenie próbuje od nowa.
#
# Flagi serwera to tryb `mtp` z ~/workspace/bonsai/looped-bonsai.sh, dobrany
# pod 8 GiB VRAM (pomiary 2026-12-03 w README-looped.md obok skryptu): na karcie
# mieszczą się 23 040 tokenów KV, reszta okna leży w przypiętej RAM. Dekodowanie:
# 58 tok/s na krótkim prompcie, 41 przy 42k tokenów, 18 przy 113k.
# Ręczne uruchomienie skryptu na tym samym porcie koliduje z gniazdem — do
# pozostałych trybów skryptu podaj `--port`.
#
# Sprawdzenie: `systemctl status looped-bonsai-proxy.socket`, `journalctl -fu
# looped-bonsai-weights` (pierwsze pobranie), `curl http://127.0.0.1:8081/v1/models`
# (ładuje model), `nvidia-smi` i `systemctl status looped-bonsai`; zwolnienie
# GPU od razu: `sudo systemctl stop looped-bonsai-proxy.service`.
_: {
  flake.modules.nixos.nixos-looped-bonsai =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      model = config.ai.models.looped-bonsai-mtp;
      port = 8081;
      backendPort = 18081;
      stateDir = "/var/lib/looped-bonsai";

      # Rewizja repozytorium w adresie: `resolve/main` zmienia się bez ostrzeżenia.
      # Sumy to SHA256SUMS obu repozytoriów (nagłówek x-linked-etag pliku).
      weights = {
        model = {
          url = "https://huggingface.co/WaveCut/Ternary-Bonsai-2.5-27B-PTQ1_0-NInfer-v3/resolve/3b51a02412ebcd15879b821f8611bfbc5c634b66/Ternary-Bonsai-2.5-27B-PTQ1_0-ninfer-v3.ninfer";
          sha256 = "76cc0056489a279d046b0395deaa6840ad4ca1757dfd509c915e84c2d64237ed";
        };
        adapter = {
          url = "https://huggingface.co/WaveCut/Looped-Qwen3.8-27B-Adapter-NInfer-v3/resolve/0368a02b1a3171c0e5e392a3910a210e4677e2d6/Looped-Qwen3.8-27B-v3.1.2-adapter-ninfer-v3.ninfer";
          sha256 = "8a0b891759ada19ae0b186b1e7fceac72c62e9cca91fc01c33cd7ba8c150b81a";
        };
      };
      pathOf = file: "${stateDir}/${file.sha256}-${baseNameOf file.url}";

      fetchWeights = pkgs.writeShellApplication {
        name = "looped-bonsai-fetch-weights";
        runtimeInputs = with pkgs; [
          coreutils
          curl
        ];
        text = builtins.readFile ./_looped-bonsai/fetch-weights.sh;
      };
      fetchCommand = utils.escapeSystemdExecArgs (
        [ (lib.getExe fetchWeights) ]
        ++ lib.concatMap (file: [
          file.sha256
          file.url
        ]) (lib.attrValues weights)
      );

      waitReady = pkgs.writeShellApplication {
        name = "looped-bonsai-wait-ready";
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
      # Wspólne konto dynamiczne: serwer czyta pliki zapisane przez pobieranie.
      weightsAccess = {
        User = "looped-bonsai";
        StateDirectory = "looped-bonsai";
      };
      localhostOnly = {
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    {
      assertions = [
        {
          assertion = config.ai.providers.ninfer.baseUrl == "http://127.0.0.1:${toString port}/v1";
          message = "nixos-looped-bonsai: gniazdo nasłuchuje na 127.0.0.1:${toString port}, a ai.providers.ninfer.baseUrl wskazuje inny adres.";
        }
      ];

      systemd = {
        timers.looped-bonsai-weights = {
          description = "Pobranie wag Looped Ternary Bonsai w tle";
          wantedBy = [ "timers.target" ];
          timerConfig.OnActiveSec = 0;
          # Restart timera po zmianie pinów uruchamia pobranie od razu po
          # przełączeniu konfiguracji, a nie dopiero przy pierwszym zapytaniu.
          restartTriggers = [ fetchCommand ];
        };

        services = {
          looped-bonsai-weights = {
            description = "Wagi Looped Ternary Bonsai 2.5 27B w ${stateDir}";
            serviceConfig =
              hardening
              // weightsAccess
              // {
                Type = "oneshot";
                ExecStart = fetchCommand;
                PrivateDevices = true;
                # Bez sieci przy starcie (laptop): ponawia, zamiast czekać na
                # network-online, które wstrzymywałoby też start z gotowymi plikami.
                Restart = "on-failure";
                RestartSec = "1min";
                TimeoutStartSec = "infinity";
              };
          };

          looped-bonsai = {
            description = "Looped Ternary Bonsai 2.5 27B (ninfer-serve)";
            requires = [ "looped-bonsai-weights.service" ];
            after = [ "looped-bonsai-weights.service" ];
            unitConfig.StopWhenUnneeded = true;
            # Profil GPU z kalibracji: $XDG_CACHE_HOME/ninfer/device-profiles.json.
            environment.XDG_CACHE_HOME = "/var/cache/looped-bonsai";
            serviceConfig =
              hardening
              // weightsAccess
              // localhostOnly
              // {
                Type = "exec";
                ExecStart = utils.escapeSystemdExecArgs [
                  (lib.getExe' pkgs.ninfer "ninfer-serve")
                  (pathOf weights.model)
                  "--host"
                  "127.0.0.1"
                  "--port"
                  (toString backendPort)
                  "--model-id"
                  model.id
                  "--max-context"
                  (toString model.context)
                  "--kv-capacity"
                  (toString model.context)
                  "--max-concurrency"
                  "1"
                  "--kv-dtype"
                  "rk4v4"
                  "--kv-host-mib"
                  "4096"
                  "--embedding-residency"
                  "host"
                  "--device-snapshot-slots"
                  "1"
                  "--gdn-state-fp16"
                  "--prefill-chunk"
                  "512"
                  "--loop-adapter"
                  (pathOf weights.adapter)
                  "--loop-passes"
                  "3"
                  "--spec"
                  "mtp"
                  "--draft-tokens"
                  "3"
                ];
                ExecStartPost = lib.getExe waitReady;
                TimeoutStartSec = "15min";
                CacheDirectory = "looped-bonsai";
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

          looped-bonsai-proxy = {
            description = "Looped Ternary Bonsai: port ${toString port} -> ninfer-serve";
            requires = [ "looped-bonsai.service" ];
            after = [ "looped-bonsai.service" ];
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

        sockets.looped-bonsai-proxy = {
          description = "Looped Ternary Bonsai 2.5 27B (API OpenAI, na żądanie)";
          wantedBy = [ "sockets.target" ];
          listenStreams = [ "127.0.0.1:${toString port}" ];
          socketConfig.FlushPending = true;
        };
      };
    };
}
