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
# passthru.converter (`ninfer-convert`) to konwerter wag tools/convert z tej
# samej rewizji co silnik: artefakt, który zapisze, czyta ta wersja
# `ninfer-serve`. Python z torch na CPU (z cache.nixos.org) jest tylko
# w domknięciu usług, które konwertują wagi na hoście.
#
# Aktualizacja ręczna (bez updateScript): nazwa assetu zawiera wersję CUDA
# i skrót commita, których nix-update nie wyprowadzi z tagu, a nowy silnik
# trzeba sprawdzić z wagami (format `-ninfer-v3` w nazwie artefaktu, hosts/nixos/looped-bonsai.nix).
# Upstream trzyma na GitHubie tylko najnowsze wydanie, więc przy bumpie
# trzeba wziąć bieżące: version, passthru.rev (commit z opisu wydania), hash
# archiwum i hash konwertera. Suma archiwum: SHA256SUMS wydania, `nix hash
# convert --hash-algo sha256 --to sri`. Nowy konwerter zmienia nazwy
# artefaktów konwertowanych na hoście (np. hosts/nixos/inkling-unbound.nix),
# więc pierwsze uruchomienie po bumpie konwertuje je od nowa.
#
# Sprawdzenie: `nix build .#ninfer .#ninfer.converter` (installCheck
# uruchamia `ninfer --version`, co działa bez sterownika), `result-1/bin/ninfer-convert
# --help`, na laptopie `ninfer-serve --help`.
{
  lib,
  stdenv,
  fetchurl,
  fetchFromGitHub,
  python3,
  writeShellApplication,
  autoPatchelfHook,
  addDriverRunpath,
  versionCheckHook,
  zlib,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "ninfer";
  version = "2026-12-04.4";

  src = fetchurl {
    url = "https://github.com/iamwavecut/ninfer-all/releases/download/${finalAttrs.version}/ninfer-linux-x64-cuda13.4-sm75-80-86-89-120a-${
      builtins.substring 0 12 finalAttrs.passthru.rev
    }.tar.gz.001";
    hash = "sha256-9TZcDyMJtu1OuOgwMvQIsl7WGhz+TEvHJG1Zn8MiBBI=";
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

  passthru = {
    rev = "e98053ac2687b037d86894f488d467c5231f48a2";
    converter = writeShellApplication {
      name = "ninfer-convert";
      runtimeInputs = [
        (python3.withPackages (ps: [
          ps.torch
          ps.numpy
          ps.gguf
          ps.safetensors
        ]))
      ];
      # -P: pakiet tools tylko z PYTHONPATH, nie z bieżącego katalogu, więc
      # ścieżki w argumentach mogą być względne.
      text = ''
        export PYTHONPATH=${
          fetchFromGitHub {
            owner = "iamwavecut";
            repo = "ninfer-all";
            inherit (finalAttrs.passthru) rev;
            # Konwerter importuje tylko tools/convert i tools/artifact;
            # --proposal czyta ranking tokenów i listę dołączanych tokenów
            # z freq_corpus. Reszta tools/ to korpusy i narzędzia pomiarowe.
            nonConeMode = true;
            sparseCheckout = [
              "/tools/convert/"
              "/tools/artifact/"
              "/tools/freq_corpus/fixtures/ranking/ranking.train.counts.i64"
              "/tools/freq_corpus/fixtures/ranking/proposal.include.ru.json"
            ];
            hash = "sha256-YtSBS4b4cLhTS0mEza8Mv6WDpYyQ7zO1FvpRG9Lkdiw=";
          }
        }
        exec python -P -m tools.convert "$@"
      '';
    };
  };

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
