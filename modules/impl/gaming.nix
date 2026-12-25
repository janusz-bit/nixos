# Gry na stacji roboczej (implementacja; opcja: my.gaming.enable w modules/impl/options.nix):
# Steam z Proton-CachyOS (x86-64-v3), GameMode z przełączaniem profilu zasilania
# i zmiennymi NVIDIA PRIME/Proton, wrappery dbdrun i rdr2run oraz The Dark Mod.
{ inputs, ... }:
{
  flake.modules.nixos.gaming =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      systemctl = lib.getExe' config.systemd.package "systemctl";
      nvidiaOn = config.hardware.nvidia.enabled;
      primeEnv = lib.optionals config.hardware.nvidia.prime.offload.enable (
        lib.splitString " " "__NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only __GLX_VENDOR_LIBRARY_NAME=nvidia NODEVICE_SELECT=1 VK_LOADER_DRIVERS_SELECT=nvidia_icd.json"
      );
      # Temporary fix #23: Proton-CachyOS (11.0.20261204) wpisuje w DXVK_NVAPI_DRS_SETTINGS
      # `=latest`, ale dxvk-nvapi wymaga `=render_preset_latest` (inaczej po cichu odrzuca preset).
      # Osobne zmienne DXVK_NVAPI_DRS_* per gra dalej nadpisują ten zestaw.
      dlssDrsEnv = lib.optional nvidiaOn (
        "DXVK_NVAPI_DRS_SETTINGS="
        + lib.concatStringsSep "," [
          "sl_dlss_override=on"
          "ngx_dlss_sr_override=on"
          "ngx_dlss_rr_override=on"
          "ngx_dlss_fg_override=on"
          "ngx_dlss_sr_override_render_preset_selection=render_preset_latest"
          "ngx_dlss_rr_override_render_preset_selection=render_preset_latest"
          "ngx_dlss_fg_override_render_preset_selection=render_preset_latest"
        ]
      );
      # Bez globalnego PROTON_ENABLE_WAYLAND=1: na PRIME (RTX 5060 -> Intel iGPU)
      # winewayland.drv dokłada narzut prezentacji (~1-1.5 ms/kl.); opt-in per gra.
      protonEnv =
        lib.splitString " " "PROTON_ENABLE_NGX_UPDATER=1 PROTON_DLSS_UPGRADE=1 PROTON_XESS_UPGRADE=1"
        ++ [ (if nvidiaOn then "PROTON_FSR4_UPGRADE=0" else "PROTON_FSR4_UPGRADE=1") ]
        ++ dlssDrsEnv;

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

      # Red Dead Redemption 2 (Launch Options: `rdr2run %command%`;
      # preset: `RDR2_DLSS_PRESET=render_preset_m rdr2run %command%`;
      # własna skala np. Ultra Quality 77%: `RDR2_DLSS_SCALE=77 rdr2run %command%`;
      # weryfikacja HUD-em NGX: `PROTON_DLSS_INDICATOR=1 rdr2run %command%`).
      # W grze włącz NVIDIA DLSS (np. Jakość) i ustaw Ostrość DLSS na 0.
      rdr2run = pkgs.writeShellApplication {
        name = "rdr2run";
        text = ''
          export DXVK_NVAPI_DRS_NGX_DLSS_SR_OVERRIDE=on
          export DXVK_NVAPI_DRS_NGX_DLSS_SR_OVERRIDE_RENDER_PRESET_SELECTION="''${RDR2_DLSS_PRESET:-render_preset_latest}"
          if [ -n "''${RDR2_DLSS_SCALE:-}" ]; then
            export DXVK_NVAPI_DRS_NGX_DLSS_SR_MODE=custom
            export DXVK_NVAPI_DRS_NGX_DLSS_SR_OVERRIDE_SCALING_RATIO="$RDR2_DLSS_SCALE"
          else
            export DXVK_NVAPI_DRS_NGX_DLSS_SR_MODE="''${RDR2_DLSS_MODE:-dlaa}"
          fi
          exec ${lib.getExe' pkgs.gamemode "gamemoderun"} "$@"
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
                  start = "${systemctl} --user start gamemode-power.service";
                  end = "${systemctl} --user stop gamemode-power.service";
                };
              };
            };
          };

          # Profil `performance` na czas gry jako blokada (hold), nie `powerprofilesctl set`: `set`
          # kasuje cudze blokady (qwen4-power), a po ostatniej blokadzie wraca profil użytkownika.
          systemd.user.services.gamemode-power = lib.mkIf config.services.power-profiles-daemon.enable {
            description = "GameMode: profil zasilania performance na czas gry";
            partOf = [ "gamemoded.service" ];
            serviceConfig = {
              ExecStart = utils.escapeSystemdExecArgs [
                (lib.getExe config.services.power-profiles-daemon.package)
                "launch"
                "--profile"
                "performance"
                "--reason"
                "GameMode"
                "--appid"
                "gamemode"
                (lib.getExe' pkgs.coreutils "sleep")
                "infinity"
              ];
              # Patrz qwen4-performance.nix.
              KillSignal = "SIGKILL";
              SuccessExitStatus = "SIGKILL";
            };
          };

          boot.kernelModules = [ "ntsync" ];
          users.users.${config.my.host.defaultUser}.extraGroups = [ "gamemode" ];

          environment = {
            sessionVariables.GAMEMODERUNEXEC = lib.concatStringsSep " " ([ "env" ] ++ primeEnv ++ protonEnv);
            systemPackages = [
              pkgs.low-latency-layer
              dbdrun
              rdr2run
              pkgs.thedarkmod
              tdmDesktop
            ];
          };
        })
      ];
    };
}
