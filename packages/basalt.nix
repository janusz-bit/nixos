# Basalt (jesdga95/basalt): silnik inferencji LLM dla GPU NVIDIA Blackwell (sm_120).
# Tymczasowo budowany ze źródeł z `main` (tylko model `qwen4exp`) dla runtime Multi-LoRA
# (#4231) i poprawek UTF-8 w ScriptGuard (#4651, #4413); patrz temporary-fixes.md #27.
# Biblioteki ładowane przez dlopen() (libcublas 13, FFmpeg, libcuda) idą przez RUNPATH
# (dontStrip, żeby nie wyciąć fatbinów CUDA).
{ lib, pkgs }:
let
  inherit (pkgs) cudaPackages;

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

  dlopenRpath = lib.makeLibraryPath [
    (lib.getLib cudaPackages.libcublas)
    (lib.getLib pkgs.ffmpeg)
  ];
in
cudaPackages.backendStdenv.mkDerivation (finalAttrs: {
  pname = "basalt";
  version = "0.11.0-unstable-2026-12-27";

  __structuredAttrs = true;
  strictDeps = true;

  src = pkgs.fetchFromGitHub {
    owner = "jesdga95";
    repo = "basalt";
    rev = "95fb7e79da87c521a11ede4daf77df9a758a1750";
    hash = "sha256-iCwG3IVioMRbsrcEhhVerVKcvKF3QWMVDLOW+Pf/xzg=";
  };

  nativeBuildInputs = with pkgs; [
    autoAddDriverRunpath
    cmake
    cudaPackages.cuda_nvcc
    makeWrapper
    ninja
    patchelf
  ];

  buildInputs = [
    cudaPackages.cccl
    cudaPackages.cuda_cudart
    cudaPackages.libcublas
    cudaPackages.nvtx
  ];

  cmakeFlags = [
    (lib.cmakeFeature "CMAKE_BUILD_TYPE" "Release")
    (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "120")
    (lib.cmakeFeature "BASALT_MODELS" "qwen4exp")
    (lib.cmakeBool "BASALT_PYTHON_ENV" false)
    (lib.cmakeBool "BASALT_CUDA_RUNPATH" false)
    (lib.cmakeBool "BUILD_TESTING" false)
  ];

  dontStrip = true;

  installPhase = ''
    runHook preInstall

    app=$out/share/basalt
    mkdir -p "$app/bin" "$app/.venv/bin" "$app/tools/migrations" "$app/data" "$out/bin"

    for prog in basalt basalt-bench basalt-device basalt-vision; do
      install -Dm755 "../bin/$prog" "$app/bin/$prog"
    done

    cp -a ../serve "$app/"
    rm -rf "$app/serve/tests"
    cp -a ../tools/tokenizer.py ../tools/model_file.py "$app/tools/"
    cp -a ../tools/migrations/config_v1_to_v2.py "$app/tools/migrations/"
    cp -a ../data/flags.toml ../data/profiles ../data/draft-vocab ../data/bench "$app/data/"
    cp -a ../pyproject.toml ../uv.lock ../LICENSE ../THIRD_PARTY_LICENSES ../README.md "$app/"
    ln -s ${python.interpreter} "$app/.venv/bin/python"

    for prog in basalt basalt-bench basalt-device basalt-vision; do
      makeWrapper "$app/bin/$prog" "$out/bin/$prog" \
        --set PYTHONNOUSERSITE 1 \
        --set PYTHONDONTWRITEBYTECODE 1 \
        --prefix LD_LIBRARY_PATH : ${lib.escapeShellArg "${pkgs.addDriverRunpath.driverLink}/lib"}
    done

    runHook postInstall
  '';

  # fixupPhase uruchamia patchelf --shrink-rpath i wycina biblioteki ładowane przez dlopen(),
  # więc RUNPATH dla libcublas i FFmpeg dopisujemy dopiero po zakończeniu shrink-rpath.
  postFixup = ''
    for prog in basalt basalt-bench basalt-device basalt-vision; do
      patchelf --add-rpath ${lib.escapeShellArg dlopenRpath} "$out/share/basalt/bin/$prog"
    done
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/basalt" --version | grep -F "v${lib.head (lib.splitString "-" finalAttrs.version)}"
    "$out/bin/basalt" serve --help >/dev/null
    "$out/bin/basalt" --list-flags | grep -qx -- "--adapter"
    "$out/bin/basalt" --list-flags | grep -qx -- "--script-filter"
    patchelf --print-rpath "$out/share/basalt/bin/basalt" | grep -F "libcublas"
    patchelf --print-rpath "$out/share/basalt/bin/basalt" | grep -F "ffmpeg"
    runHook postInstallCheck
  '';

  meta = {
    description = "Local LLM inference engine optimized for NVIDIA Blackwell GPUs";
    homepage = "https://github.com/jesdga95/basalt";
    changelog = "https://github.com/jesdga95/basalt/commit/${finalAttrs.src.rev}";
    license = lib.licenses.mit;
    mainProgram = "basalt";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.fromSource ];
  };
})
