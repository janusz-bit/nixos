# Sprzęt laptopa Lenovo LOQ 15IRX10: i5-13450HX (Intel UHD Graphics) + RTX
# 5060 Laptop w PRIME offload (domyślnie iGPU, `nvidia-offload <cmd>` na dGPU),
# otwarty sterownik NVIDIA z runtime PM i Dynamic Boost, raport nixos-facter.
#
# Fakty o GPU są tylko tutaj: moduły desktop-* i gaming-* czytają
# hardware.nvidia.enabled i hardware.nvidia.prime.*, więc stacja bez NVIDII nie
# dostaje buildów CUDA ani ustawień PRIME. Resztę sprzętu (m.in. moduły initrd)
# opisuje facter.json, wygenerowany przez nixos-facter na tej maszynie.
#
# Sprawdzenie: `cat /sys/bus/pci/devices/0000:01:00.0/power/{control,runtime_status}`
# w spoczynku daje auto i suspended (dGPU w D3cold).
{ inputs, self, ... }:
{
  flake.modules.nixos.hardware-LOQ-15IRX10 =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        self.modules.nixos.hardware-lenovo
        self.modules.nixos.hardware-LOQ-15IRX10-thermal
        # Importuje też common-gpu-intel (sterowniki VA-API/OpenCL iGPU).
        inputs.nixos-hardware.nixosModules.common-cpu-intel
        inputs.nixos-hardware.nixosModules.common-gpu-nvidia
        inputs.nixos-hardware.nixosModules.common-pc-laptop
        inputs.nixos-hardware.nixosModules.common-pc-laptop-ssd
      ];

      # Pakiety CUDA nie są w cache.nixos.org i kompilują się lokalnie — tylko
      # dla tej karty (Blackwell, sm_120) zamiast dla całej listy architektur.
      nixpkgs.config.cudaCapabilities = [ "12.0" ];

      # Włącza sterownik NVIDIA także bez serwera X (Wayland).
      services.xserver.videoDrivers = [ "nvidia" ];

      # Tymczasowe (temporary-fixes.md nr 1): reguły finegrained z nixpkgs
      # włączają runtime PM tylko na ACTION=="bind"; tu dGPU zostawało
      # z power/control = on (domyślne PCI), więc nigdy nie zasypiało (D3cold).
      # Jak 71-nvidia.rules z CachyOS: także przy coldplug ("add"), gdy
      # sterownik jest już zbindowany.
      # Druga reguła: stała nazwa render node'a iGPU (prime.intelBusId) dla
      # KWIN_RENDER_NODES niżej; renderD128/129 zależą od kolejności ładowania
      # sterowników, a ścieżka by-path ma dwukropki, którymi KWin rozdziela listę.
      services.udev.extraRules = lib.mkIf config.hardware.nvidia.powerManagement.finegrained ''
        ACTION=="add|bind", SUBSYSTEM=="pci", DRIVERS=="nvidia", ATTR{vendor}=="0x10de", ATTR{class}=="0x03[0-9]*", TEST=="power/control", ATTR{power/control}="auto"
        SUBSYSTEM=="drm", KERNEL=="renderD*", KERNELS=="0000:00:02.0", SYMLINK+="igpu-render"
      '';

      environment = {
        # Tymczasowe (temporary-fixes.md nr 20): od Plasmy 6.7 GpuManager KWin
        # otwiera render node'y wszystkich GPU i trzyma na dGPU kontekst EGL/Vulkan
        # (`nvidia-smi`: kwin_wayland C+G 7 MiB), więc runtime_usage stoi na 1 i
        # dGPU nie zasypia mimo działającego RTD3. Tylko render node iGPU; węzły
        # KMS obu kart KWin otwiera dalej (KWIN_DRM_DEVICES nieustawione), ale
        # ekranu na wyjściu dGPU (HDMI) z tym ograniczeniem nie sprawdzano.
        sessionVariables.KWIN_RENDER_NODES = lib.mkIf (
          config.hardware.nvidia.powerManagement.finegrained && config.customBot.kwinIgpuRenderOnly
        ) "/dev/igpu-render";

        # Nakładka na `nvidia-offload` z nixpkgs (hiPrio wygrywa ze skryptem
        # modułu nvidia): wyłącza VK_LAYER_MESA_device_select, która stoi nad
        # VK_LAYER_NV_optimus, ignoruje __NV_PRIME_RENDER_OFFLOAD i cofa iGPU
        # (domyślne urządzenie Waylanda / boot_vga) na indeks Vulkan 0 (jak
        # w gaming/steam.nix i gaming/gamemode.nix).
        systemPackages = lib.optional config.hardware.nvidia.prime.offload.enableOffloadCmd (
          lib.hiPrio (
            pkgs.writeShellApplication {
              name = config.hardware.nvidia.prime.offload.offloadCmdMainProgram;
              text = ''
                export __NV_PRIME_RENDER_OFFLOAD=1
                export __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0
                export __GLX_VENDOR_LIBRARY_NAME=nvidia
                export __VK_LAYER_NV_optimus=NVIDIA_only
                export NODEVICE_SELECT=1
                exec "$@"
              '';
            }
          )
        );
      };

      hardware = {
        facter = {
          reportPath = ./facter.json;
          # Facter wstawia do initrd sterowniki wszystkich kart z raportu
          # (i915, nvidia). Załadowany tam nvidia z
          # PreserveVideoMemoryAllocations odmawia zamrożenia przed
          # odtworzeniem obrazu hibernacji (`nv_pmops_freeze [nvidia] returns
          # -5`, `PM: hibernation: resume failed (-5)`), więc wznowienie nigdy
          # się nie udaje. W initrd nie jest potrzebny: panel jest na iGPU, a
          # nvidia-drm i tak ładuje się dopiero w stage 2.
          # Sprawdzenie: `systemctl hibernate` wraca do sesji, a
          # `journalctl -k -b | grep 'PM: hibernation'` nie pokazuje
          # `resume failed`.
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
          # Dynamic Boost (nvidia-powerd) przesuwa budżet mocy z CPU na GPU
          # w grach GPU-bound; bez demona GPU nie dostaje watów wliczonych
          # w maksymalne TGP (`nvidia-smi -q -d POWER` pod obciążeniem: Current
          # Power Limit ponad bazowe TGP). Nie blokuje D3cold (sprawdzone
          # 2026-09-29, także z monitorem na DisplayPort).
          dynamicBoost.enable = true;
          # Tymczasowe (temporary-fixes.md nr 19): na jądrze 7.3 wątek nv-probe
          # działa w pustym roocie (nullfs) i nie otwiera
          # /sys/bus/pci/…/config, więc sterownik < 620.85.02 po cichu wyłącza
          # RTD3 („Runtime D3 status: Not supported” w
          # /proc/driver/nvidia/gpus/0000:01:00.0/power) i dGPU nigdy nie
          # zasypia (~4,5 W w spoczynku). 620.85.02 sprawdza runtime PM bez
          # tego pliku. Warunek nie cofa sterownika, gdy nixpkgs (input
          # nix-cachyos-kernel) dogoni tę wersję.
          package =
            let
              inherit (config.boot.kernelPackages) nvidiaPackages;
            in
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
          # Tryb offload i polecenie nvidia-offload włącza common-gpu-nvidia
          # (nixos-hardware).
          prime.intelBusId = "PCI:0:2:0";
          prime.nvidiaBusId = "PCI:1:0:0";
        };
      };
    };
}
