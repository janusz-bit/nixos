# SSH na każdym hoście: sshd tylko z kluczami, bez domyślnego otwierania portu
# w firewallu, root domyślnie bez logowania, agent GnuPG i ssh-askpass.
#
# Wartości z mkDefault nadpisuje raspberry-pi-4: dopuszcza roota kluczem
# ("prohibit-password", to jego ścieżka administracyjna) i wyłącza
# ssh-askpass (headless, x11-ssh-askpass ciągnie zależności X11).
# Port sshd otwierają jawnie moduły dostępu: base-ssh-lan (domowy LAN na RPi),
# rpi-ssh (tailscale0 na RPi) i nixos-ssh (tailscale0 tylko dla telefonu).
#
# Sprawdzenie: `sudo sshd -T | grep -E '^(permitrootlogin|passwordauthentication)'`.
_: {
  flake.modules.nixos.base-ssh =
    { lib, ... }:
    {
      services.openssh = {
        enable = true;
        # Domyślnie zamknięty globalnie: host otwiera port jawnie przez wąską
        # regułę (base-ssh-lan, rpi-ssh, nixos-ssh) zamiast dla całego świata.
        openFirewall = lib.mkDefault false;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = lib.mkDefault "no";
        };
      };

      programs = {
        ssh.enableAskPassword = lib.mkDefault true;
        gnupg.agent.enable = true;
      };
    };
}
