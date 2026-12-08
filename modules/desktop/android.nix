# Android SDK z emulatorem (androidenv z nixpkgs) dla urządzeń T3 Code i pracy
# z aplikacjami na Androida. ANDROID_HOME w sesji wskazuje SDK w sklepie, po
# nim T3 (Settings -> Devices) znajduje emulator i AVD z ~/.android/avd.
#
# SDK z Android Studio (~/Android/Sdk) tu nie działa: emulator to prebuilt
# z Qt/GL/X11, których nie ma na liście nix-ld. androidenv go opakowuje.
# Wersja platformy jest przypięta, bo AVD wskazuje obraz po ścieżce
# system-images/android-<wersja>/… w SDK; po zmianie wersji trzeba utworzyć
# AVD od nowa.
#
# AVD (jednorazowo, stan w $HOME):
#   avdmanager create avd -n Pixel_API_36 -d pixel_7 \
#     -k "system-images;android-36;google_apis_playstore;x86_64"
# Sprawdzenie: `emulator -list-avds`, `ffmpeg -hide_banner -encoders | grep libx264`,
# a w T3 `device_list` pokazuje android.
_: {
  flake.modules.nixos.desktop-android =
    { pkgs, ... }:
    let
      android = pkgs.androidenv.composeAndroidPackages {
        platformVersions = [ "36" ];
        includeEmulator = true;
        includeSystemImages = true;
        systemImageTypes = [ "google_apis_playstore" ];
        abiVersions = [ "x86_64" ];
      };
      sdkRoot = "${android.androidsdk}/libexec/android-sdk";
    in
    {
      nixpkgs.config.android_sdk.accept_license = true;

      environment = {
        systemPackages = [
          android.androidsdk
          # Strumieniowanie obrazu emulatora w T3 Code wymaga ffmpeg z koderem
          # libx264 w PATH (domyślny pakiet ffmpeg w nixpkgs go zawiera).
          pkgs.ffmpeg
        ];
        sessionVariables = {
          ANDROID_HOME = sdkRoot;
          ANDROID_SDK_ROOT = sdkRoot;
        };
      };
    };
}
