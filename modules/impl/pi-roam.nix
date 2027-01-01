# Pi Roam na stacji roboczej (opcja: my.desktop.enable): lokalny SearXNG jako
# wyszukiwarka agentów (serwer MCP searxng-mcp z packages/) oraz konfiguracja
# Pi Roam w ~/.config/pi linkowana z /etc/pi (AGENTS.md, mcp.json, skills z ai.nix).
{ lib, ... }:
{
  flake.modules.nixos.pi-roam =
    { config, pkgs, ... }:
    let
      user = config.my.host.defaultUser;
      home = config.users.users.${user}.home;
      piConfig = "${home}/.config/pi";
      searxngPort = 8113;
    in
    {
      config = lib.mkIf config.my.desktop.enable {
        services.searx = {
          enable = true;
          settings = {
            server = {
              port = searxngPort;
              bind_address = "127.0.0.1";
              # Tylko localhost (agent Pi Roam); bez Redis i botdetection.
              limiter = false;
              public_instance = false;
            };
            search.formats = [ "html" "json" ];
          };
        };

        environment.etc = {
          "pi/AGENTS.md".source = ./_pi/AGENTS.md;
          "pi/mcp.json".text = builtins.toJSON {
            mcpServers.searxng = {
              command = "/run/current-system/sw/bin/searxng-mcp";
              description = "Lokalny SearXNG — wyszukiwanie internetowe agentów Pi Roam";
              env.SEARXNG_URL = "http://127.0.0.1:${toString searxngPort}";
              timeout = 30;
            };
          };
        };

        systemd.tmpfiles.rules = [
          "d ${piConfig} 0700 ${user} users - -"
          "L+ ${piConfig}/AGENTS.md - - - - /etc/pi/AGENTS.md"
          "L+ ${piConfig}/mcp.json - - - - /etc/pi/mcp.json"
          "L+ ${piConfig}/skills - - - - /etc/pi/skills"
        ];

        environment.systemPackages = [ pkgs.searxng-mcp ];
      };
    };
}