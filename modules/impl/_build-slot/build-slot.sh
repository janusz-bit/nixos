# build-slot: ciężkie polecenie (build, pełne testy) czeka na jedno z kilku miejsc
# wspólnych dla wszystkich agentów i powłok użytkownika.
if [[ $# -eq 0 || $1 == -h || $1 == --help ]]; then
  cat <<'EOF'
Usage: build-slot COMMAND [ARG...]

Runs COMMAND when one of the machine-wide build slots is free and returns its
exit status. Every agent and shell of this user shares the slots.
A nested build-slot runs at once in the slot its parent holds.

BUILD_SLOTS  number of slots (default 2)
EOF
  exit 0
fi

[[ -z ${BUILD_SLOT_HELD:-} ]] || exec "$@"

slots=${BUILD_SLOTS:-2}
dir=${XDG_RUNTIME_DIR:-/run/user/$UID}/build-slot
mkdir -p -- "$dir"

waiting=
while :; do
  for ((i = 1; i <= slots; i++)); do
    exec 9>"$dir/$i"
    if flock -n 9; then
      [[ -z $waiting ]] || echo "build-slot: slot $i is free after ${SECONDS}s" >&2
      # Bez fd 9 w potomku: demon zostawiony przez build nie trzyma miejsca.
      rc=0
      BUILD_SLOT_HELD=$i "$@" 9>&- || rc=$?
      exit "$rc"
    fi
  done
  [[ -n $waiting ]] || echo "build-slot: all $slots slots are busy, waiting" >&2
  waiting=1
  sleep 2
done
