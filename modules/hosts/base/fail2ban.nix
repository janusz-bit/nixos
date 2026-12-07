# fail2ban dla hostów z SSH dostępnym z sieci (nixos: z telefonu przez tailnet,
# raspberry-pi-4: z LAN-u i tailnetu). Celowo bez podsieci LAN w domyślnym
# ignoreIP: RPi (stała sieć domowa) dopisuje customTop.lan.subnet u siebie.
_: {
  flake.modules.nixos.base-fail2ban = _: {
    # Loopback (127.0.0.1/8, ::1 przy networking.enableIPv6) moduł nixpkgs
    # dopisuje do ignoreip sam.
    services.fail2ban = {
      enable = true;
      maxretry = 5;
    };
  };
}
