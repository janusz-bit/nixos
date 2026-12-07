# Launchery gier spoza Steama: Heroic (Epic/GOG), Lutris, Prism Launcher
# (Minecraft) i ProtonUp-Qt (wersje Protona/Wine dla launcherów).
_: {
  flake.modules.nixos.gaming-launchers =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        heroic
        protonup-qt
        (prismlauncher.override {
          # ffmpeg wymagany przez niektóre mody
          additionalPrograms = [ ffmpeg ];
          jdks = [
            graalvmPackages.graalvm-ce
            zulu17
            zulu
          ];
        })
        lutris
        p7zip # wymagany m.in. przez reshadelinux
      ];
    };
}
