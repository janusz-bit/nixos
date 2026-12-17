---
name: model-routing
description: Fixed role-based model routing matrix and cross-model review policy across active T3 Code providers (Claude Opus 5.5, Gemini 4 Neon, Claude Fable 5.2, Claude Sonnet 5.5, Gemini 4 Carbon, Gemini 4 Hydrogen, and healthy OpenCode free models). Use whenever choosing models for delegated tasks, planning multi-agent work, running todo-orchestrator or council waves, or when the user asks to route tasks by model strengths, preserve quotas, or apply the model role matrix.
---

# model-routing: role-based model selection and quota discipline

Route each task to the model whose strengths and quota pool match the work instead of defaulting every prompt or worker to a single flagship model.

## 1. Fixed role matrix

| Role / task type | Primary target (`providerInstanceId` / `model`) | Default reasoning option | When to use |
|---|---|---|---|
| **Architecture, specs, hard Rust / crypto / concurrency** | `claudeAgent` / `claude-opus-5-5` | `effort: "high"` (`"xhigh"` for deep design or gnarly invariants) | System design, RFCs/specs, tricky borrow-checker/lifetime/async races, cryptography, security-critical data integrity, subtle root-cause fixes. |
| **Orchestration, large-context analysis, defensive security** | `antigravity` / `gemini-4-neon` | `thought_level: "high"` (`"xhigh"` only for multi-module root-cause or complex security audits) | Coordinating multi-agent waves (`todo-orchestrator`), whole-repo audits, cross-file bug hunts, defensive security / vulnerability / CTF analysis (avoids Claude AUP false positives on security topics). |
| **UI/UX design, visual prototypes, copywriting** | `claudeAgent` / `claude-fable-5-2` | `effort: "medium"` (`"high"` for full design specs) | Design critique, layout/interaction proposals, interactive A/B/C HTML mockups (`html_render`), microcopy, documentation polish. **Hard boundary:** reserve Fable's separate quota strictly for UI/UX, design, and copy — never dispatch routine CLI, backend, build, or test-plumbing tasks to `claude-fable-5-2`. |
| **Bulk implementation, ports, mechanical refactors, tests** | `claudeAgent` / `claude-sonnet-5-5` or `antigravity` / `gemini-4-carbon` | `effort: "high"` / `thought_level: "high"` | Implementing well-scoped specs, porting modules, writing unit/integration/E2E test suites, straightforward bug fixes, CI fixes. |
| **Lightweight Q&A, quick lookups, triage, recurring scanners** | `antigravity` / `gemini-4-hydrogen`, `antigravity` / `gemini-4-neon` (`thought_level: "low"`), or healthy `opencode` free models | `thought_level: "low"` or `"medium"` | Fast questions, repo/PR status checks, log summaries, low-stakes recurring `schedule_task` monitors. Never burn `xhigh` or `claude-opus-5-5` on trivial lookups. |

## 2. Pre-dispatch rules

1. **Discover live availability once:** Call `orchestrator_capabilities` once per thread before the first `delegate_task` to confirm which providers and models are enabled and healthy. Never target disabled providers (such as `codex`) or uncredited/rate-limited models.
2. **Honor explicit user choices:** If the user explicitly names a provider, model, or reasoning level, use it exactly — if it is unavailable, report the exact error and stop rather than silently substituting another model.
3. **Fit reasoning effort to complexity:** Use `low`/`medium` for small scoped edits, triage, and summaries; `high` as the default for engineering work; reserve `xhigh`/`max`/`ultrathink` for architecture, deep security audits, or bugs that defeated a `high` pass.
4. **Integrate with `todo-orchestrator` and `council`:**
   - In `todo-orchestrator`, assign each `## Backlog` item by its domain (UI/UX -> `claude-fable-5-2`; hard Rust/crypto/spec -> `claude-opus-5-5`; security/cross-cutting audit -> `gemini-4-neon`; routine feature/test/CLI -> `claude-sonnet-5-5` or `gemini-4-carbon`) instead of blind round-robin rotation.
   - Do not spend `claude-fable-5-2` on non-UI backlog slices even when other slots are busy.

## 3. Cross-family review (`Generator != Reviewer`)

Before merging non-trivial PRs (or when running targeted review without a full `council`), review with a **different model family** than the author:

- **Authored by Claude (`opus-5-5`, `sonnet-5-5`, `fable-5-2`)** -> read-only review by `antigravity` / `gemini-4-neon` (`thought_level: "high"`), focusing on regressions, security/XSS/injection, and cross-file side effects.
- **Authored by Gemini (`gemini-4-neon`, `gemini-4-carbon`, `gemini-4-hydrogen`)** -> read-only review by `claudeAgent` / `claude-opus-5-5` (`effort: "high"`) for architecture/invariants/edge cases, or `claudeAgent` / `claude-sonnet-5-5` (`effort: "high"`) for fast diff checks.
- For multi-seat consensus rounds, follow the `council` skill.

## 4. Quota protection and fallback policy

1. **Keep delegated slices small and push early:** Instruct every coding worker to commit and push after each logical fix (or open an early draft PR) so completed commits are never stranded locally if a subscription or model quota trips mid-run.
2. **React cleanly to quota exhaustion:** When a delegated run fails with a rate/weekly/model limit error (for example, `You've hit your weekly limit` or `You've hit your Fable limit`):
   - Do not retry the exhausted model in a loop.
   - Rescue any already-committed work from the worker's worktree/branch.
   - For **unpinned** tasks (where the user did not require that exact model), route subsequent dispatches to the next healthy fallback for that role:
     - `claudeAgent/claude-opus-5-5` exhausted -> `antigravity/claude-opus-5-5` (`thought_level: "high"`, if healthy) or `antigravity/gemini-4-neon` (`thought_level: "high"`).
     - `claudeAgent/claude-sonnet-5-5` exhausted -> `antigravity/claude-sonnet-5-5` (`thought_level: "high"`, if healthy) or `antigravity/gemini-4-carbon` (`thought_level: "high"`).
     - `claudeAgent/claude-fable-5-2` exhausted -> `antigravity/gemini-4-neon` (`thought_level: "high"`) for UI implementation, or pause pure design tasks until the reset time reported in the error.
     - `antigravity/gemini-4-neon` exhausted -> `claudeAgent/claude-opus-5-5` (`effort: "high"`) for orchestration/deep audits or `antigravity/gemini-4-carbon` (`thought_level: "high"`) for scoped code work.
   - For **user-pinned** models, stop and report the exact reset timestamp from the provider error.

## 5. Quick `delegate_task` target examples

- **Hard Rust / architecture (Opus 5.5):**
  `target: { providerInstanceId: "claudeAgent", model: "claude-opus-5-5", options: { effort: "high" } }`
- **Security audit / large-context review (Gemini 4 Neon):**
  `target: { providerInstanceId: "antigravity", model: "gemini-4-neon", options: { thought_level: "high" } }`
- **UI/UX design or HTML prototype (Fable 5.2):**
  `target: { providerInstanceId: "claudeAgent", model: "claude-fable-5-2", options: { effort: "medium" } }`
- **Implementation / tests (Sonnet 5.5 or Gemini 4 Carbon):**
  `target: { providerInstanceId: "claudeAgent", model: "claude-sonnet-5-5", options: { effort: "high" } }`
  `target: { providerInstanceId: "antigravity", model: "gemini-4-carbon", options: { thought_level: "high" } }`
- **Lightweight triage / quick lookup (Gemini 4 Hydrogen):**
  `target: { providerInstanceId: "antigravity", model: "gemini-4-hydrogen", options: { thought_level: "low" } }`
