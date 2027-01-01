# Serwer MCP (stdio) dla lokalnego SearXNG — patrz packages/searxng-mcp/server.mjs.
# Rejestrowany przez Pi Roam w ~/.config/pi/mcp.json (/etc/pi/mcp.json).
{ lib, pkgs }:
pkgs.stdenv.mkDerivation {
  pname = "searxng-mcp";
  version = "0.1.0";

  src = ./searxng-mcp;

  nativeBuildInputs = [ pkgs.makeWrapper ];

  installPhase = ''
    runHook preInstall
    install -Dm644 server.mjs $out/libexec/server.mjs
    makeWrapper ${lib.getExe pkgs.nodejs} $out/bin/searxng-mcp \
      --add-flags "$out/libexec/server.mjs"
    runHook postInstall
  '';

  meta = {
    description = "Minimal MCP stdio server for a local SearXNG instance";
    homepage = "https://github.com/searxng/searxng";
    license = lib.licenses.mit;
    mainProgram = "searxng-mcp";
    platforms = lib.platforms.all;
  };
}