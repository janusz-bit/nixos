# todo-orchestrator Templates

Adapt these templates to the target repository's language, branch name, build
commands, concurrency budget (`maxConcurrent`), and conventions during Phase 1
and Phase 2 of `todo-orchestrator`.

## 1. `TODO.md` Structure

```markdown
# To do

Actionable engineering backlog for <Project>. Items under `## Backlog` are
processed by the recurring orchestrator loop (sequentially or in parallel across
disjoint write scopes) until `## Backlog` has no open items left.

## Rules for AI agents

- **Follow-up bar (keep the backlog converging):** During an active orchestrator
  loop, only propose verified out-of-scope **P0/P1 defects** (crash, data
  loss/corruption, sync/concurrency race, security/privacy flaw, or broken
  build/CI/packaging) for `## Backlog` — always with `**Scope:**`, `file:line`,
  acceptance criteria, automated tests, and source attribution. Do not pad
  `## Backlog` with cosmetic polish, refactors, or speculative enhancements
  (park genuine future ideas in a paused `## Deferred Features` section when
  applicable). Deduplicate against existing entries before adding.
- **Respect settled decisions:** Read `docs/DECISIONS.md` (and `AGENTS.md` /
  `CLAUDE.md`) first. Never propose dropped, paused, or rejected directions.
- **Keep this list 100% agent-executable:** Put physical-device checks,
  real-account checks, code signing, and store submissions in
  `docs/MANUAL_CHECKS.md` instead.
- **Done means verified and merged:** In single-worker mode (`maxConcurrent = 1`),
  delete the completed entry in the same PR. In parallel-worker mode
  (`maxConcurrent > 1`), do **not** edit `TODO.md` or `docs/MANUAL_CHECKS.md`;
  include `Implements TODO: <exact item title>` and (only for verified P0/P1
  defects) `## Follow-up TODO Proposals` in the PR body so the orchestrator
  updates `TODO.md` centrally in batches after PRs merge.

## Backlog

- **<Short imperative task title>** *(proposed by <source>, YYYY-MM-DD)*
  - **Scope:** `<directories, crates, modules, or shared generated files touched>`
  - **Problem:** Concrete symptom or gap with exact `path/to/file.ext:line`
    references.
  - **Done when:** Observable acceptance criteria.
  - **Tests:** Exact automated tests/checks verifying the fix or feature.

<!-- Optional when switching to bug-fix-only / drain mode:
## Deferred Features (paused — bug-fix-only mode)

Feature, enhancement, and non-bug polish items paused while `## Backlog` drains
to zero. Does not block loop termination.
-->
```

## 2. `AGENTS.md` / `CLAUDE.md` Pointer Snippet

Add under the repository map or workflow section (keep it mode-agnostic so
concurrency or bug-fix-only switches in `TODO.md` never make this guide stale):

```markdown
- `TODO.md` — live, agent-executable engineering backlog worked through by the
  recurring orchestrator loop until `## Backlog` is empty. Read `TODO.md`
  ("Rules for AI agents") for the active mode (sequential vs parallel, full vs
  bug-fix-only) and ownership rules. During active loops, only report verified
  out-of-scope P0/P1 defects (with `**Scope:**`, `file:line`, acceptance
  criteria, and test plan; respect `docs/DECISIONS.md`) — never edit `TODO.md`
  from a parallel worker PR.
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
Active mode: `<FULL_BACKLOG | BUG_FIX_ONLY>` (follow-up admission bar:
**code-verified P0/P1 defects only** — never add cosmetic polish, refactors, or
speculative enhancements to `## Backlog`).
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
   - Recently finished external project threads (`t3_thread_read`) and
     **merged** worker PR summaries (never still-open worker PRs, except for
     verified cross-PR CI/infra blockers) — collect only code-verified
     **P0/P1 defects**, deduplicated against `## Backlog` (respect
     `docs/DECISIONS.md`; route manual-only checks to `docs/MANUAL_CHECKS.md`).

### Step 2 — Drain the serial landing queue for open orchestrator/child PRs
- Inspect every open PR from the orchestrator or a child subthread
  (`pull_request_read` with `include: ["checks"]`, `ci_logs` on failures):
  1. **Merge ALL currently green PRs one by one:** when all required checks
     passed on `headSha` and the PR is mergeable, merge with `pull_request_merge`
     (`expectedHeadSha: <headSha>`, method `<MERGE_METHOD>`) or
     `gh pr merge --squash --match-head-commit <sha> --delete-branch`, call
     `unwatch_pull_request`, note its completed `TODO.md` item title and any
     verified P0/P1 follow-up defects, clean up heavy build directories
     (`<BUILD_DIRS>`) in its worktree, and run `git fetch origin <DEFAULT_BRANCH>`.
     Re-check mergeability of remaining open PRs and drain every green PR in
     this pass before Step 3 so `TODO.md` syncs are batched.
  2. **Rebase conflicted/stale PRs:** if a merge left another open child PR
     behind/conflicted or invalidated checks, rebase/update it onto
     `origin/<DEFAULT_BRANCH>` (fix trivial conflicts directly or delegate a
     focused fix on that branch), push, and `watch_pull_request(until: "checks")`.
  3. **Fix failed PRs and handle infra flakes without blocking green ones:**
     inspect `ci_logs`. Rerun CI infrastructure cancellations (e.g., hosted
     runner unavailable) via `ci_rerun`; if the same unrelated test flake hits
     >=2 PRs, log it once as a top P1 item in `## Backlog`. For real PR
     failures, fix small issues directly or delegate a focused fix on that
     branch, push, call `link_pull_request` + `watch_pull_request(until: "checks")`.
  4. **Watch pending PRs:** ensure each is linked and watched
     (`watch_pull_request(until: "checks")`). Recompute `activeSlots`.

### Step 3 — Sync `TODO.md` (batched & verified) & check stop condition
1. Inspect `TODO.md` at `origin/<DEFAULT_BRANCH>`
   (`git show origin/<DEFAULT_BRANCH>:TODO.md`).
2. If Step 2 merged parallel PRs whose completed items still remain in
   `TODO.md`, or Step 1/2 harvested new code-verified **P0/P1** defects
   (deduplicated, with `**Scope:**`), land **one batched** `TODO.md` (and
   `docs/MANUAL_CHECKS.md` if needed) sync PR/commit covering the whole pass
   before dispatching new workers. Anchor edits strictly to full-line Markdown
   headings (`^## Backlog` / `^## Deferred ...`), never inline backticked text
   in prose, and verify `git diff TODO.md` before pushing.
3. **STOP CONDITION (empty `## Backlog`):** count open items under `## Backlog`
   only (paused sections such as `## Deferred Features` do not block stopping):
   - If **0 open items remain under `## Backlog`** AND **no other project
     threads/subthreads are `running`/`waiting`** AND **no PRs are open**:
     - Call `delete_scheduled_task({ scheduledTaskId: "<SCHEDULED_TASK_ID>" })`.
     - Post a final summary confirming `## Backlog` is empty and the
       orchestrator loop has stopped. End your turn.
   - If **0 open items remain under `## Backlog`**, BUT another project
     thread/subthread is still `running`/`waiting` (or a PR is open):
     - Keep the schedule active for the next cycle; post a concise status note
       and end your turn.

### Step 4 — Fill free worker slots with top-priority disjoint `TODO.md` items
1. Compute `freeSlots = <MAX_CONCURRENT> - activeSlots`. If `freeSlots <= 0`,
   post a concise status update and end your turn.
2. Scan `## Backlog` strictly top to bottom and select up to `freeSlots`
   unclaimed items whose write scopes are mutually disjoint from all occupied
   scopes AND from each other. Never skip an eligible top item for an easier
   item lower down; if a top item (`#1`–`#3`) has been blocked across >=2
   dispatches by lower items reusing a shared scope, reserve that scope instead
   of refilling it with lower-priority work. Never dispatch overlapping modules
   or repo-wide refactors in parallel.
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
   `Implements TODO: <exact item title>` + only code-verified out-of-scope
   **P0/P1 defects** under `## Follow-up TODO Proposals` in the PR body),
   opening the PR without watching/merging, and ending with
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
3. While editing, run only the tests of the changed files or crate. Run the full
   gate once, on the commit you push: `<CHECK_COMMANDS>`. If the PR's CI runs the
   same gate, leave the full run after a rebase or a review fix to CI.
4. **Backlog hygiene (keep the branch matching active concurrency mode):**
   - *Sequential mode (`maxConcurrent = 1`):* Delete this completed item from
     `TODO.md` in the same PR, and append only code-verified out-of-scope
     **P0/P1 defects** (with `**Scope:**`) to `TODO.md` (or
     `docs/MANUAL_CHECKS.md` if manual-only), respecting `docs/DECISIONS.md`.
   - *Parallel mode (`maxConcurrent > 1`):* **Do NOT edit `TODO.md` or
     `docs/MANUAL_CHECKS.md`** (the orchestrator updates them centrally to
     prevent merge conflicts). Include `Implements TODO: <Exact Item Title>` at
     the top of the PR body. Under `## Follow-up TODO Proposals` in the PR body
     and final message, report **only** code-verified out-of-scope **P0/P1
     defects** (crash, data loss, sync/concurrency race, security/privacy flaw,
     or broken build/CI/packaging) with `**Scope:**` and `file:line` — do NOT
     add cosmetic polish, refactors, doc tweaks, or speculative enhancements.
5. Prefix compiles and full test runs with `build-slot` where that command
   exists, in the background. Clean up heavy temporary build directories
   (`<BUILD_DIRS>`) after checks pass if appropriate.
6. Commit cleanly, push, and open the PR (`pull_request_create` or
   `gh pr create`). Do **not** watch or merge the PR yourself.

Your final line MUST be:
`PR <full URL>, head <SHA>, checks and reviews <state>`
```
