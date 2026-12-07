# Zasoby małego serwera (4 GB RAM, dysk SSD): swap w zRAM i 8 GB pliku na
# SSD, /tmp w RAM-ie (ale katalog buildów Nixa na SSD, żeby kompilacje nie
# zapełniały 2 GiB tmpfs), ograniczone max-jobs i cores, częstsze GC sklepu
# Nix i bez dokumentacji /share/doc.
_: {
  flake.modules.nixos.rpi-resources = _: {
    boot = {
      kernel.sysctl."vm.swappiness" = 100;
      tmp.useTmpfs = true;
    };

    zramSwap.enable = true;
    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 8192; # MiB
      }
    ];

    nix = {
      settings = {
        # max-jobs=2 przy cores=0 (4 wątki na job) uruchamiałoby do 8 kompilatorów
        # naraz na 4 GB RAM; 2 wątki na job trzymają równoległość w ryzach.
        max-jobs = 2;
        cores = 2;
        # /tmp jest 2 GiB w RAM-ie (useTmpfs): lokalne buildy (kernel, brulion-cli,
        # t3code) muszą budować na SSD, inaczej kończą się ENOSPC lub OOM.
        build-dir = "/var/tmp/nix-builds";
      };
      # Częstsze GC na małym dysku (nadpisuje mkDefault z base-nix).
      gc = {
        dates = "daily";
        options = "--delete-older-than 3d";
      };
    };

    systemd = {
      tmpfiles.rules = [ "d /var/tmp/nix-builds 0755 root root -" ];
      services.nix-daemon.environment.TMPDIR = "/var/tmp";
    };

    # Serwer headless nie potrzebuje /share/doc. Przy okazji nie buduje się
    # python3.11-doc (python311 z tools.nix), które pada na nixpkgs#499166
    # (zamknięty wpis w temporary-fixes.md; błąd wróci z dokumentacją).
    documentation.doc.enable = false;
  };
}
