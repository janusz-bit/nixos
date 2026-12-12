# Plugin tapety Waywallen dla KDE Plasma 6 (oficjalny wariant "embed").
{ lib, pkgs }:
pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "waywallen-kde-plugin";
  version = "0.4.9";

  src = pkgs.fetchurl {
    url = "https://github.com/waywallen/waywallen-display/releases/download/v${finalAttrs.version}/waywallen-kde-${finalAttrs.version}-x86_64.zip";
    hash = "sha256-Epy6SMrod03zB8Uh2lhi4UMPTDxxDgoACRIsu8/OYEk=";
  };

  dontConfigure = true;
  dontBuild = true;
  dontPatchELF = true;
  nativeBuildInputs = [ pkgs.unzip ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/plasma/wallpapers/org.waywallen.kde
    cp -r . $out/share/plasma/wallpapers/org.waywallen.kde/
    runHook postInstall
  '';

  passthru.updateScript = pkgs.nix-update-script { };

  meta = {
    description = "Waywallen KDE Plasma 6 wallpaper plugin (official embed package)";
    homepage = "https://github.com/waywallen/waywallen-display";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
