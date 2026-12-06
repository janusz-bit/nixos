# Skille i modele agentów AI na laptopie: skille własne (w tym obscura z jej
# programem, nixos-system z faktami o hoście, brulion z brulion-cli,
# claude-usage z limitami subskrypcji Claude), ub-mode, skille projektowania
# UI (web-design-guidelines, ui-ux-pro-max, impeccable z silnikiem tylko dla
# Claude Code), paczka frontend-design oraz lokalny model na GPU:
# Qwen4-35B-A3B w kwantyzacji GSQ-RCO IQ3_S (131072 tokeny) z serwera NInfer
# usługi nixos-qwen4, domyślny model opencode2. Tylko wybór; definicje są
# w modules/ai/.
#
# Sprawdzenie: `nix eval --raw .#nixosConfigurations.nixos.config.environment.etc.\"opencode/opencode.json\".text`.
_: {
  flake.modules.nixos.nixos-ai = _: {
    ai = {
      skills = {
        brulion.enable = true;
        claude-usage.enable = true;
        impeccable.enable = true;
        nixos-system.enable = true;
        obscura.enable = true;
        ub-mode.enable = true;
        ui-ux-pro-max.enable = true;
        web-design-guidelines.enable = true;
      };
      skillPacks = {
        frontend-design.enable = true;
      };
      models = {
        # Port NInfer 8087 jest tylko lokalny (gniazdo na 127.0.0.1), więc nie
        # potrzebuje reguły w firewallu ani tailnetu.
        qwen4-35b-a3b.enable = true;
      };
      opencode.settings = {
        model = "ninfer-qwen4/qwen4-35b-a3b";
        update = "disable";
        share = "disabled";
      };
    };
  };
}
