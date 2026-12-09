{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    # NIE ustawiać follows: patche kernela CachyOS i RPi4 są pod ich własny nixpkgs.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/develop";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    git-hooks-nix.url = "github:cachix/git-hooks.nix";
    git-hooks-nix.inputs.nixpkgs.follows = "nixpkgs";
    # Bez follows: pakiety llm-agents budują się pod własny nixpkgs.
    llm-agents.url = "github:numtide/llm-agents.nix";
    brulion.url = "github:janusz-bit/brulion?ref=release";
    brulion.inputs.nixpkgs.follows = "nixpkgs";
    claude-plugins-official.url = "github:anthropics/claude-plugins-official";
    claude-plugins-official.flake = false;
    ub-mode.url = "github:unclebob/ub-mode";
    ub-mode.flake = false;
    ui-ux-pro-max.url = "github:nextlevelbuilder/ui-ux-pro-max-skill";
    ui-ux-pro-max.flake = false;
    vercel-agent-skills.url = "github:vercel-labs/agent-skills";
    vercel-agent-skills.flake = false;
  };

  outputs =
    inputs@{ self, nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      eachSystem =
        f:
        lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import nixpkgs {
              inherit system;
              config.allowUnfree = true;
            };
          }
        );

      mkHost =
        name: system: hostModule:
        lib.nixosSystem {
          specialArgs = { inherit inputs self; };
          modules = [
            ./modules/options.nix
            ./modules/site.nix
            ./modules/impl/base.nix
            ./modules/impl/tailscale.nix
            ./modules/impl/ai.nix
            hostModule
            {
              nixpkgs.hostPlatform = system;
              networking.hostName = name;
              my.host.flakeTarget = name;
            }
          ];
        };

      preCommit = eachSystem (
        { system, ... }:
        inputs.git-hooks-nix.lib.${system}.run {
          src = ./.;
          hooks = {
            gitleaks.enable = true;
            nixfmt.enable = true;
            statix.enable = true;
            deadnix = {
              enable = true;
              settings.noLambdaPatternNames = true;
            };
          };
        }
      );
    in
    {
      overlays.local-packages = final: _prev: (import ./packages final).local;

      nixosConfigurations = {
        nixos = mkHost "nixos" "x86_64-linux" ./modules/hosts/nixos.nix;
        default = self.nixosConfigurations.nixos;
        raspberry-pi-4 = mkHost "raspberry-pi-4" "aarch64-linux" ./modules/hosts/raspberry-pi-4.nix;
      };

      packages = eachSystem (
        { pkgs, ... }:
        let
          set = import ./packages pkgs;
        in
        lib.filterAttrs (_: lib.meta.availableOn pkgs.stdenv.hostPlatform) set.local
        // {
          inherit (set) flake-update;
        }
      );

      formatter = eachSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
      checks = eachSystem ({ system, ... }: { pre-commit = preCommit.${system}; });

      devShells = eachSystem (
        { system, pkgs }:
        {
          default = pkgs.mkShell {
            inherit (preCommit.${system}) shellHook;
            packages = preCommit.${system}.enabledPackages ++ [
              pkgs.jq
              self.packages.${system}.flake-update
            ];
          };
        }
      );
    };
}
