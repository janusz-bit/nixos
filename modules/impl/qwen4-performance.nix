# Zasoby dla lokalnego Qwen4 na czas pracy modelu (implementacja; opcje: my.qwen4.enable
# i my.qwen4Basalt.enable w modules/impl/options.nix): pierwszeństwo do CPU (`qwen4.slice`)
# i profil zasilania `performance` (`qwen4-power.service`).
_: {
  flake.modules.nixos.qwen4-performance =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      engines =
        lib.optional config.my.qwen4.enable "qwen4"
        ++ lib.optional config.my.qwen4Basalt.enable "qwen4-basalt";
    in
    lib.mkIf (engines != [ ]) {
      systemd.slices.qwen4 = {
        description = "Lokalny Qwen4: pierwszeństwo do CPU";
        # Eksperci spoza VRAM liczą się na CPU, a każde okno czeka na najwolniejszy wątek.
        # Waga działa tylko przy braku wolnych rdzeni; pomiary: docs/DECISIONS.md.
        # Osobny slice przejmuje też nadzór oomd z system.slice.
        sliceConfig = {
          CPUWeight = 1000;
          ManagedOOMMemoryPressure = "kill";
          ManagedOOMMemoryPressureLimit = "80%";
        };
      };

      systemd.services =
        lib.genAttrs engines (_: {
          serviceConfig.Slice = "qwen4.slice";
        })
        // {
          # Blokada (hold) w power-profiles-daemon trwa, dopóki działa któryś silnik; potem wraca
          # profil wybrany przez użytkownika.
          qwen4-power = lib.mkIf config.services.power-profiles-daemon.enable {
            description = "Qwen4: profil zasilania performance na czas pracy modelu";
            wantedBy = map (name: "${name}.service") engines;
            after = [ "power-profiles-daemon.service" ];
            # Restart demona gubi blokady, a `launch` tego nie zauważa.
            partOf = [ "power-profiles-daemon.service" ];
            unitConfig.StopWhenUnneeded = true;
            serviceConfig = {
              # Root bez uprawnień (capabilities): polkit przyjmuje blokadę tylko od roota
              # albo aktywnej sesji.
              ExecStart = utils.escapeSystemdExecArgs [
                (lib.getExe config.services.power-profiles-daemon.package)
                "launch"
                "--profile"
                "performance"
                "--reason"
                "Lokalny model Qwen4"
                "--appid"
                "qwen4"
                (lib.getExe' pkgs.coreutils "sleep")
                "infinity"
              ];
              # Ręczna zmiana profilu kasuje blokadę i `launch` zatrzymany przez SIGTERM kończy się
              # wtedy błędem; po SIGKILL blokadę zwalnia zerwane połączenie D-Bus.
              KillSignal = "SIGKILL";
              SuccessExitStatus = "SIGKILL";
              CapabilityBoundingSet = "";
              LockPersonality = true;
              MemoryDenyWriteExecute = true;
              NoNewPrivileges = true;
              PrivateDevices = true;
              PrivateNetwork = true;
              PrivateTmp = true;
              ProtectClock = true;
              ProtectControlGroups = true;
              ProtectHome = true;
              ProtectHostname = true;
              ProtectKernelLogs = true;
              ProtectKernelModules = true;
              ProtectKernelTunables = true;
              ProtectProc = "invisible";
              ProtectSystem = "strict";
              RestrictAddressFamilies = [ "AF_UNIX" ];
              RestrictNamespaces = true;
              RestrictRealtime = true;
              RestrictSUIDSGID = true;
              SystemCallArchitectures = "native";
              SystemCallFilter = [
                "@system-service"
                "~@privileged"
              ];
              UMask = "0077";
            };
          };
        };
    };
}
