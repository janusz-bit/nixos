# Gry na stacji roboczej (implementacja; opcja: my.gaming.enable w options.nix):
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

      primeEnv = lib.optionals config.hardware.nvidia.prime.offload.enable (
        lib.splitString " " "__NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only __GLX_VENDOR_LIBRARY_NAME=nvidia NODEVICE_SELECT=1"
      );
      protonEnv = lib.splitString " " "PROTON_ENABLE_WAYLAND=1 PROTON_ENABLE_NGX_UPDATER=1 PROTON_FSR4_UPGRADE=1 PROTON_DLSS_UPGRADE=1 PROTON_XESS_UPGRADE=1";

      # Dead by Daylight (Launch Options: `dbdrun %command%`).
      dbdrun = pkgs.writeShellApplication {
        name = "dbdrun";
        text = ''
          export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1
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

      config = lib.mkIf config.my.gaming.enable {
        chaotic.nyx.cache.enable = false;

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
              general.renice = 10;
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
      };
    };
}
