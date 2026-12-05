# Argumenty: <plik artefaktu> <liczba plików N>, potem N trójek <sha256> <url>
# <ścieżka w katalogu źródeł>, a na końcu argumenty konwertera bez --out,
# ze ścieżkami względem katalogu źródeł. Konwerter zapisuje artefakt przez
# plik tymczasowy i rename, więc sama obecność pliku oznacza ukończoną
# konwersję, a zmiana pinu daje nową nazwę (skrót pinów w nazwie, moduł).
artifact=$STATE_DIRECTORY/$1
count=$2
shift 2
sources=$STATE_DIRECTORY/sources

if [[ ! -f $artifact ]]; then
  for ((i = 0; i < count; i++)); do
    sha256=$1
    url=$2
    file=$sources/$3
    shift 3
    mkdir -p "$(dirname -- "$file")"

    verified() { echo "$sha256  $file" | sha256sum --check --status; }
    # Kompletny plik po przerwanym poprzednim przebiegu: serwer odrzuciłby
    # wznowienie od końca pliku (HTTP 416), więc najpierw suma.
    if [[ ! -f $file ]] || ! verified; then
      echo "pobieram $url"
      curl --fail --location --silent --show-error --continue-at - \
        --connect-timeout 30 --speed-limit 1024 --speed-time 120 \
        --output "$file" "$url"
      if ! verified; then
        rm -f -- "$file"
        echo "suma SHA-256 nie zgadza się: $url" >&2
        exit 1
      fi
    fi
  done

  echo "konwertuję do $artifact"
  cd "$sources"
  ninfer-convert "$@" --out "$artifact"
  echo "gotowe: $artifact"
fi

# Pobrane GGUF-y, raport konwersji, przerwane pliki tymczasowe i artefakty
# poprzednich pinów nie zostają na dysku.
shopt -s dotglob nullglob
for path in "$STATE_DIRECTORY"/*; do
  [[ $path == "$artifact" ]] || rm -rf -- "$path"
done
