# Tapety systemowe stacji roboczej: „Captured Motion” (img24.jpg z Windows 11,
# 3840x2401, Studio Taktil) pobierana deklaratywnie przez fetchurl, bez binarek
# w repozytorium. Udostępniona Plasmie 6 jako pakiet KPackage pod
# /etc/xdg-data/wallpapers/CapturedMotion/ (w XDG_DATA_DIRS) oraz Noctalii jako
# tapeta domyślna i ulubiona w /etc/xdg/noctalia/wallpaper.toml (nie nadpisuje
# wyboru użytkownika w ~/.config/noctalia/ ani settings.toml).
#
# Dlaczego /etc/xdg-data z mode = "0644" zamiast pakietu w systemPackages:
# Plasma 6 (PackageFinder::findSymlinkTarget) rozwiązuje symlinki katalogu
# tapety i zapisuje wynik w ~/.config/plasma-org.kde.plasma.desktop-appletsrc —
# dla /run/current-system/sw/share/wallpapers/ byłaby to ścieżka /nix/store/…,
# która psuje się po bumpie stdenv i GC. Z kolei KPackage (isInsidePackageDir)
# odrzuca symlinki plików wskazujące poza katalog pakietu („Path traversal”),
# więc metadata.json i obraz muszą być zwykłymi plikami w tym samym katalogu.
#
# Sprawdzenie: `ls -la /etc/xdg-data/wallpapers/CapturedMotion/contents/images/`,
# w Plasmie „Konfiguruj pulpit i tapetę” (albo
# `plasma-apply-wallpaperimage /etc/xdg-data/wallpapers/CapturedMotion`),
# w sesji Niri `noctalia config validate /etc/xdg/noctalia/wallpaper.toml`.
_: {
  flake.modules.nixos.desktop-wallpapers =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      capturedMotion = pkgs.fetchurl {
        name = "windows11-captured-motion-img24.jpg";
        url = "https://static.wikitide.net/windowswallpaperwiki/e/eb/Img24_%28Windows_11%29.jpg";
        hash = "sha256-/aqimIAXJsqx6aCjbJ3S63WKma1m3dVLiq/Nu7HqtRc=";
      };

      wallpaperSubdir = "xdg-data/wallpapers/CapturedMotion";
      wallpaperImageName = "3840x2401.jpg";
      wallpaperImage = "/etc/${wallpaperSubdir}/contents/images/${wallpaperImageName}";

      noctaliaWallpaperRaw = (pkgs.formats.toml { }).generate "noctalia-wallpaper-raw.toml" {
        wallpaper = {
          default.path = wallpaperImage;
          favorite = [
            { path = wallpaperImage; }
          ];
        };
      };

      noctaliaWallpaper =
        pkgs.runCommand "noctalia-wallpaper.toml"
          {
            nativeBuildInputs = [ config.programs.noctalia.package ];
            src = noctaliaWallpaperRaw;
          }
          ''
            cp "$src" "$out"
            noctalia config validate "$out"
          '';
    in
    lib.mkMerge [
      {
        environment = {
          etc = {
            "${wallpaperSubdir}/metadata.json" = {
              mode = "0644";
              text =
                builtins.toJSON {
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
          sessionVariables.XDG_DATA_DIRS = [ "/etc/xdg-data" ];
        };
      }

      (lib.mkIf config.programs.noctalia.enable {
        environment.etc."xdg/noctalia/wallpaper.toml".source = noctaliaWallpaper;
      })
    ];
}
