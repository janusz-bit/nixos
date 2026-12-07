# Aliasy aktualizacji systemu do nixosConfigurations.<customBot.flakeTarget>:
# update* z GitHuba (--refresh), update-local* z klonu w /etc/nixos oraz
# update-my-pkgs (flake-update).
#
# Sprawdzenie: `nix eval --raw .#nixosConfigurations.<host>.config.environment.shellAliases.update-reboot`.
{ lib, ... }:
{
  flake.modules.nixos.base-rebuild =
    { config, ... }:
    let
      inherit (config.customTop.repository) flake path;
      inherit (config.customBot) flakeTarget;
      rebuildArgs =
        mode: flakeRef:
        "${mode} --flake ${flakeRef}#${flakeTarget}" + lib.optionalString (flakeRef == flake) " --refresh";
      # Bez wiodącego `sudo`: nixos-rebuild ewaluuje i pobiera flake jako
      # użytkownik (czyta ~/.config/nix/nix.conf z GITHUB_TOKEN) i podnosi
      # uprawnienia przez --sudo dopiero przy aktywacji.
      userRebuild = mode: flakeRef: "nixos-rebuild ${rebuildArgs mode flakeRef} --sudo";
    in
    {
      environment.shellAliases = {
        update = userRebuild "switch" flake;
        update-boot = userRebuild "boot" flake;
        # Jedno sudo na całość: po długim buildzie osobne `sudo systemctl reboot`
        # pytałoby znowu o hasło (wygasły timestamp) i reboot by nie nastąpił.
        update-reboot = "sudo sh -c 'nixos-rebuild ${rebuildArgs "boot" flake} && systemctl reboot'";
        update-local = userRebuild "switch" path;
        update-local-boot = userRebuild "boot" path;
      };

      programs.fish.shellAliases.update-my-pkgs = "nix run ${path}#flake-update";
    };
}
