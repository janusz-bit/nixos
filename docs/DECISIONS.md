# Decisions

What the user already tried in this flake and took out, and what stays. Read it before proposing
any of it again; reopen a topic only when the user does. Dates are the commits (`git log`). When the
user decides something new, add a line here in the same commit.

## Taken out

- **Notifications from agents to the phone or Matrix.** claude-notify through Hermes and Matrix
  (removed 2026-11-05); the Hermes agent and the Matrix server (2026-11-13; bringing Matrix back for
  agents was asked for and withdrawn on 2026-11-21); ntfy on the
  RPi (2026-11-20); picoclaw (tried and reverted before a merge, 2026-11-19). Brulion now delivers notifications
  from AI agents.
- **Own Nix binary caches.** The tailnet cache on the RPi (2026-11-26), the own `janusz-bit`
  cachix (2026-12-04). Attic inside the tailnet was asked about on 2026-11-26 and is not in the
  config. The three upstream caches dropped in the same period are back, see **Stays**.
- **Publishing from the RPi to the internet.** Cloudflare Tunnel and ttyd (2026-11-06): every
  service is reached only through the tailnet (Tailscale Serve). The home network is behind CGNAT
  with no inbound ports, so headscale cannot run at home.
- **impermanence** (asked for and withdrawn on 2026-11-18): fewer Btrfs snapshots instead.
- **Home Manager**: asked about on 2026-10-30 and 2026-11-08; the flake stays without it, agents'
  skills and models go through the `ai.*` modules.
- **The offline installer ISO** (2026-11-05).
- **THP `max_ptes_none` tuning** and its VM test (2026-12-06).
- **herdr and orca** (2026-12-03); the Qt skills pack and the `reverse-engineer-anything` and
  `trilium-notes` skills (2026-11-16); the Trilium server (2026-10-22; the app stays on the laptop).
- **Ternary Bonsai models** (2026-11-10, the looped one on 2026-12-05).
- **The v1.0 loop adapter on Qwen4-35B-A3B and its OBLITERATED variant** (2026-12-06): the
  GSQ-RCO quantization replaced them (v1.0 had layer LoRAs that kept loop gates < 2%; the
  controlled zero-LoRA v2.2 adapter was re-enabled on 2026-12-07); OBLITERATED stays out
  (uncensored red-teaming is handled by `GSQ-RCO IQ3_XXS Uncensored` since 2026-12-12).
- **The prebuilt NInfer release** (2026-12-06): NInfer is built from source.
- **thermald on host `nixos`** (2026-12-06): its adaptive Intel DPTF policy overrode the static RAPL limits (cutting PL1 to 35–50 W under dGPU load and overriding the 60 W quiet limit); the user keeps static RAPL limits instead. It stays on in specialisation `stock`.
- **Agents reading the RPi's logs over SSH** (a separate read-only key, proposed 2026-12-06): not wanted. The user runs commands on the RPi and pastes the output.
- **Upstream `tstack` flake input (`sol-loop`, `takeover`, standalone `leaving-pr-comments`/`modernize`) and `opencharts` local package** (2026-12-07; updated 2026-12-17): the upstream `tstack` input was removed as unused (disabled 2026-12-05) and remains out (`sol-loop` targets disabled OpenAI Codex/GPT Sol, `takeover` is for multi-contributor teams, and `pr-wait` assumes Macroscope/Greptile bots); the 6 useful workflows were replaced by locally adapted skills under `modules/skills/` (see **Stays**).
- **LAN SSH (`base-ssh-lan`) on host `nixos`** (2026-12-07): laptop SSH is accepted only from the phone over `tailscale0` (`nixos-ssh`); home LAN subnet overlapped with hotel/cafe networks and had no declarative LAN keys.
- **`cups-browsed` and `mullvad-exclude` setuid wrapper** (2026-12-07): `cups-browsed` caused 90 s shutdown hangs and untrusted-LAN IPP exposure; `mullvad-exclude` added an unneeded setuid-root binary.
- **Post-thinking sampling (`--post-thinking-temperature 0.6`) on Qwen4** (added 2026-12-06, removed 2026-12-08): NInfer (`Qwen4ExpCore::speculates`) disables all speculative decoding throughout `<think>...</think>` while a sampler switch is pending; replaced with a single `--temperature 0.7` to keep MTP speculation active.
- **GitHub Actions CI** (2026-12-08): removed `.github/workflows/`, `modules/github-actions.nix`, `hosts.<name>.buildOnTags` and the `github-actions-nix` input; all linting, evaluation, builds and VM tests run locally.
- **Niri and Noctalia second desktop session** (`desktop-noctalia`, 2026-12-09): removed; KDE Plasma 6 stays the only graphical session.
- **Repository simplification and removal of unused features** (2026-12-09): kept `flake-parts` + `import-tree ./modules`, dropped generated `docs/reference/` (`modules/docs.nix`), separated pure option declarations (`modules/options.nix`) + site constants (`modules/site.nix`) from pure implementations (`modules/impl/`) and host configs (`modules/hosts/`); removed unused `wsl` host (`nixos-wsl`), replaced `modules/installer/` (`install-system`, `post-install`) with a minimal `packages/install.sh` (`packages.x86_64-linux.install`) + `docs/INSTALL.md`, removed `base-lockdown` + `modules/checks/` VM tests, `rpi-sd-image`, unused scripts (`flake-release`, `package-import`, `repo-sync`), unused local packages (`bootdev-cli`, `llama-cpp-prism`, `unsloth-desktop`), `nix-index-database`/comma, `syncthing`, `flatpak`, `devenv`, `podman`, `mullvad-vpn`, `gaming/launchers.nix` (`heroic`, `lutris`, `prismlauncher`, `protonup-qt`), unused skills (`claude-usage`, `obscura`, `impeccable`) and unused desktop/dev/AI apps (`tor-browser`, `mullvad-browser`, `vscode`, `vscodium`, `jupyter-all`, `mingwW64`/`wine64`, `tea`, `chatgpt`, `antigravity-ide-fhs`, `repomix`, `vlc`, `alacritty`, `element-desktop`, `joplin-desktop`, `pinta`, `losange`, `foliate`, `elisa`, `kdenlive`, `krecorder`, `qrca`, `kolourpaint`, `kleopatra`, `partitionmanager`, `freecad-qt6`, `qbittorrent-enhanced`, `hw-probe`, `libreoffice-qt`, `vulnix`, `chafa`).
- **`mkHost` and custom Nix helper functions** (2026-12-12): removed `_module.args.mkHost`, `flake.modules.nixos.host-*` wrappers, and bespoke local helper/DSL functions (`opt`/`req`, `mkWrapper`, `userSecret`, `secretPath`, `ipTables`, `rebuild`, `ezaAlias`, `mkRule`/`ipBoth`/`del`/`tsUnit`, `skillDir`/`fact`/`oai`/`vr`/`modelsJson`, `oomDropin`, `hf`, `ledOff`, `phoneRule`, `btrfsSub`, `media`, `fetchEngine`); hosts call `inputs.nixpkgs.lib.nixosSystem` directly with plain NixOS attribute sets.
- **Global `PROTON_ENABLE_WAYLAND=1` in `GAMEMODERUNEXEC` (`modules/impl/gaming.nix`)** (2026-12-19):
  activating `winewayland.drv` globally on NVIDIA PRIME offload (RTX 5060 -> Intel iGPU / KWin)
  added ~1–1.9 ms/frame presentation overhead in native Vulkan RDR2 (~8–13% FPS loss vs XWayland);
  XWayland stays the default under `gamemoderun`, with `PROTON_ENABLE_WAYLAND=1` opt-in per game.
- **Experimental `nvdriver` (`nvidia_rs`) boot-menu specialisation on host `nixos`** (added 2026-12-17,
  removed 2026-12-20): removed `modules/impl/nvdriver.nix` (`my.nvdriver.enable`),
  `modules/impl/_nvdriver-patches/`, specialisation `nvdriver` in Limine, and the root `rust-overlay`
  flake input; stock `nvidia-open` 620.85.02 stays the driver.
- **`OLLAMA_API_KEY` and `OPENROUTER_API_KEY` secrets and cloud providers** (removed 2026-12-21):
  no longer used; removed `modules/_secrets/ollama-api-key.age` and `openrouter-api-key.age` (and
  their `secrets.nix` / `age.secrets` entries), dropped the `pi`/`oppi` fish secret wrappers,
  `ollama-serve` `LoadCredential` wrapper and `OLLAMA_API_KEY`/`OPENROUTER_API_KEY` injections from
  `prime-agent`/`opencode2` (`prime-agent` wrapper stays only on hosts with `triliumMcpUrl`),
  removed `ollama-cloud` and `openrouter` providers from `modules/impl/ai.nix`, and switched
  `prime-agent`'s default model to local `basalt-qwen4/qwen4-35b-a3b` (falling back to
  `ninfer-qwen4` / `ollama/ornith:35b`).
- **Building Helium from source on host `nixos`** (asked about on 2026-12-23 because of stutter): not
  done. Upstream's release is already an official build with PGO on Helium's own profile, the nixpkgs
  Chromium recipe sets `chrome_pgo_phase = 0`, and there is no cache for a local build. Waking the
  dGPU was one measured cause of the stutter (hiding NVIDIA's Vulkan ICD in fix 25 was tried and
  reverted on 2026-12-25, see below).
- **Brulion on `raspberry-pi-4`** (added 2026-11-21, removed 2026-12-24 at the user's request):
  `services.brulion-acp` (Claude Code for the phone on Tailscale Serve port 8790, over a synced copy
  of the Nextcloud `Notatki` folder), `services.brulion-mcp` (the same notebook for T3 agents on
  `127.0.0.1:8780`), their secret `brulion-acp-nextcloud.age` and `my.site.users.nextcloud`. The
  notes stay in Nextcloud, and Brulion stays on host `nixos`: the app, its skill, and port 8790 for
  the phone.
- **`tmux` TUI automation and direct cloud-session steering in `cloud-agent`** (added 2026-12-23,
  removed 2026-12-24 at the user's request): dropped `agy` (`--remote-agent`, `agentview`) and
  `claude` (`--cloud`, `--teleport`) `tmux` paste/capture commands from `_cloud-agent.sh` and
  `tmux` from `t3code.service`'s `PATH` on `raspberry-pi-4`, avoiding consumer-OAuth external
  meta-harness loops and unofficial TUI scraping; replaced by the pure GitHub `cf:v1` dialog
  protocol below.
- **Hiding the NVIDIA Vulkan driver from Helium (`VK_LOADER_DRIVERS_DISABLE=nvidia_icd*`)** (added
  2026-12-23, removed 2026-12-25 at the user's request): after browser issues the user reverted
  temporary fix #25 in `modules/impl/desktop.nix` back to plain `pkgs.helium` so Vulkan/WebGPU in
  Helium can see the NVIDIA driver again (normal rendering stays on the Intel iGPU).
- **No NixOS manual in the specialisations, and evaluation advice for agents** (added and removed
  2026-12-25 at the user's request, PR #78): `stock` and `quiet` build the manual again, and
  `AGENTS.md` and the `nixos-system` skill no longer tell agents to batch `nix eval` calls.
- **Other Qwen4-35B-A3B packs and flags on the 8 GB RTX 5060** (measured 2026-12-25; the chosen setup is
  under **Stays**). Basalt: the `STQ-3.000bpw` uncensored pack decodes 35-50% slower (measured under
  background load) for a KLD of 0.102 against 0.080; `--drafter mtp` is slower than the default
  DFlash 2; `--kv int8` lowers KLD to 0.074 but is no faster and takes the VRAM of the experts in long
  conversations; `--kv k8v5` reads prompts 40% slower; `--route-tail-skip 6` raised KLD on the previous
  pack; the DMTP drafter (attached with upstream's `convert.py --dmtp`) decodes 14-25% slower, as it takes
  VRAM from the experts. No gain beyond noise (about 3%): `--spec 5`, `--pool-workers` 7 to 11,
  `--pool-affinity p-cores`, one thread per core by `taskset`, `--adapt-swaps 24`, `--adapt-decay 0.93`,
  `--relaxed-drafting` and `--vram-reserve-mib` 160 or 300. `--route-prior` does nothing on
  this model. NInfer: `--spec dflash2` gains up to 11% while thinking and loses 10-13% in prose, and
  `--prefill-chunk 4096` runs out of VRAM.
- **NInfer (`packages/ninfer.nix`) and `qwen4.service` (`modules/impl/qwen4.nix`)** (added
  2026-12-06, removed 2026-12-28 at the user's request): dropped the local NInfer package, option
  `my.qwen4.enable`, socket-activated `qwen4` service (`127.0.0.1:8087`, Looped v2.2 GSQ-RCO Q4_K_S
  + BF16 n-gram + runtime OpenUncensored LoRA), and `ninfer-qwen4` client provider entries in
  `modules/impl/ai.nix` and `modules/skills/model-routing/SKILL.md`; `qwen4-basalt` stays as the
  sole local Qwen4 service and `my.ai.opencodeModel` on host `nixos` switched to
  `basalt-qwen4/qwen4-35b-a3b-opencode`.

## Stays

- **OBS from `cache.nixos.org`** (2026-12-25): `obs-studio` without `cudaSupport`, with the driver
  libraries added to the wrapper's `LD_LIBRARY_PATH`. In nixpkgs that flag only adds a RUNPATH, but it
  changes the derivation, so OBS compiled locally for about 15 minutes on every nixpkgs bump.
- **Tor Browser** (removed as unused on 2026-12-09, added back on 2026-12-19 at the user's
  request): `tor-browser` in the desktop browser list on host `nixos`.
- **The tailnet:** every device reaches every device (ACL, 2026-11-06); RPi services listen on
  localhost and are published to the tailnet through `customBot.tailscaleServe`.
- **T3 Code** on the laptop, and on the RPi behind Tailscale Serve (after several rounds of adding
  and removing it, 2026-11-02 to 2026-11-05).
- **`nix-optimise` weekly, after the weekly GC** (2026-12-25, both hosts): daily runs read 4.3 TiB in
  76 days on host `nixos`, also for builds that the next GC deleted (136 to 606 GiB a week in
  December).
- **Snapper:** one daily and one weekly snapshot of `/` and `/home` (2026-12-04).
- **Codex** on both hosts and in the standalone Home Manager config (removal asked for and withdrawn
  on 2026-12-22).
- **The numtide cache for `llm-agents` on both hosts** (`cache.numtide.com`, dropped on 2026-10-20,
  added back on 2026-12-22 at the user's request): T3 Code, opencode2, Antigravity CLI and Prime Agent
  are fetched instead of compiled. `?priority=41` overrides its advertised 30, so `cache.nixos.org`
  stays the first source for everything it has.
- **One upstream kernel cache per host** (2026-12-22, at the user's request); neither host trusts the
  other's. No caches besides these, numtide's and `cache.nixos.org`. Host `nixos`:
  `cache.lantian.pub/lantian` from the `nix-cachyos-kernel` author, which replaces
  `attic.xuyh0120.win/lantian`, dropped on 2026-10-16 during its outage (new address and key since
  2026-10-24). `raspberry-pi-4`: `nixos-raspberrypi.cachix.org`, dropped on 2026-12-04 and added back.
- **Local Nix builds on host `nixos` are bounded** (2026-12-25): `max-jobs = 4`, `cores = 8` and
  `nix-daemon` in its own `nix.slice` (CPU and IO weight 20, `MemoryHigh` 60%, oomd as in
  `system.slice`). The defaults allowed 16 builds of 16 threads; on 2026-12-12 and 2026-12-20 one
  system update took 23.1 and 20.8 hours of CPU time, up to 24.1 GiB of RAM and 18.6 GiB of swap, and
  `brulion-tauri` built for 53 minutes next to CUDA packages instead of 7 to 19.
- **Proton CachyOS** as Steam's default compatibility tool (2026-10-12).
- **Dead by Daylight wrapper (`dbdrun`) and GameMode hybrid tuning** (2026-12-12):
  default `-dx11` with `PROTON_DXVK_LOWLATENCY=1` (`dxvk-low-latency` 3.1.1-2,
  `VK_NV_low_latency2` pacing, 10 GiB NVIDIA shader cache without cleanup) and
  optional `DBD_DX12=1` A/B path (`PROTON_VKD3D_LOWLATENCY=1`, `descriptor_heap`,
  `VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains`); GameMode disables iGPU
  governor fallback (`igpu_power_threshold = -1`) and pins games to P-cores;
  PRIME offload restricts Vulkan ICD loading to `nvidia_icd.json`.
- **No CPU undervolting** on host `nixos`: the LOQ firmware locks the voltage offsets (tested on
  2026-12-05); GPU clock offsets and power limits remain possible.
- **Performance thermal profile as the base default, specialisation `quiet` for lower limits**
  (2026-12-14; reversed the 2026-12-06 split): base `nixos` now uses PL1 85 W (RAPL MSR + MMIO),
  factory TCC offset 3 (97 °C), unlocked dGPU clock, and `thermald` off (previously specialisation
  `performance`); the lower thermal limits measured on 2026-12-06 (CPU PL1 60 W, TCC offset 10 /
  90 °C, dGPU core clock locked at 2300 MHz) move to specialisation `quiet` in Limine.
- **Fixes in the base configuration, specialisation `stock` as the boot-menu fallback**
  (2026-12-06): picked over making a specialisation the default Limine entry.
- **Unified custom NixOS options overlay inside `modules/impl/`** (2026-12-15): moved
  `modules/options.nix` and `modules/site.nix` into `modules/impl/`, moved host-level custom logic
  (phone tailnet firewall rules, `stock` NVIDIA driver workaround toggle, Snapper helper) into
  `modules/impl/`, and composed all custom options, site constants and implementations into a
  single overlay module (`modules/impl/default.nix` -> `self.nixosModules.default` /
  `self.modules.nixos.default`); host configs under `modules/hosts/` import that overlay plus
  upstream hardware/disko modules and contain only plain option assignments.
- **Locally adapted PR/review workflow skills in `modules/skills/`** (2026-12-17): added
  `babysit-pr`, `catch-up` (combining thread revival with stale-PR `modernize`), `council`,
  `file-pr`, `full-send`, and `full-stop` (adapted from MIT-licensed `t3dotgg/tstack`) on both
  `nixos` and `raspberry-pi-4`, tailored for solo repos with and without CI (`brulion`, `nixos`),
  linked laptop/RPi T3 Code workflows, and active providers (`claudeAgent` + `antigravity` without
  assuming disabled `codex`/GPT Sol or review bots).
- **Agents run a repository's full gate once per PR** (2026-12-25): the skills that ship PRs
  (`todo-orchestrator`, `todo-worker`, `full-send`, `full-stop`) test only the changed files or crate
  while editing and leave repeated full runs to the PR's CI. From 2026-12-05 to 2026-12-25 agents ran
  Brulion's full web gate 455 times in 167 worktrees; 288 of these were repeats and took 14.6 hours.
  A repository's own guide still decides what the gate is.
- **Role-based `model-routing` skill in `modules/skills/`** (2026-12-17; updated 2026-12-22):
  added `model-routing` on both `nixos` and `raspberry-pi-4` to encode evidence-backed model
  strengths, the task-to-model matrix (`claude-fable-5-2` for high-stakes UI/UX design/prototypes
  and escalations that `claude-opus-5-6` did not solve; `claude-opus-5-6` for daily-driver
  architecture, specs, hard Rust/crypto engineering/concurrency and polished UI code;
  `gemini-4-carbon` selectively for deep cybersecurity/CWE audits, formal proofs, stubborn
  deadlocks, and the cryptography and pretraining research that Opus 5.6 reroutes;
  `gemini-4-neon` for orchestration, 1M-context repo audits and multi-file refactors;
  `claude-sonnet-5-6` (added 2026-12-22) and `gemini-helium` — replacing `gemini-4-hydrogen` — for
  bulk/scoped implementation, CLI/CI fixes, webdev, parallel workers and tests, split over two
  quota pools, with `gemini-helium` also for triage; `pi` local `qwen4` / `kimi-k3:cloud` for
  private, offline, uncensored or zero-quota fallback), cross-family review
  (`Generator != Reviewer`), and quota-exhaustion fallbacks. `claude-opus-5-5` and
  `claude-sonnet-5-5` were taken out at the user's request on 2026-12-22 and are no longer routing
  targets or fallbacks.
- **Separate `oppi` wrapper instead of a global Pi extension on host `nixos`** (2026-12-18; updated
  2026-12-21): pinned `github:huggingface/oppi` (`flake = false`), exposed `/etc/pi/oppi.ts`, and
  added an `oppi` CLI wrapper (`pi --extension`) in `modules/impl/desktop.nix`. Keeps vanilla `pi`
  unchanged with its interactive prompt and `/etc/pi/skills`, since `oppi.ts` replaces Pi's system
  prompt and tools.
- **Red Dead Redemption 2 DLAA wrapper (`rdr2run`) and `render_preset_latest` DRS fix** (2026-12-19):
  uses NVIDIA driver/NGX DRS overrides through `dxvk-nvapi` (`NGX_DLSS_SR_MODE=dlaa`, optional
  `RDR2_DLSS_SCALE` for custom scaling ratios like Ultra Quality, and
  `NGX_DLSS_SR_OVERRIDE_RENDER_PRESET_SELECTION=render_preset_latest`) instead of file-modifying
  wrappers like DLSSTweaks, keeping Rockstar Games Launcher files untouched; also fixes
  Proton-CachyOS `11.0.20261204`'s invalid `=latest` DRS preset string globally in
  `GAMEMODERUNEXEC` (`temporary-fixes.md` #23).
- **Basalt (`jesdga95/basalt`) and separate on-demand Qwen4-35B-A3B NVFP4 service (`qwen4-basalt`)**
  (2026-12-20): packaged prebuilt Linux x64 Blackwell (`sm_120`) release in `packages/basalt.nix`
  (bundled Python env + `libcublas` 13 + driver RUNPATH + `ffmpeg`) alongside a dedicated
  socket-activated `qwen4-basalt{,-proxy.socket,-proxy}` service on `127.0.0.1:8088`
  (`modules/impl/qwen4-basalt.nix`, first with the `SC117` Abliterated `NVFP4` pack, elastic KV,
  `--ple-io direct`, `--vision dynamic`, 30 min idle stop)
  exposed as a separate `basalt-qwen4` provider in Prime Agent, Pi and opencode2. Mutually exclusive
  with `qwen4.service` (`Conflicts=` + `After=`) so switching between NInfer (Looped v2.2
  Uncensored + BF16 n-gram) and Basalt (native NVFP4 + DFlash 2 + vision) automatically
  frees the 8 GiB RTX 5060 VRAM. Context raised from 131072 with `--kv int8` to 262144 with
  `--kv nvfp4` (2026-12-22): by `basalt --gpu-plan` the largest context that starts on this card is
  275456 with `int8` (about 150 MiB of VRAM to spare at 262144) and 456704 with `nvfp4`, for a small
  quality cost. `--kv-resident` reaches 1M but gives up VRAM experts in short conversations and
  needs more pinned RAM.
- **`qwen4-basalt` tuned for quality and speed: spellbreak v2 pack, Basalt 0.11.0, `--route-tail-skip 7`,
  `performance` power profile** (2026-12-25): replaced the `SC117` Abliterated NVFP4 pack with
  `geoffsym/spellbreak_Qwen4-35B-A3B-uncensored-basalt` (Uncensored v2 NVFP4). Divergence from the
  BF16 model (`basalt-bench --quality --smoke`, 21 conversations, `--kv nvfp4`) fell from KLD 0.107
  to 0.080 (-25%, better in 19 of 21 conversations), top-1 agreement rose from 91.8% to 93.0%.
  Decode and 16k-prompt speed on a quiet machine (two rounds in opposite order, 4 runs each):

  | Configuration | chat | structured | prose | prompt |
  |---|---|---|---|---|
  | 0.10.0, SC117 | 133 tok/s | 280 tok/s | 122 tok/s | 6286 tok/s |
  | 0.11.0, spellbreak v2 | +9% | +10% | +8% | +2% |
  | and `--route-tail-skip 7` | +13% | +15% | +11% | +3% |
  | and `performance` profile | +22% | +21% | +14% | +16% |

  `--route-tail-skip 7` is lossy by design, but its KLD change is within noise (-0.0007, 95% CI -0.0028
  to 0.0015). `qwen4-power.service` (`modules/impl/qwen4-performance.nix`) holds the `performance`
  profile through power-profiles-daemon while either engine runs and drops it with the process; NInfer
  gains 8-15% decode and 29% prefill from it. The user accepted it on battery too. GameMode takes a hold
  of its own (`gamemode-power.service`) instead of setting the profile, because a set cancels other holds.
- **CPU priority for the local Qwen4 engines (`qwen4.slice`, `CPUWeight=1000`)** (2026-12-25, chosen by the
  user over 300 and no priority): about 77% of the experts live outside VRAM and run on the CPU, and every
  window waits for the slowest worker, so background load used to slow the model more than any engine flag speeds it
  up. With 12 busy background threads:

  | Weight | chat | structured | prose | cores left to the load |
  |---|---|---|---|---|
  | 100 (equal) | 97 tok/s | 190 tok/s | 101 tok/s | 10.6 |
  | 300 | 124 tok/s | 264 tok/s | 113 tok/s | 8.8 |
  | 1000 | 138 tok/s | 306 tok/s | 127 tok/s | 7.4 |

  10000 gives the same as 1000. NInfer gains 46-72% at 1000. An idle engine takes nothing. The 30 min
  idle stop stays (asked again on the same day; a cold start takes about 20 s).
- **Pi Roam (`pi-roam`) as a hand-started command on host `nixos`** (2026-12-22): Earendil's browser
  agent workspace (public alpha) packaged in `packages/pi-roam.nix` from upstream's prebuilt `stable`
  pieces, with their manifest committed unmodified as the pin (`packages/pi-roam.json`), instead of
  `curl | sh` into `~/.local/share` or an npm build (no published lockfile, Node newer than nixpkgs).
  No service, autostart or Radius enrollment: its agents run unsandboxed as the user. The user
  wanted it on the phone, so Tailscale Serve publishes it on port 8799 (2026-12-22), which reverses
  the initial "no Serve"; the tailnet access policy has to keep other devices, the RPi first, off
  that port. Roam reads `/etc/pi/models.json` as device policy and refuses literal keys, so that file
  carries the local providers' dummy keys as `!echo <key>`, which plain `pi` accepts too.
- **`frontend` skill from `github:adamholter/frontend-skill` on host `nixos`** (2026-12-22): asked for
  by the user next to `frontend-design`, `ui-ux-pro-max` and `web-design-guidelines`. Pinned as a
  `flake = false` input and named `frontend`, as its `SKILL.md` declares. Upstream keeps the feedback
  library, `work/` and `TASTE.md` inside the skill folder, which is read-only in the Nix store, so
  `modules/impl/ai.nix` points the scripts and instructions to `~/.local/share/frontend-skill`
  (`--replace-fail`: a build error after `flake-update` means upstream reworded one of those lines).
  The library is built by hand from the user's own chats (`SETUP.md`), never at activation.
- **Headless Chromium of the agents renders on the iGPU** (2026-12-25): the `nixos-system` skill gives
  the flags. On 2026-12-25 the Chromium scopes used 37 hours of CPU time (0.3 to 2.4 on earlier days)
  while a test harness started it with `--use-angle=swiftshader`. A systemd drop-in with a low
  `CPUWeight` for `app-org.chromium.Chromium-*.scope` was considered and rejected: Helium creates
  scopes with the same name, so it would also slow the user's browser.
- **`cpu-xray` CLI and skill from `github:jasontitus/cpu-xray` on host `nixos`** (2026-12-23): asked
  for by the user. The skill only drives the CLI, so both come from one package
  (`packages/cpu-xray.nix`), with perf, Valgrind, strace, Clang and LLVM at the end of its `PATH`,
  instead of upstream's `install.sh`, which tracks `main` and links into `~/.claude` and `~/.codex`.
  Not a `flake = false` input: the project is weeks old and untagged and its `SKILL.md` instructs
  agents, so `flake-update` leaves it alone and `rev` is bumped by hand after reading the changes. Not on
  `raspberry-pi-4`. Upstream's local-model stacks (`--with-mistral`, `--with-deepseek`) are not
  packaged.
- **`cloud-factory` skill and GitHub-protocol `cloud-agent` CLI helper on both hosts instead of a
  separate orchestrator daemon (e.g., OpenRig / Gas Town)** (2026-12-23, reworked to pure GitHub
  protocol on 2026-12-24 at the user's request): coordinates Claude Code Cloud (official web
  sessions and Claude Routines with native GitHub triggers) and Google Antigravity Remote Agents
  (official web sessions, Cloud Automations `/automation`, or local read-only T3 Code ACP review)
  solely through GitHub pull requests with human-in-the-loop checkpoints and zero `tmux` or TUI
  automation. `cloud-agent` (`_cloud-agent/`, using only `gh`, `git`, `jq` and `coreutils`)
  bootstraps `cf:*` state labels (`init-labels`), inspects the PR queue (`queue`) and full
  paginated PR protocol state (`status` with strict trusted `author.login` allowlist against
  prompt injection, live `headRefOid` matching, and cross-family approval validation), enforces
  `Generator != Reviewer`, `cf:blocked` gating, and the 3-round fix cap on `post`, bootstraps
  repositories via `init` (labels, `TODO.md` detection, untracked PR audit), and generates
  self-contained `prompt` templates (`queue` and `backlog` modes, using `gh api`/built-in GitHub
  tools for Claude Cloud) for official cloud UIs. Since 2026-12-24 both prompts also adopt open PRs
  without `cf:*` labels (one per run, oldest first, idle for 3 hours, same-repository non-draft PRs
  by the owner), because agents that only read `cf:turn:*` left them without an owner; only the
  family that did not write the PR adopts it, so the two agents never race. Exposes `claude-code`,
  `antigravity-cli`, `gh`, `jq` and `cloud-agent` in `t3code.service`'s `PATH` on `raspberry-pi-4`
  (requiring only `gh` auth on RPi for GitHub coordination) without adding daemons, open ports, or
  weakening service sandboxing or the RPi->laptop trust boundary.
- **`build-slot` on host `nixos`** (2026-12-25): a machine-wide semaphore (2 slots, `flock`) that the
  `nixos-system`, `todo-orchestrator` and `todo-worker` skills put before compiles and full test runs.
  From 2026-11-09 to 2026-12-25 at least two agents built at once in 45% of the minutes with a build,
  at least three in 22%, and the agents' slice reached its 25 GiB `MemoryHigh` on 24 of 39 days, with
  up to 52 GiB in swap. It is voluntary; T3 Code sets the hard limits. Not on `raspberry-pi-4`.
- **Decentralized `todo-worker` skill on both hosts** (2026-12-24, at the user's request): sibling
  to `todo-orchestrator` for completely independent peer agents (CLI sessions, separate machines,
  or cloud routines/automations) operating solely over pure Git and GitHub (`git` + `gh`/`gh api`,
  zero T3 Code tools). Preserves `TODO.md` compatibility (`Implements TODO:`, `**Scope:**`,
  anti-Hydra P0/P1 follow-up bar, anti-starvation, `docs/MANUAL_CHECKS.md`, self-terminating empty
  `## Backlog` loop) while replacing central orchestration with lock-free optimistic Draft PR
  claiming (monotonic GitHub PR-number tie-breaking), mutual peer review before merge (`tw:v1`
  line-1 comment envelopes, `tw:*` labels, strict trusted-author allowlist, live `headRefOid`
  pinning, `reviewer.agent != author.agent` with cross-family preference, 3-round cap + `tw:blocked`
  escalation), and conflict-free post-merge `TODO.md` syncing.
- **EasyEffects and `pipewire-pulse` AGC block on host `nixos`** (2026-12-27): added `easyeffects`
  (Qt6/Kirigami UI with bundled RNNoise, DeepFilterNet and LSP plugins, chosen over a headless
  PipeWire `filter-chain`) alongside `services.pipewire.extraConfig.pipewire-pulse."99-block-agc"`
  (`block-source-volume` for `vesktop`, `electron`, `helium`, `chromium` and `steam`) so WebRTC AGC
  stops pulling down the ALC257 hardware mic volume and turning off `Mic Boost`.
- **`qwen4-basalt` quality upgrade: Basalt `main` (`qwen4exp`), `CreeJee` Swift Heretic ML-Fix
  `NVFP4-Q8PLE`, runtime Multi-LoRA aliases, `--kv int8` at 131K, no `--route-tail-skip 7`,
  `32768` output cap** (2026-12-27): switched `packages/basalt.nix` temporarily from prebuilt
  `v0.11.0` to a `qwen4exp`-only source build of `main` (`95fb7e79da87`, `temporary-fixes.md` #27)
  to get runtime Multi-LoRA (`#4231`) and the UTF-8 `ScriptGuard` fixes (`#4651`, `#4413`).
  Replaced uncalibrated `geoffsym/spellbreak` NVFP4 (`IQ4_NL` PLE) with
  `CreeJee/Swift-Qwen4-35B-A3B-Heretic-Multilingual-Fix-Basalt` (`NVFP4-Q8PLE`: UkisAI `Swift`
  + `Heretic v3` + `Baguvics` langleak-fix + `LPFchan v3.2` + `Q8_0` PLE streamed from NVMe via
  `--ple-io direct`), exposing `qwen4-35b-a3b` alongside zero-reload runtime LoRA aliases
  `qwen4-35b-a3b-pl` (`KamoDrzewiecki/Qwen4-35B-A3B-Polish-LoRA` F16 GGUF at `scale = 0.65`),
  `qwen4-35b-a3b-pi` (`harness-hub/Qwen4-35B-A3B-pi-adapted`) and `qwen4-35b-a3b-opencode`
  (`harness-hub/Qwen4-35B-A3B-opencode-adapted`). Set `max-context = 131072` with `kv = "int8"`
  (recovering ~0.007 KLD over `nvfp4` while leaving VRAM room for the ~126 MiB of adapters),
  dropped lossy `--route-tail-skip 7`, enabled `script-filter = "auto"`, `answer-room = "auto"`,
  `thinking-max-codeblocks = 8` and `force-call-on-reopen = true`, and raised client `maxTokens` /
  `limit.output` in `modules/impl/ai.nix` from `16384` to `32768` on both Qwen4 providers so
  `xhigh` reasoning does not truncate mid-`<think>`. Updated on 2026-12-30: raised `max-running`
  from `1` to `2` for concurrent `pi-roam` / terminal sessions (`basalt --gpu-plan` on the idle
  8 GiB RTX 5060 keeps 1,560 vs 1,565 VRAM experts with the shared elastic KV pool at 131K `int8`),
  enabled per-pack `expert-profile-save`, and moved `totals-file` into `/var/cache/qwen4-basalt/`
  to avoid read-only `/nix/store` writes. Updated on 2027-01-02: added the custom
  `qwen4-35b-a3b-nixos` runtime LoRA alias (`janusz-bit/Qwen4-35B-A3B-NixOS-LoRA`, FP32 PEFT
  `r=16, alpha=32` across all 40 dense/shared-expert layers trained on verified Nix/NixOS +
  anti-forgetting replay) in `modules/impl/qwen4-basalt.nix` and `modules/impl/ai.nix` (Prime
  Agent, Pi, opencode2) without changing existing default models.
- **Mullvad VPN on host `nixos`** (removed as unused on 2026-12-09, added back on 2026-12-29 at the
  user's request): `services.mullvad-vpn` (`enable = true`, `gui.enable = true`,
  `enableExcludeWrapper = false` to keep the `mullvad-exclude` setuid-root wrapper out) in
  `modules/impl/desktop.nix`.
- **Blood (`anomalyco/blood`) CLI, `blood-dev` and bundled agent skill on host `nixos`**
  (2027-01-02, at the user's request): packaged locally in `packages/blood.nix` from official
  upstream release tarballs (instead of upstream `install.sh` or an unofficial third-party flake
  input) and wired through `catalog.blood` in `modules/impl/ai.nix` (enabled in `my.ai.skills` on
  `nixos` only; RPi 4B is ARMv8.0 while Blood's `linux-arm64` defaults target ARMv8.2+). Because
  Blood computes compiler image identity from `NT_GNU_BUILD_ID` (preserved across `patchelf`), the
  prebuilt `std-store` mounts without re-sealing from source. The wrapper defaults `BLOOD_TOOLCHAIN`
  to `local`, refuses `blood update` and `blood toolchain install|default`, wires in-process
  `libLLVM`, a Nix-wrapped Clang (`temporary-fixes.md` #28 for `anomalyco/blood#1775` and `#2375`)
  and wrapped `ld.lld` + `wasm-ld`, and appends fallback tools at the end of `PATH` so project
  `nix develop` shells take precedence; `flake-update` updates both Linux architectures with
  `--use-github-releases --version-regex '^v([0-9]+\.[0-9]+\.[0-9]+)$'`.
- **Strata engines pinned in `packages/strata-engines.json` as per-engine derivations**
  (2027-01-02): instead of letting Strata download unpinned engines at runtime into a writable
  `STRATA_COMPONENTS_DIR` (violating the pinned-code invariant) or hand-maintaining a partial subset
  of engines inside one monolithic derivation, `packages/strata.nix` reads all active
  `linux-x86_64` CUDA 13 engines (`engine` + every model shape, including `nemochonk`, `glimmer`,
  `hy4`, `dsv41`, `inkling2`, `ling32`, `q4_lite`) from `packages/strata-engines.json`, builds each
  as its own derivation (normalizing `$out` -> `$ORIGIN` in shared library `RPATH` so `nix-optimise`
  deduplicates CUDA runtime libraries across engines), symlinks them under `$app/components/`, sets
  `STRATA_NO_AUTO_UPDATE=1`, and refuses mutating `strata update` / `strata components` subcommands.
  `flake-update` refreshes `packages/strata-engines.json` automatically from each release's
  `strata-feed.json`.
- **Basalt returned to prebuilt `v0.12.0` release archive (`temporary-fixes.md` #27 closed)**
  (2027-01-02): switched `packages/basalt.nix` from the `qwen4exp`-only `main` source build back
  to the official prebuilt Linux x64 `v0.12.0` archive (which includes `#4231`, `#4651`, `#4413`
  and all default model architectures, including `mistral5` / NemoChonk-Nano-95B-A7B) and restored
  `basalt` to `flake-update` in `packages/default.nix`.
- **Strata Desktop GUI and Basalt GUI launcher on host `nixos`** (2027-01-02, at the user's
  request): added upstream's Tauri desktop AppImage (`strata-desktop`, pinned alongside the engines
  in `packages/strata-engines.json` and wrapped with `appimageTools.wrapAppImage` in
  `packages/strata.nix` so it shares `~/.local/share/strata/install`, writes `shell-prefs.json` /
  `app-settings.json` under `~/.local/share/strata/`, symlinks `components` to the read-only Nix
  store engines, and disables self-updates), and added a `basalt-gui` wrapper + `Basalt` desktop
  entry in `modules/impl/qwen4-basalt.nix` (using the icon from `packages/basalt.nix`) that opens
  Basalt's built-in web console (`http://127.0.0.1:8088/`, or a passed port/URL) in Helium `--app`
  mode, since Basalt ships no separate native desktop GUI.
- **`OpenUncensored/NemoChonk-Nano-95B-A7B-Uncensored` added to the shared on-demand Basalt router**
  (2027-01-02, at the user's request): pinned the verified MXFP4 `.basalt` conversion of the v2
  checkpoint (`vwdubb/NemoChonk-Nano-95B-A7B-OpenUncensored-MXFP4-Basalt`, 55.15 GiB, with Pixtral
  vision, MTP drafter and Tekken v15 tokenizer) as `nemochonk-nano-95b-a7b-uncensored` alongside
  `qwen4-35b-a3b` (+ its four runtime LoRAs) in `modules/impl/qwen4-basalt.nix`, and exposed it to
  Prime Agent, Pi / Pi Roam and opencode2 in `modules/impl/ai.nix` (keeping existing default models
  unchanged). Enabled `server.lazy = true` with `max-loaded-models = 1` (updating `waitReady` to
  wait for `/v1/status` `.startup.state == "ready"` with zero failed models) so opening Basalt GUI
  or requesting NemoChonk does not preload Qwen4 first and switching models swaps cleanly on the
  8 GiB RTX 5060. Kept `max-context = 131072`, `max-running = 1`, `kv = "fp8"`, `vision = "dynamic"`
  and default VRAM KV (dense weights + MTP + workspace + 131K FP8 KV take ~5.6 GiB of the ~7.2 GiB
  usable VRAM above the 512 MiB reserve, while `kv-resident = "host"` would trade ~652 MiB VRAM for
  ~656 MiB more pinned host RAM on a 31 GiB machine streaming 46.2 GiB of routed experts from NVMe
  and add 14–31% PCIe KV latency); omitted `expert-profile-save` because Basalt `v0.12.0` supports
  it only on `qwen4exp` and `deepseek41`.
