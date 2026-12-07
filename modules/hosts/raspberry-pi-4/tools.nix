# Narzędzia CLI do pracy na serwerze, głównie dla agentów (Claude Code,
# Antigravity, OpenCode 2) i skryptów. micro, htop i uv pochodzą z base,
# git z base-git.
{ inputs, ... }:
{
  flake.modules.nixos.rpi-tools =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        nodejs_22
        ripgrep
        ffmpeg
        python311
        tea # CLI Gitei
        # Z llm-agents razem z t3code (>= 1.5.22 dla `agy usage --json`).
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli
        claude-code
        # Binarka opencode2 (obok opencode v1).
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2
      ];
    };
}
