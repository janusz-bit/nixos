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
- **Plik:** `modules/hardware/LOQ-15IRX10/default.nix` (`services.udev.extraRules`).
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
- **Plik:** `modules/desktop/dev.nix` (`zedIntelOnly`: `symlinkJoin`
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
  terminal, taski, LSP) — gra albo `nvidia-offload` z terminala Zeda nie zobaczy
  Vulkana NVIDII. CUDA/ollama bez zmian (nie używają loadera Vulkan).
- **Kiedy usunąć:** gdy sterownik NVIDII przestanie budzić dGPU przy
  `vkCreateInstance`. Sprawdzenie: usunąć nakładkę (wrócić do `zed-editor`),
  przebudować, przy uśpionym dGPU uruchomić `zeditor ~/projekt; sleep 2;
  cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status` — musi zostać
  `suspended`.

### 7. Wentylator RPi — `RPI_LGPIO_REVISION` podane ręcznie

- **Od:** przed 2026-10 (przeniesione do tego rejestru 2026-10-14).
- **Plik:** `modules/hardware/raspberry-pi-4/fan.nix`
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

### 9. llama.cpp (fork PrismML) — testy niezgodne z flagami budowania

- **Od:** 2026-10-20 (pakiet usunięty 2026-11-10, przywrócony 2026-11-25).
- **Plik:** `modules/packages/_llama-cpp-prism/default.nix` (`postPatch` — dwa
  `substituteInPlace --replace-fail`, `disabledTests` i `ctestFlags` z regexem
  `-E`).
- **Objaw (b10787):** przy `GGML_BACKEND_DL=ON` i `BUILD_SHARED_LIBS` (flagi
  z nixpkgs) `test-dfly-fusion` nie linkuje
  (`undefined reference to ggml_graph_compute`), `test-kv-mean-center` pada
  z `no backends are loaded`, `test-llama-archs` na asercie
  `ggml_is_padded_1d` w grafie qwen35, a `test-generate-models` na
  `key not found in model: dspark.dspark.block_size`; `test-llama-context`
  przerywa na `ggml_backend_sched_alloc_splits: unexpected graph reallocation`;
  `test-save-load-state` i testy rollback wymagają fixture'ów pobierających
  modele z sieci.
- **Przyczyna:** `test-dfly-fusion` i `test-kv-mean-center` to testy forka:
  pierwszy używa wewnętrznego `ggml_graph_compute` (mainline bramkuje tak
  `test-barrier` przez `if (NOT GGML_BACKEND_DL)`), drugi nie woła
  `llama_backend_init()` — ta sama klasa błędu, którą upstream naprawił
  w `test-llama-archs` (ggml-org/llama.cpp#30034). Asercja qwen35 i brak
  metadanych dspark to błędy forka w kodzie grafu/testów.
- **Obejście:** `test-dfly-fusion` pod `if (NOT GGML_BACKEND_DL)` (jak
  mainline), `llama_backend_init()` w `test-kv-mean-center`, reszta w
  `disabledTests`. Wydanie `prism-b12178` (commit `03ec600`) ma nadal
  nieosłonięty `test-dfly-fusion` i `test-kv-mean-center` bez
  `llama_backend_init()` (sprawdzone w źródłach); listę `disabledTests`
  przeniesiono z b10787 i dodano `test-llama-context(-model)`. Plik wykluczeń
  `ctestCheckHook` nie zadziałał w tym wydaniu, więc lista idzie też jako
  regex `ctest -E`.
- **Kiedy usunąć:** gdy fork naprawi te testy — `--replace-fail` padnie wtedy
  na zmienionym kontekście; sprawdzenie: `nix build .#llama-cpp-prism`
  z `doCheck` i bez `postPatch`/wyłączeń musi przejść.

### 14. Kernel RPi4 z nixos-raspberrypi — `kernelFile` i `deviceTree.enable` podane ręcznie

- **Od:** 2026-11-04.
- **Plik:** `modules/hardware/raspberry-pi-4/default.nix`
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

### 17. Ostrzeżenie Chaotic-Nyx o aliasie proton-cachyos

- **Od:** 2026-11-25.
- **Plik:** `modules/gaming/steam.nix` (`extraCompatPackages`).
- **Objaw:** `evaluation warning: Chaotic-Nyx's proton-cachyos was renamed to
  proton-cachyos-bin_edge` przy każdej ewaluacji.
- **Przyczyna:** `overlays/default.nix` Chaotic-Nyx definiuje
  `proton-cachyos-bin_x86_64_v3` przez `final.proton-cachyos.override`,
  czyli przez własny przestarzały alias.
- **Obejście:** ten sam override na `proton-cachyos-bin_edge` w module.
- **Kiedy usunąć:** gdy overlay Chaotic-Nyx przestanie używać aliasu;
  wróć do `pkgs.proton-cachyos-bin_x86_64_v3` (ewaluacja bez ostrzeżenia).

### 18. Wentylator RPi — lgpio (Python) nie kompiluje się ze SWIG >= 4.3

- **Od:** 2026-12-06.
- **Plik:** `modules/hardware/raspberry-pi-4/fan.nix` (`packageOverrides`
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
- **Plik:** `modules/hardware/LOQ-15IRX10/default.nix`
  (`hardware.nvidia.package` = `nvidiaPackages.mkDriver` 620.85.02, tylko gdy
  `nvidiaPackages.latest` jest starszy); specjalizacja `stock`
  (`modules/hosts/nixos/stock.nix`) wraca do sterownika z nixpkgs.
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
  usunąć `mkDriver`, wrócić do `nvidiaPackages.latest`, `mkForce`
  w specjalizacji `stock` też stanie się zbędny.

### 20. KWin — `KWIN_RENDER_NODES` tylko z iGPU

- **Od:** 2026-12-06.
- **Plik:** `modules/hardware/LOQ-15IRX10/default.nix`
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

## Zamknięte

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
