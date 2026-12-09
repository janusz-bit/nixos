# Helium Browser (fork ungoogled-chromium) z oficjalnego tar.xz (imputnet/helium-linux).
# Biblioteki DT_NEEDED i dlopen() (libpci, libvulkan, VA-API, PipeWire, GTK 3) idą przez
# RUNPATH (dontPatchELF, żeby shrink-rpath ich nie wyciął), bez przeciekania LD_LIBRARY_PATH.
{ lib, pkgs }:
let
  rpath = lib.makeLibraryPath (
    with pkgs;
    [
      alsa-lib
      at-spi2-core
      cairo
      cups
      dbus
      expat
      gcc-unwrapped.lib
      glib
      libgbm
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
      pango
      systemd
      gtk3
      libglvnd
      libpulseaudio
      libva
      pciutils
      pipewire
      speechd-minimal
      vulkan-loader
    ]
  );
in
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "helium";
  version = "0.22.5.1";

  src =
    let
      arch = if pkgs.stdenvNoCC.hostPlatform.isAarch64 then "arm64" else "x86_64";
    in
    pkgs.fetchurl {
      url = "https://github.com/imputnet/helium-linux/releases/download/${finalAttrs.version}/helium-${finalAttrs.version}-${arch}_linux.tar.xz";
      hash =
        {
          x86_64 = "sha256-LVuh4DxNoGHemt8rcUuWerVbewF7N82TCA/bl8ADiIY=";
          arm64 = "sha256-bNfoVY3piOeFFTgjldmQBmtlG9MuyZcE/U/pQTtS6MM=";
        }
        .${arch};
    };

  nativeBuildInputs = [ pkgs.makeWrapper ];
  buildInputs = with pkgs; [
    adwaita-icon-theme
    glib
    gsettings-desktop-schemas
    gtk3
  ];

  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;

  installPhase = ''
    runHook preInstall

    appdir=$out/lib/helium
    mkdir -p $appdir
    cp -a . $appdir
    ln -sf ${lib.getLib pkgs.vulkan-loader}/lib/libvulkan.so.1 $appdir/libvulkan.so.1

    for elf in $appdir/{helium,helium_crashpad_handler,chromedriver}; do
      patchelf --set-interpreter ${pkgs.bintools.dynamicLinker} --set-rpath ${rpath} $elf
    done

    makeWrapper $appdir/helium $out/bin/helium \
      --suffix PATH : ${lib.makeBinPath [ pkgs.xdg-utils ]} \
      --prefix XDG_DATA_DIRS : "$XDG_ICON_DIRS:$GSETTINGS_SCHEMAS_PATH" \
      --set CHROME_WRAPPER helium \
      --set CHROME_VERSION_EXTRA nix

    install -Dm444 $appdir/helium.desktop -t $out/share/applications
    substituteInPlace $out/share/applications/helium.desktop \
      --replace-fail "Exec=helium" "Exec=$out/bin/helium"
    install -Dm444 $appdir/product_logo_256.png $out/share/icons/hicolor/256x256/apps/helium.png

    runHook postInstall
  '';

  nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
  doInstallCheck = true;
  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Private, fast, and honest web browser based on Chromium";
    homepage = "https://helium.computer";
    changelog = "https://github.com/imputnet/helium-linux/releases/tag/${finalAttrs.version}";
    license = with lib.licenses; [
      gpl3Only
      bsd3
    ];
    mainProgram = "helium";
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
