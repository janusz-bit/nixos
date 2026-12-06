# Specjalizacja `performance` laptopa: pozycja w menu Limine (pod każdą
# generacją obok „Default” i „stock”) na granie bez limitów cieplnych bazy.
# CPU dostaje PL1 85 W (cel „Performance mode UMA” z polityki DPTF BIOS-u,
# najwyższy długoterminowy limit, jaki firmware sam ustawia) i fabryczny próg
# TCC 97 °C, dGPU zegar bez blokady (do 3090 MHz). Baza trzyma PL1 60 W, TCC
# 90 °C i 2300 MHz na dGPU, co w pomiarach z hardware-LOQ-15IRX10-thermal
# kosztuje ok. 6 % CPU i 9,5 % GPU.
#
# Tak jak na CachyOS, gdzie nie ma ani tych limitów, ani thermald (chwd
# i cachyos-calamares go nie instalują): thermald zostaje wyłączony, bo jego
# tablice PSVT przy gorących czujnikach SEN3/SEN5 tną PL1 do 35-50 W, czyli
# właśnie w grze, gdy grzeje się dGPU. PL1 jest wpisany jawnie, bo bez
# thermald limit MMIO zostaje taki, jaki zostawił firmware (bywał 55 W), a CPU
# bierze niższy z dwóch. Pozostałe ustawienia (sterownik 620.85.02, RTD3,
# Dynamic Boost, GameMode z profilem performance) są takie same jak w bazie:
# nie wchodzą w drogę wydajności w grze.
#
# Specjalizacja, a nie przełącznik w biegu: limity RAPL i TCC wpisują reguły
# udev przy starcie, a `switch-to-configuration` ich nie powtarza (blokadę
# zegara GPU zdjąłby od razu, PL1 i TCC zostałyby z poprzedniego startu). Baza
# zostaje domyślna, bo Limine startuje pierwszą pozycję generacji, a `update*`
# aktywuje bazę (hosts/nixos/stock.nix).
#
# Sprawdzenie: w menu Limine „Generation N” → „performance”, po starcie
# `cat /sys/class/powercap/intel-rapl{,-mmio}:0/constraint_0_power_limit_uw`
# (oba 85000000, także po `powerprofilesctl set performance`),
# `cat /sys/bus/pci/devices/0000:00:04.0/tcc_offset_degree_celsius` (3),
# `systemctl status nvidia-clock-limit` (brak jednostki), pod obciążeniem GPU
# `nvidia-smi --query-gpu=clocks.gr --format=csv` powyżej 2300 MHz.
_: {
  flake.modules.nixos.nixos-performance = {
    specialisation.performance.configuration.customBot.thermalLimits = {
      cpuPowerLimitWatts = 85;
      tccOffsetCelsius = 3;
      gpuMaxClockMhz = null;
    };
  };
}
