# todo-orchestrator Templates

Adapt these templates to the target repository's language, branch name, build
commands, concurrency budget (`maxConcurrent`), and conventions during Phase 1
and Phase 2 of `todo-orchestrator`.

## 1. `TODO.md` Structure

```markdown
# To do

Actionable engineering backlog for <Project>. Items are processed by the
recurring orchestrator loop (sequentially or in parallel across disjoint write
scopes) until this file has no open items left.

## Rules for AI agents

- **Proposing new items:** Any AI agent working on <Project> that finds a
  verified bug, regression, missing test, or concrete improvement outside its
  current PR scope should add a concise, self-contained bullet under
  `## Backlog` (scope + problem + file paths + acceptance criteria + automated
  test plan + source agent/thread). When parallel orchestrator workers are
  active (`maxConcurrent > 1`), list follow-up proposals in the PR body under
  `## Follow-up TODO Proposals` instead of editing `TODO.md` directly.
- **Respect settled decisions:** Read `docs/DECISIONS.md` (and `AGENTS.md` /
  `CLAUDE.md`) first. Never propose dropped, paused, or rejected directions.
- **Keep this list 100% agent-executable:** Put physical-device checks,
  real-account checks, code signing, and store submissions in
  `docs/MANUAL_CHECKS.md` instead.
- **Done means deleted and merged:** In single-worker mode, delete the completed
  entry in the same PR. In parallel-worker mode, the orchestrator deletes
  completed entries after merging each PR so parallel PRs never conflict on
  `TODO.md`.

## Backlog

- **<Short imperative task title>** *(proposed by <source>, YYYY-MM-DD)*
  - **Scope:** `<directories, crates, modules, or shared generated files touched>`
  - **Problem:** Concrete symptom or gap with exact `path/to/file.ext:line`
    references.
  - **Done when:** Observable acceptance criteria.
  - **Tests:** Exact automated tests/checks verifying the fix or feature.
```

## 2. `AGENTS.md` / `CLAUDE.md` Pointer Snippet

Add under the repository map or workflow section so other agents maintain the
backlog automatically:

```markdown
- `TODO.md` — live, agent-executable engineering backlog worked through by the
  recurring orchestrator loop until empty. Any AI agent that discovers a
  verified bug, regression, missing test, or concrete improvement outside its
  current PR scope should record a concise, self-contained item (write scope,
  files, acceptance criteria, and test plan; respect `docs/DECISIONS.md`).
  Delete completed entries in the same PR when working solo, or report
  `Implements TODO: <exact item title>` and `## Follow-up TODO Proposals` in
  the PR body when running as a parallel orchestrator worker.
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

Concurrency budget: `maxConcurrent = <MAX_CONCURRENT>` (active child workers +
open orchestrator/child PRs).
Model rotation: `<MODEL_ROTATION>`.

Report to the user in <USER_LANGUAGE> (citing any thread by its verbatim `link`
and every file by absolute path); keep repository edits, commits, and PRs in
<REPO_LANGUAGE> per `<REPO_GUIDE>`. <SAFETY_GUARDRAILS>

Execute ONE complete orchestration cycle:

### Step 1 — Sync git, map active slots, and inspect project threads & open PRs
1. Run `git fetch origin <DEFAULT_BRANCH>` in your worktree (never commit in
   the shared main checkout `<MAIN_CHECKOUT>` and never use `git stash`).
2. Call `t3_thread_list` for project `<PROJECT_ID>` (`includeSubagents: true`,
   `limit: 30`) and check `t3_environment_links` (inspect recent unsettled
   threads for this project on reachable linked environments too).
3. Run `gh pr list --state open`.
4. Build the live state map:
   - Claimed `TODO.md` items and occupied write scopes across all
     `running`/`waiting` project threads/subthreads and open PRs (matching
     `Implements TODO: <exact item title>` or branch/task metadata) so you
     NEVER duplicate an item or overlap write scopes.
   - Current `activeSlots` = running/waiting orchestrator worker children +
     open orchestrator/child PRs awaiting merge.
   - Recently finished/updated project threads and worker PR summaries
     reporting unaddressed follow-up bugs, gaps, or proposals — read them
     (`t3_thread_read`) and collect verified, non-duplicate proposals (respect
     `docs/DECISIONS.md`; route manual-only checks to `docs/MANUAL_CHECKS.md`).

### Step 2 — Drain the serial landing queue for open orchestrator/child PRs
- Inspect every open PR from the orchestrator or a child subthread
  (`pull_request_read` with `include: ["checks"]`, `ci_logs` on failures):
  1. **Merge green PRs one by one:** when all required checks passed on
     `headSha` and the PR is mergeable, merge with `pull_request_merge`
     (`expectedHeadSha: <headSha>`, method `<MERGE_METHOD>`) or
     `gh pr merge --squash --match-head-commit <sha> --delete-branch`, call
     `unwatch_pull_request`, note its completed `TODO.md` item title, clean up
     heavy build directories (`<BUILD_DIRS>`) in its worktree, and run
     `git fetch origin <DEFAULT_BRANCH>`. Re-check mergeability of remaining
     open PRs before merging the next one.
  2. **Rebase conflicted/stale PRs:** if a merge left another open child PR
     behind/conflicted or invalidated checks, rebase/update it onto
     `origin/<DEFAULT_BRANCH>` (fix trivial conflicts directly or delegate a
     focused fix on that branch), push, and `watch_pull_request(until: "checks")`.
  3. **Fix failed PRs without blocking green ones:** inspect `ci_logs`, fix
     directly or delegate a focused fix on that branch, push, call
     `link_pull_request` + `watch_pull_request(until: "checks")`.
  4. **Watch pending PRs:** ensure each is linked and watched
     (`watch_pull_request(until: "checks")`). Recompute `activeSlots`.

### Step 3 — Sync `TODO.md` & check stop condition
1. Inspect `TODO.md` at `origin/<DEFAULT_BRANCH>`
   (`git show origin/<DEFAULT_BRANCH>:TODO.md`).
2. If Step 2 merged parallel PRs whose completed items still remain in
   `TODO.md`, or Step 1 harvested new verified proposals, land one clean
   `TODO.md` (and `docs/MANUAL_CHECKS.md` if needed) sync PR/commit now so the
   backlog reflects reality before dispatching new workers.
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

### Step 4 — Fill free worker slots with disjoint `TODO.md` items
1. Compute `freeSlots = <MAX_CONCURRENT> - activeSlots`. If `freeSlots <= 0`,
   post a concise status update and end your turn.
2. Scan `## Backlog` top to bottom and select up to `freeSlots` unclaimed items
   whose write scopes are mutually disjoint from all occupied scopes AND from
   each other. Never dispatch overlapping modules or repo-wide refactors in
   parallel.
3. Call `orchestrator_capabilities` once for this session. Assign distinct
   healthy strong worker models from `<MODEL_ROTATION>` across concurrent slots
   (skip rate-limited or broken-credential models and update this prompt if
   model availability changes).
4. If your own worktree is clean, fast-forward/reset it onto
   `origin/<DEFAULT_BRANCH>` so every `delegate_task(..., isolation:
   "worktree")` branches cleanly off the latest default branch.
5. Launch each selected worker via `delegate_task` (`isolation: "worktree"`,
   `mode: "async"`, `role: "implementation"`, unique `clientRequestId`) with a
   self-contained brief enforcing `<REPO_GUIDE>` checks, tests-first where
   applicable, staying strictly within its write scope, mode-appropriate
   `TODO.md` ownership (`maxConcurrent = 1` deletes entry in PR;
   `maxConcurrent > 1` leaves `TODO.md` untouched and reports
   `Implements TODO: <exact item title>` + `## Follow-up TODO Proposals` in the
   PR body), opening the PR without watching/merging, and ending with
   `PR <full URL>, head <SHA>, checks and reviews <state>`.
6. End your turn cleanly without polling. As each child wakes this thread with
   its PR, call `link_pull_request` + `watch_pull_request(until: "checks")`,
   and settle it in the serial landing queue once green.
```

## 4. Worker `delegate_task` Brief

```markdown
Implement the assigned item from `TODO.md`: **<Exact Item Title>**.

Read `<REPO_GUIDE>`, `TODO.md`, and `docs/DECISIONS.md` (if present) before
editing.

## Problem & Write Scope
- **Allowed write scope:** `<directories / modules / files owned by this task>`
  (do NOT modify unrelated modules — sibling workers may be active in parallel).
<Paste exact item details, file pointers, and acceptance criteria from TODO.md.>

## Required Standards
1. Write a failing test first (when applicable) verifying the bug or missing
   behavior before fixing it, and note what was checked in the PR body.
2. Implement the complete fix/feature cleanly, keeping docs, generated files,
   and translations in sync if user-visible.
3. Run all relevant repository checks and tests: `<CHECK_COMMANDS>`.
4. **Backlog hygiene (keep the branch matching active concurrency mode):**
   - *Sequential mode (`maxConcurrent = 1`):* Delete this completed item from
     `TODO.md` in the same PR, and append any verified out-of-scope follow-ups
     to `TODO.md` (or `docs/MANUAL_CHECKS.md` if manual-only), respecting
     `docs/DECISIONS.md`.
   - *Parallel mode (`maxConcurrent > 1`):* **Do NOT edit `TODO.md` or
     `docs/MANUAL_CHECKS.md`** (the orchestrator updates them centrally to
     prevent merge conflicts). Include `Implements TODO: <Exact Item Title>` at
     the top of the PR body, and list any verified out-of-scope follow-ups
     under `## Follow-up TODO Proposals` in the PR body and final message.
5. Clean up heavy temporary build directories (`<BUILD_DIRS>`) after checks
   pass if appropriate.
6. Commit cleanly, push, and open the PR (`pull_request_create` or
   `gh pr create`). Do **not** watch or merge the PR yourself.

Your final line MUST be:
`PR <full URL>, head <SHA>, checks and reviews <state>`
```
