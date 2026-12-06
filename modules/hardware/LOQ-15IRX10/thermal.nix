# Limity cieplne laptopa LOQ 15IRX10, w każdym profilu power-profiles-daemon:
# CPU (i5-13450HX) długoterminowy limit mocy pakietu PL1 85 -> 60 W i próg
# throttlingu TCC 97 -> 90 °C, dGPU (RTX 5060 Laptop) maksymalny zegar
# rdzenia 2300 MHz. Zastępuje undervolting, którego firmware nie pozwala zrobić
# (OC Lock, MSR 0x194 bit 20; zapis offsetu do MSR 0x150 wraca jako 0 mV).
# Legion Space też tego nie obchodzi: jego undervolt CPU idzie przez Intel XTU
# SDK do tego samego MSR 0x150, a „OC” GPU to same offsety zegara (NVAPI).
#
# Pomiar 2026-12-06, profil performance, na zasilaczu (stock = 100 %):
# - CPU, obliczenia (`openssl speed -multi 16 md5`, stan ustalony po 60 s):
#   94 %, 85 °C średnio zamiast 96 °C; przy PL1 55 W już 88 %;
# - CPU, kompresja (`7z b -mmt16` przez 120 s, ograniczona pamięcią): bez
#   straty w granicach szumu pomiaru (ok. 7 %), 78-84 °C zamiast 92-94 °C;
# - CPU, jeden wątek (`7z b -mmt1`, 25 W): bez zmian, limit go nie dotyczy;
# - TCC 90 °C ścina szczyty z okna PL2 (162 W przez tau 56 s) z 98 do 91-92 °C
#   bez straty wydajności;
# - dGPU (`llama-bench -p 2048` przez 90 s, CUDA): 90,5 %, 69 W zamiast 94 W,
#   75 °C średnio zamiast 84 °C (szczyt 78 zamiast 87, czyli zamiast limitu
#   firmware); karta skaluje się prawie liniowo z zegarem (2100 MHz: 84 %).
# Profil balanced firmware i tak trzyma CPU w ~60 W, więc limit CPU działa
# głównie w performance (GameMode na czas gry, Fn+Q).
#
# Dlaczego tak: CPU bierze mniejszy z limitów MSR (intel-rapl:0) i MMIO
# (intel-rapl-mmio:0), więc ustawione są oba: MMIO bywał 55, 80 albo 85 W
# zależnie od tego, kto pisał ostatni, a 55 W to już 88 %. Wejście w profil
# performance (platform_profile: power-profiles-daemon, GameMode) każe firmware
# wpisać do MMIO PL1 80 W i PL2 152 W (zmierzone 2026-12-06; MSR i TCC bez
# zmian, pozostałe profile niczego nie piszą). Firmware pisze synchronicznie,
# ok. 4 ms przed zdarzeniem change urządzenia platform-profile, więc reguła
# udev na to zdarzenie wpisuje PL1 ponownie; PL2 zostaje taki, jaki wybrał
# firmware.
# thermald jest wyłączony: z `--adaptive` (hardware-lenovo) wykonuje politykę
# Intel DPTF z BIOS-u (`thermald --no-daemon --adaptive --loglevel=info`: cele
# „Performance mode UMA” PL1 85 W, „... DIS” i „Balance” 55 W, tablice PSVT
# tną do 35-50 W przy gorących czujnikach SEN3/SEN5) i przy każdym starcie oraz
# zmianie warunków nadpisuje oba limity (sprawdzone: 60 W -> 85 W kilka sekund
# po `systemctl restart thermald`). Temperaturę rdzenia trzyma tu TCC 90 °C.
# Atrybuty lenovo-wmi-other (ppt_pl1_spl, cpu_temp, gpu_nv_ctgp, gpu_temp)
# działają tylko w profilu custom, którego power-profiles-daemon nie obsługuje.
# PL2 zostaje fabryczne: krótki boost trzyma TCC. Na GPU limit zegara zamiast
# mocy: `nvidia-smi -pl` na tym laptopie nie działa (limit mocy ustala
# firmware), a niższy zegar to też niższe napięcie z krzywej V-F.
#
# Wybudzenie: firmware może wpisać z powrotem 85 W i 97 °C (po hibernacji na
# pewno, to pełny start BIOS-u). Offset TCC jądro odtwarza samo po S3 i po
# hibernacji (proc_thermal_pci, SIMPLE_DEV_PM_OPS obejmuje freeze/restore),
# limit RAPL tylko po S3 (rapl_pm_callback obsługuje wyłącznie
# PM_SUSPEND_PREPARE/PM_POST_SUSPEND), stąd resumeCommands. Blokadę zegara
# GPU też ponawiają, bo nie sprawdzono, czy sterownik odtwarza ją po uśpieniu
# (RTD3 nie działało w czasie pomiaru, więc runtime D3 też nie był testowany).
#
# Wartości wyżej są domyślne (opcje customBot.thermalLimits.*): specjalizacja
# performance (hosts/nixos/performance.nix) podnosi PL1 do 85 W, przywraca
# fabryczne TCC i zdejmuje blokadę zegara GPU, a `stock` wyłącza moduł
# i zostawia limity firmware z thermald.
#
# Sprawdzenie: `cat /sys/class/powercap/intel-rapl{,-mmio}:0/constraint_0_power_limit_uw`
# (oba 60000000), `systemctl is-active thermald` (inactive), `cat /sys/bus/pci/devices/0000:00:04.0/tcc_offset_degree_celsius`
# (10), `systemctl status nvidia-clock-limit` i pod obciążeniem GPU
# `nvidia-smi --query-gpu=clocks.gr --format=csv` (najwyżej 2300 MHz; bez
# blokady ok. 2500; `-q -d PERFORMANCE` blokady nie pokazuje); także po
# uśpieniu, hibernacji i zmianie profilu (`powerprofilesctl set …`).
_: {
  flake.modules.nixos.hardware-LOQ-15IRX10-thermal =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.customBot.thermalLimits;
      raplZones = [
        "intel-rapl:0"
        "intel-rapl-mmio:0"
      ];
      packagePowerLimitMicrowatts = toString (cfg.cpuPowerLimitWatts * 1000000);
      # Ponowny zapis PL1 po zmianie profilu i po wybudzeniu (nagłówek).
      applyPackagePowerLimit = pkgs.writeShellApplication {
        name = "apply-package-power-limit";
        text = lib.concatMapStrings (
          zone:
          let
            limitFile = lib.escapeShellArg "/sys/class/powercap/${zone}/constraint_0_power_limit_uw";
          in
          ''
            if [ -w ${limitFile} ]; then
              echo ${packagePowerLimitMicrowatts} > ${limitFile}
            fi
          ''
        ) raplZones;
      };
      nvidiaSmi = lib.getExe' config.hardware.nvidia.package.bin "nvidia-smi";
    in
    {
      # Wyłącza je specjalizacja stock (hosts/nixos/stock.nix), wartości
      # podnosi specjalizacja performance (hosts/nixos/performance.nix).
      options.customBot.thermalLimits = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Limity cieplne CPU i dGPU laptopa LOQ 15IRX10 (PL1, TCC, zegar GPU).";
        };
        cpuPowerLimitWatts = lib.mkOption {
          type = lib.types.ints.between 15 162;
          default = 60;
          description = "Długoterminowy limit mocy pakietu CPU (PL1, RAPL MSR i MMIO) w watach; fabrycznie 85, PL2 162.";
        };
        tccOffsetCelsius = lib.mkOption {
          type = lib.types.ints.between 0 63;
          # Tjmax tego CPU to 100 °C; offset 10 = throttling od 90 °C
          # (fabrycznie 3, czyli 97 °C).
          default = 10;
          description = "Offset TCC: throttling CPU od (100 - offset) °C.";
        };
        gpuMaxClockMhz = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = 2300;
          description = "Maksymalny zegar rdzenia dGPU (nvidia-smi --lock-gpu-clocks) w MHz; null = bez blokady.";
        };
      };

      config = lib.mkIf cfg.enable {
        # Reguły udev zamiast tmpfiles: pliki pojawiają się dopiero po
        # załadowaniu intel_rapl_msr i związaniu proc_thermal_pci, a tmpfiles z
        # `w-` po cichu pominąłby brakującą ścieżkę.
        services.udev.extraRules =
          lib.concatMapStrings (zone: ''
            ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="${zone}", ATTR{constraint_0_power_limit_uw}="${packagePowerLimitMicrowatts}"
          '') raplZones
          + ''
            ACTION=="add|bind", SUBSYSTEM=="pci", DRIVER=="proc_thermal_pci", ATTR{tcc_offset_degree_celsius}="${toString cfg.tccOffsetCelsius}"
            ACTION=="change", SUBSYSTEM=="platform-profile", RUN+="${lib.getExe applyPackagePowerLimit}"
          '';

        # Nadpisuje `services.thermald.enable = true` z hardware-lenovo: jego
        # polityka DPTF przestawia limity RAPL ustawione wyżej (nagłówek).
        services.thermald.enable = lib.mkForce false;

        # Dolna granica 0: w spoczynku karta dalej schodzi do najniższego zegara.
        # Sterownik nvidia ładuje udev, więc przy starcie /dev/nvidia* może
        # jeszcze nie istnieć: stąd ponawianie.
        systemd.services.nvidia-clock-limit = lib.mkIf (cfg.gpuMaxClockMhz != null) {
          description = "Limit zegara rdzenia dGPU NVIDIA";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-modules-load.service" ];
          startLimitIntervalSec = 120;
          startLimitBurst = 10;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${nvidiaSmi} --lock-gpu-clocks=0,${toString cfg.gpuMaxClockMhz}";
            ExecStop = "${nvidiaSmi} --reset-gpu-clocks";
            Restart = "on-failure";
            RestartSec = 5;
            NoNewPrivileges = true;
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
          };
        };

        # sleep.target wciągają suspend, hibernate i hybrid-sleep, więc to
        # (preStop sleep-actions) działa po każdym wybudzeniu.
        powerManagement.resumeCommands = ''
          ${lib.getExe applyPackagePowerLimit}
        ''
        + lib.optionalString (cfg.gpuMaxClockMhz != null) ''
          systemctl restart --no-block nvidia-clock-limit.service
        '';
      };
    };
}
