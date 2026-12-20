# Looped Qwen4-35B-A3B v2.2 GSQ-RCO IQ3_XXS Uncensored na żądanie (implementacja; opcja:
# my.qwen4.enable w modules/impl/options.nix). Gniazdo na 127.0.0.1:8087 uruchamia
# ninfer-serve przy pierwszym połączeniu i zwalnia GPU po 30 min bezczynności.
# Nie dodawać --post-thinking-temperature: wyłącza spekulację MTP w NInfer.
_: {
  flake.modules.nixos.qwen4 =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      port = 8087;
      backendPort = port + 10000;
      modelName = "Looped Qwen4-35B-A3B v2.2 GSQ-RCO IQ3_XXS Uncensored (local)";

      artifact = pkgs.fetchurl {
        url = "https://huggingface.co/WaveCut/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-Uncensored-NInfer-v3/resolve/fe397664f3117eb6dba881b054ac472056960390/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-Uncensored-ninfer-v3.ninfer";
        sha256 = "bbcb5eb33261278e528545b193057efe8d8e542eda5c921015bea70895c9176a";
      };
      # BF16 n-gram table (38.15 GiB, czytana z dysku bez zużycia VRAM/RAM):
      # ISTA-DASLab kalibrował GSQ-RCO na BF16 i odradza 4-bitowe tablice.
      ngramTable = pkgs.fetchurl {
        url = "https://huggingface.co/WaveCut/Qwen4-35B-A3B-ngram-table-NInfer-v3/resolve/92204f96be61cf515011bebe002f70685f4e0f5c/Qwen4-35B-A3B-ngram-table-BF16-ninfer-v3.ninfer";
        sha256 = "2dae82829102881527d4f8401146638d121c784cdbd622dd7661d9a6ae3d5c7b";
      };
      qwenConfig = pkgs.fetchurl {
        url = "https://huggingface.co/Qwen/Qwen4-35B-A3B/resolve/849378c8db0d4537b7c6731738147378729d8920/config.json";
        sha256 = "14f1a7430d1af641c545ad54bff3c0541994dc5a8061cd58245ff6f484a0b1ba";
      };
      loopBase = "https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B/resolve/b8240303144c9f29a75aa8cd0635b339ee47a2fc";
      loopWeights = pkgs.fetchurl {
        url = "${loopBase}/ckpt_best.safetensors";
        sha256 = "c1c81ce74de1d82389cdc172cbd4ff01404f2877853b45532389dcbdbb0f54cc";
      };
      loopMeta = pkgs.fetchurl {
        url = "${loopBase}/ckpt_best.json";
        sha256 = "9eb222e64ec11f3c52f11962a92b28f6b812ffbcda0e265eb9c8c91c91082ab7";
      };

      loopAdapterName = "Looped-Qwen4-35B-A3B-v2.2-adapter";
      loopAdapterDir =
        pkgs.runCommandLocal loopAdapterName { nativeBuildInputs = [ pkgs.ninfer.converter ]; }
          ''
            mkdir -p sources/hf "$out"
            ln -s ${loopWeights} sources/ckpt_best.safetensors
            ln -s ${loopMeta} sources/ckpt_best.json
            ln -s ${qwenConfig} sources/hf/config.json
            cd sources
            HOME=$TMPDIR ninfer-convert --model hf --recipe loop_adapter --components loop \
              --source loop=ckpt_best.safetensors --name ${lib.escapeShellArg loopAdapterName} \
              --device cpu --out "$out"/${lib.escapeShellArg "${loopAdapterName}.ninfer"}
          '';

      waitReady = pkgs.writeShellApplication {
        name = "qwen4-wait-ready";
        runtimeInputs = with pkgs; [
          coreutils
          curl
        ];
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
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    lib.mkIf config.my.qwen4.enable {
      systemd = {
        services = {
          qwen4 = {
            description = "${modelName} (ninfer-serve)";
            conflicts = lib.optionals config.my.qwen4Basalt.enable [
              "qwen4-basalt.service"
              "qwen4-basalt-proxy.service"
            ];
            after = lib.optionals config.my.qwen4Basalt.enable [
              "qwen4-basalt.service"
              "qwen4-basalt-proxy.service"
            ];
            unitConfig.StopWhenUnneeded = true;
            environment.XDG_CACHE_HOME = "/var/cache/qwen4";
            serviceConfig = hardening // {
              Type = "exec";
              ExecStart = utils.escapeSystemdExecArgs (
                [
                  (lib.getExe' pkgs.ninfer "ninfer-serve")
                  artifact
                  "--ngram-table"
                  ngramTable
                  "--loop-adapter"
                  "${loopAdapterDir}/${loopAdapterName}.ninfer"
                ]
                ++ lib.splitString " " "--host 127.0.0.1 --port ${toString backendPort} --model-id qwen4-35b-a3b --max-context 131072 --max-concurrency 1 --expert-residency host --embedding-residency host --kv-dtype int8 --kv-resident 16384 --host-cache-mib 2048 --temperature 0.7"
              );
              ExecStartPost = lib.getExe waitReady;
              TimeoutStartSec = "15min";
              CacheDirectory = "qwen4";
              PrivateDevices = false;
              DevicePolicy = "closed";
              DeviceAllow = [
                "char-nvidia"
                "char-nvidiactl"
                "char-nvidia-caps"
                "char-nvidia-uvm"
              ]
              ++ lib.optionals config.my.nvdriver.enable [
                "/dev/nvidia-rs-rmapi-ctl rw"
                "/dev/nvidia-rs-rmapi-gpu0 rw"
                "/dev/nvidia-rs-uvm rw"
              ];
            };
          };

          qwen4-proxy = {
            description = "${modelName}: port ${toString port} -> ninfer-serve";
            bindsTo = [ "qwen4.service" ];
            after = [ "qwen4.service" ];
            serviceConfig = hardening // {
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
          description = "${modelName} (API OpenAI, na żądanie)";
          wantedBy = [ "sockets.target" ];
          listenStreams = [ "127.0.0.1:${toString port}" ];
          socketConfig.FlushPending = true;
        };
      };
    };
}
