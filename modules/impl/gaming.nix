# Gry na stacji roboczej (implementacja; opcja: my.gaming.enable w modules/impl/options.nix):
# Steam z Proton-CachyOS (x86-64-v3), GameMode z przełączaniem profilu zasilania
# i zmiennymi NVIDIA PRIME/Proton, wrapper dbdrun oraz The Dark Mod.
{ inputs, ... }:
{
  flake.modules.nixos.gaming =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      gamemodePowerProfile = pkgs.writeShellApplication {
        name = "gamemode-power-profile";
        runtimeInputs = [
          pkgs.coreutils
          config.services.power-profiles-daemon.package
        ];
        text = ''
          state="$XDG_RUNTIME_DIR/gamemode-power-profile"
          case "$1" in
            start)
              powerprofilesctl get > "$state"
              powerprofilesctl set performance
              ;;
            end)
              prev=$(cat "$state" 2>/dev/null || true)
              rm -f "$state"
              powerprofilesctl set "''${prev:-balanced}"
              ;;
          esac
        '';
      };

      nvidiaOn = config.hardware.nvidia.enabled;
      primeEnv = lib.optionals config.hardware.nvidia.prime.offload.enable (
        lib.splitString " " "__NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only __GLX_VENDOR_LIBRARY_NAME=nvidia NODEVICE_SELECT=1 VK_LOADER_DRIVERS_SELECT=nvidia_icd.json"
      );
      # Bez globalnego PROTON_ENABLE_WAYLAND=1: na PRIME (RTX 5060 -> Intel iGPU)
      # winewayland.drv dokłada narzut prezentacji (~1-1.5 ms/kl.); opt-in per gra.
      protonEnv =
        lib.splitString " " "PROTON_ENABLE_NGX_UPDATER=1 PROTON_DLSS_UPGRADE=1 PROTON_XESS_UPGRADE=1"
        ++ [ (if nvidiaOn then "PROTON_FSR4_UPGRADE=0" else "PROTON_FSR4_UPGRADE=1") ];

      # Dead by Daylight (Launch Options: `dbdrun %command%`; A/B z DX12: `DBD_DX12=1 dbdrun %command%`).
      # Domyślnie -dx11 (DXVK 3.1.1 + dxvk-low-latency z VK_NV_low_latency2, bez Xid 109);
      # tryb DBD_DX12=1 włącza vkd3d-low-latency + VK_EXT_descriptor_heap i omija VK_NV_raw_access_chains.
      dbdrun = pkgs.writeShellApplication {
        name = "dbdrun";
        text = ''
          export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1
          export __GL_SHADER_DISK_CACHE_SIZE="''${__GL_SHADER_DISK_CACHE_SIZE:-10737418240}"
          if [ "''${DBD_DX12:-0}" = "1" ]; then
            export PROTON_VKD3D_LOWLATENCY="''${PROTON_VKD3D_LOWLATENCY:-1}"
            export VKD3D_CONFIG="''${VKD3D_CONFIG:-descriptor_heap}"
            export VKD3D_DISABLE_EXTENSIONS="''${VKD3D_DISABLE_EXTENSIONS:-VK_NV_raw_access_chains}"
            exec ${lib.getExe' pkgs.gamemode "gamemoderun"} "$@"
          fi
          export PROTON_DXVK_LOWLATENCY="''${PROTON_DXVK_LOWLATENCY:-1}"
          exec ${lib.getExe' pkgs.gamemode "gamemoderun"} "$@" -dx11
        '';
      };

      tdmDesktop = pkgs.makeDesktopItem {
        name = "thedarkmod";
        desktopName = "The Dark Mod";
        comment = "Stealth game in the style of Thief";
        exec = "${lib.getExe' pkgs.gamemode "gamemoderun"} ${lib.getExe pkgs.thedarkmod}";
        icon = "thedarkmod";
        categories = [ "Game" ];
      };
    in
    {
      imports = [ inputs.chaotic.nixosModules.default ];

      config = lib.mkMerge [
        {
          chaotic.nyx = {
            cache.enable = false;
            overlay.enable = lib.mkDefault config.my.gaming.enable;
            registry.enable = lib.mkDefault config.my.gaming.enable;
            nixPath.enable = lib.mkDefault config.my.gaming.enable;
          };
        }
        (lib.mkIf config.my.gaming.enable {
          programs = {
            steam = {
              enable = true;
              package = lib.mkIf config.hardware.nvidia.prime.offload.enable (
                pkgs.steam.override { extraEnv.NODEVICE_SELECT = "1"; }
              );
              protontricks.enable = true;
              remotePlay.openFirewall = true;
              extraCompatPackages = [ pkgs.proton-cachyos-bin_x86_64_v3 ];
            };

            gamemode = {
              enable = true;
              settings = {
                general = {
                  renice = 10;
                  # Wyłącza cofanie governorów do powersave przy obciążeniu iGPU (kompozytor KWin na iGPU).
                  igpu_power_threshold = -1;
                };
                cpu.pin_cores = "yes";
                custom = lib.mkIf config.services.power-profiles-daemon.enable {
                  start = "${lib.getExe gamemodePowerProfile} start";
                  end = "${lib.getExe gamemodePowerProfile} end";
                };
              };
            };
          };

          boot.kernelModules = [ "ntsync" ];
          users.users.${config.my.host.defaultUser}.extraGroups = [ "gamemode" ];

          environment = {
            sessionVariables.GAMEMODERUNEXEC = lib.concatStringsSep " " ([ "env" ] ++ primeEnv ++ protonEnv);
            systemPackages = [
              pkgs.low-latency-layer
              dbdrun
              pkgs.thedarkmod
              tdmDesktop
            ];
          };
        })
      ];
    };
}
