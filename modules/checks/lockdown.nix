# Test VM lockdown (modules/hosts/base/lockdown.nix): `lockdown on` zamyka
# porty otwarte w firewallu (TCP, UDP, zakresy, IPv4+IPv6), zrywa już otwarte
# połączenia i zatrzymuje usługę z customBot.lockdownServices (z zachowaniem jej
# własnego ConditionPathExists), a SSH zostaje osiągalny z drugiej maszyny
# (także gdy openFirewall wpisał 22 do allowedTCPPorts). Stan przeżywa reload
# firewalla, ponowny start multi-user.target (to robi switch-to-configuration)
# i reboot; `lockdown off` przywraca porty i usługę.
#
# Uruchomienie: nix build -L .#checks.<system>.lockdown (wymaga kvm).
{ self, lib, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      # Jak Syncthing / Steam Remote Play: port TCP, port UDP i zakres TCP.
      openPort = 8000;
      openUdpPort = 8001;
      rangePort = 8101;
      # Jak backend tunelu: port poza firewallem, sieć dochodzi inną drogą.
      backendPort = 9000;
      python = lib.getExe pkgs.python3;
      httpServer = port: {
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = "${python} -m http.server ${toString port}";
          DynamicUser = true;
        };
      };
      udpEcho = pkgs.writeText "udp-echo.py" ''
        import socket, sys
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.bind(("0.0.0.0", int(sys.argv[1])))
        while True:
            data, addr = s.recvfrom(1024)
            s.sendto(b"pong:" + data, addr)
      '';
      tcpEcho = pkgs.writeText "tcp-echo.py" ''
        import socketserver, sys

        class Handler(socketserver.BaseRequestHandler):
            def handle(self):
                while chunk := self.request.recv(1024):
                    self.request.sendall(chunk)

        class Server(socketserver.ThreadingTCPServer):
            allow_reuse_address = True
            daemon_threads = True

        with Server(("0.0.0.0", int(sys.argv[1])), Handler) as srv:
            srv.serve_forever()
      '';
      estabProbe = pkgs.writeText "estab-probe.py" ''
        import os, socket, sys, time

        s = socket.create_connection(("server", int(sys.argv[1])), timeout=3)
        s.settimeout(2)
        s.sendall(b"ok")
        assert s.recv(2) == b"ok"
        open("/tmp/estab.ready", "w").close()
        while not os.path.exists("/tmp/estab.go"):
            time.sleep(0.05)
        try:
            s.sendall(b"after")
            data = s.recv(5)
            result = "open" if data == b"after" else "cut"
        except OSError:
            result = "cut"
        with open("/tmp/estab.rc.tmp", "w") as f:
            f.write(result)
        os.replace("/tmp/estab.rc.tmp", "/tmp/estab.rc")
      '';
    in
    {
      checks.lockdown = pkgs.testers.runNixOSTest {
        name = "lockdown";
        nodes = {
          server = {
            imports = [
              self.modules.nixos.base-options
              self.modules.nixos.base-lockdown
            ];
            services.openssh.enable = true;
            networking.firewall = {
              allowedTCPPorts = [ openPort ];
              allowedUDPPorts = [ openUdpPort ];
              allowedTCPPortRanges = [
                {
                  from = 8100;
                  to = 8102;
                }
              ];
            };
            systemd.services = {
              open-port = httpServer openPort;
              open-udp = {
                wantedBy = [ "multi-user.target" ];
                serviceConfig = {
                  ExecStart = "${python} ${udpEcho} ${toString openUdpPort}";
                  DynamicUser = true;
                };
              };
              open-range = {
                wantedBy = [ "multi-user.target" ];
                serviceConfig = {
                  ExecStart = "${python} ${tcpEcho} ${toString rangePort}";
                  DynamicUser = true;
                };
              };
              tunnel-backend = httpServer backendPort // {
                # Sprawdza, czy ConditionPathExists z base-lockdown scala się
                # z istniejącym warunkiem jednostki zamiast go nadpisać.
                unitConfig.ConditionPathExists = [ "/etc/os-release" ];
              };
            };
            customBot.lockdownServices = [ "tunnel-backend" ];
          };
          client = { };
        };

        testScript = ''
          udp_probe = (
              "${python} -c 'import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); "
              "s.settimeout(2); s.sendto(b\"hi\", (\"server\", ${toString openUdpPort})); "
              "assert s.recvfrom(1024)[0] == b\"pong:hi\"'"
          )

          def lockdown_holds():
              server.fail("systemctl is-active tunnel-backend.service")
              # warunek pominął start, a nie oblał jednostki
              server.fail("systemctl is-failed tunnel-backend.service")
              client.fail("curl -sf --max-time 3 http://server:${toString openPort}/")
              client.fail(udp_probe)
              client.fail("nc -z -w 3 server ${toString rangePort}")
              client.succeed("nc -z -w 3 server 22")
              server.succeed("curl -sf --max-time 3 http://localhost:${toString openPort}/")
              # reguły blokujące trafiły także do ip6tables
              v6 = server.succeed("ip6tables -S nixos-fw")
              for fragment in ("--dport ${toString openPort}", "--dport ${toString openUdpPort}", "--dport 8100:8102"):
                  assert fragment in v6, f"brak {fragment} w ip6tables:\n{v6}"

          start_all()
          server.wait_for_unit("sshd.service")
          server.wait_for_open_port(${toString openPort})
          server.wait_for_open_port(${toString rangePort})
          server.wait_for_open_port(${toString backendPort})
          server.wait_for_unit("open-udp.service")
          client.wait_for_unit("multi-user.target")

          with subtest("before lockdown: TCP, UDP, range reachable and ConditionPathExists merged"):
              client.succeed("curl -sf --max-time 3 http://server:${toString openPort}/")
              client.succeed(udp_probe)
              client.succeed("nc -z -w 3 server ${toString rangePort}")
              assert "wyłączony" in server.succeed("lockdown status")
              conds = server.succeed("systemctl cat tunnel-backend.service")
              assert "ConditionPathExists=/etc/os-release" in conds, conds
              assert "ConditionPathExists=!/var/lib/network-lockdown" in conds, conds
              rc, _ = server.execute("lockdown bogus")
              assert rc == 2, f"oczekiwano kodu 2, dostano {rc}"

          with subtest("lockdown on: closes TCP/UDP/range, cuts established TCP, stops backend, keeps SSH"):
              # Otwórz stałe połączenie TCP na porcie z zakresu, potem włącz lockdown:
              # -I przed ESTABLISHED,RELATED ma natychmiast zerwać ruch po tym gnieździe.
              client.succeed("rm -f /tmp/estab.ready /tmp/estab.go /tmp/estab.rc /tmp/estab.rc.tmp")
              client.succeed(
                  "${python} ${estabProbe} ${toString rangePort} </dev/null >/dev/null 2>&1 &"
              )
              client.wait_for_file("/tmp/estab.ready")
              server.succeed("lockdown on")
              # Idempotencja: ponowne wywołanie nie psuje reguł ani statusu.
              server.succeed("lockdown on")
              client.succeed("touch /tmp/estab.go")
              client.wait_for_file("/tmp/estab.rc")
              assert client.succeed("cat /tmp/estab.rc").strip() == "cut", "lockdown nie zerwał otwartego połączenia TCP"
              lockdown_holds()
              assert "WŁĄCZONY" in server.succeed("lockdown status")

          with subtest("survives firewall reload and multi-user.target restart"):
              server.succeed("systemctl reload firewall.service")
              server.succeed("systemctl start multi-user.target")
              lockdown_holds()

          with subtest("survives reboot"):
              server.shutdown()
              server.start()
              server.wait_for_unit("sshd.service")
              server.wait_for_open_port(${toString openPort})
              server.wait_for_open_port(${toString rangePort})
              server.wait_for_unit("open-udp.service")
              lockdown_holds()

          with subtest("lockdown off: ports, backend and status restored"):
              server.succeed("lockdown off")
              server.wait_for_open_port(${toString backendPort})
              server.succeed("systemctl is-active tunnel-backend.service")
              client.succeed("curl -sf --max-time 3 http://server:${toString openPort}/")
              client.succeed(udp_probe)
              client.succeed("nc -z -w 3 server ${toString rangePort}")
              assert "wyłączony" in server.succeed("lockdown status")
        '';
      };
    };
}
