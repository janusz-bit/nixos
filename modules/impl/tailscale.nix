# Tailscale, Tailscale Serve i łącze T3 Code RPi -> laptop (implementacja;
# opcje: my.tailscale.* w modules/options.nix).
{ config, lib, ... }:
let
  cfg = config.my.tailscale;
  inherit (config.my) site;
  tailscale = lib.getExe config.services.tailscale.package;
  tsIface = config.services.tailscale.interfaceName;
  setFlags = [ "--netfilter-mode=nodivert" ] ++ lib.optional (!cfg.acceptDns) "--accept-dns=false";
  ipCmds = [
    "iptables"
    "ip6tables"
  ];

  ownerRules = lib.concatLists (
    lib.mapAttrsToList (
      _:
      { port, users }:
      lib.optionals (users != null) (
        map (cmd: {
          inherit cmd;
          rule = lib.concatStringsSep " " (
            [ "OUTPUT -o lo -p tcp --dport ${toString port} -m owner ! --uid-owner root" ]
            ++ map (u: "-m owner ! --uid-owner ${lib.escapeShellArg u}") users
            ++ [ "-j REJECT" ]
          );
        }) ipCmds
      )
    ) cfg.serve
  );
  rpiOutbound = lib.optionals (cfg.t3codeLaptopRole == "rpi") (
    map (cmd: {
      inherit cmd;
      rule = "OUTPUT -o ${lib.escapeShellArg tsIface} -m conntrack --ctstate NEW -m owner ! --uid-owner ${lib.escapeShellArg config.systemd.services.t3code.serviceConfig.User} -j REJECT";
    }) ipCmds
  );
  outputRules =
    ownerRules
    ++ rpiOutbound
    ++ [
      {
        cmd = "iptables";
        rule = "OUTPUT -o lo -d 100.64.0.0/10 -j REJECT";
      }
      {
        cmd = "ip6tables";
        rule = "OUTPUT -o lo -d fd7a:115c:a1e0::/48 -j REJECT";
      }
    ];
  del = { cmd, rule }: "${cmd} -D ${rule} 2>/dev/null || true";

  tsUnit = description: script: {
    inherit description script;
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
  };
in
lib.mkIf cfg.enable {
  assertions = [
    {
      assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
      message = "tailscale: reguły iptables OUTPUT wymagają włączonego firewalla bez nftables.";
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
      extraCommands = lib.concatMapStringsSep "\n" (r: "${del r}\n${r.cmd} -A ${r.rule}") outputRules;
      extraStopCommands = lib.concatMapStringsSep "\n" del outputRules;
    };
  };

  systemd.services = {
    tailscale-prefs = tsUnit "Tailscale: ustawienia po zalogowaniu" ''
      ${tailscale} wait
      ${tailscale} set ${lib.escapeShellArgs setFlags}
    '';

    tailscale-serve = lib.mkIf (cfg.serve != { }) (
      tsUnit "Tailscale Serve: porty HTTPS (my.tailscale.serve)" (
        "${tailscale} wait\n${tailscale} serve reset\n"
        + lib.concatLines (
          lib.mapAttrsToList (
            httpsPort:
            { port, ... }:
            "${tailscale} serve --bg --yes --https=${lib.escapeShellArg httpsPort} http://127.0.0.1:${toString port}"
          ) cfg.serve
        )
      )
    );
  };
}
