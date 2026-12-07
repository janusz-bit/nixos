# SSH na laptopa wyłącznie z telefonu przez tailnet: port sshd otwarty na
# tailscale0 tylko dla adresów tailnetu telefonu (customTop.tailnet.phone),
# a klucz telefonu w authorized_keys konta głównego z `from=` tych samych
# adresów. Reszta tailnetu (także RPi, mniej zaufany) i obce sieci LAN/Wi-Fi
# do sshd laptopa nie dochodzą. lockdown zatrzymuje tailscaled, więc odcina też
# to wejście.
#
# Adresy tailnetu są stałe, dopóki telefon nie zostanie usunięty z tailnetu
# i zalogowany od nowa; wtedy nowe adresy z `tailscale ip <telefon>` wpisać
# w modules/args.nix.
#
# Sprawdzenie: `sudo iptables -S nixos-fw | grep tailscale0`,
# `sudo ip6tables -S nixos-fw | grep tailscale0`, z telefonu (Tailscale
# włączony) `ssh dinosaur@nixos.<tailnet>`.
_: {
  flake.modules.nixos.nixos-ssh =
    { config, lib, ... }:
    let
      inherit (config.customTop) keys;
      inherit (config.customTop.tailnet) phone;
      interface = lib.escapeShellArg config.services.tailscale.interfaceName;
      rule = cmd: address: port: ''
        ${cmd} -A nixos-fw -i ${interface} -s ${lib.escapeShellArg address} -p tcp --dport ${toString port} -j nixos-fw-accept
      '';
    in
    {
      assertions = [
        {
          assertion = config.services.tailscale.enable;
          message = "nixos-ssh otwiera sshd na interfejsie Tailscale: zaimportuj nixos-tailscale.";
        }
        {
          assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
          message = "nixos-ssh dodaje reguły iptables w networking.firewall.extraCommands: wymaga networking.firewall.enable = true bez networking.nftables.enable.";
        }
      ];

      services.openssh.openFirewall = false;

      # nixos-fw jest czyszczony przy każdym reloadzie firewalla, więc reguły
      # się nie mnożą (jak w base-ssh-lan).
      networking.firewall.extraCommands = lib.concatMapStrings (
        port: rule "iptables" phone.ipv4 port + rule "ip6tables" phone.ipv6 port
      ) config.services.openssh.ports;

      users.users.${config.customBot.defaultUser}.openssh.authorizedKeys.keys = [
        ''from="${phone.ipv4},${phone.ipv6}" ${keys.users.phone}''
      ];
    };
}
