# todo-orchestrator-init Templates

Adapt these templates to the target repository's stack, language conventions,
default branch, build/test commands, and agent guide file (`AGENTS.md` /
`CLAUDE.md`) during Phases 2–5 of `todo-orchestrator-init`.

## 1. Parallel Read-Only Auditor `delegate_task` Prompt

Launch 2–3 distinct healthy models in parallel (`isolation: "shared"`,
`mode: "async"`, `role: "research"`), filling each placeholder with verified
facts from Phase 1:

```markdown
Read-only codebase and backlog audit for <PROJECT> (DO NOT edit any files).

Context:
We are initializing <PROJECT> for autonomous multi-agent execution with
`$todo-orchestrator` (sequential or parallel disjoint-scope PRs until `TODO.md`
is empty).

Your audit lens: **<LENS_NAME>** (focus on: `<LENS_PATHS_AND_AREAS>`).

Before proposing anything, read `<AGENT_GUIDE>`, `docs/DECISIONS.md` (if
present), and `TODO.md` (if present), then inspect live code under your lens.

Constraints:
- Strictly respect settled decisions: <DECISIONS_SUMMARY_OR_NONE>.
- Do NOT propose work already in flight in active threads/PRs:
  <ACTIVE_THREADS_AND_PRS_OR_NONE>.
- Cite exact `path/to/file.ext:line` evidence for every finding. Never guess or
  pad with speculative nitpicks.
- Keep real bugs separate from feature/enhancement proposals (never bundle a
  bug fix inside a large feature item), and collapse overlapping symptoms with
  one root cause into a single proposal.

Deliver TWO concise, evidence-backed sections (plus optional Owner Decisions):

1. **Triage of existing `TODO.md` items in your lens** (skip if no `TODO.md`
   exists yet) — classify every relevant bullet/sub-bullet into:
   - **OBSOLETE_OR_DONE**: Already implemented on `<DEFAULT_BRANCH>` or dropped
     per `docs/DECISIONS.md` (prove with exact `file:line`).
   - **MANUAL_DEVICE_OR_OWNER**: Requires physical hardware, real third-party
     accounts/credentials, code signing, store submissions, or human approval
     (must move verbatim to `docs/MANUAL_CHECKS.md`).
   - **ACTIONABLE_OPEN**: Genuinely open in live code and implementable +
     verifiable automatically by an AI coding agent on Linux/CI. Provide crisp
     `**Scope:**`, `**Problem:**` (`file:line`), `**Done when:**`, and
     `**Tests:**`.

2. **Your verified proposals for `TODO.md` (4–8 concrete, high-value tasks)**
   backed by live code inspection (bugs, data-safety/concurrency issues,
   missing tests/CI gates, security/validation gaps, perf/reliability fixes, or
   concrete UX/feature gaps). Each proposal MUST include:
   - Clear imperative title
   - **Scope:** exact directories, modules, packages, and shared bottleneck
     files touched (generated schemas/RPC types, lockfiles, global i18n/CSS)
   - **Problem:** concrete symptom or gap with exact `path/to/file.ext:line`
   - **Done when:** observable acceptance criteria
   - **Tests:** exact automated tests/checks verifying the fix or feature

3. **Open owner decisions (optional):** flag any ambiguous product choices or
   unused legacy modules that should NOT be deleted/changed without human
   approval.
```

## 2. `TODO.md` Structure

```markdown
# To do

Actionable engineering backlog for <PROJECT> (<SHORT_STACK_SUMMARY>). Items
under `## Backlog` are processed by the recurring `$todo-orchestrator` loop
(sequentially or in parallel across disjoint write scopes) until `## Backlog`
has no open items left.

## Rules for AI agents

- **Follow-up bar (keep the backlog converging):** During an active orchestrator
  loop, only propose verified out-of-scope **P0/P1 defects** (crash, data
  loss/corruption, sync/concurrency race, security/privacy flaw, or broken
  build/CI/packaging) for `## Backlog` — always with `**Scope:**`, `file:line`,
  acceptance criteria, automated test plan, and source agent/thread. Do not pad
  `## Backlog` with cosmetic polish, refactors, or speculative enhancements
  (park genuine future ideas in a paused `## Deferred Features` section when
  applicable). Deduplicate against existing entries before adding.
- **Respect settled decisions:** Read `docs/DECISIONS.md` and `<AGENT_GUIDE>`
  first. Never propose dropped, paused, or rejected directions.
- **Keep this list 100% agent-executable:** Put physical-device checks, real
  third-party account checks, code signing, store submissions, and manual
  approvals in `docs/MANUAL_CHECKS.md` instead.
- **Done means verified and merged:** In pipelined or parallel orchestrator mode
  (`maxOpenPrs > 1`, the default — including `maxConcurrent = 1` with PR
  pipelining), do **not** edit `TODO.md` or `docs/MANUAL_CHECKS.md`; include
  `Implements TODO: <exact item title>` and (only for code-verified P0/P1
  defects) `## Follow-up TODO Proposals` in the PR body so the orchestrator
  updates `TODO.md` centrally in batches after PRs merge. Only in strictly
  serial, non-pipelined solo work (one PR open at a time) should the worker
  delete the completed entry in the same PR.

## Backlog

- **<Short imperative task title>** *(proposed by <source>, YYYY-MM-DD)*
  - **Scope:** `<directories, modules, packages, and shared generated/lock files>`
  - **Problem:** Concrete symptom or gap with exact `path/to/file.ext:line`
    references.
  - **Done when:** Observable acceptance criteria (including docs/i18n/generated
    files if applicable).
  - **Tests:** Exact automated tests/checks verifying the fix or feature.
```

## 3. `docs/MANUAL_CHECKS.md` Structure

```markdown
# Manual device, account, and release checks

Checks and owner-only actions moved out of `TODO.md` because an automated
CI/agent loop cannot complete them without real hardware, store developer
accounts, code-signing certificates, live third-party accounts, or human
product sign-off. Delete an entry once verified by hand.

## <Area 1>

- **<Short check title>** — <Exact manual verification steps, target device or
  external service, and expected result.>
```

*(If zero manual checks exist during initialization, keep the header and add a
single line: `No pending manual checks recorded yet.`)*

## 4. `docs/DECISIONS.md` Structure (Only When Absent)

Seed strictly from verified facts already present in the repository or stated
by the user — never fabricate decisions:

```markdown
# Decisions

Directions already settled for <PROJECT>, newest first in each section. Read
this before proposing a rewrite, framework change, removal, or new direction;
reopen a settled topic only when the user does. When the user settles a new
direction, add a line here in the same commit.

## Dropped

<!-- Example: - **YYYY-MM-DD — <Direction>.** <Why it was dropped.> -->

## Paused

<!-- Example: - **YYYY-MM-DD — <Direction>.** <Why it is paused.> -->

## Chosen

<!-- Example: - **YYYY-MM-DD — <Stack / architecture choice>.** <Context.> -->
```

## 5. `AGENTS.md` / `CLAUDE.md` Orchestration Sections

Merge only what is missing into the repository's canonical agent guide
(preserving all existing project conventions):

```markdown
### Backlog and decisions

- `TODO.md` — live, 100% agent-executable engineering backlog processed by
  `$todo-orchestrator` until `## Backlog` is empty. Read `TODO.md` ("Rules for
  AI agents") for the active mode (pipelined/parallel vs strictly serial, full
  vs bug-fix-only) and ownership rules. During active loops, only report
  code-verified out-of-scope **P0/P1 defects** (write scope, `file:line`,
  acceptance criteria, and automated test plan; respect `docs/DECISIONS.md`);
  never edit `TODO.md` or `docs/MANUAL_CHECKS.md` from a pipelined or parallel
  worker PR.
- `docs/MANUAL_CHECKS.md` — physical-device, real-account, code-signing, and
  store/release checks that agents cannot automate.
- `docs/DECISIONS.md` — settled project directions (dropped, paused, chosen).
  Read before proposing changes that touch them.

### Worktree, PR, and verification workflow

- **One thread, one worktree, one branch, one PR.** Never commit in the shared
  main checkout and never use `git stash` (shared across worktrees).
- **Done means merged.** Finish changes on a dedicated branch, pass all checks
  for touched areas, and merge the verified head commit (`--match-head-commit`
  / `<MERGE_METHOD>`). Never run `<FORBIDDEN_COMMANDS>` unless explicitly
  asked.
- **Failing test first.** Verify a new or updated test fails without the fix
  (where applicable) and note what was checked in the PR description. Never
  omit checks silently — list any unrun check with the exact reason.
- **Keep generated files and lockfiles in sync:** `<GENERATED_FILES_AND_COMMANDS>`.
- **Clean up heavy worktree build directories after checks/merge:**
  `<HEAVY_BUILD_DIRS>`.
- **Commands & verification:**
  - Lint / format: `<LINT_COMMANDS>`
  - Tests: `<TEST_COMMANDS>`
  - Build / E2E: `<BUILD_AND_E2E_COMMANDS>`
- **Host resource limits (if applicable):** `<CONSTRAINED_HOST_OR_PARALLEL_BUILD_LIMITS>`.
```

## 6. Orchestrator Readiness Report

Deliver in the user's language (paths as absolute links, threads as verbatim
`link`):

```markdown
### Orchestrator Readiness Report — <PROJECT>

#### 1. Initialized files & landing status
- `TODO.md`, `docs/MANUAL_CHECKS.md`, `docs/DECISIONS.md`, `<AGENT_GUIDE>`
- PR / commit: `<PR URL or commit SHA>` (`<merged | open for review | local commit>`)
- Verification checks run: `<commands and pass/fail status>`

#### 2. Multi-model audit & triage summary

| Metric | Count / Details |
|---|---|
| Auditors run | `<Model A (link)>`, `<Model B (link)>` |
| Existing TODO kept/updated (`ACTIONABLE_OPEN`) | `<N>` |
| New verified proposals added | `<N>` |
| Dropped (`OBSOLETE_OR_DONE`) | `<N>` |
| Moved to `docs/MANUAL_CHECKS.md` | `<N>` |
| **Total open items in `TODO.md`** | **`<N>`** |

#### 3. Open owner decisions (if any)
- `<Bullet list of ambiguous product/cleanup questions held back for user input, or "None">`

#### 4. Active external work observed
- Local & linked threads: `<links and occupied scopes, or "None">`
- Open PRs: `<PR URLs and occupied scopes, or "None">`

#### 5. Recommended `$todo-orchestrator` configuration

| Setting | Recommendation |
|---|---|
| Default branch & merge method | `<main / master>`, `<squash / merge>` |
| CI readiness | `<Ready / Gaps added to top of TODO.md>` |
| Recommended `maxConcurrent` | `<N>` (`<host CPU/RAM, build weight, disjoint scopes>`) |
| Build cap / worktree cleanup dirs | `<e.g. CARGO_BUILD_JOBS=3>` / `<target/, dist/>` |
| Healthy model rotation | `<distinct healthy providers/models>` |
| Skipped / unhealthy models | `<rate-limited or expired-credential providers, or "None">` |
| Forbidden commands | `<release/deploy scripts>` |

#### Next step
Review or reorder `TODO.md` if needed, then start the autonomous loop with
`$todo-orchestrator` (optionally specifying concurrency, interval, or models).
```
