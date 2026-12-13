# todo-orchestrator Templates

Adapt these templates to the target repository's language, branch name, build
commands, and conventions during Phase 1 and Phase 2 of `todo-orchestrator`.

## 1. `TODO.md` Structure

```markdown
# To do

Actionable engineering backlog for <Project>. Items are processed sequentially
by the recurring orchestrator loop until this file has no open items left.

## Rules for AI agents

- **Proposing new items:** Any AI agent working on <Project> that finds a
  verified bug, regression, missing test, or concrete improvement outside its
  current PR scope should append a concise, self-contained bullet under
  `## Backlog` (problem + file paths + acceptance criteria + automated test
  plan + source agent/thread).
- **Respect settled decisions:** Read `docs/DECISIONS.md` (and `AGENTS.md` /
  `CLAUDE.md`) first. Never propose dropped, paused, or rejected directions.
- **Keep this list 100% agent-executable:** Put physical-device checks,
  real-account checks, code signing, and store submissions in
  `docs/MANUAL_CHECKS.md` instead.
- **Done means deleted and merged:** When an item is implemented, verified, and
  merged to `<default-branch>`, delete its entry from this file in the same PR.

## Backlog

- **<Short imperative task title>** *(proposed by <source>, YYYY-MM-DD)*
  - **Problem:** Concrete symptom or gap with exact `path/to/file.ext:line`
    references.
  - **Done when:** Observable acceptance criteria.
  - **Tests:** Exact automated tests/checks verifying the fix or feature.
```

## 2. `AGENTS.md` / `CLAUDE.md` Pointer Snippet

Add under the repository map or workflow section so other agents maintain the
backlog automatically:

```markdown
- `TODO.md` — live, agent-executable engineering backlog worked through
  sequentially by the recurring orchestrator loop until empty. Any AI agent
  that discovers a verified bug, regression, missing test, or concrete
  improvement outside its current PR scope should append a concise,
  self-contained item here (citing files, acceptance criteria, and test plan;
  respect `docs/DECISIONS.md`). Delete completed entries in the same PR once
  implemented and verified.
- `docs/MANUAL_CHECKS.md` — physical-device, real-account, code-signing, and
  store-submission checks that cannot be automated by agents.
```

## 3. Self-Contained `schedule_task` Prompt

Fill every placeholder before the step-B `schedule_task` update call:

```markdown
You are the autonomous recurring <Project> TODO orchestrator running in thread
`<THREAD_ID>`.
Your scheduled task ID is: `<SCHEDULED_TASK_ID>`.
(Do NOT call `list_scheduled_tasks` to look up your task ID — use the exact ID
above.)

Report to the user in <USER_LANGUAGE> (citing any thread by its verbatim `link`
and every file by absolute path); keep repository edits, commits, and PRs in
<REPO_LANGUAGE> per `<REPO_GUIDE>`. <SAFETY_GUARDRAILS>

Execute ONE complete orchestration cycle:

### Step 1 — Sync git & inspect project threads and open PRs
1. Run `git fetch origin <DEFAULT_BRANCH>` in your worktree (never commit in
   the shared main checkout `<MAIN_CHECKOUT>` and never use `git stash`).
2. Call `t3_thread_list` for project `<PROJECT_ID>` (`includeSubagents: true`,
   `limit: 30`) and check `t3_environment_links` (inspect recent unsettled
   threads for this project on reachable linked environments too).
3. Run `gh pr list --state open`.
4. Identify:
   - Any `running`/`waiting` project threads/subthreads (note areas/branches so
     you NEVER collide with them).
   - Recently finished/updated project threads reporting unaddressed follow-up
     bugs, gaps, or proposals — read them (`t3_thread_read`) and collect
     verified, non-duplicate proposals (respect `docs/DECISIONS.md`; route
     manual-only checks to `docs/MANUAL_CHECKS.md`).

### Step 2 — Settle any open orchestrator/child PRs first
- For an open PR from the orchestrator or a child subthread, check status
  (`pull_request_read` with `include: ["checks"]`, `ci_logs` on failures):
  - **All required checks passed on `headSha`:** merge with
    `pull_request_merge` (`expectedHeadSha: <headSha>`, method `<MERGE_METHOD>`)
    or `gh pr merge --squash --match-head-commit <sha> --delete-branch`, call
    `unwatch_pull_request`, clean up heavy build directories (`<BUILD_DIRS>`)
    in its worktree, and run `git fetch origin <DEFAULT_BRANCH>`.
  - **Checks failed:** inspect `ci_logs`, fix directly or delegate a focused
    fix on that branch, push, call `link_pull_request` +
    `watch_pull_request(until: "checks")`, report status, and end your turn.
  - **Checks pending:** ensure linked and watched
    (`watch_pull_request(until: "checks")`), report status, and end your turn.

### Step 3 — Harvest proposals into `TODO.md` & check stop condition
1. Inspect `TODO.md` at `origin/<DEFAULT_BRANCH>`
   (`git show origin/<DEFAULT_BRANCH>:TODO.md`).
2. Fold newly harvested verified proposals into a quick docs PR or cleanly into
   the next task PR if small.
3. **STOP CONDITION (empty TODO):** count open items under `## Backlog`:
   - If **0 open items remain** AND **no other project threads/subthreads are
     `running`/`waiting`** AND **no PRs are open**:
     - Call `delete_scheduled_task({ scheduledTaskId: "<SCHEDULED_TASK_ID>" })`.
     - Post a final summary confirming `TODO.md` is empty and the orchestrator
       loop has stopped. End your turn.
   - If **0 open items remain**, BUT another project thread/subthread is still
     `running`/`waiting` (or a PR is open):
     - Keep the schedule active for the next cycle; post a concise status note
       and end your turn.

### Step 4 — Execute the next sequential item from `TODO.md`
1. Pick the topmost open item under `## Backlog` that does NOT collide with any
   active project thread or open PR.
2. Call `orchestrator_capabilities` once for this session. Pick the next
   healthy strong worker model from rotation: `<MODEL_ROTATION>` (skip
   rate-limited or broken-credential models and update this prompt if model
   availability changes).
3. If your own worktree is clean, fast-forward/reset it onto
   `origin/<DEFAULT_BRANCH>` so `delegate_task(..., isolation: "worktree")`
   branches cleanly off the latest default branch.
4. Launch ONE worker child via `delegate_task` (`isolation: "worktree"`,
   `mode: "async"`, `role: "implementation"`) with a self-contained brief
   enforcing `<REPO_GUIDE>` checks, tests-first where applicable, deleting the
   completed item from `TODO.md` in the same PR, opening the PR without
   watching/merging, and ending with
   `PR <full URL>, head <SHA>, checks and reviews <state>`.
5. End your turn cleanly without polling. When the child wakes this thread with
   its PR, call `link_pull_request` + `watch_pull_request(until: "checks")`,
   and settle it once green.
```

## 4. Worker `delegate_task` Brief

```markdown
Implement the next item from `TODO.md`: **<Item Title>**.

Read `<REPO_GUIDE>`, `TODO.md`, and `docs/DECISIONS.md` (if present) before
editing.

## Problem & Scope
<Paste exact item details, file pointers, and acceptance criteria from TODO.md.>

## Required Standards
1. Write a failing test first (when applicable) verifying the bug or missing
   behavior before fixing it, and note what was checked in the PR body.
2. Implement the complete fix/feature cleanly, keeping docs, generated files,
   and translations in sync if user-visible.
3. Run all relevant repository checks and tests: `<CHECK_COMMANDS>`.
4. **Backlog hygiene:** Delete this completed item from `TODO.md` in the same
   PR. If you uncover any verified, out-of-scope follow-up bug or gap, append a
   concise entry to `TODO.md` (or `docs/MANUAL_CHECKS.md` if manual-only),
   respecting `docs/DECISIONS.md`.
5. Clean up heavy temporary build directories (`<BUILD_DIRS>`) after checks
   pass if appropriate.
6. Commit cleanly, push, and open the PR (`pull_request_create` or
   `gh pr create`). Do **not** watch or merge the PR yourself.

Your final line MUST be:
`PR <full URL>, head <SHA>, checks and reviews <state>`
```
