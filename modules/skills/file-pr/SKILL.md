---
name: file-pr
description: File a concise, problem-first pull request. Use when the user asks to file, open, or create a PR ("file a PR", "open PR", "załóż PR", "otwórz PR").
---

# File PR

Adapted from `t3dotgg/tstack` (MIT) for solo multi-repo workflows in T3 Code and CLI harnesses.

## Before filing

1. Check whether an open PR for the current branch already exists (`gh pr view` or `pull_request_read`). Update it instead of opening a duplicate.
2. Identify the repository's default branch (`main` or `master`) and review the full diff against `origin/<default-branch>` to confirm it matches the goal and contains no unrelated edits.
3. Read `AGENTS.md` / `CLAUDE.md` (if present) and recent commits (`git log -n 10 --oneline`) to follow the repository's title format and language (for example, `area: short lowercase summary` in `nixos`, Conventional Commits in `brulion`).

## Title and description

- Write a concise title that explains **why the change matters**, not just an internal mechanism:
  - Bad: `perf(server): negotiate permessage-deflate on the websocket`
  - Good: `perf(server): cut websocket frame size by 70%+ with gzipping`
- Open the description with a short explanation of the **problem** and the **fix**, not an implementation inventory of helper names and touched files.
- Include a brief **Verification** section showing direct proof (command output, repro before/after, local build/eval check, or UI/emulator captures). When no permanent test clears the repository's testing bar, write `Tests kept: none` and include the direct proof instead.
- If the PR implements a `TODO.md` item in parallel orchestrator mode, keep the required `Implements TODO: <exact item title>` line at the top.
- End the description with the human-readable model name and harness that made the changes, e.g. `Created with <model> in <harness>.` Include subagent models that wrote code. Use the model name reported by the harness/runtime info rather than a raw slug; never guess or substitute another model's name.

## Security check before submission

Inspect the title, description, logs, quotes, and attachments before posting:
- Never include secrets, tokens, keys, `/run/agenix*` paths or contents, private credentials, or sensitive host/tailnet details.

## Submitting

- Open a real PR (not a draft) by default so CI workflows run immediately.
- **In T3 Code:** use `pull_request_create` (it links the PR to the thread automatically).
- **Outside T3 Code:** use `gh pr create`. If GraphQL rate limits are exhausted, fall back to REST:
  ```sh
  gh api repos/<owner>/<repo>/pulls -f title="..." -f head="<branch>" -f base="<default-branch>" -F body=@<file>
  ```
- Do not post an extra follow-up PR comment unless needed. When posting any GitHub comment on the user's behalf, check it for secrets and prefix it with:
  ```md
  > [!NOTE]
  > **<model> responding on behalf of <user>**

  Direct, evidence-first reply here.
  ```
- If the user also asked to monitor or watch the PR, continue with `babysit-pr`.
