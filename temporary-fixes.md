# Temporary fixes — tracker tymczasowych obejść

Ten plik śledzi **tymczasowe fixy** w repo: obejścia błędów upstream, które
trzeba wycofać, gdy nixpkgs / dany projekt naprawi usterkę. `update-boot`
robi `--refresh`, więc nixpkgs przesuwa się przy każdej aktualizacji —
przejrzyj tę listę przy większych bumpach i przed `nix-collect-garbage`.

## Zasady

- Dodając fix: dopisz wpis w „Aktywne” z **warunkiem usunięcia** i linkiem
  do issue upstream; w kodzie zostaw komentarz z odesłaniem do tej listy.
- Wycofując fix: przenieś wpis do „Zamknięte” (z datą) zamiast kasować
  bez śladu.

## Aktywne

### 1. Runtime PM dGPU NVIDIA — reguła udev także na coldplug

- **Od:** 2026-09-29.
- **Plik:** `modules/impl/hardware-loq.nix` (`services.udev.extraRules`).
- **Objaw:** `/sys/bus/pci/devices/0000:01:00.0/power/control` = `on`
  (domyślna wartość PCI), `runtime_status` stale `active` — RTX 5060 nigdy
  nie przechodzi w D3cold mimo `powerManagement.finegrained = true`.
- **Przyczyna:** reguły finegrained w nixpkgs
  (`nixos/modules/hardware/video/nvidia.nix`) ustawiają `auto` wyłącznie na
  `ACTION=="bind"`. Przy otwartych modułach nixpkgs ładuje `nvidia_uvm`
  z `boot.kernelModules` (systemd-modules-load), więc GPU może zostać
  zbindowane wcześniej, niż udev przetworzy zdarzenie; coldplug odtwarza
  potem tylko `add`, na które reguła nie reaguje (najbardziej prawdopodobne
  wyjaśnienie, niepotwierdzone logiem).
- **Obejście:** reguła jak `71-nvidia.rules` z CachyOS-Settings —
  `ACTION=="add|bind"` + `DRIVERS=="nvidia"`.
- **Kiedy usunąć:** gdy reguły w nixpkgs obejmą `add` (lub przestaną ładować
  `nvidia_uvm` przed udevem). Sprawdzenie: usunąć regułę, przebudować,
  po restarcie `cat .../power/control` musi dać `auto`.

### 4. Zed — Vulkan tylko z ICD Intela (`VK_LOADER_DRIVERS_SELECT`)

- **Od:** 2026-10-10.
- **Plik:** `modules/impl/desktop.nix` (`zed`: `symlinkJoin`
  + `wrapProgram $out/bin/zeditor --set VK_LOADER_DRIVERS_SELECT 'intel_icd*'`).
- **Objaw:** `zeditor ~/projekt` zmienia
  `/sys/bus/pci/devices/0000:01:00.0/power/runtime_status` z `suspended` na
  `active` (zmierzone); pierwsze okno czeka na wybudzenie RTX 5060 z D3cold.
- **Przyczyna:** Zed (wgpu) tworzy instancję Vulkan przy starcie, a ICD
  NVIDII budzi dGPU już przy `vkCreateInstance`, choć Zed renderuje na iGPU
  (błąd NVIDII 4770124). `ZED_DEVICE_ID` i `VK_LOADER_DEVICE_ID_FILTER` działają
  dopiero po załadowaniu ICD, więc nie pomagają.
  https://forums.developer.nvidia.com/t/550-67-nvidia-vulkan-icd-wakes-up-dgpu-on-initialization-and-exit/288095 ,
  https://github.com/zed-industries/zed/issues/25320
- **Obejście:** loader filtruje manifesty po nazwie pliku przed `dlopen`;
  `intel_icd*` dopuszcza tylko `intel_icd.x86_64.json` (ANV), bez
  `intel_hasvk_icd`, `nvidia_icd.json` i pozostałych ICD Mesy. Tylko dla Zeda
  (Steam/gry/`GAMEMODERUNEXEC` potrzebują Vulkana NVIDII).
- **Ograniczenie:** zmienną dziedziczą procesy uruchamiane z Zeda (wbudowany
  terminal, taski, LSP) — zwykły proces z terminala Zeda nie zobaczy Vulkana
  NVIDII (`nvidia-offload` i `gamemoderun` nadpisują ją własnym
  `VK_LOADER_DRIVERS_SELECT=nvidia_icd.json`). CUDA/ollama bez zmian (nie
  używają loadera Vulkan).
- **Kiedy usunąć:** gdy sterownik NVIDII przestanie budzić dGPU przy
  `vkCreateInstance`. Sprawdzenie: usunąć nakładkę (wrócić do `zed-editor`),
  przebudować, przy uśpionym dGPU uruchomić `zeditor ~/projekt; sleep 2;
  cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status` — musi zostać
  `suspended`.

### 7. Wentylator RPi — `RPI_LGPIO_REVISION` podane ręcznie

- **Od:** przed 2026-10 (przeniesione do tego rejestru 2026-10-14).
- **Plik:** `modules/impl/hardware-rpi4.nix`
  (`environment.RPI_LGPIO_REVISION = "0xc03114"`, RPi 4B Rev 1.4).
- **Objaw:** bez zmiennej rpi-lgpio nie ustala modelu płytki i
  `GPIO.setup` pada, więc usługa `pwm-fan` nie startuje.
- **Przyczyna:** rpi-lgpio czyta rewizję z
  `/proc/device-tree/system/linux,revision` albo z pola `Revision`
  w `/proc/cpuinfo`; na kernelu 6.18 (najpierw z nixos-hardware, od
  2026-11-04 vendorowy z nixos-raspberrypi) nie ma ani węzła `system/`
  w device tree, ani tego pola (sprawdzone 2026-11-14 na 6.18.59).
- **Kiedy usunąć:** gdy na RPi
  `ls /proc/device-tree/system/linux,revision` albo
  `grep '^Revision' /proc/cpuinfo` coś zwraca — wtedy zmienną usunąć
  i sprawdzić `systemctl status pwm-fan`.

### 14. Kernel RPi4 z nixos-raspberrypi — `kernelFile` i `deviceTree.enable` podane ręcznie

- **Od:** 2026-11-04.
- **Plik:** `modules/impl/hardware-rpi4.nix`
  (`system.boot.loader.kernelFile = "Image"`, `hardware.deviceTree.enable = true`).
- **Objaw:** bez nich ewaluacja `raspberry-pi-4` pada na
  `attribute 'buildDTBs' missing` i `attribute 'target' missing`.
- **Przyczyna:** kernel z nixos-raspberrypi jest zbudowany nixpkgs-em
  tego wejścia (`nixos-26.05`), którego `buildLinux` nie ma jeszcze passthru
  `target` i `buildDTBs`; nixpkgs hosta (unstable) bierze z nich wartości
  domyślne obu opcji. Kernel buduje `Image` i `dtbs/` tak jak wcześniej.
- **Kiedy usunąć:** gdy nixos-raspberrypi przejdzie na nixpkgs z tymi
  atrybutami (26.11). Sprawdzenie:
  `nix eval .#nixosConfigurations.raspberry-pi-4.config.boot.kernelPackages.kernel.buildDTBs`
  zwraca `true` — wtedy usunąć obie linie i ewaluacja musi przejść.

### 18. Wentylator RPi — lgpio (Python) nie kompiluje się ze SWIG >= 4.3

- **Od:** 2026-12-06.
- **Plik:** `modules/impl/hardware-rpi4.nix` (`packageOverrides`
  z `postPatch` dla `lgpio` w Pythonie usługi `pwm-fan`).
- **Objaw:** `python3.14-lgpio-0.2.2` pada na `implicit declaration of
  function 'PyInt_Check'` (także `PyInt_FromLong`, `PyString_FromString`)
  w `lgpio_wrap.c`, więc system RPi się nie buduje.
- **Przyczyna:** `PY_LGPIO/lgpio.i` (joan2937/lg, także na master) używa
  w typemapach funkcji `PyInt_*` i `PyString_FromString` z Pythona 2; SWIG
  do 4.2 dawał dla nich makra zgodności, nowszy (nixpkgs ma 4.5.1) już nie.
  Obejście: podmiana na `PyLong_*` i `PyUnicode_FromString` w `lgpio.i`
  przed `swig -python` (te same odpowiedniki, co dawne makra).
- **Kiedy usunąć:** gdy nixpkgs `python3Packages.lgpio` zbuduje się sam
  (poprawka w nixpkgs albo nowe wydanie lg bez `PyInt_`). Sprawdzenie:
  `nix build .#nixosConfigurations.raspberry-pi-4.pkgs.python3Packages.lgpio`
  przechodzi; wtedy wrócić do `pkgs.python3.withPackages`.

### 19. Sterownik NVIDIA 620.85.02 — RTD3 na jądrze 7.3

- **Od:** 2026-12-06.
- **Plik:** `modules/impl/hardware-loq.nix`
  (`hardware.nvidia.package` = `nvidiaPackages.mkDriver` 620.85.02, tylko gdy
  `my.hardware.loq.nvidiaDriverWorkaround` jest włączone i
  `nvidiaPackages.latest` jest starszy); specjalizacja `stock`
  (`modules/hosts/nixos.nix`) ustawia `nvidiaDriverWorkaround = false`,
  wracając do sterownika z nixpkgs.
- **Objaw:** `/proc/driver/nvidia/gpus/0000:01:00.0/power` pokazuje
  `Runtime D3 status: Not supported` mimo `DynamicPowerManagement: 2`,
  `runtime_suspended_time` stoi na 0, a RTX 5060 nie wychodzi z D0
  (~4,5 W w spoczynku). Na 620.73.04 + jądrze 7.3.7.
- **Przyczyna:** od jądra 7.3 wątki jądra działają w pustym roocie (nullfs),
  więc `nv_get_pci_sysfs_config()` (wątek `nv-probe`) nie otwiera
  `/sys/bus/pci/devices/…/config`, a bez tego pliku
  `nv_dynamic_power_available()` zwraca fałsz i sterownik wyłącza RTD3 przy
  probe. 620.85.02 sprawdza runtime PM bez tego pliku
  (`nv_pm_runtime_available`).
  https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1507 (NVIDIA bug
  7039712).
- **Kiedy usunąć:** gdy `nvidiaPackages.latest` w nixpkgs inputu
  `nix-cachyos-kernel` będzie >= 620.85.02 (warunek w kodzie już wtedy wybiera
  nixpkgs). Sprawdzenie: `nix eval --raw
  .#nixosConfigurations.nixos.config.boot.kernelPackages.nvidiaPackages.latest.version`;
  usunąć `mkDriver` i opcję `nvidiaDriverWorkaround`, wrócić do
  `nvidiaPackages.latest`.

### 20. KWin — `KWIN_RENDER_NODES` tylko z iGPU

- **Od:** 2026-12-06.
- **Plik:** `modules/impl/hardware-loq.nix`
  (`environment.sessionVariables.KWIN_RENDER_NODES` = `/dev/igpu-render`,
  symlink z reguły udev dla `0000:00:02.0`).
- **Objaw:** przy `Runtime D3 status: Enabled (fine-grained)` dGPU i tak stoi
  w D0: `power/runtime_usage` = 1, `runtime_suspended_time` = 0, a
  `nvidia-smi` pokazuje `kwin_wayland` (C+G, 7 MiB) bez żadnego ekranu na dGPU.
  Zatrzymanie `nvidia-powerd` i zdjęcie blokady zegara nic nie zmieniają.
- **Przyczyna:** od Plasmy 6.7 `GpuManager::scanForRenderDevices()` otwiera
  render node'y wszystkich GPU i tworzy na nich `EglDisplay` i `VulkanDevice`;
  `KWIN_RENDER_NODES` (lista rozdzielana `:`) ogranicza to do podanych.
  https://bugs.kde.org/show_bug.cgi?id=521914 ,
  https://bugs.kde.org/show_bug.cgi?id=521814
- **Kiedy usunąć:** gdy KWin przestanie trzymać kontekst na dGPU bez ekranu.
  Sprawdzenie: usunąć zmienną (symlink może zostać), przebudować, zalogować
  się ponownie; po kilkunastu sekundach bez gier
  `cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status` musi dać
  `suspended`.

### 23. Proton-CachyOS — niepoprawna wartość `=latest` w `DXVK_NVAPI_DRS_SETTINGS`

- **Od:** 2026-12-19.
- **Plik:** `modules/impl/gaming.nix` (`dlssDrsEnv` w `GAMEMODERUNEXEC`).
- **Objaw:** przy `PROTON_ENABLE_NGX_UPDATER=1` Proton-CachyOS (`11.0.20261204`)
  pobiera i podmienia DLL na DLSS 4.5 (`310.9.16.0`), ale override presetu
  renderowania (Transformer K/L/M) jest po cichu odrzucany przez `dxvk-nvapi`.
- **Przyczyna:** skrypt `proton` w `CachyOS/proton-cachyos`
  (`cachyos-11.0-20261204-slr`, linie 2446–2454) wywołuje
  `env.setdefault('DXVK_NVAPI_DRS_SETTINGS', ...)` z wartościami
  `ngx_dlss_{sr,rr,fg}_override_render_preset_selection=latest`, natomiast
  dołączone `jp7677/dxvk-nvapi` (`4fc25a58`, `src/util/util_drs.h`) rozpoznaje
  wyłącznie `render_preset_latest` (nie samo `latest`) i pomija wpis w
  `parsedrsdwordvalue()`.
- **Obejście:** ustawienie kompletnego `DXVK_NVAPI_DRS_SETTINGS` z
  `render_preset_latest` w `GAMEMODERUNEXEC` (gdy NVIDIA jest włączona), dzięki
  czemu `proton` nie nadpisuje zmiennej przez `setdefault`, a osobne zmienne
  `DXVK_NVAPI_DRS_*` per gra (np. `rdr2run`) nadal mają pierwszeństwo w
  `enrichwithenv()`.
- **Kiedy usunąć:** gdy `proton-cachyos` poprawi wartość w `proton` na
  `render_preset_latest` (albo `dxvk-nvapi` zacznie akceptować `latest`).
  Sprawdzenie: `grep 'render_preset_selection='` w skrypcie `proton` aktualnego
  `proton-cachyos-bin_x86_64_v3` pokazuje `render_preset_latest` — wtedy usunąć
  `dlssDrsEnv` z `modules/impl/gaming.nix`.

### 24. cpu-xray — liczniki na hybrydowym Intelu i ułamki przy `pl_PL`

- **Od:** 2026-12-23.
- **Plik:** `packages/cpu-xray.nix` (`postPatch` dla `linux_perf.py`,
  `LC_NUMERIC` w `makeWrapperArgs`).
- **Objaw:** `cpu-xray hunt` zgłasza `no hardware PMU exposed` i próbkuje
  `cpu-clock`, choć `doctor` widzi liczniki; `cpu-xray syscalls` zwraca
  `no strace summary`.
- **Przyczyna:** `perf_capabilities()` czyta tylko pierwszy wiersz
  `perf stat -x,`, a na i5-13450HX jest to `cpu_atom` (`<not counted>` albo
  `0`), gdy proces działał na rdzeniu P. `_ROW` w `syscalls.py` nie przyjmuje
  przecinka dziesiętnego, który `strace -c` drukuje przy `pl_PL`.
- **Obejście:** wybór wiersza o największej liczbie cykli; `LC_NUMERIC=C` we
  wrapperze (dziedziczy go też mierzony program).
- **Kiedy usunąć:** gdy upstream to poprawi; nie zgłoszone (stan na
  2026-12-23). Sprawdzenie: po usunięciu obu obejść `cpu-xray hunt` nie
  wypisuje `SAMPLING_EVENT_CPU_CLOCK`, a `cpu-xray syscalls -- true` pokazuje
  tabelę.

### 26. OBS — `LD_LIBRARY_PATH` ze sterownikiem zamiast `cudaSupport`

- **Od:** 2026-12-25.
- **Plik:** `modules/impl/desktop.nix` (`obsNvidiaDriver`).
- **Objaw:** `obs-nvenc-test` z `obs-studio` z cache kończy się
  `Cannot load libnvidia-encode.so.1` i `nvenc_supported=false`, więc OBS nie
  pokazuje NVENC.
- **Przyczyna:** `postFixup` w nixpkgs (`pkgs/by-name/ob/obs-studio/package.nix`)
  daje `addDriverRunpath` bibliotekom i modułom, ale nie `bin/obs-nvenc-test`.
  `cudaSupport = true` to naprawia (`autoAddDriverRunpath`), lecz zmienia
  derywację, a tej nie ma w cache.nixos.org: 7 lokalnych kompilacji OBS od
  2026-10-22, średnio po 15 minut.
- **Obejście:** pusta wtyczka z `obsWrapperArguments` dopisuje
  `/run/opengl-driver/lib` do `LD_LIBRARY_PATH` wrappera; dziedziczy je
  `obs-nvenc-test`.
- **Kiedy usunąć:** gdy nixpkgs doda RUNPATH także `obs-nvenc-test`; nie
  zgłoszone (stan na 2026-12-25). Sprawdzenie: `obs-nvenc-test` ze zwykłego
  `pkgs.obs-studio` wypisuje `nvenc_supported=true`.

### 27. Basalt budowany ze źródeł z `main` (`qwen4exp`) zamiast archiwum release

- **Od:** 2026-12-27.
- **Pliki:** `packages/basalt.nix`, `packages/default.nix`.
- **Objaw:** gotowe archiwum `v0.11.0` (`2026-12-23`) nie ma jeszcze runtime
  Multi-LoRA (`--adapter` / aliasy w `config.json`, PR `#4231` z `2026-12-24`)
  ani poprawek `ScriptGuard` dla dzielonych bajtów UTF-8 (polskie diakrytyki,
  PR `#4651` z `2026-12-26`) i poleceń tłumaczenia (PR `#4413` z `2026-12-27`).
- **Obejście:** kompilacja `packages/basalt.nix` z przypiętego commita `main`
  (`95fb7e79da87`, `-DBASALT_MODELS=qwen4exp`) oraz wyłączenie `basalt` z pętli
  `nix-update` w `packages/default.nix`.
- **Kiedy usunąć:** gdy upstream wyda gotowe archiwum `v0.12.0` (lub nowsze)
  zawierające `#4231`, `#4651` i `#4413`. Sprawdzenie: `basalt --list-flags`
  z wydanego archiwum zawiera `--adapter` i `--script-filter` — wtedy wrócić
  w `packages/basalt.nix` do gotowego archiwum release i przywrócić `basalt`
  do `flake-update` w `packages/default.nix`.

### 28. Blood — nakładka `bloodClang` z nagłówkami `glibc`/`clang` i bez `_FORTIFY_SOURCE` przy `-O0`

- **Od:** 2027-01-02.
- **Plik:** `packages/blood.nix` (`bloodClang`).
- **Objaw:** kompilacja zewnętrznych pakietów Blood z kodem C (np. `pty`,
  `crypto.awslc`, `tls.awslc`, `ui`) kończy się błędem `resolves outside
  package root` dla nagłówków w `/nix/store/*-clang-*-lib/lib/clang/...`
  i `/nix/store/*-glibc-*-dev/include/...`, a buildy `-O0` z `-Werror`
  pod `NIX_HARDENING_ENABLE=fortify3` mogą dostać ostrzeżenie `_FORTIFY_SOURCE`.
- **Przyczyna:** walidacja ścieżek nagłówków systemowych w Blood przyjmuje
  nagłówki pod prefiksem kompilatora (`<cc-prefix>/{include,lib/clang}`),
  a nie osobne ścieżki w `/nix/store` (`anomalyco/blood#1775`), natomiast
  `cc-wrapper` z nixpkgs dopisuje `-D_FORTIFY_SOURCE` również przy `-O0`
  (`anomalyco/blood#2375`).
- **Obejście:** nakładka `pkgs.clang.override` dokłada symlink `$out/lib/clang`,
  kopiuje nagłówki `clang.libc` do `$out/include` (z podmianą `libc-cflags`)
  i dopisuje `-U_FORTIFY_SOURCE` przy `-O0` w `add-local-cc-cflags-before.sh`.
- **Kiedy usunąć:** gdy upstream zamknie `anomalyco/blood#1775` i `#2375`.
  Sprawdzenie: zbudować ze zwykłym `pkgs.clang` (bez `bloodClang`) zewnętrzny
  pakiet FFI (`Dep { name: "pty", source: .Blood, allow_ffi: true }`) oraz
  lokalny kod C z `c_flags: ["-Werror"]` pod `NIX_HARDENING_ENABLE=fortify3`
  przez `blood build --dev` — oba muszą przejść; wtedy wrócić do `pkgs.clang`.

## Zamknięte

- **Helium — bez Vulkana NVIDII (`VK_LOADER_DRIVERS_DISABLE`, wpis 25)** —
  zamknięte 2026-12-25. Wycofane na życzenie użytkownika po problemach z
  przeglądarką: usunięto nakładkę `helium` (`overrideAttrs` +
  `VK_LOADER_DRIVERS_DISABLE=nvidia_icd*`) w `modules/impl/desktop.nix` i
  przywrócono czyste `pkgs.helium`, żeby Vulkan/WebGPU w Helium znowu widziało
  sterownik NVIDII.

- **Specjalizacja `nvdriver` — zestaw otwartych PR-ów upstream dla GB206 / R620 /
  PRIME (wpis 21)** — zamknięte 2026-12-20. Specjalizację `nvdriver` usunięto z
  repo (`modules/impl/nvdriver.nix`, `modules/impl/_nvdriver-patches/`, opcja
  `my.nvdriver.enable`, wejście `rust-overlay`), więc obejścia zniknęły razem z
  nią.

- **Brulion (`code_pty.rs`) — wyścig między `poll_exit()` a wątkami odczytu
  `stdout`/`stderr` (wpis 22)** — zamknięte 2026-12-20. Przypięty `brulion`
  0.52.0 (`0dd30857`) zawiera już upstreamową poprawkę w
  `src-tauri/src/code_pty.rs` (`pending_readers`, `child_exited`,
  `sync_running()`, zapis statusu przed wyzerowaniem `self.child` i odczyt
  `running` przed `exit_code`), więc lokalna łatka przestała się nakładać
  (wszystkie 9 hunków odrzucone jako już zastosowane). Usunięto
  `brulionPackage` z `modules/impl/desktop.nix` i katalog
  `modules/impl/_brulion-patches/`.

- **`llama-cpp-prism` — obejścia testów forka PrismML (wpis 9)** — zamknięte
  2026-12-09. Pakiet usunięty razem z wycofanymi modelami Bonsai (zastąpił je
  NInfer + Qwen4).

- **Ostrzeżenie Chaotic-Nyx o aliasie `proton-cachyos` (wpis 17)** — zamknięte
  2026-12-07. Przypięty `chaotic` (`overlays/default.nix`) definiuje już
  `proton-cachyos-bin_x86_64_v3` przez `final.proton-cachyos-bin_edge.override`,
  więc ewaluacja nie wypisuje ostrzeżenia; `modules/gaming/steam.nix` wróciło
  do `pkgs.proton-cachyos-bin_x86_64_v3`.

- **nix-update — kopia flake'a przez `nix flake archive` (wpis 16)** —
  zamknięte 2026-12-02. Przypięty nix-update 1.17.0 sam pobiera ścieżkę
  flake'a przez `nix flake prefetch --json .` (pole `storePath`), więc
  problem z Nix 2.35 zniknął w upstreamie. Łatka z `--replace-fail` nie
  miała już czego zamienić i oblewała build. Usunięto overlay
  `modules/packages/nix-update-flake-archive.nix` i jego referencje
  (`base-nix`, `pkgs` perSystem).

- **Rust bez bibliotek systemowych — overlay `cargo-system-libs` (wpis 15)**
  — zamknięte 2026-11-14. Przypięty nixpkgs (d4f25a3) ma `zstd` w
  `buildInputs` `ark` i `obscura` oraz `aws-lc`, `oniguruma`, `sqlite`,
  `zstd` w `codex`, a Hydra zbudowała wszystkie trzy (są w cache.nixos.org).
  Usunięto `modules/packages/cargo-system-libs.nix` i overlay z `base-nix`.

- **Lutris — FHS bez `gtk2` (wpis 13)** — zamknięte 2026-11-14.
  `pkgs/by-name/lu/lutris/package.nix` nie ma już `gtk2`, a `pkgs.lutris`
  się ewaluuje; `lutrisWithoutGtk2` w `modules/gaming/launchers.nix`
  zastąpiło zwykłe `lutris`.

- **Nextcloud — PHP z `nixpkgs-unstable-small` (wpis 12)** — zamknięte
  2026-11-14. Przypięty `nixpkgs` ma `php84` 8.4.27; usunięto
  `services.nextcloud.phpPackage` i input `nixpkgs-unstable-small`
  (`nix flake lock`). Asercja PHP >= 8.4.27 w `nextcloud.nix` zostaje.

- **Kernel CachyOS — `aggregateModules` z nixpkgs inputu (wpis 10)** —
  zamknięte 2026-11-14. nixpkgs zablokowany przez `nix-cachyos-kernel`
  (ac9af266, 2026-11-13) zawiera 6bd7526: moduły kernela 7.3.4 mają
  `modules.cer`, a nvidia-open 615.78.08 `*.ko.cer`. Drugi overlay
  w `modules/desktop/kernel.nix` usunięto.

- **Baloo — `QT_QPA_PLATFORM=offscreen` (wpis 8)** — zamknięte 2026-11-14.
  baloo 6.31.0 ma MR 331 (`After=graphical-session.target`) i poprawkę cyklu
  (`After=plasma-workspace.target`); `baloo_file` startuje już z
  `WAYLAND_DISPLAY` i `DISPLAY` w środowisku. Drop-in `kde-baloo`
  w `modules/desktop/plasma.nix` usunięto.

- **DXVK bez `VK_NV_raw_access_chains` w Deadlocku i DBD (wpis 6)** —
  zamknięte 2026-11-14. proton-cachyos 11.0.20261015 ma DXVK
  v3.1.1-97-ga78a467, które zawiera 081ee5c (`gh api
  repos/doitsujin/dxvk/compare/081ee5c...a78a467` = `ahead`). Usunięto moduł
  `gaming-deadlock` (`deadlockrun`; Launch Options Deadlocka:
  `gamemoderun %command%`) i `DXVK_CONFIG` z `dbdrun`; uwaga o wymuszaniu
  Proton-CachyOS dla gry jest teraz w `modules/gaming/steam.nix`.

- **hermes-agent — kopia modułu NixOS, kasowanie blokad bramki, pakiet
  `hermes-lang-pl` bez `requires_hermes`, HERMES_HOME 2750 (wpisy 2, 3, 5
  i 11)** — zamknięte 2026-11-13. Hermes Agent usunięto z repo (moduł
  `rpi-hermes` z kopią `_hermes-agent/` i pluginami, test
  `hermes-activation`, wejście `hermes-agent`), więc obejścia zniknęły razem
  z nim.

- **`PREEMPT_LAZY n` dla kernela RPi4 (`argsOverride`)** — zamknięte
  2026-10-09. Zablokowany `nixos-hardware` (`raspberry-pi/common/kernel.nix`)
  sam ustawia w `structuredExtraConfig` `PREEMPT = mkForce yes;
  PREEMPT_LAZY = mkForce no;` dla `rpiVersion >= 3`, a `raspberry-pi/4`
  domyślnie bierze ten sam `kernel.nix`. Blok `boot.kernelPackages`
  z `modules/hosts/raspberry-pi-4/configuration.nix` usunięto; zbudowany
  configfile ma `CONFIG_PREEMPT=y` i nie ma `CONFIG_PREEMPT_LAZY=y`.

- **NVIDIA open 615.71.09 — nieaktualny patch GPIO z nix-cachyos-kernel** —
  zamknięte 2026-10-09. Zablokowany `nix-cachyos-kernel`
  (`kernel-cachyos/packages.nix`) używa już `--replace-quiet` dla sygnatury
  `__to_hwgpio`, więc override `postPatch` (`--replace-fail` →
  `--replace-warn`) w `modules/hardware/LOQ-15IRX10.nix` usunięto;
  `hardware.nvidia.package` to znowu samo `nvidiaPackages.latest`.

- **`python-docs-fix` (pin docutils/sphinx w docs-builderze cpythona,
  nixpkgs#499166)** — zamknięte 2026-09-28. Budowę `python3.11-doc` ciągnęło
  tylko `documentation.doc.enable = true` + `python311` w `systemPackages`
  raspberry-pi-4; headless serwer ma teraz `documentation.doc.enable = false`,
  więc overlay `modules/overlays/python-docs-fix.nix` usunięto (issue upstream
  nadal otwarte — przy ponownym włączeniu dokumentacji wróci błąd).

- **`droid` AVF kernel patch (6.1.188)** — zamknięte 2026-09-27. Po migracji
  `nixosConfigurations.droid` do `nixOnDroidConfigurations.droid` nie budujemy
  kernela Android VM. Usunięto `_kernel-patches.nix`,
  `arm64-balloon-6.1.188.patch` i `virtual-cpufreq.patch`.

- **`trilium-server` `overrideAttrs` (better-sqlite3 prebuilds)** — zamknięte
  2026-09-11. nixpkgs ma już w `installPhase` delete-if-present
  (`rm -f .../prebuilds/linuxmusl-*.node`), więc lokalne nadpisanie
  w `modules/hosts/raspberry-pi-4/trilium.nix` zostało usunięte
  (`services.trilium-server.package` wraca do domyślnego z nixpkgs).

- **Pin `hermes-agent` `3f2a389c`** — zdjęty 2026-07-28 (6846c70); upstream
  naprawił broken import `@hermes/shared/charge-settlement` (`topup.ts` →
  `nix/tui.nix`), więc wejście znowu śledziło upstream. Samo wejście
  usunięto 2026-11-13 razem z Hermes Agent.
