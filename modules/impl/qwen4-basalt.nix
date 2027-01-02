# Lokalne modele LLM na żądanie przez Basalt (implementacja; opcja: my.qwen4Basalt.enable
# w modules/impl/options.nix). Gniazdo na 127.0.0.1:8088 uruchamia `basalt serve --config`
# w trybie leniwym (`lazy = true`, `max-loaded-models = 1`) przy pierwszym połączeniu
# i zwalnia GPU po 30 min bezczynności. Jeden router wystawia Swift Qwen4-35B-A3B Heretic
# ML-Fix NVFP4-Q8PLE (+ lekkie aliasy LoRA `-pl`, `-pi`, `-opencode`, `-nixos`) oraz
# OpenUncensored NemoChonk-Nano-95B-A7B MXFP4 (automatyczna podmiana przy zmianie modelu).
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
      serviceName = "Basalt local models (Qwen4-35B-A3B, NemoChonk-Nano-95B)";

      artifactSha256 = "300f369a2616f6a4ca4c0a9f10149e9ec467c0692eb84ebea4ac25b0888469dd";

      artifact = pkgs.fetchurl {
        url = "https://huggingface.co/CreeJee/Swift-Qwen4-35B-A3B-Heretic-Multilingual-Fix-Basalt/resolve/9e87723c6b4a4ba06bcc87e999791ad578fd4cf6/Swift-Qwen4-35B-A3B-Heretic-NVFP4-Q8PLE-Multilingual-Fix.basalt";
        sha256 = artifactSha256;
      };

      # Zweryfikowana paczka MXFP4 zbudowana z v2 wag OpenUncensored/NemoChonk-Nano-95B-A7B-Uncensored
      # (wbudowana wizja Pixtral + drafter MTP + tokenizer Tekken v15).
      nemochonkArtifact = pkgs.fetchurl {
        url = "https://huggingface.co/vwdubb/NemoChonk-Nano-95B-A7B-OpenUncensored-MXFP4-Basalt/resolve/f8879e92d303f6161ab352365a422291682c00b1/NemoChonk-Nano-95B-A7B-OpenUncensored-MXFP4.basalt";
        sha256 = "49231f5308fc7f436fa8d3469e0ad8ed6a515e9786e14c29fffea05f8e2da827";
      };

      polishLora = pkgs.fetchurl {
        url = "https://huggingface.co/KamoDrzewiecki/Qwen4-35B-A3B-Polish-LoRA/resolve/7cbe2c62b32e210faae6b28c23a8b252b9da2989/qwen4-35b-a3b-polish-lora-f16.gguf";
        sha256 = "9e78de8ad02f838bbfd8b7696412623139e052446f433f8ab83b589c4a2efde6";
      };

      piLora = pkgs.linkFarm "qwen4-35b-a3b-pi-adapted" [
        {
          name = "adapter_config.json";
          path = pkgs.fetchurl {
            url = "https://huggingface.co/harness-hub/Qwen4-35B-A3B-pi-adapted/resolve/a611deb0aa902252cea5898bdbef556713887fed/adapter_config.json";
            sha256 = "6a61af19e908ab2faf632ae651ecddf21c7ce5fee0f8f231e322a5b971c7a5ab";
          };
        }
        {
          name = "adapter_model.safetensors";
          path = pkgs.fetchurl {
            url = "https://huggingface.co/harness-hub/Qwen4-35B-A3B-pi-adapted/resolve/a611deb0aa902252cea5898bdbef556713887fed/adapter_model.safetensors";
            sha256 = "5f061474dc444496764d8f69412aba779024b3918b0a2ac1412547e28c6cf482";
          };
        }
      ];

      opencodeLora = pkgs.linkFarm "qwen4-35b-a3b-opencode-adapted" [
        {
          name = "adapter_config.json";
          path = pkgs.fetchurl {
            url = "https://huggingface.co/harness-hub/Qwen4-35B-A3B-opencode-adapted/resolve/2061455faf2a0d76ee08075506418a3b074d443a/adapter_config.json";
            sha256 = "3e189e648261bbbc10beaf49ab8ebd7929da41f4af405554015d9e9be43ae388";
          };
        }
        {
          name = "adapter_model.safetensors";
          path = pkgs.fetchurl {
            url = "https://huggingface.co/harness-hub/Qwen4-35B-A3B-opencode-adapted/resolve/2061455faf2a0d76ee08075506418a3b074d443a/adapter_model.safetensors";
            sha256 = "7c52d8b7a4213495c8c8ab5239a4ca825eea22f9c6ced63d5a3787de930a6e50";
          };
        }
      ];

      nixosLora = pkgs.linkFarm "qwen4-35b-a3b-nixos-lora" [
        {
          name = "adapter_config.json";
          path = pkgs.fetchurl {
            url = "https://huggingface.co/janusz-bit/Qwen4-35B-A3B-NixOS-LoRA/resolve/4517e81f0bc6a5bb26562b2458e4b8de79ef4fb5/adapter_config.json";
            sha256 = "12984450de861840206b9e842fbc0db17aa67febbdba5cab016c785a359c36ae";
          };
        }
        {
          name = "adapter_model.safetensors";
          path = pkgs.fetchurl {
            url = "https://huggingface.co/janusz-bit/Qwen4-35B-A3B-NixOS-LoRA/resolve/4517e81f0bc6a5bb26562b2458e4b8de79ef4fb5/adapter_model.safetensors";
            sha256 = "9b4561cc5abcd676032a4bf8607616f58f16a0ec381d1a9737e8c7d13c003b83";
          };
        }
      ];

      # Qwen4: KV w int8 przy 131072 odzyskuje ~0.007 KLD względem nvfp4 i mieści się w 8 GiB VRAM
      # z zapasem na adaptery LoRA (~200 MiB) i bez stratnego --route-tail-skip 7.
      # NemoChonk-Nano-95B: KV w natywnym fp8 w VRAM (1.08 GiB przy 131K, elastyczne powyżej 32K)
      # oszczędza RAM na ekspertów i unika narzutu PCIe z --kv-resident host; expert-profile-save
      # nie jest jeszcze obsługiwane przez mistral5 w Basalt v0.12.0. Limity klientów
      # (contextWindow, limit.context) w ai.nix muszą odpowiadać max-context.
      basaltConfig = pkgs.writeText "qwen4-basalt.json" (
        builtins.toJSON {
          version = 2;
          server = {
            host = "127.0.0.1";
            port = backendPort;
            lazy = true;
            max-loaded-models = 1;
            health-loading = "503";
            force-call-on-reopen = true;
            totals-file = "/var/cache/qwen4-basalt/totals.json";
          };
          engine = {
            script-filter = "auto";
            answer-room = "auto";
            thinking-max-codeblocks = 8;
          };
          models = [
            {
              alias = "qwen4-35b-a3b";
              model = "${artifact}";
              gpu = "0";
              max-context = 131072;
              max-running = 2;
              kv = "int8";
              ple-io = "direct";
              vision = "dynamic";
              expert-profile-save = "/var/cache/qwen4-basalt/expert-profile-${
                builtins.substring 0 12 artifactSha256
              }.prof";
            }
            {
              alias = "qwen4-35b-a3b-pl";
              base = "qwen4-35b-a3b";
              adapter = {
                file = "${polishLora}";
                scale = 0.65;
              };
            }
            {
              alias = "qwen4-35b-a3b-pi";
              base = "qwen4-35b-a3b";
              adapter = "${piLora}";
            }
            {
              alias = "qwen4-35b-a3b-opencode";
              base = "qwen4-35b-a3b";
              adapter = "${opencodeLora}";
            }
            {
              alias = "qwen4-35b-a3b-nixos";
              base = "qwen4-35b-a3b";
              adapter = "${nixosLora}";
            }
            {
              alias = "nemochonk-nano-95b-a7b-uncensored";
              model = "${nemochonkArtifact}";
              gpu = "0";
              max-context = 131072;
              max-running = 1;
              kv = "fp8";
              vision = "dynamic";
            }
          ];
        }
        + "\n"
      );

      waitReady = pkgs.writeShellApplication {
        name = "qwen4-basalt-wait-ready";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          jq
        ];
        text = ''
          while true; do
            if status=$(curl --fail --silent --max-time 2 \
              ${lib.escapeShellArg "http://127.0.0.1:${toString backendPort}/v1/status"} 2>/dev/null); then
              if jq --exit-status '.startup.state == "ready"' <<<"$status" >/dev/null 2>&1; then
                exec jq --exit-status '(.startup.failed | length) == 0' <<<"$status" >/dev/null 2>&1
              fi
            fi
            kill -0 "$MAINPID" 2>/dev/null || exit 1
            sleep 1
          done
        '';
      };

      basaltGui = pkgs.writeShellApplication {
        name = "basalt-gui";
        runtimeInputs = [ pkgs.helium ];
        text = ''
          target="''${1:-http://127.0.0.1:${toString port}/}"
          if [[ "$target" =~ ^[0-9]+$ ]]; then
            target="http://127.0.0.1:$target/"
          fi
          exec ${lib.getExe pkgs.helium} --app="$target" --class=basalt-gui
        '';
      };

      basaltDesktop = pkgs.makeDesktopItem {
        name = "basalt";
        desktopName = "Basalt";
        genericName = "Local LLM Console";
        comment = "Basalt web console and chat (local models on demand)";
        exec = lib.getExe basaltGui;
        icon = "basalt";
        terminal = false;
        categories = [
          "Development"
          "Utility"
        ];
        startupWMClass = "basalt-gui";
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
    lib.mkIf config.my.qwen4Basalt.enable {
      environment.systemPackages = lib.optionals config.my.desktop.enable [
        basaltGui
        basaltDesktop
      ];

      systemd = {
        services = {
          qwen4-basalt = {
            description = "${serviceName} (basalt serve)";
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
              ExecStart = utils.escapeSystemdExecArgs [
                (lib.getExe pkgs.basalt)
                "serve"
                "--config"
                "${basaltConfig}"
              ];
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
              ];
            };
          };

          qwen4-basalt-proxy = {
            description = "${serviceName}: port ${toString port} -> basalt serve";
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
          description = "${serviceName} (API OpenAI/Anthropic, na żądanie)";
          wantedBy = [ "sockets.target" ];
          listenStreams = [ "127.0.0.1:${toString port}" ];
          socketConfig.FlushPending = true;
        };
      };
    };
}
