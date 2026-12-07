# NInfer (iamwavecut/ninfer-all): silnik inferencji CUDA dla artefaktów
# .ninfer, m.in. Qwen4-35B-A3B w kwantyzacji GSQ-RCO z draftami MTP;
# `ninfer-serve` wystawia API OpenAI i Anthropic, `ninfer` to jednorazowe
# CLI. W nixpkgs go nie ma.
#
# Budowa ze źródeł tagu wydania, tylko dla sm_120a: jedyny host z tym
# pakietem to laptop nixos z RTX 5060 (Blackwell). Każda dodatkowa
# architektura to drugi obraz kerneli w binarce (ok. 0,5 GB) i druga
# kompilacja ok. 550 jednostek .cu. CUDA z nixpkgs (13.5): upstream odrzuca
# dla 120a CUDA 12.x oraz 13.2.0 i 13.2.1, które źle kompilują kernele
# (artefakt z IQ3_S odpowiada bełkotem), a pełne buildy 120a z 13.5.0
# sprawdził (docs/build-linux.md). Kompilator hosta z backendStdenv, bo nvcc
# ogranicza z góry wersję gcc.
#
# ffmpeg, dav1d i Mbed TLS upstream kompiluje z archiwów wydań przypiętych
# w cmake/MediaSources.cmake i linkuje statycznie; budowa niczego nie
# pobiera, tylko czyta je z NINFER_MEDIA_SOURCES_DIR i sprawdza ich sumy.
# mediaSources to te same archiwa z tymi samymi sumami.
#
# NINFER_MULTICALL: jedna binarka ninfer-multicall niesie kernele raz,
# a programy to dowiązania pod ich nazwami (wybiera po argv[0]); osobne
# binarki niosłyby po kopii kerneli każda.
#
# passthru.converter (`ninfer-convert`) uruchamia tools/convert z tej samej
# rewizji źródeł (finalAttrs.src): artefakt albo nakładka pętli, którą zapisze,
# pasuje do tej wersji `ninfer-serve`. Python z torch na CPU (z cache.nixos.org)
# potrzebny jest tylko przy budowie derywacji konwertujących wagi i nie wpływa
# na derywację samego pakietu (brak przebudowy CUDA).
#
# Aktualizacja ręczna, bez flake-update: upstream wydaje kilka razy
# dziennie, a każdy bump to lokalna kompilacja CUDA i sprawdzenie z wagami
# (format `-ninfer-v3` w nazwie artefaktu, hosts/nixos/qwen4.nix).
# `nix-update -F ninfer --version <tag>` podbija version i hash src; potem
# porównać mediaSources z cmake/MediaSources.cmake nowego tagu.
#
# Sprawdzenie: `nix build .#nixosConfigurations.nixos.pkgs.ninfer`
# (installCheck uruchamia `ninfer --version`), `nix build
# .#nixosConfigurations.nixos.pkgs.ninfer.converter`, na laptopie `ninfer-serve
# --version` pokazuje wersję i `(nvcc 13.5.x, 120a)`.
{
  lib,
  autoAddDriverRunpath,
  cmake,
  cudaPackages,
  fetchFromGitHub,
  fetchurl,
  linkFarm,
  meson,
  nasm,
  ninja,
  pkg-config,
  python3,
  versionCheckHook,
  writeShellApplication,
  zlib,
}:

assert lib.assertMsg
  (
    cudaPackages.cudaAtLeast "13.0"
    && !(lib.elem cudaPackages.cudaMajorMinorPatchVersion [
      "13.2.0"
      "13.2.1"
    ])
  )
  "ninfer: CUDA ${cudaPackages.cudaMajorMinorPatchVersion} źle kompiluje kernele IQ3_S dla sm_120a (wymagane >= 13.0 poza 13.2.0-13.2.1).";

cudaPackages.backendStdenv.mkDerivation (finalAttrs: {
  pname = "ninfer";
  version = "2026-12-06.4";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "iamwavecut";
    repo = "ninfer-all";
    tag = finalAttrs.version;
    hash = "sha256-Lce/bauMKVx1Nel7M2bdjxfM/jyuLnbSBYztFhGRyQ0=";
  };

  mediaSources = linkFarm "ninfer-media-sources" [
    {
      name = "ffmpeg-9.0.2.tar.xz";
      path = fetchurl {
        url = "https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz";
        hash = "sha256-jDhQKD6yX6AmSCB4oEBR4L4XNHsJ74GghJvsFaluAC4=";
      };
    }
    {
      name = "dav1d-1.5.4.tar.xz";
      path = fetchurl {
        url = "https://downloads.videolan.org/pub/videolan/dav1d/1.5.4/dav1d-1.5.4.tar.xz";
        hash = "sha256-aGYWt8aeuI1ERZORqyXKwTtmR6OyiINcV4TnHBUUpcU=";
      };
    }
    {
      name = "mbedtls-4.3.0.tar.bz2";
      path = fetchurl {
        url = "https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-4.3.0/mbedtls-4.3.0.tar.bz2";
        hash = "sha256-HIfLoJTLQPCX6+DrpECnSTm3HatOHQ1Wa8kHSf84HRg=";
      };
    }
  ];

  nativeBuildInputs = [
    autoAddDriverRunpath
    cmake
    cudaPackages.cuda_nvcc
    # meson i nasm budują dav1d wewnątrz budowy CMake.
    meson
    nasm
    ninja
    pkg-config
  ];

  buildInputs = [
    cudaPackages.cccl
    cudaPackages.cuda_cudart
    cudaPackages.libcublas
    cudaPackages.nvtx
    zlib
  ];

  # Hook mesona przejąłby fazę konfiguracji od CMake.
  dontUseMesonConfigure = true;

  # Upstream bierze je z `git describe`, a źródło jest bez .git; na tagu
  # wydania oba są nazwą tagu. Trafiają do `--version` i logu startowego.
  env = {
    NINFER_VERSION = finalAttrs.version;
    NINFER_BUILD_ID = finalAttrs.version;
  };

  cmakeFlags = [
    (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "120a")
    (lib.cmakeBool "NINFER_MULTICALL" true)
    (lib.cmakeFeature "NINFER_MEDIA_SOURCES_DIR" "${finalAttrs.mediaSources}")
  ];

  # Tylko programy; domyślny cel buduje też sondy multi-GPU z tools/.
  ninjaFlags = [ "ninfer-multicall" ];

  installPhase = ''
    runHook preInstall

    install -Dm755 apps/ninfer-multicall -t $out/bin
    for program in ninfer ninfer-serve ninfer-calibrate ninfer-perplexity ninfer-ngram-profile; do
      ln -s ninfer-multicall $out/bin/$program
    done

    runHook postInstall
  '';

  # Binarka linkuje libcuda.so.1 sterownika, którego w sandboksie nie ma;
  # `--version` nie woła CUDA, więc wystarcza mu stub z cudart.
  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;
  preInstallCheck = ''
    export LD_LIBRARY_PATH=${lib.getOutput "stubs" cudaPackages.cuda_cudart}/lib/stubs
  '';
  versionCheckKeepEnvironment = [ "LD_LIBRARY_PATH" ];

  passthru.converter = writeShellApplication {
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
      export PYTHONPATH=${finalAttrs.src}
      exec python -P -m tools.convert "$@"
    '';
  };

  meta = {
    description = "CUDA inference engine for .ninfer model artifacts with an OpenAI-compatible server";
    homepage = "https://github.com/iamwavecut/ninfer-all";
    changelog = "https://github.com/iamwavecut/ninfer-all/releases/tag/${finalAttrs.version}";
    license = [
      lib.licenses.asl20
      # statycznie linkowane ffmpeg i dav1d
      lib.licenses.lgpl21Plus
      lib.licenses.bsd2
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "ninfer";
  };
})
