# Szkielet flake'a (flake-parts + import-tree ./modules): systemy, helper mkHost,
# overlay local-packages, packages.<system>, formatter, pre-commit i devShell.
{ inputs, self, ... }:
{
  systems = [
    "x86_64-linux"
    "aarch64-linux"
  ];

  imports = [
    inputs.flake-parts.flakeModules.modules
    inputs.git-hooks-nix.flakeModule
  ];

  _module.args.mkHost =
    name: system: hostModule:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        self.modules.nixos.options
        self.modules.nixos.site
        self.modules.nixos.base
        self.modules.nixos.tailscale
        self.modules.nixos.ai
        hostModule
        {
          nixpkgs.hostPlatform = system;
          networking.hostName = name;
          my.host.flakeTarget = name;
        }
      ];
    };

  flake.overlays.local-packages = final: _prev: (import ../packages final).local;

  perSystem =
    {
      config,
      lib,
      pkgs,
      system,
      ...
    }:
    let
      pkgSet = import ../packages pkgs;
    in
    {
      _module.args.pkgs = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      packages = lib.filterAttrs (_: lib.meta.availableOn pkgs.stdenv.hostPlatform) pkgSet.local // {
        inherit (pkgSet) flake-update;
      };

      formatter = pkgs.nixfmt-tree;

      pre-commit.settings.hooks = {
        gitleaks.enable = true;
        nixfmt.enable = true;
        statix.enable = true;
        deadnix = {
          enable = true;
          settings.noLambdaPatternNames = true;
        };
      };

      devShells.default = pkgs.mkShell {
        shellHook = config.pre-commit.installationScript;
        packages = config.pre-commit.settings.enabledPackages ++ [
          config.pre-commit.settings.package
          pkgs.jq
          config.packages.flake-update
        ];
      };
    };
}
