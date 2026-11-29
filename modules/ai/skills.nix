# Katalog skilli agentów AI: które skille repozytorium zna (ai.skills) i skąd
# pochodzą paczki skilli z wejść flake'a (ai.skillPacks; tstack, czyli
# prowadzenie PR przez review i CI do merge'a przez gh, i frontend-design
# z oficjalnego marketplace'u pluginów Claude Code). Same skille leżą
# w modules/skills/<nazwa>/ (SKILL.md + references/; skill pythonowy też src/
# i pyproject.toml), a skill z własnego repozytorium (ub-mode) w wejściu
# flake'a; tu tylko wpisy, bez włączania: host wybiera je w swoim ai.nix,
# a ai-harness linkuje wybrane do agentów.
#
# pr-wait z babysit-pr woła python3 (desktop-ai), skille tstack także gh
# (base-git); council i sol-loop potrzebują subagentów na modelach innych
# dostawców.
#
# Nowy skill: katalog w modules/skills/, wpis w ai.skills niżej (agents, gdy
# działa tylko w jednym agencie; python = true dla skilla pythonowego;
# packages dla programów, które woła) i `ai.skills.<nazwa>.enable = true;`
# w ai.nix hosta. Nowa paczka: wejście `flake = false` w flake.nix +
# `nix flake lock`, wpis w ai.skillPacks i enable; flake-update aktualizuje ją
# z pozostałymi wejściami (jedną: `nix flake update <wejście>`).
#
# Sprawdzenie: `nix eval --json .#nixosConfigurations.<host>.config.environment.etc --apply 'e: builtins.filter (n: builtins.match "(ai-skills|claude-code/.claude/skills|codex/skills|opencode/skills)/.*" n != null) (builtins.attrNames e)'`;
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
      # edycja dowolnego pliku repo zmieniałaby /etc i generację systemu.
      repoSkill =
        name:
        builtins.path {
          path = "${self}/modules/skills/${name}";
          name = "${name}-skill";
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
            "Server: web services listen on localhost and are published only to the tailnet through Tailscale Serve (`customBot.tailscaleServe`: tailnet HTTPS port -> 127.0.0.1 port, `tailscale serve status`); sshd accepts the home LAN and `tailscale0`."
        + fact pkgs.stdenv.hostPlatform.isAarch64 "Low-power ARM board (`nix.settings.max-jobs = ${toString config.nix.settings.max-jobs}`): avoid local builds and heavy evaluations here.";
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
        tstack.source = "${inputs.tstack}/skills";
        frontend-design.source = "${inputs.claude-plugins-official}/plugins/frontend-design/skills";
      };
    };
}
