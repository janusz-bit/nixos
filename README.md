# janusz-bit/nixos

Declarative NixOS flake for two machines ([flake-parts](https://flake.parts) + [import-tree](https://github.com/vic/import-tree), all custom options and implementations bundled as one overlay in `modules/impl/`, no Home Manager, secrets with [agenix](https://github.com/ryantm/agenix)).

| Host | Machine | Role |
|---|---|---|
| `nixos` (= `default`) | Lenovo LOQ 15IRX10 laptop (`x86_64-linux`, NVIDIA PRIME) | workstation: Plasma 6 (Wayland), dev, AI/local Qwen4, gaming |
| `raspberry-pi-4` | Raspberry Pi 4B (`aarch64-linux`) | home server, tailnet-only via Tailscale Serve: Nextcloud, Gitea, T3 Code, Ollama |

**Where to read next**

- [`docs/INSTALL.md`](docs/INSTALL.md) — reinstalling `nixos` (Live ISO + Insyde Secure Boot) and `raspberry-pi-4`.
- [`AGENTS.md`](AGENTS.md) — architecture map, security invariants, pitfalls and verification steps.
- [`docs/DECISIONS.md`](docs/DECISIONS.md) — what was tried and removed, and what stays.
- [`temporary-fixes.md`](temporary-fixes.md) — active upstream workarounds and removal conditions.

## Layout

```
flake.nix                      inputs, outputs = flake-parts + import-tree ./modules
modules/
  default.nix                  systems, local-packages overlay, packages, devShell, pre-commit
  impl/                        all custom NixOS code (options, site constants, implementations, unified overlay):
    default.nix                unified NixOS overlay module (`self.nixosModules.default` / `self.modules.nixos.default`)
    options.nix                all custom NixOS option declarations (`my.*`) — zero implementation logic
    site.nix                   owner/repo constants (`my.site.*`)
    base.nix                   Nix, shell (bash->fish, tmux), git, SSH, fail2ban, T3 policy, rebuild aliases, agenix
    tailscale.nix              Tailscale, Tailscale Serve, phone allowlist, localhost owner rules, RPi<->laptop T3 link
    ai.nix                     AI skills, models and multi-agent harness (Prime Agent, Pi, Claude, Codex, opencode2, Antigravity)
    desktop.nix                CachyOS kernel, tuning, Plasma 6, audio, connectivity, locale, printing, apps, browsers, dev, Android, AI tools
    gaming.nix                 Steam + Proton-CachyOS, GameMode, dbdrun, rdr2run, The Dark Mod
    qwen4.nix                  on-demand socket-activated NInfer Looped Qwen4-35B-A3B
    qwen4-basalt.nix           on-demand socket-activated Basalt Qwen4-35B-A3B Uncensored v2 NVFP4
    qwen4-performance.nix      CPU priority and `performance` power profile while a Qwen4 engine runs
    rpi.nix                    RPi resources, network/Wi-Fi, SSH, Nextcloud, Gitea, Ollama, T3 Code
    hardware-loq.nix           Lenovo LOQ 15IRX10: facter, NVIDIA PRIME + 620.85.02 + KWin iGPU render, thermal limits
    hardware-rpi4.nix          RPi 4B board: vendor kernel, LEDs off, PWM fan (`_pwm_fan.py`)
  hosts/                       purely declarative host configs (`self.nixosModules.default` + upstream modules + options):
    nixos.nix                  laptop: disko, Limine+Secure Boot, Snapper, stock/quiet specialisations
    raspberry-pi-4.nix         RPi: ext4 root, users and SSH authorized keys
  hardware/                    `facter.json` and `M27Q.icm` (external KWin ICC path — do not move)
  _secrets/                    agenix `*.age` files, `keys.nix` and `secrets.nix`
  skills/                      local skills (`nixos-system`, `babysit-pr`, `catch-up`, `cloud-factory`, `council`, `file-pr`, `full-send`, `full-stop`, `manual-qa`, `model-routing`, `todo-orchestrator`, `todo-orchestrator-init`, `todo-orchestrator-status`, `todo-worker`, `wait-for-device`)
packages/                      local packages (`basalt`, `cpu-xray`, `helium`, `ninfer`, `pi-roam`, `strata`, `thedarkmod`, `waywallen`, `waywallen-kde-plugin`), `flake-update` and `install.sh` (`#install`)
```

## Everyday use

```sh
update              # switch to latest GitHub master (--refresh)
update-local        # switch to /etc/nixos
update-boot / update-reboot / update-local-boot
nix develop         # dev shell: nixfmt, statix, deadnix, gitleaks, flake-update
flake-update        # update flake.lock and local packages (alias: update-my-pkgs)
```

Verify changes locally (no GitHub Actions CI):
`nix build --no-link .#checks.<system>.pre-commit`, host evaluation
(`nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`)
and `nixos-rebuild build --flake .#nixos`.

## First switch with the binary caches

A system uses the caches from this flake only after it has switched to it once. Run the host's
command below on a fresh install, or after a cache address or key changes; otherwise that one switch
compiles the kernel and the AI agents locally. Afterwards plain `update` is enough. It has to run as
root (`sudo nixos-rebuild`, not `update`): Nix ignores these options from other users.

```sh
# raspberry-pi-4
sudo nixos-rebuild switch --flake github:janusz-bit/nixos#raspberry-pi-4 --refresh \
  --option extra-substituters 'https://nixos-raspberrypi.cachix.org https://cache.numtide.com?priority=41' \
  --option extra-trusted-public-keys 'nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI= niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g='

# nixos (laptop)
sudo nixos-rebuild switch --flake github:janusz-bit/nixos#nixos --refresh \
  --option extra-substituters 'https://cache.lantian.pub/lantian https://cache.numtide.com?priority=41' \
  --option extra-trusted-public-keys 'lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ= niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g='
```

The addresses and keys repeat `nix.settings` from `modules/impl/base.nix`, `desktop.nix` and
`hardware-rpi4.nix`; change both places together.

## Reinstalling `nixos`

See [`docs/INSTALL.md`](docs/INSTALL.md) for the backup checklist, RPi 4 steps and Insyde Secure Boot notes:

```sh
# From an official NixOS Live ISO (UEFI):
sudo nix --extra-experimental-features 'nix-command flakes' \
  run github:janusz-bit/nixos#install -- --backup /tmp/backup

# After reboot, if /var/lib/sbctl was not restored (BIOS in Setup Mode):
sudo nix run /etc/nixos#install -- secure-boot
```
