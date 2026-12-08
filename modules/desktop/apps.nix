# Aplikacje graficzne stacji roboczej (biuro, multimedia, komunikatory,
# grafika, notatki), Flatpak, AppImage, Mullvad VPN, Syncthing i reguły udev
# klawiatury Wooting.
_: {
  flake.modules.nixos.desktop-apps =
    { config, pkgs, ... }:
    let
      user = config.customBot.defaultUser;
      inherit (config.users.users.${user}) home;
      mpvConf = (pkgs.formats.keyValue { }).generate "mpv.conf" {
        # gpu-next + Vulkan + auto przekazuje natywny HDR przez waylandowy
        # protokół wp-color-management-v1 (Haruna z osadzonym libmpv robi
        # tone-mapping HDR -> SDR), bez wymuszania metadanych w trybie SDR.
        vo = "gpu-next";
        gpu-api = "vulkan";
        target-colorspace-hint = "auto";
        hwdec = "auto-safe";
      };
    in
    {
      environment = {
        etc."mpv/mpv.conf".source = mpvConf;
        systemPackages = with pkgs; [
          kdePackages.partitionmanager
          qbittorrent-enhanced
          vesktop
          vlc
          alacritty
          libreoffice-qt
          onlyoffice-desktopeditors
          kdePackages.qrca
          # Dynamiczne tapety (także Wallpaper Engine); pakiety lokalne (local-packages).
          waywallen
          waywallen-kde-plugin
          signal-desktop
          element-desktop
          kdePackages.kcalc
          # gpg-agent dla Kleopatry włącza base-ssh (programs.gnupg.agent).
          kdePackages.kleopatra
          kdePackages.krecorder
          kdePackages.kolourpaint
          pinta
          nextcloud-client
          haruna
          mpv
          kdePackages.elisa
          joplin-desktop
          trilium-desktop
          foliate
          kdePackages.kdenlive
          losange
          freecad-qt6
          fishPlugins.done
          hw-probe
        ];
      };

      # Fix dla okien Javy na kompozytorach Wayland/tiling; wtyczka fish `done`
      # wysyła powiadomienia desktopowe po długich poleceniach.
      programs.fish.interactiveShellInit = ''
        set -g __done_min_cmd_duration 10000
        set -g __done_notification_urgency_level low
        set -x _JAVA_AWT_WM_NONREPARENTING 1
      '';

      services = {
        flatpak.enable = true;

        # Moduł daje demona (pkgs.mullvad); GUI (pkgs.mullvad-vpn) tylko z gui.enable.
        # Bez mullvad-exclude (binarka setuid-root do split-tunnelingu).
        mullvad-vpn = {
          enable = true;
          gui.enable = true;
          enableExcludeWrapper = false;
        };

        syncthing = {
          enable = true;
          inherit user;
          dataDir = "${home}/Sync";
          configDir = "${home}/.config/syncthing";
          openDefaultPorts = true;
        };
      };

      # Syncthing (własne połączenia wychodzące / przekaźniki) i mullvad-daemon
      # (tunel VPN i własne reguły nftables) działają poza portami nixos-fw,
      # więc lockdown (base-lockdown) je zatrzymuje.
      customBot.lockdownServices = [
        "mullvad-daemon"
        "syncthing"
      ];

      programs.appimage = {
        enable = true;
        binfmt = true;
      };

      hardware.wooting.enable = true;
    };
}
