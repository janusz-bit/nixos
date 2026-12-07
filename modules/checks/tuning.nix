# Test VM strojenia z modules/desktop/tuning.nix na tym samym kernelu
# CachyOS co host nixos: sprawdza, czy ustawienia zostały zastosowane
# (wartości oczekiwane bierze z konfiguracji hosta, więc rozjazd host ↔
# moduł też oblewa test), a dla zmian przejętych z CachyOS mierzy efekt.
#
# Podtesty:
# - zRAM 100% vs 50% RAM (A/B): czy nadmiar trafia na swap dyskowy,
# - DefaultTimeoutStopSec: czas stopu jednostki ignorującej SIGTERM,
# - kernel.sysrq 244 vs 16 (A/B): Alt+SysRq+R,
# - oomd: kill pod presją w system.slice i user@.service, omit honorowany,
#   niemonitorowany slice bez kill.
#
# Uruchomienie: nix build -L .#checks.x86_64-linux.tuning (wymaga kvm).
{ self, lib, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    let
      hostCfg = self.nixosConfigurations.nixos.config;
      wantFile = pkgs.writeText "tuning-want.json" (
        builtins.toJSON {
          sysctl = lib.mapAttrs (_: toString) (
            lib.getAttrs [
              "vm.swappiness"
              "vm.page-cluster"
              "vm.dirty_bytes"
              "vm.dirty_background_bytes"
              "kernel.nmi_watchdog"
              "kernel.sysrq"
            ] hostCfg.boot.kernel.sysctl
          );
          zswap_off = builtins.elem "zswap.enabled=0" hostCfg.boot.kernelParams;
          zram = { inherit (hostCfg.zramSwap) algorithm priority memoryPercent; };
          stop = hostCfg.systemd.settings.Manager.DefaultTimeoutStopSec;
          stop_user = hostCfg.systemd.user.settings.Manager.DefaultTimeoutStopSec;
          oomd = {
            enableSystemSlice = hostCfg.systemd.oomd.enableSystemSlice;
            userPressure = hostCfg.systemd.services."user@".serviceConfig.ManagedOOMMemoryPressure;
            userLimit = hostCfg.systemd.services."user@".serviceConfig.ManagedOOMMemoryPressureLimit;
            niriOmit = hostCfg.systemd.user.services.niri.serviceConfig.ManagedOOMPreference == "omit";
            niriNoPath = !(lib.hasInfix ''Environment="PATH='' hostCfg.systemd.user.units."niri.service".text);
          };
        }
      );

      # Trzyma podaną liczbę MiB anonimowej pamięci (~8:1 kompresowalnej) i czeka.
      memHog = pkgs.writeText "mem-hog.py" ''
        import mmap, os, sys, time
        mib, ready = int(sys.argv[1]), sys.argv[2]
        chunk = (os.urandom(512) + b"\x55" * 3584) * 256  # 1 MiB
        m = mmap.mmap(-1, mib << 20, flags=mmap.MAP_PRIVATE | mmap.MAP_ANONYMOUS)
        for off in range(0, mib << 20, 1 << 20):
            m[off : off + (1 << 20)] = chunk
        open(ready, "w").close()
        time.sleep(3600)
      '';

      # Generuje stabilną presję pamięci (full PSI > 80% z aktywnym pgscan)
      # pod MemoryHigh + MemorySwapMax=0 bez thrashingu stron kodu przez virtiofs.
      memPressure = pkgs.writeText "mem-pressure.py" ''
        bufs = []
        while True:
            b = bytearray(1 << 20)
            for off in range(0, len(b), 4096):
                b[off] = 1
            bufs.append(b)
      '';

      # Gotowość dopiero po trap, inaczej szybki stop wygrywa wyścig.
      hang = ''
        trap "" TERM
        touch "''${XDG_RUNTIME_DIR:-/run}/hang-ready"
        while :; do sleep 1; done
      '';
    in
    lib.optionalAttrs (system == "x86_64-linux") {
      checks.tuning = pkgs.testers.runNixOSTest {
        name = "tuning";
        nodes.machine = {
          imports = [ self.modules.nixos.desktop-tuning ];
          # Ten sam kernel co host (ta sama ścieżka w store, bez osobnej kompilacji).
          boot.kernelPackages = hostCfg.boot.kernelPackages;
          virtualisation = {
            memorySize = 2048;
            diskSize = 4096;
            cores = 2;
          };
          environment.systemPackages = [ pkgs.python3 ];
          users.users.alice = {
            uid = 1000;
            isNormalUser = true;
            linger = true;
          };
          systemd = {
            # Bez własnego TimeoutStopSec — dziedziczą DefaultTimeoutStopSec.
            services.hang.script = hang;
            user.services.hang.script = hang;
            # Powłoka sterownika testu siedzi w system.slice — oomd ma jej nie wybrać.
            services.backdoor.serviceConfig.ManagedOOMPreference = "omit";
          };
        };

        testScript = ''
          import json, time

          with open("${wantFile}") as f:
              want = json.load(f)

          def sh(cmd):
              return machine.succeed(cmd).strip()

          def settle():
              # Po ciężkiej presji wszystkie generacje MGLRU są młodsze niż
              # min_ttl_ms (100 ms), a strefa nie ma wolnych bloków order-9:
              # fault THP budzi kswapd, który robi OOM kill mimo wolnej pamięci.
              machine.succeed("sync; echo 3 > /proc/sys/vm/drop_caches; echo 1 > /proc/sys/vm/compact_memory; sleep 1")

          def no_global_oom(phase):
              rc, out = machine.execute("dmesg | grep -E 'global_oom|kswapd[0-9]* invoked oom-killer'")
              assert rc != 0, f"{phase}: nieoczekiwany globalny OOM kill:\n{out}"

          machine.wait_for_unit("multi-user.target")
          machine.wait_for_unit("dev-zram0.swap")
          machine.wait_for_unit("user@1000.service")
          # Odpowiednik swapu dyskowego hosta (priorytet -1 jak /dev/mapper/swap,
          # niżej niż zRAM); qemu-vm.nix nadpisuje swapDevices w VM (mkVMOverride []).
          machine.succeed("fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile")
          memtotal = int(sh("awk '/^MemTotal/{print $2}' /proc/meminfo")) * 1024

          with subtest("ustawienia z konfiguracji hosta są zastosowane"):
              assert "cachyos" in sh("uname -r"), sh("uname -r")
              for key, val in want["sysctl"].items():
                  got = sh(f"sysctl -n {key}")
                  assert got == val, f"{key}={got}, want {val}"
              assert want["zswap_off"] and sh("cat /sys/module/zswap/parameters/enabled") == "N"
              zram = want["zram"]
              assert f"[{zram['algorithm']}]" in sh("cat /sys/block/zram0/comp_algorithm")
              disksize = int(sh("cat /sys/block/zram0/disksize"))
              expect = memtotal * zram["memoryPercent"] // 100
              assert abs(disksize - expect) < memtotal // 50, f"zram {disksize} vs {expect}"
              assert sh("swapon --show=NAME,PRIO --noheadings | awk '$1==\"/dev/zram0\"{print $2}'") == str(zram["priority"])
              assert sh("systemctl show -p DefaultTimeoutStopUSec --value") == want["stop"]
              user = "systemctl --user --machine=alice@"
              assert sh(f"{user} show -p DefaultTimeoutStopUSec --value") == want["stop_user"]
              oomd_want = want["oomd"]
              assert oomd_want["enableSystemSlice"] and oomd_want["niriOmit"] and oomd_want["niriNoPath"], oomd_want
              assert sh("systemctl show -p ManagedOOMMemoryPressure --value user@1000.service") == oomd_want["userPressure"]
              got_limit = int(sh("systemctl show -p ManagedOOMMemoryPressureLimit --value user@1000.service"))
              assert round(got_limit * 100 / 0xFFFFFFFF) == int(oomd_want["userLimit"].rstrip("%")), (got_limit, oomd_want["userLimit"])
              oomd = sh("oomctl")
              for cg in ("/system.slice", "/user.slice/user-1000.slice/user@1000.service"):
                  assert f"Path: {cg}\n" in oomd, oomd
              # Rzeczywiste drop-iny ManagedOOMPreference z desktop-tuning (bez wstrzykniętego PATH dla KDE).
              for unit, pref in (("plasma-kwin_wayland.service", "omit"), ("plasma-plasmashell.service", "avoid")):
                  dropin = sh(f"cat /etc/systemd/user/{unit}.d/overrides.conf")
                  assert f"ManagedOOMPreference={pref}" in dropin, dropin
                  assert "PATH=" not in dropin, f"{unit} drop-in nadpisuje PATH:\n{dropin}"
              assert sh(f"{user} show -p ManagedOOMPreference --value dbus-broker.service") == "omit"
              for unit, pref in (("pipewire.service", "avoid"), ("wireplumber.service", "avoid")):
                  conf = sh(f"cat /etc/systemd/user/{unit}.d/overrides.conf 2>/dev/null || cat /etc/systemd/user/{unit}")
                  assert f"ManagedOOMPreference={pref}" in conf, conf

          with subtest("DefaultTimeoutStopSec=10s: jednostka ignorująca SIGTERM ginie po ~10 s (domyślnie 90 s)"):
              stop_s = int(want["stop"].rstrip("s"))
              for name, ctl, ready in (("system", "systemctl", "/run/hang-ready"), ("user", user, "/run/user/1000/hang-ready")):
                  machine.succeed(f"{ctl} start hang")
                  machine.wait_for_file(ready)
                  t = time.monotonic()
                  machine.succeed(f"{ctl} stop hang")
                  d = time.monotonic() - t
                  res = sh(f"{ctl} show -p Result --value hang.service")
                  print(f"{name}: stop took {d:.1f} s (Result={res})")
                  assert res == "timeout", f"{name}: oczekiwano Result=timeout, dostano {res}"
                  assert (stop_s - 1) <= d <= (stop_s + 10), d

          def sysrq_r(mask):
              machine.succeed(f"sysctl -w kernel.sysrq={mask}", "dmesg -C")
              machine.send_key("alt-sysrq-r")
              machine.wait_until_succeeds("dmesg | grep -q 'sysrq: '")
              return sh("dmesg | grep 'sysrq: '")

          with subtest("SysRq 244: Alt+SysRq+R działa (przy 16 z systemd zablokowane)"):
              off, on = sysrq_r(16), sysrq_r(want["sysctl"]["kernel.sysrq"])
              print(f"sysrq=16: {off!r}; sysrq={want['sysctl']['kernel.sysrq']}: {on!r}")
              assert "disabled" in off, off
              assert "disabled" not in on and "Keyboard mode" in on, on

          def disk_swap_kib():
              return int(sh("awk '$1==\"/swapfile\"{print $4}' /proc/swaps"))

          def hog_disk_swap(mib):
              settle()
              before = disk_swap_kib()
              machine.succeed(f"systemd-run --unit=hog ${lib.getExe pkgs.python3} ${memHog} {mib} /run/hog-ready")
              machine.wait_until_succeeds("test -e /run/hog-ready || ! systemctl -q is-active hog")
              machine.succeed("test -e /run/hog-ready")  # hog nie może zginąć po drodze
              used = disk_swap_kib() - before
              zram = sh("head /sys/block/zram*/mm_stat")
              machine.succeed("systemctl stop hog; rm -f /run/hog-ready")
              machine.wait_until_succeeds("! systemctl is-active hog")
              print(f"hog {mib} MiB: disk swap +{used} KiB, zram mm_stat {zram}")
              return used

          with subtest("zRAM: przy 100% RAM nadmiar nie trafia na swap dyskowy, przy 50% trafia"):
              assert want["zram"]["memoryPercent"] == 100
              hog = memtotal * 145 // 100 >> 20
              full = hog_disk_swap(hog)
              # Dawne 50% na osobnym zram1. zram0 trzeba zamaskować:
              # systemd-zram-setup@zram0 przy stopie resetuje zram0, a po
              # zdarzeniu udev sam go odtwarza (byłyby dwa zRAM naraz).
              machine.succeed("systemctl mask --runtime --now dev-zram0.swap systemd-zram-setup@zram0.service")
              machine.wait_until_fails("grep -q '^/dev/zram0 ' /proc/swaps")
              n = sh("cat /sys/class/zram-control/hot_add")
              machine.succeed(
                  f"echo {want['zram']['algorithm']} > /sys/block/zram{n}/comp_algorithm",
                  f"echo {memtotal // 2} > /sys/block/zram{n}/disksize",
                  # -d: discard jak w zram-generator (options=discard)
                  f"mkswap /dev/zram{n} && swapon -d -p {want['zram']['priority']} /dev/zram{n}",
              )
              print(sh("cat /proc/swaps"))
              half = hog_disk_swap(hog)
              print(sh("cat /proc/swaps"))
              assert full < 16 * 1024, f"100%: disk swap +{full} KiB"
              assert half > 64 * 1024, f"50%: disk swap +{half} KiB"
              no_global_oom("zRAM")
              # Przywróć zram0 przed kolejnym podtestem.
              machine.succeed(
                  f"swapoff /dev/zram{n} && echo {n} > /sys/class/zram-control/hot_remove",
                  "echo 1 > /sys/block/zram0/reset",
                  "systemctl unmask --runtime dev-zram0.swap systemd-zram-setup@zram0.service",
                  "systemctl start dev-zram0.swap",
              )

          with subtest("oomd: kill pod presją w system.slice i user@1000.service, omit honorowany, -.slice bez kill"):
              # 30 s z hosta skrócone, żeby test nie czekał; limit 80% bez zmian
              machine.succeed(
                  "mkdir -p /etc/systemd/oomd.conf.d",
                  "printf '[OOM]\\nDefaultMemoryPressureDurationSec=2s\\n' > /etc/systemd/oomd.conf.d/test.conf",
                  "systemctl restart systemd-oomd",
              )
              # po restarcie oomd PID1 musi mu ponownie przekazać monitorowane cgroup
              for cg in ("/system.slice", "/user.slice/user-1000.slice/user@1000.service"):
                  machine.wait_until_succeeds(f"oomctl | grep -qx '\\s*Path: {cg}'")
              # Bez swapu i powyżej RSS interpretera (~12M): po przekroczeniu MemoryHigh
              # throttling memory.high utrzymuje full PSI > 80% i ciągły pgscan.
              bloat = "-p MemoryHigh=16M -p MemorySwapMax=0 ${lib.getExe pkgs.python3} ${memPressure}"
              urun = "systemd-run --user --machine=alice@"

              def assert_oomd_kill(run, unit, cmd):
                  # --wait kończy się kodem ≠ 0, gdy jednostka padła — liczy się wynik
                  _, out = machine.execute(f"timeout 180 {run} --wait --unit={unit} {cmd} 2>&1")
                  assert "Finished with result: oom-kill" in out, (run, out, machine.execute("oomctl; cat /sys/fs/cgroup/system.slice/memory.pressure; swapon --show")[1])
                  oomd_log = sh("journalctl -u systemd-oomd -b --no-pager")
                  assert f"{unit}.service" in oomd_log, f"{unit}.service nie został zabity przez systemd-oomd:\n{oomd_log}"

              assert_oomd_kill("systemd-run", "bloat-sys", bloat)
              assert_oomd_kill(urun, "bloat-usr", bloat)
              # omit w user@1000.service (ten sam właściciel cgroup): sprawca
              # presji z omit przeżywa, ginie inny kandydat (64 MiB > init.scope)
              machine.succeed(f"{urun} --unit=bloat-omit -p ManagedOOMPreference=omit {bloat}")
              assert_oomd_kill(urun, "victim", "${lib.getExe pkgs.python3} ${memHog} 64 /tmp/victim-ready")
              # po kill oomd czeka 15 s (POST_ACTION_DELAY_USEC) — sprawdzić od razu
              machine.succeed(f"{user} is-active bloat-omit", f"{user} stop bloat-omit")
              # kontrola: -.slice nie jest monitorowany (enableRootSlice = false)
              machine.succeed(f"systemd-run --slice=nomon.slice --unit=bloat-nomon {bloat}")
              time.sleep(20)
              machine.require_unit_state("bloat-nomon.service", "active")
              machine.succeed("systemctl stop bloat-nomon")
              no_global_oom("oomd")
              print(sh("journalctl -u systemd-oomd -b --no-pager | grep -i 'for killing'"))
        '';
      };
    };
}
