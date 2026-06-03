#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  debug-session.sh [--run-dir DIR] [options]

Build a chronological timeline of an orchestrator run from per-worker
artifacts (meta.json, interventions.jsonl, watcher.log, state.json, result.json,
auto-answers.state). Useful for post-mortems and for diagnosing why a
specific worker stalled, escalated, or closed.

If --run-dir is omitted, picks the most recent directory under
.cmux-orchestrator/runs/ relative to PWD.

Options:
  --run-dir DIR        run directory; default: latest .cmux-orchestrator/runs/*
  --worker ID          limit to one worker (matches WORKER_DIR basename)
  --format FORMAT      markdown | text | jsonl ; default: markdown
  --screen-tail N      include last N lines of screen.last.txt per worker; default: 0
  --no-color           force plain output (text format only)

Output goes to stdout. Exit codes:
  0  success
  1  invalid input / run dir not found / no workers in run dir
USAGE
}

RUN_DIR=""
WORKER_FILTER=""
FORMAT="markdown"
SCREEN_TAIL=0
USE_COLOR=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --worker) WORKER_FILTER="$2"; shift 2 ;;
    --format) FORMAT="$2"; shift 2 ;;
    --screen-tail) SCREEN_TAIL="$2"; shift 2 ;;
    --no-color) USE_COLOR=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

case "$FORMAT" in
  markdown|text|jsonl) ;;
  *) echo "unsupported format: $FORMAT" >&2; usage; exit 1 ;;
esac

if [[ -z "$RUN_DIR" ]]; then
  candidate=""
  if [[ -d .cmux-orchestrator/runs ]]; then
    candidate="$(find .cmux-orchestrator/runs -mindepth 1 -maxdepth 1 -type d 2>/dev/null \
      | sort | tail -n 1)"
  fi
  if [[ -z "$candidate" ]]; then
    echo "no --run-dir given and no runs found under .cmux-orchestrator/runs/" >&2
    exit 1
  fi
  RUN_DIR="$candidate"
fi

if [[ ! -d "$RUN_DIR" ]]; then
  echo "run-dir not found: $RUN_DIR" >&2
  exit 1
fi
if [[ ! -d "$RUN_DIR/workers" ]]; then
  echo "no workers/ subdirectory under $RUN_DIR" >&2
  exit 1
fi

# Delegate the actual data shuffling to python — bash is too clumsy for
# heterogeneous-source timeline merging and pretty-printing.
exec python3 - "$RUN_DIR" "$WORKER_FILTER" "$FORMAT" "$SCREEN_TAIL" "$USE_COLOR" <<'PY'
from __future__ import annotations
import json, os, sys
from pathlib import Path

run_dir = Path(sys.argv[1])
worker_filter = sys.argv[2]
fmt = sys.argv[3]
screen_tail = int(sys.argv[4] or 0)
use_color = sys.argv[5] == "1" and sys.stdout.isatty() and fmt == "text"

def color(text: str, c: str) -> str:
    if not use_color:
        return text
    codes = {
        "dim": "\033[2m", "bold": "\033[1m",
        "red": "\033[31m", "green": "\033[32m", "yellow": "\033[33m",
        "blue": "\033[34m", "magenta": "\033[35m", "cyan": "\033[36m",
    }
    return f"{codes.get(c,'')}{text}\033[0m"

def load_json(path: Path):
    if not path.exists() or path.stat().st_size == 0:
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return None

def load_jsonl(path: Path):
    if not path.exists():
        return []
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            out.append(json.loads(line))
        except Exception:
            pass
    return out

def parse_watcher_log(path: Path):
    """watcher.log lines are: 'YYYY-MM-DDTHH:MM:SSZ <message>'"""
    if not path.exists():
        return []
    out = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        raw = raw.rstrip()
        if not raw:
            continue
        # First whitespace splits timestamp from message.
        parts = raw.split(None, 1)
        if len(parts) != 2:
            continue
        ts, msg = parts[0], parts[1]
        if "T" not in ts or "Z" not in ts:
            continue
        out.append({"timestamp": ts, "message": msg})
    return out

workers_dir = run_dir / "workers"
worker_dirs = sorted(
    p for p in workers_dir.iterdir()
    if p.is_dir() and (not worker_filter or p.name == worker_filter)
)
if not worker_dirs:
    print(f"no workers found in {workers_dir}" + (f" matching {worker_filter!r}" if worker_filter else ""), file=sys.stderr)
    sys.exit(1)

# Per-worker data + flat event stream.
per_worker = {}
all_events = []

for wd in worker_dirs:
    wid = wd.name
    meta = load_json(wd / "meta.json") or {}
    state = load_json(wd / "state.json") or {}
    result = load_json(wd / "result.json")
    interventions = load_jsonl(wd / "interventions.jsonl")
    watcher_lines = parse_watcher_log(wd / "watcher.log")
    auto_state_path = wd / "auto-answers.state"
    auto_fires = []
    if auto_state_path.exists():
        for line in auto_state_path.read_text(encoding="utf-8").splitlines():
            cols = line.split("\t")
            if len(cols) >= 3:
                auto_fires.append({"name": cols[0], "epoch": cols[1], "iso": cols[2]})

    per_worker[wid] = {
        "meta": meta, "state": state, "result": result,
        "interventions": interventions, "watcher_lines": watcher_lines,
        "auto_fires": auto_fires,
    }

    for ev in interventions:
        all_events.append({
            "ts": ev.get("timestamp",""),
            "worker": wid,
            "kind": "intervention",
            "detail": ev,
        })
    for wl in watcher_lines:
        all_events.append({
            "ts": wl["timestamp"],
            "worker": wid,
            "kind": "watcher",
            "detail": {"message": wl["message"]},
        })
    for af in auto_fires:
        all_events.append({
            "ts": af["iso"],
            "worker": wid,
            "kind": "auto-answer",
            "detail": {"name": af["name"]},
        })

all_events.sort(key=lambda e: (e["ts"], e["worker"]))

def fmt_intervention(ev):
    sender = ev.get("sender","?")
    action = ev.get("action","?")
    kind = ev.get("payload_kind","")
    value = ev.get("payload_value","")
    reason = ev.get("reason") or ""
    dry = " [dry-run]" if ev.get("dry_run") else ""
    val_short = (value or "").splitlines()[0][:80] if value else ""
    return f"{sender}/{action}({kind}={val_short!r}){dry} — {reason}"

def fmt_event(ev) -> str:
    ts = ev["ts"]
    w = ev["worker"]
    if ev["kind"] == "intervention":
        body = fmt_intervention(ev["detail"])
    elif ev["kind"] == "watcher":
        body = ev["detail"]["message"]
    elif ev["kind"] == "auto-answer":
        body = f"rule fired: {ev['detail']['name']}"
    else:
        body = json.dumps(ev["detail"])
    return f"{ts}  {w:<18}  {ev['kind']:<12}  {body}"

# ---------- Output ----------

if fmt == "jsonl":
    for ev in all_events:
        print(json.dumps({"timestamp": ev["ts"], "worker": ev["worker"],
                          "kind": ev["kind"], "detail": ev["detail"]}, ensure_ascii=False))
    sys.exit(0)

def render_header():
    if fmt == "markdown":
        print(f"# debug-session: {run_dir.name}\n")
        print(f"Run dir: `{run_dir}`  ")
        print(f"Workers: {len(per_worker)} ({', '.join(per_worker)})  ")
        print(f"Events: {len(all_events)}\n")
    else:
        print(f"debug-session: {run_dir.name}")
        print(f"  run-dir : {run_dir}")
        print(f"  workers : {len(per_worker)} ({', '.join(per_worker)})")
        print(f"  events  : {len(all_events)}")
        print()

def render_worker_summary(wid: str, data: dict):
    meta = data["meta"]; state = data["state"]; result = data["result"]
    agent = meta.get("agent","?")
    role  = meta.get("role","?")
    surface = meta.get("surface_ref") or "<none>"
    launch = meta.get("launch","?")
    mode = meta.get("mode","?")
    sentinel = meta.get("sentinel","")
    res_status = (result or {}).get("status") if isinstance(result, dict) else None
    sentinel_seen = state.get("sentinel_seen", False)
    sentinel_status = state.get("sentinel_status")
    needs_help = state.get("needs_help_pending", False)
    idle = state.get("idle_seconds")
    aa_count = state.get("auto_answers_fired", 0)
    n_intervene = len(data["interventions"])

    if fmt == "markdown":
        print(f"## `{wid}` — {agent} / {role}")
        print()
        print(f"- surface: `{surface}`, launch: `{launch}`, mode: `{mode}`")
        print(f"- sentinel: `{sentinel}`")
        print(f"- result.json: {res_status!r}")
        print(f"- watcher final: sentinel_seen={sentinel_seen} ({sentinel_status!r}), needs_help_pending={needs_help}, idle={idle}s, auto_answers_fired={aa_count}")
        print(f"- interventions logged: {n_intervene}")
        print()
    else:
        print(f"== {wid} ({agent}/{role}, {surface}, launch={launch}) ==")
        print(f"   sentinel        : {sentinel}")
        print(f"   result.json     : {res_status}")
        print(f"   watcher final   : sentinel_seen={sentinel_seen} ({sentinel_status}), "
              f"needs_help_pending={needs_help}, idle={idle}s, auto_answers_fired={aa_count}")
        print(f"   interventions   : {n_intervene}")
        print()

def render_worker_timeline(wid: str, data: dict):
    events = [e for e in all_events if e["worker"] == wid]
    if not events:
        return
    if fmt == "markdown":
        print(f"### Timeline — `{wid}`\n")
        print("```")
    else:
        print(f"-- timeline: {wid} --")
    for ev in events:
        print(fmt_event(ev))
    if fmt == "markdown":
        print("```")
    print()

    if screen_tail > 0:
        path = run_dir / "workers" / wid / "screen.last.txt"
        if path.exists():
            tail = path.read_text(encoding="utf-8").splitlines()[-screen_tail:]
            if fmt == "markdown":
                print(f"### Screen tail — `{wid}` (last {screen_tail} lines)\n")
                print("```")
                print("\n".join(tail))
                print("```")
            else:
                print(f"-- screen tail: {wid} (last {screen_tail} lines) --")
                print("\n".join(tail))
            print()

def render_unified_timeline():
    if not all_events:
        return
    if fmt == "markdown":
        print("## Unified timeline\n")
        print("```")
    else:
        print("-- unified timeline (all workers) --")
    for ev in all_events:
        print(fmt_event(ev))
    if fmt == "markdown":
        print("```")
    print()

render_header()
for wid, data in per_worker.items():
    render_worker_summary(wid, data)
if worker_filter:
    render_worker_timeline(worker_filter, per_worker[worker_filter])
else:
    for wid, data in per_worker.items():
        render_worker_timeline(wid, data)
    if len(per_worker) > 1:
        render_unified_timeline()
PY
