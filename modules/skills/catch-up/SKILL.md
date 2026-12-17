---
name: catch-up
description: Get back into flow on an old or interrupted thread, or rebase and modernize a stale PR or branch. Trigger when the user says "catch up", "catch me up", "modernize", "rebase this old PR", "ogarnij ten wątek", or "odśwież stary PR".
---

# Catch Up and Modernize

Adapted from `t3dotgg/tstack` (`catch-up` + `modernize`, MIT) for multi-machine T3 Code workflows (`nixos` laptop, `raspberry-pi-4`, mobile) and parallel `todo-orchestrator` repositories.

Modernize the idea, not just the git branch. A clean rebase does not prove old work still belongs.

## Modes and permissions

- **Thread catch-up** (user asked to "catch up" / "ogarnij ten wątek" on a thread): authorizes closing *this thread's own* obsolete PR/issue, rebasing with `--force-with-lease`, cleaning up task-started resources by handle, and settling the thread (`t3_thread_organize`) on DROP.
- **PR/branch modernize only** (user asked to "modernize" or rebase a specific PR without thread catch-up): authorizes rebasing and `--force-with-lease` against the pre-rebase head SHA only. **Never** close, merge, retarget, or settle without explicit permission.

Use a disposable worktree whenever the active checkout has uncommitted user edits; never use `git stash` and never discard user edits.

## 1. Check live state and conceptual drift

1. Run `git fetch origin` and identify the real default branch (`main` or `master`) and pre-rebase head SHA.
2. Inspect live GitHub state (PR/issue status, commits and merged/open PRs on the default branch since divergence) and `docs/DECISIONS.md` if present.
3. In T3 Code, check sibling project threads (`t3_thread_list`) and reachable linked environments (`t3_environment_links`, skipping unreachable machines unless required) to see whether `todo-orchestrator` or another thread on the other host already landed or superseded this work.
4. Check for **conceptual conflicts**, not just merge conflicts:
   - Was the PR already merged/closed or the problem already solved?
   - Did APIs, types, module boundaries, or schemas change?
   - Was touched code deleted, moved, or intentionally replaced in `docs/DECISIONS.md`?
   - Would landing this restore old behavior or create two ways to do the same thing?

Choose **DROP** (`CLOSE`) only when evidence is clear. Choose **CONTINUE** (`MODERNIZE` or `REWORK`) when the work is still needed or borderline.

## 2A. DROP / CLOSE — obsolete or superseded

- **In PR/branch modernize-only mode:** Lead with `CLOSE`, cite concrete evidence (commit/PR/decision), and stop without rebasing or closing.
- **In thread catch-up mode:**
  1. **Close:** Close this thread's own open PR(s) and obsolete issue(s) with a concise one-line reason (referencing the superseding PR/commit if any; check for secrets and prefix GitHub comments with a `[!NOTE]` model/user attribution header).
  2. **Clean up:** Stop task-started processes and temp resources strictly by recorded handle (task ID, PID after checking command line, temp branch/worktree) — never by port, process name, or wildcard. Leave shared data and dirty user worktree files untouched and note them. In T3 Code, call `unwatch_pull_request` if watching.
  3. **Settle:** If all close actions succeeded, call `t3_thread_organize` with `settle` as your last tool call, then post a brief receipt in the user's language. On any failure, report the blocker and leave the thread unsettled.

## 2B. CONTINUE — MODERNIZE or REWORK + 15-second ELI5

1. **Choose `MODERNIZE` vs `REWORK`:**
   - **REWORK:** The goal still holds, but a mechanical rebase keeps an outdated design. Stop before pushing and explain the smallest credible rewrite.
   - **MODERNIZE:** Goal and shape still fit. Rebase onto freshly fetched `origin/<default-branch>` (using a disposable worktree if the active one is dirty), resolve conflicts to preserve both intent and newer invariants, verify intent with `git range-diff`, run focused checks for the touched area, and push with `--force-with-lease` against the pre-rebase head SHA. If no PR exists yet, rebase a clean local branch and leave dirty edits untouched.
2. **Deliver a 15-second ELI5 summary** (leave the thread unsettled; reply in the user's language, scannable on mobile, no commit-log dump):
   - **What this is:** one sentence on the problem and why it still matters.
   - **Where it's at:** `MODERNIZE` or `REWORK` status, clickable PR/issue link, build/check/CI state.
   - **What's left:** 1–3 bullets on actual blockers or remaining work.
   - **Next step:** one concrete action or single decision, recommendation first.
