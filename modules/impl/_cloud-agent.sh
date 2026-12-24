# Pomocnik CLI dla skilla cloud-factory: ujednolica uruchamianie, podgląd
# zdalnych sesji w chmurze i sterowanie Claude Code Cloud (`claude --cloud`,
# `claude --teleport`) oraz Antigravity Remote Agents (`agy --remote-agent`,
# `agy agentview --remote-agent`) z poziomu T3 Code i terminala.

umask 077

STATE_DIR="${CLOUD_FACTORY_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/cloud-factory}"
TMUX_SOCK="$STATE_DIR/tmux.sock"
SESSIONS_FILE="$STATE_DIR/sessions.jsonl"
CLEANUP_FILES=()
CLEANUP_TMUX_SOCKS=()
AGY_ENV_PREFIX=()
EPHEMERAL_TMUX_SOCK=""

cleanup() {
  local f s
  for s in "${CLEANUP_TMUX_SOCKS[@]}"; do
    tmux -f /dev/null -S "$s" kill-server >/dev/null 2>&1 || true
    rm -f -- "$s"
  done
  for f in "${CLEANUP_FILES[@]}"; do
    rm -f -- "$f"
  done
}
trap cleanup EXIT INT TERM

die() {
  printf 'cloud-agent: %s\n' "$*" >&2
  exit 1
}

ensure_state_dir() {
  mkdir -p "$STATE_DIR"
  chmod 0700 "$STATE_DIR"
}

utc_now() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

validate_name() {
  local name="$1"
  [[ "$name" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,47}$ ]] ||
    die "invalid session name '$name' (allowed: 1-48 chars [a-zA-Z0-9._-], starting with alnum)"
}

validate_pos_int() {
  local label="$1"
  local value="$2"
  [[ "$value" =~ ^[1-9][0-9]*$ ]] || die "$label must be a positive integer (got '$value')"
}

validate_nonneg_int() {
  local label="$1"
  local value="$2"
  [[ "$value" =~ ^[0-9]+$ ]] || die "$label must be a non-negative integer (got '$value')"
}

build_agy_env_prefix() {
  AGY_ENV_PREFIX=(
    env
    -u AGY_CLI_FORCE_FILE_TOKEN_STORAGE
    -u AGY_ACP_FORCE_FILE_STORAGE
    -u GEMINI_HOME
    -u ANTIGRAVITY_APP_DATA_DIR
    -u ANTIGRAVITY_LS_ADDRESS
    -u ANTIGRAVITY_CSRF_TOKEN
    -u ANTIGRAVITY_CONVERSATION_ID
    -u ANTIGRAVITY_ROOT_CONVERSATION_ID
    -u ANTIGRAVITY_TRAJECTORY_ID
    -u ANTIGRAVITY_AGENT
    -u ANTIGRAVITY_AGENTAPI_EXE
    -u ANTIGRAVITY_LS_VERSION
    -u ANTIGRAVITY_SOURCE_METADATA
  )
  # Na desktopie z aktywnym D-Bus (KWallet / Secret Service) zmienne SSH_*
  # przełączają agy na zapis plikowy i ukrywają token z pęku kluczy. Na headless
  # (np. RPi bez GUI/D-Bus) zostawiamy SSH_* bez zmian, bo agy używa pliku.
  if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" && ( -n "${WAYLAND_DISPLAY:-}" || -n "${DISPLAY:-}" ) ]]; then
    AGY_ENV_PREFIX+=(-u SSH_CONNECTION -u SSH_CLIENT -u SSH_TTY)
  fi
}

resolve_main_git_root() {
  local dir="$1"
  local common_dir="" abs_dir=""
  abs_dir="$(realpath "$dir" 2>/dev/null || printf '%s' "$dir")"
  if common_dir="$(git -C "$abs_dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
    if [[ "$common_dir" == */.git ]]; then
      dirname "$common_dir"
      return 0
    fi
  fi
  printf '%s\n' "$abs_dir"
}

resolve_agy_trusted_dir() {
  local explicit_dir="${1:-}"
  if [[ -n "$explicit_dir" ]]; then
    [[ -d "$explicit_dir" ]] || die "directory does not exist: $explicit_dir"
    realpath "$explicit_dir" 2>/dev/null || printf '%s\n' "$explicit_dir"
    return 0
  fi

  local cwd_abs main_root trust_file="$HOME/.gemini/trustedFolders.json"
  cwd_abs="$(pwd -P)"
  main_root="$(resolve_main_git_root "$cwd_abs")"

  if [[ -r "$trust_file" ]] && jq -e 'type == "object"' "$trust_file" >/dev/null 2>&1; then
    local candidate trusted_match=""
    for candidate in "$cwd_abs" "$main_root"; do
      trusted_match="$(jq -r --arg p "$candidate" '
        def norm: if . == "/" then "/" else rtrimstr("/") end;
        ($p | norm) as $target
        | to_entries
        | map(.key = (.key | norm))
        | map(select(
            .key as $k
            | $k == $target or ($target | startswith($k + "/"))
          ))
        | sort_by(.key | length)
        | last // null
        | if . == null then ""
          elif .value == "DO_NOT_TRUST" then ""
          elif (.key == $target and (.value == "TRUST_FOLDER" or .value == "TRUST_PARENT")) then $p
          elif (.key != $target and .value == "TRUST_PARENT") then $p
          else ""
          end
      ' "$trust_file")"
      if [[ -n "$trusted_match" && -d "$trusted_match" ]]; then
        printf '%s\n' "$trusted_match"
        return 0
      fi
    done

    local fallback_dir=""
    while IFS= read -r fallback_dir; do
      if [[ -n "$fallback_dir" && -d "$fallback_dir" ]]; then
        printf '%s\n' "$fallback_dir"
        return 0
      fi
    done < <(jq -r 'to_entries[] | select(.value == "TRUST_FOLDER" or .value == "TRUST_PARENT") | .key' "$trust_file")
  fi

  printf '%s\n' "$main_root"
}

create_ephemeral_tmux_sock() {
  ensure_state_dir
  EPHEMERAL_TMUX_SOCK="$(mktemp -u "$STATE_DIR/.v.XXXXXX.sock")"
  CLEANUP_TMUX_SOCKS+=("$EPHEMERAL_TMUX_SOCK")
}

read_prompt_arg() {
  local prompt_text="$1"
  local prompt_file="$2"
  local allow_implicit_stdin="$3"

  if [[ -n "$prompt_text" && -n "$prompt_file" ]]; then
    die "pass only one of --prompt or --prompt-file"
  fi
  if [[ "$prompt_text" == "-" || "$prompt_file" == "-" ]]; then
    cat
    return 0
  fi
  if [[ -n "$prompt_file" ]]; then
    [[ -r "$prompt_file" ]] || die "cannot read prompt file: $prompt_file"
    cat -- "$prompt_file"
    return 0
  fi
  if [[ -n "$prompt_text" ]]; then
    printf '%s' "$prompt_text"
    return 0
  fi
  if [[ "$allow_implicit_stdin" == "1" && ! -t 0 ]]; then
    cat
    return 0
  fi
  return 0
}

append_session_event() {
  local json_line="$1"
  ensure_state_dir
  printf '%s\n' "$json_line" >>"$SESSIONS_FILE"
}

tmux_cmd() {
  tmux -f /dev/null -S "$TMUX_SOCK" "$@"
}

tmux_paste_prompt() {
  local name="$1"
  local prompt="$2"
  local tmp_file buf_name

  ensure_state_dir
  tmp_file="$(mktemp "$STATE_DIR/.prompt.XXXXXX")"
  CLEANUP_FILES+=("$tmp_file")
  printf '%s' "$prompt" >"$tmp_file"

  buf_name="cf-${name}-$$"
  tmux_cmd load-buffer -b "$buf_name" "$tmp_file"
  rm -f -- "$tmp_file"
  tmux_cmd paste-buffer -d -p -b "$buf_name" -t "=${name}:"
  sleep 0.3
  tmux_cmd send-keys -t "=${name}:" Enter
}

agy_list_json() {
  local raw
  if [[ ! -S "$TMUX_SOCK" ]]; then
    printf '[]\n'
    return 0
  fi
  if ! raw="$(tmux_cmd list-sessions -F '#{session_name}	#{session_created}	#{session_activity}	#{pane_pid}' 2>/dev/null)"; then
    printf '[]\n'
    return 0
  fi
  jq -R -s '
    split("\n")
    | map(select(length > 0) | split("\t"))
    | map({
        name: .[0],
        created_epoch: (.[1] | tonumber? // null),
        activity_epoch: (.[2] | tonumber? // null),
        pane_pid: (.[3] | tonumber? // null)
      })
  ' <<<"$raw"
}

parse_agy_left_panel_json() {
  local raw_pane="$1"
  local work_dir="$2"
  local search="$3"
  local needs_you="$4"

  jq -R -s \
    --arg work_dir "$work_dir" \
    --arg search "$search" \
    --argjson needs_you "$needs_you" \
    '
    (split("\n") | map((split("│")[0] // "") | sub("[[:space:]]+$"; ""))) as $lines
    | reduce $lines[] as $line (
        {
          current_group: null,
          cursor_found: false,
          selectable_after_cursor: 0,
          groups: [],
          sessions: [],
          older_hidden: 0
        };
        if ($line | test("^[[:space:]]*›")) then
          .cursor_found = true
        else . end
        | if ($line | test("^[[:space:]]*[› ]*▾[[:space:]]+(Working|Unread|Recent|Older)[[:space:]]+[0-9]+$")) then
            ($line | capture("▾[[:space:]]+(?<name>Working|Unread|Recent|Older)[[:space:]]+(?<count>[0-9]+)$")) as $g
            | .current_group = $g.name
            | .groups += [{name: $g.name, count: ($g.count | tonumber)}]
            | if (.cursor_found and (($line | test("^[[:space:]]*›")) | not)) then
                .selectable_after_cursor += 1
              else . end
          elif ($line | test("^[[:space:]]*([0-9]+)[[:space:]]+older[[:space:]]+·")) then
            ($line | capture("(?<n>[0-9]+)[[:space:]]+older[[:space:]]+·")) as $o
            | .older_hidden = ($o.n | tonumber)
          elif (.current_group != null)
            and ($line | test("^[[:space:]]*$") | not)
            and ($line | test("^[[:space:]]*[?◆]") | not)
            and ($line | test("^[[:space:]]*Search:") | not)
            and ($line | test("^[[:space:]]*No (matching )?conversations") | not)
            and ($line | test("[[:space:]]+(now|[0-9]+[smhdwy]|yesterday|[0-9]+mo)$")) then
            ($line | capture("^[[:space:]]*[›]?[[:space:]]*(?<marker>[○●]?)[[:space:]]*(?<title>.+?)[[:space:]]+(?<updated>now|[0-9]+[smhdwy]|yesterday|[0-9]+mo)$")) as $item
            | (if (.cursor_found and (($line | test("^[[:space:]]*›")) | not)) then
                .selectable_after_cursor + 1
              else
                .selectable_after_cursor
              end) as $downs
            | .selectable_after_cursor = $downs
            | .sessions += [{
                index: ((.sessions | length) + 1),
                group: .current_group,
                marker: (if $item.marker == "" then null else $item.marker end),
                title: $item.title,
                updated: $item.updated,
                down_steps: $downs
              }]
          else . end
      )
    | {
        ok: true,
        backend: "agy",
        work_dir: $work_dir,
        search: (if $search == "" then null else $search end),
        needs_you: $needs_you,
        groups: .groups,
        sessions: .sessions,
        older_hidden: .older_hidden
      }
  ' <<<"$raw_pane"
}

extract_pane_column() {
  local raw_pane="$1"
  local side="$2"

  jq -R -s -r --arg side "$side" '
    split("\n")
    | map(
        (if $side == "left" then
          (split("│")[0] // "")
        elif $side == "right" then
          if contains("│") then
            (split("│")[1:] | join("│"))
          else
            ""
          end
        else
          .
        end)
        | sub("[[:space:]]+$"; "")
      )
    | (reduce .[] as $l ({started: false, lines: []};
        if .started or ($l | length > 0) then
          {started: true, lines: (.lines + [$l])}
        else
          .
        end
      ) | .lines)
    | reverse
    | (reduce .[] as $l ({started: false, lines: []};
        if .started or ($l | length > 0) then
          {started: true, lines: (.lines + [$l])}
        else
          .
        end
      ) | .lines)
    | reverse
    | reduce .[] as $l ([];
        if ($l | length == 0) and (length > 0) and (.[-1] | length == 0) then
          .
        else
          . + [$l]
        end
      )
    | join("\n")
  ' <<<"$raw_pane"
}

usage() {
  cat <<'EOF'
Usage:
  cloud-agent doctor [--json]
  cloud-agent list

  cloud-agent claude start [--repo DIR] [--title LABEL] [--prompt TEXT | --prompt-file FILE]
  cloud-agent claude send <session-id-or-url> [--prompt TEXT | --prompt-file FILE]
  cloud-agent claude remote [--repo DIR] [--wait SEC] [--json]

  cloud-agent agy start <name> [--dir DIR] [--project NAME] [--conversation ID] [--model MODEL] [--effort LEVEL] [--wait SEC] [--prompt TEXT | --prompt-file FILE]
  cloud-agent agy send <name> [--prompt TEXT | --prompt-file FILE]
  cloud-agent agy capture <name> [--lines N]
  cloud-agent agy list
  cloud-agent agy stop <name>
  cloud-agent agy attach <name>
  cloud-agent agy usage
  cloud-agent agy remote [--dir DIR] [--search QUERY] [--needs-you] [--wait SEC] [--json]
  cloud-agent agy peek [--dir DIR] [--search QUERY] [--index N] [--needs-you] [--wait SEC] [--full]
EOF
}

cmd_doctor() {
  local as_json=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json) as_json=1; shift ;;
      -h | --help) usage; return 0 ;;
      *) die "doctor: unknown option '$1'" ;;
    esac
  done

  build_agy_env_prefix

  local claude_bin="" claude_ver="" claude_auth_ok=false
  local agy_bin="" agy_ver="" agy_auth_ok=false
  local gh_bin="" gh_ver="" gh_auth_ok=false
  local tmux_bin="" tmux_ver=""
  local agy_sessions_json="[]"

  if claude_bin="$(command -v claude 2>/dev/null)"; then
    claude_ver="$(claude --version 2>/dev/null | head -n1 || true)"
    if claude auth status </dev/null >/dev/null 2>&1; then
      claude_auth_ok=true
    fi
  fi

  if agy_bin="$(command -v agy 2>/dev/null)"; then
    agy_ver="$(agy --version 2>/dev/null | head -n1 || true)"
    if timeout 10 "${AGY_ENV_PREFIX[@]}" agy usage </dev/null >/dev/null 2>&1; then
      agy_auth_ok=true
    fi
  fi

  if gh_bin="$(command -v gh 2>/dev/null)"; then
    gh_ver="$(gh --version 2>/dev/null | head -n1 || true)"
    if gh auth status </dev/null >/dev/null 2>&1; then
      gh_auth_ok=true
    fi
  fi

  if tmux_bin="$(command -v tmux 2>/dev/null)"; then
    tmux_ver="$(tmux -V 2>/dev/null | head -n1 || true)"
  fi

  agy_sessions_json="$(agy_list_json)"

  local report
  report="$(jq -n \
    --arg state_dir "$STATE_DIR" \
    --arg tmux_socket "$TMUX_SOCK" \
    --arg claude_bin "$claude_bin" \
    --arg claude_ver "$claude_ver" \
    --argjson claude_auth_ok "$claude_auth_ok" \
    --arg agy_bin "$agy_bin" \
    --arg agy_ver "$agy_ver" \
    --argjson agy_auth_ok "$agy_auth_ok" \
    --arg gh_bin "$gh_bin" \
    --arg gh_ver "$gh_ver" \
    --argjson gh_auth_ok "$gh_auth_ok" \
    --arg tmux_bin "$tmux_bin" \
    --arg tmux_ver "$tmux_ver" \
    --argjson active_agy_sessions "$agy_sessions_json" \
    '{
      state_dir: $state_dir,
      tmux_socket: $tmux_socket,
      claude: {
        available: ($claude_bin != ""),
        version: $claude_ver,
        authenticated: $claude_auth_ok
      },
      agy: {
        available: ($agy_bin != ""),
        version: $agy_ver,
        authenticated: $agy_auth_ok
      },
      gh: {
        available: ($gh_bin != ""),
        version: $gh_ver,
        authenticated: $gh_auth_ok
      },
      tmux: {
        available: ($tmux_bin != ""),
        version: $tmux_ver
      },
      active_agy_sessions: $active_agy_sessions
    }'
  )"

  if [[ "$as_json" -eq 1 ]]; then
    printf '%s\n' "$report"
    return 0
  fi

  jq -r '
    "state_dir:   \(.state_dir)",
    "tmux_socket: \(.tmux_socket)",
    "claude:      \(if .claude.available then .claude.version else "missing" end) (auth: \(if .claude.authenticated then "ok" else "not signed in" end))",
    "agy:         \(if .agy.available then .agy.version else "missing" end) (auth: \(if .agy.authenticated then "ok" else "not signed in" end))",
    "gh:          \(if .gh.available then .gh.version else "missing" end) (auth: \(if .gh.authenticated then "ok" else "not signed in" end))",
    "tmux:        \(if .tmux.available then .tmux.version else "missing" end)",
    "agy_sessions: \(.active_agy_sessions | length)"
  ' <<<"$report"
}

cmd_list() {
  local agy_json recent_json
  agy_json="$(agy_list_json)"
  if [[ -r "$SESSIONS_FILE" ]]; then
    recent_json="$(tail -n 30 -- "$SESSIONS_FILE" | jq -s '.' 2>/dev/null || printf '[]\n')"
  else
    recent_json="[]"
  fi

  jq -n \
    --arg state_dir "$STATE_DIR" \
    --arg tmux_socket "$TMUX_SOCK" \
    --argjson active_agy_sessions "$agy_json" \
    --argjson recent_events "$recent_json" \
    '{
      state_dir: $state_dir,
      tmux_socket: $tmux_socket,
      active_agy_sessions: $active_agy_sessions,
      recent_events: $recent_events
    }'
}

cmd_claude_start() {
  local repo="$PWD" title="" prompt_text="" prompt_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo)
        [[ $# -ge 2 ]] || die "--repo requires a directory"
        repo="$2"; shift 2
        ;;
      --title)
        [[ $# -ge 2 ]] || die "--title requires a value"
        title="$2"; shift 2
        ;;
      --prompt)
        [[ $# -ge 2 ]] || die "--prompt requires text"
        prompt_text="$2"; shift 2
        ;;
      --prompt-file)
        [[ $# -ge 2 ]] || die "--prompt-file requires a path"
        prompt_file="$2"; shift 2
        ;;
      -h | --help) usage; return 0 ;;
      *) die "claude start: unknown argument '$1'" ;;
    esac
  done

  [[ -d "$repo" ]] || die "repo directory does not exist: $repo"
  local prompt
  prompt="$(read_prompt_arg "$prompt_text" "$prompt_file" 1)"
  [[ -n "$prompt" ]] || die "claude start requires a non-empty prompt (--prompt, --prompt-file, or stdin)"

  local branch="" remote=""
  branch="$(git -C "$repo" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  remote="$(git -C "$repo" remote get-url origin 2>/dev/null || true)"

  local raw="" rc=0
  raw="$(
    cd "$repo"
    claude --cloud "$prompt" </dev/null 2>&1
  )" || rc=$?

  if [[ "$rc" -ne 0 ]]; then
    printf '%s\n' "$raw" >&2
    exit "$rc"
  fi

  local session_id="" url=""
  if jq -e . >/dev/null 2>&1 <<<"$raw"; then
    session_id="$(jq -r '.session_id // empty' <<<"$raw")"
    url="$(jq -r '.url // empty' <<<"$raw")"
  fi
  if [[ -z "$session_id" ]]; then
    session_id="$(grep -Eo '(session|cse)_[A-Za-z0-9_-]+' <<<"$raw" | head -n1 || true)"
  fi
  if [[ -z "$url" ]]; then
    url="$(grep -Eo 'https://claude\.ai/code/[^[:space:]"'"'"')>]+' <<<"$raw" | head -n1 || true)"
  fi

  local now record
  now="$(utc_now)"
  record="$(jq -cn \
    --arg backend "claude" \
    --arg action "start" \
    --arg session_id "$session_id" \
    --arg url "$url" \
    --arg repo "$repo" \
    --arg branch "$branch" \
    --arg remote "$remote" \
    --arg title "$title" \
    --arg created_at "$now" \
    '{
      ok: true,
      backend: $backend,
      action: $action,
      session_id: (if $session_id == "" then null else $session_id end),
      url: (if $url == "" then null else $url end),
      repo: $repo,
      branch: (if $branch == "" then null else $branch end),
      remote: (if $remote == "" then null else $remote end),
      title: (if $title == "" then null else $title end),
      created_at: $created_at
    }'
  )"
  append_session_event "$record"

  jq --arg raw_output "$raw" '. + {raw_output: $raw_output}' <<<"$record"
}

cmd_claude_send() {
  [[ $# -ge 1 ]] || die "claude send requires <session-id-or-url>"
  local target="$1"
  shift

  local prompt_text="" prompt_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --prompt)
        [[ $# -ge 2 ]] || die "--prompt requires text"
        prompt_text="$2"; shift 2
        ;;
      --prompt-file)
        [[ $# -ge 2 ]] || die "--prompt-file requires a path"
        prompt_file="$2"; shift 2
        ;;
      -h | --help) usage; return 0 ;;
      *) die "claude send: unknown argument '$1'" ;;
    esac
  done

  local prompt
  prompt="$(read_prompt_arg "$prompt_text" "$prompt_file" 1)"
  [[ -n "$prompt" ]] || die "claude send requires a non-empty prompt (--prompt, --prompt-file, or stdin)"

  local raw="" rc=0
  raw="$(printf '%s' "$prompt" | claude -p --cloud "$target" --output-format json 2>&1)" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    printf '%s\n' "$raw" >&2
    exit "$rc"
  fi

  local now session_id="$target" url=""
  now="$(utc_now)"
  if jq -e . >/dev/null 2>&1 <<<"$raw"; then
    session_id="$(jq -r --arg fallback "$target" '.session_id // $fallback' <<<"$raw")"
    url="$(jq -r '.url // empty' <<<"$raw")"
    append_session_event "$(jq -cn \
      --arg backend "claude" \
      --arg action "send" \
      --arg session_id "$session_id" \
      --arg url "$url" \
      --arg sent_at "$now" \
      '{
        ok: true,
        backend: $backend,
        action: $action,
        session_id: $session_id,
        url: (if $url == "" then null else $url end),
        sent_at: $sent_at
      }'
    )"
    jq '.' <<<"$raw"
    return 0
  fi

  local fallback_record
  fallback_record="$(jq -cn \
    --arg backend "claude" \
    --arg action "send" \
    --arg session_id "$target" \
    --arg sent_at "$now" \
    --arg raw_output "$raw" \
    '{
      ok: true,
      backend: $backend,
      action: $action,
      session_id: $session_id,
      sent_at: $sent_at,
      raw_output: $raw_output
    }'
  )"
  append_session_event "$(jq -c 'del(.raw_output)' <<<"$fallback_record")"
  jq '.' <<<"$fallback_record"
}

cmd_claude_remote() {
  local repo="" wait_sec="12" as_json=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo)
        [[ $# -ge 2 ]] || die "--repo requires a directory"
        repo="$2"; shift 2
        ;;
      --wait)
        [[ $# -ge 2 ]] || die "--wait requires seconds"
        wait_sec="$2"; shift 2
        ;;
      --json) as_json=1; shift ;;
      -h | --help) usage; return 0 ;;
      *) die "claude remote: unknown argument '$1'" ;;
    esac
  done

  validate_pos_int "--wait" "$wait_sec"
  if [[ -n "$repo" ]]; then
    [[ -d "$repo" ]] || die "repo directory does not exist: $repo"
    repo="$(realpath "$repo" 2>/dev/null || printf '%s' "$repo")"
  else
    repo="$(resolve_main_git_root "$PWD")"
  fi

  create_ephemeral_tmux_sock
  local tmp_sock="$EPHEMERAL_TMUX_SOCK"

  tmux -f /dev/null -S "$tmp_sock" start-server \; \
    set-option -g remain-on-exit on \; \
    new-session -d -s view -c "$repo" -x 160 -y 60 -- env TERM=xterm-256color claude --teleport

  local waited=0 max_steps=$((wait_sec * 2)) pane_text="" dead="0"
  while [[ "$waited" -lt "$max_steps" ]]; do
    sleep 0.5
    waited=$((waited + 1))
    pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -100 -t =view: 2>/dev/null || true)"
    dead="$(tmux -f /dev/null -S "$tmp_sock" display-message -p -t =view: '#{pane_dead}' 2>/dev/null || printf '1')"

    if grep -qE "Trust this folder\?|Yes, I trust this folder" <<<"$pane_text"; then
      die "Claude CLI has not trusted '$repo' yet; launch 'claude' once interactively in '$repo' to trust it"
    fi
    if grep -qiE "not logged in|please run .*login|select login method|invalid api key" <<<"$pane_text"; then
      die "Claude CLI is not authenticated; run 'claude auth login'"
    fi
    if grep -q "Teleport" <<<"$pane_text" && grep -qiE "enter to resume|esc to cancel|no (remote |teleport )?sessions" <<<"$pane_text"; then
      sleep 0.3
      pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -100 -t =view: 2>/dev/null || true)"
      break
    fi
    if [[ "$dead" == "1" ]]; then
      break
    fi
  done

  if [[ "$as_json" -eq 1 ]]; then
    jq -R -s --arg repo_dir "$repo" '
      (split("\n") | map(sub("[[:space:]]+$"; ""))) as $lines
      | ([range(0; $lines | length) | select($lines[.] | test("^[[:space:]]*Teleport[[:space:]]*$"))][0] // null) as $hdr_idx
      | (if $hdr_idx != null then
          ($lines[($hdr_idx + 1):] | map(select(test("^[[:space:]]*$") | not)) | .[0] // null)
        else null end
        | if . != null then sub("^[[:space:]]+"; "") else null end) as $repository
      | [
          $lines[]
          | select(test("^[[:space:]]*[❯]?[[:space:]]*[0-9]+\\.[[:space:]]+"))
          | capture("^[[:space:]]*[❯]?[[:space:]]*(?<index>[0-9]+)\\.[[:space:]]+(?<updated>.+?)[[:space:]]{2,}(?<title>.+?)[[:space:]]*$")
          | {
              index: (.index | tonumber),
              updated: .updated,
              title: .title
            }
        ] as $sessions
      | {
          ok: true,
          backend: "claude",
          repo_dir: $repo_dir,
          repository: $repository,
          sessions: $sessions
        }
    ' <<<"$pane_text"
    return 0
  fi

  extract_pane_column "$pane_text" "full"
}

cmd_agy_usage() {
  build_agy_env_prefix
  "${AGY_ENV_PREFIX[@]}" agy usage
}

cmd_agy_remote() {
  local dir="" search="" wait_sec="12" needs_you=false as_json=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dir)
        [[ $# -ge 2 ]] || die "--dir requires a directory"
        dir="$2"; shift 2
        ;;
      --search)
        [[ $# -ge 2 ]] || die "--search requires a query"
        search="$2"; shift 2
        ;;
      --needs-you) needs_you=true; shift ;;
      --wait)
        [[ $# -ge 2 ]] || die "--wait requires seconds"
        wait_sec="$2"; shift 2
        ;;
      --json) as_json=1; shift ;;
      -h | --help) usage; return 0 ;;
      *) die "agy remote: unknown argument '$1'" ;;
    esac
  done

  validate_pos_int "--wait" "$wait_sec"
  build_agy_env_prefix

  local work_dir
  work_dir="$(resolve_agy_trusted_dir "$dir")"

  local cmd=("${AGY_ENV_PREFIX[@]}" TERM=xterm-256color agy agentview --remote-agent)
  [[ "$needs_you" == "true" ]] && cmd+=(--needs-you)
  [[ -n "$search" ]] && cmd+=("$search")

  create_ephemeral_tmux_sock
  local tmp_sock="$EPHEMERAL_TMUX_SOCK"

  tmux -f /dev/null -S "$tmp_sock" start-server \; \
    set-option -g remain-on-exit on \; \
    new-session -d -s view -c "$work_dir" -x 180 -y 60 -- "${cmd[@]}"

  local waited=0 max_steps=$((wait_sec * 2)) pane_text="" dead="0"
  while [[ "$waited" -lt "$max_steps" ]]; do
    sleep 0.5
    waited=$((waited + 1))
    pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -100 -t =view: 2>/dev/null || true)"
    dead="$(tmux -f /dev/null -S "$tmp_sock" display-message -p -t =view: '#{pane_dead}' 2>/dev/null || printf '1')"

    if grep -qiE "not signed in|select login method" <<<"$pane_text"; then
      die "agy is not signed in; run 'agy login' or 'agy --remote-agent' interactively"
    fi
    if grep -qE "Do you trust the contents of this project\?|Yes, I trust this folder" <<<"$pane_text"; then
      die "directory '$work_dir' is not trusted by agy; pass --dir <trusted-dir> or trust it once interactively"
    fi
    if grep -qE "▾ (Working|Unread|Recent|Older)[[:space:]]+[0-9]+" <<<"$pane_text" ||
      grep -qiE "no (matching )?conversations|all caught up" <<<"$pane_text"; then
      sleep 0.4
      pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -100 -t =view: 2>/dev/null || true)"
      break
    fi
    if [[ "$dead" == "1" ]]; then
      break
    fi
  done

  if [[ "$as_json" -eq 1 ]]; then
    parse_agy_left_panel_json "$pane_text" "$work_dir" "$search" "$needs_you" |
      jq 'del(.sessions[].down_steps)'
    return 0
  fi

  extract_pane_column "$pane_text" "left"
}

cmd_agy_peek() {
  local dir="" search="" index="1" wait_sec="15" needs_you=false full_pane=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dir)
        [[ $# -ge 2 ]] || die "--dir requires a directory"
        dir="$2"; shift 2
        ;;
      --search)
        [[ $# -ge 2 ]] || die "--search requires a query"
        search="$2"; shift 2
        ;;
      --index)
        [[ $# -ge 2 ]] || die "--index requires a positive integer"
        index="$2"; shift 2
        ;;
      --needs-you) needs_you=true; shift ;;
      --wait)
        [[ $# -ge 2 ]] || die "--wait requires seconds"
        wait_sec="$2"; shift 2
        ;;
      --full) full_pane=1; shift ;;
      -h | --help) usage; return 0 ;;
      *) die "agy peek: unknown argument '$1'" ;;
    esac
  done

  validate_pos_int "--index" "$index"
  validate_pos_int "--wait" "$wait_sec"
  build_agy_env_prefix

  local work_dir
  work_dir="$(resolve_agy_trusted_dir "$dir")"

  local cmd=("${AGY_ENV_PREFIX[@]}" TERM=xterm-256color agy agentview --remote-agent)
  [[ "$needs_you" == "true" ]] && cmd+=(--needs-you)
  [[ -n "$search" ]] && cmd+=("$search")

  create_ephemeral_tmux_sock
  local tmp_sock="$EPHEMERAL_TMUX_SOCK"

  tmux -f /dev/null -S "$tmp_sock" start-server \; \
    set-option -g remain-on-exit on \; \
    new-session -d -s view -c "$work_dir" -x 180 -y 60 -- "${cmd[@]}"

  local list_wait=12
  if [[ "$wait_sec" -gt "$list_wait" ]]; then
    list_wait="$wait_sec"
  fi
  local waited=0 max_steps=$((list_wait * 2)) pane_text="" dead="0" list_ready=0
  while [[ "$waited" -lt "$max_steps" ]]; do
    sleep 0.5
    waited=$((waited + 1))
    pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -100 -t =view: 2>/dev/null || true)"
    dead="$(tmux -f /dev/null -S "$tmp_sock" display-message -p -t =view: '#{pane_dead}' 2>/dev/null || printf '1')"

    if grep -qiE "not signed in|select login method" <<<"$pane_text"; then
      die "agy is not signed in; run 'agy login' or 'agy --remote-agent' interactively"
    fi
    if grep -qE "Do you trust the contents of this project\?|Yes, I trust this folder" <<<"$pane_text"; then
      die "directory '$work_dir' is not trusted by agy; pass --dir <trusted-dir> or trust it once interactively"
    fi
    if grep -qE "▾ (Working|Unread|Recent|Older)[[:space:]]+[0-9]+" <<<"$pane_text"; then
      sleep 0.4
      pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -100 -t =view: 2>/dev/null || true)"
      list_ready=1
      break
    fi
    if grep -qiE "no (matching )?conversations|all caught up" <<<"$pane_text" || [[ "$dead" == "1" ]]; then
      break
    fi
  done

  [[ "$list_ready" -eq 1 ]] || die "no remote agy conversations found (search: '${search:-<none>}')"

  local parsed_json session_count down_steps
  parsed_json="$(parse_agy_left_panel_json "$pane_text" "$work_dir" "$search" "$needs_you")"
  session_count="$(jq -r '.sessions | length' <<<"$parsed_json")"
  if [[ "$index" -gt "$session_count" ]]; then
    die "requested --index $index, but only $session_count conversation(s) are visible (narrow with --search)"
  fi
  down_steps="$(jq -r --argjson idx "$index" '.sessions[$idx - 1].down_steps' <<<"$parsed_json")"

  local step=0
  while [[ "$step" -lt "$down_steps" ]]; do
    tmux -f /dev/null -S "$tmp_sock" send-keys -t =view: Down
    sleep 0.1
    step=$((step + 1))
  done
  sleep 0.2
  tmux -f /dev/null -S "$tmp_sock" send-keys -t =view: Enter

  local load_waited=0 load_steps=$((wait_sec * 2))
  while [[ "$load_waited" -lt "$load_steps" ]]; do
    sleep 0.5
    load_waited=$((load_waited + 1))
    pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -200 -t =view: 2>/dev/null || true)"
    if [[ "$load_waited" -ge 3 ]] &&
      ! grep -q "Loading conversation" <<<"$pane_text" &&
      ! grep -q "◆ New conversation" <<<"$pane_text"; then
      sleep 0.3
      pane_text="$(tmux -f /dev/null -S "$tmp_sock" capture-pane -p -J -S -200 -t =view: 2>/dev/null || true)"
      break
    fi
  done

  if grep -q "Loading conversation" <<<"$pane_text"; then
    printf 'cloud-agent: note: conversation was still streaming history after %ss (re-run with --wait <sec> for more)\n' "$wait_sec" >&2
  fi

  if [[ "$full_pane" -eq 1 ]]; then
    extract_pane_column "$pane_text" "full"
  else
    extract_pane_column "$pane_text" "right"
  fi
}

cmd_agy_start() {
  [[ $# -ge 1 ]] || die "agy start requires <name>"
  local name="$1"
  shift
  validate_name "$name"

  local dir="" project="" conversation="" model="" effort="" wait_sec="8"
  local prompt_text="" prompt_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dir)
        [[ $# -ge 2 ]] || die "--dir requires a directory"
        dir="$2"; shift 2
        ;;
      --project)
        [[ $# -ge 2 ]] || die "--project requires a name"
        project="$2"; shift 2
        ;;
      --conversation)
        [[ $# -ge 2 ]] || die "--conversation requires an ID"
        conversation="$2"; shift 2
        ;;
      --model)
        [[ $# -ge 2 ]] || die "--model requires a value"
        model="$2"; shift 2
        ;;
      --effort)
        [[ $# -ge 2 ]] || die "--effort requires a value"
        effort="$2"; shift 2
        ;;
      --wait)
        [[ $# -ge 2 ]] || die "--wait requires seconds"
        wait_sec="$2"; shift 2
        ;;
      --prompt)
        [[ $# -ge 2 ]] || die "--prompt requires text"
        prompt_text="$2"; shift 2
        ;;
      --prompt-file)
        [[ $# -ge 2 ]] || die "--prompt-file requires a path"
        prompt_file="$2"; shift 2
        ;;
      -h | --help) usage; return 0 ;;
      *) die "agy start: unknown argument '$1'" ;;
    esac
  done

  validate_nonneg_int "--wait" "$wait_sec"
  ensure_state_dir
  build_agy_env_prefix

  if tmux_cmd has-session -t "=$name" 2>/dev/null; then
    die "agy tmux session '$name' already exists (use 'cloud-agent agy send $name' or 'stop $name')"
  fi

  local work_dir
  work_dir="$(resolve_agy_trusted_dir "$dir")"

  local prompt=""
  if [[ -n "$prompt_text" || -n "$prompt_file" ]]; then
    prompt="$(read_prompt_arg "$prompt_text" "$prompt_file" 0)"
    [[ -n "$prompt" ]] || die "prompt is empty"
  fi

  local cmd=("${AGY_ENV_PREFIX[@]}" TERM=xterm-256color agy --remote-agent)
  [[ -n "$project" ]] && cmd+=("--project=$project")
  [[ -n "$conversation" ]] && cmd+=("--conversation=$conversation")
  [[ -n "$model" ]] && cmd+=("--model=$model")
  [[ -n "$effort" ]] && cmd+=("--effort=$effort")

  tmux_cmd new-session -d -s "$name" -c "$work_dir" -x 160 -y 48 -- "${cmd[@]}"
  sleep 0.5
  tmux_cmd has-session -t "=$name" 2>/dev/null ||
    die "agy session '$name' exited immediately; verify 'agy --remote-agent' works interactively"

  local prompt_sent=false blocked_reason=""
  if [[ -n "$prompt" ]]; then
    local waited=0 max_steps=$((wait_sec * 2)) pane_text=""
    while [[ "$waited" -lt "$max_steps" ]]; do
      tmux_cmd has-session -t "=$name" 2>/dev/null ||
        die "agy session '$name' exited before accepting the prompt"
      pane_text="$(tmux_cmd capture-pane -p -t "=${name}:" 2>/dev/null || true)"
      if grep -qiE "not signed in|select login method" <<<"$pane_text"; then
        blocked_reason="not_signed_in"
        break
      fi
      if grep -qE "Do you trust the contents of this project\?|Yes, I trust this folder" <<<"$pane_text"; then
        blocked_reason="folder_not_trusted"
        break
      fi
      if [[ -n "${pane_text//[[:space:]]/}" && "$waited" -ge 2 ]]; then
        break
      fi
      sleep 0.5
      waited=$((waited + 1))
    done
    if [[ -n "$blocked_reason" ]]; then
      printf 'cloud-agent: warning: agy session "%s" is blocked on %s; prompt was not pasted (inspect with "cloud-agent agy capture %s")\n' \
        "$name" "$blocked_reason" "$name" >&2
    else
      sleep 0.5
      tmux_paste_prompt "$name" "$prompt"
      prompt_sent=true
    fi
  fi

  local now record
  now="$(utc_now)"
  record="$(jq -cn \
    --arg backend "agy" \
    --arg action "start" \
    --arg name "$name" \
    --arg work_dir "$work_dir" \
    --arg project "$project" \
    --arg conversation "$conversation" \
    --arg model "$model" \
    --arg effort "$effort" \
    --arg socket "$TMUX_SOCK" \
    --arg blocked_reason "$blocked_reason" \
    --arg created_at "$now" \
    --argjson prompt_sent "$prompt_sent" \
    '{
      ok: true,
      backend: $backend,
      action: $action,
      name: $name,
      work_dir: $work_dir,
      project: (if $project == "" then null else $project end),
      conversation: (if $conversation == "" then null else $conversation end),
      model: (if $model == "" then null else $model end),
      effort: (if $effort == "" then null else $effort end),
      socket: $socket,
      prompt_sent: $prompt_sent,
      blocked_reason: (if $blocked_reason == "" then null else $blocked_reason end),
      created_at: $created_at
    }'
  )"
  append_session_event "$record"
  jq '.' <<<"$record"
}

cmd_agy_send() {
  [[ $# -ge 1 ]] || die "agy send requires <name>"
  local name="$1"
  shift
  validate_name "$name"

  local prompt_text="" prompt_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --prompt)
        [[ $# -ge 2 ]] || die "--prompt requires text"
        prompt_text="$2"; shift 2
        ;;
      --prompt-file)
        [[ $# -ge 2 ]] || die "--prompt-file requires a path"
        prompt_file="$2"; shift 2
        ;;
      -h | --help) usage; return 0 ;;
      *) die "agy send: unknown argument '$1'" ;;
    esac
  done

  tmux_cmd has-session -t "=$name" 2>/dev/null ||
    die "agy tmux session '$name' is not running"

  local prompt
  prompt="$(read_prompt_arg "$prompt_text" "$prompt_file" 1)"
  [[ -n "$prompt" ]] || die "agy send requires a non-empty prompt (--prompt, --prompt-file, or stdin)"

  tmux_paste_prompt "$name" "$prompt"

  local now record
  now="$(utc_now)"
  record="$(jq -cn \
    --arg backend "agy" \
    --arg action "send" \
    --arg name "$name" \
    --arg sent_at "$now" \
    '{
      ok: true,
      backend: $backend,
      action: $action,
      name: $name,
      sent_at: $sent_at
    }'
  )"
  append_session_event "$record"
  jq '.' <<<"$record"
}

cmd_agy_capture() {
  [[ $# -ge 1 ]] || die "agy capture requires <name>"
  local name="$1"
  shift
  validate_name "$name"

  local lines="120"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --lines)
        [[ $# -ge 2 ]] || die "--lines requires a number"
        lines="$2"; shift 2
        ;;
      -h | --help) usage; return 0 ;;
      *) die "agy capture: unknown argument '$1'" ;;
    esac
  done

  validate_pos_int "--lines" "$lines"
  tmux_cmd has-session -t "=$name" 2>/dev/null ||
    die "agy tmux session '$name' is not running"

  tmux_cmd capture-pane -p -J -S "-$lines" -t "=${name}:"
}

cmd_agy_stop() {
  [[ $# -ge 1 ]] || die "agy stop requires <name>"
  local name="$1"
  validate_name "$name"

  tmux_cmd has-session -t "=$name" 2>/dev/null ||
    die "agy tmux session '$name' is not running"

  tmux_cmd kill-session -t "=$name"

  local now record
  now="$(utc_now)"
  record="$(jq -cn \
    --arg backend "agy" \
    --arg action "stop" \
    --arg name "$name" \
    --arg stopped_at "$now" \
    '{
      ok: true,
      backend: $backend,
      action: $action,
      name: $name,
      stopped_at: $stopped_at
    }'
  )"
  append_session_event "$record"
  jq '.' <<<"$record"
}

cmd_agy_attach() {
  [[ $# -ge 1 ]] || die "agy attach requires <name>"
  local name="$1"
  validate_name "$name"

  tmux_cmd has-session -t "=$name" 2>/dev/null ||
    die "agy tmux session '$name' is not running"

  exec tmux -f /dev/null -S "$TMUX_SOCK" attach-session -t "=$name"
}

main() {
  if [[ $# -lt 1 ]]; then
    usage >&2
    exit 2
  fi

  case "$1" in
    doctor) shift; cmd_doctor "$@" ;;
    list) shift; cmd_list "$@" ;;
    claude)
      shift
      [[ $# -ge 1 ]] || die "claude requires a subcommand: start | send | remote"
      case "$1" in
        start) shift; cmd_claude_start "$@" ;;
        send) shift; cmd_claude_send "$@" ;;
        remote) shift; cmd_claude_remote "$@" ;;
        -h | --help) usage ;;
        *) die "unknown claude subcommand '$1' (expected: start | send | remote)" ;;
      esac
      ;;
    agy)
      shift
      [[ $# -ge 1 ]] || die "agy requires a subcommand: start | send | capture | list | stop | attach | usage | remote | peek"
      case "$1" in
        start) shift; cmd_agy_start "$@" ;;
        send) shift; cmd_agy_send "$@" ;;
        capture) shift; cmd_agy_capture "$@" ;;
        list) shift; agy_list_json ;;
        stop) shift; cmd_agy_stop "$@" ;;
        attach) shift; cmd_agy_attach "$@" ;;
        usage) shift; cmd_agy_usage "$@" ;;
        remote) shift; cmd_agy_remote "$@" ;;
        peek) shift; cmd_agy_peek "$@" ;;
        -h | --help) usage ;;
        *) die "unknown agy subcommand '$1' (expected: start | send | capture | list | stop | attach | usage | remote | peek)" ;;
      esac
      ;;
    -h | --help) usage ;;
    *) die "unknown command '$1' (run 'cloud-agent --help')" ;;
  esac
}

main "$@"
