# Sesja graficzna: Plasma 6 na Waylandzie z SDDM, bez serwera X (XWayland
# uruchamia KWin, a xkb z desktop/locale.nix działa bez services.xserver.enable).
# KWallet przez PAM konfiguruje moduł plasma6. Do tego obsługa I2C dla DDC/CI
# w PowerDevil (jasność zewnętrznego monitora w trybie SDR) i skrót globalny
# przełączania HDR/WCG (Meta+Shift+H).
#
# Sprawdzenie: `loginctl show-session $XDG_SESSION_ID -p Type` → wayland,
# `ls /dev/i2c-*` (po przełączeniu konfiguracji), `ls /run/current-system/sw/share/kglobalaccel/hdr-toggle.desktop`.
_: {
  flake.modules.nixos.desktop-plasma =
    { lib, pkgs, ... }:
    let
      # Skrót globalny KGlobalAccel (Meta+Shift+H) do szybkiego przełączania
      # HDR i szerokiego gamutu na aktywnym ekranie (praca w SDR vs gry/filmy
      # w HDR bez przeklikiwania Ustawień systemowych). makeDesktopItem sprawdza
      # plik narzędziem desktop-file-validate w czasie budowania.
      hdrToggleShortcut = pkgs.makeDesktopItem {
        name = "hdr-toggle";
        destination = "/share/kglobalaccel";
        desktopName = "Toggle HDR";
        icon = "preferences-desktop-display";
        exec = "${lib.getExe' pkgs.kdePackages.libkscreen "kscreen-doctor"} output.activeOutput.hdrAndWcg.toggle";
        noDisplay = true;
        startupNotify = false;
        extraConfig = {
          X-KDE-GlobalAccel-CommandShortcut = "true";
          X-KDE-Shortcuts = "Meta+Shift+H";
        };
      };
    in
    {
      services = {
        displayManager.sddm = {
          enable = true;
          autoNumlock = true;
        };
        desktopManager.plasma6.enable = true;
      };

      # Ładuje i2c-dev i daje dostęp przez TAG+="uaccess" zalogowanej sesji
      # (bez dopisywania użytkownika do grupy i2c): PowerDevil (libddcutil)
      # steruje dzięki temu jasnością zewnętrznych monitorów w trybie SDR.
      hardware.i2c.enable = true;

      # plasma6 włącza programs.kde-pim, a kmail/kontact/merkuro idą za nim i
      # dociągają cały PIM (~110 MiB); zostaje baza (akonadi, kdepim-runtime).
      programs.kde-pim = {
        kmail = false;
        kontact = false;
        merkuro = false;
      };

      environment = {
        systemPackages = [ hdrToggleShortcut ];
        # Aplikacje Electron/Chromium na Waylandzie (zamiast XWayland).
        sessionVariables.NIXOS_OZONE_WL = "1";
        # Num Lock w sesji Plasmy (0 = włącz); domyślne KDE czyta z /etc/xdg, nie z /etc.
        etc."xdg/kcminputrc".text = ''
          [Keyboard]
          NumLock=0
        '';
      };
    };
}
