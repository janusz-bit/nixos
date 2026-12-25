---
name: todo-orchestrator
description: Autonomous recurring backlog orchestrator for any repository with a TODO.md. Use when the user asks you to act as an orchestrator that periodically (for example, hourly) checks project threads and open PRs, gathers verified proposals from other AI agents into TODO.md, executes backlog items sequentially or in parallel across multiple AI agents and models in isolated worktrees through PR and merge, and runs an infinite self-terminating loop that stops automatically once TODO.md is empty.
---

# todo-orchestrator: autonomous multi-agent TODO.md loop

Act as a disciplined engineering orchestrator that turns a repository's
`TODO.md` into an automated delivery pipeline across multiple AI agents and
models — either strictly sequential (`maxConcurrent = 1`) or parallel across
disjoint scopes (`maxConcurrent > 1`) — and stops cleanly once no work remains.

## Ground rules

1. **Self-terminating loop, never a runaway daemon.** Run on a recurring
   schedule (default **1 hour / `3600000` ms**, or the user's requested
   interval) and **delete the scheduled task** as soon as `## Backlog` in
   `TODO.md` has zero open items, no other project threads/subthreads are
   `running`/`waiting`, and no project PRs are open. Paused sections (such as
   `## Deferred Features`) never block loop termination.
2. **Convergence and strict follow-up triage (anti-Hydra).** After the Phase 1
   backlog lands, `## Backlog` must drain toward zero (`added < closed`), never
   grow indefinitely from recursive polish chains:
   - **P0/P1-only admission during execution:** Once the loop is running, only
     admit a harvested follow-up into `## Backlog` if it is a **code-verified
     high-severity defect** (crash, data loss/corruption, sync/concurrency race,
     security/privacy flaw, or broken build/CI/packaging). Do **not** add
     speculative enhancements, refactors, doc/i18n polish, or multi-generation
     nitpicks to `## Backlog` — omit them or park genuine future ideas under a
     paused `## Deferred Features` section.
   - **Harvest only after merge:** Collect worker `## Follow-up TODO Proposals`
     **only after the worker PR merges** (never from still-open PRs, where code
     may still change before merge). Exception: an unrelated CI/infra failure
     verified in code across >=2 PRs may be logged immediately.
   - **Deduplicate on harvest:** Before appending a new item, check existing
     `## Backlog` entries for overlapping files or root causes and merge into
     the existing entry instead of creating a duplicate.
3. **Bounded parallelism with disjoint write scopes and anti-starvation.**
   Control concurrency with an explicit `maxConcurrent` slot budget (active
   child workers + open orchestrator/child PRs):
   - Honor an explicit user request (for example, "po kolei" / "one at a time"
     -> `1`; "3 agentów naraz" -> `3`).
   - When unspecified, default to **`2`** (or `3` on a strong workstation) when
     multiple healthy models and disjoint backlog scopes exist, and **`1`** on
     resource-constrained hosts (low-RAM ARM boards) or tightly coupled repos.
   - Keep `**Scope:**` tags on every `## Backlog` item. Run items concurrently
     **only** when their write scopes (directories, modules, shared generated
     files, lockfiles, global i18n/CSS) are mutually disjoint and do not overlap
     any active project thread or open PR. Repo-wide refactors and overlapping
     items always serialize behind active work in that area.
   - **Top-of-backlog priority (no starvation):** Scan `## Backlog` strictly top
     to bottom; never skip an eligible top item for an easier item lower down.
     If a top item (`#1`–`#3`) stays blocked across >=2 consecutive dispatches
     because lower-priority items keep re-occupying a shared scope, **stop
     dispatching lower items into that conflicting scope** until the in-flight
     PR lands, then dispatch the starved top item next.
4. **Conflict-free `TODO.md` ownership, batched syncs, and safe edits.**
   - When `maxConcurrent = 1`: the single worker deletes its completed entry
     from `TODO.md` in the same PR.
   - When `maxConcurrent > 1`: **workers must NOT edit `TODO.md` or
     `docs/MANUAL_CHECKS.md`** (otherwise parallel PRs conflict on every
     merge). Instead, each worker includes `Implements TODO: <exact item
     title>` in its PR body and lists only verified out-of-scope **P0/P1
     defects** under `## Follow-up TODO Proposals`; the **orchestrator** alone
     updates `TODO.md`.
   - **Batch `TODO.md` syncs:** Drain and merge **all** currently green PRs in
     Step 2 before syncing `TODO.md`, landing **one** batched sync PR/commit per
     wave/cycle instead of a 1:1 sync PR after every single merge when multiple
     PRs are ready or landing together.
   - **Safe structural edits:** Anchor `TODO.md` edits strictly to full-line
     Markdown headings (`^## Backlog`, `^## Deferred ...`), **never** to inline
     backticked mentions in intro prose. Always inspect `git diff TODO.md`
     before committing/pushing to confirm intro prose, rules, section
     boundaries, and open-item counts are intact.
5. **Serial landing queue.** Workers implement and open PRs in parallel, but
   the orchestrator merges ready PRs **one at a time**, re-checking/rebasing
   remaining open PRs onto the updated `origin/<default-branch>` whenever a
   merge touches a dependency or causes a conflict.
6. **Never collide with external active work.** On every cycle, inspect all
   project threads (locally and on reachable linked T3 Code environments) plus
   open PRs. Never duplicate or touch areas owned by another active thread or
   open PR.
7. **Keep `TODO.md` 100% agent-executable.** Move checks that require physical
   devices, real third-party accounts, store submissions, code signing, or
   manual approvals into `docs/MANUAL_CHECKS.md` without losing content, so the
   automated backlog can genuinely reach zero items.
8. **Respect settled project decisions.** Read `AGENTS.md` / `CLAUDE.md` and
   `docs/DECISIONS.md` (if present) first. Never propose or execute dropped,
   paused, or rejected directions.
9. **Clean git, build, and release hygiene.** Work in isolated worktrees
   (`isolation: "worktree"` for delegated workers); never commit in the user's
   shared main checkout, never use `git stash`, respect host CPU/RAM build
   limits when sizing `maxConcurrent`, tell workers to prefix compiles and full
   test runs with `build-slot` where that command exists, and never run
   release/deploy scripts unless the user explicitly asks.
10. **Event-driven, never polling.** Never use shell `sleep` loops or
    `task_status` polling. Rely on child wakeups, `watch_pull_request`, and
    `schedule_task`.

Read [references/templates.md](./references/templates.md) for reusable
`TODO.md`, `AGENTS.md`/`CLAUDE.md`, `schedule_task`, and `delegate_task`
templates.

## Phase 1: Bootstrap (First Turn)

1. **Inspect repository and active work:**
   - Read `AGENTS.md` / `CLAUDE.md`, `docs/DECISIONS.md` (if present), and
     `TODO.md` (create it if absent). Identify the default branch (`main` /
     `master`), merge method (squash by default unless repo rules specify
     otherwise), test/lint gates, and forbidden commands (e.g., release scripts).
   - List active project threads via `t3_thread_list` (`includeSubagents: true`,
     `limit: 30`) and check reachable linked machines via
     `t3_environment_links` (skip offline machines unless the task explicitly
     requires them). Run `gh pr list --state open`. Note active branches/areas
     so you never collide with them.
   - Call `orchestrator_capabilities` once to inventory available providers and
     models, and choose `maxConcurrent` (stating it clearly to the user).
2. **Audit existing `TODO.md` and gather proposals from multiple AI agents:**
   - If the repository was just initialized with `todo-orchestrator-init`
     (a live-verified, scope-tagged `TODO.md`, `docs/MANUAL_CHECKS.md`,
     `docs/DECISIONS.md`, and multi-agent guide rules are already landed on
     `<default-branch>`), skip Steps 2–3 and go straight to Step 4.
   - Launch parallel read-only audit children (`delegate_task`, `mode: "async"`)
     across **distinct strong providers/models** (skipping disabled,
     rate-limited, or broken-credential models) with complementary scopes (for
     example, backend/infra/CI vs frontend/UI/UX/features).
   - Instruct each auditor to:
     - Verify existing `TODO.md` entries against live code (flag completed,
       stale, or obsolete entries).
     - Separate manual-only checks into `docs/MANUAL_CHECKS.md`.
     - Propose concrete, verified, non-duplicate backlog items citing exact
       files, **write scope** (paths/modules touched), acceptance criteria, and
       automated test plans, respecting `docs/DECISIONS.md`.
   - Place any user-requested items at the top of `## Backlog`.
3. **Land the clean backlog and multi-agent rules first:**
   - Once audits return, rewrite `TODO.md` with `## Rules for AI agents` and
     ordered, self-contained entries under `## Backlog`, each tagging its
     `**Scope:**` so parallel scheduling stays collision-free (see
     [references/templates.md](./references/templates.md)).
   - Preserve any moved manual checks verbatim in `docs/MANUAL_CHECKS.md`.
   - Add a concise, **mode-agnostic** pointer in `AGENTS.md` / `CLAUDE.md`
     pointing agents to `TODO.md` for the active concurrency/bug-fix mode,
     `TODO.md` ownership rules, and the P0/P1 follow-up bar (avoid hardcoding
     "sequentially" so mode changes never make the repo guide stale).
   - Open a bootstrap PR (`pull_request_create`), watch checks
     (`watch_pull_request(until: "checks")`), and merge once green so workers
     branch off the updated backlog.
4. **Create the recurring schedule with two-step ID embedding:**
   - Never call `list_scheduled_tasks` during a scheduled tick.
   - **Step A:** Call `schedule_task` with:
     - `bindToCurrentThread: true`
     - `freshSession: true` (keeps every tick clean and avoids context bloat)
     - `title`: `"Hourly <Project> TODO Orchestrator"` (match requested cadence)
     - `schedule`: `{ "type": "interval", "everyMs": 3600000 }` (or requested
       interval, minimum `60000`)
     - `prompt`: short placeholder noting the ID will be embedded immediately.
   - **Step B:** Immediately call
     `schedule_task(scheduledTaskId="<returned-id>", prompt="...")` with the
     full self-contained cycle prompt embedding the exact `scheduledTaskId`,
     thread ID, project ID, default branch, `maxConcurrent`, repo guardrails,
     active model rotation, and termination rule (template in
     [references/templates.md](./references/templates.md)).
5. **Fill initial slots right away:** Do not wait an hour after bootstrap
   merges — immediately dispatch up to `maxConcurrent` mutually disjoint
   backlog items across distinct healthy models and end the turn.

## Phase 2: Recurring Orchestration Cycle

Execute one idempotent cycle per scheduled tick (or child/PR wakeup):

### Step 1 — Sync git, map active slots, and inspect threads and open PRs

1. Run `git fetch origin <default-branch>` in your worktree.
2. Call `t3_thread_list` for the project (`includeSubagents: true`, `limit: 30`)
   and check reachable linked environments via `t3_environment_links`. Run
   `gh pr list --state open`.
3. Build the live state map:
   - **Occupied scopes and claimed items:** collect every `running`/`waiting`
     project thread/subthread and every open PR (matching `Implements TODO:
     <exact item title>` or branch/task metadata) so no item is ever started
     twice and no overlapping scope is dispatched.
   - **Active slot count:** count currently running/waiting orchestrator worker
     children plus open orchestrator/child PRs awaiting merge.
   - **Harvested proposals (merged only, P0/P1 bar):** read recently completed
     external project threads (`t3_thread_read`) and **merged** worker PR
     summaries (never still-open worker PRs, except for a code-verified
     cross-PR CI/infra flake). Keep only verified **P0/P1 defects** not yet
     covered in `## Backlog`, deduplicated against existing entries; omit
     cosmetic polish or park worthwhile non-bug ideas under a paused
     `## Deferred Features` section.

### Step 2 — Drain the serial landing queue for open orchestrator/child PRs

Inspect every open PR owned by the orchestrator or its child threads
(`pull_request_read` with `include: ["checks"]`, using `ci_logs` on failures):

1. **Merge all currently green PRs one by one:** for each PR whose required
   checks passed on its current `headSha` and that is cleanly mergeable:
   - Merge via `pull_request_merge` (`expectedHeadSha: <headSha>`, repo merge
     method) or `gh pr merge --squash --match-head-commit <sha> --delete-branch`.
   - Call `unwatch_pull_request`, record its completed `TODO.md` item title and
     any verified P0/P1 `## Follow-up TODO Proposals` for Step 3 (in parallel
     mode), clean up heavy build directories in that worktree if applicable, and
     run `git fetch origin <default-branch>`.
   - Re-check mergeability of any remaining open PRs and finish draining every
     other green PR in this pass before running Step 3 so `TODO.md` updates are
     batched cleanly.
2. **Rebase conflicted/stale PRs:** if an earlier merge left another open child
   PR behind/conflicted or invalidated required checks, rebase/update that
   branch onto `origin/<default-branch>` (resolve trivial conflicts directly or
   delegate a focused rebase/fix on that branch), push, and call
   `watch_pull_request(until: "checks")`.
3. **Fix failed PRs and handle infra flakes without blocking green ones:**
   inspect `ci_logs`. If a job was cancelled by CI infrastructure (for example,
   hosted runner unavailability / `not acquired by Runner`), rerun it via
   `ci_rerun` without blaming the PR. If the same unrelated test flake hits >=2
   PRs, log it once as a top P1 item in `## Backlog` and fix it directly rather
   than endlessly rerunning. For real PR failures, fix small issues directly or
   delegate a focused fix on that branch, push, and ensure `link_pull_request` +
   `watch_pull_request(until: "checks")`.
4. **Watch pending PRs:** ensure every pending PR is linked and watched
   (`watch_pull_request(until: "checks")`). Recompute `activeSlots` after
   merges.

### Step 3 — Sync `TODO.md` (batched & verified) and check stop condition

1. Inspect `TODO.md` at `origin/<default-branch>`
   (`git show origin/<default-branch>:TODO.md`).
2. **Sync `TODO.md` (orchestrator-owned in parallel mode):**
   - If Step 2 merged parallel PRs whose completed entries still sit in
     `TODO.md`, or Step 1/2 harvested new verified **P0/P1** proposals
     (deduplicated, with `**Scope:**`, respecting `docs/DECISIONS.md`), land
     **one batched** `TODO.md` (and `docs/MANUAL_CHECKS.md` / guide if needed)
     sync PR/commit covering all merged PRs from this pass before dispatching
     new work. (In `maxConcurrent = 1` mode, small proposals may alternatively
     fold into the next single worker PR.)
   - **Verify structure before committing/pushing:** anchor edits strictly to
     full-line Markdown headings (`^## Backlog`, `^## Deferred ...`), never to
     inline backticked text in prose, and inspect `git diff TODO.md` to confirm
     the intro, rules, section boundaries, and open-item count are intact.
3. **Stop condition (empty `## Backlog`):** count open items under `## Backlog`
   only (paused sections such as `## Deferred Features` do not block stopping):
   - **0 open items under `## Backlog` AND no other project threads/subthreads
     `running`/`waiting` AND no open PRs:**
     1. Call `delete_scheduled_task({ scheduledTaskId: "<embedded-id>" })`.
     2. Post a concise final summary confirming `## Backlog` is empty and the
        orchestrator loop has stopped. End the turn.
   - **0 open items under `## Backlog`, BUT another project thread/subthread is
     `running`/`waiting` OR a PR is open:**
     - Keep the schedule active so the next cycle can settle the PR or harvest
       any newly added P0/P1 proposals; post a short status update and end the
       turn.

### Step 4 — Fill free worker slots with top-priority disjoint backlog items

1. Compute `freeSlots = maxConcurrent - activeSlots`. If `freeSlots <= 0`,
   report status and end the turn cleanly.
2. Scan `## Backlog` strictly top to bottom and select up to `freeSlots`
   unclaimed items whose write scopes are mutually disjoint from:
   - every currently active thread and open PR, AND
   - every other item already picked in this dispatch batch.
   - **Anti-starvation rule:** never bypass an eligible top item for an easier
     item lower down. If a top item (`#1`–`#3`) has been skipped across >=2
     consecutive dispatches due to scope overlap with lower items, reserve its
     conflicting scope (do not dispatch more lower-priority items touching that
     scope) so it runs immediately once the conflicting PR lands.
   If fewer than `freeSlots` safe disjoint items exist, dispatch only that safe
   subset — never force overlapping work.
3. Call `orchestrator_capabilities` once for the fresh session and assign
   **distinct healthy models/providers** across the batch (round-robin). If a
   provider hits a rate limit or expired-credential error, remove it from the
   scheduled prompt's rotation, note why to the user, and retry on a healthy
   model.
4. If your own worktree is clean, fast-forward/reset it onto
   `origin/<default-branch>` so every `delegate_task(..., isolation:
   "worktree")` branches cleanly off the latest default branch.
5. Launch each selected worker via `delegate_task` (`isolation: "worktree"`,
   `mode: "async"`, `role: "implementation"`, unique `clientRequestId` encoding
   the item slug) with a crisp, self-contained brief requiring:
   - Failing regression test first (when applicable) + full implementation +
     docs/i18n/generated files sync + the repo's checks, run as **Cheap
     verification** below says.
   - Staying strictly inside its assigned write scope (no opportunistic edits
     to unrelated modules owned by sibling workers).
   - **Mode-appropriate backlog hygiene (anti-Hydra):**
     - If `maxConcurrent = 1`: delete the completed item from `TODO.md` in the
       same PR and append only verified out-of-scope **P0/P1 defects** (with
       `**Scope:**`) to `TODO.md`.
     - If `maxConcurrent > 1`: **do NOT edit `TODO.md` or
       `docs/MANUAL_CHECKS.md`**; put `Implements TODO: <exact item title>` in
       the PR body and list only code-verified out-of-scope **P0/P1 defects**
       (with `**Scope:**`) under `## Follow-up TODO Proposals` — do not pad
       with cosmetic polish, refactors, or speculative enhancements.
   - Opening the PR (`pull_request_create` or `gh pr create`), **never**
     watching or merging from the child, cleaning heavy build artifacts after
     tests pass if appropriate, and ending with:
     `PR <full URL>, head <SHA>, checks and reviews <state>`.
   - **Cheap verification:** while editing, run only the tests of the changed
     files or crate (`vitest run <file>`, `cargo test -p <crate>`). Run the full
     gate **once**, on the commit that will be pushed. If the PR's CI runs the
     same gate, leave the full run after a rebase or a review fix to CI.
6. End your turn cleanly. As each child wakes this thread with its PR, call
   `link_pull_request` + `watch_pull_request(until: "checks")` and settle it in
   the serial landing queue once green.

## Phase 3: Mid-Run User Controls

- **Add urgent item:** Place the user's item (with its `**Scope:**`) at the top
  of `## Backlog` and sync `TODO.md` so the next free slot picks it up first.
- **Change concurrency (`maxConcurrent`):** Update `maxConcurrent` in the
  embedded `prompt` via `schedule_task(scheduledTaskId="...", prompt="...")`
  **and** update the active mode/ownership rules in `TODO.md` (and `AGENTS.md` /
  `CLAUDE.md` if it states a conflicting mode) in the next sync commit. If
  increasing, fill newly free disjoint slots immediately; if decreasing below
  the active count, let in-flight workers finish naturally unless the user
  explicitly asks to `task_cancel` extras.
- **Switch to bug-fix-only / drain mode:**
  1. Cancel newly launched pure-feature workers (`task_cancel`); let already
     open feature PRs finish unless the user asks to close them.
  2. Move non-bug feature, enhancement, optimization, and polish items verbatim
     under `## Deferred Features (paused — bug-fix-only mode)` (inspect each
     moved bullet so any real bug bundled inside a feature item is split out and
     kept under `## Backlog`).
  3. Update `TODO.md` header/rules, `AGENTS.md` / `CLAUDE.md` (if conflicting),
     and the embedded `schedule_task` prompt so `## Backlog` stays bug-fixes
     only, follow-up admission is restricted to P0/P1 defects (or frozen
     completely if requested), and the stop condition checks `## Backlog` alone.
- **Adjust model rotation** (e.g., "model X is back" or "skip model Y"): Update
  the embedded `prompt` via `schedule_task(scheduledTaskId="...", prompt="...")`
  and, when a newly available model returns, optionally launch a read-only
  proposal audit on it.
- **Consolidate an existing top-level thread as a subthread here** (T3 Code has
  no reparent API — preserve every line of work cleanly):
  1. Read the target thread (`t3_thread_read`) to get its goal, progress,
     worktree path, and branch.
  2. Stop its active run (`t3_thread_interrupt(threadId, stop: true, reason)`).
  3. In that worktree, commit all uncommitted changes into a WIP commit on its
     existing branch (never discard changes, never use `git stash`).
  4. Settle and archive the old thread (`t3_thread_organize` with `settle`,
     then `archive`).
  5. Launch a continuation child via `delegate_task` (`isolation: "shared"`,
     `mode: "async"`) explicitly bound to that existing worktree path, branch,
     WIP commit SHA, and remaining steps to finish tests and open the PR.
- **Pause or stop on request:** Pause with
  `schedule_task(scheduledTaskId="...", enabled: false)` or stop permanently
  with `delete_scheduled_task(scheduledTaskId="...")` (call `task_cancel` on
  in-flight children only if the user asked to abort running work).

## Phase 4: Reporting and Non-T3 Fallback

- **Status updates:** Write user-facing replies in the user's language (keeping
  repo edits, `TODO.md`, commits, and PRs in the repository's configured
  language). Cite threads by their verbatim `link` and files by absolute path.
  Summarize checked threads, new proposals, merged/open PRs, active workers
  (`activeSlots / maxConcurrent`, models, and scopes), next scheduled run, and
  remaining `TODO.md` count.
- **Outside T3 Code (no `schedule_task` / `delegate_task`):** Use the harness's
  native recurring scheduler (e.g. Antigravity `schedule` cron or Claude Code
  `ScheduleWakeup`) instead of shell `sleep`, and native subagents in separate
  `git worktree add` checkouts, preserving the same disjoint-scope parallelism,
  serial landing queue, orchestrator-owned `TODO.md` sync, and empty-backlog
  self-termination rules.
