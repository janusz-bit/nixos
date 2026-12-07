# Agenci Brulionu z laptopa dla telefonu: aplikacja Brulion (desktop-brulion)
# z włączonym „Udostępnij agentów telefonowi” uruchamia jako użytkownik
# `brulion-cli acp serve --tailscale --port 8790` na adresie tailnetu
# laptopa, a Brulion na telefonie łączy się z http://nixos.<tailnet>:8790.
# Port jest otwarty na tailscale0 tylko dla adresów tailnetu telefonu
# (customTop.tailnet.phone), jak sshd w nixos-ssh: agent to Claude Code
# z powłoką na koncie głównym, a `--tailscale` paruje urządzenia własnego
# loginu tailnetu bez kodu, więc reszta tailnetu (także RPi, mniej zaufany)
# nie może do niego dojść. lockdown zatrzymuje tailscaled, więc odcina też
# to wejście.
#
# Port 8790 to domyślny port udostępniania w ustawieniach aplikacji (nie
# z Nixa); zmiana tam wymaga zmiany tutaj.
#
# Sprawdzenie: `sudo iptables -S nixos-fw | grep 8790`, `ss -ltnp | grep 8790`,
# z telefonu (Tailscale włączony) Brulion Ustawienia -> Rozszerzenia ->
# Agenci AI -> agent „Na nixos” -> Dodaj.
_: {
  flake.modules.nixos.nixos-brulion-agent =
    { config, lib, ... }:
    let
      inherit (config.customTop.tailnet) phone;
      interface = lib.escapeShellArg config.services.tailscale.interfaceName;
      rule = cmd: address: ''
        ${cmd} -A nixos-fw -i ${interface} -s ${lib.escapeShellArg address} -p tcp --dport 8790 -j nixos-fw-accept
      '';
    in
    {
      assertions = [
        {
          assertion = config.services.tailscale.enable;
          message = "nixos-brulion-agent otwiera port 8790 na interfejsie Tailscale: zaimportuj nixos-tailscale.";
        }
        {
          assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
          message = "nixos-brulion-agent dodaje reguły iptables w networking.firewall.extraCommands: wymaga networking.firewall.enable = true bez networking.nftables.enable.";
        }
      ];

      # nixos-fw jest czyszczony przy każdym reloadzie firewalla, więc reguły
      # się nie mnożą (jak w nixos-ssh). Lokalny ruch na adres tailnetu blokuje
      # bezwarunkowo hosts/tailscale.nix (OUTPUT -o lo -d 100.64.0.0/10 REJECT).
      networking.firewall.extraCommands = rule "iptables" phone.ipv4 + rule "ip6tables" phone.ipv6;
    };
}
