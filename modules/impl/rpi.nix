# Usługi serwera domowego Raspberry Pi 4 (implementacja; opcja: my.rpi.enable w modules/impl/options.nix):
# zasoby (zRAM, swapfile, limity Nixa), sieć/Wi-Fi, SSH (LAN + tailnet),
# Nextcloud 35, Gitea, Ollama, T3 Code WWW oraz Brulion ACP + MCP.
{ inputs, ... }:
{
  flake.modules.nixos.rpi =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      inherit (config.my) site;
      inherit (pkgs.stdenv.hostPlatform) system;
      fqdn = "${config.networking.hostName}.${site.tailnet.domain}";

      wifiProfile = "home-wifi";
      wifiSecret = site.secretsDir + "/wifi.age";
      hasWifi = builtins.pathExists wifiSecret;

      t3User = "t3code";
      t3Port = 3773;
      t3Pkg = inputs.llm-agents.packages.${system}.t3code.override {
        providerPackages = with pkgs; [
          claude-code
          codex
        ];
      };
      t3Cli = pkgs.writeShellApplication {
        name = "t3code";
        runtimeInputs = with pkgs; [
          config.services.tailscale.package
          gnused
          jq
          qrencode
        ];
        text = ''
          cd /
          as_t3() { /run/wrappers/bin/sudo -u ${t3User} -H -- ${lib.getExe t3Pkg} "$@"; }
          [ "''${1:-}" = pair ] || { as_t3 "$@"; exit; }
          shift
          host=$(tailscale status --json | jq -r '.Self.DNSName // "" | rtrimstr(".")')
          [ -n "$host" ] || { echo "t3code: Tailscale niezalogowany" >&2; exit 1; }
          out=$(as_t3 pair "$@")
          token=$(sed -n 's/^Token: //p' <<<"$out")
          [ -n "$token" ] || { echo "t3code: brak tokenu w wyjściu t3 pair" >&2; exit 1; }
          url="https://$host/pair#token=$token"
          sed -n 's/^Expires: /Ważny do: /p' <<<"$out"
          printf '%s\n' "$url"
          qrencode -t ansiutf8 "$url"
        '';
      };
    in
    {
      imports = [ inputs.brulion.nixosModules.default ];

      config = lib.mkIf config.my.rpi.enable {
        assertions = [
          {
            assertion = lib.versionAtLeast config.services.nextcloud.phpPackage.version "8.4.27";
            message = "rpi: PHP ${config.services.nextcloud.phpPackage.version} jest podatne na PHP2Shell; wymagane >= 8.4.27.";
          }
          {
            assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
            message = "rpi: reguła SSH z LAN w iptables wymaga włączonego firewalla bez nftables.";
          }
        ];

        warnings = lib.optional (
          !hasWifi
        ) "rpi: brak modules/_secrets/wifi.age — Wi-Fi nie zostanie skonfigurowane.";

        boot = {
          kernel.sysctl."vm.swappiness" = 100;
          kernelParams = [ "cfg80211.ieee80211_regdom=${site.locale.wifiRegdom}" ];
          tmp.useTmpfs = true;
        };
        zramSwap.enable = true;
        swapDevices = [
          {
            device = "/var/lib/swapfile";
            size = 8192;
          }
        ];
        documentation.doc.enable = false;

        nix = {
          settings = {
            max-jobs = 2;
            cores = 2;
          };
          # Domyślny katalog buildów Nixa (/nix/var/nix/builds) leży już na SSD
          # poza tmpfs /tmp; ścieżki pod /var/tmp (1777) Nix >= 2.30 odrzuca.
          gc = {
            dates = "daily";
            options = "--delete-older-than 3d";
          };
        };

        networking = {
          networkmanager = {
            enable = true;
            ensureProfiles = lib.mkIf hasWifi {
              environmentFiles = [ config.age.secrets.wifi.path ];
              profiles.${wifiProfile} = {
                connection = {
                  id = wifiProfile;
                  type = "wifi";
                  autoconnect = true;
                  autoconnect-retries = 0;
                };
                wifi = {
                  mode = "infrastructure";
                  ssid = "$WIFI_SSID";
                  powersave = 2;
                };
                wifi-security = {
                  key-mgmt = "wpa-psk";
                  psk = "$WIFI_PSK";
                };
                ipv4.method = "auto";
                ipv6.method = "auto";
              };
            };
          };
          firewall = {
            interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
              config.services.openssh.ports;
            extraCommands = lib.concatMapStrings (
              port:
              "iptables -A nixos-fw -p tcp -s ${lib.escapeShellArg site.lan.subnet} --dport ${toString port} -j nixos-fw-accept\n"
            ) config.services.openssh.ports;
          };
        };

        programs.ssh.enableAskPassword = false;
        age.secrets = {
          brulion-acp-nextcloud = {
            file = site.secretsDir + "/brulion-acp-nextcloud.age";
            owner = "root";
            mode = "0400";
          };
          wifi = lib.mkIf hasWifi { file = wifiSecret; };
        };

        services = {
          openssh = {
            openFirewall = false;
            settings.PermitRootLogin = "prohibit-password";
          };
          fail2ban.ignoreIP = [ site.lan.subnet ];
          ollama.enable = true;

          nginx = {
            defaultListenAddresses = [
              "127.0.0.1"
              "[::1]"
            ];
            recommendedProxySettings = true;
            recommendedGzipSettings = true;
          };

          nextcloud = {
            enable = true;
            hostName = fqdn;
            https = true;
            package = pkgs.nextcloud35;
            database.createLocally = true;
            config.dbtype = "pgsql";
            maxUploadSize = "2G";
            poolSettings = {
              pm = "ondemand";
              "pm.max_children" = 24;
              "pm.max_requests" = 500;
              "pm.process_idle_timeout" = "30s";
            };
            phpOptions."opcache.interned_strings_buffer" = "16";
            settings = {
              maintenance_window_start = 1;
              trusted_domains = [ "localhost" ];
              trusted_proxies = [
                "127.0.0.1"
                "::1"
              ];
              "overwrite.cli.url" = "https://${fqdn}:8443";
            };
          };

          postgresql.settings = {
            shared_buffers = "128MB";
            work_mem = "4MB";
            maintenance_work_mem = "32MB";
            effective_cache_size = "256MB";
          };

          gitea = {
            enable = true;
            database.type = "sqlite3";
            settings = {
              server = {
                ROOT_URL = "https://${fqdn}:3000/";
                HTTP_ADDR = "127.0.0.1";
                START_SSH_SERVER = false;
                SSH_DOMAIN = fqdn;
              };
              service.DISABLE_REGISTRATION = true;
              session.COOKIE_SECURE = true;
            };
          };

          brulion-acp = {
            enable = true;
            port = 8790;
            agents.claude = {
              name = "Claude Code";
              command = lib.getExe pkgs.claude-agent-acp;
            };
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
            publicUrl = "https://${fqdn}:8790";
            extraArgs = [ "--tailscale-serve" ];
            nextcloud = {
              url = "http://localhost";
              user = site.users.nextcloud;
              folder = "Notatki";
              passwordFile = config.age.secrets.brulion-acp-nextcloud.path;
              deviceName = config.networking.hostName;
            };
          };

          brulion-mcp = {
            enable = true;
            vault = "/var/lib/brulion-acp/notebook";
            inherit (config.services.brulion-acp) user group;
            readOnly = false;
          };
        };

        users = {
          users.${t3User} = {
            isSystemUser = true;
            group = t3User;
            home = "/var/lib/${t3User}";
            shell = pkgs.bashInteractive;
          };
          groups.${t3User} = { };
        };

        systemd = {
          tmpfiles.rules = [
            "d /var/lib/${t3User} 0700 ${t3User} ${t3User} - -"
            "d /var/lib/${t3User}/.gemini 0700 ${t3User} ${t3User} - -"
            "d /var/lib/${t3User}/.gemini/config 0700 ${t3User} ${t3User} - -"
            "L+ /var/lib/${t3User}/.gemini/config/skills.json - - - - /etc/antigravity/skills.json"
          ];
          services = {
            nix-daemon.environment.TMPDIR = "/var/tmp";
            brulion-mcp = {
              wants = [ "brulion-acp.service" ];
              after = [ "brulion-acp.service" ];
            };
            t3code = {
              description = "T3 Code (127.0.0.1:${toString t3Port})";
              wantedBy = [ "multi-user.target" ];
              path = [
                pkgs.claude-code
                pkgs.gh
                pkgs.git
                pkgs.jq
                pkgs.tmux
                inputs.llm-agents.packages.${system}.antigravity-cli
                config.nix.package
              ];
              serviceConfig = {
                User = t3User;
                Group = t3User;
                ExecStart = utils.escapeSystemdExecArgs (
                  [ (lib.getExe t3Pkg) ]
                  ++ lib.splitString " " "serve --mode web --host 127.0.0.1 --port ${toString t3Port} --no-browser"
                );
                WorkingDirectory = "/var/lib/${t3User}";
                StateDirectory = t3User;
                StateDirectoryMode = "0700";
                Restart = "on-failure";
                NoNewPrivileges = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                PrivateTmp = true;
                LogFilterPatterns = [
                  "~^(Token|Pairing URL|App link):"
                  "~^ *[▀▄█][ ▀▄█]*$"
                ];
              };
            };
            NetworkManager-ensure-profiles = lib.mkIf hasWifi { restartTriggers = [ wifiSecret ]; };
            home-wifi-reconnect = lib.mkIf hasWifi {
              description = "Reactivate home-wifi after NetworkManager blocked it";
              serviceConfig = {
                Type = "oneshot";
                ExecStart = lib.getExe (
                  pkgs.writeShellApplication {
                    name = "home-wifi-reconnect";
                    runtimeInputs = [
                      config.networking.networkmanager.package
                      pkgs.gnugrep
                    ];
                    text = ''
                      nmcli -g NAME connection show --active | grep -qxF ${lib.escapeShellArg wifiProfile} ||
                        nmcli connection up ${lib.escapeShellArg wifiProfile}
                    '';
                  }
                );
                NoNewPrivileges = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                PrivateTmp = true;
              };
            };
          };
          timers.home-wifi-reconnect = lib.mkIf hasWifi {
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "5min";
              OnUnitActiveSec = "5min";
            };
          };
        };

        my.tailscale.serve = {
          "443" = {
            port = t3Port;
            users = [ t3User ];
          };
          "3000".port = config.services.gitea.settings.server.HTTP_PORT;
          "8443" = {
            port = 80;
            users = [ config.services.brulion-acp.user ];
          };
          "8790" = {
            port = 8790;
            users = [ ];
          };
        };

        environment.systemPackages =
          (with pkgs; [
            nodejs_22
            ripgrep
            ffmpeg
            python311
            claude-code
          ])
          ++ [
            t3Cli
            inputs.llm-agents.packages.${system}.antigravity-cli
            inputs.llm-agents.packages.${system}.opencode2
          ];
      };
    };
}
