# Snapper na laptopie: dzienne snapshoty timeline podwolumenów btrfs / i
# /home (układ z disko.nix), z których zostaje tylko najnowszy dzienny i tygodniowy;
# customBot.defaultUser obsługuje snapshoty /home z CLI bez roota (ALLOW_USERS),
# a snapshoty / wymagają roota (`sudo snapper -c root …` lub btrfs-assistant przez
# pkexec).
#
# Uwaga przy reinstalacji: podwolumeny /.snapshots i /home/.snapshots są
# zagnieżdżone w /root i /home (obecny układ dysku); przy nowym formatowaniu
# w disko.nix lepiej wydzielić je jako płaskie podwolumeny top-level, żeby
# rollback w btrfs-assistant nie musiał migrować zagnieżdżonych podwolumenów.
#
# Sprawdzenie: `sudo snapper -c root list`, `snapper -c home list`,
# `systemctl status snapper-timeline.timer snapper-cleanup.timer`.
_: {
  flake.modules.nixos.nixos-snapper =
    { config, pkgs, ... }:
    let
      commonConfig = {
        TIMELINE_CREATE = true;
        TIMELINE_CLEANUP = true;
        # Najwyżej 2 snapshoty: najnowszy dzienny i pierwszy z bieżącego tygodnia
        # (w pierwszym dniu tygodnia to ten sam snapshot). Dłuższa retencja /home
        # trzymała usunięte buildy przez tygodnie i miesiące.
        TIMELINE_LIMIT_HOURLY = 0;
        TIMELINE_LIMIT_DAILY = 1;
        TIMELINE_LIMIT_WEEKLY = 1;
        TIMELINE_LIMIT_MONTHLY = 0;
        TIMELINE_LIMIT_YEARLY = 0;
      };
    in
    {
      # Snapper wymaga podwolumenu .snapshots w każdym snapshotowanym
      # podwolumenie (bez niego każdy snapper-timeline pada: „open failed
      # path:/home/.snapshots”); typ `v` tworzy podwolumen btrfs.
      systemd.tmpfiles.rules = [
        "v /.snapshots 0750 root root -"
        "v /home/.snapshots 0750 root root -"
      ];

      # Raz dziennie zamiast co godzinę: buildy w /home (kilkadziesiąt GB,
      # przebudowywane wiele razy dziennie) trafiały do kilku snapshotów na
      # dobę i trzymały miejsce przez całą retencję (w listopadzie 2026 ~1,3 TB).
      # persistentTimer: snapshot dnia pominięty przy wyłączonym laptopie
      # (OnCalendar=daily to północ) robi się po włączeniu.
      services.snapper = {
        snapshotInterval = "daily";
        persistentTimer = true;

        configs = {
          # Bez ALLOW_USERS na root: snapperd działa jako root przez D-Bus, więc
          # ALLOW_USERS pozwoliłoby procesom użytkownika (w tym agentom AI) na
          # `snapper -c root undochange/delete` na plikach roota bez sudo.
          root = commonConfig // {
            SUBVOLUME = "/";
          };
          home = commonConfig // {
            ALLOW_USERS = [ config.customBot.defaultUser ];
            SUBVOLUME = "/home";
          };
        };
      };

      # CLI snapper instaluje sam moduł services.snapper.
      # Nie snapper-gui: porzucony kod wymaga pkg_resources, którego nie ma już w
      # setuptools >= 82, więc pada przy starcie.
      environment.systemPackages = [ pkgs.btrfs-assistant ];
    };
}
