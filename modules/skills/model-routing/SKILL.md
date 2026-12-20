---
name: model-routing
description: Evidence-backed model capability profiles, role-based routing matrix, and cross-model review policy across active T3 Code providers (Claude Fable 5.2, Claude Opus 5.5, Claude Sonnet 5.5, Gemini 4 Carbon, Gemini 4 Neon, Gemini Helium, Gemini 4 Hydrogen, Antigravity Orchestrator modes, Pi cloud/local models, and optional providers when enabled). Use whenever choosing models for delegated tasks, planning multi-agent work, running todo-orchestrator or council waves, or when the user asks to route tasks by model strengths, preserve quotas, or apply the model role matrix.
---

# model-routing: model strengths, role routing, and quota discipline

Route each task to the model whose verified strengths and quota pool match the work instead of defaulting every prompt or worker to a single model.

## 1. Model strengths and profiles

Verified strengths and quota characteristics across the models configured in T3 Code (`orchestrator_capabilities`) and Nix (`modules/impl/ai.nix`):

| Model | Target (`providerInstanceId` / `model`) | Valid reasoning option | Best at | Watch-outs / quota |
|---|---|---|---|---|
| **Claude Fable 5.2** | `claudeAgent` / `claude-fable-5-2` | `effort`: `low`..`ultrathink` (default `medium`) | Anthropic's highest-ceiling frontier model (1M ctx / 128K out): hardest open-ended/ambiguous SWE (SWE Atlas v1.1 80.5%, FrontierSWE v2 69.9%, FrontierCode 2.0 49.1%), complex math/science (Terminal-Bench-Science 74.6%), computer use (OSWorld 2.1 89.3%), and top-tier WebDev / UI/UX design & visual layout (Code Arena WebDev ~1818 Elo). | Separate, tight usage cap ("Fable limit", ~2x Opus cost, heavy thinking tokens). Reserve strictly for high-stakes UI/UX design, hard architectural escalations, and tough research; never use for routine CLI/backend/test plumbing. |
| **Claude Opus 5.5** | `claudeAgent` / `claude-opus-5-5` (fallback: `antigravity` / `claude-opus-5-5`) | `effort`: `low`..`ultrathink` (`thought_level`: `low`..`high` on Antigravity) | Anthropic's premier daily-driver engineering model: long-running agentic coding (SWE-bench Pro ~89.9%), hard Rust/crypto/concurrency invariants, clean low-boilerplate code (low bug and code-smell density), polished frontend/UI implementation with fewer first-pass layout bugs, strong prompt-injection resistance, and deep cross-family reviews. | Higher quota burn than Sonnet 5.5; avoid spending on trivial lookups or simple mechanical edits. |
| **Claude Sonnet 5.5** | `claudeAgent` / `claude-sonnet-5-5` (fallback: `antigravity` / `claude-sonnet-5-5`) | `effort`: `low`..`ultrathink` (default `high`; `thought_level`: `low`..`high` on Antigravity) | Anthropic's fast CLI and structured-coding workhorse (~30% faster than Sonnet 5, half Opus cost): standout live shell/terminal execution (Terminal-Bench 4.0 70.6%, ahead of Opus 5.5), strong scoped SWE (SWE-bench Pro 81.3%), atomic PRs, CI/build fixes, tests, and document/layout work. | Can drift or over-assert on deeply ambiguous greenfield architecture; strongest with a clear spec and definition of done. |
| **Gemini 4 Carbon** | `antigravity` / `gemini-4-carbon` | `thought_level`: `low`, `medium`, `high` (**no `xhigh`**) | Google's heaviest deep-reasoning and cybersecurity flagship: standout vulnerability discovery, root-cause patching, and defensive security (SEC-bench Pro 88.2%, CWE-bench 71.0%, ExploitGym 54.8%; avoids Claude AUP false positives), strong long-horizon terminal engineering (Terminal-Bench 4.0 65.2%), formal proofs, and exhaustive verification loops. | Slowest Gemini (~2x Neon latency) and heaviest consumer of Antigravity's rolling 5-hour quota. Never use for bulk/routine edits; reserve for hard security audits, formal proofs, and architectural deadlocks. |
| **Gemini 4 Neon** | `antigravity` / `gemini-4-neon` | `thought_level`: `low`, `medium`, `high`, `xhigh` (default `high`) | Google's balanced frontier daily driver and orchestrator (1M ctx): matches Carbon's peak intelligence index (~60-61) at ~2x faster completion and lower token overhead; excels at multi-agent orchestration (`todo-orchestrator`), 1M-context whole-repo audits, complex multi-file refactoring, cross-file bug hunts, defensive security reviews, and reviewing Claude PRs. | Harness-sensitive (strongest inside native Antigravity); use `xhigh` selectively to preserve the 5-hour Antigravity quota pool. |
| **Gemini Helium** | `antigravity` / `gemini-helium` | `thought_level`: `low`, `medium`, `high`, `xhigh` (default `high`) | Google's high-efficiency workhorse and direct successor to Hydrogen at the same cost tier (>40% fewer output tokens, ~2x faster than Neon, 1M ctx): disciplined scoped code edits (>50% fewer unrequested actions/fabricated claims, 54% fewer repeat reads, 40% fewer reverted edits vs Hydrogen), strong WebDev (Code Arena WebDev 1755), parallel subagent SWE (SWE-sweep Antigravity CLI 18.9%, Terminal-Bench 4.1 60.0%), long-context retrieval (GraphWalks 86.8%), and multimodal/video (Video-MME-v2 64.6%). | Keep at `medium`/`high`/`xhigh` for code edits (`low` trades away precision); escalate deeply ambiguous architecture to Neon, Opus 5.5, or Carbon. |
| **Gemini 4 Hydrogen** | `antigravity` / `gemini-4-hydrogen` | `thought_level`: `low`, `medium`, `high`, `xhigh` (default `high`) | Previous fast/lightweight Gemini tier; strictly superseded by `gemini-helium` at the same cost with lower coding/discipline scores (SWE-sweep 13.5% vs 18.9%, WebDev 1699 vs 1755) and ~40% more output tokens. | Legacy fallback only when `gemini-helium` is rate-limited/unavailable or explicitly pinned. |
| **Orchestrator (Neon / Carbon)** | `antigravity` / `gemini-pro-orchestrator-neon` or `gemini-pro-orchestrator` | *(built-in; no `thought_level`)* | Antigravity's built-in planner + fast-executor pairing (Neon or Carbon plans and recovers while Helium/Hydrogen executes edits and tests). Quota-efficient for single-session multi-step implementation. | Less suited for pure read-only reviews or tasks needing explicit `thought_level` tuning. |
| **Pi cloud & local models** | `pi` / `ollama/kimi-k3:cloud`, `basalt-qwen4/qwen4-35b-a3b`, `ninfer-qwen4/qwen4-35b-a3b`, `ollama/ornith:35b` | `thinking`: `off`..`high` (`kimi-k3`); `off`, `low`, `high`, `xhigh` (`qwen4`) | `kimi-k3:cloud`: 1M-ctx multimodal ~3T MoE for long-horizon coding when cloud subscriptions are unavailable. Local `qwen4-35b-a3b` (131K ctx, on-demand RTX 5060): private/offline work, zero-quota fallback, and uncensored/abliterated red-teaming (Basalt NVFP4 adds vision; NInfer Looped v2.2 is text-only). `ornith:35b`: agentic-coding 35B-A3B MoE (~21 GB quantized). | Local `qwen4` services are mutually exclusive and hold the 8 GiB dGPU VRAM while active; `ornith:35b` spills past 8 GiB VRAM. |

Note for standalone CLI setups outside T3 Code (`prime-agent`, `opencode2` when enabled): `glm-5.3-flash:cloud` is stronger on multi-file debugging logic, while `deepseek-v4.1-flash` prioritizes raw generation throughput and cheap cached prototyping.

## 2. Fixed role matrix

| Role / task type | Primary target (`providerInstanceId` / `model`) | Default reasoning option | When to use |
|---|---|---|---|
| **High-stakes UI/UX design, visual prototypes, hardest escalations** | `claudeAgent` / `claude-fable-5-2` | `effort: "medium"` (UI/copy); `"high"` or `"xhigh"` (hard escalations) | Design critique, layout/interaction proposals, distinctive interactive A/B/C HTML mockups (`html_render`), microcopy, multi-repo architectural migrations, deep math/science, and stubborn bugs that defeated Opus 5.5 or Neon. **Hard boundary:** protect Fable's separate quota — never dispatch routine CLI, backend, mechanical refactors, or test-plumbing tasks to `claude-fable-5-2`. |
| **Daily-driver architecture, specs, hard Rust / crypto / concurrency, polished frontend code** | `claudeAgent` / `claude-opus-5-5` | `effort: "high"` (`"xhigh"` for deep design or gnarly invariants) | System design, RFCs/specs, tricky borrow-checker/lifetime/async races, cryptography, security-critical data integrity, clean production UI/fullstack implementation, subtle root-cause fixes. |
| **Deep cybersecurity audits, vulnerability patching, formal proofs, stubborn deadlocks** | `antigravity` / `gemini-4-carbon` | `thought_level: "medium"` (`"high"` for deep audits/proofs; no `xhigh`) | Vulnerability discovery, CWE root-cause patching, defensive security / CTF analysis (avoids Claude AUP false positives), formal proofs, and deep root-cause verification when Neon or Opus stalls. Keep selective due to latency and 5-hour quota burn. |
| **Orchestration, 1M-context whole-repo analysis, complex multi-file refactors** | `antigravity` / `gemini-4-neon` | `thought_level: "high"` (`"xhigh"` only for multi-module root-cause or complex security audits) | Coordinating multi-agent waves (`todo-orchestrator`), whole-repo audits, cross-file bug hunts, complex multi-file refactoring, defensive security reviews, and reviewing Claude PRs. |
| **Bulk implementation, scoped bug fixes, parallel subagents, CLI/CI fixes, webdev iteration, tests** | `claudeAgent` / `claude-sonnet-5-5` or `antigravity` / `gemini-helium` | `effort: "high"` (`claude-sonnet-5-5`) / `thought_level: "high"` (`gemini-helium`; `"xhigh"` for tough sweeps) | Well-scoped specs, parallel worker swarms, targeted code edits, shell/CLI/CI fixes (Sonnet 5.5 leads terminal loops), webdev components and API/SQL scaffolding (Helium excels at edit discipline and WebDev speed), ports, mechanical refactors, unit/integration/E2E tests. Prefer `gemini-helium` over `gemini-4-hydrogen` and over `gemini-4-carbon` here. |
| **Lightweight Q&A, quick lookups, log/repo triage, recurring scanners** | `antigravity` / `gemini-helium`, `antigravity` / `gemini-4-hydrogen` (legacy fallback), or healthy `opencode` free models | `thought_level: "low"` (triage/lookups) or `"medium"` (light edits) | Fast questions, repo/PR status checks, 1M-context log summaries, low-stakes recurring `schedule_task` monitors. Never burn `xhigh`, `claude-fable-5-2`, `claude-opus-5-5`, or `gemini-4-carbon` on trivial lookups. |
| **Private / offline / uncensored local work or zero-quota fallback** | `pi` / `basalt-qwen4/qwen4-35b-a3b` (text+image), `pi` / `ninfer-qwen4/qwen4-35b-a3b` (text-only), or `pi` / `ollama/kimi-k3:cloud` | `thinking: "high"` | Private local files, offline sessions, uncensored/abliterated security red-teaming (`qwen4`), or open-weight cloud fallback (`kimi-k3:cloud`) when Claude and Antigravity are unavailable. |

## 3. Pre-dispatch rules

1. **Discover live availability once:** Call `orchestrator_capabilities` once per thread before the first `delegate_task` to confirm which providers and models are enabled, authenticated, and healthy. Never target disabled providers (such as `codex` or disabled `opencode`) or unauthenticated/rate-limited models.
2. **Honor explicit user choices:** If the user explicitly names a provider, model, or reasoning level, use it exactly — if it is unavailable, report the exact error and stop rather than silently substituting another model.
3. **Fit reasoning effort to complexity:** Use `low`/`medium` for lookups, triage, summaries, and small scoped edits; `high` as the default for engineering work; reserve `xhigh`/`max`/`ultrathink` for deep architecture, multi-module audits, or bugs that defeated a `high` pass. Remember `gemini-4-carbon` and Antigravity-hosted Claude models cap at `thought_level: "high"` (no `xhigh`).
4. **Integrate with `todo-orchestrator` and `council`:**
   - In `todo-orchestrator`, assign each `## Backlog` item by domain (high-stakes UI/UX design or hard escalation -> `claude-fable-5-2`; hard Rust/crypto/spec -> `claude-opus-5-5`; deep security/CWE audit -> `gemini-4-carbon`; whole-repo/cross-cutting refactor or orchestration -> `gemini-4-neon`; routine feature/test/CLI/webdev/parallel worker -> `claude-sonnet-5-5` or `gemini-helium`) instead of blind round-robin rotation.
   - Do not spend `claude-fable-5-2` or `gemini-4-carbon` on routine backlog slices even when other slots are busy.
   - In `council`, pick distinct flagship models across active families (`claude-opus-5-5` / `claude-fable-5-2` + `gemini-4-neon` / `gemini-4-carbon`), and prefer `gemini-helium` (`thought_level: "xhigh"`) or `claude-sonnet-5-5` over legacy `gemini-4-hydrogen` when adding a faster seat.

## 4. Cross-family review (`Generator != Reviewer`)

Before merging non-trivial PRs (or when running targeted review without a full `council`), review with a **different model family** than the author:

- **Authored by Claude (`fable-5-2`, `opus-5-5`, `sonnet-5-5`)** -> read-only review by `antigravity` / `gemini-4-neon` (`thought_level: "high"`) for regressions and cross-file side effects, `antigravity` / `gemini-4-carbon` (`thought_level: "high"`) for security/auth/crypto-sensitive diffs, or `antigravity` / `gemini-helium` (`thought_level: "high"`) for fast scoped diff checks.
- **Authored by Gemini (`gemini-4-carbon`, `gemini-4-neon`, `gemini-helium`, `gemini-4-hydrogen`, or Orchestrator modes)** -> read-only review by `claudeAgent` / `claude-opus-5-5` (`effort: "high"`) for architecture/invariants/edge cases, `claudeAgent` / `claude-sonnet-5-5` (`effort: "high"`) for fast diff/CLI checks, or `antigravity` / `claude-opus-5-5` (`thought_level: "high"`) when `claudeAgent` is unavailable.
- For multi-seat consensus rounds, follow the `council` skill.

## 5. Quota protection and fallback policy

1. **Keep delegated slices small and push early:** Instruct every coding worker to commit and push after each logical fix (or open an early draft PR) so completed commits are never stranded locally if a subscription or model quota trips mid-run.
2. **React cleanly to quota exhaustion or auth outages:** When a delegated run fails with a rate/weekly/model limit error (for example, `You've hit your weekly limit` or `You've hit your Fable limit`) or an unauthenticated provider:
   - Do not retry the exhausted model in a loop.
   - Rescue any already-committed work from the worker's worktree/branch.
   - For **unpinned** tasks (where the user did not require that exact model), route subsequent dispatches to the next healthy fallback for that role:
     - `claudeAgent/claude-fable-5-2` unavailable -> `claudeAgent/claude-opus-5-5` (`effort: "xhigh"`) or `antigravity/claude-opus-5-5` (`thought_level: "high"`) for architecture/UI implementation, `antigravity/gemini-4-carbon` (`thought_level: "high"`) for deep reasoning, or pause pure design tasks until the reset time reported in the error.
     - `claudeAgent/claude-opus-5-5` unavailable -> `antigravity/claude-opus-5-5` (`thought_level: "high"`, if healthy) or `antigravity/gemini-4-neon` (`thought_level: "high"`).
     - `claudeAgent/claude-sonnet-5-5` unavailable -> `antigravity/claude-sonnet-5-5` (`thought_level: "high"`, if healthy) or `antigravity/gemini-helium` (`thought_level: "high"`).
     - `antigravity/gemini-4-carbon` exhausted -> `antigravity/gemini-4-neon` (`thought_level: "xhigh"`) for security/deep audits or `claudeAgent/claude-opus-5-5` (`effort: "xhigh"`).
     - `antigravity/gemini-4-neon` exhausted -> `claudeAgent/claude-opus-5-5` (`effort: "high"`) for orchestration/deep audits or `antigravity/gemini-helium` (`thought_level: "xhigh"`) for scoped code work.
     - `antigravity/gemini-helium` exhausted -> `claudeAgent/claude-sonnet-5-5` (`effort: "high"`) or `antigravity/gemini-4-hydrogen` (`thought_level: "high"`).
     - Both Claude and Antigravity exhausted/offline -> `pi/ollama/kimi-k3:cloud` (`thinking: "high"`) or local `pi/basalt-qwen4/qwen4-35b-a3b` / `pi/ninfer-qwen4/qwen4-35b-a3b` (`thinking: "high"`).
   - For **user-pinned** models, stop and report the exact provider error or reset timestamp.

## 6. Quick `delegate_task` target examples

- **UI/UX design or hard escalation (Fable 5.2):**
  `target: { providerInstanceId: "claudeAgent", model: "claude-fable-5-2", options: { effort: "medium" } }`
- **Hard Rust / architecture / daily-driver engineering (Opus 5.5):**
  `target: { providerInstanceId: "claudeAgent", model: "claude-opus-5-5", options: { effort: "high" } }`
- **Deep cybersecurity audit / vulnerability patching / formal proof (Gemini 4 Carbon):**
  `target: { providerInstanceId: "antigravity", model: "gemini-4-carbon", options: { thought_level: "high" } }`
- **Orchestration / 1M-context repo review (Gemini 4 Neon):**
  `target: { providerInstanceId: "antigravity", model: "gemini-4-neon", options: { thought_level: "high" } }`
- **Scoped implementation / CLI / webdev / parallel workers / tests (Sonnet 5.5 or Gemini Helium):**
  `target: { providerInstanceId: "claudeAgent", model: "claude-sonnet-5-5", options: { effort: "high" } }`
  `target: { providerInstanceId: "antigravity", model: "gemini-helium", options: { thought_level: "high" } }`
- **Lightweight triage / quick lookup (Gemini Helium):**
  `target: { providerInstanceId: "antigravity", model: "gemini-helium", options: { thought_level: "low" } }`
- **Private / offline / uncensored local fallback (Pi Basalt Qwen4):**
  `target: { providerInstanceId: "pi", model: "basalt-qwen4/qwen4-35b-a3b", options: { thinking: "high" } }`
