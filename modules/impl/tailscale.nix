# Tailscale, Tailscale Serve i łącze T3 Code RPi -> laptop (implementacja;
# opcje: my.tailscale.* w modules/impl/options.nix).
_: {
  flake.modules.nixos.tailscale =
    { config, lib, ... }:
    let
      cfg = config.my.tailscale;
      inherit (config.my) site;
      tailscale = lib.getExe config.services.tailscale.package;
      tsIface = config.services.tailscale.interfaceName;
      setFlags = [ "--netfilter-mode=nodivert" ] ++ lib.optional (!cfg.acceptDns) "--accept-dns=false";

      ownerSpecs = lib.concatLists (
        lib.mapAttrsToList (
          _:
          { port, users }:
          lib.optional (users != null) (
            lib.concatStringsSep " " (
              [ "OUTPUT -o lo -p tcp --dport ${toString port} -m owner ! --uid-owner root" ]
              ++ map (u: "-m owner ! --uid-owner ${lib.escapeShellArg u}") users
              ++ [ "-j REJECT" ]
            )
          )
        ) cfg.serve
      );
      rpiSpecs =
        lib.optional (cfg.t3codeLaptopRole == "rpi")
          "OUTPUT -o ${lib.escapeShellArg tsIface} -m conntrack --ctstate NEW -m owner ! --uid-owner ${lib.escapeShellArg config.systemd.services.t3code.serviceConfig.User} -j REJECT";
      v4Rules = ownerSpecs ++ rpiSpecs ++ [ "OUTPUT -o lo -d 100.64.0.0/10 -j REJECT" ];
      v6Rules = ownerSpecs ++ rpiSpecs ++ [ "OUTPUT -o lo -d fd7a:115c:a1e0::/48 -j REJECT" ];
      phoneCommands = lib.concatMapStrings (port: ''
        iptables -A nixos-fw -i ${lib.escapeShellArg tsIface} -s ${lib.escapeShellArg site.tailnet.phone.ipv4} -p tcp --dport ${toString port} -j nixos-fw-accept
        ip6tables -A nixos-fw -i ${lib.escapeShellArg tsIface} -s ${lib.escapeShellArg site.tailnet.phone.ipv6} -p tcp --dport ${toString port} -j nixos-fw-accept
      '') cfg.phoneAllowedTCPPorts;
    in
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = cfg.serve == { } || config.services.tailscale.enable;
            message = "my.tailscale.serve wymaga my.tailscale.enable = true.";
          }
          {
            assertion = cfg.phoneAllowedTCPPorts == [ ] || config.services.tailscale.enable;
            message = "my.tailscale.phoneAllowedTCPPorts wymaga my.tailscale.enable = true.";
          }
        ];
      }
      (lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
            message = "tailscale: reguły iptables wymagają włączonego firewalla bez nftables.";
          }
        ];

        services.tailscale.enable = true;

        my.tailscale.serve."443" = lib.mkIf (cfg.t3codeLaptopRole == "laptop") {
          port = 3773;
          users = [ config.my.host.defaultUser ];
        };

        networking = {
          hosts = lib.mkIf (cfg.t3codeLaptopRole == "rpi") {
            ${site.tailnet.laptop} = [ "nixos.${site.tailnet.domain}" ];
          };
          firewall = {
            extraCommands =
              lib.concatMapStrings (r: ''
                iptables -D ${r} 2>/dev/null || true
                iptables -A ${r}
              '') v4Rules
              + lib.concatMapStrings (r: ''
                ip6tables -D ${r} 2>/dev/null || true
                ip6tables -A ${r}
              '') v6Rules
              + phoneCommands;
            extraStopCommands =
              lib.concatMapStrings (r: "iptables -D ${r} 2>/dev/null || true\n") v4Rules
              + lib.concatMapStrings (r: "ip6tables -D ${r} 2>/dev/null || true\n") v6Rules;
          };
        };

        systemd.services = {
          tailscale-prefs = {
            description = "Tailscale: ustawienia po zalogowaniu";
            wantedBy = [
              "multi-user.target"
              "tailscaled.service"
            ];
            bindsTo = [ "tailscaled.service" ];
            after = [ "tailscaled.service" ];
            serviceConfig = {
              RemainAfterExit = true;
              Restart = "on-failure";
              RestartSec = "1min";
            };
            script = ''
              ${tailscale} wait
              ${tailscale} set ${lib.escapeShellArgs setFlags}
            '';
          };

          tailscale-serve = lib.mkIf (cfg.serve != { }) {
            description = "Tailscale Serve: porty HTTPS (my.tailscale.serve)";
            wantedBy = [
              "multi-user.target"
              "tailscaled.service"
            ];
            bindsTo = [ "tailscaled.service" ];
            after = [ "tailscaled.service" ];
            serviceConfig = {
              RemainAfterExit = true;
              Restart = "on-failure";
              RestartSec = "1min";
            };
            script =
              "${tailscale} wait\n${tailscale} serve reset\n"
              + lib.concatLines (
                lib.mapAttrsToList (
                  httpsPort:
                  { port, ... }:
                  "${tailscale} serve --bg --yes --https=${lib.escapeShellArg httpsPort} http://127.0.0.1:${toString port}"
                ) cfg.serve
              );
          };
        };
      })
    ];
}
