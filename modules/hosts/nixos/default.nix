# Host nixos: laptop Lenovo LOQ 15IRX10 (i5-13450HX + RTX 5060, PRIME
# offload) — stacja robocza z Plasmą 6 i grami. Tu tylko wpis rejestru,
# tożsamość (stateVersion, konto) i lista modułów hosta; dysk i rozruch:
# disko.nix, snapper.nix, boot.nix obok.
{ self, ... }:
{
  hosts.nixos = {
    system = "x86_64-linux";
    # Ciężki build (~400 pakietów, 3-5 h) — CI tylko przy PR i ręcznie.
    buildOnTags = false;
    modules = [
      self.modules.nixos.base
      self.modules.nixos.nixos
      self.modules.nixos.hardware-LOQ-15IRX10
    ];
  };

  flake.modules.nixos.nixos =
    { config, ... }:
    let
      user = config.customBot.defaultUser;
    in
    {
      imports = [
        self.modules.nixos.nixos-boot
        self.modules.nixos.nixos-disko
        self.modules.nixos.nixos-snapper
        self.modules.nixos.base-agenix
        self.modules.nixos.base-ssh-lan
        self.modules.nixos.nixos-ssh
        self.modules.nixos.nixos-brulion-agent
        self.modules.nixos.desktop
        self.modules.nixos.gaming
        self.modules.nixos.base-fail2ban
        self.modules.nixos.base-lockdown
        self.modules.nixos.base-t3code-policy
        self.modules.nixos.nixos-ai
        self.modules.nixos.nixos-looped-bonsai
        self.modules.nixos.nixos-inkling-unbound
        self.modules.nixos.nixos-qwen4
        self.modules.nixos.nixos-tailscale
        self.modules.nixos.nixos-t3code-laptop
      ];

      system.stateVersion = "25.11";

      customBot = {
        defaultUser = config.customTop.users.laptop;
        # Desktopowy Trilium (trilium-desktop, ETAPI/MCP na 37840).
        triliumMcpUrl = "http://127.0.0.1:37840/mcp";
      };

      # Hasła początkowe install-system zmienia od razu przy instalacji.
      users.users = {
        ${user} = {
          initialPassword = user;
          isNormalUser = true;
          description = user;
          extraGroups = [
            "networkmanager"
            "wheel"
          ];
        };
        root.initialPassword = "root";
      };
    };

  flake.nixosConfigurations.default = self.nixosConfigurations.nixos;
}
