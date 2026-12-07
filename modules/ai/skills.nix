# Katalog skilli agentów AI: które skille repozytorium zna (ai.skills) i skąd
# pochodzą paczki skilli z wejść flake'a (ai.skillPacks; frontend-design
# z oficjalnego marketplace'u pluginów Claude Code). Same skille leżą
# w modules/skills/<nazwa>/ (SKILL.md + references/; skill pythonowy też src/
# i pyproject.toml), a skill z własnego repozytorium (ub-mode) albo pojedynczy
# skill z cudzego repozytorium (web-design-guidelines z vercel-labs,
# ui-ux-pro-max, impeccable) w wejściu flake'a; tu tylko wpisy, bez włączania: host wybiera je w swoim ai.nix,
# a ai-harness linkuje wybrane do agentów.
#
# Skrypty ui-ux-pro-max wołają python3 (w jego packages), a launcher
# impeccable jego silnik (impeccableEngine niżej).
#
# Nowy skill: katalog w modules/skills/, wpis w ai.skills niżej (agents, gdy
# działa tylko w jednym agencie; python = true dla skilla pythonowego;
# packages dla programów, które woła) i `ai.skills.<nazwa>.enable = true;`
# w ai.nix hosta. Nowa paczka: wejście `flake = false` w flake.nix +
# `nix flake lock`, wpis w ai.skillPacks i enable; flake-update aktualizuje ją
# z pozostałymi wejściami (jedną: `nix flake update <wejście>`).
#
# Sprawdzenie: `nix eval --json .#nixosConfigurations.<host>.config.environment.etc --apply 'e: builtins.filter (n: builtins.match "(ai-skills|pi/skills|claude-code/.claude/skills|codex/skills|opencode/skills)/.*" n != null) (builtins.attrNames e)'`;
# po aktywacji `/skills` w Claude Code i w Codexie, w opencode2
# `opencode2 api skill.list` dwa razy (pierwsze wywołanie w nowym katalogu
# zwraca pustą listę, zanim serwer wczyta skille).
{ inputs, self, ... }:
{
  flake.modules.nixos.ai-skills =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = config.customBot.defaultUser;
      brulionPackage = inputs.brulion.packages.${pkgs.stdenv.hostPlatform.system}.default;

      # builtins.path kopiuje do sklepu sam katalog skilla. Ścieżka
      # "${self}/…" wskazywałaby wnętrze całego źródła flake'a, więc każda
      # edycja dowolnego pliku repo zmieniałaby /etc i generację systemu;
      # przy cudzym repozytorium całe jego źródło (impeccable ~100 MiB)
      # weszłoby do closure systemu.
      skillDir =
        name: path:
        builtins.path {
          inherit path;
          name = "${name}-skill";
        };
      repoSkill = name: skillDir name "${self}/modules/skills/${name}";

      # Silnik skilla impeccable (statyczna binarka w Ruście z wydań
      # upstreamu). Launcher skilla (scripts/impeccable) szuka go kolejno obok
      # siebie, w ~/.impeccable i na PATH, a dopiero na końcu pobiera go
      # w działaniu do ~/.impeccable; z pakietem na PATH nic nie pobiera
      # (AGENTS.md: kod pobierany w działaniu jest przypięty). Wersja i sumy
      # pochodzą z tego samego wejścia co skill, więc flake-update podnosi je
      # razem, a czytanie plików wejścia to nie IFD. Statyczne linkowanie:
      # bez autoPatchelf. Telemetria i sprawdzanie aktualizacji są domyślnie
      # wyłączone (jak T3 w base-t3code-policy); losowanie kierunku przy nowej
      # pracy (impeccable.style/api/roll) idzie dalej z nagłówkiem
      # X-Impeccable-Telemetry: off.
      impeccableEngine =
        let
          scripts = "${inputs.impeccable}/.claude/skills/impeccable/scripts";
          version = lib.trim (builtins.readFile "${scripts}/VERSION");
          asset =
            {
              x86_64-linux = "impeccable-linux-x64";
              aarch64-linux = "impeccable-linux-arm64";
            }
            .${pkgs.stdenv.hostPlatform.system};
          # Wiersze engine-checksums.txt: "<wersja> <asset> <sha256>".
          checksums = lib.filter (fields: lib.length fields == 3) (
            map (line: lib.filter (field: field != "") (lib.splitString " " line)) (
              lib.splitString "\n" (builtins.readFile "${scripts}/engine-checksums.txt")
            )
          );
          digest = lib.elemAt (lib.findFirst (
            fields: lib.elemAt fields 0 == version && lib.elemAt fields 1 == asset
          ) (throw "impeccable: brak sumy dla ${version} ${asset} w engine-checksums.txt") checksums) 2;
        in
        pkgs.stdenvNoCC.mkDerivation {
          pname = "impeccable-engine";
          inherit version;
          src = pkgs.fetchurl {
            url = "https://github.com/pbakaus/impeccable/releases/download/engine-v${version}/${asset}";
            sha256 = digest;
          };
          dontUnpack = true;
          nativeBuildInputs = [ pkgs.makeWrapper ];
          nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
          doInstallCheck = true;
          installPhase = ''
            runHook preInstall
            install -Dm755 $src $out/libexec/impeccable
            makeWrapper $out/libexec/impeccable $out/bin/impeccable \
              --set-default DO_NOT_TRACK 1 \
              --set-default IMPECCABLE_NO_TELEMETRY 1 \
              --set-default IMPECCABLE_NO_UPDATE_CHECK 1
            runHook postInstall
          '';
          meta = {
            description = "Engine of the impeccable design skill";
            homepage = "https://github.com/pbakaus/impeccable";
            license = lib.licenses.asl20;
            mainProgram = "impeccable";
            platforms = [
              "x86_64-linux"
              "aarch64-linux"
            ];
            sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
          };
        };

      # nixos-system: statyczna treść + sekcja „This host” liczona z config
      # hosta, na którym skill jest wdrożony (laptop i RPi dostają różne
      # fakty, a ręcznie pisane rozjechałyby się z konfiguracją).
      nixosSystemSkill = pkgs.writeTextDir "SKILL.md" (
        builtins.readFile "${self}/modules/skills/nixos-system/SKILL.md" + nixosSystemHostFacts
      );

      nixosSystemHostFacts =
        let
          nixLdLibs = lib.concatMapStringsSep ", " lib.getName config.programs.nix-ld.libraries;
          fact = cond: text: lib.optionalString cond "- ${text}\n";
          servePorts = lib.concatMapStringsSep ", " (
            httpsPort: "${httpsPort}->127.0.0.1:${toString config.customBot.tailscaleServe.${httpsPort}.port}"
          ) (lib.attrNames config.customBot.tailscaleServe);
          tsIface = config.services.tailscale.interfaceName;
          sshOnWholeTailnet =
            config.services.tailscale.enable
            && config.networking.firewall.interfaces ? ${tsIface}
            && lib.any (
              p: lib.elem p config.networking.firewall.interfaces.${tsIface}.allowedTCPPorts
            ) config.services.openssh.ports;
        in
        "\n## This host\n\n"
        + "Generated from the flake at build time (`modules/ai/skills.nix`).\n\n"
        + fact true "Hostname `${config.networking.hostName}`, flake output `nixosConfigurations.${config.customBot.flakeTarget}`, platform `${pkgs.stdenv.hostPlatform.system}`."
        + fact true "NixOS ${config.system.nixos.release}, `system.stateVersion = \"${config.system.stateVersion}\"` (never change it), kernel ${config.boot.kernelPackages.kernel.version}."
        + fact true "Main interactive user: `${user}`."
        + fact config.programs.nix-ld.enable "nix-ld libraries (all a prebuilt binary can find): ${nixLdLibs}."
        + fact config.services.desktopManager.plasma6.enable "Desktop: KDE Plasma 6 on Wayland, no X server (Xwayland only)."
        + fact config.programs.niri.enable "Second session (chosen in SDDM): niri with the Noctalia shell (`noctalia msg --help`); its config `/etc/niri/config.kdl` comes from the flake, `~/.config/niri/config.kdl` overrides it."
        + fact config.hardware.nvidia.prime.offload.enableOffloadCmd "Hybrid GPU (NVIDIA PRIME offload): integrated GPU by default, `nvidia-offload <cmd>` runs a program on the NVIDIA dGPU."
        + fact config.virtualisation.podman.enable "Rootless podman${lib.optionalString config.virtualisation.podman.dockerCompat " (`docker` = podman wrapper)"}; no Docker daemon."
        + fact config.services.ollama.enable "Ollama listens on `${config.services.ollama.host}:${toString config.services.ollama.port}`."
        +
          fact (config.customBot.tailscaleServe != { })
            "Tailscale Serve publishes localhost services to the tailnet (`customBot.tailscaleServe`: ${servePorts}, check with `tailscale serve status`)."
        + fact sshOnWholeTailnet "Server SSH: `sshd` accepts the home LAN (`base-ssh-lan`) and `${tsIface}` (`rpi-ssh`)."
        +
          fact (!sshOnWholeTailnet && config.services.tailscale.enable)
            "SSH on `${tsIface}` is restricted to the phone's tailnet addresses only (`nixos-ssh`); never open port 22 for the whole tailnet."
        + fact pkgs.stdenv.hostPlatform.isAarch64 "Low-power ARM board (`nix.settings.max-jobs = ${toString config.nix.settings.max-jobs}`, `cores = ${toString config.nix.settings.cores}`): avoid local builds and heavy evaluations here.";
    in
    {
      ai.skills = {
        nixos-system.source = nixosSystemSkill;
        # Skill dostarcza sam Brulion w pakiecie, razem z brulion-cli, który
        # opisuje, więc zawsze pasuje do wersji CLI w systemie. Ten sam pakiet
        # instaluje programs.brulion (desktop-brulion), więc nie dochodzi
        # żaden build.
        brulion = {
          source = "${brulionPackage}/share/brulion/agent-skills/brulion";
          packages = [ brulionPackage ];
        };
        # Narzędzia, które skill każe uruchamiać (crapper, dryer, mutator
        # z github.com/unclebob), nie są spakowane; bez nich agent pomija te
        # kroki.
        ub-mode.source = "${inputs.ub-mode}";
        obscura = {
          source = repoSkill "obscura";
          packages = [ pkgs.obscura ];
        };
        web-design-guidelines.source = skillDir "web-design-guidelines" "${inputs.vercel-agent-skills}/skills/web-design-guidelines";
        ui-ux-pro-max = {
          source = skillDir "ui-ux-pro-max" "${inputs.ui-ux-pro-max}/.claude/skills/ui-ux-pro-max";
          packages = [ pkgs.python3 ];
        };
        # Kopia .claude: wersja .agent/ różni się tylko ścieżkami i frontmatterem
        # pod Claude Code.
        impeccable = {
          source = skillDir "impeccable" "${inputs.impeccable}/.claude/skills/impeccable";
          agents = [ "claude-code" ];
          packages = [ impeccableEngine ];
        };
        # Czyta token OAuth Claude Code (~/.claude/.credentials.json), więc ma
        # sens tylko na koncie zalogowanym do subskrypcji Claude; inni agenci
        # też mogą go wołać, bo limity są wspólne dla całego konta.
        claude-usage = {
          source = repoSkill "claude-usage";
          packages = [
            (pkgs.writeShellApplication {
              name = "claude-usage";
              runtimeInputs = with pkgs; [
                curl
                jq
              ];
              text = builtins.readFile ./_claude-usage/claude-usage.sh;
            })
          ];
        };
      };

      ai.skillPacks = {
        frontend-design.source = "${inputs.claude-plugins-official}/plugins/frontend-design/skills";
      };
    };
}
