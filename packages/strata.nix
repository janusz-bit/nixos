# Strata (Niko1221/Strata): silnik inferencji dużych modeli MoE na zwykłym GPU (CLI + GUI).
# `flake-update` podbija version/src oraz synchronizuje piny aplikacji desktopowej i silników
# CUDA 13 w `strata-engines.json` z oficjalnego `strata-feed.json` danego wydania.
# Każdy silnik jest osobną derywacją podpiętą symlinkiem pod `components/`, więc
# niezmienione silniki nie przebudowują się przy aktualizacjach CLI/GUI.
{ lib, pkgs }:
let
  engines = lib.importJSON ./strata-engines.json;

  buildEngine =
    name: spec:
    pkgs.stdenv.mkDerivation {
      pname = "strata-${name}";
      inherit (spec) version;

      src = pkgs.fetchurl {
        inherit (spec) url sha256;
      };

      nativeBuildInputs = with pkgs; [
        autoPatchelfHook
        jq
        patchelf
      ];
      buildInputs = [ (lib.getLib pkgs.stdenv.cc.cc) ];

      dontUnpack = true;
      dontConfigure = true;
      dontBuild = true;
      dontAutoPatchelf = true;
      dontStrip = true;
      dontPatchELF = true;
      autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];

      installPhase = ''
        runHook preInstall

        mkdir -p "$out"
        tar -xzf "$src" -C "$out" --no-same-owner
        autoPatchelf "$out"

        # Zamiana $out na $ORIGIN w RPATH bibliotek współdzielonych pozwala nix-optimise
        # zdeduplikować wspólne biblioteki CUDA (np. libcublas.so.13) między silnikami.
        for so in "$out"/*.so*; do
          [ -f "$so" ] && [ ! -L "$so" ] || continue
          rpath=$(patchelf --print-rpath "$so" 2>/dev/null) || continue
          case "$rpath" in
            *"$out"*)
              patchelf --set-rpath "''${rpath//"$out"/\$ORIGIN}" "$so"
              ;;
          esac
        done

        (
          cd "$out"
          jq -r '.files[].path' engine-component.json | while IFS= read -r file; do
            jq -n --arg path "$file" \
              --arg sha256 "$(sha256sum "$file" | cut -d ' ' -f 1)" \
              --argjson bytes "$(stat -c %s "$file")" \
              '{ $path, $sha256, $bytes }'
          done | jq --slurpfile files /dev/stdin '.files = $files | .signature = null' \
            engine-component.json > "$TMPDIR/engine-component.json"
        )
        mv "$TMPDIR/engine-component.json" "$out/engine-component.json"

        runHook postInstall
      '';
    };

  engineDrv = buildEngine "engine" engines.engine;
  shapeDrvs = lib.mapAttrs (shape: spec: buildEngine "shape-${shape}" spec) engines.shapes;

  desktopExtracted = pkgs.appimageTools.extract {
    pname = "strata-desktop";
    inherit (engines.app) version;
    src = pkgs.fetchurl {
      inherit (engines.app) url sha256;
    };
  };

  desktopApp = pkgs.appimageTools.wrapAppImage {
    pname = "strata-desktop";
    inherit (engines.app) version;
    src = desktopExtracted;
    extraPkgs =
      p: with p; [
        dbus
        gnutar
        which
        xdg-utils
      ];
  };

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

      refuse_update() {
        local cmd=$1
        shift
        local arg
        for arg in "$@"; do
          case "$arg" in
            -h | --help) return 0 ;;
          esac
        done
        printf 'strata %s is disabled on NixOS; update packages/strata.nix and packages/strata-engines.json (or run update-my-pkgs) and rebuild.\n' "$cmd" >&2
        exit 2
      }

      case "''${1:-}" in
        update)
          refuse_update update "$@"
          ;;
        components)
          case "''${2:-}" in
            update | install-file | rollback | use | remove | add-build)
              refuse_update "components ''${2}" "$@"
              ;;
          esac
          ;;
      esac

      export STRATA_INSTALL_DIR=''${STRATA_INSTALL_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/strata/install}
      export STRATA_COMPONENTS_DIR="$app/components"
      export STRATA_UPDATE_FEED="$app/no-update-feed"
      export STRATA_NO_AUTO_UPDATE=1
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

  # Strata Desktop zapisuje shell-prefs.json i app-settings.json obok STRATA_COMPONENTS_DIR
  # (dirname(components)); symlink ~/.local/share/strata/components -> $app/components daje
  # zapisywalny katalog nadrzędny przy niemodyfikowalnym katalogu silników z /nix/store.
  desktopWrapper = pkgs.writeShellApplication {
    name = "strata-desktop";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
    ];
    text = ''
      app=@app@
      strata_home="''${XDG_DATA_HOME:-$HOME/.local/share}/strata"
      mkdir -p "$strata_home/install"

      components="$strata_home/components"
      if [ -L "$components" ] || [ ! -e "$components" ]; then
        ln -sfn "$app/components" "$components"
        export STRATA_COMPONENTS_DIR="$components"
      else
        export STRATA_COMPONENTS_DIR="$app/components"
      fi

      export STRATA_INSTALL_DIR=''${STRATA_INSTALL_DIR:-"$strata_home/install"}
      export STRATA_SETTINGS_FILE=''${STRATA_SETTINGS_FILE:-"$strata_home/app-settings.json"}
      export STRATA_UPDATE_FEED="$app/no-update-feed"
      export STRATA_NO_AUTO_UPDATE=1
      export STRATA_NO_BUNDLED_ENGINE=1
      export STRATA_UPDATE_APP_ENDPOINT="http://127.0.0.1:1/disabled"
      export PYTHONDONTWRITEBYTECODE=1
      export LD_LIBRARY_PATH=${lib.escapeShellArg "${pkgs.addDriverRunpath.driverLink}/lib"}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

      for config in "$STRATA_INSTALL_DIR"/strata-*.json; do
        [ -f "$config" ] || continue
        while IFS= read -r path; do
          [ -e "$path" ] || { rm -- "$config"; break; }
        done < <(grep -oE '/nix/store/[^/"]+' "$config" | sort -u)
      done

      exec ${lib.getExe desktopApp} "$@"
    '';
  };
in
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "strata";
  version = "0.2.49";

  src = pkgs.fetchFromGitHub {
    owner = "Niko1221";
    repo = "Strata";
    tag = "v${finalAttrs.version}";
    hash = "sha256-u3WBWG3Se59PzFZBmrz0DJoHCJvEdBcX5we4Ii1i+IA=";
  };

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    app=$out/share/strata
    mkdir -p "$app/docs" "$app/third_party" "$app/components/engine"
    (
      cd terminal
      cp -r --parents strata.py strata_control strata_cli serve tools data setup.py \
        requirements.txt requirements-monitor.txt bench/prompts/standard-v1 ref/load.py "$app/"
    )
    cp docs/MANAGEMENT_PROTOCOL.md docs/TERMINAL_LAUNCH.md "$app/docs/"
    cp -r engine/third_party/strata-gguf-py "$app/third_party/"
    substituteInPlace "$app/strata_cli/cli.py" --replace-fail \
      'installer = Path(os.environ.get("STRATA_INSTALL_DIR") or ROOT) / "setup.py"' \
      'installer = ROOT / "setup.py"'
    sed -n 's/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p' engine/CMakeLists.txt \
      | head -n 1 > "$app/VERSION"
    test -s "$app/VERSION"

    ln -s ${engineDrv} "$app/components/engine/${engines.engine.version}-linux-x86_64-cuda-cuda13"
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (shape: drv: ''
        mkdir -p "$app/components/shapes/${shape}/engine"
        ln -s ${drv} "$app/components/shapes/${shape}/engine/${
          engines.shapes.${shape}.version
        }-linux-x86_64-cuda-cuda13"
      '') shapeDrvs
    )}

    install -Dm755 ${lib.getExe wrapper} "$out/bin/strata"
    substituteInPlace "$out/bin/strata" --replace-fail '@app@' "$app"

    install -Dm755 ${lib.getExe desktopWrapper} "$out/bin/strata-desktop"
    substituteInPlace "$out/bin/strata-desktop" --replace-fail '@app@' "$app"

    install -Dm444 ${desktopExtracted}/usr/share/applications/Strata.desktop \
      "$out/share/applications/strata-desktop.desktop"
    substituteInPlace "$out/share/applications/strata-desktop.desktop" \
      --replace-fail 'Exec=strata-desktop' "Exec=$out/bin/strata-desktop"
    cp -r --no-preserve=mode ${desktopExtracted}/usr/share/icons "$out/share/"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
        runHook preInstallCheck

        export HOME=$TMPDIR
        "$out/bin/strata" --version | grep -F "strata ${finalAttrs.version} "
        test -x "$out/bin/strata-desktop"
        test -s "$out/share/applications/strata-desktop.desktop"
        test -s "$out/share/icons/hicolor/512x512/apps/strata-desktop.png"
        if "$out/bin/strata" update 2>/dev/null; then
          echo "strata update should be refused" >&2
          exit 1
        fi

        PYTHONPATH="$out/share/strata" \
          STRATA_COMPONENTS_DIR="$out/share/strata/components" \
          EXPECTED_ENGINES=${lib.escapeShellArg (builtins.toJSON engines)} \
          ${python.interpreter} -c '
    import json, os
    from strata_control import engine_component as ec, shape_engine as se

    expected = json.loads(os.environ["EXPECTED_ENGINES"])
    found, problems = ec.scan()
    assert not problems, problems
    assert [item.version for item in found] == [expected["engine"]["version"]], found
    ec.verify(found[0], full=False)

    expected_shapes = sorted(expected["shapes"])
    assert se.installed_shapes() == expected_shapes, (se.installed_shapes(), expected_shapes)
    for shape, spec in expected["shapes"].items():
        items = se.installed(shape)
        assert [item.version for item in items] == [spec["version"]], (shape, items)
        ec.verify(items[0], full=False)
    '

        runHook postInstallCheck
  '';

  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Inference engine and desktop app for large MoE models on consumer GPUs";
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
