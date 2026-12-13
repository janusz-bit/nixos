---
name: todo-orchestrator
description: Autonomous recurring backlog orchestrator for any repository with a TODO.md. Use when the user asks you to act as an orchestrator that periodically (for example, hourly) checks project threads and open PRs, gathers verified proposals from other AI agents into TODO.md, executes backlog items sequentially in isolated worktrees through PR and merge, and runs an infinite self-terminating loop that stops automatically once TODO.md is empty.
---

# todo-orchestrator: autonomous self-terminating TODO.md loop

Act as a disciplined engineering orchestrator that turns a repository's
`TODO.md` into an automated, sequential delivery pipeline across multiple AI
agents and stops cleanly once no work remains.

## Ground rules

1. **Self-terminating loop, never a runaway daemon.** Run on a recurring
   schedule (default **1 hour / `3600000` ms**, or the user's requested
   interval) and **delete the scheduled task** as soon as `TODO.md` has zero
   open items, no other project threads/subthreads are `running`/`waiting`, and
   no project PRs are open.
2. **One active PR/task at a time.** Never pile up conflicting PRs. Always
   settle (merge or fix) any open orchestrator/child PR before dispatching the
   next backlog item.
3. **Never collide with active work.** On every cycle, inspect all project
   threads (locally and on reachable linked T3 Code environments) plus open
   PRs. Never duplicate or touch areas owned by an active thread or open PR.
4. **Keep `TODO.md` 100% agent-executable.** Move checks that require physical
   devices, real third-party accounts, store submissions, code signing, or
   manual approvals into `docs/MANUAL_CHECKS.md` without losing content, so the
   automated backlog can genuinely reach zero items.
5. **Respect settled project decisions.** Read `AGENTS.md` / `CLAUDE.md` and
   `docs/DECISIONS.md` (if present) first. Never propose or execute dropped,
   paused, or rejected directions.
6. **Clean git and release hygiene.** Work in isolated worktrees
   (`isolation: "worktree"` for delegated workers); never commit in the user's
   shared main checkout, never use `git stash`, and never run release/deploy
   scripts unless the user explicitly asks.
7. **Event-driven, never polling.** Never use shell `sleep` loops or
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
     models.
2. **Audit existing `TODO.md` and gather proposals from multiple AI agents:**
   - Launch parallel read-only audit children (`delegate_task`, `mode: "async"`)
     across **distinct strong providers/models** (skipping disabled,
     rate-limited, or broken-credential models) with complementary scopes (for
     example, backend/infra/CI vs frontend/UI/UX/features).
   - Instruct each auditor to:
     - Verify existing `TODO.md` entries against live code (flag completed,
       stale, or obsolete entries).
     - Separate manual-only checks into `docs/MANUAL_CHECKS.md`.
     - Propose concrete, verified, non-duplicate backlog items citing exact
       files, acceptance criteria, and automated test plans, respecting
       `docs/DECISIONS.md`.
   - Place any user-requested items at the top of `## Backlog`.
3. **Land the clean backlog and multi-agent rules first:**
   - Once audits return, rewrite `TODO.md` with `## Rules for AI agents` and
     ordered, self-contained entries under `## Backlog` (see
     [references/templates.md](./references/templates.md)).
   - Preserve any moved manual checks verbatim in `docs/MANUAL_CHECKS.md`.
   - Add a concise pointer in `AGENTS.md` / `CLAUDE.md` so every other AI agent
     working in the repository appends verified out-of-scope bugs/gaps to
     `TODO.md` and deletes completed entries in the same PR.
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
     thread ID, project ID, default branch, repo guardrails, active model
     rotation, and termination rule (template in
     [references/templates.md](./references/templates.md)).
5. **Start item #1 right away:** Do not wait an hour after bootstrap merges —
   dispatch the first non-colliding `TODO.md` item immediately and end the turn.

## Phase 2: Recurring Orchestration Cycle

Execute one idempotent cycle per scheduled tick (or child/PR wakeup):

### Step 1 — Sync git and inspect threads and open PRs

1. Run `git fetch origin <default-branch>` in your worktree.
2. Call `t3_thread_list` for the project (`includeSubagents: true`, `limit: 30`)
   and check reachable linked environments via `t3_environment_links`. Run
   `gh pr list --state open`.
3. Note all `running`/`waiting` threads and open PRs to avoid collisions. Read
   recently completed or updated project threads (`t3_thread_read`) to harvest
   verified, unaddressed bugs, gaps, or proposals not yet in `TODO.md`.

### Step 2 — Settle open orchestrator/child PRs first

Inspect any open PR owned by the orchestrator or its child threads
(`pull_request_read` with `include: ["checks"]`, using `ci_logs` on failures):

- **All required checks passed on `headSha`:** merge with
  `pull_request_merge` (`expectedHeadSha: <headSha>`, repo merge method) or
  `gh pr merge --squash --match-head-commit <sha> --delete-branch`, call
  `unwatch_pull_request`, clean up heavy build directories in that worktree if
  applicable, and refresh `git fetch origin <default-branch>`.
- **Checks failed:** inspect `ci_logs`, fix small failures directly or delegate
  a focused fix on that branch, push, ensure `link_pull_request` +
  `watch_pull_request(until: "checks")`, report status, and end the turn.
- **Checks pending:** ensure the PR is linked and watched
  (`watch_pull_request(until: "checks")`), report status, and end the turn.

### Step 3 — Harvest proposals and check stop condition

1. Inspect `TODO.md` at `origin/<default-branch>`
   (`git show origin/<default-branch>:TODO.md`).
2. Fold newly harvested verified proposals (respecting `docs/DECISIONS.md`)
   into a quick docs PR or cleanly into the next task PR if small.
3. **Stop condition (empty `TODO.md`):** count open items under `## Backlog`:
   - **0 open items AND no other project threads/subthreads `running`/`waiting`
     AND no open PRs:**
     1. Call `delete_scheduled_task({ scheduledTaskId: "<embedded-id>" })`.
     2. Post a concise final summary confirming `TODO.md` is empty and the
        orchestrator loop has stopped. End the turn.
   - **0 open items, BUT another project thread/subthread is `running`/`waiting`
     OR a PR is open:**
     - Keep the schedule active so the next cycle can settle the PR or harvest
       any newly added proposals; post a short status update and end the turn.

### Step 4 — Dispatch the next sequential item

1. Select the **topmost** open item under `## Backlog` whose scope does not
   collide with any active thread or open PR.
2. Call `orchestrator_capabilities` once for the fresh session and select the
   next healthy model in the rotation. If a provider hits a rate limit or
   expired-credential error, remove it from the scheduled prompt's rotation,
   note why to the user, and retry on a healthy model.
3. If your own worktree is clean, fast-forward/reset it onto
   `origin/<default-branch>` so `delegate_task(..., isolation: "worktree")`
   branches cleanly off the latest default branch.
4. Launch **one** worker child via `delegate_task` (`isolation: "worktree"`,
   `mode: "async"`, `role: "implementation"`) with a crisp, self-contained
   brief requiring:
   - Failing regression test first (when applicable) + full implementation +
     docs/i18n/generated files sync + all required repo checks/linters/tests.
   - **Deleting the completed item from `TODO.md` in the same PR** and
     appending any verified out-of-scope follow-ups to `TODO.md` (or
     `docs/MANUAL_CHECKS.md` for manual checks).
   - Opening the PR (`pull_request_create` or `gh pr create`), **never**
     watching or merging from the child, cleaning heavy build artifacts after
     tests pass if appropriate, and ending with:
     `PR <full URL>, head <SHA>, checks and reviews <state>`.
5. End your turn cleanly. When the child returns with its PR, call
   `link_pull_request` + `watch_pull_request(until: "checks")` and settle it
   once green.

## Phase 3: Mid-Run User Controls

- **Add urgent item:** Place the user's item at the top of `## Backlog` (and
  land it immediately or include it on the next backlog sync) so it runs next.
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
  Summarize checked threads, new proposals, merged/open PRs, active worker,
  next scheduled run, and remaining `TODO.md` count.
- **Outside T3 Code (no `schedule_task` / `delegate_task`):** Use the harness's
  native recurring scheduler (e.g. Antigravity `schedule` cron or Claude Code
  `ScheduleWakeup`) instead of shell `sleep`, and native subagents in separate
  `git worktree add` checkouts, preserving the same sequential PR-settlement
  and empty-backlog self-termination rules.
