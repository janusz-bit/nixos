# The Dark Mod (FHS): uruchamia grę z ~/Games/darkmod lub oficjalny instalator.
# Aktualizacja hasha instalatora: `nix-update -F thedarkmod --version=skip`.
{ lib, pkgs }:
pkgs.buildFHSEnv (
  finalAttrs:
  let
    targetPkgs =
      p: with p; [
        alsa-lib
        libGL
        libx11
        libxcursor
        libxext
        libxi
        libxinerama
        libxrandr
        libxrender
        libxxf86vm
        stdenv.cc.cc.lib
      ];

    launcher = pkgs.writeShellApplication {
      name = "thedarkmod-launcher";
      text = ''
        game_dir="$HOME/Games/darkmod"
        mkdir -p "$game_dir" && cd "$game_dir"
        if [[ $1 == game && -x ./thedarkmod.x64 ]]; then shift; exec ./thedarkmod.x64 "$@"; fi
        shift
        [[ -x ./tdm_installer.linux64 ]] || install -m755 ${finalAttrs.src}/tdm_installer.linux64 ./tdm_installer.linux64
        exec ./tdm_installer.linux64 "$@"
      '';
    };

    icons =
      pkgs.runCommand "thedarkmod-icons"
        {
          nativeBuildInputs = [ pkgs.imagemagick ];
          src = pkgs.fetchurl {
            url = "https://raw.githubusercontent.com/stgatilov/darkmod_src/1ebe26440ffbeccb64e9c047c13a4f39e4eae21a/sys/win32/rc/res/darkmod.ico";
            hash = "sha256-D2+o+Uq1/VWEcS1dzDAQzxdlIPYnwbXkjZxqdjZUdi0=";
          };
        }
        ''
          for entry in 10:256 11:48 12:32 13:24 14:16; do
            dir=$out/share/icons/hicolor/''${entry#*:}x''${entry#*:}/apps
            mkdir -p "$dir"
            magick "$src[''${entry%%:*}]" "png32:$dir/thedarkmod.png"
          done
        '';

    tdm-installer = pkgs.buildFHSEnv {
      pname = "tdm-installer";
      inherit (finalAttrs) version;
      inherit targetPkgs;
      runScript = "${lib.getExe launcher} installer";
    };
  in
  {
    pname = "thedarkmod";
    version = "0-unstable-2026-04-26";
    src = pkgs.fetchzip {
      url = "https://update.thedarkmod.com/zipsync/tdm_installer.linux64.zip";
      hash = "sha256-7ILaZZ1woS8B70FRFl0iPjzwqufU3kctMSps9z5Bv+8=";
      stripRoot = false;
    };
    inherit targetPkgs;
    runScript = "${lib.getExe launcher} game";
    extraInstallCommands = ''
      ln -s ${lib.getExe tdm-installer} $out/bin/tdm-installer
      mkdir -p $out/share && ln -s ${icons}/share/icons $out/share/icons
    '';
    meta = {
      description = "Stealth game in the style of Thief, run through its official installer";
      homepage = "https://www.thedarkmod.com/";
      license = lib.licenses.gpl3Plus;
      platforms = [ "x86_64-linux" ];
      mainProgram = "thedarkmod";
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    };
  }
)
