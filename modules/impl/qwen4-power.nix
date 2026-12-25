# Profil zasilania `performance` na czas pracy lokalnego Qwen4 (implementacja; opcje:
# my.qwen4.enable i my.qwen4Basalt.enable w modules/impl/options.nix). Usługa trzyma blokadę
# (hold) w power-profiles-daemon, dopóki działa `qwen4.service` albo `qwen4-basalt.service`;
# potem wraca profil wybrany przez użytkownika.
_: {
  flake.modules.nixos.qwen4-power =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      engineUnits =
        lib.optional config.my.qwen4.enable "qwen4.service"
        ++ lib.optional config.my.qwen4Basalt.enable "qwen4-basalt.service";
    in
    lib.mkIf (engineUnits != [ ] && config.services.power-profiles-daemon.enable) {
      systemd.services.qwen4-power = {
        description = "Qwen4: profil zasilania performance na czas pracy modelu";
        wantedBy = engineUnits;
        after = [ "power-profiles-daemon.service" ];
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
          # Po SIGTERM `launch` kończy się kodem 241, a po ręcznej zmianie profilu wyjątkiem;
          # zerwane połączenie D-Bus zwalnia blokadę tak samo.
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
}
