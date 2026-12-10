# Host raspberry-pi-4: domowy serwer (RPi 4B, 4 GB RAM, SSD po USB).
# Usługi dostępne spoza LAN wyłącznie w tailnecie (Tailscale Serve).
{ mkHost, self, ... }:
{
  flake.nixosConfigurations.raspberry-pi-4 =
    mkHost "raspberry-pi-4" "aarch64-linux"
      self.modules.nixos.host-rpi4;

  flake.modules.nixos.host-rpi4 =
    { config, modulesPath, ... }:
    let
      inherit (config.my) site;
      user = config.my.host.defaultUser;
    in
    {
      imports = [
        (modulesPath + "/installer/scan/not-detected.nix")
        self.modules.nixos.rpi
        self.modules.nixos.hardware-rpi4
      ];

      my = {
        rpi.enable = true;
        hardware.rpi4.enable = true;
        tailscale = {
          enable = true;
          acceptDns = false;
          t3codeLaptopRole = "rpi";
        };
        ai.skills = [
          "manual-qa"
          "nixos-system"
          "ub-mode"
          "wait-for-device"
        ];
      };

      system.stateVersion = "26.05";
      time.timeZone = site.locale.timeZone;

      boot.initrd.availableKernelModules = [
        "xhci_pci"
        "uas"
      ];
      fileSystems."/" = {
        device = "/dev/disk/by-uuid/44444444-4444-4444-8888-888888888888";
        fsType = "ext4";
      };

      users.users = {
        ${user} = {
          initialPassword = user;
          isNormalUser = true;
          description = user;
          extraGroups = [
            "networkmanager"
            "wheel"
          ];
          openssh.authorizedKeys.keys = [
            site.keys.hosts.nixos
            site.keys.hosts.raspberry-pi-4
            site.keys.users.phone
          ];
        };
        root.openssh.authorizedKeys.keys = [ site.keys.users.janusz-bit ];
      };
    };
}
