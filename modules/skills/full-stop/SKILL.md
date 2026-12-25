---
name: full-stop
description: Complete a change end-to-end until the PR is verified and ready for the user to merge, without merging. Trigger when the user says "full stop" or "full-stop" (even as a closing "Full stop.").
---

# Full Stop

Adapted from `t3dotgg/tstack` (MIT) for solo repositories with and without GitHub Actions CI.

Complete the task end-to-end until the PR is verified, green, and ready for the user to merge. **Never merge it.** Ideal for NixOS configuration PRs before `update-local` or sensitive application changes.

## Permissions and guardrails

- You may commit, rebase onto `origin/<default-branch>`, and `--force-with-lease` on this task's feature branch.
- You may run direct verification and tests without asking first (linters, unit/E2E tests, browser preview, Android emulator via `device_open`, local app checks), while still respecting hard repository guardrails from `AGENTS.md` / `CLAUDE.md` and `docs/DECISIONS.md` (no NixOS activation, no release scripts, stop before expensive local CUDA/kernel builds).
- **Never merge**, enable auto-merge, enter a merge queue, push to the default branch, or delegate merging. Disable existing auto-merge and leave any merge queue before starting and before each push.

## Steps

1. **Finish the change:** Create a feature branch if currently on the default branch (`main` or `master`). Make the smallest clean change that solves the goal.
2. **Prove it:** Verify every change directly (before/after reproduction, repository checks, or live UI/app run). Remove temporary repro tests unless they clear the repository's testing bar. While editing, run only the tests of the changed files or crate; run the full gate once, on the commit you push, and after a rebase or a review fix leave it to the PR's CI when CI runs the same gate.
3. **Open the PR:** Rebase onto the latest `origin/<default-branch>` and open a real PR (not a draft) following `file-pr`.
4. **Clear the verification gate:**
   - **Repositories with CI:** Follow `babysit-pr` (`watch_pull_request(until: "checks")`) until required checks pass on the latest `headSha`. Handle CI infra flakes via `ci_rerun` and prove any fixes before pushing.
   - **Repositories without remote CI (e.g. `nixos`):** Complete all required local verification checks from `AGENTS.md` and verify mergeability on GitHub without waiting on nonexistent checks or bots.
5. **Stop at the gate:** Confirm on live GitHub that the PR is open, up to date with `origin/<default-branch>`, cleanly mergeable, not draft/`WIP:`, auto-merge is off, required checks are green, and any review feedback is resolved. Call `unwatch_pull_request` and hand off.

## WIP on pushback

If the PR is open and the user pushes back in any way (disagrees, questions the diff, or requests changes), mark it WIP immediately before investigating or editing:

1. Convert to draft (`gh pr ready --undo`) and prefix the title with `WIP:`.
2. Confirm auto-merge is off and the PR is not in a merge queue. (If already merged or closed, stop and report immediately.)
3. Keep draft + `WIP:` while iterating or if handing back unresolved. Once fixed, verified, and pushed, remove `WIP:` and mark ready (`gh pr ready`) so CI runs before stopping at the gate.

## Handoff and blockers

Reply concisely in the user's language with:
- Clickable PR link and current `headSha`
- Readiness state (`ready` / `waiting` / `blocked`)
- Direct proof and verification results
- Any risks or manual follow-up (e.g. `update-local`)
- Explicit confirmation that the PR is **open, unmerged**, and whether it is draft/`WIP:`

If blocked (cannot prove, ambiguous goal, obsolete PR, or out-of-scope guardrail), call `unwatch_pull_request` and ask the user concisely with concrete options (recommendation first).
