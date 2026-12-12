# NInfer (iamwavecut/ninfer-all): silnik inferencji CUDA (sm_120a, CUDA 13.5) dla
# artefaktów .ninfer (Qwen4-35B-A3B). Aktualizacja ręczna (lokalna kompilacja CUDA):
# `nix-update -F ninfer --version <tag>`, potem sprawdzić mediaSources z cmake/MediaSources.cmake.
{ lib, pkgs }:
let
  inherit (pkgs) cudaPackages;
in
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
  version = "2026-12-10.3";

  __structuredAttrs = true;
  strictDeps = true;

  src = pkgs.fetchFromGitHub {
    owner = "iamwavecut";
    repo = "ninfer-all";
    tag = finalAttrs.version;
    hash = "sha256-rkENYkuVhcEj0nvpVxX9nSJzO87bVaTyg7/EMDM2KKU=";
  };

  mediaSources = pkgs.linkFarm "ninfer-media-sources" [
    {
      name = "ffmpeg-9.0.2.tar.xz";
      path = pkgs.fetchurl {
        url = "https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz";
        hash = "sha256-jDhQKD6yX6AmSCB4oEBR4L4XNHsJ74GghJvsFaluAC4=";
      };
    }
    {
      name = "dav1d-1.5.4.tar.xz";
      path = pkgs.fetchurl {
        url = "https://downloads.videolan.org/pub/videolan/dav1d/1.5.4/dav1d-1.5.4.tar.xz";
        hash = "sha256-aGYWt8aeuI1ERZORqyXKwTtmR6OyiINcV4TnHBUUpcU=";
      };
    }
    {
      name = "mbedtls-4.3.0.tar.bz2";
      path = pkgs.fetchurl {
        url = "https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-4.3.0/mbedtls-4.3.0.tar.bz2";
        hash = "sha256-HIfLoJTLQPCX6+DrpECnSTm3HatOHQ1Wa8kHSf84HRg=";
      };
    }
  ];

  nativeBuildInputs = with pkgs; [
    autoAddDriverRunpath
    cmake
    cudaPackages.cuda_nvcc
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
    pkgs.zlib
    pkgs.zstd
  ];

  dontUseMesonConfigure = true;

  env = {
    NINFER_VERSION = finalAttrs.version;
    NINFER_BUILD_ID = finalAttrs.version;
  };

  cmakeFlags = [
    (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "120a")
    (lib.cmakeBool "NINFER_MULTICALL" true)
    (lib.cmakeFeature "NINFER_MEDIA_SOURCES_DIR" "${finalAttrs.mediaSources}")
  ];

  ninjaFlags = [ "ninfer-multicall" ];

  installPhase = ''
    runHook preInstall

    install -Dm755 apps/ninfer-multicall -t $out/bin
    for program in ninfer ninfer-serve ninfer-calibrate ninfer-perplexity ninfer-ngram-profile; do
      ln -s ninfer-multicall $out/bin/$program
    done

    runHook postInstall
  '';

  nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
  doInstallCheck = true;
  preInstallCheck = ''
    export LD_LIBRARY_PATH=${lib.getOutput "stubs" cudaPackages.cuda_cudart}/lib/stubs
  '';
  versionCheckKeepEnvironment = [ "LD_LIBRARY_PATH" ];

  passthru.converter = pkgs.writeShellApplication {
    name = "ninfer-convert";
    runtimeInputs = [
      (pkgs.python3.withPackages (ps: [
        ps.torch
        ps.numpy
        ps.gguf
        ps.safetensors
      ]))
    ];
    text = ''
      export PYTHONPATH=${finalAttrs.src}
      exec python -P -m tools.convert "$@"
    '';
  };

  meta = {
    description = "CUDA inference engine for .ninfer model artifacts with an OpenAI-compatible server";
    homepage = "https://github.com/iamwavecut/ninfer-all";
    changelog = "https://github.com/iamwavecut/ninfer-all/releases/tag/${finalAttrs.version}";
    license = with lib.licenses; [
      asl20
      lgpl21Plus
      bsd2
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "ninfer";
  };
})
