# Instructions for AI Assistant

You are an advanced DevOps engineer and an expert in **NixOS** and **Nix Flakes**. You maintain, refactor and develop this repository (NixOS dotfiles). Details live in module comments — read the module before changing it; this file is the map and the rules.

## Refinement (`/refine`, Prime Agent)
`/refine` is a built-in Prime Agent command for persisting tactics, policies and memory. It never deploys NixOS changes. System changes are made only by editing this flake and running `nixos-rebuild` (aliases `update`, `update-local`).

## Repository map
Human overview: `README.md`. Architectural decisions (what was tried and removed, and what stays): `docs/DECISIONS.md` — read it before proposing any removed tool/service again. Upstream workarounds: `temporary-fixes.md`.

`flake-parts` + `import-tree ./modules` flake (no Home Manager), with **all custom options, constants and implementations kept inside `modules/impl/`** and exposed as a single overlay module (`self.nixosModules.default` / `self.modules.nixos.default`), leaving `modules/hosts/` strictly declarative (every `.nix` under `modules/` is auto-imported as a flake-parts module; `_`-prefixed segments are skipped):
- `flake.nix` — inputs and `outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);`.
- `modules/default.nix` — systems, `flake-parts.flakeModules.modules`, `git-hooks-nix.flakeModule`, `overlays.local-packages`, per-system `packages` (local packages + `flake-update` + `x86_64-linux` `install`), `formatter` (`nixfmt-tree`), `pre-commit` hooks (`gitleaks`, `nixfmt`, `statix`, `deadnix`) and `devShells.default`.
- `modules/impl/` — **all custom NixOS code**, composed into one overlay module (`default.nix` -> `flake.modules.nixos.default` and `flake.nixosModules.default`, `key = "nixos:impl:default"`):
  - `default.nix` — unified NixOS overlay module importing `options`, `site`, and all implementation modules below.
  - `options.nix` — **pure option declarations** (`flake.modules.nixos.options` declaring `options.my.*`: `site`, `host`, `tailscale`, `desktop`, `gaming`, `qwen4Basalt`, `rpi`, `hardware.{loq, rpi4}`, `ai`). Zero implementation logic.
  - `site.nix` — read-only owner/repo constants (`flake.modules.nixos.site` setting `my.site.*`: GitHub owner, e-mail, tailnet addresses, repo path, user names, locale/time zone, home LAN, `secretsDir`, `keys`). Literals that stay outside it: `flake.nix` inputs, `modules/_secrets/keys.nix`.
  - `base.nix` — Nix/nixpkgs, `llm-agents` binary cache, CLI, bash exec'ing fish, tmux, git/gh, sshd, fail2ban, T3 Code managed policy (`/etc/t3code/policy.json`, telemetry off, validated with `t3 policy check`), update aliases, agenix user secrets (`0400`, per-process fish wrappers for `prime-agent` when Trilium MCP is configured and `opencode2`, `ollama` localhost owner rule, `nix-access-tokens` user unit).
  - `tailscale.nix` — Tailscale (`--netfilter-mode=nodivert`, optional `--accept-dns=false`), Tailscale Serve (`my.tailscale.serve`), phone tailnet inbound TCP allowlist (`my.tailscale.phoneAllowedTCPPorts`), localhost owner rules + reject local `lo` traffic to own tailnet ranges, and the RPi<->laptop T3 Code link (`my.tailscale.t3codeLaptopRole`).
  - `ai.nix` — skill catalog (`nixos-system` with dynamic host facts, `babysit-pr`, `catch-up`, `cloud-factory` with the GitHub-protocol `cloud-agent` CLI helper `_cloud-agent/` (script + fish completions) also added to RPi `t3code` `PATH`, `council`, `file-pr`, `full-send`, `full-stop`, `manual-qa`, `model-routing`, `todo-orchestrator`, `todo-orchestrator-init`, `todo-orchestrator-status`, `todo-worker`, `wait-for-device`, `blood`, `brulion`, `cpu-xray`, `ub-mode`, `web-design-guidelines`, `ui-ux-pro-max`, `frontend-design`, `frontend` with its data moved to `~/.local/share/frontend-skill`), Prime Agent/Pi/opencode2 model configs (`models.json`, `opencode.json`), `/etc/*` skill symlinks, Antigravity manifest (`/etc/antigravity/skills.json` -> `~/.gemini/config/skills.json`, also linked for `t3code` in `rpi.nix`) and `/etc/ai` runtime drop-in.
  - `desktop.nix` — CachyOS kernel + tuning, Plasma 6 (Wayland, HDR toggle `Meta+Shift+H`, Captured Motion wallpaper), PipeWire (with `pipewire-pulse` `block-source-volume` AGC guard) + EasyEffects, NetworkManager/Avahi/BT, Mullvad VPN (daemon + GUI, no setuid `mullvad-exclude`), locale + static GeoClue, CUPS (`brlaser`/`splix`), active desktop apps, browsers (Helium, ungoogled-chromium, Firefox HDR + Chromium policies), Brulion, OBS (cached build + NVIDIA driver path for NVENC), Zed (Intel-only Vulkan wrapper), aarch64 binfmt, Android SDK, desktop AI tools (Ollama CUDA, Claude Code, Codex, opencode2, Pi, Oppi, Antigravity CLI, T3 Code desktop, Basalt, Strata, llama-cpp).
  - `gaming.nix` — Steam + Proton-CachyOS (`x86-64-v3`), GameMode (`gamemode-power.service` power-profile hold, PRIME+Proton env + `render_preset_latest` DRS fix #23), `dbdrun`, `rdr2run` (DLSS 4.5 + DLAA/custom scale via `dxvk-nvapi` DRS), The Dark Mod; keeps `chaotic.nyx` overlay/registry/nixPath gated behind `my.gaming.enable` and cache always off.
  - `qwen4-basalt.nix` — on-demand socket-activated multi-model Basalt router (`qwen4-basalt{,-proxy.socket,-proxy}` on `127.0.0.1:8088`, `lazy = true`, `max-loaded-models = 1`, 30 min idle timeout): `CreeJee/Swift-Qwen4-35B-A3B-Heretic-Multilingual-Fix-Basalt` (`qwen4-35b-a3b` + runtime LoRA aliases `-pl`, `-pi`, `-opencode`, `-nixos`, `kv = "int8"`, 131K context, `ple-io = "direct"`, `vision = "dynamic"`) and `vwdubb/NemoChonk-Nano-95B-A7B-OpenUncensored-MXFP4-Basalt` (`nemochonk-nano-95b-a7b-uncensored`, `kv = "fp8"`, 131K context, `max-running = 1`, `vision = "dynamic"`), plus `basalt-gui` / `Basalt` desktop entry opening the built-in web console in Helium app mode.
  - `qwen4-performance.nix` — resources while `qwen4-basalt` runs: `qwen4.slice` (`CPUWeight=1000`, top-level so it outranks `user.slice` and Nix builds) and `qwen4-power.service` (power-profiles-daemon `performance` hold, `wantedBy` `qwen4-basalt.service`, `StopWhenUnneeded`).
  - `rpi.nix` — RPi resources (zram, 8 GB swapfile, `max-jobs = 2`, `cores = 2`, default `/nix/var/nix/builds` on SSD + `nix-daemon` `TMPDIR=/var/tmp`, daily/3d GC), network/Wi-Fi (`wifi.age` + `home-wifi-reconnect`), nginx localhost-only, SSH (LAN + `tailscale0`), Nextcloud 35 (PHP >= 8.4.27 assertion), Gitea, Ollama, T3 Code web (`t3code` CLI + QR pair, service `PATH` with `claude`, `agy`, `gh`, `jq`), server CLI tools.
  - `hardware-loq.nix` — Lenovo LOQ-15IRX10: `ideapad_laptop`, conservation mode, `facter.json`, `i915`-only initrd, NVIDIA PRIME offload + driver 620.85.02 (`mkDriver`, toggleable via `my.hardware.loq.nvidiaDriverWorkaround`) + udev coldplug PM + `KWIN_RENDER_NODES=/dev/igpu-render`, static thermal limits (default performance profile: RAPL PL1 85 W, TCC offset 3 / 97 °C, unlocked dGPU clock, `thermald` off; optional dGPU clock lock via `nvidia-clock-limit`).
  - `hardware-rpi4.nix` — RPi 4B: `nixos-raspberrypi` vendor kernel, LEDs off, Waveshare PWM fan (`_pwm_fan.py`, SWIG lgpio workaround).
- `modules/hosts/` — **host configurations** (`nixos.nix`, `raspberry-pi-4.nix`): call `inputs.nixpkgs.lib.nixosSystem` directly (no `mkHost` helper), import `self.nixosModules.default` plus upstream hardware/disko modules, and set only plain declarative options (zero custom code).
- `modules/hardware/` — `facter.json` and `M27Q.icm` (referenced by KWin `~/.config/kwinoutputconfig.json` -> `/etc/nixos/modules/hardware/M27Q.icm` — **do not move it**).
- `modules/_secrets/` — agenix `*.age` files, `keys.nix` and `secrets.nix`.
- `modules/skills/` — local skills (`nixos-system` host-facts skill, which on the laptop also installs `build-slot` from `modules/impl/_build-slot/`, a semaphore for heavy builds of concurrent agents; `babysit-pr`, `catch-up`, `cloud-factory`, `council`, `file-pr`, `full-send`, `full-stop`, `manual-qa`, `model-routing`, `todo-orchestrator`, `todo-orchestrator-init`, `todo-orchestrator-status`, `todo-worker`, `wait-for-device`).
- `packages/` — `default.nix` (overlay + `flake-update`), `install.sh` (backing `packages.x86_64-linux.install`, documented in `docs/INSTALL.md`), and local packages: `basalt.nix`, `blood.nix` (compiler, `blood-dev` + bundled agent skill), `cpu-xray.nix` (CLI + agent skill, `rev` bumped by hand after reading the changes in `skills/`), `helium.nix`, `pi-roam.nix` (pinned by upstream's unmodified `pi-roam.json` manifest), `strata.nix` (CLI, `strata-desktop` Tauri GUI AppImage, and CUDA 13 engines pinned in `strata-engines.json`, each engine as a separate derivation symlinked into `components/`), `thedarkmod.nix`, `waywallen.nix`, `waywallen-kde-plugin.nix`.
- `scripts/` — standalone helper notebooks/scripts outside Nix evaluation (`qwen4-loq-pl-colab.ipynb` for building the calibrated Polish+code `Swift-Qwen4-35B-A3B` `.basalt` pack with vision on Google Colab).
- `.claude/` — `settings.json` and `hooks/post-edit.sh` (nixfmt after `.nix` edits).

## Hosts
| Host | Arch | User | Notes |
|---|---|---|---|
| `nixos` (= `default`) | x86_64 | `dinosaur` | Lenovo LOQ-15IRX10 laptop, Plasma 6 (Wayland, no X server), stateVersion 25.11 |
| `raspberry-pi-4` | aarch64 | `nixos` | headless home server, services only in the tailnet (Tailscale Serve), stateVersion 26.05 |

### `nixos` (laptop)
- Kernel (`modules/impl/desktop.nix`) via `nix-cachyos-kernel.overlays.pinned` (built with that input's nixpkgs; fetched from its author's cache, which hits only with `pinned`). **Never** set `inputs.nixpkgs.follows` on `nix-cachyos-kernel`. x86-64-v3 covers the kernel and Proton-CachyOS only; userspace stays generic from `cache.nixos.org`.
- Secure Boot is **enabled** with own keys (PK = sbctl, KEK/db = sbctl + Microsoft + Lenovo, dbx = `dbxDefault`). **Insyde firmware quirk:** Linux sees only ~12 EFI variables, so `sbctl status`/`bootctl`/`efibootmgr` report nonsense; read state from `journalctl -k -b | grep -i "secure boot"` or TPM event log. Never write boot entries with `efibootmgr`.
- Browser extensions/policies live in `modules/impl/desktop.nix` (Chromium policies read by Helium and ungoogled-chromium); login apps are declared in Nix (`programs.brulion.autostart`).
- Hibernation (`boot.resumeDevice = "/dev/mapper/swap"`): `nvidia` MUST stay out of initrd (`hardware.facter.detected.boot.graphics.kernelModules = [ "i915" ]`), otherwise resume fails with `-5`.
- CPU undervolting is locked by firmware (OC Lock, MSR 0x194 bit 20). Static thermal profile (`hardware-loq.nix`, default performance): CPU PL1 85 W (RAPL MSR + MMIO), factory TCC offset 3 (97 °C), unlocked dGPU clock, `thermald` off; PL1 re-applied on `platform-profile` change and resume.
- NVIDIA driver 620.85.02 (`mkDriver`, temp fix #19) restores RTD3 on kernel 7.3; `KWIN_RENDER_NODES=/dev/igpu-render` (temp fix #20) keeps KWin off the dGPU. Boot-menu specialisations (`modules/hosts/nixos.nix`): `stock` (nixpkgs NVIDIA driver, no static thermal limits / `thermald` on, no KWin render filter) and `quiet` (PL1 60 W, TCC offset 10 / 90 °C, dGPU 2300 MHz via `nvidia-clock-limit`; must be booted from Limine).
- Local Nix builds are bounded (`max-jobs = 4`, `cores = 8`, `nix-daemon` in `nix.slice` with CPU/IO weight 20 and `MemoryHigh` 60%); lift the thread limit for one build with `nix build --cores 0`.
- Wi-Fi (RTL8852BE): scans freeze the link for ~4-5 s, so GeoClue uses static coordinates (`my.site.locale`) and regdom is set via kernel param.
- Local LLM: stock `llama-cpp` (CUDA) in PATH; never set `GGML_CUDA_ENABLE_UNIFIED_MEMORY`. On-demand `qwen4-basalt` (`modules/impl/qwen4-basalt.nix`, `127.0.0.1:8088`, prebuilt Basalt `v0.12.0`, `lazy = true`, `max-loaded-models = 1`, `script-filter = "auto"`, `answer-room = "auto"`, `thinking-max-codeblocks = 8`, `force-call-on-reopen = true`, 30 min idle stop; free GPU with `sudo systemctl stop qwen4-basalt-proxy.service`) serving both `CreeJee/Swift-Qwen4-35B-A3B-Heretic-Multilingual-Fix-Basalt` `NVFP4-Q8PLE` (`qwen4-35b-a3b` + runtime LoRA aliases `-pl` / `-pi` / `-opencode` / `-nixos`, `kv = "int8"`, 131K context, `ple-io = "direct"`, `vision = "dynamic"`) and `vwdubb/NemoChonk-Nano-95B-A7B-OpenUncensored-MXFP4-Basalt` (`nemochonk-nano-95b-a7b-uncensored`, `kv = "fp8"`, 131K context, `max-running = 1`, `vision = "dynamic"`). **Never** make `qwen4-basalt` permanently running.
- Pi (`pi-coding-agent`): `~/.pi/agent/models.json` and `skills` link to `/etc/pi/`; never link `settings.json` (Pi writes to it). Oppi (`oppi` wrapper, `/etc/pi/oppi.ts`) runs Pi with the pinned `huggingface/oppi` extension without altering plain `pi`.
- Pi Roam (`pi-roam`, alpha): browser agent server started by hand as the user (`pi-roam` prints the sign-in link, `pi-roam stop`), listens on `127.0.0.1:8799`, no sandbox; no systemd unit. For the phone, Tailscale Serve publishes it at `https://nixos.<tailnet>:8799` (`my.tailscale.serve."8799"`, local owner rule root + `dinosaur`); Serve bypasses the host firewall, so only the tailnet access policy can narrow the port to the phone. The host name is set in Pi Roam (Public address), not in Nix. It reads `/etc/pi/*.json` as device policy (`models.json` there must keep keys in `!command`/`$NAME` form; never put a literal key).

### `raspberry-pi-4` (server)
- Vendor kernel `linuxPackages_rpi4` from `nixos-raspberrypi` (`modules/impl/hardware-rpi4.nix`), built with that input's nixpkgs and fetched from its author's cache; the input follows `develop`, which can be ahead of the cache, so check with `nix build --dry-run` after bumping it. **Never** set `inputs.nixpkgs.follows` on `nixos-raspberrypi`.
- Assertion in `modules/impl/rpi.nix` keeps Nextcloud PHP >= 8.4.27 (PHP2Shell).
- Nothing is published to the internet. Web services bind localhost (`nginx.defaultListenAddresses`) and reach the tailnet via Tailscale Serve (`my.tailscale.serve`): 443 T3 Code (`t3code` system user, `t3code pair` prints URL+QR), 8443 Nextcloud (local access: root only), 3000 Gitea (git over system sshd). sshd accepts home LAN and `tailscale0` (`PermitRootLogin = "prohibit-password"`).
- T3 Code on RPi sends sessions to laptop (`my.tailscale.t3codeLaptopRole`): laptop serves T3 desktop on `https://nixos.<tailnet>` (443 -> 3773, local owner rule root + `dinosaur`); RPi resolves it via `networking.hosts` and restricts new `tailscale0` outbound connections to `t3code`.
- Wi-Fi (`home-wifi` from `wifi.age`, `home-wifi-reconnect` timer every 5 min).

## Secrets (agenix)
- Rules: `modules/_secrets/secrets.nix`, public keys: `modules/_secrets/keys.nix`. Laptop receives everything; less-trusted RPi only `toAllHosts`. Rekey: `cd modules/_secrets && sudo agenix -r -i /root/.ssh/id_ed25519`.
- User secrets (`modules/impl/base.nix`): owner `my.host.defaultUser`, mode `0400`, never `group = "users"`. Service secrets: service user or root `0400` (`LoadCredential`/`EnvironmentFile`).
- Never export secrets globally. Inject per process (fish wrappers for `prime-agent`/`opencode2`, `nix-access-tokens` user unit). Never put secret values in `.nix` files.
- Backup-only `*.age` files (`laptopOnly`): `brulion-android-keystore.age`, `brulion-fdroid-key.age`, `nextcloud-adminpass.age`, `notes.age`, `google-api-key.age`.

## Security invariants — do not regress
- `nix.settings.trusted-users` stays default (root only).
- No passwordless root paths for user or agent accounts (no NOPASSWD sudo, no Snapper `ALLOW_USERS` on `configs.root`).
- `/etc/ai` (runtime skill drop-in) is `0755`, owned by `my.host.defaultUser`.
- Root never writes through paths an unprivileged account controls.
- Runtime-fetched code is pinned.
- RPi is less trusted than laptop: none of its keys log into laptop; the only path to `dinosaur` is the paired T3 link from RPi `t3code` (do not widen it); no `nix.buildMachines` to laptop.
- Laptop sshd and Brulion port 8790 over `tailscale0`: phone tailnet addresses only (`from=` on `authorizedKeys` + iptables). Never open port 22 on `tailscale0` for the whole tailnet. Pi Roam's Serve port 8799 on the laptop is for the phone only and must stay closed to `tag:rpi` in the tailnet access policy (admin console, not in this repo).
- Tailscale: `--netfilter-mode=nodivert` (RPi also `--accept-dns=false`); never `trustedInterfaces = [ "tailscale0" ]`, `--operator` or Funnel. Local `lo` traffic to `100.64.0.0/10` and `fd7a:115c:a1e0::/48` is always rejected; `my.tailscale.serve.<port>.users` enforces local owner rules; `ollama` enforces localhost owner rules.

## Binary caches
Set in `nix.settings` next to what they serve, always from the input's own author (addresses and keys are repeated in the first-switch commands in `README.md`; change both):
- both hosts: `cache.nixos.org` and `cache.numtide.com` (`llm-agents`, `modules/impl/base.nix`; `?priority=41` keeps nixpkgs paths on `cache.nixos.org`, **never** set `inputs.nixpkgs.follows` on `llm-agents`),
- one kernel cache per host, not trusted by the other: `cache.lantian.pub/lantian` (`nix-cachyos-kernel`, `modules/impl/desktop.nix`) on `nixos` and `nixos-raspberrypi.cachix.org` (`modules/impl/hardware-rpi4.nix`) on `raspberry-pi-4`.

No `nixConfig` and no other or own binary cache. Proton-CachyOS, the `nvidia-open` module and `brulion` compile locally when updated.

## Development workflow
- Work inside `nix develop` (pre-commit hooks: gitleaks, nixfmt, statix, deadnix). Claude Code: alias `claude-nixos`.
- **No GitHub Actions:** test and verify everything locally.
- `flake-update` updates `flake.lock` and local packages (`helium`, `waywallen`, `blood` in two arch passes; `waywallen-kde-plugin`, `basalt`; `strata` plus `strata-engines.json` from the release `strata-feed.json`; `pi-roam` by replacing its manifest).
- **Git (mandatory):** commit every change (`area: short lowercase summary`: `nixos:`, `rpi:`, `base:`, `packages:`, `docs:`). Push to `origin` only after verification (`update` deploys straight from GitHub). Work started outside `/etc/nixos` and pushed to `master`: fast-forward `git -C /etc/nixos pull --ff-only` when clean.
- Temporary upstream workarounds get an entry in `temporary-fixes.md` with removal condition and code comment.
- Record added/removed/rejected directions in `docs/DECISIONS.md` in the same commit.
- Talk to the user in Polish; AGENTS.md (`GEMINI.md`), `SKILL.md` and commit messages are in English.

## Verification (before every commit)
1. Lint: `nix develop -c prek run --all-files` or `nix build --no-link .#checks.<system>.pre-commit` (gitleaks, nixfmt, statix, deadnix).
2. Evaluate every affected host: `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`.
3. Render and inspect generated config (`builtins.toJSON`, systemd units, firewall rules, wrappers) when touched.
4. Host `nixos`, when packages, overlays, kernel or services change: `nixos-rebuild build --flake .#nixos` and `nix store diff-closures /run/current-system ./result`. Stop and ask before a build that would compile CUDA or the kernel locally.
5. Activation needs root and is done by the user in their own terminal (`update-local`).

## Code quality rules
- Minimal, declarative and reproducible: no imperative state, no speculative options, no dead bindings, pure flake evaluation.
- Keep Nix expressions plain and direct: do not introduce host-builder wrappers (`mkHost`) or custom local helper/DSL functions when direct `inputs.nixpkgs.lib.nixosSystem` calls and plain attribute sets work cleanly.
- All custom NixOS code stays inside `modules/impl/`: pure option declarations (`modules/impl/options.nix`), site constants (`modules/impl/site.nix`), pure implementations (`modules/impl/*.nix`, zero `options =`) and the unified overlay module (`modules/impl/default.nix`). Host files (`modules/hosts/*.nix`) contain no custom code — only `self.nixosModules.default`, upstream modules and plain option values.
- Shell scripts: `pkgs.writeShellApplication` with `runtimeInputs`. Executables: `lib.getExe` / `lib.getExe'`. Generated configs: `builtins.toJSON` or `pkgs.formats.*`. Shell interpolation: `lib.escapeShellArg`.
- Must pass `nixfmt`, `statix` and `deadnix --no-lambda-pattern-names` with zero findings. Never `with lib;`; `with pkgs;` only for plain package lists; no `rec { }` (packages use `finalAttrs`); `pkgs.stdenv.hostPlatform.system` (never `pkgs.system`); no emoji; no commented-out code; no `builtins.trace`.
- Never read or print decrypted secrets (`/run/agenix*`). Never weaken firewall, SSH, sudo, `trusted-users` or unit sandboxing.
- Never write scratch files into the worktree; never activate a configuration (`switch`/`boot`/`test`/`update*`); report verification steps and results in a Markdown table.

## Commands
```sh
sudo nixos-rebuild switch --flake .#nixos          # or .#raspberry-pi-4
update / update-boot / update-reboot               # remote flake (github:janusz-bit/nixos), --refresh
update-local / update-local-boot                   # /etc/nixos
update-my-pkgs                                     # fish: nix run /etc/nixos#flake-update
```
