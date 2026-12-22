# Pakiety hosta nixos, których nie ma w cache.nixos.org i które długo się kompilują.
# Buduje je .github/workflows/laptop-cache.yml i wypycha do janusz-bit.cachix.org,
# skąd pobiera je laptop. Cache jest publiczny: nie dodawać tu pakietów, których
# licencja zabrania redystrybucji (dlatego t3code.unwrapped, bez agentów z wrappera).
{
  inputs,
  lib,
  self,
  ...
}:
{
  flake.hydraJobs.nixos =
    let
      inherit (self.nixosConfigurations.nixos) config pkgs;
      agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
    in
    # Dokładnie te pakiety, które są w systemie (razem z ich override'ami).
    lib.genAttrs
      [
        "brulion-cli"
        "brulion-tauri"
        "llama-cpp"
        "ollama"
        "prime-agent"
        "wrapped-obs-studio"
      ]
      (
        name:
        lib.findFirst (p: lib.getName p == name)
          (throw "ci: brak ${name} w environment.systemPackages hosta nixos")
          config.environment.systemPackages
      )
    // {
      inherit (config.boot.kernelPackages) kernel;
      nvidia-open = config.hardware.nvidia.package.open;
      inherit (pkgs) ninfer;
      inherit (agents) codex;
      t3code = agents.t3code.unwrapped;
    };
}
