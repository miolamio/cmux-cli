#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: collect-results.sh RUN_DIR" >&2
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

RUN_DIR="$1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -d "$RUN_DIR/workers" ]]; then
  echo "error: no workers directory under $RUN_DIR" >&2
  exit 1
fi

python3 - "$RUN_DIR" "$SCRIPT_DIR/validate-contract.py" <<'PY'
from __future__ import annotations
import json
import subprocess
import sys
from pathlib import Path

run_dir = Path(sys.argv[1])
validator = Path(sys.argv[2])
results = []
errors = []
for result_path in sorted((run_dir / "workers").glob("*/result.json")):
    proc = subprocess.run([sys.executable, str(validator), str(result_path), "--quiet"], text=True, capture_output=True)
    if proc.returncode != 0:
        errors.append({"path": str(result_path), "error": proc.stderr.strip()})
        continue
    payload = json.loads(result_path.read_text(encoding="utf-8"))
    results.append(payload)

summary = {
    "run_dir": str(run_dir),
    "workers": len(results),
    "by_status": {},
    "results": results,
    "errors": errors,
}
for item in results:
    summary["by_status"][item["status"]] = summary["by_status"].get(item["status"], 0) + 1
print(json.dumps(summary, indent=2, ensure_ascii=False))
PY
