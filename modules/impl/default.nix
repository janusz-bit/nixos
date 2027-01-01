# Zbiorczy moduł-overlay NixOS: scala deklaracje opcji `my.*`, stałe `my.site.*`
# oraz wszystkie implementacje z `modules/impl/` w jedną nakładkę, którą hosty
# importują jedną linią (`self.nixosModules.default` / `self.modules.nixos.default`).
{ self, ... }:
{
  flake = {
    modules.nixos.default = {
      key = "nixos:impl:default";
      imports = [
        self.modules.nixos.options
        self.modules.nixos.site
        self.modules.nixos.base
        self.modules.nixos.tailscale
        self.modules.nixos.ai
        self.modules.nixos.desktop
        self.modules.nixos.pi-roam
        self.modules.nixos.gaming
        self.modules.nixos.qwen4-basalt
        self.modules.nixos.qwen4-performance
        self.modules.nixos.rpi
        self.modules.nixos.hardware-loq
        self.modules.nixos.hardware-rpi4
      ];
    };
    nixosModules.default = self.modules.nixos.default;
  };
}
