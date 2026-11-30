{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    import-tree.url = "github:vic/import-tree";
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    nixos-wsl.inputs.nixpkgs.follows = "nixpkgs";
    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    # Kernel CachyOS (desktop/kernel.nix); gałąź release = wersje zbudowane
    # przez Hydrę autora, którego cache nie jest używany. NIE ustawiać follows:
    # patche kernela są pod własny nixpkgs tego wejścia.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    # Vendorowy kernel RPi4 (hardware/raspberry-pi-4) z gotowego cache
    # nixos-raspberrypi zamiast kompilacji kernela z nixos-hardware. NIE
    # ustawiać follows: cache ma kernel zbudowany własnym nixpkgs tego wejścia.
    # Gałąź develop: main stoi na starszym kernelu niż nixos-hardware.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/develop";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    git-hooks-nix.url = "github:cachix/git-hooks.nix";
    git-hooks-nix.inputs.nixpkgs.follows = "nixpkgs";
    github-actions-nix.url = "github:synapdeck/github-actions-nix";
    github-actions-nix.inputs.nixpkgs.follows = "nixpkgs";
    # Bez follows: pakiety llm-agents są budowane pod własny nixpkgs (cache
    # numtide nie jest używany, więc kompilują się lokalnie).
    llm-agents.url = "github:numtide/llm-agents.nix";
    # Brulion (własna aplikacja, desktop/brulion.nix), gałąź release: stabilne
    # wydania zamiast rozwoju. follows: brak własnego cache, a to samo Qt co
    # Plasma (wtyczki motywów pasują).
    brulion.url = "github:janusz-bit/brulion?ref=release";
    brulion.inputs.nixpkgs.follows = "nixpkgs";
    # Skille workflow PR Theo Browne'a (full-send, babysit-pr, council, ...).
    # Wejście, nie pakiet lokalny: ai/harness.nix czyta nazwy skilli przez
    # builtins.readDir przy ewaluacji, na wyniku fetchera byłoby to IFD.
    tstack.url = "github:t3dotgg/tstack";
    tstack.flake = false;
    # Oficjalny marketplace pluginów Claude Code; ai.skillPacks bierze z niego
    # tylko katalog skilli pluginu frontend-design. flake = false z tego
    # samego powodu co tstack.
    claude-plugins-official.url = "github:anthropics/claude-plugins-official";
    claude-plugins-official.flake = false;
    # Skill ub-mode Uncle Boba (zasady pisania i zmieniania kodu). Repozytorium
    # to jeden skill z SKILL.md w katalogu głównym, więc wpis w ai.skills, nie
    # paczka; wejście zamiast fetchera, żeby flake-update go aktualizował.
    ub-mode.url = "github:unclebob/ub-mode";
    ub-mode.flake = false;
    # Skille do projektowania UI (ai/skills.nix), każdy jako wpis w ai.skills,
    # bo z tych repozytoriów bierzemy po jednym skillu; wejścia zamiast
    # fetcherów, żeby flake-update je aktualizował. impeccable dostarcza też
    # wersję i sumy kontrolne swojego silnika (pakiet impeccableEngine).
    impeccable.url = "github:pbakaus/impeccable";
    impeccable.flake = false;
    ui-ux-pro-max.url = "github:nextlevelbuilder/ui-ux-pro-max-skill";
    ui-ux-pro-max.flake = false;
    vercel-agent-skills.url = "github:vercel-labs/agent-skills";
    vercel-agent-skills.flake = false;
  };

  # Jedyna lista cache: hosty (customTop.nixConfig), CI i pierwszy rebuild
  # z --accept-flake-config. nixConfig inputów nie jest dziedziczony — ich
  # cache trzeba dopisać tutaj.
  nixConfig = {
    extra-substituters = [
      "https://janusz-bit.cachix.org"
      "https://nixos-raspberrypi.cachix.org"
    ];
    extra-trusted-public-keys = [
      "janusz-bit.cachix.org-1:4stTiufAF02BAXw8HNvYslAmUlPbZPIRhIGht0gSMoo="
      "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
    ];
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
