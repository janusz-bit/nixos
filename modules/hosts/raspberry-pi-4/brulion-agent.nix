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
# Agenci T3 Code (konto t3code) dostają ten sam notatnik jako serwer MCP po
# stdio (`brulion-cli mcp`, docs/CLI.md „MCP server”) przez gniazdo
# /run/brulion-t3code.sock: systemd przyjmuje połączenie (Accept) i uruchamia
# dla niego `brulion-cli mcp` jako brulion-acp na jego kopii, więc zmiany
# agentów T3 wysyła do Nextclouda synchronizacja brulion-acp. Dostęp daje samo
# gniazdo (t3code, 0600): bez hasła i logowania, a t3code nie dostaje plików
# notatnika, grupy ani hasła Nextclouda (dającego dostęp do całego konta).
# Zapis tak, narzędzia niszczące (zastąpienie, przeniesienie, usunięcie
# strony) nie; zmiany agentów trafiają do historii wersji. Instancja nie ma
# sieci (PrivateNetwork), więc lockdown jej nie dotyczy.
#
# Jednorazowo w T3: `claude mcp add --scope user brulion -- brulion-t3code-mcp`
# (Codex: `codex mcp add brulion -- brulion-t3code-mcp`).
#
# Pamięć: brulion-cli kilkadziesiąt MB na proces (acp i po jednym na sesję
# agenta T3), agent (Node) kilkaset MB na rozmowę z telefonu — obok Nextclouda
# i T3 Code przy 4 GB RAM; przy presji pamięci `sudo systemctl stop
# brulion-acp`. lockdown zatrzymuje brulion-acp.
#
# Sprawdzenie: `systemctl status brulion-acp brulion-t3code.socket`,
# `journalctl -u brulion-acp -b` (linie „devices of … pair without a code”
# i synchronizacji), `tailscale serve status`, z urządzenia w tailnecie
# `curl -s https://<RPi>.<tailnet>:8790/` (tekst „Brulion: AI agents …”);
# w T3 `claude mcp list` (brulion: connected), jako inne konto
# `brulion-t3code-mcp` kończy się odmową dostępu do gniazda.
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

      acp = config.services.brulion-acp;
      # Domyślny notatnik brulion-acp (services.brulion-acp.vault = null).
      vault = "/var/lib/brulion-acp/notebook";
      t3State = "/var/lib/brulion-t3code";
      t3Socket = "/run/brulion-t3code.sock";

      t3Mcp = pkgs.writeShellApplication {
        name = "brulion-t3code-mcp";
        runtimeInputs = [ pkgs.socat ];
        text = "exec socat - ${lib.escapeShellArg "UNIX-CONNECT:${t3Socket}"}";
      };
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

        nextcloud.settings.trusted_domains = [ "localhost" ];
      };

      environment.systemPackages = [ t3Mcp ];

      systemd = {
        sockets.brulion-t3code = {
          description = "Brulion: notatnik dla agentów T3 Code (MCP po stdio)";
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenStream = t3Socket;
            Accept = true;
            SocketUser = "t3code";
            SocketGroup = "t3code";
            SocketMode = "0600";
            # Proces na sesję agenta, kilkadziesiąt MB każdy przy 4 GB RAM.
            MaxConnections = 8;
          };
        };

        # Utwardzenie jak services.brulion-mcp z flake'a Brulionu, bez sieci.
        services."brulion-t3code@" = {
          description = "Brulion: MCP dla sesji agenta T3 Code";
          # Katalog notatnika tworzy StateDirectory jednostki brulion-acp.
          after = [ "brulion-acp.service" ];
          environment = {
            HOME = t3State;
            XDG_CONFIG_HOME = "${t3State}/config";
            XDG_DATA_HOME = "${t3State}/data";
            XDG_CACHE_HOME = "/var/cache/brulion-t3code";
            LANG = "C.UTF-8";
          };
          serviceConfig = {
            ExecStart = lib.escapeShellArgs [
              (lib.getExe' acp.package "brulion-cli")
              "--vault"
              vault
              "--state-dir"
              "${t3State}/device"
              "mcp"
            ];
            StandardInput = "socket";
            StandardOutput = "socket";
            StandardError = "journal";
            User = acp.user;
            Group = acp.group;
            StateDirectory = "brulion-t3code";
            StateDirectoryMode = "0700";
            CacheDirectory = "brulion-t3code";
            UMask = "0077";

            ProtectSystem = "strict";
            ProtectHome = true;
            ReadWritePaths = [ vault ];
            PrivateTmp = true;
            PrivateDevices = true;
            PrivateNetwork = true;
            NoNewPrivileges = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectKernelLogs = true;
            ProtectControlGroups = true;
            ProtectClock = true;
            ProtectHostname = true;
            ProtectProc = "invisible";
            ProcSubset = "pid";
            RestrictAddressFamilies = [ "AF_UNIX" ];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            RemoveIPC = true;
            KeyringMode = "private";
            SystemCallArchitectures = "native";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
            SystemCallErrorNumber = "EPERM";
            CapabilityBoundingSet = [ "" ];
          };
        };
      };

      customBot = {
        tailscaleServe.${toString port} = {
          inherit port;
          users = [ ];
        };
        # Agent łączy się z internetem sam (API modelu).
        lockdownServices = [ "brulion-acp" ];
      };
    };
}
