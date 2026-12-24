---
name: cloud-factory
description: Orchestrate a cross-model Software Factory and browse/inspect remote cloud sessions from T3 Code (on raspberry-pi-4 or nixos) using Claude Code Cloud (claude --cloud, claude --teleport) and Antigravity Remote Agents (agy --remote-agent, agy agentview --remote-agent), paired with cross-family code review and bounded fix loops. Use when the user asks for a software factory, cloud factory, agent-to-agent coding pipeline, offloading heavy builds/tests from RPi to cloud agents, running tasks through T3 Code with agy --remote-agent and claude --cloud, or checking/browsing/peeking into remote cloud sessions ("software factory", "cloud factory", "fabryka kodu", "odpal w chmurze", "agy remote", "claude cloud", "sesje w chmurze", "zdalne sesje").
---

# cloud-factory: T3 Code + Claude Cloud + Antigravity Remote Agents

Run a lightweight control plane in **T3 Code** (ideal on `raspberry-pi-4`, where local builds are slow, or on `nixos` when offloading heavy work) while delegating builds, tests, and browser QA to isolated cloud VMs via `claude --cloud` and `agy --remote-agent`, using the `cloud-agent` helper CLI to dispatch, inspect remote cloud sessions, and coordinate around GitHub pull requests as the shared source of truth.

## Ground rules

1. **Structured handoffs, never free-form agent chat.** Remote VMs in Anthropic Cloud and Google Cloud are network-isolated from the host and tailnet. Agents coordinate through typed handoffs (`SPEC`, `REVIEW_FINDINGS`, `FIX_REQUEST`, `VERDICT`) mediated by the T3 Code orchestrator, GitHub PRs/comments, and (for local T3 roles) `t3_thread_send` / `t3_thread_read`.
2. **Cross-family verification (`Generator != Reviewer`).** Follow `model-routing`:
   - Code authored in **Claude Cloud** -> read-only review in T3 Code by **Antigravity** (`antigravity/gemini-4-neon` or `antigravity/gemini-4-carbon` for security/auth/crypto), or by an `agy --remote-agent` session when cloud browser/build verification is needed.
   - Code authored in **Antigravity Remote Agents (`agy`)** -> read-only review in T3 Code by **Claude** (`claudeAgent/claude-opus-5-6` or `claudeAgent/claude-sonnet-5-6`), or by `claude --cloud` when heavy verification is needed.
   - For high-risk diffs (auth, permissions, concurrency, security), run `council`.
3. **Hard round budget (anti-Hydra).** Cap `Build -> Review -> Fix` at **3 rounds** (up to 5 only when the user explicitly requests it or for security/data-loss fixes). If blockers remain after the cap, stop and escalate to the user with the PR link and both sides summarized.
4. **Event-driven waiting, never shell `sleep`.** In T3 Code, wait for cloud PRs and checks via `watch_pull_request(until: "checks")` or `schedule_task` (follow `wait-for-device` backoff if polling for a new PR before it appears). Never run blocking shell `sleep` loops.
5. **Respect hard repository guardrails.** Read `AGENTS.md` / `CLAUDE.md` and `docs/DECISIONS.md` first. Never activate NixOS (`nixos-rebuild switch`/`boot`/`test`, `update*`), never weaken host trust boundaries (RPi never initiates control into laptop outside the paired T3 link), and never read or print secrets or auth tokens.
6. **Merge autonomy requires consent.** Merge automatically only when the user explicitly authorized autonomous landing (e.g., `full-send`, `todo-orchestrator`, or explicit instruction); otherwise stop at a verified, review-ready PR (`full-stop`).

## Tooling: `cloud-agent` CLI

The NixOS configuration installs `cloud-agent` on both `nixos` and `raspberry-pi-4` (including inside `t3code.service`'s `PATH`). State lives in `${XDG_STATE_HOME:-$HOME/.local/state}/cloud-factory/` (`0700`), with an isolated tmux socket (`tmux.sock`) shared by the service user so `sudo -u t3code -H cloud-agent agy attach <name>` works even under `PrivateTmp=true`.

All `agy` subcommands automatically clear inherited T3 Code ACP harness variables (`AGY_CLI_FORCE_FILE_TOKEN_STORAGE`, `AGY_ACP_FORCE_FILE_STORAGE`, `GEMINI_HOME`, `ANTIGRAVITY_*`) — and on desktop sessions with active D-Bus + GUI also clear `SSH_*` so `agy` reads the user's KWallet / Secret Service OAuth token instead of switching to empty file storage — while preserving file-based token storage on headless hosts like `raspberry-pi-4`.

| Command | Purpose |
|---|---|
| `cloud-agent doctor [--json]` | Check `claude`, `agy`, `gh`, `tmux` availability and auth status (including `agy usage`) without exposing secrets. |
| `cloud-agent list` | Show active local `agy` tmux sessions and recent `claude`/`agy` dispatches recorded in `sessions.jsonl`. |
| `cloud-agent claude start [--repo <path>] [--title <label>] (--prompt <text> \| --prompt-file <file>)` | Dispatch a new Anthropic cloud VM via `claude --cloud`, returning JSON `{ok, session_id, url, ...}`. |
| `cloud-agent claude send <session-id-or-url> (--prompt <text> \| --prompt-file <file>)` | Queue a follow-up (e.g., review findings) into an existing Claude cloud session via `claude -p --cloud <id> --output-format json`. |
| `cloud-agent claude remote [--repo <path>] [--wait <sec>] [--json]` | List remote Claude Code Cloud sessions for a repository read-only via `claude --teleport` in an ephemeral tmux pane (never selects or teleports; resolves linked git worktrees to the main repo root). |
| `cloud-agent agy start <name> [--dir <path>] [--project <name>] [--conversation <id>] [--model <model>] [--effort <level>] [--wait <sec>] [--prompt <text> \| --prompt-file <file>]` | Start an interactive `agy --remote-agent` cloud VM client in an isolated `tmux` session (defaulting to a trusted folder from `~/.gemini/trustedFolders.json`) and paste the initial prompt only if the session is not blocked on sign-in or folder trust. |
| `cloud-agent agy send <name> (--prompt <text> \| --prompt-file <file>)` | Paste a follow-up prompt (e.g., review findings or `/swarm`) into a running `agy --remote-agent` session. |
| `cloud-agent agy capture <name> [--lines <N>]` | Capture the latest `N` unwrapped lines (default `120`) from a running `agy` tmux pane to check for login prompts, errors, or PR URLs. |
| `cloud-agent agy list` | List active local `agy --remote-agent` tmux sessions as JSON. |
| `cloud-agent agy stop <name>` | Close the local `tmux` client once the task is done (the cloud conversation remains accessible in Antigravity Web/Mobile). |
| `cloud-agent agy attach <name>` | Interactive attach for the human operator (first-time sign-in or manual intervention). |
| `cloud-agent agy usage` | Show Antigravity account quota limits using the cleaned `agy` environment. |
| `cloud-agent agy remote [--dir <path>] [--search <query>] [--needs-you] [--wait <sec>] [--json]` | List remote Antigravity cloud sessions (`Working`, `Unread`, `Recent`, `Older`) read-only via `agy agentview --remote-agent` in an ephemeral tmux pane. |
| `cloud-agent agy peek [--dir <path>] [--search <query>] [--index <N>] [--needs-you] [--wait <sec>] [--full]` | Open the `N`-th visible remote Antigravity conversation (default `1`) read-only and capture its right-hand transcript and live subagent status bar without sending any message. |

## Browsing and inspecting remote cloud sessions

Use these commands whenever the user asks what sessions are running in the cloud, wants to check progress on sessions launched outside `cloud-agent` (web/mobile/other machines), or before dispatching new work:

1. **Antigravity Remote Agents (account-wide across all remote projects):**
   - Passive list (does not open or mark any conversation as read):
     ```sh
     cloud-agent agy remote --json
     cloud-agent agy remote --needs-you
     cloud-agent agy remote --search "Brulion"
     ```
   - Peek inside a specific conversation (shows full title, recent messages/tool summaries, and live subagent bar such as `Agent(...: pr-watcher)`):
     ```sh
     cloud-agent agy peek --search "Brulion" --index 1 --wait 15
     ```
     - **Read-only caveat:** `agy peek` never types into the composer, so it cannot interrupt or message the session, but opening an `Unread` conversation marks it as read in Antigravity. Very long conversations (hundreds/thousands of steps) may still stream history after 15 s — pass `--wait 30` or rely on the header + subagent status bar + GitHub PRs.
2. **Claude Code Cloud (per repository):**
   - Passive list via `claude --teleport` (never presses `Enter`, never checks out or mutates any git worktree):
     ```sh
     cloud-agent claude remote --repo /path/to/repo --json
     ```
   - `claude --teleport` filters by the git repository's remote and requires that folder to be trusted in Claude CLI (`claude` launched once interactively there). For detailed progress and verdicts of a Claude Cloud session, inspect the repository's open PRs and comments (`gh pr list --state open`) because Claude CLI does not expose a non-mutating remote transcript reader without teleporting.
3. **Local dispatch log + GitHub ground truth:**
   - Combine `cloud-agent list` (local `sessions.jsonl` + active `agy` tmux clients) with `gh pr list --state open` (or `gh search prs --owner <owner> --state open`) to tie cloud sessions to live branches, CI runs, and reviews.

## Selecting the execution backend

Run `cloud-agent doctor --json` once before dispatching.

- **Choose `claude --cloud` (`cloud-agent claude ...`) by default for unattended coding** when the repo is on GitHub, Claude auth is healthy, and you want clean non-interactive dispatch + deterministic JSON `session_id` follow-ups.
  - **Prerequisites:** The base branch must be pushed to GitHub (`git push` first — `claude --cloud` clones the GitHub remote, and does not copy `~/.claude/CLAUDE.md` or local skills, so include every constraint in the prompt or committed repo docs). Never combine `-p` with a new task description (only with `<session-id>` for follow-ups); `cloud-agent` enforces this automatically.
- **Choose `agy --remote-agent` (`cloud-agent agy ...`)** when you want Google Antigravity's quota pool (`gemini-4-neon`, `gemini-4-carbon`, `gemini-helium`), cloud browser verification (built-in browser subagent), in-cloud `/swarm` execution, or cross-provider building/verification alongside Claude review.
  - **Prerequisites:** `agy` >= 1.4.12 signed in with an eligible Google Account (not `GEMINI_API_KEY`) and a remote project with the GitHub repository attached (`--project "<Project Name>"`). Because `--remote-agent` is interactive TUI-only, detect completion via **GitHub PR/commits** (`gh pr list` / `watch_pull_request`) rather than screen scraping; use `cloud-agent agy capture <name>`, `cloud-agent agy remote`, and `cloud-agent agy peek` to inspect startup prompts, auth errors, active subagents, or remote status.
- **Choose local T3 Code (`delegate_task`)** for lightweight read-only tasks (specs, triage, `council` reviews on RPi) or when the user explicitly requests local/offline execution (on `nixos` via `t3_environment_links` + `wait-for-device`).

## Pipeline: Spec -> Cloud Build -> Cross-Model Review -> Bounded Fix -> Land

### Phase 1: Preflight and Spec

1. Run `cloud-agent doctor --json` and inspect `git status` + open PRs (`gh pr list --state open`) + active remote sessions (`cloud-agent agy remote --json` / `cloud-agent claude remote --json`) + active T3 threads (`t3_thread_list`) so you never duplicate work or collide with another agent.
2. Read `AGENTS.md` / `CLAUDE.md` and `docs/DECISIONS.md`.
3. Write a concise, self-contained **SPEC** (kept in the thread or PR brief — remember cloud VMs do not see your local `~/.claude` or `/etc/ai-skills`):
   - **Goal & exact scope:** target repository, base branch, allowed paths, and out-of-scope boundaries.
   - **Acceptance criteria & holdout checks:** concrete behavior checks, regression tests, and linters the cloud builder must run before opening the PR.
   - **Deliverable contract:** push a feature branch, open a non-draft PR on GitHub with `Summary`, `Tests / Proof`, and any `Blockers`, and **never merge** from the cloud worker.
   - **Repo guardrails:** list every forbidden command (e.g., release scripts, NixOS activation).
4. If dispatching to `claude --cloud`, ensure the base branch commits are already pushed to `origin`.

### Phase 2: Dispatch to Cloud VM

Write the brief to a temporary file or pass it cleanly to `cloud-agent`:

- **Claude Cloud:**
  ```sh
  cloud-agent claude start --repo "<abs-repo-path>" --title "<slug>" --prompt-file /tmp/brief.md
  ```
  Record the returned `session_id` and `url` in the thread (and avoid deleting `/tmp/brief.md` until the command succeeds; never write scratch files inside the git worktree).
- **Antigravity Remote Agent:**
  ```sh
  cloud-agent agy start "<slug>" --project "<Antigravity Project>" --prompt-file /tmp/brief.md
  ```
  Wait a few seconds, then run `cloud-agent agy capture "<slug>" --lines 60` once to confirm the prompt was submitted and the TUI is not blocked on a login, project-picker, or terms prompt. If it is blocked on interactive sign-in or first-time project setup, stop and tell the user the exact attach command (on RPi: `sudo -u t3code -H cloud-agent agy attach <slug>`).

### Phase 3: Track Completion (Event-Driven)

- As soon as the cloud agent opens a PR (or if you are waiting for it to appear):
  - If the PR does not exist yet in T3 Code, create a lightweight `schedule_task` (`bindToCurrentThread: true`, interval `120000` ms stepping up to `300000` ms) embedding the `session_id` / `agy` session name, repo, and branch prefix to check `gh pr list --state open --json number,url,headRefName,headRefOid,updatedAt` (and `cloud-agent agy capture` / `cloud-agent agy remote` if using `agy`). Once the PR appears, delete that watcher task immediately and switch to `watch_pull_request(until: "checks")`.
  - If the PR already exists, call `link_pull_request` + `watch_pull_request(until: "checks")` and end the turn.

### Phase 4: Cross-Family Review & Bounded Fix Loop (Rounds 1..3)

When the PR is open and CI checks (if any) have settled on `headSha`:

1. **Launch independent read-only review** using a different model family than the cloud builder (`delegate_task` with `role: "review"`, `mode: "async"`, or follow `council` for multi-seat consensus):
   - Claude Cloud builder -> `antigravity/gemini-4-neon` (`thought_level: "high"`) or `antigravity/gemini-4-carbon` for security/auth/crypto.
   - Antigravity Remote builder -> `claudeAgent/claude-opus-5-6` (`effort: "high"`) or `claudeAgent/claude-sonnet-5-6` (`effort: "high"`).
2. **Evaluate findings strictly:** keep real `blocker` and `should` issues (bugs, missing tests, broken callers, security flaws, spec mismatches); ignore cosmetic nits.
3. **If `CHANGES` requested and round < 3:**
   - Compose a concise `FIX_REQUEST` citing `PR #<N>`, current `headSha`, and numbered `blocker`/`should` items with `file:line`.
   - Send it directly back to the **same** cloud worker:
     - Claude Cloud: `cloud-agent claude send "<session-id>" --prompt-file /tmp/fix.md`
     - Antigravity Remote: `cloud-agent agy send "<slug>" --prompt-file /tmp/fix.md`
   - Optionally post a concise summary comment on the PR if helpful as an audit trail.
   - Call `watch_pull_request(until: "checks")` for the updated `headSha` and end the turn.
4. **If `APPROVE` (zero open blockers) and required checks are green:** proceed to Phase 5.
5. **If round limit (3) is reached with unresolved blockers:** stop sending fixes, call `unwatch_pull_request`, clean up the local `agy` tmux client if any (`cloud-agent agy stop "<slug>"`), and escalate concisely to the user.

### Phase 5: Land or Hand Off & Clean Up

1. Verify the merge gate on the latest `headSha`: direct proof/tests present, required checks green, reviewer verdict `APPROVE`, branch cleanly mergeable onto `origin/<default-branch>`.
2. If autonomous merge was authorized: merge (`pull_request_merge` with `expectedHeadSha` or `gh pr merge --squash --match-head-commit <sha> --delete-branch`), call `unwatch_pull_request`. Otherwise leave the PR ready and link it for the user.
3. Clean up any local `agy` tmux session (`cloud-agent agy stop "<slug>"`) once the PR is merged or handed off.
4. Report concisely in the user's language: clickable PR URL, cloud backend (`claude --cloud` session URL or `agy --remote-agent` project), review rounds and model verdict, proof summary, and any manual follow-up.

## Auth and first-run troubleshooting on `raspberry-pi-4`

On `raspberry-pi-4`, T3 Code runs as the dedicated system user `t3code` (`HOME=/var/lib/t3code`, `StateDirectory=t3code`). If `cloud-agent doctor` reports missing auth for `t3code`, do not retry in a loop — give the user the exact one-time commands to run on the RPi:

- **Claude Cloud:** `sudo -u t3code -H claude auth login` (sign in with `claude.ai` Pro/Max/Team and connect GitHub via the Claude GitHub App or `/web-setup`).
- **GitHub CLI:** `sudo -u t3code -H gh auth login`.
- **Antigravity Remote Agents:** `sudo -u t3code -H agy --remote-agent` (complete Google sign-in once and attach the target GitHub repo via `/projects`).
