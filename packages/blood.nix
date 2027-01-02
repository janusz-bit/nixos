# Blood (anomalyco/blood): kompilator języka Blood, narzędzie `blood-dev` i skill agentów
# z oficjalnego archiwum release. Od v0.0.30 tożsamość binarki pochodzi z NT_GNU_BUILD_ID
# (`identity_image_hash`), który `patchelf` zachowuje, więc prebuilt `std-store` działa bez
# ponownego pieczętowania. `flake-update` podbija oba hashe (x86_64 + arm64).
{ lib, pkgs }:
let
  arch = if pkgs.stdenvNoCC.hostPlatform.isAarch64 then "arm64" else "x86_64";
  libcHeaders = "${lib.getDev pkgs.clang.libc}/include";
  dropFortifyWithoutOpt = ''
    optimization=
    for param in "''${params[@]}"; do
      case "$param" in
        -O*) optimization="$param" ;;
      esac
    done
    if [[ "$optimization" == -O0 ]]; then
      extraAfter+=(-U_FORTIFY_SOURCE)
    fi
  '';

  # Temporary fix #28: Blood odrzuca w zewnętrznych pakietach FFI nagłówki spoza
  # <cc-prefix>/{include,lib/clang} (anomalyco/blood#1775), a cc-wrapper dodaje
  # -D_FORTIFY_SOURCE nawet przy -O0 (#2375).
  bloodClang = pkgs.clang.override (prev: {
    extraBuildCommands = (prev.extraBuildCommands or "") + ''
      mkdir -p "$out/lib"
      ln -s ${lib.getLib pkgs.clang.cc}/lib/clang "$out/lib/clang"
      cp -rL --no-preserve=mode ${libcHeaders} "$out/include"
      substituteInPlace "$out/nix-support/libc-cflags" \
        --replace-fail ${libcHeaders} "$out/include"
      printf %s ${lib.escapeShellArg dropFortifyWithoutOpt} >> "$out/nix-support/add-local-cc-cflags-before.sh"
    '';
  });

  # `ld.lld` przez wrapBintoolsWith zapisuje RUNPATH bibliotek Nixa przy bezpośrednim linkowaniu,
  # a `pkgs.lld` dostarcza dodatkowo `wasm-ld` do celów WebAssembly.
  bloodLld = pkgs.symlinkJoin {
    name = "blood-lld-${pkgs.lld.version}";
    paths = [ pkgs.lld ];
    postBuild = ''
      ln -sf ${lib.getExe' (pkgs.wrapBintoolsWith { bintools = pkgs.lld; }) "ld.lld"} "$out/bin/ld.lld"
    '';
  };

  llvmVersion = lib.getVersion pkgs.clang.cc;
  libllvm =
    if
      lib.versionAtLeast llvmVersion "18"
      && !(lib.versionAtLeast llvmVersion "23" && lib.versionOlder llvmVersion "23.1.7")
    then
      pkgs.clang.cc.libllvm or null
    else
      null;
  defaultLibLLVM = lib.optionalString (
    libllvm != null
  ) "${lib.getLib libllvm}/lib/libLLVM${pkgs.stdenvNoCC.hostPlatform.extensions.sharedLibrary}";

  fallbackPath = lib.makeBinPath [
    bloodClang
    bloodLld
    pkgs.git
    pkgs.curl
    pkgs.gnutar
    pkgs.gzip
    pkgs.libarchive
  ];

  wrapper = pkgs.writeShellApplication {
    name = "blood-wrapper";
    runtimeInputs = [ ];
    text = ''
      program=@program@
      libexec=@libexec@
      default_cc=${lib.escapeShellArg (lib.getExe' bloodClang "clang")}
      default_git=${lib.escapeShellArg (lib.getExe pkgs.git)}
      default_libllvm=${lib.escapeShellArg defaultLibLLVM}
      fallback_path=${lib.escapeShellArg fallbackPath}

      drop_outer_defaults() {
        local entry name
        local -a outer_defaults=()
        if [[ -n "''${BLOOD_NIX_DEFAULTS:-}" ]]; then
          IFS=' ' read -ra outer_defaults <<< "$BLOOD_NIX_DEFAULTS"
        fi
        unset BLOOD_NIX_DEFAULTS
        for entry in "''${outer_defaults[@]}"; do
          name="''${entry%%=*}"
          if [[ "$name" =~ ^[A-Z_]+$ && "$name=''${!name-}" == "$entry" ]]; then
            unset "$name"
          fi
        done
      }

      set_default() {
        if [[ -z "''${!1:-}" ]]; then
          export "$1=$2"
          export BLOOD_NIX_DEFAULTS="''${BLOOD_NIX_DEFAULTS:+$BLOOD_NIX_DEFAULTS }$1=$2"
        fi
      }

      args=("$@")
      position=0

      seek_word() {
        while ((position < ''${#args[@]})); do
          case "''${args[position]}" in
            --db | --store-branch | --slot | --color | --format | --self-profile-trace)
              position=$((position + 2))
              ;;
            --db=* | --store-branch=* | --slot=* | --color=* | --format=* | --self-profile-trace=* | --json | --no-color | --frozen | --read-only-store | --self-profile | --self-profile-json | --all-errors)
              position=$((position + 1))
              ;;
            *)
              return
              ;;
          esac
        done
      }

      refuse() {
        printf '%s %s is disabled on NixOS; update packages/blood.nix (or run update-my-pkgs) and rebuild.\n' "$program" "$1" >&2
        exit 2
      }

      refuse_self_update() {
        seek_word
        case "''${args[position]:-}" in
          update)
            refuse update
            ;;
          toolchain)
            position=$((position + 1))
            seek_word
            if [[ "''${args[position]:-}" == -- ]]; then
              position=$((position + 1))
            fi
            case "''${args[position]:-}" in
              install | default)
                refuse "toolchain ''${args[position]}"
                ;;
            esac
            ;;
        esac
      }

      targets=()
      add_target() {
        local t="$1"
        t="''${t#"''${t%%[![:space:]]*}"}"
        t="''${t%"''${t##*[![:space:]]}"}"
        [[ -n "$t" ]] && targets+=("$t")
      }

      collect_targets() {
        local arg expect_target=0
        case "''${1:-}" in
          -*) ;;
          *.blood)
            return
            ;;
        esac
        for arg in "$@"; do
          if ((expect_target)); then
            add_target "$arg"
            expect_target=0
            continue
          fi
          case "$arg" in
            --)
              return
              ;;
            --target)
              expect_target=1
              ;;
            --target=*)
              add_target "''${arg#--target=}"
              ;;
          esac
        done
      }

      drop_outer_defaults
      if [[ "$program" == blood ]]; then
        refuse_self_update
      fi

      collect_targets "$@"
      if ((''${#targets[@]} == 0)) && [[ "''${BLOOD_NATIVE_TARGET:-}" == *[![:space:]]* ]]; then
        add_target "$BLOOD_NATIVE_TARGET"
      fi

      cc="$default_cc"
      use_libllvm=1
      if ((''${#targets[@]} > 0)); then
        for target in "''${targets[@]}"; do
          case "$target" in
            linux-* | *-linux | *-linux-*) ;;
            wasm* | wasi*)
              use_libllvm=0
              export NIX_HARDENING_ENABLE=
              ;;
            *android* | *ios* | *maccatalyst* | *tvos* | *visionos* | *xros* | *watchos* | macos-* | *-darwin* | *-macos*)
              cc=
              use_libllvm=0
              ;;
            *)
              use_libllvm=0
              ;;
          esac
        done
      fi

      if ((use_libllvm)) && [[ -n "$default_libllvm" ]]; then
        if [[ -z "''${BLOOD_LIBLLVM:-}''${BLOOD_LLVM_DLL:-}" ]]; then
          set_default BLOOD_LIBLLVM "$default_libllvm"
        fi
        if [[ -z "''${BLOOD_CC:-}" ]]; then
          for mode in BLOOD_DEV_CC BLOOD_RELEASE_CC BLOOD_TEST_CC; do
            set_default "$mode" libllvm
          done
        fi
      fi

      if [[ -n "$cc" ]]; then
        set_default BLOOD_CC "$cc"
      fi

      # Narzędzia na końcu PATH, żeby dev shell projektu (nix develop) miał pierwszeństwo.
      export PATH="''${PATH:+$PATH:}$fallback_path"
      set_default BLOOD_GIT "$default_git"
      set_default BLOOD_TOOLCHAIN local

      exec "$libexec/$program" "$@"
    '';
  };
in
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "blood";
  version = "0.0.30";

  src = pkgs.fetchurl {
    url = "https://github.com/anomalyco/blood/releases/download/v${finalAttrs.version}/blood-${finalAttrs.version}-linux-${arch}.tar.gz";
    hash =
      {
        x86_64 = "sha256-Y0cJpd89zqC2kirW1IxCbP6SmH8UV8ShPmeKtJFc8as=";
        arm64 = "sha256-23VckSod5UFSuhy3vrzAz3JmNWQW308p5lDfO66Wo4c=";
      }
      .${arch};
  };

  nativeBuildInputs = [ pkgs.patchelf ];

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  dontPatchELF = true;

  installPhase = ''
    runHook preInstall

    libexec=$out/libexec/blood
    mkdir -p "$libexec" "$out/bin" "$out/share/blood"
    tar -xzf "$src" -C "$libexec" --no-same-owner

    glibc_rpath=${lib.escapeShellArg (lib.makeLibraryPath [ (lib.getLib pkgs.glibc) ])}
    for bin in blood blood-dev; do
      chmod 0755 "$libexec/$bin"
      patchelf --set-interpreter ${pkgs.bintools.dynamicLinker} --set-rpath "$glibc_rpath" "$libexec/$bin"
      chmod 0555 "$libexec/$bin"

      install -Dm755 ${lib.getExe wrapper} "$out/bin/$bin"
      substituteInPlace "$out/bin/$bin" \
        --replace-fail '@program@' "$bin" \
        --replace-fail '@libexec@' "$libexec"
    done

    cp -r --no-preserve=mode "$libexec/share/skill" "$out/share/blood/skill"
    cat >> "$out/share/blood/skill/SKILL.md" <<'EOF'

    ## This machine (NixOS)

    - `blood` and `blood-dev` are already installed on `PATH` from `/etc/nixos`, preconfigured with Nix-wrapped Clang, LLD (`ld.lld`, `wasm-ld`) and in-process `libLLVM` as defaults. Never run upstream `install.sh`, `blood update`, `blood toolchain install`, or `blood toolchain default`.
    - `BLOOD_TOOLCHAIN` defaults to `local` so the Nix-packaged compiler is used. Bundled tools are appended to the end of `PATH`, so a project's `nix develop` shell or explicit `BLOOD_CC` / `BLOOD_LIBLLVM` overrides take precedence.
    - To upgrade Blood, update `packages/blood.nix` (or run `update-my-pkgs`) in `/etc/nixos` and rebuild.
    EOF

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    export HOME=$TMPDIR/home
    mkdir -p "$HOME"

    "$out/bin/blood" --version | grep -F "blood ${finalAttrs.version} "
    "$out/bin/blood-dev" --version | grep -F "blood-dev "
    "$out/bin/blood" guide language | grep -F "# Blood Language"
    test -s "$out/share/blood/skill/SKILL.md"

    if "$out/bin/blood" update 2>/dev/null; then
      echo "blood update should be refused" >&2
      exit 1
    fi

    (
      cd "$TMPDIR"
      "$out/bin/blood" new smoke
      cd smoke
      "$out/bin/blood" check
      "$out/bin/blood" test
      "$out/bin/blood" test --engine native
      "$out/bin/blood" build --dev -o ./smoke-dev
      ./smoke-dev | grep -F "hello from smoke"
      "$out/bin/blood" build -o ./smoke-rel
      ./smoke-rel | grep -F "hello from smoke"
    )

    mkdir -p "$TMPDIR/ffi"
    cat > "$TMPDIR/ffi/shim.c" <<'EOF'
    #include <stdint.h>
    #include <stdio.h>
    uint64_t shim_add(uint64_t a, uint64_t b) { return a + b; }
    EOF
    cat > "$TMPDIR/ffi/package.blood" <<'EOF'
    Package {
        name: "ffi_smoke"
        entry: "ffi_smoke.main"
        ffi: Ffi {
            common: Link {
                c_sources: ["shim.c"]
                c_flags: ["-Werror"]
            }
            symbols: ["shim_add"]
        }
    }
    EOF
    cat > "$TMPDIR/ffi/main.blood" <<'EOF'
    namespace ffi_smoke

    extern service Shim {
        fn add(a: u64, b: u64) -> u64 = "shim_add"
    }

    pub fn main() -> u8 {
        provide { Shim } {
            if Shim.add(20, 22) == 42 { 0 } else { 1 }
        }
    }
    EOF
    (
      cd "$TMPDIR/ffi"
      NIX_HARDENING_ENABLE=fortify3 "$out/bin/blood" build --dev -o ./ffi-dev
      ./ffi-dev
    )

    runHook postInstallCheck
  '';

  passthru.updateScript = pkgs.nix-update-script {
    extraArgs = [
      "--use-github-releases"
      "--version-regex"
      "^v([0-9]+\\.[0-9]+\\.[0-9]+)$"
    ];
  };

  meta = {
    description = "Compiler, developer tools and agent skill for the Blood programming language";
    homepage = "https://blood-lang.org";
    changelog = "https://github.com/anomalyco/blood/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "blood";
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
