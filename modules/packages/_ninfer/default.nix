# NInfer (iamwavecut/ninfer-all): silnik inferencji CUDA dla artefaktów
# .ninfer, m.in. Ternary Bonsai 2.5 z adapterem pętli i draftami MTP;
# `ninfer-serve` wystawia API OpenAI i Anthropic, `ninfer` to jednorazowe
# CLI. W nixpkgs go nie ma.
#
# Gotowy pakiet wydania (CUDA 13.4, sm_75/80/86/89/120a, z dołączonymi cudart
# i cuBLAS), bo build ze źródeł to lokalna kompilacja CUDA. Polecenia szukają
# backendu w backends/ obok własnego pliku, więc całe wydanie leży w
# libexec/ninfer, a bin/ to dowiązania. libcuda.so.1 (sterownik) dochodzi
# przez runpath do katalogu sterownika. sources/ (źródła statycznie
# linkowanych ffmpeg, dav1d i mbedtls) zostaje w pakiecie: wymaga ich LGPL,
# gdy binarka trafia do publicznego cache.
#
# Aktualizacja ręczna (bez updateScript): nazwa assetu zawiera wersję CUDA
# i skrót commita, których nix-update nie wyprowadzi z tagu, a nowy silnik
# trzeba sprawdzić z wagami (format `-ninfer-v3` w nazwie artefaktu, hosts/nixos/looped-bonsai.nix).
# Suma: SHA256SUMS wydania, `nix hash convert --hash-algo sha256 --to sri`.
#
# Sprawdzenie: `nix build .#ninfer` (installCheck uruchamia `ninfer
# --version`, co działa bez sterownika), na laptopie `ninfer-serve --help`.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  addDriverRunpath,
  versionCheckHook,
  zlib,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "ninfer";
  version = "2026-12-01.4";

  src = fetchurl {
    url = "https://github.com/iamwavecut/ninfer-all/releases/download/${finalAttrs.version}/ninfer-linux-x64-cuda13.4-sm75-80-86-89-120a-7c5553000779.tar.gz.001";
    hash = "sha256-DUlYFq7wrEs3HgvObFgZNxZPfO3iT9wdO9x4wsu5Hnc=";
  };

  # Jednoczęściowe archiwum dzielone: stdenv nie zna rozszerzenia .001.
  unpackCmd = "tar -xzf $curSrc";

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    (lib.getLib stdenv.cc.cc)
    zlib
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];
  appendRunpaths = [ "${addDriverRunpath.driverLink}/lib" ];

  installPhase = ''
    runHook preInstall

    # Skrypty obrazu kontenera upstreamu (zakładają /opt/ninfer).
    rm Dockerfile entrypoint.sh run.sh download-model.sh
    mkdir -p $out/libexec $out/bin
    cp -r . $out/libexec/ninfer
    for command in ninfer ninfer-serve ninfer-calibrate ninfer-perplexity ninfer-ngram-profile ninfer_bench; do
      ln -s $out/libexec/ninfer/$command $out/bin/$command
    done

    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  meta = {
    description = "CUDA inference engine for .ninfer model artifacts with an OpenAI-compatible server";
    homepage = "https://github.com/iamwavecut/ninfer-all";
    changelog = "https://github.com/iamwavecut/ninfer-all/releases/tag/${finalAttrs.version}";
    license = [
      lib.licenses.asl20
      # cudart i cuBLAS dołączone do wydania
      lib.licenses.nvidiaCudaRedist
      # statycznie linkowane ffmpeg i dav1d
      lib.licenses.lgpl21Plus
      lib.licenses.bsd2
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "ninfer";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
