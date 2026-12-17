---
name: babysit-pr
description: Monitor a pull request through CI checks, base-branch drift, and any reviews until green or ready. Use when the user asks to monitor, watch, or babysit a PR ("babysit", "watch PR", "pilnuj PR").
---

# Babysit PR

Adapted from `t3dotgg/tstack` (MIT) for T3 Code event-driven watches and solo/CI-heavy repositories.

## Waiting (event-driven, never polling)

Never write a `sleep` loop or custom polling script. Use one watcher per PR:

- **In T3 Code:** Inspect current checks and comments first (`pull_request_read`). Ensure the PR is linked (`link_pull_request`), call `watch_pull_request` (use `until: "checks"` on solo repos without human reviewers, or the default when reviews are expected), and end your turn. Call `unwatch_pull_request` before handing off, blocking, or asking the user a question.
- **Outside T3 Code:** Use `gh pr checks <pr> --watch --fail-fast` for CI checks, or `gh event listen --resource <pr-url> --event com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1` when waiting on review or state changes.

If a wakeup requires no action (checks still running, nothing new to fix), end your turn silently rather than posting "still waiting".

If GitHub GraphQL rate limits fail, check `gh api rate_limit --jq .resources.graphql` and read status through REST endpoints (`gh api repos/<owner>/<repo>/pulls/<n>` and `gh api repos/<owner>/<repo>/commits/<sha>/check-runs`).

## Handling CI failures and flakes

- Act only on checks and comments newer than the latest push (`headSha`).
- Inspect failed jobs via `ci_logs` (or `gh run view <id> --log-failed`).
- Separate **CI infrastructure cancellations** (for example, runner unavailability or `not acquired by Runner`) from PR regressions: rerun infra cancellations via `ci_rerun` (or `gh run rerun --failed`) without blaming or altering the PR.
- For real regressions caused by the PR, make the smallest fix, prove it locally before pushing, push, and re-watch. Keep permanent tests only when they clear the repository's testing bar.
- If review or CI fixes start growing the PR meaningfully beyond its original scope, stop, unwatch, and check with the user.

## Reviews and comments (when present)

- Do **not** wait for external review bots (CodeRabbit, Macroscope, Greptile) unless the repository explicitly configures them as required checks.
- If human reviewers or active bots leave findings, verify every claim against the live code before editing.
- Dismiss false positives or out-of-scope nits concisely with code/output evidence, then resolve the thread. Before posting any GitHub comment on the user's behalf, scrub secrets/private details and prefix it with:
  ```md
  > [!NOTE]
  > **<model> responding on behalf of <user>**

  Direct, evidence-first comment here.
  ```

## Base branch drift and handoff

- Always run `git fetch origin` and check the real default branch (`main` or `master`) before declaring a PR ready or merging (`watch_pull_request` alerts on merge conflicts, not `BEHIND`).
- Rebase onto `origin/<default-branch>` if the PR is `BEHIND`, `DIRTY`, or if newly merged commits (for example, from parallel `todo-orchestrator` workers) touch files in this PR, then re-verify and push with `--force-with-lease`.
- If another merged PR makes this one obsolete, call `unwatch_pull_request`, report the evidence, and ask before closing unless closure was already authorized.
- Merge only if explicitly requested (for example via `full-send`). Otherwise call `unwatch_pull_request` and report the clickable PR link, head SHA, and check status.
