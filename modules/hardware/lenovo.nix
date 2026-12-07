# Dodatki dla laptopów Lenovo (IdeaPad/LOQ): sterownik ideapad_laptop,
# thermald, power-profiles-daemon (profile zasilania w Plasmie przez
# platform_profile), progi baterii upower i tryb ochrony baterii przy starcie.
#
# Sprawdzenie: `cat /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode`
# (1), `powerprofilesctl list`, `upower -d`.
_: {
  flake.modules.nixos.hardware-lenovo =
    { lib, ... }:
    {
      boot.kernelModules = [ "ideapad_laptop" ];

      services = {
        # mkDefault: hardware-LOQ-15IRX10-thermal wyłącza thermald bez mkForce.
        thermald.enable = lib.mkDefault true;
        power-profiles-daemon.enable = true;
        upower = {
          enable = true;
          percentageLow = 15;
          percentageCritical = 5;
          percentageAction = 3;
        };
        # Tryb ochrony baterii (ładowanie do 80%); reguła udev zamiast tmpfiles,
        # bo ideapad_acpi może zbindować się po systemd-tmpfiles-setup.
        udev.extraRules = ''
          ACTION=="add|bind", SUBSYSTEM=="platform", DRIVER=="ideapad_acpi", ATTR{conservation_mode}="1"
        '';
      };
    };
}
