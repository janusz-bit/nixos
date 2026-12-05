# Argumenty: pary <sha256> <url>. Plik trafia do $STATE_DIRECTORY jako
# <sha256>-<nazwa> dopiero po sprawdzeniu sumy, więc sama obecność pliku
# oznacza zweryfikowaną treść, a zmiana pinu daje nową nazwę.
keep=()
while (($#)); do
  sha256=$1
  url=$2
  shift 2
  file=$STATE_DIRECTORY/$sha256-${url##*/}
  keep+=("$file")
  [[ -f $file ]] && continue

  verified() { echo "$sha256  $file.part" | sha256sum --check --status; }
  # Kompletny .part po przerwanym poprzednim przebiegu: serwer odrzuciłby
  # wznowienie od końca pliku (HTTP 416), więc najpierw suma.
  if [[ ! -f $file.part ]] || ! verified; then
    echo "pobieram $url"
    curl --fail --location --silent --show-error --continue-at - \
      --connect-timeout 30 --speed-limit 1024 --speed-time 120 \
      --output "$file.part" "$url"
    if ! verified; then
      rm -f -- "$file.part"
      echo "suma SHA-256 nie zgadza się: $url" >&2
      exit 1
    fi
  fi
  mv -- "$file.part" "$file"
  echo "gotowe: $file"
done

# Po zmianie pinu stare wagi (gigabajty) nie zostają na dysku.
for path in "$STATE_DIRECTORY"/*; do
  [[ -e $path ]] || continue
  for file in "${keep[@]}"; do
    [[ $path == "$file" || $path == "$file.part" ]] && continue 2
  done
  rm -f -- "$path"
done
