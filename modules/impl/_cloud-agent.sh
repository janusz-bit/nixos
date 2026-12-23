# Pomocnik CLI dla skilla cloud-factory: ujednolica uruchamianie i sterowanie
# zdalnymi sesjami Claude Code Cloud (`claude --cloud`) oraz Antigravity Remote
# Agents (`agy --remote-agent` w odizolowanym tmux) z poziomu T3 Code i terminala.

umask 077

STATE_DIR="${CLOUD_FACTORY_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/cloud-factory}"
TMUX_SOCK="$STATE_DIR/tmux.sock"
SESSIONS_FILE="$STATE_DIR/sessions.jsonl"
CLEANUP_FILES=()

cleanup() {
  local f
  for f in "${CLEANUP_FILES[@]}"; do
    rm -f -- "$f"
  done
}
trap cleanup EXIT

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

usage() {
  cat <<'EOF'
Usage:
  cloud-agent doctor [--json]
  cloud-agent list

  cloud-agent claude start [--repo DIR] [--title LABEL] [--prompt TEXT | --prompt-file FILE]
  cloud-agent claude send <session-id-or-url> [--prompt TEXT | --prompt-file FILE]

  cloud-agent agy start <name> [--project NAME] [--conversation ID] [--model MODEL] [--effort LEVEL] [--wait SEC] [--prompt TEXT | --prompt-file FILE]
  cloud-agent agy send <name> [--prompt TEXT | --prompt-file FILE]
  cloud-agent agy capture <name> [--lines N]
  cloud-agent agy list
  cloud-agent agy stop <name>
  cloud-agent agy attach <name>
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

  local claude_bin="" claude_ver="" claude_auth_ok=false
  local agy_bin="" agy_ver=""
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
        version: $agy_ver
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
    "agy:         \(if .agy.available then .agy.version else "missing" end)",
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

cmd_agy_start() {
  [[ $# -ge 1 ]] || die "agy start requires <name>"
  local name="$1"
  shift
  validate_name "$name"

  local project="" conversation="" model="" effort="" wait_sec="8"
  local prompt_text="" prompt_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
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

  if tmux_cmd has-session -t "=$name" 2>/dev/null; then
    die "agy tmux session '$name' already exists (use 'cloud-agent agy send $name' or 'stop $name')"
  fi

  local prompt=""
  if [[ -n "$prompt_text" || -n "$prompt_file" ]]; then
    prompt="$(read_prompt_arg "$prompt_text" "$prompt_file" 0)"
    [[ -n "$prompt" ]] || die "prompt is empty"
  fi

  local cmd=(env TERM=xterm-256color agy --remote-agent)
  [[ -n "$project" ]] && cmd+=("--project=$project")
  [[ -n "$conversation" ]] && cmd+=("--conversation=$conversation")
  [[ -n "$model" ]] && cmd+=("--model=$model")
  [[ -n "$effort" ]] && cmd+=("--effort=$effort")

  tmux_cmd new-session -d -s "$name" -x 160 -y 48 -- "${cmd[@]}"
  sleep 0.5
  tmux_cmd has-session -t "=$name" 2>/dev/null ||
    die "agy session '$name' exited immediately; verify 'agy --remote-agent' works interactively"

  local prompt_sent=false
  if [[ -n "$prompt" ]]; then
    local waited=0 max_steps=$((wait_sec * 2)) pane_text=""
    while [[ "$waited" -lt "$max_steps" ]]; do
      tmux_cmd has-session -t "=$name" 2>/dev/null ||
        die "agy session '$name' exited before accepting the prompt"
      pane_text="$(tmux_cmd capture-pane -p -t "=${name}:" 2>/dev/null || true)"
      if [[ -n "${pane_text//[[:space:]]/}" && "$waited" -ge 2 ]]; then
        break
      fi
      sleep 0.5
      waited=$((waited + 1))
    done
    sleep 0.5
    tmux_paste_prompt "$name" "$prompt"
    prompt_sent=true
  fi

  local now record
  now="$(utc_now)"
  record="$(jq -cn \
    --arg backend "agy" \
    --arg action "start" \
    --arg name "$name" \
    --arg project "$project" \
    --arg conversation "$conversation" \
    --arg model "$model" \
    --arg effort "$effort" \
    --arg socket "$TMUX_SOCK" \
    --arg created_at "$now" \
    --argjson prompt_sent "$prompt_sent" \
    '{
      ok: true,
      backend: $backend,
      action: $action,
      name: $name,
      project: (if $project == "" then null else $project end),
      conversation: (if $conversation == "" then null else $conversation end),
      model: (if $model == "" then null else $model end),
      effort: (if $effort == "" then null else $effort end),
      socket: $socket,
      prompt_sent: $prompt_sent,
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
      [[ $# -ge 1 ]] || die "claude requires a subcommand: start | send"
      case "$1" in
        start) shift; cmd_claude_start "$@" ;;
        send) shift; cmd_claude_send "$@" ;;
        -h | --help) usage ;;
        *) die "unknown claude subcommand '$1' (expected: start | send)" ;;
      esac
      ;;
    agy)
      shift
      [[ $# -ge 1 ]] || die "agy requires a subcommand: start | send | capture | list | stop | attach"
      case "$1" in
        start) shift; cmd_agy_start "$@" ;;
        send) shift; cmd_agy_send "$@" ;;
        capture) shift; cmd_agy_capture "$@" ;;
        list) shift; agy_list_json ;;
        stop) shift; cmd_agy_stop "$@" ;;
        attach) shift; cmd_agy_attach "$@" ;;
        -h | --help) usage ;;
        *) die "unknown agy subcommand '$1' (expected: start | send | capture | list | stop | attach)" ;;
      esac
      ;;
    -h | --help) usage ;;
    *) die "unknown command '$1' (run 'cloud-agent --help')" ;;
  esac
}

main "$@"
