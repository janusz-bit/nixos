# Tapety systemowe stacji roboczej: „Captured Motion” (img24.jpg z Windows 11,
# 3840x2401, Studio Taktil) pobierana deklaratywnie przez fetchurl, bez binarek
# w repozytorium. Udostępniona Plasmie 6 w /run/current-system/sw/share/wallpapers/
# jako symlink do pakietu KPackage pod /etc/wallpapers/CapturedMotion/.
#
# Dlaczego /etc/wallpapers z mode = "0644" i symlink w /share/wallpapers zamiast
# pakietu prosto w /nix/store lub nowej ścieżki w XDG_DATA_DIRS:
# - /run/current-system/sw/share jest już w XDG_DATA_DIRS działającej sesji
#   Plasmy, więc nowa tapeta pojawia się w „Konfiguruj pulpit i tapetę” od razu
#   po `update`, bez przelogowania;
# - Plasma 6 (PackageFinder::findSymlinkTarget) rozwiązuje symlinki katalogu
#   tapety i zapisuje wynik w ~/.config/plasma-org.kde.plasma.desktop-appletsrc —
#   dzięki docelowemu katalogowi w /etc/wallpapers/ zapisana ścieżka nie zawiera
#   hasza /nix/store i nie psuje się po bumpie stdenv i GC;
# - KPackage (isInsidePackageDir) odrzuca symlinki plików wskazujące poza
#   katalog pakietu („Path traversal”), więc metadata.json i obraz muszą być
#   zwykłymi plikami w /etc/wallpapers/CapturedMotion/.
#
# Sprawdzenie: `kpackagetool6 --type Wallpaper/Images --list --global | grep CapturedMotion`,
# w Plasmie „Konfiguruj pulpit i tapetę” albo
# `plasma-apply-wallpaperimage /etc/wallpapers/CapturedMotion`.
_: {
  flake.modules.nixos.desktop-wallpapers =
    { lib, pkgs, ... }:
    let
      capturedMotion = pkgs.fetchurl {
        name = "windows11-captured-motion-img24.jpg";
        url = "https://static.wikitide.net/windowswallpaperwiki/e/eb/Img24_%28Windows_11%29.jpg";
        hash = "sha256-/aqimIAXJsqx6aCjbJ3S63WKma1m3dVLiq/Nu7HqtRc=";
      };

      wallpaperSubdir = "wallpapers/CapturedMotion";
      wallpaperDir = "/etc/${wallpaperSubdir}";
      wallpaperImageName = "3840x2401.jpg";

      # Symlink w profilu systemowym wskazuje stały katalog /etc/wallpapers/…:
      # w czasie budowania jest wiszący (cel tworzy aktywacja /etc), ale dzięki
      # temu buildEnv wystawia go od razu w /run/current-system/sw/share/wallpapers/
      # bez ruszania XDG_DATA_DIRS.
      wallpaperProfileLinks = pkgs.runCommandLocal "desktop-wallpapers" { } ''
        mkdir -p "$out/share/wallpapers"
        ln -s ${lib.escapeShellArg wallpaperDir} "$out/share/wallpapers/CapturedMotion"
      '';
    in
    {
      environment = {
        etc = {
          "${wallpaperSubdir}/metadata.json" = {
            mode = "0644";
            text =
              builtins.toJSON {
                KPackageStructure = "Wallpaper/Images";
                KPlugin = {
                  Authors = [
                    { Name = "Studio Taktil"; }
                  ];
                  Id = "CapturedMotion";
                  Name = "Captured Motion";
                };
              }
              + "\n";
          };
          "${wallpaperSubdir}/contents/images/${wallpaperImageName}" = {
            mode = "0644";
            source = capturedMotion;
          };
        };
        pathsToLink = [ "/share/wallpapers" ];
        systemPackages = [ wallpaperProfileLinks ];
      };
    };
}
