# Qwen4-35B-A3B Abliterated NVFP4 (SC117) na żądanie przez Basalt (implementacja;
# opcja: my.qwen4Basalt.enable w modules/impl/options.nix). Gniazdo na 127.0.0.1:8088
# uruchamia `basalt serve` przy pierwszym połączeniu i zwalnia GPU po 30 min
# bezczynności; wyklucza się wzajemnie z `qwen4.service` (NInfer), żeby nie
# dzielić 8 GiB VRAM.
_: {
  flake.modules.nixos.qwen4-basalt =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      port = 8088;
      backendPort = port + 10000;
      modelName = "Qwen4-35B-A3B Abliterated NVFP4 (Basalt, local)";

      artifact = pkgs.fetchurl {
        url = "https://huggingface.co/SC117/Qwen4-35B-A3B-abliterated-Basalt/resolve/d058455920332244d3c82aafba8640d805dbbeef/Qwen4-35B-A3B-abliterated-NVFP4.basalt";
        hash = "sha256-dcU5na/aWZRBN//EcIgrDp+wBpV2l+4y3q3vuE7Tbt8=";
      };

      waitReady = pkgs.writeShellApplication {
        name = "qwen4-basalt-wait-ready";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          jq
        ];
        text = ''
          until curl --fail --silent --max-time 2 \
            ${lib.escapeShellArg "http://127.0.0.1:${toString backendPort}/health"} \
            | jq --exit-status '.loaded == true' >/dev/null 2>&1; do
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

      ninferUnits = lib.optionals config.my.qwen4.enable [
        "qwen4.service"
        "qwen4-proxy.service"
      ];
    in
    lib.mkIf config.my.qwen4Basalt.enable {
      systemd = {
        services = {
          qwen4-basalt = {
            description = "${modelName} (basalt serve)";
            conflicts = ninferUnits;
            after = ninferUnits;
            unitConfig.StopWhenUnneeded = true;
            # Basalt tworzy cache i engine.log w $HOME/.cache/basalt (nie przez XDG_CACHE_HOME).
            environment = {
              HOME = "/var/cache/qwen4-basalt";
              XDG_CACHE_HOME = "/var/cache/qwen4-basalt";
            };
            serviceConfig = hardening // {
              Type = "exec";
              # Eksperci przelani z 8 GiB VRAM do RAM wymagają pamięci page-locked.
              LimitMEMLOCK = "infinity";
              ExecStart = utils.escapeSystemdExecArgs (
                [
                  (lib.getExe pkgs.basalt)
                  "serve"
                  artifact
                ]
                ++ lib.splitString " " "--host 127.0.0.1 --port ${toString backendPort} --alias qwen4-35b-a3b --gpu 0 --max-context 131072 --max-running 1 --kv int8 --ple-io direct --vision dynamic --health-loading 503"
              );
              ExecStartPost = lib.getExe waitReady;
              TimeoutStartSec = "15min";
              CacheDirectory = "qwen4-basalt";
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

          qwen4-basalt-proxy = {
            description = "${modelName}: port ${toString port} -> basalt serve";
            bindsTo = [ "qwen4-basalt.service" ];
            after = [ "qwen4-basalt.service" ];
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

        sockets.qwen4-basalt-proxy = {
          description = "${modelName} (API OpenAI/Anthropic, na żądanie)";
          wantedBy = [ "sockets.target" ];
          listenStreams = [ "127.0.0.1:${toString port}" ];
          socketConfig.FlushPending = true;
        };
      };
    };
}
