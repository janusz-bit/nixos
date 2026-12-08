# Qwen4-35B-A3B (MoE Alibaby z 2026-12-03: 35 mld parametrów, 3 mld aktywnych,
# tablica n-gramów i blok MTP, okno 131072 tokeny) w kwantyzacji GSQ-RCO IQ3_S
# (ISTA-DASLab, 3,5 bita na wagę, 99,1% średniej modelu BF16 w AIME25,
# GPQA-Diamond i LiveCodeBench v6 według ich karty) z adapterem pętli v2.2
# (sliderforthewin/Looped-Qwen4-35B-A3B, zero-LoRA, T=3) jako usługa NInfer na
# żądanie na porcie ai.providers.ninfer-qwen4. Port nasłuchuje zawsze,
# pierwsze połączenie ładuje model, a po 30 minutach bez połączeń serwer
# kończy pracę i zwalnia VRAM i przypiętą RAM.
#
# Wagi to pobrania fetchurl z przypiętą rewizją repozytorium i sumą pliku oraz
# konwersja adaptera pętli konwerterem silnika (pkgs.ninfer.converter, ta sama
# rewizja co serwer), więc leżą w /nix/store (ok. 30 GB), a po zmianie pinu
# stare usuwa GC:
# - artefakt: gotowy artefakt NInfer v3 WaveCut z GGUF GSQ-RCO IQ3_S
#   (18,2 GB, z wieżą wizyjną, zaktualizowanym blokiem MTP Qwen z 2026-12-07
#   z głowicą propozycji i drafterem DFlash2, który działa tylko z --spec
#   dflash2). Czyta go dopiero NInfer-all od wydania 2026-12-06.2 (pkgs.ninfer).
# - tablica n-gramów: gotowy artefakt WaveCut w IQ4_NL (11,5 GB). Artefakt
#   zapisuje skrót tablicy Q8_0, ale silnik czyta każdą tablicę tych samych
#   stałych haszujących i kształtu (karta artefaktu). Serwer czyta z niej
#   16 wierszy na token prosto z dysku.
# - adapter pętli v2.2: ckpt_best (46 tensorów FP32, 12,8M parametrów, 51,3 MB,
#   format looped-qwen4-exp-v1 z ckpt_best.json) konwertowany w nakładkę
#   NInfer v3 i dołączany przez --loop-adapter; z config.json Qwen konwerter
#   bierze tylko kształt modelu.
#
# Pętla v2.2 (blog.tiltastech.com/projects/looped-qwen4-controlled-reanalysis/):
# przechodzi warstwy rdzenia 12-27 (16 z 40) trzy razy na token przez 5 mostków
# między przejściami (wejście do przestrzeni roboczej i 4 miksery przed
# warstwami uwagi 15, 19, 23, 27), z zerowymi LoRA (lora_rank = 0, 100% wag
# bazowych zamrożonych; przy T=1 bit-w-bit tożsamy ze stockiem). Usunięcie
# warstwowych LoRA otworzyło bramki pętli do 24,7% (z <2% w v1.0). W testach
# kontrolowanych (8 zestawów, budget forcing, 3 seedy) dokładność ogólna
# równa się stockowi (82,6% vs 82,0%), a w planowaniu agentowym i naprawie
# błędów (Agentic State Planner, HumanEvalFix) model utrzymuje 97,5%-98,8%
# dokładności przy 46%-49% krótszym <think>, kończąc ok. 9% szybciej i zużywając
# ok. połowę mniej pamięci KV na myślenie. T=3 bez LoopCD (omega 0,0, ref first)
# to domyślne ustawienia zapisane w nakładce i najlepsza konfiguracja z
# analizy autora. WaveCut/Looped-Qwen4-35B-A3B-Adapter-NInfer-v3 nadal trzyma
# starszy v1.0 (rewizja 7b08957d), stąd lokalna konwersja z repozytorium autora.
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
# silnik sam generuje drafty blokiem MTP przez głowicę propozycji artefaktu
# razem z context lookup (8 tokenów / do 7 draftów). Aby zmaksymalizować cache
# ekspertów w 8 GiB VRAM przy pętli T=3 (72 wizyty warstw, wyższe zużycie
# stanu i workspace):
# - --embedding-residency host: tabela osadzeń BF16 (970 MiB, odczyt 4 KiB na
#   token) leży w mapowanej przypiętej RAM zamiast na GPU; zwalnia ~960 MiB VRAM
#   prosto dla cache ekspertów (wyjście bit-w-bit identyczne; domyślne auto
#   robi to tylko bez draftów).
# - --kv-resident 16384: KV int8 (perplexity jak bf16 w pomiarach autora
#   silnika, połowa pamięci) trzyma na karcie pulę 16384 pozycji zamiast
#   domyślnych 32768 (reszta okna w przypiętej RAM), co zwalnia kolejne ~310 MiB
#   VRAM dla ekspertów (QSA czyta naraz najwyżej 2048 pozycji na krok; 16384 to
#   też minimum dla okna weryfikacji 8 tokenów).
# Cache prefiksów w RAM 2 GiB zamiast domyślnych 8, które razem z ekspertami
# zostawiłyby hostowi za mało pamięci.
#
# Temperatura: jedna wartość 0,7 zamiast osobnego próbkowania odpowiedzi
# (--post-thinking-temperature 0,6). W NInfer (Qwen4ExpCore::speculates)
# włączenie --post-thinking-temperature całkowicie wyłącza dekodowanie
# spekulatywne (MTP i lookup) na cały czas bloku <think>...</think> (80-95%
# generacji). Jedna temperatura 0,7 odblokowuje spekulację w myśleniu (+33%
# prędkości dekodowania na długim prompcie 22k); temperatura z zapytania
# klienta nadal ma pierwszeństwo. Pozostałe flagi to `./qwen4.sh` z
# ~/workspace/bonsai, który słucha na 8084 (własny runtime i kopia wag).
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
        url = "${hf}/WaveCut/Qwen4-35B-A3B-GSQ-RCO-IQ3_S-NInfer-v3/resolve/799127102b49e16eba9664db284492170fbde960/Qwen4-35B-A3B-GSQ-RCO-IQ3_S-ninfer-v3.ninfer";
        sha256 = "a219d6bc162fff135d09c0f7fc0958377f24b6d5095b071d03c87b83299b94db";
      };
      ngramTable = pkgs.fetchurl {
        url = "${hf}/WaveCut/Qwen4-35B-A3B-ngram-table-NInfer-v3/resolve/4ea4fc26872a7bf223138692e79fd7dc73c3d740/Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer";
        sha256 = "3e80ff27db61a06ada8e8357b68be81318159396b86e38254c9fa235d56c7c24";
      };

      qwenConfig = pkgs.fetchurl {
        url = "${hf}/Qwen/Qwen4-35B-A3B/resolve/849378c8db0d4537b7c6731738147378729d8920/config.json";
        sha256 = "14f1a7430d1af641c545ad54bff3c0541994dc5a8061cd58245ff6f484a0b1ba";
      };
      loopAdapterRepo = "${hf}/sliderforthewin/Looped-Qwen4-35B-A3B/resolve/b8240303144c9f29a75aa8cd0635b339ee47a2fc";
      loopAdapterWeights = pkgs.fetchurl {
        url = "${loopAdapterRepo}/ckpt_best.safetensors";
        sha256 = "c1c81ce74de1d82389cdc172cbd4ff01404f2877853b45532389dcbdbb0f54cc";
      };
      loopAdapterMeta = pkgs.fetchurl {
        url = "${loopAdapterRepo}/ckpt_best.json";
        sha256 = "9eb222e64ec11f3c52f11962a92b28f6b812ffbcda0e265eb9c8c91c91082ab7";
      };
      loopAdapterName = "Looped-Qwen4-35B-A3B-v2.2-adapter";
      # Konwerter rozpoznaje .json adaptera po nazwie obok .safetensors, a z
      # config.json Qwen bierze tylko kształt modelu. Raport .conversion.json
      # zostaje obok nakładki w katalogu wyjściowym.
      loopAdapterDir =
        pkgs.runCommandLocal loopAdapterName
          {
            nativeBuildInputs = [ pkgs.ninfer.converter ];
          }
          ''
            mkdir -p sources/hf "$out"
            ln -s ${loopAdapterWeights} sources/ckpt_best.safetensors
            ln -s ${loopAdapterMeta} sources/ckpt_best.json
            ln -s ${qwenConfig} sources/hf/config.json
            cd sources
            # torch zapisuje cache w $HOME, którego w sandboksie nie ma.
            HOME=$TMPDIR ninfer-convert \
              --model hf \
              --recipe loop_adapter \
              --components loop \
              --source loop=ckpt_best.safetensors \
              --name ${lib.escapeShellArg loopAdapterName} \
              --device cpu \
              --out "$out"/${lib.escapeShellArg "${loopAdapterName}.ninfer"}
          '';
      loopAdapter = "${loopAdapterDir}/${loopAdapterName}.ninfer";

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
                  "--loop-adapter"
                  loopAdapter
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
                  "--embedding-residency"
                  "host"
                  "--kv-dtype"
                  "int8"
                  "--kv-resident"
                  "16384"
                  "--host-cache-mib"
                  "2048"
                  "--temperature"
                  "0.7"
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
