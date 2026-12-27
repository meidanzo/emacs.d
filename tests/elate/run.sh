#!/bin/sh

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd) || exit 1
SCENARIO=${SCENARIO:-$REPO/tests/elate/interactive.eld}
ELATE=${ELATE:-elate}
ELPA_DIR=${ELPA_DIR:-$REPO/elpa}
TIMEOUT=${ELATE_TIMEOUT:-300}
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

# Print only the verdict and the failing assertions; the failed step's state
# snapshot and sandbox logs stay in the files named on failure, so they never
# flood the caller's context.
summarize() {
  python3 -I - "$1" <<'PY'
import json
import sys


def trim(text, limit=800):
    text = " ".join(str(text).split())
    return text if len(text) <= limit else text[:limit] + " ..."


try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        data = json.load(handle)
except Exception:
    sys.exit(2)
if isinstance(data, dict) and "steps" not in data and data.get("error"):
    print("error: %s" % trim(data["error"]))
    sys.exit(0)
if not isinstance(data, dict) or "steps" not in data:
    sys.exit(2)
status = data.get("status") or ("pass" if data.get("success") else "fail")
if status == "skip":
    print("SKIP: %s" % data.get("skip_reason", ""))
    sys.exit(0)
bits = ["%d passed" % data.get("passed", 0)]
for key, label in (("failed", "failed"),
                   ("optional_failed", "optional-failed"),
                   ("xpass", "XPASS"), ("xfail", "xfail"),
                   ("skipped", "skipped"), ("not_run", "not run")):
    value = data.get(key, 0)
    if value:
        bits.append("%d %s" % (value, label))
verdict = ("FLAKY" if status == "flaky"
           else "PASS" if data.get("success") else "FAIL")
print("%s: %s in %.2fs" % (verdict, ", ".join(bits),
                           data.get("duration", 0.0)))
if data.get("error"):
    print("error: %s" % trim(data["error"]))
if data.get("init_error"):
    print("init error: %s" % trim(data["init_error"]))
for rec in data.get("steps") or []:
    gating = ((rec.get("status") == "failed" and not rec.get("optional"))
              or rec.get("status") == "xpass")
    if not gating:
        continue
    print("  step %s %s: %s" % (rec.get("index"), rec.get("verb"),
                                trim(rec.get("summary", ""), 200)))
    if rec.get("error"):
        print("    error: %s" % trim(rec["error"]))
    mismatches = (rec.get("detail") or {}).get("mismatches")
    if isinstance(mismatches, dict):
        for count, (key, pair) in enumerate(mismatches.items()):
            if count >= 10:
                print("    ... %d more mismatches" % (len(mismatches) - count))
                break
            if isinstance(pair, dict):
                print("    mismatch %s: expected=%s actual=%s"
                      % (key, trim(pair.get("expected"), 200),
                         trim(pair.get("actual"), 200)))
PY
}

run_elate() {
  timeout --kill-after=5 "$TIMEOUT" "$ELATE" --json run --retries "$RETRIES" "$SCENARIO" >"$OUT" 2>&1
}

start_failed() {
  python3 -I - "$OUT" <<'PY'
import json
import sys

try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        data = json.load(handle)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(data, dict) and "steps" not in data
         and not data.get("ok", True) else 1)
PY
}

run_elate
status=$?
if [ "$status" -ne 0 ] && start_failed; then
  # elate's own --retries does not retry a sandbox whose start window
  # elapsed (cold boot); one more attempt warms it up.
  echo "retrying: the sandbox session failed to start"
  run_elate
  status=$?
fi

if summarize "$OUT"; then
  :
else
  lines=$(wc -l <"$OUT")
  if [ "$lines" -gt 30 ]; then
    head -n 15 "$OUT"
    echo "... ($lines lines total)"
    tail -n 15 "$OUT"
  else
    cat "$OUT"
  fi
fi
if [ "$status" -ne 0 ]; then
  RAW=$(mktemp "${ELATE_FAIL_LOG_DIR:-/tmp}/elate-fail-XXXXXX.json") || RAW=
  if [ -n "$RAW" ] && cp "$OUT" "$RAW"; then
    echo "raw result: $RAW"
    # Preserve each session's log/ before cleanup removes ELATE_HOME.
    LOGS="${RAW%.json}.logs"
    for _dir in "$ELATE_HOME"/sessions/*/log; do
      [ -d "$_dir" ] || continue
      _sess=$(basename "$(dirname "$_dir")")
      if mkdir -p "$LOGS/$_sess"; then
        cp -R "$_dir/." "$LOGS/$_sess/" 2>/dev/null || true
      fi
    done
    [ -d "$LOGS" ] && echo "sandbox logs: $LOGS"
  fi
fi

if find "$ELPA_DIR" -newer "$MARK" -print -quit 2>/dev/null | grep -q .; then
  echo "elpa was modified by the elate scenario" >&2
  exit 1
fi

exit "$status"
