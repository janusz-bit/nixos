# Sprzęt Lenovo LOQ 15IRX10 (implementacja; opcje: my.hardware.loq.* w options.nix):
# i5-13450HX + RTX 5060 (PRIME offload, otwarty sterownik 620.85.02 dla RTD3 na 7.3,
# KWIN_RENDER_NODES na iGPU), dodatki Lenovo i statyczne limity cieplne (domyślnie
# tryb performance: PL1 85 W, fabryczne TCC 97 °C, bez limitu zegara dGPU).
{ inputs, ... }:
{
  flake.modules.nixos.hardware-loq =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      cfg = config.my.hardware.loq;
      tl = cfg.thermalLimits;
      inherit (config.boot.kernelPackages) nvidiaPackages;

      pl1Uw = toString (tl.cpuPowerLimitWatts * 1000000);
      applyPl1 = pkgs.writeShellApplication {
        name = "apply-package-power-limit";
        text = ''
          for zone in intel-rapl:0 intel-rapl-mmio:0; do
            f="/sys/class/powercap/$zone/constraint_0_power_limit_uw"
            [ -w "$f" ] && { echo ${pl1Uw} > "$f" || echo "apply-package-power-limit: błąd zapisu $zone" >&2; }
          done
        '';
      };
      nvidiaSmi = lib.getExe' config.hardware.nvidia.package.bin "nvidia-smi";
      systemctl = lib.getExe' config.systemd.package "systemctl";
    in
    {
      imports = [
        inputs.nixos-hardware.nixosModules.common-cpu-intel
        inputs.nixos-hardware.nixosModules.common-gpu-nvidia
        inputs.nixos-hardware.nixosModules.common-pc-laptop
        inputs.nixos-hardware.nixosModules.common-pc-laptop-ssd
      ];

      config = lib.mkIf cfg.enable {
        nixpkgs.config.cudaCapabilities = [ "12.0" ];
        boot.kernelModules = [ "ideapad_laptop" ];

        services = {
          xserver.videoDrivers = [ "nvidia" ];
          # thermald --adaptive nadpisuje limity RAPL polityką DPTF/PSVT BIOS-u (tnie PL1 do 35-50 W pod obciążeniem dGPU).
          thermald.enable = !tl.enable;
          power-profiles-daemon.enable = true;
          upower = {
            enable = true;
            percentageLow = 15;
            percentageCritical = 5;
            percentageAction = 3;
          };
          # Ochrona baterii Lenovo, temporary fixes #1 (coldplug PM) i #20 (/dev/igpu-render) oraz limity cieplne.
          udev.extraRules = ''
            ACTION=="add|bind", SUBSYSTEM=="platform", DRIVER=="ideapad_acpi", ATTR{conservation_mode}="1"
          ''
          + lib.optionalString config.hardware.nvidia.powerManagement.finegrained ''
            ACTION=="add|bind", SUBSYSTEM=="pci", DRIVERS=="nvidia", ATTR{vendor}=="0x10de", ATTR{class}=="0x03[0-9]*", TEST=="power/control", ATTR{power/control}="auto"
            SUBSYSTEM=="drm", KERNEL=="renderD*", KERNELS=="0000:00:02.0", SYMLINK+="igpu-render"
          ''
          + lib.optionalString tl.enable ''
            ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:0", ATTR{constraint_0_power_limit_uw}="${pl1Uw}"
            ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl-mmio:0", ATTR{constraint_0_power_limit_uw}="${pl1Uw}"
            ACTION=="add|bind", SUBSYSTEM=="pci", DRIVER=="proc_thermal_pci", ATTR{tcc_offset_degree_celsius}="${toString tl.tccOffsetCelsius}"
            ACTION=="change", SUBSYSTEM=="platform-profile", RUN+="${lib.getExe applyPl1}"
          '';
        };

        environment = {
          # Temporary fix #20: KWin nie trzyma kontekstu na dGPU.
          sessionVariables.KWIN_RENDER_NODES = lib.mkIf (
            config.hardware.nvidia.powerManagement.finegrained && cfg.kwinIgpuRenderOnly
          ) "/dev/igpu-render";

          # Nadpisuje nvidia-offload z nixpkgs o NODEVICE_SELECT=1 i filtr ICD (bez mieszania z Mesą).
          systemPackages = lib.optional config.hardware.nvidia.prime.offload.enableOffloadCmd (
            lib.hiPrio (
              pkgs.writeShellApplication {
                name = config.hardware.nvidia.prime.offload.offloadCmdMainProgram;
                text = ''
                  exec env __NV_PRIME_RENDER_OFFLOAD=1 __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0 \
                    __GLX_VENDOR_LIBRARY_NAME=nvidia __VK_LAYER_NV_optimus=NVIDIA_only \
                    NODEVICE_SELECT=1 VK_LOADER_DRIVERS_SELECT=nvidia_icd.json "$@"
                '';
              }
            )
          );
        };

        hardware = {
          facter = {
            reportPath = ../hardware/facter.json;
            # Bez nvidia w initrd: wczesne ładowanie psuje wznawianie z hibernacji (-5).
            detected.boot.graphics.kernelModules = [ "i915" ];
          };
          graphics = {
            enable = true;
            enable32Bit = true;
          };
          nvidia = {
            powerManagement.enable = true;
            powerManagement.finegrained = lib.mkDefault true;
            open = true;
            dynamicBoost.enable = true;
            # Temporary fix #19: 620.85.02 przywraca RTD3 na jądrze 7.3.
            package =
              if lib.versionOlder nvidiaPackages.latest.version "620.85.02" then
                nvidiaPackages.mkDriver {
                  version = "620.85.02";
                  sha256_64bit = "sha256-fk2KHmkMo9S5vVZQ0ZRQuGTvlw600Kizp038uEOV5TQ=";
                  openSha256 = "sha256-pMAfJikevW482raBJdRBfqMwP9tJemA2znTVJRumPCo=";
                  settingsSha256 = "sha256-FNI2CPrH4Bwde4lHH4jiR8veuZLkz9mzJqnYfRRkMws=";
                  persistencedSha256 = "sha256-VpnStvOPKS7teaUY3enObBuDSaS4F1p71ZyXBV8T8as=";
                }
              else
                nvidiaPackages.latest;
            prime = {
              intelBusId = "PCI:0:2:0";
              nvidiaBusId = "PCI:1:0:0";
            };
          };
        };

        systemd.services.nvidia-clock-limit = lib.mkIf (tl.enable && tl.gpuMaxClockMhz != null) {
          description = "Limit zegara rdzenia dGPU NVIDIA";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-modules-load.service" ];
          startLimitIntervalSec = 120;
          startLimitBurst = 10;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = utils.escapeSystemdExecArgs [
              nvidiaSmi
              "--lock-gpu-clocks=0,${toString tl.gpuMaxClockMhz}"
            ];
            Restart = "on-failure";
            RestartSec = 5;
            LockPersonality = true;
            NoNewPrivileges = true;
            PrivateNetwork = true;
            PrivateTmp = true;
            ProtectClock = true;
            ProtectControlGroups = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectKernelTunables = true;
            ProtectSystem = "strict";
            RestrictNamespaces = true;
            RestrictSUIDSGID = true;
            SystemCallArchitectures = "native";
          };
        };

        powerManagement.resumeCommands = lib.mkIf tl.enable (
          ''
            ${lib.getExe applyPl1}
          ''
          + lib.optionalString (tl.gpuMaxClockMhz != null) ''
            ${systemctl} restart --no-block nvidia-clock-limit.service
          ''
        );
      };
    };
}
