#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  start-top-level.sh "HIGH LEVEL TASK"

Starts a new cmux workspace whose command is a top-level Claude Code session
invoking /cmux-orchestrate with the supplied task.

Environment knobs:
  CMUX_ORCH_REPO       repository/workdir; default: current directory
  ORCH_TOP_CLAUDE_CMD  default: claude
  ORCH_CMUX_NEW_FLAGS  optional extra flags for cmux new-workspace
USAGE
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi

TASK="$*"
REPO="${CMUX_ORCH_REPO:-$PWD}"
CLAUDE_CMD="${ORCH_TOP_CLAUDE_CMD:-claude}"

if ! command -v cmux >/dev/null 2>&1; then
  echo "error: cmux is not available" >&2
  exit 127
fi
if ! command -v "$CLAUDE_CMD" >/dev/null 2>&1; then
  echo "error: $CLAUDE_CMD is not available" >&2
  exit 127
fi

quoted_skill_arg=$(python3 -c 'import shlex,sys; print(shlex.quote(sys.argv[1]))' "/cmux-orchestrate $TASK")
cmux new-workspace --cwd "$REPO" ${ORCH_CMUX_NEW_FLAGS:-} --command "$CLAUDE_CMD $quoted_skill_arg"
