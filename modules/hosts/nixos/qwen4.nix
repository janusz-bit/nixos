# Qwen4-35B-A3B (MoE Alibaby z 2026-12-03: 35 mld parametrów, 3 mld aktywnych,
# tablica n-gramów i blok MTP, okno 131072 tokeny) w dwóch wariantach jako
# usługi NInfer na żądanie w układzie nixos-looped-bonsai: base (Qwen/Qwen4-35B-A3B,
# UD-IQ4_XS) na porcie ai.providers.ninfer-qwen4 i uncensored
# (OpenUncensored/Qwen4-35B-A3B-Uncensored, Q4_K_M, kierunek odmowy usunięty
# z 78 tensorów warstw 8-33) na ai.providers.ninfer-qwen4-uncensored. Port
# nasłuchuje zawsze, pierwsze połączenie ładuje model (ok. 30 s), a po
# 30 minutach bez połączeń serwer kończy pracę i zwalnia VRAM i przypiętą RAM.
#
# Wagi poza /nix/store, jak w looped-bonsai:
# - qwen4-weights pobiera do /var/lib/qwen4 gotowy artefakt base WaveCut
#   (21,6 GB) i tablicę n-gramów IQ4_NL (11,5 GB), wspólną dla obu wariantów:
#   uncensored nie zmienia tablicy, bloku MTP, wieży wizyjnej ani routera.
#   Serwer czyta z niej 16 wierszy na token prosto z dysku.
# - qwen4-uncensored-weights konwertuje na hoście, jak inkling-unbound, bo
#   artefaktu uncensored w formacie NInfer nikt nie publikuje: pobiera GGUF
#   Q4_K_M, blok MTP, wieżę wizyjną (mmproj) i metadane wydania, a do tego
#   shard 2 GGUF Unsloth z tablicą n-gramów w IQ4_NL (tablica w GGUF
#   uncensored jest w Q5_0, którego konwerter nie czyta; WaveCut zbudował
#   swoją tablicę z tego sharda bajt w bajt). Konwerter czyta shard tylko po
#   skrót tablicy, który zapisuje w artefakcie, i sprawdza go z tablicą
#   WaveCut (--ngram-sha256), więc serwer wariantu uncensored czyta tablicę
#   z qwen4-weights. Bloki wag przechodzą bez ponownej kwantyzacji. Pierwszy
#   przebieg pobiera ok. 47 GB; po konwersji zostaje 23,2 GB w
#   /var/lib/qwen4-uncensored, źródła znikają.
#
# Wagi nie mieszczą się w 8 GiB VRAM, więc eksperci MoE leżą w przypiętej RAM
# (base 16,8 GiB, uncensored 18,7 GiB), a karta trzyma resztę modelu
# i cache najczęściej wybieranych ekspertów; brakujących dociąga przez
# magistralę albo liczy CPU. Przy ekspertach w RAM silnik sam generuje drafty
# blokiem MTP przez głowicę propozycji artefaktu. Serwer zajmuje 7,2 z 8 GiB VRAM
# i 19-21 GiB RAM (uncensored ok. 2 GiB więcej). KV int8 (perplexity jak bf16
# w pomiarach autora silnika, połowa pamięci): na karcie ostatnie 32768
# pozycji, reszta okna w przypiętej RAM. Cache prefiksów w RAM 2 GiB zamiast
# domyślnych 8, które razem z ekspertami zostawiłyby hostowi za mało pamięci.
# Flagi to `./qwen4.sh base|uncensored` z ~/workspace/bonsai, który słucha
# na 8084 (własny runtime i kopia wag).
#
# Naraz mieści się jeden serwer NInfer: Conflicts= zatrzymuje pozostałe
# (drugi wariant, looped-bonsai, inkling-unbound), gdy przyjdzie zapytanie do
# tego, i odwrotnie (zależność działa w obie strony), przerywając ich
# trwającą odpowiedź.
#
# Sprawdzenie: `systemctl status qwen4-proxy.socket qwen4-uncensored-proxy.socket`,
# `journalctl -fu qwen4-weights -u qwen4-uncensored-weights` (pobranie
# i konwersja), `curl http://127.0.0.1:8085/v1/models` (ładuje base),
# `nvidia-smi`; zwolnienie GPU od razu: `sudo systemctl stop qwen4-proxy.service
# qwen4-uncensored-proxy.service`.
_: {
  flake.modules.nixos.nixos-qwen4 =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      hf = "https://huggingface.co";

      # Rewizja repozytorium w adresie: `resolve/main` zmienia się bez ostrzeżenia.
      # Sumy plików LFS to ich oid, pozostałych sha256sum pobranego pliku.
      weights = {
        base = {
          url = "${hf}/WaveCut/Qwen4-35B-A3B-UD-IQ4_XS-NInfer-v3/resolve/6711ad66669d2fcde85dd93851dbff2268c1ac8a/Qwen4-35B-A3B-UD-IQ4_XS-ninfer-v3.ninfer";
          sha256 = "459e95f6b2699530268a5c631b23ed636c5d1dfffd725198303f581694ac9edd";
        };
        ngramTable = {
          url = "${hf}/WaveCut/Qwen4-35B-A3B-ngram-table-NInfer-v3/resolve/4ea4fc26872a7bf223138692e79fd7dc73c3d740/Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer";
          sha256 = "3e80ff27db61a06ada8e8357b68be81318159396b86e38254c9fa235d56c7c24";
        };
      };
      weightsDir = "/var/lib/qwen4";
      pathOf = file: "${weightsDir}/${file.sha256}-${baseNameOf file.url}";

      fetchWeights = pkgs.writeShellApplication {
        name = "qwen4-fetch-weights";
        runtimeInputs = with pkgs; [
          coreutils
          curl
        ];
        text = builtins.readFile ./_ninfer-weights/fetch.sh;
      };
      fetchCommand = utils.escapeSystemdExecArgs (
        [ (lib.getExe fetchWeights) ]
        ++ lib.concatMap (file: [
          file.sha256
          file.url
        ]) (lib.attrValues weights)
      );

      uncensoredDir = "/var/lib/qwen4-uncensored";
      uncensoredName = "Qwen4-35B-A3B-Uncensored-Q4_K_M";
      ggufRepo = "${hf}/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF/resolve/81a0b3d826fcfb27cdc3a04ee91df94218a451d7";
      # Konfiguracja, tokenizer i szablon czatu wydania (bez wag; identyczne
      # z Qwen/Qwen4-35B-A3B), które konwerter czyta z katalogu modelu.
      releaseRepo = "${hf}/OpenUncensored/Qwen4-35B-A3B-Uncensored/resolve/0b86787a3396095bc19ab2746ac58040ee53cc01";
      uncensoredSources = {
        gguf = {
          url = "${ggufRepo}/${uncensoredName}.gguf";
          sha256 = "15de1f950864ffa55ab2dcfe1da06addb69cff87e83538afed2165024d329e05";
        };
        mtp = {
          url = "${ggufRepo}/mtp-${uncensoredName}.gguf";
          sha256 = "81a51bab19ea053589b42350408b6b0d8248fb49ee410c2f8d028791db90a780";
        };
        vision = {
          url = "${ggufRepo}/mmproj-Qwen4-35B-A3B-Uncensored-BF16.gguf";
          sha256 = "b655d0bee61dd8c7832840d775fc184bf264d606412f1bf19967b5fd2416fead";
        };
        ngram = {
          url = "${hf}/unsloth/Qwen4-35B-A3B-GGUF/resolve/85a51187d937d87d799be9a10fa30732ee31432c/UD-Q4_K_M/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf";
          sha256 = "419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4";
        };
      };
      releaseFiles = [
        {
          file = "config.json";
          sha256 = "14f1a7430d1af641c545ad54bff3c0541994dc5a8061cd58245ff6f484a0b1ba";
        }
        {
          file = "generation_config.json";
          sha256 = "fd7aeda4b1c5c23c80381ab32a06bde66a1da9a0266a3ae75eff7395c83a09fc";
        }
        {
          file = "preprocessor_config.json";
          sha256 = "87f21cf5bc2c54d3932ae6f9c1a7a7bae4fa08f622a78b92242ff291f1aaad3b";
        }
        {
          file = "video_preprocessor_config.json";
          sha256 = "c84e9c5e79d3d05b7cdd19362a03d9b41cc1cc1af4c41b7ddabe399c1628a85a";
        }
        {
          file = "processor_config.json";
          sha256 = "7d9a7834fe6f1b1510142f99002d51cef1654761976925642f08997b4dc276af";
        }
        {
          file = "tokenizer_config.json";
          sha256 = "905ca410d792e6ac350c8b3047f49ea51ab5e9a2e83f054226a68cf458112d15";
        }
        {
          file = "tokenizer-compat/tokenizer.json";
          sha256 = "acfb8b5f1aefe5b6705cb33f4bd82e0525efcd6c26658f26a15397696983262e";
        }
        {
          file = "tokenizer-compat/tokenizer_config.json";
          sha256 = "316eca8075beddb07a7b31357de252d0a208b9e550d44ec723459e46c8dafda9";
        }
        {
          file = "tokenizer-compat/chat_template.jinja";
          sha256 = "33d8fe1cbc49b3320af4afe54b00b9cb14dbf26745e2284fa601bbf46eb958e0";
        }
      ];
      downloads =
        lib.mapAttrsToList (_: source: source // { path = baseNameOf source.url; }) uncensoredSources
        ++ map (release: {
          url = "${releaseRepo}/${release.file}";
          inherit (release) sha256;
          path = "hf/${release.file}";
        }) releaseFiles;
      # Tekst, wieża wizyjna, blok MTP i głowica propozycji, jak w artefaktach
      # WaveCut; tablica zostaje osobnym plikiem (bez komponentu ngram).
      # Skrót tablicy to skrót jej wierszy zapisany w artefakcie base, nie
      # suma pliku.
      convertArgs = [
        "--model"
        "hf"
        "--recipe"
        "qwen3_8_flash_next_gguf"
        "--components"
        "text,vision,mtp"
        "--ngram-sha256"
        "cd720cc0146767267d846b745fe9f2b70387e768f77801dea57b92cdcf4c53da"
        "--proposal"
        "--name"
        uncensoredName
        "--device"
        "cpu"
        "--rows-per-chunk"
        "65536"
      ]
      ++ lib.concatLists (
        lib.mapAttrsToList (component: source: [
          "--source"
          "${component}=${baseNameOf source.url}"
        ]) uncensoredSources
      );
      # Skrót wszystkiego, z czego powstaje artefakt: zmiana pinu, flag albo
      # wydania silnika (a z nim konwertera) daje nową nazwę pliku, czyli
      # nową konwersję.
      uncensoredKey = builtins.substring 0 16 (
        builtins.hashString "sha256" (
          builtins.toJSON {
            inherit downloads convertArgs;
            converter = pkgs.ninfer.rev;
          }
        )
      );
      uncensoredArtifact = "${uncensoredKey}-${uncensoredName}.ninfer";

      convertWeights = pkgs.writeShellApplication {
        name = "qwen4-uncensored-convert-weights";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.curl
          pkgs.ninfer.converter
        ];
        text = builtins.readFile ./_ninfer-weights/convert.sh;
      };
      convertCommand = utils.escapeSystemdExecArgs (
        [
          (lib.getExe convertWeights)
          uncensoredArtifact
          (toString (builtins.length downloads))
        ]
        ++ lib.concatMap (file: [
          file.sha256
          file.url
          file.path
        ]) downloads
        ++ convertArgs
      );

      servers = {
        qwen4 = {
          model = config.ai.models.qwen4-35b-a3b;
          provider = config.ai.providers.ninfer-qwen4;
          port = 8085;
          artifact = pathOf weights.base;
          weightsUnits = [ "qwen4-weights.service" ];
          stateDirectories = [ "qwen4" ];
        };
        qwen4-uncensored = {
          model = config.ai.models.qwen4-35b-a3b-uncensored;
          provider = config.ai.providers.ninfer-qwen4-uncensored;
          port = 8086;
          artifact = "${uncensoredDir}/${uncensoredArtifact}";
          weightsUnits = [
            "qwen4-weights.service"
            "qwen4-uncensored-weights.service"
          ];
          stateDirectories = [
            "qwen4"
            "qwen4-uncensored"
          ];
        };
      };
      # Serwery NInfer na tym samym GPU, z których działa najwyżej jeden.
      ninferServers = [
        "looped-bonsai.service"
        "inkling-unbound.service"
      ]
      ++ map (name: "${name}.service") (lib.attrNames servers);
      backendPort = server: server.port + 10000;

      waitReady =
        name: server:
        pkgs.writeShellApplication {
          name = "${name}-wait-ready";
          runtimeInputs = with pkgs; [
            coreutils
            curl
          ];
          # /health odpowiada 503, dopóki model się ładuje.
          text = ''
            until curl --fail --silent --output /dev/null --max-time 2 \
              ${lib.escapeShellArg "http://127.0.0.1:${toString (backendPort server)}/health"}; do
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
      # Wspólne konto dynamiczne: serwery czytają pliki zapisane przez
      # pobieranie i konwersję, uncensored także tablicę z qwen4-weights.
      weightsUser.User = "qwen4";
      weightsService = description: command: stateDirectory: {
        inherit description;
        serviceConfig =
          hardening
          // weightsUser
          // {
            Type = "oneshot";
            ExecStart = command;
            StateDirectory = stateDirectory;
            PrivateDevices = true;
            # Bez sieci przy starcie (laptop): ponawia, zamiast czekać na
            # network-online, które wstrzymywałoby też start z gotowymi wagami.
            Restart = "on-failure";
            RestartSec = "1min";
            TimeoutStartSec = "infinity";
          };
      };
      weightsTimer = description: command: {
        inherit description;
        wantedBy = [ "timers.target" ];
        timerConfig.OnActiveSec = 0;
        # Restart timera po zmianie pinów uruchamia pobranie od razu po
        # przełączeniu konfiguracji, a nie dopiero przy pierwszym zapytaniu.
        restartTriggers = [ command ];
      };
      localhostOnly = {
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    {
      assertions = lib.mapAttrsToList (name: server: {
        assertion = server.provider.baseUrl == "http://127.0.0.1:${toString server.port}/v1";
        message = "nixos-qwen4: gniazdo ${name} nasłuchuje na 127.0.0.1:${toString server.port}, a ai.providers.${server.model.provider}.baseUrl wskazuje inny adres.";
      }) servers;

      systemd = {
        timers = {
          qwen4-weights = weightsTimer "Pobranie wag Qwen4-35B-A3B w tle" fetchCommand;
          qwen4-uncensored-weights = weightsTimer "Przygotowanie wag Qwen4-35B-A3B Uncensored w tle" convertCommand;
        };

        services = lib.mkMerge (
          [
            {
              qwen4-weights =
                weightsService "Wagi Qwen4-35B-A3B i tablica n-gramów w ${weightsDir}" fetchCommand
                  "qwen4";
              qwen4-uncensored-weights =
                weightsService "Wagi Qwen4-35B-A3B Uncensored w ${uncensoredDir}" convertCommand
                  "qwen4-uncensored";
            }
          ]
          ++ lib.mapAttrsToList (name: server: {
            ${name} = {
              description = "${server.model.name} (ninfer-serve)";
              requires = server.weightsUnits;
              # Kolejność względem pozostałych serwerów: systemd kończy
              # zatrzymywanie jednego modelu, zanim zacznie ładować drugi
              # w zwolniony VRAM.
              after = server.weightsUnits ++ lib.remove "${name}.service" ninferServers;
              conflicts = lib.remove "${name}.service" ninferServers;
              unitConfig.StopWhenUnneeded = true;
              # Profil GPU z kalibracji: $XDG_CACHE_HOME/ninfer/device-profiles.json.
              environment.XDG_CACHE_HOME = "/var/cache/qwen4";
              serviceConfig =
                hardening
                // weightsUser
                // localhostOnly
                // {
                  Type = "exec";
                  ExecStart = utils.escapeSystemdExecArgs [
                    (lib.getExe' pkgs.ninfer "ninfer-serve")
                    server.artifact
                    "--ngram-table"
                    (pathOf weights.ngramTable)
                    "--host"
                    "127.0.0.1"
                    "--port"
                    (toString (backendPort server))
                    "--model-id"
                    server.model.id
                    "--max-context"
                    (toString server.model.context)
                    "--max-concurrency"
                    "1"
                    "--expert-residency"
                    "host"
                    "--kv-dtype"
                    "int8"
                    "--host-cache-mib"
                    "2048"
                  ];
                  ExecStartPost = lib.getExe (waitReady name server);
                  TimeoutStartSec = "15min";
                  StateDirectory = server.stateDirectories;
                  CacheDirectory = "qwen4";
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

            "${name}-proxy" = {
              description = "${server.model.name}: port ${toString server.port} -> ninfer-serve";
              requires = [ "${name}.service" ];
              after = [ "${name}.service" ];
              serviceConfig =
                hardening
                // localhostOnly
                // {
                  ExecStart = utils.escapeSystemdExecArgs [
                    "${config.systemd.package}/lib/systemd/systemd-socket-proxyd"
                    "--exit-idle-time=30min"
                    "127.0.0.1:${toString (backendPort server)}"
                  ];
                  PrivateDevices = true;
                };
            };
          }) servers
        );

        sockets = lib.mapAttrs' (
          name: server:
          lib.nameValuePair "${name}-proxy" {
            description = "${server.model.name} (API OpenAI, na żądanie)";
            wantedBy = [ "sockets.target" ];
            listenStreams = [ "127.0.0.1:${toString server.port}" ];
            # Odrzuca oczekujące połączenie, gdy backend nie wstał (np. VRAM
            # zajęty przez grę), zamiast ponawiać start w pętli.
            socketConfig.FlushPending = true;
          }
        ) servers;
      };
    };
}
