# Deklaracje wszystkich własnych opcji NixOS (`my.*`), scalane w zbiorczym
# module-overlay `modules/impl/default.nix` razem ze stałymi (`site.nix`) i implementacjami.
_: {
  flake.modules.nixos.options =
    { config, lib, ... }:
    let
      inherit (lib) mkOption mkEnableOption types;
    in
    {
      options.my = {
        site = mkOption {
          readOnly = true;
          type = types.submodule (
            { config, ... }:
            {
              options = {
                owner = mkOption { type = types.str; };
                email = mkOption { type = types.str; };
                lan.subnet = mkOption { type = types.str; };
                secretsDir = mkOption { type = types.path; };
                keys = mkOption { type = types.attrsOf (types.attrsOf types.str); };
                tailnet = {
                  domain = mkOption { type = types.str; };
                  laptop = mkOption { type = types.str; };
                  phone = {
                    ipv4 = mkOption { type = types.str; };
                    ipv6 = mkOption { type = types.str; };
                  };
                };
                repo = {
                  name = mkOption { type = types.str; };
                  path = mkOption { type = types.str; };
                  flake = mkOption {
                    type = types.str;
                    default = "github:${config.owner}/${config.repo.name}";
                  };
                };
                users = {
                  laptop = mkOption { type = types.str; };
                  default = mkOption { type = types.str; };
                  nextcloud = mkOption { type = types.str; };
                };
                locale = {
                  timeZone = mkOption { type = types.str; };
                  defaultLocale = mkOption { type = types.str; };
                  keyMap = mkOption { type = types.str; };
                  xkbLayout = mkOption { type = types.str; };
                  wifiRegdom = mkOption { type = types.str; };
                  latitude = mkOption { type = types.float; };
                  longitude = mkOption { type = types.float; };
                };
              };
            }
          );
        };

        host = {
          flakeTarget = mkOption { type = types.str; };
          defaultUser = mkOption {
            type = types.str;
            default = config.my.site.users.default;
          };
          triliumMcpUrl = mkOption {
            type = types.nullOr types.str;
            default = null;
          };
        };

        tailscale = {
          enable = mkEnableOption "Tailscale i Tailscale Serve";
          acceptDns = mkOption {
            type = types.bool;
            default = true;
          };
          t3codeLaptopRole = mkOption {
            type = types.nullOr (
              types.enum [
                "laptop"
                "rpi"
              ]
            );
            default = null;
          };
          phoneAllowedTCPPorts = mkOption {
            type = types.listOf types.port;
            default = [ ];
          };
          serve = mkOption {
            type = types.attrsOf (
              types.submodule {
                options = {
                  port = mkOption { type = types.port; };
                  users = mkOption {
                    type = types.nullOr (types.listOf types.str);
                    default = null;
                  };
                };
              }
            );
            default = { };
          };
        };

        desktop.enable = mkEnableOption "stacja robocza";
        gaming.enable = mkEnableOption "gry (Steam, GameMode, The Dark Mod)";
        nvdriver.enable = mkEnableOption "otwarty sterownik jądra NVIDIA w Rust (nvdriver / nvidia_rs)";
        qwen4.enable = mkEnableOption "serwer NInfer Looped Qwen4-35B-A3B na żądanie";
        qwen4Basalt.enable = mkEnableOption "serwer Basalt Qwen4-35B-A3B Abliterated NVFP4 na żądanie";
        rpi.enable = mkEnableOption "usługi serwera Raspberry Pi 4";

        hardware = {
          loq = {
            enable = mkEnableOption "Lenovo LOQ 15IRX10";
            kwinIgpuRenderOnly = mkOption {
              type = types.bool;
              default = true;
            };
            nvidiaDriverWorkaround = mkOption {
              type = types.bool;
              default = true;
            };
            thermalLimits = {
              enable = mkOption {
                type = types.bool;
                default = true;
              };
              cpuPowerLimitWatts = mkOption {
                type = types.ints.between 15 162;
                default = 85;
              };
              tccOffsetCelsius = mkOption {
                type = types.ints.between 0 63;
                default = 3;
              };
              gpuMaxClockMhz = mkOption {
                type = types.nullOr types.ints.positive;
                default = null;
              };
            };
          };
          rpi4.enable = mkEnableOption "Raspberry Pi 4B i wentylator PWM";
        };

        ai = {
          skills = mkOption {
            type = types.listOf types.str;
            default = [ ];
          };
          opencodeModel = mkOption {
            type = types.nullOr types.str;
            default = null;
          };
        };
      };
    };
}
