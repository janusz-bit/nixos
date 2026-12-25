---
name: full-send
description: Complete a change end-to-end unattended through proof, PR, CI verification, and merge. Trigger when the user explicitly says "full send" or "full-send".
---

# Full Send

Adapted from `t3dotgg/tstack` (MIT) for solo repositories with and without GitHub Actions CI.

Complete the task end-to-end unattended, from current state to a merged PR. Only assume merge autonomy when the user explicitly says "full send".

## Permissions and hard boundaries

**Granted by "full send":**
- Commit, rebase onto `origin/<default-branch>`, and `--force-with-lease` on this task's feature branch.
- Run direct verification without asking first (linters, unit/E2E tests, browser preview, Android emulator via `device_open`, local app checks), overriding ask-first test prompts.
- Merge the PR once the merge gate passes.

**Never overridden (hard repository guardrails):**
- Respect `AGENTS.md` / `CLAUDE.md` and `docs/DECISIONS.md` at all times.
- Never activate NixOS configurations (`nixos-rebuild switch`/`boot`/`test`, `update*`) or run release/deploy scripts (such as `scripts/release.sh`).
- Never commit directly in a shared main checkout when working in a worktree, never use `git stash`, and never edit files owned by active sibling threads or `TODO.md` when parallel `todo-orchestrator` mode reserves it for the orchestrator.
- Stop and ask before a local build that compiles CUDA or a Linux kernel from scratch unless already authorized.

## Steps

1. **Finish the change:** Create a feature branch if currently on the default branch (`main` or `master`). Make the smallest clean change that solves the goal.
2. **Prove it:** Verify every change directly (before/after reproduction, repository linters/eval/tests, or live UI/app verification). Remove temporary repro scripts or disposable tests unless they clear the repository's testing bar. While editing, run only the tests of the changed files or crate; run the full gate once, on the commit you push, and after a rebase or a review fix leave it to the PR's CI when CI runs the same gate.
3. **Open the PR:** Rebase onto the latest `origin/<default-branch>` and open a real PR (not a draft) following `file-pr`.
4. **Clear the verification gate:**
   - **Repositories with CI (e.g. `brulion`):** Follow `babysit-pr` (`watch_pull_request(until: "checks")`) until all required checks pass on the latest `headSha`. Rerun CI infra cancellations via `ci_rerun`; fix and locally prove real failures; rebase if parallel merges leave the branch `BEHIND` or `DIRTY`.
   - **Repositories without remote CI (e.g. `nixos`):** Run every required local verification step defined in `AGENTS.md` (lint, host evaluations, generated-config inspection, local build/closure diff when applicable) and confirm the PR is clean and mergeable on GitHub. Do not stall waiting for nonexistent checks or review bots.
5. **Merge:** When the merge gate passes, merge via the repository's normal method (`pull_request_merge` with `expectedHeadSha`, or `gh pr merge --squash --match-head-commit <sha> --delete-branch` / repo default — never `--admin`). If auto-merge or a merge queue is active, wait until GitHub reports the PR as merged. Clean up heavy build directories in disposable worktrees if applicable.
6. **Report:** Reply concisely in the user's language with the clickable PR link, merge commit SHA, direct proof, key decisions made, and any manual follow-up needed on the host (for example, running `update-local` on NixOS).

## Merge gate

All true on the latest `headSha`:
- Direct proof covers every behavior change in the diff.
- All required CI checks (if the repo has CI) and required local checks are green.
- Any active human reviews or bot findings on the latest push are resolved (do not wait for bots the repo does not run).
- Branch is up to date with `origin/<default-branch>` and cleanly mergeable (`BEHIND` or `DIRTY` means rebase and re-verify).

## When blocked

If blocked (cannot prove the change, merge gate cannot pass, ambiguous goal, obsolete PR, or a required action crosses a hard guardrail such as a local kernel/CUDA build or destructive data operation), call `unwatch_pull_request` if watching and ask the user concisely with the clickable PR link, exact blocker, and options (recommendation first).
