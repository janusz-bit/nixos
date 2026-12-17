---
name: council
description: Multi-model parallel code review and audit loop across available flagship models until consensus or target score. Trigger when the user says "council", "council N", or "rada modeli".
---

# Council

Adapted from `t3dotgg/tstack` (MIT) to dynamically match the active T3 Code providers on laptop and RPi (without assuming disabled providers such as `codex` / GPT Sol).

## Before auditing

1. Address known issues, fix obvious breaks, and run the relevant checks for the touched area (skip fixes to code being replaced).
2. Identify the exact review scope: `git status --short` and the base commit (`git merge-base HEAD origin/<default-branch>` after `git fetch origin`, or `HEAD` for uncommitted work only).

## Selecting delegates

Call `orchestrator_capabilities` once to inspect actually enabled, healthy providers (never attempt disabled providers such as `codex` unless enabled, and skip rate-limited or uncredited providers such as paused `opencode` models).

- If the user names specific models, honor them (or report clearly if an explicitly named model is unavailable — never substitute silently).
- Otherwise, launch **2 to 3 read-only delegates in parallel** (`delegate_task` with `role: "review"`, `mode: "async"`) at high/xhigh reasoning effort:
  1. Pick 1 flagship model per enabled healthy provider first (for example, `claudeAgent/claude-opus-5-5` + `antigravity/gemini-4-neon`, plus a healthy 3rd provider if available).
  2. When only two providers are active and healthy (typical when `codex` is disabled and `opencode` has no active credits), add a third distinct flagship model family from the active providers (such as `claudeAgent/claude-fable-5-2` or `antigravity/gemini-4-hydrogen`) for a 3-seat council — or use 2 cross-provider delegates when the user asks for a fast/lean review.

## Review brief

Send every delegate a concise, read-only brief:

```text
Review only. Do not edit, commit, push, comment on PRs, or start subagents.
Repo: <abs path>
Base: <sha> (inspect with `git diff <base> [-- <paths>]`, plus untracked files in `git status --short`)
Intent: <1-2 sentences>
Out of scope: <scope>
Checks: <results; note missing or pre-failing>

Read surrounding code. Focus on real bugs, broken callers, security/privacy flaws, or mismatches with intent.
Skip style nits unless they hide a bug. Favor the smallest change.
Flag redundant code, unnecessary guards, or low-value tests (say whether to delete, trim, or fold).
Do not deduct points for missing permanent tests on narrow fixes or UI polish when direct proof is provided.

Give a score out of 10 (N/10) and list findings as:
VERDICT: APPROVE or CHANGES
SCORE: <X>/10
F1 [blocker|should|nit] <file>:<line> <issue>. Fix: <suggestion>
```

## Running rounds

- Verify each delegate's findings against actual code as results arrive, but **do not edit files until all delegates in the round have finished**.
- Fix real `blocker` and `should` bugs with the smallest clean change and re-run relevant checks. Decline false positives, rare-edge-case padding, or nits with concrete evidence (`file:line` or command output).
- **Fight scope creep:** never add helpers, abstractions, or low-value tests just to chase a higher score. If review-driven changes begin growing the diff meaningfully, stop immediately and check with the user.
- For follow-up rounds (when any `blocker`/`should` remains open, behavior code changed, or scores are below target `N/10`), launch **fresh** `delegate_task` reviews (never `t3_thread_send` to old review children) with the original brief, what changed or was declined with evidence, and the diff since the previous round.
- Budget: up to 3 rounds (up to 5 for security, auth, permissions, data loss, or concurrency, or if the user asks). Hitting the round limit is not approval — summarize both sides concisely and let the user decide.

## Reporting

Report all results concisely in the user's language in the thread. If a PR is open, edit the PR description (do not post a separate comment) to place this table above the final attribution line, using real human-readable model display names:

```markdown
## Council review

Rounds: 2

| Delegate | Round 1 | Round 2 |
| --- | --- | --- |
| Claude Opus 5.5 | 7/10 | 9/10 |
| Gemini 4 Neon | 8/10 | 10/10 |
| Claude Fable 5.2 | 8/10 | 9/10 |
```

Write `no score` if a delegate omits one; never invent a score.
