# Sprzęt Raspberry Pi 4B (implementacja; opcja: my.hardware.rpi4.enable w modules/impl/options.nix):
# vendorowy kernel z nixos-raspberrypi, wyłączone diody oraz wentylator Waveshare PWM na GPIO 14.
{ inputs, ... }:
{
  flake.modules.nixos.hardware-rpi4 =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      # Temporary fix #18: lgpio używa usuniętych w SWIG >= 4.3 makr Pythona 2.
      fanPython =
        (pkgs.python3.override {
          packageOverrides = _: prev: {
            lgpio = prev.lgpio.overridePythonAttrs {
              postPatch = ''
                substituteInPlace PY_LGPIO/lgpio.i \
                  --replace-fail PyInt_ PyLong_ \
                  --replace-fail PyString_FromString PyUnicode_FromString
              '';
            };
          };
        }).withPackages
          (ps: [ ps.rpi-lgpio ]);
    in
    lib.mkIf config.my.hardware.rpi4.enable {
      assertions = [
        {
          assertion = options.hardware ? raspberry-pi;
          message = "hardware-rpi4: wymaga zaimportowania inputs.nixos-hardware.nixosModules.raspberry-pi-4.";
        }
      ];

      # Cache autora nixos-raspberrypi: ma kernel zbudowany nixpkgs-em tego inputu.
      nix.settings = {
        substituters = [ "https://nixos-raspberrypi.cachix.org" ];
        trusted-public-keys = [
          "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
        ];
      };

      boot = {
        kernelPackages = inputs.nixos-raspberrypi.packages.aarch64-linux.linuxPackages_rpi4;
        initrd.allowMissingModules = true;
      };
      # Temporary fix #14: nixpkgs inputu nixos-raspberrypi nie ma passthru target/buildDTBs.
      system.boot.loader.kernelFile = "Image";
      powerManagement.cpuFreqGovernor = "ondemand";

      hardware = {
        deviceTree.enable = true;
      }
      // lib.optionalAttrs (options.hardware ? raspberry-pi) {
        raspberry-pi."4".leds = {
          eth.disable = true;
          act.disable = true;
          pwr.disable = true;
        };
      };

      systemd = {
        tmpfiles.rules = [
          ''w "/sys/class/leds/mmc0/trigger" - - - - none''
          ''w "/sys/class/leds/mmc0/brightness" - - - - 0''
          ''w "/sys/class/leds/mmc0::/trigger" - - - - none''
          ''w "/sys/class/leds/mmc0::/brightness" - - - - 0''
          ''w "/sys/class/leds/default-on/trigger" - - - - none''
          ''w "/sys/class/leds/default-on/brightness" - - - - 0''
        ];

        services.pwm-fan = {
          description = "Waveshare PWM Fan Control";
          wantedBy = [ "multi-user.target" ];
          # Temporary fix #7: kernel 6.18 nie eksponuje rewizji płytki dla rpi-lgpio.
          environment.RPI_LGPIO_REVISION = "0xc03114";
          serviceConfig = {
            ExecStart = "${fanPython.interpreter} ${./_pwm_fan.py}";
            Restart = "always";
            RestartSec = "10";
            RuntimeDirectory = "pwm-fan";
            WorkingDirectory = "/run/pwm-fan";
            NoNewPrivileges = true;
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
            PrivateNetwork = true;
          };
        };
      };
    };
}
