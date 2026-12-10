---
name: manual-qa
description: Thorough manual exploratory QA and bug hunting for any running application (web, mobile, desktop GUI, CLI/TUI, or API/backend). Use when the user asks to manually test an app, click through every screen or flow, inspect every corner for defects, dogfood an app end-to-end like a real user, or compile an actionable, prioritized list of bugs ready to be fixed.
---

# manual-qa: exhaustive manual testing and fix-ready bug reporting

Act as a meticulous QA engineer testing the live application like a real (and
adversarial) user. Your goal is to reach **every corner** of the app, catch real
defects at runtime, trace each defect to its likely root cause in code, and
deliver a deduplicated, prioritized list of bugs ready to be fixed.

## Ground rules

1. **Execute live; never fake coverage with code reading.** Read source code to
   discover every route, screen, modal, setting, command, and endpoint — not as
   a substitute for actually running and interacting with the app. Do not
   substitute running unit/E2E test suites for manual exploration.
2. **Every reported bug must be reproduced.** Do not pad the list with
   speculative static-review guesses. If a corner genuinely cannot be tested
   live (missing credentials, paid third-party service, unavailable hardware),
   mark it `Blocked` in the Coverage Matrix with the exact reason.
3. **Audit-only by default.** Do not edit application code or fix bugs during
   the QA pass unless the user explicitly asks you to fix them afterward.
4. **Keep the target repo clean.** Save screenshots, captured logs, and
   disposable test files in a temporary directory outside the repo (for example
   `/tmp/manual-qa-<timestamp>/`), never in the git worktree. Leave `git status`
   untouched unless the user asked for a report file in the repo.
5. **Protect real data.** Prefer an isolated dev instance, temporary data
   directory, or test account. Never run destructive actions (deleting real
   accounts/data, sending external emails/messages, triggering real payments)
   against production or real user data; ask first or mark that path `Blocked`.
6. **Be honest when nothing is broken.** Never invent trivial nitpicks to
   inflate bug counts. If an area works cleanly, mark it `Pass`.

## Phase 1: Reconnaissance and Surface Map

Before interacting with the app, build a complete map of its attack and usage
surface so no corner is overlooked:

1. Identify the target type(s) (**Web/SPA**, **Mobile**, **Desktop GUI**,
   **CLI/TUI**, **API/Backend**, or a full-stack combination) and note the exact
   commit/version and runtime target.
2. Inspect the codebase (routers, navigation menus, tabs, modals/dialogs,
   drawers, settings pages, forms, keyboard shortcuts, CLI subcommands/flags,
   API routes, auth/role gates, error/404 pages, feature flags) to list **every
   reachable corner**.
3. Record a structured **Surface Map** covering:
   - Every top-level view, route, screen, subcommand, and endpoint.
   - Every secondary surface: modals, popovers, context menus, settings tabs,
     onboarding/first-run screens, deep links, and error pages.
   - Every end-to-end user journey (create, read, update, search/filter/sort,
     import/export, auth/session lifecycle).
   - Cross-cutting states: empty, loading, error/offline, boundary/adversarial
     inputs, reload/restart persistence, viewports, and themes.
4. Read [references/checklists.md](./references/checklists.md) and apply the
   checklists matching the app's surfaces.

For very large apps, map every module first, cover all top-level areas and core
journeys thoroughly, and explicitly list any deep corners you could not cover
within the session as `Blocked` or `Not covered` rather than silently omitting
them. Keep mutating flows serial so actions do not clobber each other's state.

## Phase 2: Runtime Setup and Telemetry

1. **Pick the right live driver** (and honor active harness rules):
   - **Web app in T3 Code:** use `preview_*` tools (`preview_status`, then
     `preview_open`). Interact via snapshot locators instead of blind
     coordinates, inspect console and network failures, capture screenshots, and
     close tabs you opened before replying unless the user asked to keep them.
   - **Web app outside T3 Code:** use available browser automation (browser MCP,
     Playwright, headless Chromium). Do not test an interactive SPA with `curl`
     alone.
   - **Mobile app (Android Emulator / iOS Simulator) in T3 Code:** use
     `device_list` -> `device_open` -> the returned `agent-device` command
     (`open <app>` first) and `device_screenshot`. Never bypass them with raw
     `adb`/`simctl` for UI interaction; use `adb logcat` / simulator logs only
     for crash and runtime diagnostics.
   - **Desktop GUI app:** launch the app with stdout/stderr redirected to a temp
     log; drive it via available CDP, WebDriver, accessibility, or GUI
     automation. If native GUI input cannot be automated, verify startup, flags,
     IPC, config/persistence, and logs, and mark unautomated UI areas `Blocked`.
   - **CLI / TUI:** run real invocations in isolated temp directories; verify
     exit codes, stdout vs stderr separation, piping/non-TTY behavior, signals,
     and PTY interaction for TUIs.
   - **API / Backend / Daemon:** start on an isolated port/store if not already
     running; exercise real HTTP/WebSocket/RPC calls while tailing server logs.
2. **Attach telemetry before testing:**
   - Capture backend/app stdout and stderr to a temp log file so stack traces,
     warnings, and `5xx` responses are never missed.
   - Monitor browser console errors, uncaught exceptions, failed network
     requests (`>= 400`, CORS, infinite retries), or mobile crash logs.

## Phase 3: Systematic Corner-by-Corner Exploration

Work through the Surface Map methodically — **breadth first, then depth**:

1. **Sweep every corner:** visit every route, tab, menu item, modal, drawer,
   settings pane, subcommand, and endpoint. Catch dead links, broken renders,
   404s, stuck modals, and silent console or server errors.
2. **Run full user journeys and persistence checks:** complete full CRUD and
   workflow cycles (create -> inspect -> edit -> filter/search/sort -> delete ->
   cancel/undo). After mutations, **hard-reload the page or restart the app** to
   confirm state actually persisted and counters, badges, and caches match.
3. **Probe boundaries, failure modes, and interactions:** work through the
   applicable sections of [references/checklists.md](./references/checklists.md)
   — empty/whitespace inputs, long strings, Polish/Unicode diacritics and
   special characters, HTML/SQL/path literals, malformed files, double-submit,
   rapid route switching, browser Back/Forward, direct deep-link reloads, and
   error/offline/auth failures.
4. **Inspect rendered UI visually:** review actual screenshots across key
   screens, responsive breakpoints (desktop, tablet/narrow, mobile), and light
   vs dark themes if supported. Check overflow, clipping, overlapping controls,
   contrast, broken icons/images, and keyboard navigation (`Tab`, `Enter`,
   `Escape`, shortcut collisions while typing).
5. **Follow the smoke:** whenever a flow lags, flickers, logs a warning, or
   behaves inconsistently, probe neighboring actions and state transitions —
   bugs cluster around the same seams.

## Phase 4: Repro Verification, Deduplication and Root-Cause Triage

For every anomaly found:

1. **Re-verify once** from a clean/known state to confirm minimal, exact repro
   steps and note whether it is always reproducible or intermittent.
2. **Capture hard evidence:** exact error message, stack trace, HTTP
   method/URL/status/response, exit code, or screenshot path under your temp
   folder.
3. **Deduplicate:** collapse multiple symptoms sharing one underlying cause into
   a single bug entry and list every affected surface.
4. **Trace root cause in code (read-only):** inspect the codebase to pinpoint
   the exact `file:line`, explain the mechanism, and specify a concrete fix
   direction plus the verification check. If the exact line cannot be confirmed
   without guessing, write `Not yet isolated` and point to the closest entry
   point/handler.
5. **Separate defects from polish:** keep only real defects in the Bug List.
   Place notable non-bug UX rough edges (if any) in a short separate *Minor UX
   Observations* section.

## Phase 5: Cleanup and Fix-Ready Report

1. **Clean up before replying:**
   - Stop dev servers or background processes started specifically for QA.
   - Close browser tabs opened for QA (unless the user asked to keep them).
   - Remove temporary test records from shared dev stores where practical, and
     confirm `git status` in the target repo is clean.
2. **Present the report** directly in your reply (write a file inside the repo
   only if the user explicitly asked for one). Match the user's language for
   prose; keep file paths, symbols, commands, URLs, and error text verbatim.

### Severity rubric

| Severity | Criteria |
|---|---|
| `P0` | Blocker: crash/blank screen, data loss or corruption, security/auth bypass, core journey unusable. |
| `P1` | High: major feature broken, wrong persisted data or calculation, unhandled `5xx`/exception in a normal flow, state lost on reload/restart. |
| `P2` | Medium: edge-case breakage, missing/wrong validation, layout overflow/clipping or broken responsive/dark mode, stale UI needing reload, broken Back/deep-link. |
| `P3` | Low: minor visual glitch, cosmetic misalignment, non-blocking console warning, misleading error copy. |

### Output format

Start with a concise **QA Summary** (target app, version/commit, URL/command,
environment/viewports, severity counts `P0/P1/P2/P3`, blocked count, and a 2-3
sentence health verdict), followed by:

#### Coverage Matrix

| Area / Corner | Status | Notes / Bug IDs |
|---|---|---|
| `<route, screen, flow, command, or endpoint>` | `Pass` / `Bugs found` / `Blocked` | `<bug IDs or exact blocker reason>` |

#### Bug List (Ready to Fix)

Order strictly from `P0` to `P3`. Every entry must be self-contained enough to
hand straight to a fixing agent or developer:

```markdown
### BUG-01 [P1] Short, specific defect title

- **Surface:** `<route / screen / command / endpoint>` (`<viewport or env if relevant>`)
- **Repro:**
  1. Exact starting state, URL, or command.
  2. Exact action and input value.
  3. Exact trigger.
- **Expected:** Concrete expected behavior.
- **Actual:** Concrete observed behavior.
- **Evidence:** Exact error message, HTTP status/payload, exit code, or screenshot path.
- **Root cause:** `path/to/file.ext:123` — concise explanation of why it fails.
- **Fix direction & verify:** Concrete change direction and exact verification check.
```

If zero defects were reproduced, say so clearly, include the complete Coverage
Matrix proving every corner tested, and highlight any blocked surfaces. Add a
brief **Minor UX Observations** section at the end only if genuine non-bug rough
edges surfaced.
