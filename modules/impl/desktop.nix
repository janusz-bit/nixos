# Stacja robocza (implementacja; opcja: my.desktop.enable w modules/impl/options.nix):
# kernel CachyOS, strojenie pamięci/systemd, Plasma 6 (Wayland, HDR, tapeta),
# audio, łączność, locale/GeoClue, drukowanie, przeglądarki, aktywne aplikacje,
# Brulion, OBS, dev/Android i narzędzia AI.
{ inputs, ... }:
{
  flake.modules.nixos.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.my) site;
      user = config.my.host.defaultUser;
      home = config.users.users.${user}.home;
      inherit (pkgs.stdenv.hostPlatform) system;
      inherit (config.hardware.nvidia) prime;
      nvidiaOn = config.hardware.nvidia.enabled;

      # Tapeta Captured Motion (Windows 11) udostępniona Plasmie 6 w /etc/wallpapers i /share/wallpapers.
      capturedMotionDir = pkgs.runCommandLocal "captured-motion-wallpaper" { } ''
        mkdir -p "$out/contents/images"
        cp ${
          (pkgs.formats.json { }).generate "metadata.json" {
            KPackageStructure = "Wallpaper/Images";
            KPlugin = {
              Authors = [ { Name = "Studio Taktil"; } ];
              Id = "CapturedMotion";
              Name = "Captured Motion";
            };
          }
        } "$out/metadata.json"
        ln -s ${
          pkgs.fetchurl {
            name = "windows11-captured-motion-img24.jpg";
            url = "https://static.wikitide.net/windowswallpaperwiki/e/eb/Img24_%28Windows_11%29.jpg";
            hash = "sha256-/aqimIAXJsqx6aCjbJ3S63WKma1m3dVLiq/Nu7HqtRc=";
          }
        } "$out/contents/images/3840x2401.jpg"
      '';
      wallpaperProfileLinks = pkgs.linkFarm "desktop-wallpapers" {
        "share/wallpapers/CapturedMotion" = "/etc/wallpapers/CapturedMotion";
      };

      hdrToggleShortcut = pkgs.makeDesktopItem {
        name = "hdr-toggle";
        destination = "/share/kglobalaccel";
        desktopName = "Toggle HDR";
        icon = "preferences-desktop-display";
        exec = "${lib.getExe' pkgs.kdePackages.libkscreen "kscreen-doctor"} output.activeOutput.hdrAndWcg.toggle";
        noDisplay = true;
        startupNotify = false;
        extraConfig = {
          X-KDE-GlobalAccel-CommandShortcut = "true";
          X-KDE-Shortcuts = "Meta+Shift+H";
        };
      };

      mpvConf = (pkgs.formats.keyValue { }).generate "mpv.conf" {
        vo = "gpu-next";
        gpu-api = "vulkan";
        target-colorspace-hint = "auto";
        hwdec = "auto-safe";
      };

      # Temporary fix #4: ogranicza Zed do ICD Intela, żeby vkCreateInstance nie budził dGPU.
      zed =
        if prime.offload.enable && prime.intelBusId != "" then
          pkgs.symlinkJoin {
            inherit (pkgs.zed-editor) pname version meta;
            paths = [ pkgs.zed-editor ];
            nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
            postBuild = ''
              wrapProgram $out/bin/zeditor --set VK_LOADER_DRIVERS_SELECT ${lib.escapeShellArg "intel_icd*"}
            '';
          }
        else
          pkgs.zed-editor;

      # Temporary fix #26: OBS z cache nie widzi NVENC bez ścieżki sterownika, a `cudaSupport`
      # dodaje tylko RUNPATH i wymusza lokalną kompilację całego OBS.
      obsNvidiaDriver = pkgs.runCommandLocal "obs-nvidia-driver-path" {
        passthru.obsWrapperArguments = [
          "--prefix LD_LIBRARY_PATH : ${pkgs.addDriverRunpath.driverLink}/lib"
        ];
      } "mkdir $out";

      android = pkgs.androidenv.composeAndroidPackages {
        platformVersions = [ "36" ];
        includeEmulator = true;
        includeSystemImages = true;
        systemImageTypes = [ "google_apis_playstore" ];
        abiVersions = [ "x86_64" ];
      };
      sdkRoot = "${android.androidsdk}/libexec/android-sdk";
      piDir = "${home}/.pi";
      oppiExtension = builtins.path {
        name = "oppi.ts";
        path = "${inputs.oppi}/extension/oppi.ts";
      };
      oppi = pkgs.writeShellApplication {
        name = "oppi";
        text = ''
          exec ${lib.getExe pkgs.pi-coding-agent} --extension ${lib.escapeShellArg "${oppiExtension}"} "$@"
        '';
      };
    in
    {
      imports = [ inputs.brulion.nixosModules.default ];

      config = lib.mkIf config.my.desktop.enable {
        nixpkgs = {
          overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
          config.android_sdk.accept_license = true;
        };

        # Cache autora nix-cachyos-kernel: ma kernel z gałęzi release tylko przy
        # overlays.pinned. Moduł nvidia-open dalej buduje się lokalnie.
        nix.settings = {
          # Domyślne auto x 0 to do 16 buildów po 16 wątków (20.12.2026: 23 GiB RAM i 18,6 GiB swapu).
          max-jobs = 4;
          cores = 8;
          substituters = [ "https://cache.lantian.pub/lantian" ];
          trusted-public-keys = [ "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ=" ];
        };

        boot = {
          kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-bore-lto-x86_64-v3;
          kernelParams = [
            "sysctl.vm.mem_profiling=never"
            "zswap.enabled=0"
            "cfg80211.ieee80211_regdom=${site.locale.wifiRegdom}"
          ];
          kernel.sysctl = {
            "vm.swappiness" = 150;
            "vm.page-cluster" = 0;
            "vm.vfs_cache_pressure" = 50;
            "vm.dirty_bytes" = 268435456;
            "vm.dirty_background_bytes" = 67108864;
            "vm.dirty_writeback_centisecs" = 1500;
            "net.core.netdev_max_backlog" = 4096;
            "kernel.nmi_watchdog" = 0;
            "kernel.sysrq" = 244;
          };
          binfmt.emulatedSystems = [ "aarch64-linux" ];
        };

        zramSwap = {
          enable = true;
          priority = 100;
          memoryPercent = 100;
        };

        time.timeZone = site.locale.timeZone;
        i18n.defaultLocale = site.locale.defaultLocale;
        console.keyMap = site.locale.keyMap;
        location = { inherit (site.locale) latitude longitude; };

        networking.networkmanager = {
          enable = true;
          wifi.powersave = false;
          wifi.macAddress = "preserve";
        };

        hardware = {
          i2c.enable = true;
          bluetooth.enable = true;
          enableAllFirmware = true;
          facter.detected.dhcp.enable = false;
          wooting.enable = true;
        };

        security.rtkit.enable = true;

        services = {
          xserver.xkb.layout = site.locale.xkbLayout;
          displayManager.sddm = {
            enable = true;
            autoNumlock = true;
          };
          desktopManager.plasma6.enable = true;
          pipewire = {
            enable = true;
            alsa.enable = true;
            alsa.support32Bit = true;
            pulse.enable = true;
            # Blokuje WebRTC AGC w Electron/Chromium/Steam przed zaniżaniem głośności mikrofonu.
            extraConfig.pipewire-pulse."99-block-agc" = {
              "pulse.rules" = [
                {
                  matches = [
                    { "application.name" = "vesktop"; }
                    { "application.process.binary" = "electron"; }
                    { "application.process.binary" = "helium"; }
                    { "application.process.binary" = "chromium"; }
                    { "application.process.binary" = "steam"; }
                  ];
                  actions.quirks = [ "block-source-volume" ];
                }
              ];
            };
          };
          # Split DNS dla MagicDNS Tailscale (*.ts.net na tailscale0).
          resolved.enable = true;
          # Moduł daje demona (pkgs.mullvad); GUI (pkgs.mullvad-vpn) tylko z gui.enable.
          # Bez mullvad-exclude (binarka setuid-root do split-tunnelingu).
          mullvad-vpn = {
            enable = true;
            gui.enable = true;
            enableExcludeWrapper = false;
          };
          avahi = {
            enable = true;
            nssmdns4 = true;
          };
          geoclue2 = {
            enableStatic = true;
            staticAltitude = 0;
            staticAccuracy = 300000;
          };
          printing = {
            enable = true;
            browsed.enable = false;
            drivers = [
              pkgs.brlaser
              pkgs.splix
            ];
          };
          ollama = {
            enable = true;
            package = lib.mkIf nvidiaOn pkgs.ollama-cuda;
          };
        };

        programs = {
          kde-pim = {
            kmail = false;
            kontact = false;
            merkuro = false;
          };
          brulion = {
            enable = true;
            autostart = true;
          };
          appimage = {
            enable = true;
            binfmt = true;
          };
          firefox = {
            enable = true;
            preferencesStatus = "default";
            preferences."gfx.wayland.hdr" = true;
          };
          chromium = {
            enable = true;
            extensions = [
              "nngceckbapebfimnlniiiahkandclblb" # Bitwarden
              "eimadpbcbfnmbkopoojfekhnkhdbieeh" # Dark Reader
              "cimiefiiaegbelhefglklhhakcgmhkai" # Plasma Integration
              "gebbhagfogifgggkldgodflihgfeippi" # Return YouTube Dislike
            ];
            extraOpts = {
              RestoreOnStartup = 1;
              NativeMessagingUserLevelHosts = false;
            };
          };
          obs-studio = {
            enable = true;
            plugins =
              (with pkgs.obs-studio-plugins; [
                wlrobs
                obs-backgroundremoval
                obs-pipewire-audio-capture
                obs-gstreamer
                obs-vkcapture
              ])
              ++ lib.optional nvidiaOn obsNvidiaDriver;
          };
          fish.interactiveShellInit = ''
            set -g __done_min_cmd_duration 10000
            set -g __done_notification_urgency_level low
            set -x _JAVA_AWT_WM_NONREPARENTING 1
          '';
        };

        environment = {
          pathsToLink = [ "/share/wallpapers" ];
          shellAliases.claude-nixos = "env -C ${site.repo.path} nix develop -c claude";
          sessionVariables = {
            NIXOS_OZONE_WL = "1";
            ANDROID_HOME = sdkRoot;
            ANDROID_SDK_ROOT = sdkRoot;
            PI_TELEMETRY = "0";
            PI_SKIP_VERSION_CHECK = "1";
          };
          etc = {
            "xdg/kcminputrc".text = "[Keyboard]\nNumLock=0\n";
            "mpv/mpv.conf".source = mpvConf;
            "wallpapers/CapturedMotion".source = capturedMotionDir;
            "pi/oppi.ts".source = oppiExtension;
          };
          systemPackages =
            (with pkgs; [
              # Przeglądarki i aplikacje użytkowe
              helium
              ungoogled-chromium
              tor-browser
              vesktop
              easyeffects
              waywallen
              waywallen-kde-plugin
              signal-desktop
              kdePackages.kcalc
              nextcloud-client
              haruna
              mpv
              trilium-desktop
              onlyoffice-desktopeditors
              fishPlugins.done
              # Dev, Android i AI
              android.androidsdk
              ffmpeg
              codex
              claude-code
              nodejs
              (python3.withPackages (ps: [ ps.pip ]))
              pi-coding-agent
              pi-roam
              (llama-cpp.override { cudaSupport = nvidiaOn; })
            ])
            ++ [
              hdrToggleShortcut
              wallpaperProfileLinks
              zed
              oppi
              inputs.llm-agents.packages.${system}.antigravity-cli
              inputs.llm-agents.packages.${system}.opencode2
              inputs.llm-agents.packages.${system}.t3code-desktop
            ]
            ++ lib.optionals nvidiaOn [
              pkgs.basalt
              pkgs.strata
            ];
        };

        systemd = {
          settings.Manager.DefaultTimeoutStopSec = "10s";
          oomd.enableSystemSlice = true;
          # Buildy zlecone demonowi omijają slice agentów (CPUWeight=10) i w system.slice ważą
          # tyle, co cała sesja użytkownika. Osobny slice przejmuje też nadzór oomd z system.slice.
          slices.nix = {
            description = "Nix builds";
            sliceConfig = {
              CPUWeight = 20;
              IOWeight = 20;
              MemoryHigh = "60%";
              ManagedOOMMemoryPressure = "kill";
              ManagedOOMMemoryPressureLimit = "80%";
            };
          };
          services = {
            nix-daemon.serviceConfig.Slice = "nix.slice";
            "user@" = {
              overrideStrategy = "asDropin";
              serviceConfig = {
                ManagedOOMMemoryPressure = "kill";
                ManagedOOMMemoryPressureLimit = "80%";
              };
            };
          };
          user = {
            settings.Manager.DefaultTimeoutStopSec = "10s";
            units = {
              "plasma-kwin_wayland.service" = {
                overrideStrategy = "asDropin";
                text = "[Service]\nManagedOOMPreference=omit\n";
              };
              "plasma-plasmashell.service" = {
                overrideStrategy = "asDropin";
                text = "[Service]\nManagedOOMPreference=avoid\n";
              };
            };
            services = {
              dbus-broker.serviceConfig.ManagedOOMPreference = "omit";
              pipewire.serviceConfig.ManagedOOMPreference = "avoid";
              wireplumber.serviceConfig.ManagedOOMPreference = "avoid";
            };
          };
          tmpfiles.rules = [
            "d ${piDir} 0700 ${user} users - -"
            "d ${piDir}/agent 0700 ${user} users - -"
            "L+ ${piDir}/agent/models.json - - - - /etc/pi/models.json"
            "L ${piDir}/agent/skills - - - - /etc/pi/skills"
          ];
        };
      };
    };
}
