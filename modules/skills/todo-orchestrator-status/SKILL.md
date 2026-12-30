---
name: todo-orchestrator-status
description: Live backlog status and interactive burndown chart for any repository using TODO.md and $todo-orchestrator. Use when the user asks how many tasks remain, asks for a TODO chart or progress visualization, or asks in Polish or English ("Ile zadań?", "wykres", "postęp TODO.md", "spalanie backlogu", "how many tasks left", "TODO burndown", "orchestrator status") — even from a Scratch / No project thread. Inspects origin/<default-branch> read-only, reconciles open PRs and active workers, runs the bundled zero-dependency Python generator to build a theme-aware HTML dashboard, previews it with html_preview, and renders it inline with html_render.
---

# todo-orchestrator-status: live `TODO.md` count and burndown chart

Answer "how many tasks remain?" and backlog progress requests with exact, live
git data and a clean interactive chart rendered inline — fast, read-only, and
consistent across dark mode, light mode, and mobile viewports.

## Ground rules

1. **Strictly read-only.** Never edit `TODO.md`, never commit, never touch
   working-tree files, and never run `git stash`. Only fetch refs
   (`git fetch origin <default-branch>` updating `FETCH_HEAD`) and inspect
   history (`git log`, `git show`), open PRs (`gh pr list`), and threads
   (`t3_thread_list`).
2. **Always measure `origin/<default-branch>`, never a stale checkout.** The
   primary repository checkout on disk often sits on an old feature branch
   while `$todo-orchestrator` lands PRs on `origin/main` or `origin/master`.
   Read `FETCH_HEAD:TODO.md` after fetching (fall back to the local default
   branch or `HEAD` only when offline or no remote exists).
3. **Reconcile in-flight and just-merged work.** In pipelined or parallel
   orchestrator mode (when multiple PRs may be open at once), worker PRs do not
   edit `TODO.md`, so a code PR can merge minutes before the batched
   `docs(todo)` sync PR lands. Cross-check commits on `origin/<default-branch>` newer than the last `TODO.md` commit,
   open PRs (`gh pr list --state open`), and running/waiting project threads
   (`t3_thread_list`) so the chart shows both file count and effective count
   whenever they differ, plus active PR/worker badges.
4. **Keep the target repo clean.** Write generated `.html` and temporary `.json`
   files to the thread scratch directory (or `/tmp/todo-status-<ts>/`), never
   inside the target git worktree.
5. **Render inline in T3 Code; never restate the page.** When `html_preview`
   and `html_render` are available, always generate the self-contained HTML
   with the bundled script, verify it with `html_preview`, render it with
   `html_render` using the returned `contentHeight`, and keep the text reply
   to 1–3 concise lines (exact count, `TODO.md` absolute link, verbatim
   orchestrator thread `link`, and any live nuance not on the chart). Outside
   T3 Code, pass `--text` for a clean Markdown + ASCII sparkline summary.

## Workflow

### Step 1 — Locate the target repository

1. **Inside a repository:** if the current directory (or its git root) has
   `TODO.md` on disk or on `origin/<default-branch>`, use it directly.
2. **From a Scratch / `No project` thread:** call
   `t3_thread_list({ allProjects: true, limit: 40 })` and `t3_project_list({})`
   to locate the project running an active or recent `TODO` orchestrator (look
   for orchestrator / `TODO:` threads), and read its `workspaceRoot` (and the
   orchestrator thread's `worktreePath`, if needed for linking `TODO.md`).
   - If the user named a project, pick that project.
   - If multiple projects have active `TODO.md` loops and the user did not name
     one, chart the most recently updated one and mention the others in a brief
     note.

### Step 2 — Collect live active-worker context (optional, fast)

If T3 Code tools are available, check active threads for the target project:

```json
t3_thread_list({
  "projectId": "<projectId>",
  "statuses": ["running", "waiting", "queued", "starting", "preparing"],
  "limit": 30
})
```

Note the orchestrator thread's verbatim `link` (for your final reply) and, if
any child worker threads (`TODO: ...`) are currently running, optionally write
a tiny JSON array to `<scratch>/active_workers.json`:

```json
[
  { "title": "TODO: ...", "model": "claude-opus-5-6", "status": "running" }
]
```

### Step 3 — Generate the dashboard with `scripts/todo_burndown.py`

Locate the bundled script next to this `SKILL.md` (typically
`/etc/ai-skills/todo-orchestrator-status/scripts/todo_burndown.py`) and run it:

```sh
python3 /etc/ai-skills/todo-orchestrator-status/scripts/todo_burndown.py \
  --repo "<repo-root>" \
  --out "<scratch>/todo_chart.html" \
  --lang pl \
  --gh
```

Useful flags:

| Flag | Purpose |
|---|---|
| `--repo PATH` | Target git repository root (default `.`). |
| `--branch NAME` | Default branch override (auto-detects `origin/HEAD`, `main`, `master`). |
| `--todo-path PATH` | Path to backlog file inside repo (default `TODO.md`). |
| `--out PATH` | Output path for the self-contained theme-aware HTML dashboard. |
| `--lang pl\|en` | UI language matching the user's prompt (`pl` or `en`, default `pl`). |
| `--since YYYY-MM-DD[THH:MM]` | Override orchestrator loop start timestamp (auto-detected otherwise). |
| `--gh` | Query `gh pr list --state open` to badge open PRs on queue items. |
| `--active-json PATH` | Optional JSON list of running worker threads to badge in-progress items. |
| `--no-fetch` | Skip `git fetch origin <branch>` (offline mode). |
| `--text` | Print a compact Markdown + ASCII sparkline report (for non-T3 terminals). |

The script prints a compact JSON summary to stdout containing:
`repoName`, `branch`, `latestCommit`, `latestTs`, `fileBacklog`,
`fileDeferred`, `effectiveBacklog`, `peakCount`, `codePrsMerged`,
`openPrCount`, `activeWorkerCount`, `outPath`, and the parsed `items`.

### Step 4 — Preview and render inline (T3 Code)

1. Call `html_preview` on `<scratch>/todo_chart.html` at `width: 728`
   (optionally also `appearance: "light"` or `width: 390` if anything looks
   unusual). Inspect the returned PNG and note `contentHeight`.
2. Call `html_render` with:
   - `path`: `"<scratch>/todo_chart.html"`
   - `title`: `"<Repo> TODO.md — liczba zadań i spalanie backlogu"` (or English
     equivalent when `--lang en`)
   - `height`: `<contentHeight from html_preview>`

### Step 5 — Concise final reply

- Respond in the user's language in 1–3 sentences.
- Do **not** announce or restate the rendered chart.
- State the exact remaining task count (and note `Deferred Features` or
  `merged pending sync` / active PRs if nonzero), link the live `TODO.md` file
  by absolute path, and cite any referenced orchestrator thread by its verbatim
  `link`.
- Outside T3 Code (no `html_render`), include the `--text` Markdown summary and
  the path to the generated `.html` file if written.
