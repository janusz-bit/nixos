# Argumenty: <plik artefaktu> <nazwa modelu> <źródła konwertera>, potem pary
# <sha256> <url>: pierwsza to GGUF z wagami, pozostałe to metadane wydania,
# które konwerter czyta z katalogu modelu. Konwerter zapisuje artefakt przez
# plik tymczasowy i rename, więc sama obecność pliku oznacza ukończoną
# konwersję, a zmiana pinu daje nową nazwę (skrót pinów w nazwie, moduł).
artifact=$STATE_DIRECTORY/$1
name=$2
converter=$3
shift 3
sources=$STATE_DIRECTORY/sources

if [[ ! -f $artifact ]]; then
  mkdir -p "$sources"
  gguf=$sources/${2##*/}
  while (($#)); do
    sha256=$1
    url=$2
    shift 2
    file=$sources/${url##*/}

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

  echo "konwertuję $gguf"
  # `python -m tools.convert` szuka pakietu tools w bieżącym katalogu.
  cd "$converter"
  python -m tools.convert --model "$sources" --recipe inkling2_gguf \
    --source "gguf=$gguf" --components text --name "$name" \
    --out "$artifact" --device cpu
  echo "gotowe: $artifact"
fi

# GGUF (17,8 GB), raport konwersji, przerwane pliki tymczasowe i artefakty
# poprzednich pinów nie zostają na dysku.
shopt -s dotglob nullglob
for path in "$STATE_DIRECTORY"/*; do
  [[ $path == "$artifact" ]] || rm -rf -- "$path"
done
