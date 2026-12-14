#!/bin/sh
# Run the interactive elate scenario and clean up its sandbox.
#
# elate's own teardown can leave the sandboxed Emacs process behind.  The
# wrapper gives the run a private ELATE_HOME, so every session directory
# and process belongs to this run; cleanup kills those processes and
# removes the whole home.  It also verifies the repository's elpa was not
# modified.  Entry: make test-elate (interactive.eld) and
# make test-elate-dashboard (dashboard.eld); SCENARIO overrides the file.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd) || exit 1
SCENARIO=${SCENARIO:-$REPO/tests/elate/interactive.eld}
ELATE=${ELATE:-elate}
ELPA_DIR=${ELPA_DIR:-$REPO/elpa}
TIMEOUT=${ELATE_TIMEOUT:-300}
# Cold boots of the full-config harness can exceed elate's fixed 30s
# agent-startup window (it copies elpa into the sandbox during init);
# one retry lands on a warm page cache.  A run that passes on retry is
# reported FLAKY and still exits 0.
RETRIES=${ELATE_RETRIES:-1}

MARK=
OUT=
ELATE_HOME=

# shellcheck disable=SC2317  # cleanup is called from the EXIT/INT/TERM trap
cleanup() {
  if [ -n "$ELATE_HOME" ] && command -v pgrep >/dev/null 2>&1; then
    _pids=$(pgrep -f -- "$ELATE_HOME/" 2>/dev/null || true)
    if [ -n "$_pids" ]; then
      for _pid in $_pids; do kill "$_pid" 2>/dev/null || true; done
      sleep 1
      _pids=$(pgrep -f -- "$ELATE_HOME/" 2>/dev/null || true)
      for _pid in $_pids; do kill -9 "$_pid" 2>/dev/null || true; done
    fi
  fi
  [ -n "$ELATE_HOME" ] && rm -rf "$ELATE_HOME"
  [ -n "$MARK" ] && rm -f "$MARK"
  [ -n "$OUT" ] && rm -f "$OUT"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

command -v "$ELATE" >/dev/null 2>&1 \
  || { echo "elate not found; install it or use uvx elate" >&2; exit 1; }
[ -f "$SCENARIO" ] || { echo "missing $SCENARIO" >&2; exit 1; }
[ -d "$ELPA_DIR" ] || { echo "elpa missing: $ELPA_DIR (run make install first)" >&2; exit 1; }

MARK=$(mktemp) || exit 1
OUT=$(mktemp) || exit 1
ELATE_HOME=$(mktemp -d) || exit 1
mkdir -p "$ELATE_HOME/tmp" || exit 1
TMPDIR="$ELATE_HOME/tmp"
export ELATE_HOME ELPA_DIR TMPDIR

timeout --kill-after=5 "$TIMEOUT" "$ELATE" --json run --retries "$RETRIES" "$SCENARIO" >"$OUT" 2>&1
status=$?
cat "$OUT"

if find "$ELPA_DIR" -newer "$MARK" -print -quit 2>/dev/null | grep -q .; then
  echo "elpa was modified by the elate scenario" >&2
  exit 1
fi

exit "$status"
