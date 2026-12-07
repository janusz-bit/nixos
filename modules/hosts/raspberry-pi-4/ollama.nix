# Lokalna Ollama na RPi: endpoint providera `ollama` Prime Agenta (ai.models,
# localhost:11434), przez który idą też modele chmurowe `:cloud` — demon
# przekazuje je do ollama.com z kluczem OLLAMA_API_KEY (wstrzykuje go
# base-agenix razem z regułą owner na localhost:11434 i wpisem lockdown).
# Słucha tylko na localhost.
#
# Sprawdzenie: `systemctl status ollama`,
# `curl -s http://127.0.0.1:11434/api/version`.
_: {
  flake.modules.nixos.rpi-ollama = _: {
    services.ollama.enable = true;
  };
}
