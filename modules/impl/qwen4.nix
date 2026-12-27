# Looped Qwen4-35B-A3B v2.2 GSQ-RCO Q4_K_S + OpenUncensored LoRA na żądanie (implementacja;
# opcja: my.qwen4.enable w modules/impl/options.nix). Gniazdo na 127.0.0.1:8087 uruchamia
# ninfer-serve przy pierwszym połączeniu i zwalnia GPU po 30 min bezczynności.
# Bez --temperature (NInfer sam dobiera oficjalne presety Qwen4 dla thinking/non-thinking)
# i bez --post-thinking-temperature (nadal wyłącza spekulację MTP w NInfer 2026-12-27.5).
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
      modelName = "Looped Qwen4-35B-A3B v2.2 GSQ-RCO Q4_K_S Uncensored (local)";

      artifact = pkgs.fetchurl {
        url = "https://huggingface.co/WaveCut/Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-NInfer-all/resolve/88e72792713fc1cfbabb2cdcaa81fd24034c7e77/Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-ninfer-v3.ninfer";
        sha256 = "6f0fafb171a42ffd25391f0ab4ed2fc82ac9b96c824dda6c74053bb8b219f110";
      };
      # BF16 n-gram table (38.15 GiB, czytana z dysku bez zużycia VRAM/RAM):
      # ISTA-DASLab kalibrował GSQ-RCO na BF16 i odradza 4-bitowe tablice.
      ngramTable = pkgs.fetchurl {
        url = "https://huggingface.co/WaveCut/Qwen4-35B-A3B-ngram-table-NInfer-v3/resolve/92204f96be61cf515011bebe002f70685f4e0f5c/Qwen4-35B-A3B-ngram-table-BF16-ninfer-v3.ninfer";
        sha256 = "2dae82829102881527d4f8401146638d121c784cdbd622dd7661d9a6ae3d5c7b";
      };
      # Nakładka v4 adaptera pętli v2.2 (sliderforthewin/Looped-Qwen4-35B-A3B, T=3, LoopCD off).
      loopAdapter = pkgs.fetchurl {
        url = "https://huggingface.co/WaveCut/Looped-Qwen4-35B-A3B-Adapter-NInfer-all/resolve/002b14efacc43005bcf236e78a291c2b50c77084/Looped-Qwen4-35B-A3B-adapter-ninferall-v4.ninfer";
        sha256 = "076305023d720a22e188eeab6505ec2ea05e894870afbd2d7303eb363c63841b";
      };
      # Adapter kierunku OpenUncensored w runtime (domyślnie aktywny; żądanie z `"lora": []`
      # wraca na czyste stockowe wagi Q4_K_S bez dryfu abliteracji).
      openUncensoredLora = pkgs.fetchurl {
        url = "https://huggingface.co/WaveCut/Qwen4-35B-A3B-OpenUncensored-LoRA-NInfer-all/resolve/27e959e08de448160eda356d05b890a230c0e534/Qwen4-35B-A3B-OpenUncensored.gguf";
        sha256 = "5cb57c7e0223f99f7f9250381836c8000277af79c70a774e1caec5a7ef185da7";
      };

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
                  loopAdapter
                  "--lora"
                  openUncensoredLora
                ]
                ++ lib.splitString " " "--host 127.0.0.1 --port ${toString backendPort} --model-id qwen4-35b-a3b --max-context 131072 --max-concurrency 1 --expert-residency host --embedding-residency host --kv-dtype int8 --kv-resident 16384 --host-cache-mib 2048"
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
