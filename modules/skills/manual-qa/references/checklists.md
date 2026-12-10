# Manual QA Edge-Case Checklists

Select every section that applies to the target application during Phase 1 and
Phase 3 of `manual-qa`. Check items live — never assume they pass from code
alone.

## 1. Web / SPA

- **Routing & navigation:**
  - Click every top-level nav item, sub-nav, tab, breadcrumb, dropdown item, and
    footer link.
  - Visit an unknown route (`/does-not-exist`) and malformed dynamic IDs
    (`/items/invalid-id`) — verify clean 404/fallback instead of crash.
  - Perform a **hard reload** directly on nested/dynamic routes (catches missing
    SPA fallback and broken client-only hydration/state assumptions).
  - Test browser **Back / Forward** after opening modals, submitting forms,
    deleting items, and changing filters/tabs.
  - Check URL query/hash synchronization (filters, search, page, active tab):
    do shared/reloaded URLs restore the exact view?
- **Console & network hygiene:**
  - Zero `console.error`, uncaught exceptions, or unhandled promise rejections.
  - Zero framework hydration mismatches or infinite render/effect loops.
  - Zero unexpected `4xx`/`5xx`, CORS, CSP, mixed-content, or stuck pending
    requests (check background polling too).
- **Storage & sessions:**
  - First-run experience with clean `localStorage`, `sessionStorage`, and
    cookies.
  - Expired/invalid session handling: clean redirect to login without infinite
    redirect loops, preserving intended destination if supported.
  - Logout clears sensitive cached UI state (hitting Back after logout does not
    expose private screens or stale user data).
- **Visual, layout & responsive:**
  - Inspect screenshots at desktop (`1440x900`), tablet/narrow (`768x1024`), and
    mobile (`375x812`).
  - Check for unintended horizontal scroll (`scrollWidth > clientWidth`),
    clipped/overlapping text or buttons, off-screen popovers/tooltips, modals
    taller than the viewport without inner scrolling, and sticky headers hiding
    focused inputs or anchor headings.
  - Switch light/dark theme (and system preference if supported): look for
    invisible text, low-contrast badges, hardcoded white/black backgrounds, or
    unreadable icons.
  - Check broken images, missing SVGs/fonts, and layout shift during load.
- **Keyboard & accessibility:**
  - Navigate primary forms and menus via `Tab` / `Shift+Tab`, `Enter`, `Space`,
    and arrow keys; verify visible focus rings and logical tab order.
  - Verify `Escape` closes modals, drawers, and menus cleanly and restores focus.
  - Verify global keyboard shortcuts do **not** hijack keystrokes while typing
    in `<input>`, `<textarea>`, or `contenteditable` fields.

## 2. Mobile (Android / iOS)

- **Navigation & lifecycle:**
  - Exercise every screen, tab, drawer, bottom sheet, and dialog.
  - Test system **Back** button/gesture on every screen, nested view, and open
    modal/sheet (no dead-ends, no accidental app exit mid-flow).
  - Test deep links, backgrounding -> resuming, and cold restart persistence.
  - Check orientation changes and system font scaling where supported.
- **Touch, keyboard & insets:**
  - Verify status bar, notch/cutout, and bottom gesture/navigation bars never
    overlap headers, FABs, or bottom inputs.
  - Focus inputs near the bottom of forms: does the view scroll so the active
    input and submit button remain visible above the virtual keyboard? Does
    tapping outside or pressing Done dismiss the keyboard cleanly?
  - Check nested scroll areas, pull-to-refresh, and tap-target crowding.
- **Permissions, offline & diagnostics:**
  - Deny optional/required permissions and verify graceful fallback + clear
    recovery path instead of crash or silent no-op.
  - Test offline / unreachable backend transitions and recovery once back online.
  - Inspect `adb logcat` / simulator logs for uncaught exceptions, ANRs, or
    repeated error spam.

## 3. Desktop GUI

- **Window & lifecycle:**
  - Cold start with empty config/state directory (first-run defaults) and restart
    with saved state.
  - Resize to minimum and maximized dimensions; check layout reflow, clipping,
    and scrollbars.
  - Close/quit cleanly: verify unsaved-changes prompts work and no orphaned
    background helpers remain.
- **Menus, dialogs & shortcuts:**
  - Exercise menu bar, context menus, tray icon (if present), and documented
    shortcuts.
  - File open/save dialogs: cancel midway, pick non-ASCII path, non-existent
    path, or read-only directory.
- **Runtime hygiene:**
  - Check stdout/stderr for unhandled exceptions, graphics/Wayland/X11 errors,
    missing assets, or corrupt config recovery.

## 4. CLI / TUI

- **Invocation & help:**
  - Run with no args, `--help` / `-h` (root and every subcommand), `--version`,
    unknown flags, missing required args, duplicate/conflicting flags, and
    invalid option values.
  - Verify documented examples and flags in `--help` match actual behavior.
- **Exit codes & streams:**
  - Exit code `0` on success, non-zero on every error path.
  - Machine-readable output (`--json`, `--quiet`, piped stdout) stays clean on
    `stdout`; errors, prompts, and progress go to `stderr`.
  - Test non-TTY stdin/stdout (`echo ... | cmd`, `cmd | head -n 1`, `NO_COLOR=1`)
    for broken pipe errors, hanging prompts, or leaked ANSI escapes.
- **Paths, inputs & signals:**
  - Filenames with spaces, quotes, leading dashes (`--file`), Unicode, symlinks,
    missing files, directories passed where files are expected, read-only
    targets, and empty files.
  - Send `SIGINT` mid-operation: confirm clean exit, restored terminal mode
    (for TUIs), and no half-written corrupt outputs or leaked temp files.
- **TUI specifics:**
  - Test in a small terminal (`80x24`) and resize live; verify keybindings,
    scrolling, selection bounds, and clean screen restore on exit.

## 5. API / Backend / Service

- **Validation & malformed payloads:**
  - Missing required fields, `null`, wrong types (string for int, array for
    object), unknown extra fields, empty body, invalid JSON, wrong/missing
    `Content-Type`, and unexpected HTTP methods (`405`).
  - Pagination & query params: `limit=0`, `limit=-1`, huge `limit`, negative
    offset, invalid cursor/sort field/filter operator.
- **Status codes & error leakage:**
  - Client mistakes return `4xx` (`400`/`401`/`403`/`404`/`409`/`422`), never
    `500`.
  - Error responses use a consistent schema and never leak stack traces, SQL
    queries, internal file paths, or secrets.
- **Auth, authorization & tenant isolation:**
  - Missing token, invalid/expired token, wrong role/scope, and cross-user
    resource access by ID (IDOR on GET/PUT/PATCH/DELETE).
- **Concurrency, idempotency & durability:**
  - Replay identical POST/PUT/DELETE requests (double-submit safety).
  - Send overlapping writes to the same record; verify no silent corruption or
    unhandled lock/constraint `500`.
  - Restart the service and verify committed data survives intact.
  - For WebSockets/SSE: verify disconnect, reconnect, and auth expiration.

## 6. Forms, Inputs and Files (Cross-Cutting)

- **Empty & whitespace:** submit completely empty form, spaces-only (`"   "`),
  and values with leading/trailing spaces or embedded newlines.
- **Boundaries:** 1-character value, very long string (500+ chars in titles,
  bios, notes, search bars), `0`, `-1`, negative currency/quantities, decimals,
  very large numbers, invalid/boundary dates (leap day, past/future limits,
  timezone shifts).
- **Special characters & safety:**
  - Polish/Unicode diacritics (`zażółć gęślą jaźń`), combining characters, RTL
    text, quotes (`"`, `'`, `` ` ``), backslashes (`\`), and multiline text.
  - Literal markup/injection strings (`<img src=x onerror=alert(1)>`,
    `' OR '1'='1`, `../secret`, `%20#?/`) — verify they are safely escaped or
    rejected, never rendered as live HTML/JS or breaking routes/queries.
- **File upload / import / export:**
  - 0-byte file, wrong MIME/extension, truncated/malformed JSON/CSV/binary,
    oversized file, filename with spaces and Unicode, duplicate filename, and
    export -> re-import round-trip fidelity.

## 7. State, Concurrency and Failure Modes (Cross-Cutting)

- **Cardinality & empty states:** 0 items (clean empty state, no broken charts
  or NaN totals), 1 item (singular/plural & delete-last-item transition), many
  items (pagination, sorting, filtering, search with 0 matches, clearing
  search/filters).
- **Rapid interactions & races:**
  - Double-click Submit, Save, Create, and Delete buttons (catches duplicate
    records and unhandled second-click errors).
  - Switch tabs/routes rapidly while network requests are in flight (catches
    stale responses overwriting the active screen).
  - Open an edit modal, type partial changes, cancel/close, and reopen (verify
    dirty draft state did not leak into the next item).
- **Synchronization & persistence:**
  - After every create/edit/delete, check all derived UI: sidebar lists,
    counts/badges, totals, breadcrumbs, search index, and detail views.
  - Hard-reload / restart after writes to verify persistence and ordering.
- **Failure recovery:**
  - Trigger a failing request (invalid input, server `5xx`, or disconnected
    backend): verify a clear error appears, spinners stop, user-entered form
    data is not wiped, and optimistic updates roll back accurately.
