# cpu-xray (jasontitus/cpu-xray): profiler CPU (CLI) i skill agentów, który go wywołuje.
# Upstream nie taguje wydań, a SKILL.md to instrukcje dla agentów, więc rev podbija się
# ręcznie, po przejrzeniu zmian w `skills/`.
{ lib, pkgs }:
pkgs.python3Packages.buildPythonApplication {
  pname = "cpu-xray";
  version = "0.2.0-unstable-2026-12-22";
  pyproject = true;

  src = pkgs.fetchFromGitHub {
    owner = "jasontitus";
    repo = "cpu-xray";
    rev = "65ff59ba939e8b22fb5ede905fbb33866fd8230b";
    hash = "sha256-1MJ4v3/M4UKxNn3XAVEuQ++en6w8Wi4+DpFY8cWjrQg=";
  };

  # linux_perf.py: na hybrydowym Intelu perf wypisuje osobno cpu_atom i cpu_core, a upstream
  # czyta tylko pierwszy wiersz (temporary-fixes.md #24).
  # Runner C budujemy tutaj: upstream kompiluje go do ~/.cache pod nazwą zależną tylko od
  # źródła, więc po GC starego glibc zostałaby binarka bez loadera.
  postPatch = ''
    substituteInPlace src/cpu_xray/profiler.py --replace-fail \
      'target = out_bin or (_get_cache_root() / "bin" / f"cpu_runner-{source_tag}")' \
      "target = out_bin or Path(\"$out/libexec/cpu-xray/cpu_runner\")"
    substituteInPlace src/cpu_xray/linux_perf.py --replace-fail \
      'first = next((line for line in result.stderr.splitlines() if line and not line.startswith("#")), "")' \
      'first = max((line for line in result.stderr.splitlines() if line and not line.startswith("#")), key=lambda line: int(value) if (value := line.split(",", 1)[0]).isdigit() else -1, default="")'
    substituteInPlace src/cpu_xray/compilation.py --replace-fail \
      '"/usr/include", "/usr/lib",' '"/nix/store", "/usr/include", "/usr/lib",'
    substituteInPlace src/cpu_xray/pr_dossier.py --replace-fail \
      '"/usr/bin:/bin:/usr/local/bin"' '"${lib.makeBinPath [ pkgs.git ]}"'
  '';

  build-system = [ pkgs.python3Packages.setuptools ];
  dependencies = [ pkgs.python3Packages.capstone ];

  postBuild = ''
    $CC -O2 -Wall -Wextra src/cpu_xray/native/cpu_runner.c -o cpu_runner
  '';

  postInstall = ''
    install -Dm755 cpu_runner $out/libexec/cpu-xray/cpu_runner

    skill=$out/share/cpu-xray/skill
    mkdir -p $out/share/cpu-xray
    cp -r skills/cpu-xray $skill
    ln -sf $out/bin/cpu-xray $skill/scripts/cpu-xray
    cat >> $skill/SKILL.md <<'EOF'

    ## This machine (NixOS)

    - `cpu-xray` is on `PATH` with its own perf, Valgrind, strace, Clang and LLVM tools. Never run the upstream `install.sh`.
    - Run `hunt`, `iterate` and `confirm` from the same project dev shell (`nix develop`) that built the baseline. Bundled tools are only a fallback at the end of `PATH`, so outside that shell `iterate` could rebuild with a different compiler and report a false speedup.
    - Rust, Zig and Go toolchains are not bundled; they come from the project's dev shell.
    - Nix dev shells drop `-march=native` unless `NIX_ENFORCE_NO_NATIVE=0` is set. Set it for both the baseline and the candidate, or use an explicit `-march=<cpu>`.
    - Nix linkers add no build-id, and without it the hot code is not inspected: link the baseline with `-Wl,--build-id`.
    - On a hybrid Intel CPU, prefix `hunt`, `iterate` and `confirm` with `taskset -c "$(cat /sys/devices/cpu_core/cpus)"`; runs that land on E-cores fail the controls.
    EOF
  '';

  # LC_NUMERIC: przy pl_PL strace drukuje ułamki z przecinkiem, których parser nie czyta
  # (temporary-fixes.md #24).
  # Narzędzia na końcu PATH, żeby kompilator projektu miał pierwszeństwo przed dołączonym.
  makeWrapperArgs = [
    "--set"
    "LC_NUMERIC"
    "C"
    "--suffix"
    "PATH"
    ":"
    (lib.makeBinPath (
      with pkgs;
      [
        binutils
        git
        llvmPackages.clang
        llvmPackages.llvm
        perf
        strace
        valgrind
      ]
    ))
  ];

  pythonImportsCheck = [ "cpu_xray.cli" ];

  meta = {
    description = "CPU hotspot profiler and controlled benchmark harness for coding agents";
    homepage = "https://github.com/jasontitus/cpu-xray";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "cpu-xray";
  };
}
