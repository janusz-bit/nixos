# janusz-bit/nixos

Declarative NixOS flake for two machines ([flake-parts](https://flake.parts) + [import-tree](https://github.com/vic/import-tree), separated options and implementations, no Home Manager, secrets with [agenix](https://github.com/ryantm/agenix)).

| Host | Machine | Role |
|---|---|---|
| `nixos` (= `default`) | Lenovo LOQ 15IRX10 laptop (`x86_64-linux`, NVIDIA PRIME) | workstation: Plasma 6 (Wayland), dev, AI/local Qwen4, gaming |
| `raspberry-pi-4` | Raspberry Pi 4B (`aarch64-linux`) | home server, tailnet-only via Tailscale Serve: Nextcloud, Gitea, T3 Code, Brulion ACP/MCP, Ollama |

**Where to read next**

- [`AGENTS.md`](AGENTS.md) — architecture map, security invariants, pitfalls and verification steps.
- [`docs/DECISIONS.md`](docs/DECISIONS.md) — what was tried and removed, and what stays.
- [`temporary-fixes.md`](temporary-fixes.md) — active upstream workarounds and removal conditions.

## Layout

```
flake.nix                      inputs, outputs = flake-parts + import-tree ./modules
modules/
  default.nix                  systems, mkHost, local-packages overlay, packages, devShell, pre-commit
  options.nix                  all custom NixOS option declarations (`my.*`) — zero implementation logic
  site.nix                     owner/repo constants (`my.site.*`)
  impl/                        pure NixOS implementations (zero `options =` declarations):
    base.nix                   Nix, shell (bash->fish, tmux), git, SSH, fail2ban, T3 policy, rebuild aliases, agenix
    tailscale.nix              Tailscale, Tailscale Serve, localhost owner rules, RPi<->laptop T3 link
    ai.nix                     AI skills, models and multi-agent harness (Prime Agent, Pi, Claude, Codex, opencode2)
    desktop.nix                CachyOS kernel, tuning, Plasma 6, audio, connectivity, locale, printing, apps, browsers, dev, Android, AI tools
    gaming.nix                 Steam + Proton-CachyOS, GameMode, dbdrun, The Dark Mod
    qwen4.nix                  on-demand socket-activated NInfer Looped Qwen4-35B-A3B
    rpi.nix                    RPi resources, network/Wi-Fi, SSH, Nextcloud, Gitea, Ollama, T3 Code, Brulion ACP+MCP
    hardware-loq.nix           Lenovo LOQ 15IRX10: facter, NVIDIA PRIME + 620.85.02 + KWin iGPU render, thermal limits
    hardware-rpi4.nix          RPi 4B board, vendor kernel, LEDs off, PWM fan (`_pwm_fan.py`)
  hosts/                       host configs (option selections + host-only boot/disk/users/firewall):
    nixos.nix                  laptop: disko, Limine+Secure Boot, Snapper, stock/performance specialisations
    raspberry-pi-4.nix         RPi: ext4 root, users and SSH authorized keys
  hardware/                    `facter.json` and `M27Q.icm` (external KWin ICC path — do not move)
  _secrets/                    agenix `*.age` files, `keys.nix` and `secrets.nix`
  skills/nixos-system/         local NixOS host-facts skill
packages/                      local packages (`helium`, `ninfer`, `strata`, `thedarkmod`, `waywallen`, `waywallen-kde-plugin`) + `flake-update`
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

## Installing `nixos` from a live ISO

```sh
git clone https://github.com/janusz-bit/nixos.git && cd nixos
sudo nix --extra-experimental-features 'nix-command flakes' \
  run .#nixosConfigurations.nixos.config.system.build.destroyFormatMount   # wipes the disk
sudo nixos-install --flake .#nixos --no-root-passwd
sudo cp -a . /mnt/etc/nixos && sudo nixos-enter --root /mnt -- chown -R dinosaur: /etc/nixos
sudo nixos-enter --root /mnt -- passwd root && sudo nixos-enter --root /mnt -- passwd dinosaur
```

After first boot: generate `/root/.ssh/id_ed25519` (`ssh-keygen -t ed25519 -N ""`), register the public key in `modules/_secrets/keys.nix`, re-encrypt secrets on an existing recipient (`cd modules/_secrets && sudo agenix -r -i /root/.ssh/id_ed25519`), and for Insyde Secure Boot in Setup Mode run `sbctl enroll-keys --microsoft --firmware-builtin=db,KEK --export auth` followed by `efi-updatevar` for `db`, `KEK`, `PK`, and signed `dbxDefault`.
