# Qwen4-35B-A3B (MoE Alibaby z 2026-12-03: 35 mld parametrów, 3 mld aktywnych,
# tablica n-gramów i blok MTP, okno 131072 tokeny) w kwantyzacji GSQ-RCO IQ3_S
# (ISTA-DASLab, 3,5 bita na wagę, 99,1% średniej modelu BF16 w AIME25,
# GPQA-Diamond i LiveCodeBench v6 według ich karty) jako usługa NInfer na
# żądanie na porcie ai.providers.ninfer-qwen4. Port nasłuchuje zawsze,
# pierwsze połączenie ładuje model, a po 30 minutach bez połączeń serwer
# kończy pracę i zwalnia VRAM i przypiętą RAM.
#
# Wagi to pobrania fetchurl z przypiętą rewizją repozytorium i sumą pliku,
# więc leżą w /nix/store (ok. 30 GB), a po zmianie pinu stare usuwa GC:
# - artefakt: gotowy artefakt NInfer v3 WaveCut z GGUF GSQ-RCO IQ3_S
#   (18,2 GB, z wieżą wizyjną, blokiem MTP z głowicą propozycji i drafterem
#   DFlash2, który działa tylko z --spec dflash2). Czyta go dopiero
#   NInfer-all od wydania 2026-12-06.2 (pkgs.ninfer).
# - tablica n-gramów: gotowy artefakt WaveCut w IQ4_NL (11,5 GB). Artefakt
#   zapisuje skrót tablicy Q8_0, ale silnik czyta każdą tablicę tych samych
#   stałych haszujących i kształtu (karta artefaktu). Serwer czyta z niej
#   16 wierszy na token prosto z dysku.
#
# Jednostki:
# - qwen4: ninfer-serve na porcie wewnętrznym (publiczny + 10000); jednostka
#   jest gotowa dopiero, gdy /health odpowiada 200. Pierwszy start kalibruje
#   profil GPU (kilka minut, wynik w /var/cache/qwen4).
# - qwen4-proxy (.socket + systemd-socket-proxyd): port publiczny.
#   FlushPending odrzuca oczekujące połączenie, gdy backend nie wstał (np. VRAM
#   zajęty przez grę) — bez tego gniazdo ponawiałoby start w pętli co sekundę;
#   klient dostaje błąd, a następne połączenie próbuje od nowa.
#
# Wagi nie mieszczą się w 8 GiB VRAM, więc eksperci MoE leżą w przypiętej RAM,
# a karta trzyma resztę modelu i cache najczęściej wybieranych ekspertów;
# brakujących dociąga przez magistralę albo liczy CPU. Przy ekspertach w RAM
# silnik sam generuje drafty blokiem MTP przez głowicę propozycji artefaktu.
# KV int8 (perplexity jak bf16 w pomiarach autora silnika, połowa pamięci): na
# karcie ostatnie 32768 pozycji, reszta okna w przypiętej RAM. Cache prefiksów
# w RAM 2 GiB zamiast domyślnych 8, które razem z ekspertami zostawiłyby
# hostowi za mało pamięci.
#
# Temperatura: 0,9 w myśleniu i 0,6 od pierwszej rundy po </think>
# (post-thinking sampling NInfer) zamiast domyślnych 1,0 przez całe
# zapytanie. Pomiar raspy135 (x.com/raspy135/status/2129447779777015836,
# inna kwantyzacja i silnik): GPQA Diamond 87,88% przy 86,90% oficjalnego
# BF16 i brak zapętleń w 228 pytaniach; niższa temperatura odpowiedzi ma
# ograniczać błędy, wyższa w myśleniu jego utykanie. --temperature dotyczy też
# zapytań bez myślenia (domyślnie 0,7), a temperatura z zapytania klienta
# wygrywa z obiema flagami; użytą wartość podaje log zapytania w
# `journalctl -u qwen4`. Pozostałe flagi to `./qwen4.sh` z ~/workspace/bonsai,
# który słucha na 8084 (własny runtime i kopia wag).
#
# Dlaczego na żądanie, a nie stale: działający bez przerwy serwer blokowałby
# gry i usypianie dGPU.
#
# Sprawdzenie: `systemctl status qwen4-proxy.socket`, `curl
# http://127.0.0.1:8087/v1/models` (ładuje model), `nvidia-smi`; zwolnienie
# GPU od razu: `sudo systemctl stop qwen4-proxy.service`.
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
      model = config.ai.models.qwen4-35b-a3b;
      port = 8087;
      backendPort = port + 10000;

      # Rewizja repozytorium w adresie: `resolve/main` zmienia się bez
      # ostrzeżenia. Sumy plików to ich oid LFS.
      artifact = pkgs.fetchurl {
        url = "${hf}/WaveCut/Qwen4-35B-A3B-GSQ-RCO-IQ3_S-NInfer-v3/resolve/f462352c6aec2d21261f348f7e731d983915a6f7/Qwen4-35B-A3B-GSQ-RCO-IQ3_S-ninfer-v3.ninfer";
        sha256 = "94b9e2c656400b2b3d3193862b73630cc76b3cb764ae95bb43d4721dbd3280cf";
      };
      ngramTable = pkgs.fetchurl {
        url = "${hf}/WaveCut/Qwen4-35B-A3B-ngram-table-NInfer-v3/resolve/4ea4fc26872a7bf223138692e79fd7dc73c3d740/Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer";
        sha256 = "3e80ff27db61a06ada8e8357b68be81318159396b86e38254c9fa235d56c7c24";
      };

      waitReady = pkgs.writeShellApplication {
        name = "qwen4-wait-ready";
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
      localhostOnly = {
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    {
      assertions = [
        {
          assertion = model.enable;
          message = "nixos-qwen4 wymaga ai.models.qwen4-35b-a3b.enable = true (hosts/nixos/ai.nix).";
        }
        {
          assertion = model.context != null;
          message = "nixos-qwen4 wymaga ustawionego ai.models.qwen4-35b-a3b.context.";
        }
        {
          assertion = config.ai.providers.${model.provider}.baseUrl == "http://127.0.0.1:${toString port}/v1";
          message = "nixos-qwen4: gniazdo qwen4-proxy nasłuchuje na 127.0.0.1:${toString port}, a ai.providers.${model.provider}.baseUrl wskazuje inny adres.";
        }
      ];

      systemd = {
        services = {
          qwen4 = {
            description = "${model.name} (ninfer-serve)";
            unitConfig.StopWhenUnneeded = true;
            # Profil GPU z kalibracji: $XDG_CACHE_HOME/ninfer/device-profiles.json.
            environment.XDG_CACHE_HOME = "/var/cache/qwen4";
            serviceConfig =
              hardening
              // localhostOnly
              // {
                Type = "exec";
                ExecStart = utils.escapeSystemdExecArgs [
                  (lib.getExe' pkgs.ninfer "ninfer-serve")
                  artifact
                  "--ngram-table"
                  ngramTable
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
                  "--kv-dtype"
                  "int8"
                  "--host-cache-mib"
                  "2048"
                  "--temperature"
                  "0.9"
                  "--post-thinking-temperature"
                  "0.6"
                ];
                ExecStartPost = lib.getExe waitReady;
                TimeoutStartSec = "15min";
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

          qwen4-proxy = {
            description = "${model.name}: port ${toString port} -> ninfer-serve";
            # BindsTo zamiast Requires: jeśli qwen4 padnie (CUDA/OOM), proxy
            # też kończy pracę i oddaje gniazdo qwen4-proxy.socket do kolejnego
            # uruchomienia na żądanie.
            bindsTo = [ "qwen4.service" ];
            after = [ "qwen4.service" ];
            serviceConfig =
              hardening
              // localhostOnly
              // {
                Type = "notify";
                ExecStart = utils.escapeSystemdExecArgs [
                  "${config.systemd.package}/lib/systemd/systemd-socket-proxyd"
                  "--exit-idle-time=30min"
                  "127.0.0.1:${toString backendPort}"
                ];
                PrivateDevices = true;
              };
          };
        };

        sockets.qwen4-proxy = {
          description = "${model.name} (API OpenAI, na żądanie)";
          wantedBy = [ "sockets.target" ];
          listenStreams = [ "127.0.0.1:${toString port}" ];
          # Odrzuca oczekujące połączenie, gdy backend nie wstał (np. VRAM
          # zajęty przez grę), zamiast ponawiać start w pętli.
          socketConfig.FlushPending = true;
        };
      };
    };
}
