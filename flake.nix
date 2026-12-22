{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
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
    # Bez follows: pakiety llm-agents są w cache.numtide.com tylko dla własnego nixpkgs.
    llm-agents.url = "github:numtide/llm-agents.nix";
    brulion.url = "github:janusz-bit/brulion?ref=release";
    brulion.inputs.nixpkgs.follows = "nixpkgs";
    claude-plugins-official.url = "github:anthropics/claude-plugins-official";
    claude-plugins-official.flake = false;
    frontend-skill.url = "github:adamholter/frontend-skill";
    frontend-skill.flake = false;
    oppi.url = "github:huggingface/oppi";
    oppi.flake = false;
    ub-mode.url = "github:unclebob/ub-mode";
    ub-mode.flake = false;
    ui-ux-pro-max.url = "github:nextlevelbuilder/ui-ux-pro-max-skill";
    ui-ux-pro-max.flake = false;
    vercel-agent-skills.url = "github:vercel-labs/agent-skills";
    vercel-agent-skills.flake = false;
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
