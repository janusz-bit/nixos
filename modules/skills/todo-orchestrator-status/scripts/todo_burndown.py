#!/usr/bin/env python3
"""Generate a live TODO.md status summary and interactive T3-themed HTML burndown dashboard.

Stdlib-only, read-only against the target repository (fetches origin/<default-branch>
to FETCH_HEAD unless --no-fetch is set). Works with any repository that tracks tasks
in TODO.md (especially repos using $todo-orchestrator).
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import subprocess
import sys
from collections import Counter, OrderedDict
from pathlib import Path
from typing import Any


I18N: dict[str, dict[str, str]] = {
    "pl": {
        "page_title": "{repo} TODO.md — liczba zadań i spalanie backlogu",
        "kpi_remaining": "Pozostało zadań",
        "kpi_peak": "Szczyt backlogu",
        "kpi_merged": "Scalone PR-y (kod)",
        "kpi_reduction": "Redukcja od szczytu",
        "in_file_pill": "{n} w pliku",
        "deferred_pill": "+{n} odłoż.",
        "as_of": "stan na {ts}",
        "pending_sync_sub": "PR #{pr} scalony, czeka na sync",
        "peak_sub": "{ts} (maks. w pętli)",
        "since_sub": "od {ts}",
        "reduction_sub": "{peak} → {cur} zadań (−{diff})",
        "growth_sub": "{peak} → {cur} zadań",
        "tab_orch": "Pętla ({span})",
        "tab_rate": "Tempo PR/h",
        "tab_full": "Cała historia",
        "orch_title": "Spalanie backlogu {todo} ({repo})",
        "orch_sub": "{start} → {end} · {n} commitów {todo} na {ref}",
        "rate_title": "Tempo scalania PR-ów z kodem (na godzinę)",
        "rate_sub": "Łącznie {code} PR-ów z kodem od {start} (bez {sync} PR-ów sync {todo})",
        "full_title": "Cała historia pliku {todo} ({span})",
        "full_sub": "Stan na koniec każdego dnia z commitami ({days} dni na {ref})",
        "phase_growth": "Wzrost (Hydra)",
        "phase_growth_short": "Hydra",
        "phase_bugfix": "Bug-fix-only",
        "phase_bugfix_short": "Bug-fix",
        "phase_full": "Full backlog",
        "phase_full_short": "Full",
        "phase_active": "Spalanie backlogu",
        "leg_total": "Łącznie zadań",
        "leg_active": "Aktywny Backlog (bug-fix-only)",
        "leg_deferred": "Odłożone funkcje ({n})",
        "leg_now": "Teraz: {n} ({tag})",
        "leg_pending": "Po scaleniu PR #{pr} ({n})",
        "leg_rate_hydra": "Przed bug-fix-only",
        "leg_rate_bugfix": "Bug-fix-only",
        "leg_rate_full": "Full backlog",
        "leg_rate_single": "Scalone PR-y z kodem / h",
        "leg_daily": "Pozycji w {todo} na koniec dnia",
        "leg_daily_now": "Dzisiaj: {n}",
        "queue_title": "Pozostała kolejka ({n} zadań w {todo})",
        "queue_title_empty": "Kolejka pusta (0 otwartych zadań w {todo})",
        "queue_sub": "{mode} · {prs} otwartych PR-ów · {workers} aktywnych workerów",
        "queue_empty_msg": "Brak otwartych pozycji pod ## Backlog.",
        "deferred_heading": "Odłożone funkcje ({n})",
        "tt_total": "Łącznie",
        "tt_backlog": "Backlog",
        "tt_deferred": "Odłożone",
        "tt_prs": "Scalone PR-y (kod)",
        "tt_items": "Pozycji w {todo}",
        "peak_lbl": "Szczyt: {n}",
        "peak_rate_lbl": "Szczyt: {n} PR/h",
        "bug_lbl": "{n} błąd",
        "bugs_lbl": "{n} błędy",
        "badge_pr": "PR #{pr}",
        "badge_wip": "W trakcie",
        "badge_merged": "Scalony PR #{pr}",
        "badge_deferred": "Odłożone",
        "other_area": "Inne",
        "months": "sty,lut,mar,kwi,maj,cze,lip,sie,wrz,paź,lis,gru",
    },
    "en": {
        "page_title": "{repo} TODO.md — task count and backlog burndown",
        "kpi_remaining": "Remaining tasks",
        "kpi_peak": "Backlog peak",
        "kpi_merged": "Merged code PRs",
        "kpi_reduction": "Drop from peak",
        "in_file_pill": "{n} in file",
        "deferred_pill": "+{n} deferred",
        "as_of": "as of {ts}",
        "pending_sync_sub": "PR #{pr} merged, awaiting sync",
        "peak_sub": "{ts} (loop peak)",
        "since_sub": "since {ts}",
        "reduction_sub": "{peak} → {cur} tasks (−{diff})",
        "growth_sub": "{peak} → {cur} tasks",
        "tab_orch": "Loop ({span})",
        "tab_rate": "PR Rate (/h)",
        "tab_full": "Full history",
        "orch_title": "{todo} backlog burndown ({repo})",
        "orch_sub": "{start} → {end} · {n} {todo} commits on {ref}",
        "rate_title": "Merged code PR velocity (per hour)",
        "rate_sub": "{code} code PRs merged since {start} (excluding {sync} {todo} sync PRs)",
        "full_title": "Full {todo} history ({span})",
        "full_sub": "End-of-day snapshots ({days} active days on {ref})",
        "phase_growth": "Growth (Hydra)",
        "phase_growth_short": "Hydra",
        "phase_bugfix": "Bug-fix-only",
        "phase_bugfix_short": "Bug-fix",
        "phase_full": "Full backlog",
        "phase_full_short": "Full",
        "phase_active": "Backlog burndown",
        "leg_total": "Total tasks",
        "leg_active": "Active Backlog (bug-fix-only)",
        "leg_deferred": "Deferred features ({n})",
        "leg_now": "Now: {n} ({tag})",
        "leg_pending": "After PR #{pr} ({n})",
        "leg_rate_hydra": "Before bug-fix-only",
        "leg_rate_bugfix": "Bug-fix-only",
        "leg_rate_full": "Full backlog",
        "leg_rate_single": "Merged code PRs / h",
        "leg_daily": "Items in {todo} at end of day",
        "leg_daily_now": "Today: {n}",
        "queue_title": "Remaining queue ({n} tasks in {todo})",
        "queue_title_empty": "Queue empty (0 open tasks in {todo})",
        "queue_sub": "{mode} · {prs} open PRs · {workers} active workers",
        "queue_empty_msg": "No open items under ## Backlog.",
        "deferred_heading": "Deferred features ({n})",
        "tt_total": "Total",
        "tt_backlog": "Backlog",
        "tt_deferred": "Deferred",
        "tt_prs": "Merged code PRs",
        "tt_items": "Items in {todo}",
        "peak_lbl": "Peak: {n}",
        "peak_rate_lbl": "Peak: {n} PR/h",
        "bug_lbl": "{n} bug",
        "bugs_lbl": "{n} bugs",
        "badge_pr": "PR #{pr}",
        "badge_wip": "In progress",
        "badge_merged": "Merged PR #{pr}",
        "badge_deferred": "Deferred",
        "other_area": "Other",
        "months": "Jan,Feb,Mar,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec",
    },
}


def run_git(repo: Path, args: list[str], check: bool = True) -> str:
    proc = subprocess.run(
        ["git", "-C", str(repo), *args],
        capture_output=True,
        text=True,
        errors="replace",
    )
    if check and proc.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {proc.stderr.strip()}")
    return proc.stdout


def detect_default_branch(repo: Path, override: str | None) -> str:
    if override:
        return override
    ref = run_git(repo, ["symbolic-ref", "refs/remotes/origin/HEAD"], check=False).strip()
    if ref.startswith("refs/remotes/origin/"):
        return ref.removeprefix("refs/remotes/origin/")
    for cand in ("main", "master"):
        if run_git(repo, ["rev-parse", "--verify", f"refs/remotes/origin/{cand}"], check=False).strip():
            return cand
        if run_git(repo, ["rev-parse", "--verify", f"refs/heads/{cand}"], check=False).strip():
            return cand
    head = run_git(repo, ["rev-parse", "--abbrev-ref", "HEAD"], check=False).strip()
    return head or "main"


def resolve_ref(repo: Path, branch: str, no_fetch: bool) -> tuple[str, str]:
    has_origin = bool(run_git(repo, ["remote", "get-url", "origin"], check=False).strip())
    if has_origin and not no_fetch:
        proc = subprocess.run(
            ["git", "-C", str(repo), "fetch", "origin", branch, "-q"],
            capture_output=True,
            text=True,
        )
        if proc.returncode == 0:
            return "FETCH_HEAD", f"origin/{branch}"
    for ref, label in (
        (f"origin/{branch}", f"origin/{branch}"),
        (branch, branch),
        ("HEAD", "HEAD"),
    ):
        if run_git(repo, ["rev-parse", "--verify", ref], check=False).strip():
            return ref, label
    raise RuntimeError(f"Could not resolve branch '{branch}' in {repo}")


def batch_read_blobs(repo: Path, specs: list[str]) -> list[str]:
    """Read many git `<commit>:<path>` blobs in a single `git cat-file --batch` call."""
    if not specs:
        return []
    proc = subprocess.Popen(
        ["git", "-C", str(repo), "cat-file", "--batch"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )
    assert proc.stdin is not None and proc.stdout is not None
    payload = ("\n".join(specs) + "\n").encode("utf-8")
    proc.stdin.write(payload)
    proc.stdin.close()

    results: list[str] = []
    for _ in specs:
        header = proc.stdout.readline()
        if not header:
            results.append("")
            continue
        parts = header.decode("utf-8", errors="replace").strip().split()
        if len(parts) >= 3 and parts[1] != "missing":
            size = int(parts[2])
            body = proc.stdout.read(size)
            proc.stdout.read(1)  # trailing newline
            results.append(body.decode("utf-8", errors="replace"))
        else:
            results.append("")
    proc.wait()
    return results


def parse_todo_content(content: str) -> tuple[list[dict[str, str]], list[dict[str, str]], str]:
    """Parse active backlog items, deferred items, and mode hint from TODO.md."""
    section = "(root)"
    has_backlog_heading = bool(re.search(r"^##\s+Backlog\b", content, re.MULTILINE | re.IGNORECASE))
    backlog: list[dict[str, str]] = []
    deferred: list[dict[str, str]] = []
    current_item: dict[str, str] | None = None
    in_scope_continuation = False

    def is_rule_section(sec: str) -> bool:
        sl = sec.lower()
        return any(k in sl for k in ("rule", "zasady", "ground rule", "instructions"))

    def is_deferred_section(sec: str) -> bool:
        sl = sec.lower()
        return any(k in sl for k in ("deferred", "paused", "odłożone", "later", "icebox", "someday"))

    def extract_title(raw_line: str) -> str:
        # Remove bullet marker
        body = re.sub(r"^[\*\-]\s+", "", raw_line).strip()
        m = re.match(r"^\*\*(.+?)\*\*", body)
        if m:
            return m.group(1).strip()
        # Handle bold title wrapping onto next line (`**Title start ...` without closing **)
        if body.startswith("**"):
            return body[2:].strip()
        # Plain bullet: trim trailing em-dash / parenthetical metadata
        body = re.sub(r"\s+[—–-]\s+.*$", "", body)
        return body[:140].strip()

    lines = content.splitlines()
    for i, line in enumerate(lines):
        hm = re.match(r"^##\s+(.*)$", line)
        if hm:
            hdr = hm.group(1).strip()
            # Guard against stray malformed headings like "## Deferred Features`."
            if hdr.endswith("`.") or hdr.endswith("`"):
                section = "(root)"
            else:
                section = hdr
            current_item = None
            in_scope_continuation = False
            continue

        # Recover glued top-level bold item on broken intro line (e.g. "under `* **Title**")
        glued = re.search(r"`[\*\-]\s+\*\*(.+?)(?:\*\*|$)", line)
        if glued and section == "(root)":
            current_item = {"title": glued.group(1).strip(), "scope": ""}
            backlog.append(current_item)
            in_scope_continuation = False
            continue

        # Top-level bullet (no leading indentation)
        if re.match(r"^[\*\-]\s+", line):
            in_scope_continuation = False
            if is_rule_section(section):
                current_item = None
                continue
            # Ignore stray rule bullets if a malformed header put them at root
            low = line.lower()
            if section == "(root)" and any(
                k in low for k in ("follow-up bar", "parallel orchestrator", "respect settled", "keep this list")
            ):
                current_item = None
                continue

            title = extract_title(line)
            # If bold title wrapped onto the immediately following continuation line, join it cleanly
            if re.match(r"^[\*\-]\s+\*\*", line) and "**" not in line[line.find("**") + 2 :]:
                if i + 1 < len(lines):
                    nxt = lines[i + 1].strip()
                    close_idx = nxt.find("**")
                    if close_idx != -1:
                        title = (title + " " + nxt[:close_idx]).strip()
            current_item = {"title": title, "scope": ""}
            if is_deferred_section(section):
                deferred.append(current_item)
            elif has_backlog_heading:
                if section.lower().startswith("backlog") or section == "(root)":
                    backlog.append(current_item)
                else:
                    backlog.append(current_item)
            else:
                backlog.append(current_item)
            continue

        # Capture nested **Scope:** metadata for the current item
        if current_item is not None:
            sm = re.match(r"^\s+[\*\-]\s+\*\*Scope:\*\*\s*(.*)$", line, re.IGNORECASE)
            if sm:
                current_item["scope"] = sm.group(1).strip()
                in_scope_continuation = True
                continue
            if in_scope_continuation:
                if re.match(r"^\s+[\*\-]\s+", line) or not line.strip():
                    in_scope_continuation = False
                else:
                    current_item["scope"] = (current_item["scope"] + " " + line.strip()).strip()

    # Detect mode summary from header text
    head_block = "\n".join(lines[:15])
    mode_parts: list[str] = []
    if re.search(r"bug-fix-only", head_block, re.IGNORECASE):
        mode_parts.append("bug-fix-only")
    elif re.search(r"full backlog mode", head_block, re.IGNORECASE):
        mode_parts.append("full backlog")
    mc = re.search(r"maxConcurrent\s*=\s*(\d+)", head_block)
    if mc:
        mode_parts.append(f"maxConcurrent = {mc.group(1)}")
    mode_str = " · ".join(mode_parts) if mode_parts else "TODO.md"

    return backlog, deferred, mode_str


def parse_git_iso(ts_str: str) -> dt.datetime:
    # Git %ai format: "2026-12-15 10:46:41 +0100"
    compact = ts_str[:19] + ts_str[20:25]
    return dt.datetime.strptime(compact, "%Y-%m-%d %H:%M:%S%z")


def infer_area(item: dict[str, str], fallback: str) -> str:
    """Infer a concise, repo-agnostic area label from title + **Scope:** paths."""
    title = item["title"]
    scope = item.get("scope", "")
    combined = f"{title} {scope}".lower()

    # 1. Scan title + all scope paths for strong subsystem keywords first (handles multi-path scopes)
    keyword_rules = (
        (("remote_threads", "remotethread", "acp/", "/devices/", "chats/send", "remote pty"), "Remote / ACP"),
        (("basesview", "bases.rs", "bases.save", "bases table", "bases "), "Bases"),
        (("gymview", "gymexercise", "gym.rs", "free-exercise-db", "exercise catalog", "gym "), "Gym"),
        (("canvasview", "brulion-canvas", "advanced canvas"), "Canvas"),
        (("wasmpersistence", "backupsview", "quarantined snapshots", "backup"), "WASM / Backups"),
        (("blockcomments", "block comments", "comment"), "Comments"),
        (("flashcard", "fsrs", "cloze"), "Flashcards"),
        (("webdav", "syncthing", "caldav", "sync"), "Sync"),
        (("android", "f-droid", "fdroid", "apk"), "Android"),
        (("search", "fulltext", "full-text"), "Search"),
    )
    for needles, label in keyword_rules:
        if any(n in combined for n in needles):
            return label

    # 2. Explicit colon prefix in title (e.g. "Browser build: ...", "CI: ...")
    pm = re.match(r"^([A-Za-z0-9][A-Za-z0-9 /._+-]{1,24}):\s+", title)
    if pm:
        prefix = pm.group(1).strip()
        if prefix.lower() not in ("fix", "add", "update", "remove", "todo"):
            return prefix[:20]

    # 3. Clean scope path fallback (skip brace globs, generic entrypoints, i18n, docs)
    paths = re.findall(r"`([^`]+)`", scope)
    skip_stems = {
        "mod", "index", "main", "lib", "shell", "methods", "rust", "web", "src",
        "src-tauri", "src-wasm", "en", "pl", "de", "page", "app", "types", "utils",
    }
    for p in paths:
        pl = p.lower()
        if any(s in pl for s in ("i18n", "protocol.generated", "design.md", "docs/guide")):
            continue
        segs = [
            seg for seg in p.strip("/").split("/")
            if seg and "{" not in seg and "}" not in seg and "*" not in seg
            and seg.lower() not in ("src", "crates", "packages", "apps", "lib", "internal", "pkg", "tests")
        ]
        for seg in reversed(segs):
            stem = re.sub(r"\.[a-z0-9]+$", "", seg, flags=re.IGNORECASE)
            stem = re.sub(r"(View|Modal|Panel|Dialog|Controller|Service|Manager|Test|Spec)$", "", stem)
            if stem and stem.lower() not in skip_stems:
                return stem[:18]

    return fallback


def normalize_tokens(text: str) -> set[str]:
    words = re.findall(r"[a-z0-9]{3,}", text.lower())
    stop = {
        "the", "and", "for", "with", "from", "that", "this", "into", "when", "todo",
        "fix", "add", "update", "docs", "feat", "perf", "refactor", "test", "tests",
        "use", "only", "all", "after", "via", "not", "are", "its", "their", "item",
    }
    return {w for w in words if w not in stop}


def best_item_match(text: str, items: list[dict[str, Any]]) -> int | None:
    # Exact "Implements TODO: <title>" match first
    m = re.search(r"Implements\s+TODO:\s*(.+)", text, re.IGNORECASE)
    if m:
        needle = m.group(1).strip().strip("*`").lower()
        for idx, it in enumerate(items):
            if needle and (needle in it["title"].lower() or it["title"].lower() in needle):
                return idx
    tokens = normalize_tokens(text)
    if len(tokens) < 2:
        return None
    best_idx = None
    best_score = 0.0
    for idx, it in enumerate(items):
        it_toks = normalize_tokens(it["title"])
        if not it_toks:
            continue
        inter = len(tokens & it_toks)
        score = inter / min(len(tokens), len(it_toks))
        if inter >= 3 and score >= 0.45 and score > best_score:
            best_score = score
            best_idx = idx
    return best_idx


def fetch_open_prs(repo: Path) -> list[dict[str, Any]]:
    proc = subprocess.run(
        ["gh", "pr", "list", "--state", "open", "--json", "number,title,body,headRefName"],
        cwd=str(repo),
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        return []
    try:
        data = json.loads(proc.stdout)
        return data if isinstance(data, list) else []
    except json.JSONDecodeError:
        return []


def fmt_date_span(d1: dt.datetime, d2: dt.datetime, months: list[str]) -> str:
    if d1.year == d2.year and d1.month == d2.month:
        if d1.day == d2.day:
            return f"{d1.day} {months[d1.month - 1]}"
        return f"{d1.day}–{d2.day} {months[d1.month - 1]}"
    return f"{d1.day} {months[d1.month - 1]}–{d2.day} {months[d2.month - 1]}"


def fmt_month_span(d1_iso: str, d2_iso: str, months: list[str]) -> str:
    y1, m1 = int(d1_iso[:4]), int(d1_iso[5:7])
    y2, m2 = int(d2_iso[:4]), int(d2_iso[5:7])
    if y1 == y2 and m1 == m2:
        return f"{months[m1 - 1]} {y1}"
    if y1 == y2:
        return f"{months[m1 - 1]}–{months[m2 - 1]} {y1}"
    return f"{months[m1 - 1]} {y1}–{months[m2 - 1]} {y2}"


def build_sparkline(values: list[int], width: int = 24) -> str:
    if not values:
        return ""
    blocks = "▁▂▃▄▅▆▇█"
    if len(values) > width:
        step = (len(values) - 1) / (width - 1)
        sampled = [values[round(i * step)] for i in range(width)]
    else:
        sampled = values
    lo, hi = min(sampled), max(sampled)
    if hi == lo:
        return blocks[3] * len(sampled)
    return "".join(blocks[round((v - lo) / (hi - lo) * (len(blocks) - 1))] for v in sampled)


def detect_loop_start_idx(all_commits: list[dict[str, Any]], since_override: str | None) -> int:
    if not all_commits:
        return 0
    if since_override:
        for i, c in enumerate(all_commits):
            if c["ts"] >= since_override:
                return i
        return max(0, len(all_commits) - 1)

    # 1. Look for explicit orchestrator triage / bootstrap commit in recent history
    for i in range(len(all_commits) - 1, -1, -1):
        subj = all_commits[i]["subj"].lower()
        if any(k in subj for k in ("triage todo.md", "autonomous orchestrator", "initialize todo", "bootstrap todo")):
            return i

    # 2. Look for transition into structured `## Backlog` format
    for i in range(len(all_commits) - 1, 0, -1):
        if all_commits[i]["hasBacklog"] and not all_commits[i - 1]["hasBacklog"]:
            return i

    # 3. Fallback: last 72 hours (or last 40 commits if sparse)
    end_t = all_commits[-1]["t"]
    cutoff = end_t - 72 * 3600
    for i, c in enumerate(all_commits):
        if c["t"] >= cutoff:
            return i
    return max(0, len(all_commits) - 40)


def render_html(payload: dict[str, Any], tr: dict[str, str]) -> str:
    data_json = json.dumps(payload, ensure_ascii=False).replace("</", "<\\/")
    tr_json = json.dumps(tr, ensure_ascii=False).replace("</", "<\\/")

    cur_eff = payload["effectiveCount"]
    cur_file = payload["fileBacklog"]
    cur_def = payload["fileDeferred"]
    peak = payload["peakCount"]
    code_prs = payload["codePrsMerged"]
    latest_pr = payload["latestPr"]
    latest_hash = payload["latestHash"]
    latest_ts = payload["latestTsShort"]
    pending_pr = payload["pendingSyncPr"]

    # KPI 1 pill + subtitle
    if pending_pr:
        pill_html = f'<span class="kpi-pill">{tr["in_file_pill"].format(n=cur_file)}</span>'
        sub1 = tr["pending_sync_sub"].format(pr=pending_pr)
    elif cur_def > 0:
        pill_html = f'<span class="kpi-pill">{tr["deferred_pill"].format(n=cur_def)}</span>'
        sub1 = tr["as_of"].format(ts=latest_ts)
    elif latest_pr:
        pill_html = f'<span class="kpi-pill">PR #{latest_pr}</span>'
        sub1 = tr["as_of"].format(ts=latest_ts)
    else:
        pill_html = f'<span class="kpi-pill">{latest_hash}</span>'
        sub1 = tr["as_of"].format(ts=latest_ts)

    # KPI 4 reduction
    if peak > 0 and cur_eff <= peak:
        pct = round((1 - cur_eff / peak) * 100)
        red_val = f"−{pct}%"
        red_sub = tr["reduction_sub"].format(peak=peak, cur=cur_eff, diff=peak - cur_eff)
    elif peak > 0:
        pct = round((cur_eff / peak - 1) * 100)
        red_val = f"+{pct}%"
        red_sub = tr["growth_sub"].format(peak=peak, cur=cur_eff)
    else:
        red_val = "0%"
        red_sub = "0 → 0"

    page_title = tr["page_title"].format(repo=payload["repoName"])
    tab_orch = tr["tab_orch"].format(span=payload["loopSpan"])
    queue_title = (
        tr["queue_title"].format(n=cur_eff, todo=payload["todoPath"])
        if cur_eff > 0
        else tr["queue_title_empty"].format(todo=payload["todoPath"])
    )
    queue_sub = tr["queue_sub"].format(
        mode=payload["mode"],
        prs=payload["openPrCount"],
        workers=payload["activeWorkerCount"],
    )

    return f"""<!DOCTYPE html>
<html lang="{payload['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{page_title}</title>
<style>
  *, *::before, *::after {{ box-sizing: border-box; margin: 0; padding: 0; }}
  html, body {{
    background: transparent !important;
    color: var(--foreground);
    font-family: var(--font-sans);
    font-size: 13px;
    line-height: 1.45;
    -webkit-font-smoothing: antialiased;
  }}

  .stack {{
    display: flex;
    flex-direction: column;
    gap: 12px;
    width: 100%;
  }}

  .kpi-grid {{
    display: grid;
    grid-template-columns: repeat(4, minmax(0, 1fr));
    gap: 10px;
  }}
  .kpi {{
    background: var(--card);
    color: var(--card-foreground);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    padding: 14px 16px;
    display: flex;
    flex-direction: column;
    gap: 4px;
    min-width: 0;
  }}
  .kpi-label {{
    font-size: 11px;
    font-weight: 500;
    color: var(--muted-foreground);
    letter-spacing: 0.01em;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }}
  .kpi-val-row {{
    display: flex;
    align-items: center;
    gap: 7px;
    flex-wrap: wrap;
  }}
  .kpi-val {{
    font-size: 24px;
    font-weight: 700;
    line-height: 1.1;
    font-variant-numeric: tabular-nums;
    letter-spacing: -0.02em;
  }}
  .kpi-val.accent {{ color: var(--chart-1); }}
  .kpi-val.success {{ color: var(--success); }}
  .kpi-sub {{
    font-size: 11px;
    color: var(--muted-foreground);
    font-variant-numeric: tabular-nums;
    line-height: 1.3;
  }}
  .kpi-pill {{
    display: inline-flex;
    align-items: center;
    font-size: 10px;
    font-weight: 600;
    padding: 2px 7px;
    border-radius: 999px;
    background: var(--secondary);
    color: var(--secondary-foreground);
    border: 1px solid var(--border);
    font-variant-numeric: tabular-nums;
  }}

  .card {{
    background: var(--card);
    color: var(--card-foreground);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    padding: 16px;
    display: flex;
    flex-direction: column;
    gap: 12px;
  }}
  .card-head {{
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 10px;
    flex-wrap: wrap;
  }}
  .card-title-wrap {{
    display: flex;
    flex-direction: column;
    gap: 2px;
    min-width: 0;
  }}
  .card-title {{
    font-size: 14px;
    font-weight: 600;
    color: var(--foreground);
    letter-spacing: -0.01em;
  }}
  .card-subtitle {{
    font-size: 11.5px;
    color: var(--muted-foreground);
  }}

  .tabs {{
    display: inline-flex;
    background: var(--secondary);
    border: 1px solid var(--border);
    border-radius: calc(var(--radius) - 2px);
    padding: 2px;
    gap: 2px;
    flex-wrap: wrap;
  }}
  .tab-btn {{
    appearance: none;
    border: none;
    background: transparent;
    color: var(--muted-foreground);
    font-family: inherit;
    font-size: 11.5px;
    font-weight: 500;
    padding: 5px 10px;
    border-radius: calc(var(--radius) - 4px);
    cursor: pointer;
    transition: background 0.15s ease, color 0.15s ease;
    white-space: nowrap;
  }}
  .tab-btn:hover {{ color: var(--foreground); }}
  .tab-btn.active {{
    background: var(--card);
    color: var(--foreground);
    box-shadow: 0 1px 2px rgba(0, 0, 0, 0.12);
    font-weight: 600;
  }}

  .chart-wrap {{
    position: relative;
    width: 100%;
    height: 300px;
    user-select: none;
  }}
  .chart-wrap svg {{
    display: block;
    width: 100%;
    height: 300px;
    overflow: visible;
  }}

  .tooltip {{
    position: absolute;
    pointer-events: none;
    background: var(--popover);
    color: var(--popover-foreground);
    border: 1px solid var(--border);
    border-radius: calc(var(--radius) - 2px);
    padding: 9px 11px;
    font-size: 11.5px;
    line-height: 1.4;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.22);
    z-index: 20;
    max-width: 260px;
    opacity: 0;
    transition: opacity 0.1s ease;
  }}
  .tooltip.visible {{ opacity: 1; }}
  .tt-head {{
    font-family: var(--font-mono);
    font-size: 10.5px;
    color: var(--muted-foreground);
    margin-bottom: 4px;
    display: flex;
    justify-content: space-between;
    gap: 8px;
  }}
  .tt-grid {{
    display: flex;
    gap: 12px;
    margin-bottom: 5px;
    font-variant-numeric: tabular-nums;
  }}
  .tt-metric {{ display: flex; flex-direction: column; }}
  .tt-metric span:first-child {{ font-size: 10px; color: var(--muted-foreground); }}
  .tt-metric strong {{ font-size: 13px; font-weight: 700; }}
  .tt-subj {{
    font-size: 11px;
    color: var(--muted-foreground);
    border-top: 1px solid var(--border);
    padding-top: 4px;
    word-break: break-word;
  }}

  .legend {{
    display: flex;
    align-items: center;
    gap: 14px;
    flex-wrap: wrap;
    font-size: 11.5px;
    color: var(--muted-foreground);
    padding-top: 2px;
  }}
  .leg-item {{ display: inline-flex; align-items: center; gap: 6px; }}
  .leg-swatch {{ width: 12px; height: 3px; border-radius: 2px; display: inline-block; }}
  .leg-swatch.dashed {{
    background: transparent !important;
    border-top: 2px dashed var(--chart-2);
    height: 0;
  }}
  .leg-swatch.box {{ width: 10px; height: 10px; border-radius: 2px; }}
  .leg-swatch.dot {{ width: 8px; height: 8px; border-radius: 50%; }}

  .area-bar {{
    display: flex;
    height: 8px;
    width: 100%;
    border-radius: 999px;
    overflow: hidden;
    gap: 2px;
    background: var(--secondary);
  }}
  .area-seg {{ height: 100%; border-radius: 2px; }}
  .area-legend {{
    display: flex;
    flex-wrap: wrap;
    gap: 8px 14px;
    font-size: 11.5px;
    color: var(--muted-foreground);
    font-variant-numeric: tabular-nums;
  }}
  .area-chip {{ display: inline-flex; align-items: center; gap: 6px; }}
  .area-chip strong {{ color: var(--foreground); font-weight: 600; }}

  .queue-list {{
    display: flex;
    flex-direction: column;
    border-top: 1px solid var(--border);
  }}
  .q-empty {{
    padding: 12px 0 2px;
    color: var(--muted-foreground);
    font-size: 12.5px;
  }}
  .q-row {{
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: 10px;
    padding: 7px 0;
    border-bottom: 1px solid var(--border);
    font-size: 12px;
  }}
  .q-row:last-child {{ border-bottom: none; padding-bottom: 0; }}
  .q-left {{ display: flex; align-items: baseline; gap: 8px; min-width: 0; flex: 1; }}
  .q-num {{
    font-family: var(--font-mono);
    font-size: 11px;
    color: var(--muted-foreground);
    width: 20px;
    flex-shrink: 0;
    text-align: right;
    font-variant-numeric: tabular-nums;
  }}
  .q-text {{ color: var(--foreground); min-width: 0; }}
  .q-code {{
    font-family: var(--font-mono);
    font-size: 11px;
    background: var(--code-background);
    padding: 1px 4px;
    border-radius: 4px;
  }}
  .q-row.merged .q-text {{
    color: var(--muted-foreground);
    text-decoration: line-through;
  }}
  .q-badges {{
    display: inline-flex;
    align-items: center;
    gap: 5px;
    flex-shrink: 0;
  }}
  .q-tag {{
    font-size: 10.5px;
    font-weight: 500;
    padding: 2px 7px;
    border-radius: 999px;
    background: var(--secondary);
    color: var(--secondary-foreground);
    white-space: nowrap;
  }}
  .q-tag.pr {{
    background: color-mix(in srgb, var(--chart-1) 16%, transparent);
    color: var(--chart-1);
    font-weight: 600;
  }}
  .q-tag.wip {{
    background: color-mix(in srgb, var(--warning) 18%, transparent);
    color: var(--warning);
    font-weight: 600;
  }}
  .q-tag.merged {{
    background: color-mix(in srgb, var(--success) 16%, transparent);
    color: var(--success);
    font-weight: 600;
  }}

  @media (max-width: 560px) {{
    .kpi-grid {{ grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 8px; }}
    .kpi {{ padding: 12px 13px; }}
    .kpi-val {{ font-size: 21px; }}
    .chart-wrap, .chart-wrap svg {{ height: 248px; }}
    .q-row {{ flex-direction: column; gap: 4px; }}
    .q-badges {{ align-self: flex-start; margin-left: 28px; }}
  }}
</style>
</head>
<body>
<div class="stack">

  <div class="kpi-grid">
    <div class="kpi">
      <div class="kpi-label">{tr['kpi_remaining']}</div>
      <div class="kpi-val-row">
        <span class="kpi-val success">{cur_eff}</span>
        {pill_html}
      </div>
      <div class="kpi-sub">{sub1}</div>
    </div>
    <div class="kpi">
      <div class="kpi-label">{tr['kpi_peak']}</div>
      <div class="kpi-val-row">
        <span class="kpi-val">{peak}</span>
      </div>
      <div class="kpi-sub">{tr['peak_sub'].format(ts=payload['peakTsShort'])}</div>
    </div>
    <div class="kpi">
      <div class="kpi-label">{tr['kpi_merged']}</div>
      <div class="kpi-val-row">
        <span class="kpi-val accent">{code_prs}</span>
      </div>
      <div class="kpi-sub">{tr['since_sub'].format(ts=payload['startTsShort'])}</div>
    </div>
    <div class="kpi">
      <div class="kpi-label">{tr['kpi_reduction']}</div>
      <div class="kpi-val-row">
        <span class="kpi-val">{red_val}</span>
      </div>
      <div class="kpi-sub">{red_sub}</div>
    </div>
  </div>

  <div class="card">
    <div class="card-head">
      <div class="card-title-wrap">
        <div class="card-title" id="chart-title"></div>
        <div class="card-subtitle" id="chart-sub"></div>
      </div>
      <div class="tabs" role="tablist">
        <button class="tab-btn active" data-tab="orch" role="tab" aria-selected="true">{tab_orch}</button>
        <button class="tab-btn" data-tab="rate" role="tab" aria-selected="false">{tr['tab_rate']}</button>
        <button class="tab-btn" data-tab="full" role="tab" aria-selected="false">{tr['tab_full']}</button>
      </div>
    </div>

    <div class="chart-wrap" id="chart-wrap">
      <svg id="chart-svg"></svg>
      <div class="tooltip" id="tooltip"></div>
    </div>

    <div class="legend" id="legend"></div>
  </div>

  <div class="card">
    <div class="card-head">
      <div class="card-title-wrap">
        <div class="card-title">{queue_title}</div>
        <div class="card-subtitle">{queue_sub}</div>
      </div>
    </div>

    <div class="area-bar" id="area-bar"></div>
    <div class="area-legend" id="area-legend"></div>
    <div class="queue-list" id="queue-list"></div>
  </div>

</div>

<script>
const DATA = {data_json};
const TR = {tr_json};
const MONTHS = TR.months.split(',');

const svg = document.getElementById('chart-svg');
const wrap = document.getElementById('chart-wrap');
const tooltip = document.getElementById('tooltip');
const legendEl = document.getElementById('legend');
const titleEl = document.getElementById('chart-title');
const subEl = document.getElementById('chart-sub');

let activeTab = 'orch';

function fmt(tpl, vars) {{
  return tpl.replace(/\\{{(\\w+)\\}}/g, (_, k) => (vars[k] !== undefined ? String(vars[k]) : ''));
}}

function el(tag, attrs = {{}}, text = null) {{
  const n = document.createElementNS('http://www.w3.org/2000/svg', tag);
  for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, String(v));
  if (text !== null) n.textContent = text;
  return n;
}}

function clearSvg() {{
  while (svg.firstChild) svg.removeChild(svg.firstChild);
}}

function hideTip() {{
  tooltip.classList.remove('visible');
}}

function placeTip(xPx, yPx, w) {{
  tooltip.classList.add('visible');
  const tw = tooltip.offsetWidth || 220;
  const th = tooltip.offsetHeight || 80;
  let left = xPx + 14;
  if (left + tw > w - 4) left = xPx - tw - 14;
  if (left < 4) left = 4;
  let top = yPx - th / 2;
  const h = wrap.clientHeight || 300;
  if (top < 6) top = 6;
  if (top + th > h - 6) top = h - th - 6;
  tooltip.style.left = left + 'px';
  tooltip.style.top = top + 'px';
}}

function niceMax(val) {{
  if (val <= 5) return 6;
  if (val <= 10) return 12;
  if (val <= 20) return 24;
  const step = val <= 40 ? 5 : (val <= 100 ? 10 : 20);
  return Math.ceil((val * 1.1) / step) * step;
}}

function niceTicks(yMax, target = 5) {{
  const raw = yMax / target;
  const mag = Math.pow(10, Math.floor(Math.log10(Math.max(1, raw))));
  const norm = raw / mag;
  const step = (norm <= 1 ? 1 : norm <= 2 ? 2 : norm <= 5 ? 5 : 10) * mag;
  const ticks = [];
  for (let v = 0; v <= yMax; v += step) ticks.push(v);
  return ticks;
}}

function escapeHtml(s) {{
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}}

function formatInlineCode(s) {{
  return escapeHtml(s).replace(/`([^`]+)`/g, '<code class="q-code">$1</code>');
}}

function renderOrch(w, h) {{
  titleEl.textContent = fmt(TR.orch_title, {{ todo: DATA.todoPath, repo: DATA.repoName }});
  subEl.textContent = fmt(TR.orch_sub, {{
    start: DATA.startTsShort,
    end: DATA.latestTsShort,
    n: DATA.orch.length,
    todo: DATA.todoPath,
    ref: DATA.refLabel,
  }});

  const compact = w < 460;
  const pad = {{ t: 28, r: compact ? 26 : 34, b: 30, l: compact ? 30 : 36 }};
  const iw = w - pad.l - pad.r;
  const ih = h - pad.t - pad.b;

  const pts = DATA.orch;
  const allPts = DATA.live ? pts.concat([DATA.live]) : pts;
  const tMin = allPts[0].t;
  const tMax = Math.max(tMin + 60, allPts[allPts.length - 1].t);
  const rawMax = Math.max(1, ...allPts.map(p => p.tot));
  const yMax = niceMax(rawMax);

  const xOf = t => pad.l + ((t - tMin) / (tMax - tMin)) * iw;
  const yOf = v => pad.t + ih - (v / yMax) * ih;

  const defs = el('defs');
  const grad = el('linearGradient', {{ id: 'totGrad', x1: '0', y1: '0', x2: '0', y2: '1' }});
  grad.appendChild(el('stop', {{ offset: '0%', 'stop-color': 'var(--chart-1)', 'stop-opacity': '0.22' }}));
  grad.appendChild(el('stop', {{ offset: '100%', 'stop-color': 'var(--chart-1)', 'stop-opacity': '0.01' }}));
  defs.appendChild(grad);
  svg.appendChild(defs);

  // Detect deferred/bug-fix phase windows dynamically
  const bugSlice = pts.filter(p => p.d > 0);
  const hasBugPhase = bugSlice.length > 0;
  const bugPt = hasBugPhase ? bugSlice[0] : null;
  const fullPt = hasBugPhase ? pts.find(p => p.t > bugPt.t && p.d === 0) : null;
  const peakPt = pts.reduce((a, b) => (b.tot > a.tot ? b : a), pts[0]);
  const hadHydra = peakPt.tot >= pts[0].tot + 5;

  const phaseY = pad.t - 10;
  if (hasBugPhase) {{
    const xBug = xOf(bugPt.t);
    const xFull = fullPt ? xOf(fullPt.t) : pad.l + iw;
    svg.appendChild(el('rect', {{
      x: xBug, y: pad.t, width: Math.max(0, xFull - xBug), height: ih,
      fill: 'var(--warning)', 'fill-opacity': '0.07'
    }}));
    if (fullPt) {{
      svg.appendChild(el('rect', {{
        x: xFull, y: pad.t, width: Math.max(0, pad.l + iw - xFull), height: ih,
        fill: 'var(--success)', 'fill-opacity': '0.05'
      }}));
    }}
    [xBug, fullPt ? xFull : null].filter(Boolean).forEach(xv => {{
      svg.appendChild(el('line', {{
        x1: xv, y1: pad.t, x2: xv, y2: pad.t + ih,
        stroke: 'var(--border)', 'stroke-width': 1, 'stroke-dasharray': '3 3'
      }}));
    }});
    const phases = [];
    if (xBug - pad.l > 52) {{
      phases.push({{
        x: (pad.l + xBug) / 2,
        txt: hadHydra ? (compact ? TR.phase_growth_short : TR.phase_growth) : TR.phase_active,
        col: 'var(--muted-foreground)'
      }});
    }}
    if (xFull - xBug > 40) {{
      phases.push({{
        x: (xBug + xFull) / 2,
        txt: compact ? TR.phase_bugfix_short : TR.phase_bugfix,
        col: 'var(--warning)'
      }});
    }}
    if (fullPt && (pad.l + iw - xFull) > 40) {{
      phases.push({{
        x: (xFull + pad.l + iw) / 2,
        txt: compact ? TR.phase_full_short : TR.phase_full,
        col: 'var(--success)'
      }});
    }}
    phases.forEach(ph => {{
      svg.appendChild(el('text', {{
        x: ph.x, y: phaseY, 'text-anchor': 'middle',
        fill: ph.col, 'font-size': compact ? '9.5' : '10.5', 'font-weight': '600',
        'letter-spacing': '0.02em'
      }}, ph.txt));
    }});
  }}

  // Y grid & ticks
  niceTicks(yMax, 5).forEach(v => {{
    const y = yOf(v);
    svg.appendChild(el('line', {{
      x1: pad.l, y1: y, x2: pad.l + iw, y2: y,
      stroke: 'var(--border)', 'stroke-width': v === 0 ? 1.2 : 0.7,
      'stroke-opacity': v === 0 ? 0.9 : 0.5
    }}));
    svg.appendChild(el('text', {{
      x: pad.l - 7, y: y + 3.5, 'text-anchor': 'end',
      fill: 'var(--muted-foreground)', 'font-size': '10.5',
      'font-family': 'var(--font-mono)'
    }}, String(v)));
  }});

  // Dynamic X ticks in repo timezone offset
  const tzSec = DATA.tzOffsetSec || 0;
  const spanHrs = (tMax - tMin) / 3600;
  let stepHrs = spanHrs <= 18 ? 3 : spanHrs <= 48 ? 6 : spanHrs <= 96 ? 12 : 24;
  if (compact && stepHrs < 12) stepHrs *= 2;
  const stepSec = stepHrs * 3600;
  const firstLocal = Math.ceil((tMin + tzSec) / stepSec) * stepSec;
  for (let lt = firstLocal; lt <= tMax + tzSec; lt += stepSec) {{
    const tt = lt - tzSec;
    const x = xOf(tt);
    const dObj = new Date(lt * 1000);
    const dd = dObj.getUTCDate();
    const mm = MONTHS[dObj.getUTCMonth()];
    const hh = String(dObj.getUTCHours()).padStart(2, '0');
    const isDay = hh === '00';
    const lbl = (isDay || stepHrs >= 24) ? `${{dd}} ${{mm}}` : `${{hh}}:00`;
    svg.appendChild(el('line', {{
      x1: x, y1: pad.t + ih, x2: x, y2: pad.t + ih + 4,
      stroke: 'var(--border)', 'stroke-width': 1
    }}));
    svg.appendChild(el('text', {{
      x, y: pad.t + ih + 17, 'text-anchor': 'middle',
      fill: isDay ? 'var(--foreground)' : 'var(--muted-foreground)',
      'font-weight': isDay ? '600' : '400',
      'font-size': '10.5', 'font-family': 'var(--font-mono)'
    }}, lbl));
  }}

  function stepPath(arr, getY) {{
    let d = '';
    arr.forEach((p, i) => {{
      const x = xOf(p.t), y = yOf(getY(p));
      if (i === 0) d += `M ${{x.toFixed(1)}} ${{y.toFixed(1)}}`;
      else {{
        const prevY = yOf(getY(arr[i - 1]));
        d += ` L ${{x.toFixed(1)}} ${{prevY.toFixed(1)}} L ${{x.toFixed(1)}} ${{y.toFixed(1)}}`;
      }}
    }});
    return d;
  }}

  const lastOfficial = pts[pts.length - 1];
  const totLine = stepPath(pts, p => p.tot);
  const totArea = `${{totLine}} L ${{xOf(lastOfficial.t).toFixed(1)}} ${{yOf(0).toFixed(1)}} L ${{xOf(pts[0].t).toFixed(1)}} ${{yOf(0).toFixed(1)}} Z`;
  svg.appendChild(el('path', {{ d: totArea, fill: 'url(#totGrad)' }}));

  if (hasBugPhase) {{
    const endT = fullPt ? fullPt.t : lastOfficial.t;
    const bandArr = bugSlice.concat([{{ ...bugSlice[bugSlice.length - 1], t: endT }}]);
    const topD = stepPath(bandArr, p => p.tot);
    let botD = '';
    for (let i = bandArr.length - 1; i >= 0; i--) {{
      const x = xOf(bandArr[i].t);
      const y = yOf(bandArr[i].b);
      if (i === bandArr.length - 1) botD += ` L ${{x.toFixed(1)}} ${{y.toFixed(1)}}`;
      else {{
        const nextX = xOf(bandArr[i + 1].t);
        botD += ` L ${{nextX.toFixed(1)}} ${{y.toFixed(1)}} L ${{x.toFixed(1)}} ${{y.toFixed(1)}}`;
      }}
    }}
    svg.appendChild(el('path', {{ d: topD + botD + ' Z', fill: 'var(--warning)', 'fill-opacity': '0.18' }}));
    svg.appendChild(el('path', {{
      d: stepPath(bandArr, p => p.b), fill: 'none',
      stroke: 'var(--chart-2)', 'stroke-width': 2.2, 'stroke-dasharray': '5 3',
      'stroke-linejoin': 'round'
    }}));
  }}

  svg.appendChild(el('path', {{
    d: totLine, fill: 'none',
    stroke: 'var(--chart-1)', 'stroke-width': 2.5, 'stroke-linejoin': 'round'
  }}));

  if (DATA.live) {{
    const x1 = xOf(lastOfficial.t), y1 = yOf(lastOfficial.tot);
    const x2 = xOf(DATA.live.t), y2 = yOf(DATA.live.tot);
    svg.appendChild(el('path', {{
      d: `M ${{x1.toFixed(1)}} ${{y1.toFixed(1)}} L ${{x2.toFixed(1)}} ${{y1.toFixed(1)}} L ${{x2.toFixed(1)}} ${{y2.toFixed(1)}}`,
      fill: 'none', stroke: 'var(--success)', 'stroke-width': 2.2, 'stroke-dasharray': '4 3'
    }}));
  }}

  const endPt = DATA.live || lastOfficial;
  const ex = xOf(endPt.t), ey = yOf(endPt.tot);
  svg.appendChild(el('circle', {{ cx: ex, cy: ey, r: 7.5, fill: 'var(--success)', 'fill-opacity': '0.2' }}));
  svg.appendChild(el('circle', {{ cx: ex, cy: ey, r: 4, fill: 'var(--success)', stroke: 'var(--card)', 'stroke-width': 1.6 }}));

  // Collision-guarded milestone callouts
  const placed = [];
  function tryPlace(p, yVal, label, dx, dy, anchor, col, big = false) {{
    const cx = xOf(p.t), cy = yOf(yVal);
    if (!big) {{
      const close = placed.some(o => Math.abs(o.x - cx) < 38 && Math.abs(o.y - cy) < 22);
      if (close) return;
      svg.appendChild(el('circle', {{ cx, cy, r: 3.2, fill: col, stroke: 'var(--card)', 'stroke-width': 1.5 }}));
    }}
    placed.push({{ x: cx, y: cy }});
    svg.appendChild(el('text', {{
      x: cx + dx, y: cy + dy, 'text-anchor': anchor,
      fill: col, 'font-size': big ? '12.5' : '10.5', 'font-weight': '700',
      'font-family': 'var(--font-mono)'
    }}, label));
  }}

  tryPlace(endPt, endPt.tot, String(endPt.tot), 10, 4, 'start', 'var(--success)', true);
  tryPlace(pts[0], pts[0].tot, String(pts[0].tot), 7, 12, 'start', 'var(--chart-1)');
  if (peakPt !== pts[0] && peakPt !== endPt) {{
    tryPlace(peakPt, peakPt.tot, compact ? String(peakPt.tot) : fmt(TR.peak_lbl, {{ n: peakPt.tot }}), 0, -10, 'middle', 'var(--chart-1)');
  }}
  if (hasBugPhase) {{
    const minBugPt = bugSlice[bugSlice.length - 1];
    const bLbl = compact ? String(minBugPt.b) : fmt(minBugPt.b === 1 ? TR.bug_lbl : TR.bugs_lbl, {{ n: minBugPt.b }});
    tryPlace(minBugPt, minBugPt.b, bLbl, 4, -11, 'middle', 'var(--chart-2)');
    if (fullPt && fullPt !== endPt) {{
      tryPlace(fullPt, fullPt.tot, String(fullPt.tot), 7, -9, 'start', 'var(--chart-1)');
    }}
  }}

  // Hover crosshair
  const hoverLine = el('line', {{
    x1: 0, y1: pad.t, x2: 0, y2: pad.t + ih,
    stroke: 'var(--muted-foreground)', 'stroke-width': 1, 'stroke-dasharray': '2 2', visibility: 'hidden'
  }});
  const hoverDot = el('circle', {{
    cx: 0, cy: 0, r: 4.5, fill: 'var(--chart-1)', stroke: 'var(--card)', 'stroke-width': 2, visibility: 'hidden'
  }});
  svg.appendChild(hoverLine);
  svg.appendChild(hoverDot);

  const hit = el('rect', {{ x: pad.l, y: pad.t, width: iw, height: ih, fill: 'transparent', cursor: 'crosshair' }});
  hit.addEventListener('mousemove', ev => {{
    const rect = svg.getBoundingClientRect();
    const mx = ev.clientX - rect.left;
    const targetT = tMin + ((mx - pad.l) / iw) * (tMax - tMin);
    let best = allPts[0], bestDist = Infinity, bestIdx = 0;
    allPts.forEach((p, idx) => {{
      const dist = Math.abs(p.t - targetT);
      if (dist < bestDist) {{ bestDist = dist; best = p; bestIdx = idx; }}
    }});
    const cx = xOf(best.t), cy = yOf(best.tot);
    hoverLine.setAttribute('x1', cx); hoverLine.setAttribute('x2', cx); hoverLine.setAttribute('visibility', 'visible');
    hoverDot.setAttribute('cx', cx); hoverDot.setAttribute('cy', cy);
    hoverDot.setAttribute('fill', bestIdx === allPts.length - 1 ? 'var(--success)' : 'var(--chart-1)');
    hoverDot.setAttribute('visibility', 'visible');

    const prev = bestIdx > 0 ? allPts[bestIdx - 1] : null;
    const delta = prev ? best.tot - prev.tot : 0;
    const deltaStr = delta === 0 ? '±0' : (delta > 0 ? `+${{delta}}` : `${{delta}}`);

    tooltip.innerHTML = `
      <div class="tt-head">
        <span>${{escapeHtml(best.ts)}}</span>
        <span>${{best.pr ? 'PR #' + best.pr : escapeHtml(best.h)}}</span>
      </div>
      <div class="tt-grid">
        <div class="tt-metric"><span>${{TR.tt_total}}</span><strong>${{best.tot}} (${{deltaStr}})</strong></div>
        <div class="tt-metric"><span>${{TR.tt_backlog}}</span><strong>${{best.b}}</strong></div>
        ${{best.d > 0 ? `<div class="tt-metric"><span>${{TR.tt_deferred}}</span><strong>${{best.d}}</strong></div>` : ''}}
      </div>
      <div class="tt-subj">${{escapeHtml(best.subj)}}</div>
    `;
    placeTip(cx, cy, w);
  }});
  hit.addEventListener('mouseleave', () => {{
    hoverLine.setAttribute('visibility', 'hidden');
    hoverDot.setAttribute('visibility', 'hidden');
    hideTip();
  }});
  svg.appendChild(hit);

  const defMax = hasBugPhase ? Math.max(...bugSlice.map(p => p.d)) : 0;
  const nowLbl = DATA.live
    ? fmt(TR.leg_pending, {{ pr: DATA.live.pr, n: DATA.live.tot }})
    : fmt(TR.leg_now, {{ n: endPt.tot, tag: DATA.latestPr ? 'PR #' + DATA.latestPr : DATA.latestHash }});

  legendEl.innerHTML = `
    <span class="leg-item"><span class="leg-swatch" style="background:var(--chart-1)"></span>${{TR.leg_total}}</span>
    ${{hasBugPhase ? `<span class="leg-item"><span class="leg-swatch dashed"></span>${{TR.leg_active}}</span>` : ''}}
    ${{hasBugPhase ? `<span class="leg-item"><span class="leg-swatch box" style="background:var(--warning);opacity:0.45"></span>${{fmt(TR.leg_deferred, {{ n: defMax }})}}</span>` : ''}}
    <span class="leg-item"><span class="leg-swatch dot" style="background:var(--success)"></span>${{nowLbl}}</span>
  `;
}}

function renderRate(w, h) {{
  titleEl.textContent = TR.rate_title;
  subEl.textContent = fmt(TR.rate_sub, {{
    code: DATA.codePrsMerged,
    start: DATA.startTsShort,
    sync: DATA.syncPrsMerged,
    todo: DATA.todoPath,
  }});

  const compact = w < 460;
  const pad = {{ t: 24, r: 16, b: 30, l: compact ? 28 : 34 }};
  const iw = w - pad.l - pad.r;
  const ih = h - pad.t - pad.b;

  const bars = DATA.hourly;
  const rawMax = Math.max(2, ...bars.map(b => b.n));
  const yMax = niceMax(rawMax);
  const yOf = v => pad.t + ih - (v / yMax) * ih;

  niceTicks(yMax, 4).forEach(v => {{
    const y = yOf(v);
    svg.appendChild(el('line', {{
      x1: pad.l, y1: y, x2: pad.l + iw, y2: y,
      stroke: 'var(--border)', 'stroke-width': v === 0 ? 1.2 : 0.7,
      'stroke-opacity': v === 0 ? 0.9 : 0.5
    }}));
    svg.appendChild(el('text', {{
      x: pad.l - 7, y: y + 3.5, 'text-anchor': 'end',
      fill: 'var(--muted-foreground)', 'font-size': '10.5',
      'font-family': 'var(--font-mono)'
    }}, String(v)));
  }});

  const phaseCol = {{ hydra: 'var(--chart-4)', bugfix: 'var(--warning)', full: 'var(--chart-1)' }};
  const hasMultiPhases = new Set(bars.map(b => b.phase)).size > 1;
  const slotW = iw / Math.max(1, bars.length);
  const barW = Math.max(3, slotW - 3);
  let maxBar = bars[0] || {{ n: 0 }}, maxIdx = 0;
  bars.forEach((b, i) => {{ if (b.n > maxBar.n) {{ maxBar = b; maxIdx = i; }} }});

  const labelStep = bars.length <= 24 ? (compact ? 6 : 3) : bars.length <= 60 ? (compact ? 12 : 6) : (compact ? 24 : 12);

  bars.forEach((b, i) => {{
    const x = pad.l + i * slotW + (slotW - barW) / 2;
    const bh = (b.n / yMax) * ih;
    const y = pad.t + ih - bh;

    if (b.n > 0) {{
      svg.appendChild(el('rect', {{
        x, y, width: barW, height: Math.max(2, bh),
        rx: Math.min(3, barW / 2),
        fill: hasMultiPhases ? phaseCol[b.phase] : 'var(--chart-1)',
        'fill-opacity': '0.88'
      }}));
    }}

    const hrNum = parseInt(b.short, 10);
    if (hrNum % labelStep === 0) {{
      const lbl = hrNum === 0 ? b.dayLbl : `${{b.short}}:00`;
      svg.appendChild(el('text', {{
        x: x + barW / 2, y: pad.t + ih + 17, 'text-anchor': 'middle',
        fill: hrNum === 0 ? 'var(--foreground)' : 'var(--muted-foreground)',
        'font-weight': hrNum === 0 ? '600' : '400',
        'font-size': '10.5', 'font-family': 'var(--font-mono)'
      }}, lbl));
    }}

    const hit = el('rect', {{ x: pad.l + i * slotW, y: pad.t, width: slotW, height: ih, fill: 'transparent', cursor: 'pointer' }});
    hit.addEventListener('mouseenter', () => {{
      const nextH = String((hrNum + 1) % 24).padStart(2, '0');
      tooltip.innerHTML = `
        <div class="tt-head"><span>${{escapeHtml(b.lbl)}}–${{nextH}}:00</span></div>
        <div class="tt-grid">
          <div class="tt-metric"><span>${{TR.tt_prs}}</span><strong>${{b.n}}</strong></div>
        </div>
      `;
      placeTip(x + barW / 2, Math.min(y, pad.t + ih - 40), w);
    }});
    hit.addEventListener('mouseleave', hideTip);
    svg.appendChild(hit);
  }});

  if (maxBar.n > 0) {{
    const px = pad.l + maxIdx * slotW + slotW / 2;
    const py = yOf(maxBar.n) - 7;
    svg.appendChild(el('text', {{
      x: Math.min(pad.l + iw - 40, Math.max(pad.l + 40, px)), y: py, 'text-anchor': 'middle',
      fill: 'var(--foreground)', 'font-size': '10.5', 'font-weight': '700',
      'font-family': 'var(--font-mono)'
    }}, fmt(TR.peak_rate_lbl, {{ n: maxBar.n }})));
  }}

  legendEl.innerHTML = hasMultiPhases
    ? `
      <span class="leg-item"><span class="leg-swatch box" style="background:var(--chart-4)"></span>${{TR.leg_rate_hydra}}</span>
      <span class="leg-item"><span class="leg-swatch box" style="background:var(--warning)"></span>${{TR.leg_rate_bugfix}}</span>
      <span class="leg-item"><span class="leg-swatch box" style="background:var(--chart-1)"></span>${{TR.leg_rate_full}}</span>
    `
    : `<span class="leg-item"><span class="leg-swatch box" style="background:var(--chart-1)"></span>${{TR.leg_rate_single}}</span>`;
}}

function renderFull(w, h) {{
  titleEl.textContent = fmt(TR.full_title, {{ todo: DATA.todoPath, span: DATA.fullSpan }});
  subEl.textContent = fmt(TR.full_sub, {{ days: DATA.daily.length, ref: DATA.refLabel }});

  const compact = w < 460;
  const pad = {{ t: 26, r: compact ? 24 : 32, b: 30, l: compact ? 30 : 36 }};
  const iw = w - pad.l - pad.r;
  const ih = h - pad.t - pad.b;

  const pts = DATA.daily.map(d => ({{ ...d, t: Date.parse(d.d + 'T12:00:00Z') / 1000 }}));
  const tMin = pts[0].t;
  const tMax = Math.max(tMin + 86400, pts[pts.length - 1].t);
  const yMax = niceMax(Math.max(1, ...pts.map(p => p.tot)));

  const xOf = t => pad.l + ((t - tMin) / (tMax - tMin)) * iw;
  const yOf = v => pad.t + ih - (v / yMax) * ih;

  const defs = el('defs');
  const grad = el('linearGradient', {{ id: 'fullGrad', x1: '0', y1: '0', x2: '0', y2: '1' }});
  grad.appendChild(el('stop', {{ offset: '0%', 'stop-color': 'var(--chart-2)', 'stop-opacity': '0.24' }}));
  grad.appendChild(el('stop', {{ offset: '100%', 'stop-color': 'var(--chart-2)', 'stop-opacity': '0.01' }}));
  defs.appendChild(grad);
  svg.appendChild(defs);

  niceTicks(yMax, 4).forEach(v => {{
    const y = yOf(v);
    svg.appendChild(el('line', {{
      x1: pad.l, y1: y, x2: pad.l + iw, y2: y,
      stroke: 'var(--border)', 'stroke-width': v === 0 ? 1.2 : 0.7,
      'stroke-opacity': v === 0 ? 0.9 : 0.5
    }}));
    svg.appendChild(el('text', {{
      x: pad.l - 7, y: y + 3.5, 'text-anchor': 'end',
      fill: 'var(--muted-foreground)', 'font-size': '10.5',
      'font-family': 'var(--font-mono)'
    }}, String(v)));
  }});

  // Evenly distributed date ticks (4 on mobile, 5 on desktop)
  const tickCount = compact ? 4 : 5;
  for (let i = 0; i < tickCount; i++) {{
    const tt = tMin + (i / (tickCount - 1)) * (tMax - tMin);
    const x = xOf(tt);
    const dObj = new Date(tt * 1000);
    const lbl = `${{dObj.getUTCDate()}} ${{MONTHS[dObj.getUTCMonth()]}}`;
    svg.appendChild(el('line', {{ x1: x, y1: pad.t + ih, x2: x, y2: pad.t + ih + 4, stroke: 'var(--border)', 'stroke-width': 1 }}));
    svg.appendChild(el('text', {{
      x, y: pad.t + ih + 17, 'text-anchor': 'middle',
      fill: 'var(--muted-foreground)', 'font-size': '10.5', 'font-family': 'var(--font-mono)'
    }}, lbl));
  }}

  let lineD = '';
  pts.forEach((p, i) => {{
    lineD += (i === 0 ? 'M ' : ' L ') + `${{xOf(p.t).toFixed(1)}} ${{yOf(p.tot).toFixed(1)}}`;
  }});
  const areaD = `${{lineD}} L ${{xOf(pts[pts.length - 1].t).toFixed(1)}} ${{yOf(0).toFixed(1)}} L ${{xOf(pts[0].t).toFixed(1)}} ${{yOf(0).toFixed(1)}} Z`;
  svg.appendChild(el('path', {{ d: areaD, fill: 'url(#fullGrad)' }}));
  svg.appendChild(el('path', {{ d: lineD, fill: 'none', stroke: 'var(--chart-2)', 'stroke-width': 2.4, 'stroke-linejoin': 'round' }}));

  const peak = pts.reduce((a, b) => (b.tot > a.tot ? b : a), pts[0]);
  const last = pts[pts.length - 1];
  const peakDate = new Date(peak.t * 1000);
  const peakLbl = `${{peak.tot}} (${{peakDate.getUTCDate()}} ${{MONTHS[peakDate.getUTCMonth()]}})`;

  const marks = [{{ p: last, lbl: String(last.tot), dx: 8, dy: 4, anchor: 'start', col: 'var(--success)' }}];
  if (peak !== last) marks.push({{ p: peak, lbl: peakLbl, dx: -6, dy: -8, anchor: 'end', col: 'var(--chart-2)' }});
  if (pts[0] !== last && pts[0] !== peak) marks.push({{ p: pts[0], lbl: String(pts[0].tot), dx: 6, dy: -8, anchor: 'start', col: 'var(--muted-foreground)' }});

  marks.forEach(m => {{
    const cx = xOf(m.p.t), cy = yOf(m.p.tot);
    svg.appendChild(el('circle', {{ cx, cy, r: 3.8, fill: m.col, stroke: 'var(--card)', 'stroke-width': 1.5 }}));
    svg.appendChild(el('text', {{
      x: cx + m.dx, y: cy + m.dy, 'text-anchor': m.anchor,
      fill: m.col, 'font-size': '10.5', 'font-weight': '700', 'font-family': 'var(--font-mono)'
    }}, m.lbl));
  }});

  const hoverLine = el('line', {{
    x1: 0, y1: pad.t, x2: 0, y2: pad.t + ih,
    stroke: 'var(--muted-foreground)', 'stroke-width': 1, 'stroke-dasharray': '2 2', visibility: 'hidden'
  }});
  const hoverDot = el('circle', {{
    cx: 0, cy: 0, r: 4.5, fill: 'var(--chart-2)', stroke: 'var(--card)', 'stroke-width': 2, visibility: 'hidden'
  }});
  svg.appendChild(hoverLine);
  svg.appendChild(hoverDot);

  const hit = el('rect', {{ x: pad.l, y: pad.t, width: iw, height: ih, fill: 'transparent', cursor: 'crosshair' }});
  hit.addEventListener('mousemove', ev => {{
    const rect = svg.getBoundingClientRect();
    const mx = ev.clientX - rect.left;
    const targetT = tMin + ((mx - pad.l) / iw) * (tMax - tMin);
    let best = pts[0], bd = Infinity;
    pts.forEach(p => {{ const d = Math.abs(p.t - targetT); if (d < bd) {{ bd = d; best = p; }} }});
    const cx = xOf(best.t), cy = yOf(best.tot);
    hoverLine.setAttribute('x1', cx); hoverLine.setAttribute('x2', cx); hoverLine.setAttribute('visibility', 'visible');
    hoverDot.setAttribute('cx', cx); hoverDot.setAttribute('cy', cy); hoverDot.setAttribute('visibility', 'visible');
    tooltip.innerHTML = `
      <div class="tt-head"><span>${{escapeHtml(best.d)}}</span></div>
      <div class="tt-grid"><div class="tt-metric"><span>${{fmt(TR.tt_items, {{ todo: DATA.todoPath }})}}</span><strong>${{best.tot}}</strong></div></div>
      <div class="tt-subj">${{escapeHtml(best.subj)}}</div>
    `;
    placeTip(cx, cy, w);
  }});
  hit.addEventListener('mouseleave', () => {{
    hoverLine.setAttribute('visibility', 'hidden');
    hoverDot.setAttribute('visibility', 'hidden');
    hideTip();
  }});
  svg.appendChild(hit);

  legendEl.innerHTML = `
    <span class="leg-item"><span class="leg-swatch" style="background:var(--chart-2)"></span>${{fmt(TR.leg_daily, {{ todo: DATA.todoPath }})}}</span>
    <span class="leg-item"><span class="leg-swatch dot" style="background:var(--success)"></span>${{fmt(TR.leg_daily_now, {{ n: last.tot }})}}</span>
  `;
}}

function draw() {{
  clearSvg();
  hideTip();
  const w = Math.max(240, wrap.clientWidth || 680);
  const h = w < 528 ? 248 : 300;
  svg.setAttribute('viewBox', `0 0 ${{w}} ${{h}}`);
  if (activeTab === 'orch') renderOrch(w, h);
  else if (activeTab === 'rate') renderRate(w, h);
  else renderFull(w, h);
}}

document.querySelectorAll('.tab-btn').forEach(btn => {{
  btn.addEventListener('click', () => {{
    activeTab = btn.dataset.tab;
    document.querySelectorAll('.tab-btn').forEach(b => {{
      const on = b === btn;
      b.classList.toggle('active', on);
      b.setAttribute('aria-selected', on ? 'true' : 'false');
    }});
    draw();
  }});
}});

function renderQueue() {{
  const palette = ['var(--chart-1)', 'var(--chart-2)', 'var(--chart-3)', 'var(--chart-4)', 'var(--chart-5)', 'var(--chart-6)'];
  const activeItems = DATA.items.filter(it => it.status !== 'merged_pending_sync');
  const mergedItems = DATA.items.filter(it => it.status === 'merged_pending_sync');

  const counts = new Map();
  activeItems.forEach(it => counts.set(it.area, (counts.get(it.area) || 0) + 1));
  const sortedAreas = Array.from(counts.entries()).sort((a, b) => b[1] - a[1]);

  const bar = document.getElementById('area-bar');
  const aleg = document.getElementById('area-legend');
  if (sortedAreas.length === 0) {{
    bar.style.display = 'none';
    aleg.style.display = 'none';
  }} else {{
    sortedAreas.forEach(([name, n], idx) => {{
      const col = palette[idx % palette.length];
      const seg = document.createElement('div');
      seg.className = 'area-seg';
      seg.style.flex = String(n);
      seg.style.background = col;
      bar.appendChild(seg);

      const chip = document.createElement('span');
      chip.className = 'area-chip';
      chip.innerHTML = `<span class="leg-swatch box" style="background:${{col}}"></span>${{escapeHtml(name)}}: <strong>${{n}}</strong>`;
      aleg.appendChild(chip);
    }});
  }}

  const list = document.getElementById('queue-list');
  if (activeItems.length === 0 && mergedItems.length === 0) {{
    list.innerHTML = `<div class="q-empty">${{TR.queue_empty_msg}}</div>`;
    return;
  }}

  activeItems.forEach((it, i) => {{
    const row = document.createElement('div');
    row.className = 'q-row';
    let statusBadge = '';
    if (it.pr) statusBadge = `<span class="q-tag pr">${{fmt(TR.badge_pr, {{ pr: it.pr }})}}</span>`;
    else if (it.wip) statusBadge = `<span class="q-tag wip">${{TR.badge_wip}}</span>`;
    row.innerHTML = `
      <div class="q-left">
        <span class="q-num">${{i + 1}}.</span>
        <span class="q-text">${{formatInlineCode(it.title)}}</span>
      </div>
      <span class="q-badges">${{statusBadge}}<span class="q-tag">${{escapeHtml(it.area)}}</span></span>
    `;
    list.appendChild(row);
  }});

  mergedItems.forEach(it => {{
    const row = document.createElement('div');
    row.className = 'q-row merged';
    row.innerHTML = `
      <div class="q-left">
        <span class="q-num">✓</span>
        <span class="q-text">${{formatInlineCode(it.title)}}</span>
      </div>
      <span class="q-badges"><span class="q-tag merged">${{fmt(TR.badge_merged, {{ pr: it.pr }})}}</span></span>
    `;
    list.appendChild(row);
  }});
}}

renderQueue();
draw();
if (window.ResizeObserver) {{
  new ResizeObserver(() => draw()).observe(wrap);
}}
</script>
</body>
</html>
"""


def main() -> int:
    ap = argparse.ArgumentParser(description="Analyze TODO.md history and render an interactive burndown chart.")
    ap.add_argument("--repo", default=".", help="Path to target git repository")
    ap.add_argument("--branch", default=None, help="Default branch name (auto-detected if omitted)")
    ap.add_argument("--todo-path", default="TODO.md", help="Relative path to TODO file (default: TODO.md)")
    ap.add_argument("--out", default=None, help="Output HTML file path")
    ap.add_argument("--lang", choices=("pl", "en"), default="pl", help="UI language (pl or en)")
    ap.add_argument("--since", default=None, help="Override loop start timestamp (YYYY-MM-DD[ HH:MM])")
    ap.add_argument("--gh", action="store_true", help="Query gh pr list --state open to badge open PRs")
    ap.add_argument("--active-json", default=None, help="Optional JSON file with active worker threads")
    ap.add_argument("--no-fetch", action="store_true", help="Skip git fetch origin <branch>")
    ap.add_argument("--text", action="store_true", help="Print Markdown + ASCII sparkline report to stderr")
    args = ap.parse_args()

    repo = Path(args.repo).resolve()
    tr = I18N[args.lang]
    months = tr["months"].split(",")

    branch = detect_default_branch(repo, args.branch)
    ref, ref_label = resolve_ref(repo, branch, args.no_fetch)

    # Repo display name from origin URL or directory name
    origin_url = run_git(repo, ["remote", "get-url", "origin"], check=False).strip()
    m_repo = re.search(r"[:/]([^/]+?)(?:\.git)?$", origin_url)
    repo_name = m_repo.group(1) if m_repo else repo.name

    log_out = run_git(
        repo,
        ["log", "--reverse", "--first-parent", "--format=%H\t%ai\t%s", ref, "--", args.todo_path],
    ).strip()
    if not log_out:
        print(json.dumps({"error": f"No commits found for {args.todo_path} on {ref_label}"}))
        return 1

    raw_rows = [line.split("\t", 2) for line in log_out.splitlines()]
    blobs = batch_read_blobs(repo, [f"{h}:{args.todo_path}" for h, _, _ in raw_rows])

    all_commits: list[dict[str, Any]] = []
    daily_map: OrderedDict[str, dict[str, Any]] = OrderedDict()

    for (h, dt_str, subj), content in zip(raw_rows, blobs):
        b_items, d_items, _ = parse_todo_content(content)
        dto = parse_git_iso(dt_str)
        pm = re.search(r"\(#(\d+)\)", subj)
        pr = int(pm.group(1)) if pm else None
        tot = len(b_items) + len(d_items)
        entry = {
            "t": int(dto.timestamp()),
            "ts": dt_str[:16],
            "dto": dto,
            "h": h[:7],
            "full_h": h,
            "pr": pr,
            "b": len(b_items),
            "d": len(d_items),
            "tot": tot,
            "subj": subj,
            "hasBacklog": bool(re.search(r"^##\s+Backlog\b", content, re.MULTILINE | re.IGNORECASE)),
        }
        all_commits.append(entry)
        daily_map[dt_str[:10]] = {"d": dt_str[:10], "tot": tot, "subj": subj[:90]}

    # Parse current TODO.md
    cur_content = run_git(repo, ["show", f"{ref}:{args.todo_path}"], check=False)
    cur_b, cur_d, mode_str = parse_todo_content(cur_content)

    loop_idx = detect_loop_start_idx(all_commits, args.since)
    orch_raw = all_commits[loop_idx:]
    start_dto = orch_raw[0]["dto"]
    tzinfo = start_dto.tzinfo or dt.timezone.utc
    tz_offset_sec = int(start_dto.utcoffset().total_seconds()) if start_dto.utcoffset() else 0

    # Prepare queue items with inferred areas
    items: list[dict[str, Any]] = []
    for idx, it in enumerate(cur_b, 1):
        items.append({
            "idx": idx,
            "title": it["title"],
            "area": infer_area(it, tr["other_area"]),
            "status": "queued",
            "pr": None,
            "wip": False,
        })

    # Detect commits merged onto ref AFTER the latest TODO.md commit (pending sync)
    latest_todo_h = all_commits[-1]["full_h"]
    newer_out = run_git(
        repo,
        ["log", "--first-parent", f"{latest_todo_h}..{ref}", "--format=%H\t%ai\t%s"],
        check=False,
    ).strip()
    live_point = None
    pending_sync_pr = None
    merged_pending_count = 0
    if newer_out:
        for line in newer_out.splitlines():
            nh, ndt, nsubj = line.split("\t", 2)
            if "docs(todo)" in nsubj.lower():
                continue
            body = run_git(repo, ["show", "-s", "--format=%B", nh], check=False)
            match_idx = best_item_match(nsubj + "\n" + body, items)
            if match_idx is not None and items[match_idx]["status"] == "queued":
                pm = re.search(r"\(#(\d+)\)", nsubj)
                npr = int(pm.group(1)) if pm else None
                items[match_idx]["status"] = "merged_pending_sync"
                items[match_idx]["pr"] = npr
                merged_pending_count += 1
                pending_sync_pr = pending_sync_pr or npr
                ndto = parse_git_iso(ndt)
                live_point = {
                    "t": int(ndto.timestamp()),
                    "ts": ndt[:16],
                    "h": nh[:7],
                    "pr": npr,
                    "b": max(0, len(cur_b) - merged_pending_count),
                    "d": len(cur_d),
                    "tot": max(0, len(cur_b) + len(cur_d) - merged_pending_count),
                    "subj": nsubj,
                    "pendingSync": True,
                }

    # Open PR enrichment
    open_prs = fetch_open_prs(repo) if args.gh else []
    for pr in open_prs:
        text = f"{pr.get('title', '')}\n{pr.get('body', '')}"
        match_idx = best_item_match(text, items)
        if match_idx is not None and items[match_idx]["status"] == "queued":
            items[match_idx]["pr"] = pr.get("number")

    # Active workers enrichment
    active_workers: list[dict[str, Any]] = []
    if args.active_json:
        try:
            loaded = json.loads(Path(args.active_json).read_text(encoding="utf-8"))
            if isinstance(loaded, list):
                active_workers = loaded
        except (OSError, json.JSONDecodeError):
            pass
    for wk in active_workers:
        match_idx = best_item_match(str(wk.get("title", "")), items)
        if match_idx is not None and items[match_idx]["status"] == "queued":
            items[match_idx]["wip"] = True

    # Count all code PRs merged since loop start (excluding docs(todo) sync commits)
    since_git = start_dto.strftime("%Y-%m-%d %H:%M:%S %z")
    main_since = run_git(
        repo,
        ["log", "--first-parent", f"--since={since_git}", "--format=%h\t%ai\t%s", ref],
        check=False,
    ).strip().splitlines()
    code_prs = [l for l in main_since if "docs(todo)" not in l.lower()]
    sync_prs = [l for l in main_since if "docs(todo)" in l.lower()]

    # Build continuous hourly buckets from loop start hour to latest commit hour
    end_dto = parse_git_iso(live_point["ts"] + ":00 " + start_dto.strftime("%z")) if live_point else orch_raw[-1]["dto"]
    hr_counts: Counter[str] = Counter()
    for l in code_prs:
        parts = l.split("\t", 2)
        if len(parts) >= 2:
            hr_counts[parts[1][:13] + ":00"] += 1

    bug_pts = [p for p in orch_raw if p["d"] > 0]
    bug_start_t = bug_pts[0]["t"] if bug_pts else None
    full_resume_pt = next((p for p in orch_raw if bug_start_t and p["t"] > bug_start_t and p["d"] == 0), None)
    full_resume_t = full_resume_pt["t"] if full_resume_pt else None

    start_hr = start_dto.replace(minute=0, second=0, microsecond=0)
    end_hr = end_dto.replace(minute=0, second=0, microsecond=0)
    # Cap hourly bar chart to last 72h if loop spans many days so bars remain readable
    if (end_hr - start_hr).total_seconds() > 72 * 3600:
        start_hr = end_hr - dt.timedelta(hours=72)

    hourly_bars: list[dict[str, Any]] = []
    cur_hr = start_hr
    while cur_hr <= end_hr:
        key = cur_hr.strftime("%Y-%m-%d %H:00")
        ct = int(cur_hr.timestamp())
        if bug_start_t is None:
            phase = "full"
        elif ct < bug_start_t:
            phase = "hydra"
        elif full_resume_t is None or ct < full_resume_t:
            phase = "bugfix"
        else:
            phase = "full"
        hourly_bars.append({
            "k": key,
            "lbl": cur_hr.strftime("%d.%m %H:00"),
            "short": cur_hr.strftime("%H"),
            "dayLbl": f"{cur_hr.day} {months[cur_hr.month - 1]}",
            "n": hr_counts.get(key, 0),
            "phase": phase,
        })
        cur_hr += dt.timedelta(hours=1)

    # Update today's daily snapshot if live_point adjusted count
    if live_point:
        day_k = live_point["ts"][:10]
        daily_map[day_k] = {"d": day_k, "tot": live_point["tot"], "subj": live_point["subj"][:90]}

    daily_series = list(daily_map.values())
    orch_clean = [
        {k: p[k] for k in ("t", "ts", "h", "pr", "b", "d", "tot", "subj")}
        for p in orch_raw
    ]

    peak_entry = max(orch_raw, key=lambda p: p["tot"])
    eff_backlog = max(0, len(cur_b) - merged_pending_count)

    def fmt_short_ts(dto: dt.datetime) -> str:
        return f"{dto.day} {months[dto.month - 1]}, {dto.strftime('%H:%M')}"

    payload = {
        "lang": args.lang,
        "repoName": repo_name,
        "branch": branch,
        "refLabel": ref_label,
        "todoPath": args.todo_path,
        "mode": mode_str,
        "tzOffsetSec": tz_offset_sec,
        "latestHash": orch_raw[-1]["h"],
        "latestPr": orch_raw[-1]["pr"],
        "latestTs": orch_raw[-1]["ts"],
        "latestTsShort": fmt_short_ts(end_dto),
        "startTsShort": fmt_short_ts(start_dto),
        "peakTsShort": fmt_short_ts(peak_entry["dto"]),
        "loopSpan": fmt_date_span(start_dto, end_dto, months),
        "fullSpan": fmt_month_span(daily_series[0]["d"], daily_series[-1]["d"], months),
        "fileBacklog": len(cur_b),
        "fileDeferred": len(cur_d),
        "effectiveCount": eff_backlog,
        "pendingSyncPr": pending_sync_pr,
        "peakCount": peak_entry["tot"],
        "codePrsMerged": len(code_prs),
        "syncPrsMerged": len(sync_prs),
        "openPrCount": len(open_prs),
        "activeWorkerCount": len(active_workers),
        "orch": orch_clean,
        "live": live_point,
        "hourly": hourly_bars,
        "daily": daily_series,
        "items": items,
    }

    out_path_str = None
    if args.out:
        out_path = Path(args.out).resolve()
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(render_html(payload, tr), encoding="utf-8")
        out_path_str = str(out_path)

    if args.text:
        spark = build_sparkline([p["tot"] for p in orch_clean] + ([live_point["tot"]] if live_point else []))
        area_counts = Counter(it["area"] for it in items if it["status"] != "merged_pending_sync")
        areas_txt = ", ".join(f"{k}: {v}" for k, v in area_counts.most_common())
        sys.stderr.write(
            f"# {repo_name} ({ref_label} {payload['latestHash']})\n"
            f"- Remaining: **{eff_backlog}**"
            + (f" ({len(cur_b)} in {args.todo_path}, PR #{pending_sync_pr} pending sync)" if pending_sync_pr else "")
            + (f" + {len(cur_d)} deferred" if cur_d else "")
            + "\n"
            f"- Loop ({payload['loopSpan']}): start {orch_clean[0]['tot']} -> peak {peak_entry['tot']} -> now {eff_backlog}  `{spark}`\n"
            f"- Code PRs merged: {len(code_prs)} | Open PRs: {len(open_prs)} | Active workers: {len(active_workers)}\n"
            + (f"- Areas: {areas_txt}\n" if areas_txt else "")
        )

    summary = {
        "repoName": repo_name,
        "branch": branch,
        "refLabel": ref_label,
        "latestCommit": orch_raw[-1]["h"],
        "latestPr": orch_raw[-1]["pr"],
        "latestTs": orch_raw[-1]["ts"],
        "fileBacklog": len(cur_b),
        "fileDeferred": len(cur_d),
        "effectiveBacklog": eff_backlog,
        "pendingSyncPr": pending_sync_pr,
        "peakCount": peak_entry["tot"],
        "codePrsMerged": len(code_prs),
        "syncPrsMerged": len(sync_prs),
        "openPrCount": len(open_prs),
        "activeWorkerCount": len(active_workers),
        "orchPoints": len(orch_clean),
        "dailyPoints": len(daily_series),
        "outPath": out_path_str,
        "items": [{"idx": it["idx"], "title": it["title"], "area": it["area"], "status": it["status"], "pr": it["pr"], "wip": it["wip"]} for it in items],
    }
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
