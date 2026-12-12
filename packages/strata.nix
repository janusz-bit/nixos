# Strata (Niko1221/Strata): silnik inferencji dużych modeli MoE na zwykłym GPU.
# `flake-update` podbija version/src; tagi silników (engineTag/q4LiteTag) podbija się ręcznie.
{ lib, pkgs }:
let
  engineTag = "v0.2.25";
  engineVersion = "0.1.73";
  q4LiteTag = "v0.2.29";
  q4LiteVersion = "0.1.75.1";

  python = pkgs.python3.withPackages (
    ps: with ps; [
      jinja2
      numpy
      pillow
      psutil
      pyyaml
      regex
      requests
      rich
      textual
      tqdm
      truststore
      zstandard
    ]
  );

  wrapper = pkgs.writeShellApplication {
    name = "strata";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
    ];
    text = ''
      app=@app@
      export STRATA_INSTALL_DIR=''${STRATA_INSTALL_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/install}
      export STRATA_COMPONENTS_DIR="$app/components"
      export STRATA_UPDATE_FEED="$app/no-update-feed"
      export STRATA_CONTROL_INSTALL=1
      export PYTHONNOUSERSITE=1
      export LD_LIBRARY_PATH=${lib.escapeShellArg "${pkgs.addDriverRunpath.driverLink}/lib"}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

      for config in "$STRATA_INSTALL_DIR"/strata-*.json; do
        [ -f "$config" ] || continue
        while IFS= read -r path; do
          [ -e "$path" ] || { rm -- "$config"; break; }
        done < <(grep -oE '/nix/store/[^/"]+' "$config" | sort -u)
      done

      exec ${python.interpreter} "$app/strata.py" "$@"
    '';
  };
in
pkgs.stdenv.mkDerivation (finalAttrs: {
  pname = "strata";
  version = "0.2.29";

  src = pkgs.fetchFromGitHub {
    owner = "Niko1221";
    repo = "Strata";
    tag = "v${finalAttrs.version}";
    hash = "sha256-R6x4TS2vj+8aZYD5hf2Jh5QJ5G9BGKelgNyRwxhM6f0=";
  };

  engine = pkgs.fetchurl {
    url = "https://github.com/Niko1221/Strata/releases/download/${engineTag}/strata-engine-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
    hash = "sha256-yya3Sk5isPgg5gDj2tDTDTO7afjeDyrTkW+ciCzuQaI=";
  };
  inkling = pkgs.fetchurl {
    url = "https://github.com/Niko1221/Strata/releases/download/${engineTag}/strata-inkling-${engineVersion}-linux-x86_64-cuda-cuda13.tar.gz";
    hash = "sha256-gK2ixbYWBrLi1lUYG06rraFbY+OJiehA7NWbomoRB/Q=";
  };
  q4Lite = pkgs.fetchurl {
    url = "https://github.com/Niko1221/Strata/releases/download/${q4LiteTag}/strata-q4-lite-${q4LiteVersion}-linux-x86_64-cuda-cuda13.tar.gz";
    hash = "sha256-Yf1/FZbzZmX2FM5zxRqfEyGs9Z4s2Wjl4ewD6cI6dxk=";
  };

  nativeBuildInputs = with pkgs; [
    autoPatchelfHook
    jq
  ];
  buildInputs = [ (lib.getLib pkgs.stdenv.cc.cc) ];

  dontConfigure = true;
  dontBuild = true;
  dontAutoPatchelf = true;
  dontStrip = true;
  dontPatchELF = true;
  autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];

  installPhase = ''
    runHook preInstall

    app=$out/share/strata
    mkdir -p $app/docs $app/third_party
    (
      cd terminal
      cp -r --parents strata.py strata_control strata_cli serve tools data setup.py \
        requirements.txt requirements-monitor.txt bench/prompts/standard-v1 ref/load.py $app/
    )
    cp docs/MANAGEMENT_PROTOCOL.md docs/TERMINAL_LAUNCH.md $app/docs/
    cp -r engine/third_party/strata-gguf-py $app/third_party/
    substituteInPlace $app/strata_cli/cli.py --replace-fail \
      'installer = Path(os.environ.get("STRATA_INSTALL_DIR") or ROOT) / "setup.py"' \
      'installer = ROOT / "setup.py"'
    sed -n 's/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p' engine/CMakeLists.txt \
      | head -n 1 > $app/VERSION
    test -s $app/VERSION

    installEngine() {
      local dir=$1/$2-linux-x86_64-cuda-cuda13
      mkdir -p "$dir"
      tar -xzf "$3" -C "$dir"
      autoPatchelf "$dir"
      (
        cd "$dir"
        jq -r '.files[].path' engine-component.json | while IFS= read -r file; do
          jq -n --arg path "$file" \
            --arg sha256 "$(sha256sum "$file" | cut -d ' ' -f 1)" \
            --argjson bytes "$(stat -c %s "$file")" \
            '{ $path, $sha256, $bytes }'
        done | jq --slurpfile files /dev/stdin '.files = $files | .signature = null' \
          engine-component.json > "$TMPDIR/engine-component.json"
      )
      mv "$TMPDIR/engine-component.json" "$dir/engine-component.json"
    }
    installEngine "$app/components/engine" ${engineVersion} ${finalAttrs.engine}
    installEngine "$app/components/shapes/inkling2/engine" ${engineVersion} ${finalAttrs.inkling}
    installEngine "$app/components/shapes/q4_lite/engine" ${q4LiteVersion} ${finalAttrs.q4Lite}

    install -Dm755 ${lib.getExe wrapper} $out/bin/strata
    substituteInPlace $out/bin/strata --replace-fail '@app@' $app

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    HOME=$TMPDIR ${python.interpreter} $out/share/strata/strata.py --version \
      | grep -F "strata ${finalAttrs.version} "
    runHook postInstallCheck
  '';

  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Inference engine for large MoE models on consumer GPUs";
    homepage = "https://github.com/Niko1221/Strata";
    license = with lib.licenses; [
      mit
      nvidiaCudaRedist
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "strata";
    sourceProvenance = with lib.sourceTypes; [
      fromSource
      binaryNativeCode
    ];
  };
})
