# Reinstalling NixOS

Short recovery guide for both hosts in this flake. The helper script lives in
[`packages/install.sh`](../packages/install.sh) and is exposed as `packages.x86_64-linux.install`.

## Before reinstalling (backup checklist)

Keep an offline copy of these two paths from the laptop (`nixos`):

1. **`/root/.ssh/id_ed25519`** — in [`modules/_secrets/secrets.nix`](../modules/_secrets/secrets.nix) this is the **only** key that decrypts `laptopOnly` secrets (`trilium-etapi.age`, `notes.age`, `google-api-key.age`, `nextcloud-adminpass.age`, `brulion-android-keystore.age`, `brulion-fdroid-key.age`). Restoring it also avoids rekeying.
2. **`/var/lib/sbctl`** — restoring it lets Limine sign boot entries with the keys already enrolled in firmware (no BIOS Setup Mode step needed).

Put them side by side in a backup folder on USB (outside `/mnt`), e.g.:

```
/tmp/backup/
  id_ed25519
  sbctl/
```

## Laptop (`nixos`) from a NixOS Live ISO

1. Boot an official NixOS Live ISO in UEFI mode (turn Secure Boot off in BIOS unless restoring `/var/lib/sbctl`) and connect to the network.
2. Run the installer (wipes the target disk with `disko`, optionally restores backup keys, runs `nixos-install`, clones `/etc/nixos`, and sets `root` and `dinosaur` passwords):

   ```sh
   sudo nix --extra-experimental-features 'nix-command flakes' \
     run github:janusz-bit/nixos#install -- --backup /tmp/backup
   ```

   - Omit `--backup` for a clean install without restored keys.
   - Pass `--disk /dev/disk/by-id/...` when installing onto a different drive than the one declared in [`modules/hosts/nixos.nix`](../modules/hosts/nixos.nix).
   - Enter the same LUKS passphrase for both `swap` and `crypted` so initrd prompts only once.

3. Reboot into the new system and log in to Tailscale:

   ```sh
   sudo tailscale up
   ```

4. **If `/var/lib/sbctl` was not restored (Insyde Secure Boot):** Limine (`autoGenerateKeys = true`) creates fresh keys in `/var/lib/sbctl`, but Insyde firmware hides EFI state from `sbctl enroll-keys`. Switch Secure Boot to **Setup Mode** in BIOS, boot back into NixOS and run:

   ```sh
   sudo nix run /etc/nixos#install -- secure-boot
   ```

   Reboot, re-enable Secure Boot in BIOS, and verify with `journalctl -k -b | grep -i "secure boot"`.

5. **If `/root/.ssh/id_ed25519` was not restored:** generate a new root key (`sudo ssh-keygen -t ed25519 -N "" -f /root/.ssh/id_ed25519`), update `hosts.nixos` in [`modules/_secrets/keys.nix`](../modules/_secrets/keys.nix), and rekey `toAllHosts` secrets from `raspberry-pi-4` (`cd modules/_secrets && sudo agenix -r -i /root/.ssh/id_ed25519`). Note that `laptopOnly` secrets require the original key.

## Server (`raspberry-pi-4`)

1. Either flash an official NixOS `sd-image-aarch64` onto the USB SSD, or plug the SSD into the laptop (which has `aarch64-linux` binfmt) and run `nixos-install --root /mnt --flake .#raspberry-pi-4`.
2. Match the `/` ext4 partition UUID with [`modules/hosts/raspberry-pi-4.nix`](../modules/hosts/raspberry-pi-4.nix) (or update that file), then activate:

   ```sh
   sudo nixos-rebuild switch --flake github:janusz-bit/nixos#raspberry-pi-4
   ```

3. Restore `/root/.ssh/id_ed25519` (or generate a new key, update `hosts.raspberry-pi-4` in [`modules/_secrets/keys.nix`](../modules/_secrets/keys.nix), and rekey on the laptop with `cd modules/_secrets && sudo agenix -r -i /root/.ssh/id_ed25519`), then run `sudo tailscale up`.
