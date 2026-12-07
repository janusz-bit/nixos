# Agenci AI Brulionu dla telefonu (services.brulion-acp z flake'a Brulionu,
# `brulion-cli acp serve`, docs/NIXOS.md „AI agents for the phone”): telefon
# nie uruchamia programów, więc Claude Code działa tutaj, w kopii notatnika
# synchronizowanej z Nextcloudem tego RPi, a Brulion na telefonie rozmawia
# z nim wyłącznie przez tailnet: Tailscale Serve wystawia
# https://<RPi>.<tailnet>:8790 i przekazuje ruch do `brulion-cli acp serve`
# na 127.0.0.1:8790 (długie odpytywanie, odpowiedzi czekają na telefon).
# Tę samą kopię notatnika dostają agenci T3 Code przez lokalny serwer MCP.
#
# Agent to program z powłoką: działa jako osobne konto brulion-acp (bez sudo,
# grup i sekretów poza hasłem aplikacji Nextclouda, bez dostępu do /var/lib
# innych usług), a sparowany telefon nim steruje. Parowanie bez kodu
# (`--tailscale-serve`, docs/CLI.md „In a tailnet”): serwer pyta tailscaled
# (whois), czyje urządzenie Serve przekazało, i paruje tylko urządzenia
# użytkownika, na którego zalogowany jest RPi; reszta tailnetu potrzebuje kodu
# z `brulion-acp pair`. Nagłówek Tailscale-User-Login bierze tylko wtedy, gdy
# whois nikogo nie zna, a lokalnie do portu łączy się tylko root (proxy
# tailscaled, customBot.tailscaleServe.users), więc żadne konto RPi go nie
# podrobi. Agent pochodzi z nixpkgs (claude-agent-acp), nie z `npx`.
#
# Nextcloud: przez nginx na localhost (połączenia na własne adresy tailnetu są
# odrzucane, hosts/tailscale.nix), stąd zaufana domena `localhost`. Konto
# customTop.users.nextcloud, hasło aplikacji z brulion-acp-nextcloud.age
# (root 0400, usługa dostaje je przez LoadCredential). Nowe hasło: w Nextcloudzie
# Ustawienia → Bezpieczeństwo → Urządzenia i sesje, potem na laptopie
# `cd modules/_secrets && agenix -e brulion-acp-nextcloud.age` (samo hasło).
#
# Jednorazowo:
#   1. `sudo brulion-acp login claude`: w Claude Code /login (subskrypcja).
#   2. W Brulionie na telefonie (Tailscale włączony): Ustawienia →
#      Rozszerzenia → Agenci AI → Dodaj → Agent na innym komputerze, adres
#      https://<RPi>.<tailnet>:8790, kod pusty, „Sparuj”. Urządzenie spoza
#      konta RPi: kod lub QR z `sudo brulion-acp pair` (10 minut).
#   Później: `sudo brulion-acp clients`, `sudo brulion-acp revoke --all`.
#
# Notatnik: /var/lib/brulion-acp/notebook, jedno z urządzeń notatnika
# w folderze `Notatki` tego konta (jak w ustawieniach synchronizacji
# aplikacji). Brulion nie ma cache: pierwszy build brulion-cli na RPi
# kompiluje go lokalnie.
#
# Agenci T3 Code (konto t3code) dostają ten sam notatnik jako serwer MCP
# (services.brulion-mcp, `brulion-cli mcp serve`, docs/NIXOS.md „Remote MCP
# server”) na 127.0.0.1:8780: działa jako brulion-acp na jego kopii, więc
# zmiany agentów T3 wysyła do Nextclouda synchronizacja brulion-acp, a t3code
# nie dostaje plików notatnika, grupy ani hasła Nextclouda (dające dostęp do
# całego konta). Każde połączenie loguje się przez OAuth hasłem właściciela,
# strona zgody decyduje, czy agent może zapisywać; narzędzia niszczące
# (zastąpienie, przeniesienie, usunięcie strony) są wyłączone. Port zostaje
# na RPi (bez Serve i firewalla); pozostałe konta lokalne bez hasła dostają 401.
#
# Jednorazowo dla T3:
#   3. `sudo brulion-mcp password`; do tego czasu brulion-mcp kończy start
#      kodem 5 („No password is set”), a switch zgłasza nieudaną jednostkę.
#   4. Jako t3code: `claude mcp add --scope user --transport http brulion
#      http://127.0.0.1:8780/mcp`, potem `claude mcp login brulion
#      --no-browser`: wypisuje adres logowania i czeka na przekierowanie na
#      localhost. Strony logowania i zgody (bez skryptów) przejść na RPi, np.
#      w3m (`nix run nixpkgs#w3m -- '<adres>'`) w drugim terminalu T3: hasło,
#      zgoda, przekierowanie trafia do czekającego Claude Code. Codex:
#      `codex mcp add brulion --url http://127.0.0.1:8780/mcp` sam zaczyna
#      takie logowanie.
#   Później: `sudo brulion-mcp clients`, `sudo brulion-mcp revoke --all`.
#
# Pamięć: brulion-cli kilkadziesiąt MB (dwa procesy: acp i mcp), agent (Node)
# kilkaset MB na rozmowę z telefonu — obok Nextclouda i T3 Code przy 4 GB RAM;
# przy presji pamięci `sudo systemctl stop brulion-acp`. lockdown zatrzymuje
# obie usługi.
#
# Sprawdzenie: `systemctl status brulion-acp brulion-mcp`,
# `journalctl -u brulion-acp -b` (linie „devices of … pair without a code”
# i synchronizacji), `tailscale serve status`, z urządzenia w tailnecie
# `curl -s https://<RPi>.<tailnet>:8790/` (tekst „Brulion: AI agents …”);
# na RPi `curl -si http://127.0.0.1:8780/mcp` (401 z WWW-Authenticate),
# w T3 `claude mcp list` (brulion: connected).
{ inputs, ... }:
{
  flake.modules.nixos.rpi-brulion-agent =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      host = "${config.networking.hostName}.${config.customTop.tailnet.domain}";
      port = 8790;
    in
    {
      imports = [ inputs.brulion.nixosModules.default ];

      age.secrets.brulion-acp-nextcloud = {
        file = config.customTop.secretsDir + "/brulion-acp-nextcloud.age";
        # Czyta go systemd (LoadCredential) jako root.
        owner = "root";
        mode = "0400";
      };

      services = {
        brulion-acp = {
          enable = true;
          inherit port;
          agents.claude = {
            name = "Claude Code";
            command = lib.getExe pkgs.claude-agent-acp;
          };
          # claude: do `sudo brulion-acp login claude`; reszta: polecenia agenta.
          path = with pkgs; [
            bashInteractive
            coreutils
            findutils
            gnugrep
            gnused
            git
            ripgrep
            claude-code
          ];
          publicUrl = "https://${host}:${toString port}";
          # Moduł nie ma opcji dla tego trybu (aplikacja na laptopie
          # uruchamia go tak samo przy własnym Serve).
          extraArgs = [ "--tailscale-serve" ];
          nextcloud = {
            url = "http://localhost";
            user = config.customTop.users.nextcloud;
            folder = "Notatki";
            passwordFile = config.age.secrets.brulion-acp-nextcloud.path;
            deviceName = config.networking.hostName;
          };
        };

        brulion-mcp = {
          enable = true;
          # Domyślny notatnik brulion-acp (services.brulion-acp.vault = null).
          vault = "/var/lib/brulion-acp/notebook";
          inherit (config.services.brulion-acp) user group;
          # O zapisie decyduje strona zgody, osobno dla każdego agenta.
          readOnly = false;
        };

        nextcloud.settings.trusted_domains = [ "localhost" ];
      };

      # Katalog notatnika tworzy StateDirectory jednostki brulion-acp, a bez
      # niego BindPaths brulion-mcp kończy start błędem.
      systemd.services.brulion-mcp = {
        wants = [ "brulion-acp.service" ];
        after = [ "brulion-acp.service" ];
      };

      customBot = {
        tailscaleServe.${toString port} = {
          inherit port;
          users = [ ];
        };
        # Agent łączy się z internetem sam (API modelu); serwer MCP pobiera
        # dokumenty metadanych klientów OAuth z internetu.
        lockdownServices = [
          "brulion-acp"
          "brulion-mcp"
        ];
      };
    };
}
