# Runtime Orki (orca-ide z desktop-ai) dla telefonu: aplikacja Orca na
# laptopie nasłuchuje na 0.0.0.0:6768 (domyślny port runtime i parowania),
# a klient na telefonie łączy się z nixos.<tailnet>:6768. Port jest otwarty
# na tailscale0 tylko dla adresów tailnetu telefonu (customTop.tailnet.phone),
# jak sshd w nixos-ssh i agent Brulionu: runtime steruje terminalami
# i agentami na koncie głównym, więc ani LAN, ani reszta tailnetu (także RPi,
# mniej zaufany) do niego nie dochodzi. lockdown zatrzymuje tailscaled, więc
# odcina też to wejście.
#
# 6768 to port domyślny Orki (nie z Nixa); gdy jest zajęty, Orca przechodzi
# na inny i reguła przestaje pasować. Kod parowania musi wskazywać adres
# tailnetu (`orca serve --pairing-address nixos.<tailnet>`), nie adres LAN.
#
# Sprawdzenie: `sudo iptables -S nixos-fw | grep 6768`,
# `sudo ip6tables -S nixos-fw | grep 6768`, `ss -ltnp | grep 6768`.
_: {
  flake.modules.nixos.nixos-orca =
    { config, ... }:
    let
      inherit (config.customTop.tailnet) phone;
      interface = config.services.tailscale.interfaceName;
      rule = cmd: address: ''
        ${cmd} -A nixos-fw -i ${interface} -s ${address} -p tcp --dport 6768 -j nixos-fw-accept
      '';
    in
    {
      # nixos-fw jest czyszczony przy każdym reloadzie firewalla, więc reguły
      # się nie mnożą (jak w nixos-ssh).
      networking.firewall.extraCommands = rule "iptables" phone.ipv4 + rule "ip6tables" phone.ipv6;
    };
}
