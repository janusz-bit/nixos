# Skille i modele agentów AI na laptopie: skille własne (w tym obscura z jej
# programem, nixos-system z faktami o hoście, brulion z brulion-cli,
# claude-usage z limitami subskrypcji Claude), ub-mode, skille projektowania
# UI (web-design-guidelines, ui-ux-pro-max, impeccable z silnikiem tylko dla
# Claude Code), paczki tstack i frontend-design oraz lokalne modele na GPU:
# dwa warianty Qwen4-35B-A3B z adapterem pętli (looped i looped OBLITERATED,
# 131072 tokeny) z serwerów NInfer usługi nixos-qwen4; looped jest domyślnym
# modelem opencode2. Tylko wybór; definicje są w modules/ai/.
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
        tstack.enable = true;
      };
      models = {
        # Porty NInfer 8086 i 8087 są tylko lokalne (gniazda na 127.0.0.1),
        # więc nie potrzebują reguły w firewallu ani tailnetu.
        qwen4-35b-a3b-looped.enable = true;
        qwen4-35b-a3b-obliterated-looped.enable = true;
      };
      opencode.settings = {
        model = "ninfer-qwen4-looped/qwen4-35b-a3b-looped";
        update = "disable";
        share = "disabled";
      };
    };
  };
}
