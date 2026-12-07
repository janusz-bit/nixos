# SSH tylko z domowego LAN-u (customTop.lan.subnet): reguła iptables zamiast
# openFirewall. Port sshd nie jest otwarty przez IPv6, gdzie router może nie
# filtrować ruchu przychodzącego. RPi otwiera port 22 także na tailscale0
# (rpi-ssh); laptop przyjmuje SSH wyłącznie z telefonu przez tailnet (nixos-ssh).
#
# Sprawdzenie: `sudo iptables -S nixos-fw | grep 'dport 22'` (tylko z LAN-u)
# i `sudo ip6tables -S nixos-fw | grep -c 'dport 22'` (0).
_: {
  flake.modules.nixos.base-ssh-lan =
    { config, lib, ... }:
    let
      subnet = lib.escapeShellArg config.customTop.lan.subnet;
    in
    {
      assertions = [
        {
          assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
          message = "base-ssh-lan dodaje regułę iptables w networking.firewall.extraCommands: wymaga networking.firewall.enable = true bez networking.nftables.enable.";
        }
      ];

      services.openssh.openFirewall = false;
      networking.firewall.extraCommands = lib.concatMapStrings (port: ''
        iptables -A nixos-fw -p tcp -s ${subnet} --dport ${toString port} -j nixos-fw-accept
      '') config.services.openssh.ports;
    };
}
