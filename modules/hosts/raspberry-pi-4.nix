# Host raspberry-pi-4: domowy serwer (RPi 4B, 4 GB RAM, SSD po USB).
# Usługi dostępne spoza LAN wyłącznie w tailnecie (Tailscale Serve).
{ inputs, self, ... }:
{
  flake.nixosConfigurations.raspberry-pi-4 = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      self.nixosModules.default
      inputs.nixos-hardware.nixosModules.raspberry-pi-4
      (
        { config, modulesPath, ... }:
        let
          inherit (config.my) site;
          user = config.my.host.defaultUser;
        in
        {
          imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

          nixpkgs.hostPlatform = "aarch64-linux";
          networking.hostName = "raspberry-pi-4";

          my = {
            host.flakeTarget = "raspberry-pi-4";
            rpi.enable = true;
            hardware.rpi4.enable = true;
            tailscale = {
              enable = true;
              acceptDns = false;
              t3codeLaptopRole = "rpi";
            };
            ai.skills = [
              "babysit-pr"
              "catch-up"
              "cloud-factory"
              "council"
              "file-pr"
              "full-send"
              "full-stop"
              "manual-qa"
              "model-routing"
              "nixos-system"
              "todo-orchestrator"
              "todo-orchestrator-init"
              "todo-orchestrator-status"
              "todo-worker"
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
        }
      )
    ];
  };
}
