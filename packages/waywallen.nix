# Waywallen — dynamiczne tapety na Waylandzie z wbudowanym pluginem open-wallpaper-engine.
# `version` bumpuje flake-update; `oweVersion` (open-wallpaper-engine) ręcznie.
# Plugin Plasmy: packages/waywallen-kde-plugin.nix.
{ lib, pkgs }:
let
  oweVersion = "0.2.9";
  arch = pkgs.stdenvNoCC.hostPlatform.parsed.cpu.name;
  deps = with pkgs; [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gcc-unwrapped.lib
    glib
    gtk3
    harfbuzz
    libdrm
    libgbm
    libglvnd
    libpulseaudio
    libva
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    lz4
    mesa
    nspr
    nss
    pango
    pipewire
    systemd
    vulkan-loader
    wayland
  ];
in
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "waywallen";
  version = "0.6.3";

  oweSrc = pkgs.fetchurl {
    url = "https://github.com/waywallen/open-wallpaper-engine/releases/download/v${oweVersion}/org.waywallen.open-wallpaper-engine-${oweVersion}-linux-${arch}.zip";
    hash =
      {
        aarch64 = "sha256-wW81CmUsM8W3NPPiHm71XzETlPxQ7+gpzTLwHFSviCc=";
        x86_64 = "sha256-MM/uWgQzIOD7GUtEfMegfexd+KsjgSHy82LI97aCAng=";
      }
      .${arch};
  };

  src = pkgs.fetchurl {
    url = "https://github.com/waywallen/waywallen/releases/download/v${finalAttrs.version}/waywallen-${finalAttrs.version}-${arch}.AppImage";
    hash =
      {
        aarch64 = "sha256-Md8ijp/7iD3qEH0kaDmh12IbIurJxe++aYXXYZ2peEQ=";
        x86_64 = "sha256-FIz/rGp0Tnso59QhrJoGkoOicMpfVlI2WFUUmwDCojg=";
      }
      .${arch};
  };

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  nativeBuildInputs = with pkgs; [
    bintools
    makeWrapper
    squashfsTools
    unzip
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out

    offset=$(LC_ALL=C readelf -h $src | awk '/Start of section headers:/{s=$5} /Size of section headers:/{z=$5} /Number of section headers:/{n=$5} END{if(!s||!z||!n)exit 1; print s+z*n}')
    unsquashfs -q -d appdir -o "$offset" $src

    cp -a appdir/usr $out/
    chmod -R u+w $out
    patchelf --set-interpreter ${pkgs.bintools.dynamicLinker} $out/usr/bin/waywallen

    owePlugin=$out/usr/share/waywallen/plugins/org.waywallen.open-wallpaper-engine
    mkdir -p $owePlugin
    unzip -q $oweSrc -d $owePlugin

    weweb=$owePlugin/lib/weweb
    rm -f $weweb/libvulkan.so.1 $weweb/libvk_swiftshader.so $weweb/vk_swiftshader_icd.json
    ln -s ${lib.getLib pkgs.vulkan-loader}/lib/libvulkan.so.1 $weweb/libvulkan.so.1

    patchelf --add-rpath "${
      lib.makeLibraryPath (
        with pkgs;
        [
          mesa
          vulkan-loader
          wayland
          libglvnd
        ]
      )
    }" $weweb/libcef.so

    mkdir -p $out/share
    cp -a $out/usr/share/applications $out/usr/share/icons $out/usr/share/metainfo $out/share/
    substituteInPlace $out/share/applications/org.waywallen.waywallen.desktop \
      --replace-fail "Exec=waywallen" "Exec=$out/bin/waywallen"

    makeWrapper $out/usr/bin/waywallen $out/bin/waywallen \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath (deps ++ [ pkgs.addDriverRunpath.driverLink ])
      }" \
      --prefix LD_LIBRARY_PATH : "$out/usr/lib" \
      --prefix QT_PLUGIN_PATH : "$out/usr/plugins" \
      --prefix QML2_IMPORT_PATH : "$out/usr/qml" \
      --prefix QML_IMPORT_PATH : "$out/usr/qml"

    runHook postInstall
  '';

  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Wayland wallpaper app: daemon, Qt/QML UI, renderer plugins and Wallpaper Engine support";
    homepage = "https://github.com/waywallen/waywallen";
    license = with lib.licenses; [
      mit
      gpl2Only
    ];
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
    mainProgram = "waywallen";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
