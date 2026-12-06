# Limity cieplne CPU laptopa LOQ 15IRX10 (i5-13450HX): długoterminowy limit
# mocy pakietu PL1 85 -> 60 W i próg throttlingu TCC 97 -> 90 °C, w każdym
# profilu power-profiles-daemon. Zastępuje undervolting, którego firmware nie
# pozwala zrobić (OC Lock, MSR 0x194 bit 20; zapis offsetu do MSR 0x150 wraca
# jako 0 mV). Legion Space też tego nie obchodzi: jego undervolt idzie przez
# Intel XTU SDK do tego samego MSR 0x150.
#
# Pomiar 2026-12-06, profil performance, na zasilaczu (stock = 100 %):
# - obliczenia (`openssl speed -multi 16 md5`, stan ustalony po 60 s):
#   94 %, 85 °C średnio zamiast 96 °C; przy PL1 55 W już 88 %;
# - kompresja (`7z b -mmt16` przez 120 s, ograniczona pamięcią): bez straty
#   w granicach szumu pomiaru (ok. 7 %), 78-84 °C zamiast 92-94 °C;
# - jeden wątek (`7z b -mmt1`, 25 W): bez zmian, limit go nie dotyczy;
# - TCC 90 °C ścina szczyty z okna PL2 (162 W przez tau 56 s) z 98 do 91-92 °C
#   bez straty wydajności.
# Profil balanced firmware i tak trzyma CPU w ~60 W, więc zmiana działa
# głównie w performance (GameMode na czas gry, Fn+Q).
#
# Dlaczego tak: profile (platform_profile) nie zmieniają ani limitów RAPL w MSR,
# ani TCC, więc zapis przetrwa Fn+Q i GameMode; CPU bierze mniejszy z limitów
# MSR (intel-rapl:0) i MMIO (intel-rapl-mmio:0, 80 W), stąd wystarczy MSR.
# Atrybuty lenovo-wmi-other (ppt_pl1_spl, cpu_temp) działają tylko w profilu
# custom, którego power-profiles-daemon nie obsługuje. PL2 zostaje fabryczne:
# krótki boost trzyma TCC.
#
# Wybudzenie: firmware może wpisać z powrotem 85 W i 97 °C (po hibernacji na
# pewno, to pełny start BIOS-u). Offset TCC
# jądro odtwarza samo po S3 i po hibernacji (proc_thermal_pci, SIMPLE_DEV_PM_OPS
# obejmuje freeze/restore), limit RAPL tylko po S3 (rapl_pm_callback obsługuje
# wyłącznie PM_SUSPEND_PREPARE/PM_POST_SUSPEND), stąd resumeCommands.
#
# Sprawdzenie: `sudo cat /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw`
# (60000000) i `cat /sys/bus/pci/devices/0000:00:04.0/tcc_offset_degree_celsius`
# (10), także po uśpieniu, hibernacji i zmianie profilu (`powerprofilesctl set …`).
_: {
  flake.modules.nixos.hardware-LOQ-15IRX10-thermal =
    let
      raplPackageLimit = "/sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw";
      packagePowerLimitMicrowatts = toString (60 * 1000000);
      # Tjmax tego CPU to 100 °C; offset 10 = throttling od 90 °C
      # (fabrycznie 3, czyli 97 °C).
      tccOffsetCelsius = "10";
    in
    {
      # Reguły udev zamiast tmpfiles: pliki pojawiają się dopiero po
      # załadowaniu intel_rapl_msr i związaniu proc_thermal_pci, a tmpfiles z
      # `w-` po cichu pominąłby brakującą ścieżkę.
      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:0", ATTR{constraint_0_power_limit_uw}="${packagePowerLimitMicrowatts}"
        ACTION=="add|bind", SUBSYSTEM=="pci", DRIVER=="proc_thermal_pci", ATTR{tcc_offset_degree_celsius}="${tccOffsetCelsius}"
      '';

      # sleep.target wciągają suspend, hibernate i hybrid-sleep, więc to
      # (preStop sleep-actions) działa po każdym wybudzeniu.
      powerManagement.resumeCommands = ''
        if [ -w ${raplPackageLimit} ]; then
          echo ${packagePowerLimitMicrowatts} > ${raplPackageLimit}
        fi
      '';
    };
}
