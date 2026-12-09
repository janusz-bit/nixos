# Instalator hosta nixos (live ISO) oraz wpis kluczy Secure Boot na Insyde.
# Użycie:
#   sudo nix --extra-experimental-features 'nix-command flakes' run github:janusz-bit/nixos#install
#   sudo nix run /etc/nixos#install -- secure-boot

die() {
  echo "install: $*" >&2
  exit 1
}

need_root() { [[ $EUID -eq 0 ]] || die "uruchom jako root (sudo)"; }

confirm() {
  local answer
  read -r -p "$1 [wpisz YES]: " answer || die "przerwano"
  [[ "$answer" == YES ]] || die "przerwano"
}

usage() {
  cat <<'EOF'
Użycie:
  install [--disk URZĄDZENIE] [--backup KATALOG]   instalacja hosta nixos z live ISO
  install secure-boot                              wpisanie kluczy Secure Boot (Insyde Setup Mode)

Opcje:
  --disk DEV      dysk docelowy (domyślnie dysk z modules/hosts/nixos.nix)
  --backup DIR    katalog z kopią id_ed25519 (agenix) i/lub sbctl/ (Secure Boot)
EOF
}

link_created=0
tmp=""
cleanup() {
  if [[ "$link_created" -eq 1 ]]; then rm -f "$DISK_LINK"; fi
  if [[ -n "$tmp" ]]; then rm -rf -- "$tmp"; fi
}
trap cleanup EXIT

cmd_install() {
  local disk="$DEFAULT_DISK" backup=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --disk)
        disk="${2:?brak urządzenia}"
        shift 2
        ;;
      --backup)
        backup="${2:?brak katalogu}"
        shift 2
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *) die "nieznana opcja: $1 (zobacz --help)" ;;
    esac
  done

  need_root
  [[ -d /sys/firmware/efi ]] || die "wymagany rozruch UEFI"
  [[ -b "$disk" ]] || die "brak dysku: $disk"
  [[ "$(lsblk -dno TYPE "$disk")" == disk ]] || die "$disk nie jest całym dyskiem"
  if [[ -n "$backup" ]]; then
    [[ -d "$backup" ]] || die "brak katalogu backupu: $backup"
    [[ "$(readlink -f "$backup")" != /mnt && "$(readlink -f "$backup")" != /mnt/* ]] ||
      die "katalog --backup nie może leżeć pod /mnt"
  fi

  local dev mp part parent label
  dev="$(readlink -f "$disk")"
  while read -r mp; do
    [[ -z "$mp" || "$mp" == /mnt || "$mp" == /mnt/* ]] || die "$disk jest zamontowany ($mp)"
  done < <(lsblk -nro MOUNTPOINT "$disk")
  while read -r part parent label; do
    [[ "$label" != disk-main-* || "$parent" == "$dev" ]] ||
      die "$part ($parent) ma już etykietę $label"
  done < <(lsblk -rnpo NAME,PKNAME,PARTLABEL)

  echo "UWAGA: wyczyszczony zostanie CAŁY dysk $disk ($dev, $(lsblk -dno SIZE,MODEL "$disk"))."
  confirm "Kontynuować instalację nixos"

  mkdir -p "$(dirname "$DISK_LINK")"
  link_created=1
  ln -sfn "$dev" "$DISK_LINK"
  echo "Podaj to samo hasło dla obu wolumenów LUKS (swap i crypted) — initrd zapyta raz."
  "$DISKO" --yes-wipe-all-disks

  if [[ -n "$backup" ]]; then
    if [[ -f "$backup/id_ed25519" ]]; then
      install -d -m 700 /mnt/root/.ssh
      install -m 600 "$backup/id_ed25519" /mnt/root/.ssh/id_ed25519
    fi
    if [[ -d "$backup/sbctl" ]]; then
      install -d -m 700 /mnt/var/lib
      cp -r "$backup/sbctl" /mnt/var/lib/sbctl
      chmod -R u=rwX,go= /mnt/var/lib/sbctl
      chown -R root:root /mnt/var/lib/sbctl
    fi
  fi

  nixos-install --root /mnt --flake "${FLAKE}#nixos" --no-root-passwd

  if [[ ! -e "/mnt${REPO_PATH}" ]]; then
    git clone "$REPO_URL" "/mnt${REPO_PATH}"
    nixos-enter --root /mnt --silent -- \
      /nix/var/nix/profiles/system/sw/bin/chown -R "${INSTALL_USER}:${INSTALL_GROUP}" "$REPO_PATH"
  fi

  local acc
  for acc in root "$INSTALL_USER"; do
    echo "Hasło dla $acc:"
    until nixos-enter --root /mnt --silent -- /nix/var/nix/profiles/system/sw/bin/passwd "$acc"; do
      echo "Spróbuj ponownie."
    done
  done

  echo "Gotowe. Po restarcie: sudo tailscale up (i 'sudo nix run $REPO_PATH#install -- secure-boot', jeśli nie przywrócono sbctl)."
}

cmd_secure_boot() {
  [[ $# -eq 0 ]] || die "secure-boot nie przyjmuje argumentów"
  need_root
  local efivars=/sys/firmware/efi/efivars
  local dbx="$efivars/dbxDefault-8be4df61-93ca-11d2-aa0d-00e098032b8c"
  local kek=/var/lib/sbctl/keys/KEK
  [[ -d "$efivars" ]] || die "wymagany rozruch UEFI"
  [[ -f /var/lib/sbctl/keys/db/db.key ]] ||
    die "brak kluczy w /var/lib/sbctl — uruchom: sbctl create-keys && /run/current-system/bin/switch-to-configuration boot"

  echo "Insyde ukrywa stan Secure Boot przed Linuksem. Przełącz BIOS w Setup Mode przed kontynuacją."
  confirm "Wpisać klucze Secure Boot (db, KEK, PK, dbx) do firmware"

  tmp="$(mktemp -d)"
  cd "$tmp"
  sbctl enroll-keys --microsoft --firmware-builtin=db,KEK --export auth
  efi-updatevar -f db.auth db
  efi-updatevar -f KEK.auth KEK
  efi-updatevar -f PK.auth PK
  if [[ -f "$dbx" ]]; then
    tail -c +5 "$dbx" > dbx.esl
    sign-efi-sig-list -a -k "$kek/KEK.key" -c "$kek/KEK.pem" dbx dbx.esl dbx.auth
    efi-updatevar -a -f dbx.auth dbx
  fi

  echo "Klucze wpisane. Zrestartuj, włącz Secure Boot w BIOS i sprawdź: journalctl -k -b | grep -i 'secure boot'"
}

case "${1:-}" in
  secure-boot)
    shift
    cmd_secure_boot "$@"
    ;;
  -h | --help) usage ;;
  *) cmd_install "$@" ;;
esac
