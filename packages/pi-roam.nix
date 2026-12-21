# Pi Roam (earendil-works/pi, apps/roam): serwer agentów w przeglądarce, gotowe archiwa
# kanału stable (Node, demony pi-env, Pi Roam). `pi-roam.json` to niezmieniony manifest
# upstreamu (nazwy i SHA-256), który podmienia `flake-update`; dl.earendil.com usuwa pliki
# spoza bieżącego manifestu po 30 dniach. Układ katalogów jak w `apps/roam/docs/install.md`;
# łatany jest tylko Node (nixpkgs ma starszy niż wymagany), reszta to JS i binaria statyczne.
{ lib, pkgs }:
let
  manifest = lib.importJSON ./pi-roam.json;
  fetchPiece =
    piece:
    pkgs.fetchurl {
      url = "https://dl.earendil.com/pi-roam/stable/files/${piece.file}";
      inherit (piece) sha256;
    };
in
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "pi-roam";
  version = manifest.build;

  src = fetchPiece manifest.pieces.pi-roam;
  node = fetchPiece manifest.pieces.node.linux-x64;
  piEnv = map fetchPiece (lib.attrValues manifest.pieces.piEnv);

  sourceRoot = ".";
  nativeBuildInputs = [ pkgs.patchelf ];

  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    app=$out/share/pi-roam
    mkdir -p "$app/node" "$app/pi-env" "$out/bin"
    cp -a bin node_modules "$app/"
    tar -xzf ${finalAttrs.node} -C "$app/node"
    for daemon in ${toString finalAttrs.piEnv}; do
      tar -xzf "$daemon" -C "$app/pi-env"
    done
    patchelf --set-interpreter ${pkgs.bintools.dynamicLinker} \
      --add-rpath ${lib.makeLibraryPath [ (lib.getLib pkgs.stdenv.cc.cc) ]} \
      "$app/node/bin/node"
    ln -s "$app/bin/pi-roam" "$out/bin/pi-roam"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    HOME=$TMPDIR "$out/bin/pi-roam" paths --json >/dev/null
    test -x "$out/share/pi-roam/node_modules/@earendil-works/pi-env/bin/pi-env-linux-x64/pi-env"
    runHook postInstallCheck
  '';

  meta = {
    description = "Self-hosted browser workspace where people and Pi agents work together";
    homepage = "https://pi.dev/roam";
    license = lib.licenses.mit;
    mainProgram = "pi-roam";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [
      binaryBytecode
      binaryNativeCode
    ];
  };
})
