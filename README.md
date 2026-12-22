# janusz-bit/nixos

Declarative NixOS flake for two machines ([flake-parts](https://flake.parts) + [import-tree](https://github.com/vic/import-tree), all custom options and implementations bundled as one overlay in `modules/impl/`, no Home Manager, secrets with [agenix](https://github.com/ryantm/agenix)).

| Host | Machine | Role |
|---|---|---|
| `nixos` (= `default`) | Lenovo LOQ 15IRX10 laptop (`x86_64-linux`, NVIDIA PRIME) | workstation: Plasma 6 (Wayland), dev, AI/local Qwen4, gaming |
| `raspberry-pi-4` | Raspberry Pi 4B (`aarch64-linux`) | home server, tailnet-only via Tailscale Serve: Nextcloud, Gitea, T3 Code, Brulion ACP/MCP, Ollama |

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
  ci.nix                       `hydraJobs.nixos`: slow laptop packages built by GitHub Actions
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
    qwen4-basalt.nix           on-demand socket-activated Basalt Qwen4-35B-A3B Abliterated NVFP4
    rpi.nix                    RPi resources, network/Wi-Fi, SSH, Nextcloud, Gitea, Ollama, T3 Code, Brulion ACP+MCP
    hardware-loq.nix           Lenovo LOQ 15IRX10: facter, NVIDIA PRIME + 620.85.02 + KWin iGPU render, thermal limits
    hardware-rpi4.nix          RPi 4B board: vendor kernel, LEDs off, PWM fan (`_pwm_fan.py`)
  hosts/                       purely declarative host configs (`self.nixosModules.default` + upstream modules + options):
    nixos.nix                  laptop: disko, Limine+Secure Boot, Snapper, stock/quiet specialisations
    raspberry-pi-4.nix         RPi: ext4 root, users and SSH authorized keys
  hardware/                    `facter.json` and `M27Q.icm` (external KWin ICC path — do not move)
  _secrets/                    agenix `*.age` files, `keys.nix` and `secrets.nix`
  skills/                      local skills (`nixos-system`, `babysit-pr`, `catch-up`, `council`, `file-pr`, `full-send`, `full-stop`, `manual-qa`, `model-routing`, `todo-orchestrator`, `todo-orchestrator-init`, `todo-orchestrator-status`, `wait-for-device`)
packages/                      local packages (`basalt`, `helium`, `ninfer`, `pi-roam`, `strata`, `thedarkmod`, `waywallen`, `waywallen-kde-plugin`), `flake-update` and `install.sh` (`#install`)
```

## Everyday use

```sh
update              # switch to latest GitHub master (--refresh)
update-local        # switch to /etc/nixos
update-boot / update-reboot / update-local-boot
nix develop         # dev shell: nixfmt, statix, deadnix, gitleaks, flake-update
flake-update        # update flake.lock and local packages (alias: update-my-pkgs)
```

Heavy laptop packages (CachyOS kernel, `nvidia-open`, CUDA, Rust apps from `modules/ci.nix`) are compiled by
the `laptop-cache` GitHub Actions workflow and downloaded from `janusz-bit.cachix.org`. After pushing an update,
wait for it before running `update`, otherwise the laptop compiles them itself:

```sh
gh run watch "$(gh run list -w laptop-cache -L 1 --json databaseId -q '.[0].databaseId')"
```

Verify changes locally (GitHub Actions only fill the cache):
`nix build --no-link .#checks.<system>.pre-commit`, host evaluation
(`nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`)
and `nixos-rebuild build --flake .#nixos`.

## Reinstalling `nixos`

See [`docs/INSTALL.md`](docs/INSTALL.md) for the backup checklist, RPi 4 steps and Insyde Secure Boot notes:

```sh
# From an official NixOS Live ISO (UEFI):
sudo nix --extra-experimental-features 'nix-command flakes' \
  run github:janusz-bit/nixos#install -- --backup /tmp/backup

# After reboot, if /var/lib/sbctl was not restored (BIOS in Setup Mode):
sudo nix run /etc/nixos#install -- secure-boot
```
