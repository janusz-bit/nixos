# Deklaracje wszystkich własnych opcji NixOS (`my.*`), oddzielone od
# implementacji (modules/impl/), stałych (modules/site.nix) i hostów (modules/hosts/).
_: {
  flake.modules.nixos.options =
    { config, lib, ... }:
    let
      inherit (lib) mkOption mkEnableOption types;
      opt = type: default: mkOption { inherit type default; };
      req = type: mkOption { inherit type; };
    in
    {
      options.my = {
        site = mkOption {
          readOnly = true;
          type = types.submodule (
            { config, ... }:
            {
              options = {
                owner = req types.str;
                email = req types.str;
                lan.subnet = req types.str;
                secretsDir = req types.path;
                keys = req (types.attrsOf (types.attrsOf types.str));
                tailnet = {
                  domain = req types.str;
                  laptop = req types.str;
                  phone = {
                    ipv4 = req types.str;
                    ipv6 = req types.str;
                  };
                };
                repo = {
                  name = req types.str;
                  path = req types.str;
                  flake = opt types.str "github:${config.owner}/${config.repo.name}";
                };
                users = {
                  laptop = req types.str;
                  default = req types.str;
                  nextcloud = req types.str;
                };
                locale = {
                  timeZone = req types.str;
                  defaultLocale = req types.str;
                  keyMap = req types.str;
                  xkbLayout = req types.str;
                  wifiRegdom = req types.str;
                  latitude = req types.float;
                  longitude = req types.float;
                };
              };
            }
          );
        };

        host = {
          flakeTarget = req types.str;
          defaultUser = opt types.str config.my.site.users.default;
          triliumMcpUrl = opt (types.nullOr types.str) null;
        };

        tailscale = {
          enable = mkEnableOption "Tailscale i Tailscale Serve";
          acceptDns = opt types.bool true;
          t3codeLaptopRole = opt (types.nullOr (
            types.enum [
              "laptop"
              "rpi"
            ]
          )) null;
          serve = opt (types.attrsOf (
            types.submodule {
              options = {
                port = req types.port;
                users = opt (types.nullOr (types.listOf types.str)) null;
              };
            }
          )) { };
        };

        desktop.enable = mkEnableOption "stacja robocza";
        gaming.enable = mkEnableOption "gry (Steam, GameMode, The Dark Mod)";
        qwen4.enable = mkEnableOption "serwer NInfer Looped Qwen4-35B-A3B na żądanie";
        rpi.enable = mkEnableOption "usługi serwera Raspberry Pi 4";

        hardware = {
          loq = {
            enable = mkEnableOption "Lenovo LOQ 15IRX10";
            kwinIgpuRenderOnly = opt types.bool true;
            thermalLimits = {
              enable = opt types.bool true;
              cpuPowerLimitWatts = opt (types.ints.between 15 162) 60;
              tccOffsetCelsius = opt (types.ints.between 0 63) 10;
              gpuMaxClockMhz = opt (types.nullOr types.ints.positive) 2300;
            };
          };
          rpi4.enable = mkEnableOption "Raspberry Pi 4B i wentylator PWM";
        };

        ai = {
          skills = opt (types.listOf types.str) [ ];
          opencodeModel = opt (types.nullOr types.str) null;
        };
      };
    };
}
