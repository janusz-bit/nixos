# Generator workflowów GitHub Actions (github-actions-nix): build toplevelu
# każdego hosta z rejestru, obraz SD RPi, ewaluacja wszystkich hostów i lint
# (pre-commit).
#
# .github/workflows/*.yml to wynik tego pliku: `nix run .#sync-github-actions`
# (też hook pre-commit przy każdym commicie) nadpisuje je i usuwa workflowy,
# których już nie ma. Nowy host w rejestrze nie wymaga zmian tutaj.
#
# Akcje są przypięte do SHA commitów, nie tagów: tag można przesunąć na inny
# kod, a akcje widzą GITHUB_TOKEN.
#
# Sprawdzenie: `nix run .#sync-github-actions && git status --short .github/workflows`
# (pusto = workflowy w repo zgodne z generatorem).
{
  config,
  lib,
  ...
}:
let
  # Rejestr hostów (modules/hosts/registry.nix); perSystem ma własne `config`.
  inherit (config) hosts;
in
{
  perSystem =
    { config, pkgs, ... }:
    let
      # Nowy SHA: `git ls-remote https://github.com/<repo> 'refs/tags/<tag>^{}' 'refs/tags/<tag>'`.
      actions = {
        checkout = "actions/checkout@fbc6f3992d24b796d5a048ff273f7fcc4a7b6c09"; # v5
        installNix = "cachix/install-nix-action@13d8dd58da0234aa297dedd986986ccb8e7f3e24"; # v31
      };

      archToRunner = {
        x86_64-linux = "ubuntu-latest";
        aarch64-linux = "ubuntu-24.04-arm";
      };

      baseSteps = [
        {
          name = "Checkout repository";
          uses = actions.checkout;
        }
        {
          name = "Install Nix";
          uses = actions.installNix;
          with_.extra_nix_config = ''
            experimental-features = nix-command flakes
            access-tokens = github.com=''${{ secrets.GITHUB_TOKEN }}
            build-fallback = true
          '';
        }
      ];

      # Na ubuntu-latest domyślnie zostaje ok. 14–20 GB wolnego dysku — za mało
      # na pełny build hosta nixos (~30 GB wag Qwen4 + kernel + CUDA).
      freeDiskStep = {
        name = "Free disk space";
        run = ''
          sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL
          df -h /
        '';
      };

      mkWorkflow =
        name:
        {
          arch,
          buildTarget ? "nixosConfigurations.${name}.config.system.build.toplevel",
          runName ? "Build ${name} by @\${{ github.actor }}",
          command ? "nix build \".#${buildTarget}\" --show-trace",
          # false: buildy 3-5 h (host nixos) padają głównie na infrastrukturze
          # CI (cache.nixos.org, limity api.github.com), więc ruszają tylko przy
          # PR i ręcznie, nie przy v*.
          tags ? true,
          # Tanie sprawdzenia także na każdy push do master (commity trafiają
          # tam wprost).
          onMaster ? false,
          freeDisk ? false,
        }:
        {
          inherit name runName;
          # Least privilege: buildy tylko czytają repo.
          permissions.contents = "read";
          concurrency = {
            group = "build-${name}-\${{ github.ref }}";
            cancelInProgress = true;
          };
          on = {
            push = lib.mkIf (tags || onMaster) {
              tags = lib.mkIf tags [ "v*" ];
              branches = lib.mkIf onMaster [ "master" ];
            };
            pullRequest.branches = [ "master" ];
            workflowDispatch = { };
          };
          jobs.build = {
            runsOn = archToRunner.${arch};
            steps =
              lib.optional freeDisk freeDiskStep
              ++ baseSteps
              ++ [
                {
                  inherit name;
                  run = command;
                }
              ];
          };
        };
    in
    {
      packages = {
        github-actions = config.githubActions.workflowsDir;

        sync-github-actions = pkgs.writeShellApplication {
          name = "sync-github-actions";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.findutils
          ];
          text = ''
            workflows=${lib.escapeShellArg config.githubActions.workflowsDir}
            echo "Syncing workflows from $workflows to .github/workflows/..."
            mkdir -p .github/workflows
            # Usun stare workflowy, ktore nie sa juz generowane (np. po refactorze),
            # zeby nie zostaly osierocone pliki w .github/workflows/.
            find .github/workflows -name '*.yml' -delete
            cp -f "$workflows"/*.yml .github/workflows/
            chmod +w .github/workflows/*.yml
            echo "Done! Workflows are now in sync."
          '';
        };
      };

      githubActions = {
        enable = true;
        workflows = lib.mapAttrs mkWorkflow (
          lib.mapAttrs (name: host: {
            arch = host.system;
            tags = host.buildOnTags;
            freeDisk = name == "nixos";
          }) hosts
          // {
            raspberry-pi-4-sd-image = {
              arch = "aarch64-linux";
              buildTarget = "packages.aarch64-linux.raspberry-pi-4-sd-image";
            };
            eval = {
              arch = "x86_64-linux";
              runName = "Evaluate hosts by @\${{ github.actor }}";
              onMaster = true;
              command = lib.concatMapStringsSep "\n" (
                host:
                "nix eval --raw .#nixosConfigurations.${host}.config.system.build.toplevel.drvPath --show-trace"
              ) (lib.attrNames hosts);
            };
            lint = {
              arch = "x86_64-linux";
              buildTarget = "checks.x86_64-linux.pre-commit";
              onMaster = true;
            };
          }
        );
      };
    };
}
