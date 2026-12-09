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
      installHost = self.nixosConfigurations.nixos;
      hostCfg = installHost.config;
      diskLink = "/run/nixos-install/disk";
      diskoScript =
        (installHost.extendModules {
          modules = [ { disko.devices.disk.main.device = lib.mkForce diskLink; } ];
        }).config.system.build.destroyFormatMount;
      install = pkgs.writeShellApplication {
        name = "install";
        runtimeInputs = with pkgs; [
          coreutils
          efitools
          git
          nixos-install-tools
          sbctl
          util-linux
        ];
        text = ''
          DEFAULT_DISK=${lib.escapeShellArg hostCfg.disko.devices.disk.main.device}
          DISK_LINK=${lib.escapeShellArg diskLink}
          DISKO=${lib.escapeShellArg (lib.getExe' diskoScript "disko-destroy-format-mount")}
          FLAKE=${lib.escapeShellArg "${self}"}
          REPO_URL=${lib.escapeShellArg "https://github.com/${hostCfg.my.site.owner}/${hostCfg.my.site.repo.name}.git"}
          REPO_PATH=${lib.escapeShellArg hostCfg.my.site.repo.path}
          INSTALL_USER=${lib.escapeShellArg hostCfg.my.host.defaultUser}
          INSTALL_GROUP=${lib.escapeShellArg hostCfg.users.users.${hostCfg.my.host.defaultUser}.group}
        ''
        + builtins.readFile ../packages/install.sh;
      };
    in
    {
      _module.args.pkgs = import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      packages =
        lib.filterAttrs (_: lib.meta.availableOn pkgs.stdenv.hostPlatform) pkgSet.local
        // {
          inherit (pkgSet) flake-update;
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          inherit install;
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
