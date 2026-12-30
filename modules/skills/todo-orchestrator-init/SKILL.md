---
name: todo-orchestrator-init
description: Initialize any repository for autonomous multi-agent execution with the todo-orchestrator skill. Use when the user asks to prepare, bootstrap, or set up a project for $todo-orchestrator: inspect repository tooling and active threads/PRs, run parallel read-only multi-model codebase and backlog audits, triage existing TODO items into verified agent-executable tasks vs manual checks (docs/MANUAL_CHECKS.md), establish or link docs/DECISIONS.md, wire multi-agent workflow and verification standards into AGENTS.md / CLAUDE.md, land the clean initialization PR, and deliver a readiness report for running $todo-orchestrator.
---

# todo-orchestrator-init: prepare a repository for `$todo-orchestrator`

Prepare any repository — greenfield, established, or mid-migration — so
`$todo-orchestrator` can execute its backlog autonomously across multiple AI
models (sequentially or in parallel) without merge conflicts, duplicate work,
stale items, or missing verification gates.

## Ground rules

1. **Initialize first; do not start the recurring loop unless asked.** By
   default, stop once the scaffolding (`TODO.md`, `docs/MANUAL_CHECKS.md`,
   `docs/DECISIONS.md`, and `AGENTS.md` / `CLAUDE.md`) is verified and landed,
   then hand back an Orchestrator Readiness Report so the user can review or
   reorder `TODO.md` before starting `$todo-orchestrator`. If the user
   explicitly asked to initialize *and* start orchestrating, hand off straight
   to `todo-orchestrator` Phase 1 Steps 4–5 without repeating the audit.
2. **Keep `TODO.md` 100% live-verified and agent-executable.** Never retain
   already-completed, obsolete, or speculative items; back every entry with
   live `path/to/file.ext:line` evidence. Move checks requiring physical
   devices, real third-party accounts/credentials, code signing, store
   submissions, or human sign-off verbatim into `docs/MANUAL_CHECKS.md` — never
   delete manual checks silently.
3. **Require explicit write scopes for parallel safety.** Every `TODO.md` item
   must declare `**Scope:**` (directories, modules, packages, and shared
   choke-point files such as generated schemas/RPC types, lockfiles, i18n
   dictionaries, or global stylesheets) so `$todo-orchestrator` can schedule
   mutually disjoint parallel batches cleanly.
4. **Respect settled decisions and active external work.** Read
   `docs/DECISIONS.md` and `AGENTS.md` / `CLAUDE.md` first. Never fabricate
   unstated decisions and never propose dropped or paused directions. Inspect
   active project threads (locally and on reachable linked environments) plus
   open PRs so audits never duplicate in-flight work.
5. **Prevent `TODO.md` merge conflicts and backlog bloat.** Encode the
   dual-mode ownership contract and the anti-Hydra follow-up bar in `TODO.md`,
   and keep `AGENTS.md` / `CLAUDE.md` **mode-agnostic** (pointing agents to
   `TODO.md` for the currently active concurrency and bug-fix mode so mid-run
   mode switches never leave stale rules in the repo guide):
   - Pipelined or parallel orchestrator work (default whenever multiple PRs may
     be open at once, including `maxConcurrent = 1` with PR pipelining):
     workers **must NOT edit `TODO.md` or `docs/MANUAL_CHECKS.md`**; instead
     they include `Implements TODO: <exact item title>` and (only for
     code-verified P0/P1 defects) `## Follow-up TODO Proposals` in the PR body,
     and the orchestrator updates both files centrally in batches after PRs
     merge.
   - Strictly serial / solo work (one PR open at a time, no pipelining):
     worker deletes its completed entry from `TODO.md` in the same PR.
   - Keep real bugs separate from features/enhancements (never bundle a P0/P1
     bug inside a large feature item) so bug-fix-only triage stays clean.
6. **Clean git hygiene and real verification.** Work in an isolated branch or
   worktree branched off `origin/<default-branch>` (never commit directly into
   a shared main checkout and never use `git stash`). Run the repo's own
   lint/check gates on the initialization changes, and never run release or
   deploy scripts.
7. **Event-driven, never polling.** When running parallel read-only audit
   children via `delegate_task`, never poll with `task_status` or shell
   `sleep`. Wait for child wakeups; if a provider fails on rate limits or
   expired credentials, fall back cleanly to another healthy distinct model.

Read [references/templates.md](./references/templates.md) for reusable
multi-model audit prompts, `TODO.md`, `docs/MANUAL_CHECKS.md`,
`docs/DECISIONS.md`, `AGENTS.md` / `CLAUDE.md` orchestration sections, and the
Readiness Report format.

## Phase 1: Repository, Active Work, and Host Reconnaissance

1. **Inspect git, remote, and PR workflow:**
   - Identify the default branch (`main` / `master`), remote (`origin`), PR CLI
     readiness (`gh auth status` / `gh repo view`), preferred merge method
     (squash by default unless repo rules say otherwise), and confirm you are
     working on a clean, isolated branch/worktree.
   - Identify forbidden commands that autonomous workers must never run unasked
     (for example, release/publish/deploy scripts, store uploads, production
     migrations).
2. **Map repository docs, conventions, and verification gates:**
   - Check root agent guides with `ls -la` first (`AGENTS.md`, `CLAUDE.md`,
     `GEMINI.md`) to detect symlinks and edit the canonical file rather than
     breaking a symlink or creating duplicates.
   - Read the existing agent guide, `README.md`, `docs/DECISIONS.md` (if
     present), `TODO.md` (if present), `docs/MANUAL_CHECKS.md` (if present),
     CI workflows (`.github/workflows/` or equivalent), build manifests, and
     test/lint scripts.
   - Inventory the exact verification surface:
     - Lint, formatting, typecheck, unit, integration, and E2E commands.
     - Live-app or screenshot tooling (if the repo has a UI).
     - Generated files and lockfiles that must stay in sync with source edits.
     - Heavy temporary build directories that worktrees should clean up after
       tests/merges (`target/`, `dist/`, `.next/`, `build/`, etc.).
     - Repository language rules (user-facing prose vs code/docs/commits/PRs,
       plus any i18n catalogs that must stay synchronized).
     - Constrained-host build limits (for example, low-RAM ARM hosts or
       `CARGO_BUILD_JOBS` limits during concurrent builds).
3. **Map active project threads and open PRs (zero collisions):**
   - Call `t3_thread_list` for the project (`includeSubagents: true`,
     `limit: 30`) and check `t3_environment_links` (inspect recent unsettled
     project threads on reachable linked machines too; skip offline hosts
     unless explicitly required). Run `gh pr list --state open`.
   - Record every active topic, branch, and write scope so auditors exclude
     in-flight areas. If recently completed project threads reported verified,
     unaddressed follow-up bugs or gaps, read them (`t3_thread_read`) and carry
     those findings into Phase 3.
   - If the user also asked to fold an existing active top-level thread into
     the orchestrator workflow, follow the lossless consolidation procedure in
     `todo-orchestrator` Phase 3 (read -> interrupt -> WIP commit -> settle &
     archive -> hand off).
4. **Inventory available models and host capacity:**
   - Call `orchestrator_capabilities` once to list healthy providers/models and
     flag any disabled, rate-limited, or expired-credential providers.
   - Check CPU cores, RAM, and build heaviness to estimate a safe recommended
     `maxConcurrent` budget (and any per-worker build cap) for Phase 5.

## Phase 2: Parallel Multi-Model Read-Only Audit & Backlog Seeding

Mirror the proven multi-perspective audit workflow: gather verified findings
from multiple distinct AI models before writing `TODO.md`.

1. **Choose 2–3 distinct strong providers/models** from
   `orchestrator_capabilities` (for example, one Anthropic flagship + one
   Google flagship, plus a third distinct model for deep data-safety/perf when
   available). If only one healthy model is available, run the complementary
   audit lenses sequentially or via native read-only subagents.
2. **Split the codebase into complementary lenses** matched to the repo's
   actual architecture:
   - *Full-stack / GUI / mobile app:* **Lens A** = Frontend / UI / UX /
     Features / i18n / Docs; **Lens B** = Backend / Core / Security / Build /
     Tests / CI; optional **Lens C** = Data safety / Concurrency / Persistence
     / Performance / Resilience.
   - *Backend / CLI / library / infrastructure:* **Lens A** = Core logic /
     Correctness / Data integrity / Error handling / Performance; **Lens B** =
     Tests / CI / Security / Packaging / Tooling / Docs.
3. **Launch parallel read-only audit children** (`delegate_task`,
   `isolation: "shared"`, `mode: "async"`, `role: "research"`, unique
   `clientRequestId` per lens) using Template 1 in
   [references/templates.md](./references/templates.md). Instruct each auditor
   to:
   - Stay strictly **read-only** (never modify files).
   - Read the agent guide, `docs/DECISIONS.md` (if present), and existing
     `TODO.md` (if present) before inspecting live code.
   - **Section 1 — Triage existing `TODO.md` (if present):** classify every
     bullet and sub-bullet into:
     - `OBSOLETE_OR_DONE` — already implemented on the default branch or
       dropped/superseded per `docs/DECISIONS.md` (proved with `file:line`).
     - `MANUAL_DEVICE_OR_OWNER` — requires physical hardware, real third-party
       accounts/tokens, code signing, store submissions, or human sign-off
       (moves verbatim to `docs/MANUAL_CHECKS.md`).
     - `ACTIONABLE_OPEN` — genuinely open in live code and implementable +
       verifiable automatically by an AI agent on Linux/CI (with updated
       `file:line`, `Scope`, `Done when`, and `Tests`).
   - **Section 2 — Propose 4–8 verified new tasks** in its assigned lens:
     backed by live `path:line` evidence, strictly respecting
     `docs/DECISIONS.md`, excluding active threads/PRs, keeping real bugs
     separate from feature/enhancement items (never bundling a bug fix inside a
     large feature item), and specifying `**Scope:**`, `**Problem:**`,
     `**Done when:**`, and `**Tests:**`.
   - Explicitly flag:
     - **Verification/CI blockers** (missing lint/test CI workflows, stale
       generated files, unguarded lockfiles) as high-priority candidates.
     - **Ambiguous owner decisions** (for example, deleting unused legacy
       modules or changing product direction) separately so they are presented
       to the user rather than scheduled silently.
4. **Recover from provider failures cleanly:** if an audit child fails on rate
   limits or expired credentials, record the provider diagnostic for Phase 5
   and re-launch that lens on another healthy distinct model. End your turn
   cleanly without polling while audits run; once all audits return, move to
   Phase 3.

## Phase 3: Synthesize Backlog and Author Project Scaffolding

Consolidate all audit reports, deduplicate overlapping findings, spot-check any
disputed or high-impact citations in live code, and place any explicit
user-requested items at the very top of `## Backlog`.

1. **Create or rewrite `TODO.md`** (Template 2 in
   [references/templates.md](./references/templates.md)):
   - Add `## Rules for AI agents` covering: the anti-Hydra follow-up bar
     (during active loops, only code-verified P0/P1 defects enter `## Backlog`,
     deduplicated before adding; never pad with cosmetic polish or speculative
     enhancements), `docs/DECISIONS.md` compliance, 100% agent-executability
     (`docs/MANUAL_CHECKS.md`), and conflict-free dual-mode ownership
     (pipelined/parallel orchestrator workers leave `TODO.md` untouched and
     report `Implements TODO:` + P0/P1-only `## Follow-up TODO Proposals` in
     the PR body for batched post-merge sync; only strictly serial
     non-pipelined solo PRs delete in the same PR).
   - Order `## Backlog` by priority (and split real bugs from feature/polish
     items into distinct entries so a mid-run switch to bug-fix-only mode never
     defers a real bug alongside a feature):
     1. Explicit user-requested tasks.
     2. Critical missing CI/verification gates needed for safe autonomous
        merging, plus high-severity correctness, data-loss, or security bugs.
     3. Performance, concurrency, reliability, and test-coverage gaps.
     4. Features, UX/UI polish, docs/i18n parity, and cleanup.
   - Make every entry self-contained with explicit `**Scope:**`, `**Problem:**`
     (`path:line`), `**Done when:**`, `**Tests:**`, and source attribution.
     Call out shared bottleneck files (generated RPC/schema types, lockfiles,
     global i18n, global CSS) inside `**Scope:**` so `$todo-orchestrator` never
     schedules colliding parallel workers. Deduplicate overlapping entries
     touching the same files/root cause into a single bullet.
   - Keep unresolved owner product decisions **out** of destructive automated
     backlog tasks; surface them in Phase 5 instead.
2. **Create or update `docs/MANUAL_CHECKS.md`** (Template 3):
   - Preserve every `MANUAL_DEVICE_OR_OWNER` entry from the old `TODO.md` and
     audits **verbatim**, grouped logically by area, with instructions to
     delete entries once verified by hand.
   - Even if zero manual checks exist today, create a clean stub with the
     header and rule so links from `TODO.md` and `AGENTS.md` / `CLAUDE.md`
     remain valid.
3. **Preserve or initialize `docs/DECISIONS.md`** (Template 4):
   - If `docs/DECISIONS.md` already exists, keep its settled decisions intact.
   - If absent, create a minimal `docs/DECISIONS.md` (`## Dropped`,
     `## Paused`, `## Chosen`) seeded **only** from verified decisions already
     documented in the repo (README, ADRs, git history) or stated explicitly by
     the user — never invent unstated decisions.
4. **Wire orchestration rules into `AGENTS.md` / `CLAUDE.md`** (Template 5):
   - Edit the repository's canonical agent guide in place (respecting existing
     symlinks such as `AGENTS.md -> GEMINI.md` or `CLAUDE.md`); if none exists,
     create `AGENTS.md`.
   - Preserve all existing project instructions and add any missing sections
     required by `$todo-orchestrator` workers:
     - Pointers to `TODO.md` (mode-agnostic — directing agents to `TODO.md` for
       the active concurrency/bug-fix mode, P0/P1 follow-up bar, and solo vs
       parallel ownership rules), `docs/MANUAL_CHECKS.md`, and
       `docs/DECISIONS.md`.
     - **Worktree & PR workflow ("Done means merged"):** one thread / one
       worktree / one branch / one PR; never commit in the shared main
       checkout; never use `git stash`; merge the verified head commit
       (`--match-head-commit`); clean up listed heavy worktree build
       directories after tests/merges.
     - **"Before a change is done" standards:** write a failing test first and
       note what was verified in the PR; run all checks for every touched area
       (report unrun checks explicitly with reason); verify live app / capture
       before-and-after UI screenshots when tooling exists; regenerate and
       commit generated files and lockfiles.
     - **Commands & verification:** exact discovered lint, format, typecheck,
       build, and test commands, plus forbidden release/deploy commands and any
       constrained-host resource limits.
     - **Language conventions:** user-facing language vs repository code, docs,
       commits, and PRs.

## Phase 4: Verify and Land the Initialization

1. **Run local repo verification on the init changes:** run every applicable
   lint, formatter, pre-commit, markdown/link, or schema check to confirm the
   initialization commit is clean and passes repository gates.
2. **Land cleanly onto the default branch:**
   - **Repository with remote & PR workflow (`gh` available):** commit cleanly
     on the init branch (for example,
     `docs(todo): initialize backlog and agent rules for todo-orchestrator`,
     matching repo commit conventions), push, and open a PR
     (`pull_request_create` or `gh pr create`) summarizing the audit sources,
     triage counts, and scaffolding files.
     - If the user asked to review before merging, link the PR
       (`link_pull_request`) and stop after posting the Readiness Report.
     - Otherwise, watch CI (`watch_pull_request(until: "checks")`), squash-merge
       once green (`pull_request_merge` or
       `gh pr merge --squash --match-head-commit <sha> --delete-branch`), call
       `unwatch_pull_request`, and run `git fetch origin <default-branch>` so
       `$todo-orchestrator` branches straight off the initialized default
       branch.
   - **Local-only repository (no remote):** commit cleanly on the branch per
     repo rules (never touch a dirty shared checkout) and report the commit SHA.

## Phase 5: Readiness Report and Handoff

Deliver a concise **Orchestrator Readiness Report** (Template 6 in
[references/templates.md](./references/templates.md)) in the user's language
(keeping repository edits, commits, and PRs in the repo's configured language;
citing threads by verbatim `link` and files by absolute path):

- **Scaffolding files & landing status:** paths to `TODO.md`,
  `docs/MANUAL_CHECKS.md`, `docs/DECISIONS.md`, `AGENTS.md` / `CLAUDE.md`, and
  PR URL / commit SHA.
- **Triage & audit summary:** counts of kept/updated items, newly proposed
  items per auditor model (with thread links), dropped obsolete/done items,
  items moved to `docs/MANUAL_CHECKS.md`, and total open items in `TODO.md`.
- **Open owner decisions:** any ambiguous product or legacy-cleanup decisions
  intentionally held back for the user.
- **Active external work observed:** running/waiting threads (local and linked
  environments) and open PRs to avoid colliding with.
- **Recommended `$todo-orchestrator` profile:** default branch, merge method,
  CI readiness verdict, recommended `maxConcurrent` (plus any per-worker build
  cap and heavy build directories to clean), healthy vs skipped models from
  `orchestrator_capabilities`, and forbidden commands.
- **Next step:** invite the user to review/reorder `TODO.md` and invoke
  `$todo-orchestrator` (or, if the user explicitly asked to start immediately,
  proceed directly to `todo-orchestrator` Phase 1 Steps 4–5).

## Outside T3 Code Fallback

When `delegate_task`, `t3_thread_list`, or `pull_request_*` are unavailable:
inspect open PRs via `gh pr list` and local git branches, run parallel
read-only native subagents (or sequential complementary audit passes) for
Phase 2, and open/merge the initialization PR via `gh pr create` /
`gh pr merge` (or commit cleanly in local-only repos).
