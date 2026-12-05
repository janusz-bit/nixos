# Qwen4-35B-A3B (MoE Alibaby z 2026-12-03: 35 mld parametrów, 3 mld aktywnych,
# tablica n-gramów i blok MTP, okno 131072 tokeny) z adapterem pętli
# sliderforthewin/Looped-Qwen4-35B-A3B w dwóch wariantach jako usługi NInfer na
# żądanie: looped (wagi bazowe) na porcie ai.providers.ninfer-qwen4-looped
# i looped OBLITERATED (OBLITERATUS/Qwen4-35B-A3B-OBLITERATED, odmowy usunięte
# z wag) na ai.providers.ninfer-qwen4-obliterated-looped. Port nasłuchuje
# zawsze, pierwsze połączenie ładuje model (ok. 30 s), a po 30 minutach bez
# połączeń serwer kończy pracę i zwalnia VRAM i przypiętą RAM.
#
# Wagi są derywacjami w /nix/store: pobrania to fetchurl z przypiętą rewizją
# repozytorium i sumą pliku, konwersje do formatu NInfer to zwykłe derywacje
# z konwerterem silnika (pkgs.ninfer.converter, ta sama rewizja co serwer),
# więc bump ninfer albo pinu konwertuje od nowa przy budowie systemu, a stare
# wagi usuwa GC. Budowa systemu pobiera ok. 70 GB i konwertuje OBLITERATED
# kilkanaście minut na CPU; w domknięciu systemu zostaje ok. 57 GB (artefakt
# base, tablica n-gramów, artefakt OBLITERATED, nakładka pętli), źródła GGUF
# znikają przy GC.
# - base: gotowy artefakt WaveCut (UD-IQ4_XS, 21,6 GB).
# - tablica n-gramów: gotowy artefakt WaveCut w IQ4_NL (11,5 GB), wspólny dla
#   obu wariantów; serwer czyta z niej 16 wierszy na token prosto z dysku.
#   OBLITERATED nie zmienia tablicy (PLE), bloku MTP, wieży wizyjnej ani
#   rekurencji DeltaNet.
# - OBLITERATED: artefaktu w formacie NInfer nikt nie publikuje, więc
#   konwersja z GGUF Q4_K_M wydania (35,5 GB; ten sam układ tensorów co GGUF
#   OpenUncensored, z tablicą w Q5_0, której konwerter nie czyta). Blok MTP
#   i wieża wizyjna pochodzą z GGUF OpenUncensored, który ich nie zmienia
#   (bazowe bloki w Q4_K_M i BF16); wydanie OBLITERATED deklaruje blok MTP
#   bez jego tensorów, więc blok trafia do drugiego sharda dopisanego do
#   GGUF wydania (podzielony GGUF); shard 2 GGUF Unsloth daje tylko skrót
#   tablicy IQ4_NL, który konwerter sprawdza z tablicą WaveCut
#   (--ngram-sha256) i zapisuje w artefakcie. Konfiguracja, tokenizer
#   i szablon czatu z Qwen/Qwen4-35B-A3B: wydanie OBLITERATED ma własny,
#   uproszczony szablon i nie ma tokenizer-compat/tokenizer_config.json.
#   Bloki wag przechodzą bez ponownej kwantyzacji.
# - adapter pętli: konwersja ckpt_best (105 MB, format looped-qwen4-exp-v1
#   z ckpt_best.json) w nakładkę, którą serwer dołącza przez --loop-adapter;
#   z config.json Qwen bierze tylko kształt modelu.
#
# Pętla: adapter przechodzi warstwy 12-27 (16 z 40) trzy razy na token przez
# mostki między przejściami (wejście do przestrzeni roboczej i 4 miksery);
# wagi warstw zostają nietknięte, a LoRA w tym checkpoincie są zerowe. T=3 bez
# LoopCD to ustawienia zapisane w adapterze, które silnik bierze domyślnie,
# i najlepszy wariant w pomiarach autora na wagach bazowych (makro 8 zestawów
# 75,4% -> 81,1%, LiveCodeBench v6 48,3% -> 66,7%; blog.tiltastech.com,
# projects/looped-qwen4-35b-recurrent-depth). Rdzeń liczy się trzy razy, więc
# każdy token kosztuje ok. 1,8 razy więcej pracy warstw niż bez pętli.
# Adapter był trenowany na zamrożonych wagach bazowych; OBLITERATED zmienia
# projekcje wyjściowe warstw 6-39 (w tym rdzenia), więc połączenia z nim
# autor nie mierzył.
#
# Jednostki każdego wariantu:
# - <wariant>: ninfer-serve na porcie wewnętrznym (publiczny + 10000);
#   jednostka jest gotowa dopiero, gdy /health odpowiada 200. Pierwszy start
#   kalibruje profil GPU (kilka minut, wynik w /var/cache/qwen4).
# - <wariant>-proxy (.socket + systemd-socket-proxyd): port publiczny.
#   FlushPending odrzuca oczekujące połączenie, gdy backend nie wstał (np. VRAM
#   zajęty przez grę) — bez tego gniazdo ponawiałoby start w pętli co sekundę;
#   klient dostaje błąd, a następne połączenie próbuje od nowa.
#
# Wagi nie mieszczą się w 8 GiB VRAM, więc eksperci MoE leżą w przypiętej RAM
# (base 16,8 GiB, OBLITERATED Q4_K_M ok. 2 GiB więcej), a karta trzyma resztę
# modelu i cache najczęściej wybieranych ekspertów; brakujących dociąga przez
# magistralę albo liczy CPU. Przy ekspertach w RAM silnik sam generuje drafty
# blokiem MTP przez głowicę propozycji artefaktu. Serwer zajmuje 7,2 z 8 GiB
# VRAM i 19-21 GiB RAM. KV int8 (perplexity jak bf16 w pomiarach autora
# silnika, połowa pamięci): na karcie ostatnie 32768 pozycji, reszta okna
# w przypiętej RAM. Cache prefiksów w RAM 2 GiB zamiast domyślnych 8, które
# razem z ekspertami zostawiłyby hostowi za mało pamięci. Flagi to `./qwen4.sh`
# z ~/workspace/bonsai, który słucha na 8084 (własny runtime i kopia wag).
#
# Dlaczego na żądanie, a nie stale: działający bez przerwy serwer blokowałby
# gry i usypianie dGPU. Naraz mieści się jeden serwer NInfer: Conflicts=
# zatrzymuje drugi wariant, gdy przyjdzie zapytanie do tego, i odwrotnie,
# przerywając jego trwającą odpowiedź.
#
# Sprawdzenie: `systemctl status qwen4-looped-proxy.socket
# qwen4-obliterated-looped-proxy.socket`, `curl
# http://127.0.0.1:8087/v1/models` (ładuje looped; OBLITERATED na 8086),
# `nvidia-smi`; zwolnienie GPU od razu: `sudo systemctl stop
# qwen4-looped-proxy.service qwen4-obliterated-looped-proxy.service`.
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
      baseArtifact = pkgs.fetchurl {
        url = "${hf}/WaveCut/Qwen4-35B-A3B-UD-IQ4_XS-NInfer-v3/resolve/6711ad66669d2fcde85dd93851dbff2268c1ac8a/Qwen4-35B-A3B-UD-IQ4_XS-ninfer-v3.ninfer";
        sha256 = "459e95f6b2699530268a5c631b23ed636c5d1dfffd725198303f581694ac9edd";
      };
      ngramTable = pkgs.fetchurl {
        url = "${hf}/WaveCut/Qwen4-35B-A3B-ngram-table-NInfer-v3/resolve/4ea4fc26872a7bf223138692e79fd7dc73c3d740/Qwen4-35B-A3B-ngram-table-IQ4_NL-ninfer-v3.ninfer";
        sha256 = "3e80ff27db61a06ada8e8357b68be81318159396b86e38254c9fa235d56c7c24";
      };

      # Artefakt `name` konwertowany z plików `sources` ({ path; src; }, path to
      # miejsce pliku src w katalogu źródeł) argumentami konwertera
      # `convertArgs` ze ścieżkami względem tego katalogu. Dowiązania pod
      # nazwami z wydania, bo konwerter rozpoznaje pliki po nazwie (shardy GGUF,
      # .json adaptera obok jego .safetensors). Wynik: ścieżka artefaktu;
      # raport konwersji (.conversion.json) leży obok.
      ninferConversion =
        name: sources: convertArgs:
        let
          artifact = pkgs.runCommandLocal name { nativeBuildInputs = [ pkgs.ninfer.converter ]; } ''
            ${lib.concatMapStrings (source: ''
              mkdir -p sources/${lib.escapeShellArg (dirOf source.path)}
              ln -s ${source.src} sources/${lib.escapeShellArg source.path}
            '') sources}
            mkdir "$out"
            cd sources
            # torch zapisuje cache w $HOME, którego w sandboksie nie ma.
            HOME=$TMPDIR ninfer-convert ${lib.escapeShellArgs convertArgs} \
              --out "$out"/${lib.escapeShellArg "${name}.ninfer"}
          '';
        in
        "${artifact}/${name}.ninfer";

      qwenRepo = "${hf}/Qwen/Qwen4-35B-A3B/resolve/849378c8db0d4537b7c6731738147378729d8920";

      loopAdapterName = "Looped-Qwen4-35B-A3B-adapter";
      loopAdapterRepo = "${hf}/sliderforthewin/Looped-Qwen4-35B-A3B/resolve/7b08957d6bf36562a825e3c248285c37f6c361b6";
      # ckpt_best (krok 40), checkpoint z bloga i tabeli wyników autora.
      loopAdapter =
        ninferConversion loopAdapterName
          [
            {
              path = "ckpt_best.safetensors";
              src = pkgs.fetchurl {
                url = "${loopAdapterRepo}/ckpt_best.safetensors";
                sha256 = "ba5ee7d8219bcbca4ae50aa15405a8ff9cdf52abfd52511e089ec7565721e20f";
              };
            }
            {
              path = "ckpt_best.json";
              src = pkgs.fetchurl {
                url = "${loopAdapterRepo}/ckpt_best.json";
                sha256 = "a17cbf4c04aecccf315464d60720276f9b1759c5372fbf0a3e8f586b00433c44";
              };
            }
            {
              path = "hf/config.json";
              src = pkgs.fetchurl {
                url = "${qwenRepo}/config.json";
                sha256 = "14f1a7430d1af641c545ad54bff3c0541994dc5a8061cd58245ff6f484a0b1ba";
              };
            }
          ]
          [
            "--model"
            "hf"
            "--recipe"
            "loop_adapter"
            "--components"
            "loop"
            "--source"
            "loop=ckpt_best.safetensors"
            "--name"
            loopAdapterName
            "--device"
            "cpu"
          ];

      obliteratedName = "Qwen4-35B-A3B-OBLITERATED-Q4_K_M";
      uncensoredGgufRepo = "${hf}/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF/resolve/81a0b3d826fcfb27cdc3a04ee91df94218a451d7";
      # Tensory blk.* (sam blok MTP) GGUF-a MTP jako osobny GGUF, bez kopii
      # embeddingu i głowicy, które w podziale powtarzałyby tensory modelu.
      mtpBlockShard =
        pkgs.writers.writePython3 "gguf-mtp-block-shard" { libraries = [ pkgs.python3Packages.gguf ]; }
          ''
            import sys

            from gguf import GGUFReader, GGUFWriter

            source, out = sys.argv[1:]
            reader = GGUFReader(source)
            arch = reader.get_field("general.architecture").contents()
            block = [t for t in reader.tensors if t.name.startswith("blk.")]
            writer = GGUFWriter(out, arch)
            for t in block:
                writer.add_tensor_info(
                    t.name, t.data.shape, t.data.dtype, t.data.nbytes, t.tensor_type
                )
            writer.write_header_to_file()
            writer.write_kv_data_to_file()
            writer.write_ti_data_to_file()
            for t in block:
                writer.write_tensor_data(t.data)
            writer.close()
          '';
      # GGUF OBLITERATED w nagłówku ma blok MTP (nextn_predict_layers = 1,
      # 41 bloków), ale bez jego tensorów blk.40, więc konwerter go odrzuca.
      # Drugi shard z blokiem MTP OpenUncensored dopełnia go do podzielonego
      # GGUF (NAZWA-0000k-of-00002.gguf), który konwerter czyta jak jeden plik,
      # bez kopiowania 34 GB.
      obliteratedGgufSources = {
        gguf = {
          path = "${obliteratedName}-00001-of-00002.gguf";
          src = pkgs.fetchurl {
            url = "${hf}/OBLITERATUS/Qwen4-35B-A3B-OBLITERATED/resolve/f0e908ccd78b6138c1282bf95c45c3750c72a148/gguf/${obliteratedName}.gguf";
            sha256 = "e5af2a09952a692de0b534f4bbc9569f5a60efb4cf0928aa0d745f43c01081fa";
          };
        };
        vision =
          let
            path = "mmproj-Qwen4-35B-A3B-Uncensored-BF16.gguf";
          in
          {
            inherit path;
            src = pkgs.fetchurl {
              url = "${uncensoredGgufRepo}/${path}";
              sha256 = "b655d0bee61dd8c7832840d775fc184bf264d606412f1bf19967b5fd2416fead";
            };
          };
        ngram =
          let
            path = "Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf";
          in
          {
            inherit path;
            src = pkgs.fetchurl {
              url = "${hf}/unsloth/Qwen4-35B-A3B-GGUF/resolve/85a51187d937d87d799be9a10fa30732ee31432c/UD-Q4_K_M/${path}";
              sha256 = "419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4";
            };
          };
      };
      obliteratedMtpShard = {
        path = "${obliteratedName}-00002-of-00002.gguf";
        src = pkgs.runCommandLocal "${obliteratedName}-mtp.gguf" { } ''
          ${mtpBlockShard} ${
            pkgs.fetchurl {
              url = "${uncensoredGgufRepo}/mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf";
              sha256 = "81a51bab19ea053589b42350408b6b0d8248fb49ee410c2f8d028791db90a780";
            }
          } "$out"
        '';
      };
      # Pliki wydania Qwen (bez wag), które konwerter czyta z katalogu modelu.
      qwenReleaseFiles = [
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
          file = "processor_config.json";
          sha256 = "7d9a7834fe6f1b1510142f99002d51cef1654761976925642f08997b4dc276af";
        }
        {
          file = "tokenizer-compat/chat_template.jinja";
          sha256 = "33d8fe1cbc49b3320af4afe54b00b9cb14dbf26745e2284fa601bbf46eb958e0";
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
          file = "tokenizer_config.json";
          sha256 = "905ca410d792e6ac350c8b3047f49ea51ab5e9a2e83f054226a68cf458112d15";
        }
        {
          file = "video_preprocessor_config.json";
          sha256 = "c84e9c5e79d3d05b7cdd19362a03d9b41cc1cc1af4c41b7ddabe399c1628a85a";
        }
      ];
      # Tekst, wieża wizyjna, blok MTP i głowica propozycji, jak w artefaktach
      # WaveCut; tablica zostaje osobnym plikiem (bez komponentu ngram).
      # Skrót tablicy to skrót jej wierszy zapisany w artefakcie base, nie
      # suma pliku.
      obliteratedArtifact =
        ninferConversion obliteratedName
          (
            lib.attrValues obliteratedGgufSources
            ++ [ obliteratedMtpShard ]
            ++ map (release: {
              path = "hf/${release.file}";
              src = pkgs.fetchurl {
                url = "${qwenRepo}/${release.file}";
                inherit (release) sha256;
              };
            }) qwenReleaseFiles
          )
          (
            [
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
              obliteratedName
              "--device"
              "cpu"
              "--rows-per-chunk"
              "65536"
            ]
            ++ lib.concatLists (
              lib.mapAttrsToList (component: source: [
                "--source"
                "${component}=${source.path}"
              ]) obliteratedGgufSources
            )
          );

      servers = {
        qwen4-looped = {
          model = config.ai.models.qwen4-35b-a3b-looped;
          port = 8087;
          artifact = baseArtifact;
        };
        qwen4-obliterated-looped = {
          model = config.ai.models.qwen4-35b-a3b-obliterated-looped;
          port = 8086;
          artifact = obliteratedArtifact;
        };
      };
      serverUnits = map (name: "${name}.service") (lib.attrNames servers);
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
      localhostOnly = {
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    {
      assertions = lib.mapAttrsToList (
        name: server:
        let
          inherit (config.ai.providers.${server.model.provider}) baseUrl;
        in
        {
          assertion = baseUrl == "http://127.0.0.1:${toString server.port}/v1";
          message = "nixos-qwen4: gniazdo ${name} nasłuchuje na 127.0.0.1:${toString server.port}, a ai.providers.${server.model.provider}.baseUrl wskazuje inny adres.";
        }
      ) servers;

      systemd = {
        services = lib.mkMerge (
          lib.mapAttrsToList (name: server: {
            ${name} = {
              description = "${server.model.name} (ninfer-serve)";
              # Kolejność względem drugiego serwera: systemd kończy
              # zatrzymywanie jednego modelu, zanim zacznie ładować drugi
              # w zwolniony VRAM.
              after = lib.remove "${name}.service" serverUnits;
              conflicts = lib.remove "${name}.service" serverUnits;
              unitConfig.StopWhenUnneeded = true;
              # Profil GPU z kalibracji: $XDG_CACHE_HOME/ninfer/device-profiles.json.
              environment.XDG_CACHE_HOME = "/var/cache/qwen4";
              serviceConfig =
                hardening
                // localhostOnly
                // {
                  Type = "exec";
                  # Wspólne konto dynamiczne: oba serwery piszą do tego samego
                  # CacheDirectory.
                  User = "qwen4";
                  ExecStart = utils.escapeSystemdExecArgs [
                    (lib.getExe' pkgs.ninfer "ninfer-serve")
                    server.artifact
                    "--ngram-table"
                    ngramTable
                    "--loop-adapter"
                    loopAdapter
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
