# Basalt (jesdga95/basalt): silnik inferencji LLM dla GPU NVIDIA Blackwell (sm_120).
# Biblioteki DT_NEEDED i dlopen() (libstdc++, libcublas 13, FFmpeg, libcuda) idą przez
# RUNPATH (dontPatchELF/dontStrip, żeby nie wyciąć dlopen ani fatbinów CUDA).
{ lib, pkgs }:
let
  python = pkgs.python3.withPackages (
    ps: with ps; [
      jinja2
      markupsafe
      numpy
      pillow
      psutil
      pypdf
      pyyaml
      regex
      tqdm
    ]
  );

  rpath = "${
    lib.makeLibraryPath [
      (lib.getLib pkgs.stdenv.cc.cc)
      (lib.getLib pkgs.cudaPackages.libcublas)
      (lib.getLib pkgs.ffmpeg)
    ]
  }:${pkgs.addDriverRunpath.driverLink}/lib";
in
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "basalt";
  version = "0.12.0";

  src = pkgs.fetchurl {
    url = "https://github.com/jesdga95/basalt/releases/download/v${finalAttrs.version}/basalt-v${finalAttrs.version}-linux-x64.tar.gz";
    hash = "sha256-yDZsMAz4lrO/UiG5oVpS2uJ3NcFCmvUa57RxLl+UgkQ=";
  };

  nativeBuildInputs = with pkgs; [
    makeWrapper
    patchelf
  ];

  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    app=$out/share/basalt
    mkdir -p "$app/.venv/bin" "$out/bin"
    cp -a . "$app/"
    ln -s ${python.interpreter} "$app/.venv/bin/python"

    for prog in basalt basalt-bench basalt-device basalt-vision; do
      patchelf --set-interpreter ${pkgs.bintools.dynamicLinker} \
        --set-rpath ${lib.escapeShellArg rpath} \
        "$app/bin/$prog"
      makeWrapper "$app/bin/$prog" "$out/bin/$prog" \
        --set PYTHONNOUSERSITE 1 \
        --set PYTHONDONTWRITEBYTECODE 1 \
        --prefix LD_LIBRARY_PATH : ${lib.escapeShellArg "${pkgs.addDriverRunpath.driverLink}/lib"}
    done

    install -Dm444 "$app/serve/web/favicon.svg" "$out/share/icons/hicolor/scalable/apps/basalt.svg"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/basalt" --version | grep -F "v${finalAttrs.version}"
    "$out/bin/basalt" serve --help >/dev/null
    "$out/bin/basalt" --list-flags | grep -qx -- "--adapter"
    "$out/bin/basalt" --list-flags | grep -qx -- "--script-filter"
    patchelf --print-rpath "$out/share/basalt/bin/basalt" | grep -F "libcublas"
    patchelf --print-rpath "$out/share/basalt/bin/basalt" | grep -F "ffmpeg"
    test -s "$out/share/icons/hicolor/scalable/apps/basalt.svg"
    runHook postInstallCheck
  '';

  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Local LLM inference engine optimized for NVIDIA Blackwell GPUs";
    homepage = "https://github.com/jesdga95/basalt";
    changelog = "https://github.com/jesdga95/basalt/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "basalt";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
