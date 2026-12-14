#!/bin/sh
# Startup matrix: exercise the real init in batch, direct TTY, daemon,
# daemon+TTY client, direct GUI, and daemon+GUI client, then assert the
# environment-specific values that differ between those paths.
#
# Why: batch and daemon tests do not cover each other.  The daemon has no
# graphical frame while init runs, so init-time (display-graphic-p) branches
# and daemonp branches can look correct in one mode and wrong in another.
# This harness pins the current behaviour of every startup path.
#
# Sandbox rules (CLAUDE.md section 5): copy the real config and elpa into a
# private temp dir; use a temp HOME/XDG tree; never write to the user's
# config, elpa, or live Emacs.  Every external command is bounded by
# timeout; daemons and Xvfb are tracked by PID and cleaned up.
#
# GUI modes need an X-capable Emacs and Xvfb.  They are skipped when either
# is absent, unless MATRIX_REQUIRE_GUI=1 (local force; CI's Emacs has no X).
# A skipped mode is reported as "unverified" at the end, so a green run
# never looks like every startup branch was exercised.
#
# Usage: sh tests/startup-matrix.sh
# Entry: make test-matrix

set -u

REPO=$(cd "$(dirname "$0")/.." && pwd) || exit 1
ELPA_DIR=${ELPA_DIR:-$REPO/elpa}
EMACS=${EMACS:-emacs}
EMACSCLIENT=${EMACSCLIENT:-emacsclient}
START_TIMEOUT=${MATRIX_START_TIMEOUT:-120}
CLIENT_TIMEOUT=${MATRIX_CLIENT_TIMEOUT:-30}
TMPBASE=${TMPDIR:-/tmp}

TMP=
MARK=
SANDBOX=
SB_HOME=
SB_RUN=
DAEMON_NAME=
DAEMON_PID=
DAEMON_SEQ=0
XVFB_PID=
DISPLAY_N=
MATRIX_DISPLAY=
GUI=0
# The three modes that only run when GUI=1.  Named here so the summary can
# report them as unverified instead of letting "N checks passed" imply they
# ran.
GUI_MODES="gui-direct daemon-gui-client daemon-gui-client-late"
CLEANED=
FAILURES=0
CHECKS=0

say() {
  printf '%s\n' "$*"
}

fail() {
  say "FAIL: $*" >&2
  exit 1
}

fail_log() {
  log=$1
  shift
  say "FAIL: $*" >&2
  if [ -f "$log" ]; then
    tail -n 30 "$log" >&2
  fi
  exit 1
}

stop_daemon() {
  [ -n "$DAEMON_NAME" ] || return 0
  timeout 10 "$EMACSCLIENT" -s "$DAEMON_NAME" -e '(kill-emacs)' \
    >/dev/null 2>&1 || true
  if [ -n "$DAEMON_PID" ]; then
    _i=0
    while [ "$_i" -lt 50 ] && kill -0 "$DAEMON_PID" 2>/dev/null; do
      sleep 0.1
      _i=$((_i + 1))
    done
    if kill -0 "$DAEMON_PID" 2>/dev/null; then
      kill "$DAEMON_PID" 2>/dev/null || true
      _i=0
      while [ "$_i" -lt 20 ] && kill -0 "$DAEMON_PID" 2>/dev/null; do
        sleep 0.1
        _i=$((_i + 1))
      done
      kill -9 "$DAEMON_PID" 2>/dev/null || true
    fi
  fi
  DAEMON_NAME=
  DAEMON_PID=
}

kill_xvfb() {
  [ -n "$XVFB_PID" ] || return 0
  kill "$XVFB_PID" 2>/dev/null || true
  _i=0
  while [ "$_i" -lt 20 ] && kill -0 "$XVFB_PID" 2>/dev/null; do
    sleep 0.1
    _i=$((_i + 1))
  done
  kill -9 "$XVFB_PID" 2>/dev/null || true
  wait "$XVFB_PID" 2>/dev/null || true
  XVFB_PID=
}

cleanup() {
  [ -n "$CLEANED" ] && return 0
  CLEANED=1
  stop_daemon
  kill_xvfb
  [ -n "$MARK" ] && rm -f "$MARK"
  if [ -n "$TMP" ]; then
    if [ "$FAILURES" -ne 0 ] && [ "${MATRIX_KEEP:-0}" = 1 ]; then
      say "kept sandbox: $TMP"
    else
      rm -rf "$TMP"
    fi
  fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

check_elisp() {
  MATRIX_CHECK_FILE=$1 timeout 15 "$EMACS" --batch -Q \
    --eval '(with-temp-buffer
              (insert-file-contents (getenv "MATRIX_CHECK_FILE"))
              (check-parens))' >/dev/null 2>&1 \
    || fail "Elisp syntax check failed: $1"
}

check_elpa_untouched() {
  if find "$ELPA_DIR" -newer "$MARK" -print -quit 2>/dev/null | grep -q .; then
    fail "elpa/ was modified by the startup matrix"
  fi
}

make_sandbox() {
  TMP=$(mktemp -d "$TMPBASE/emacs-startup-matrix.XXXXXX") \
    || fail "mktemp failed"
  MARK=$TMP/.elpa-marker
  : > "$MARK"
  SANDBOX=$TMP/emacs.d
  SB_HOME=$TMP/home
  SB_RUN=$TMP/run
  mkdir -p "$SANDBOX" "$SB_HOME" "$SB_RUN" \
    "$TMP/cache" "$TMP/config" "$TMP/data" "$TMP/results" "$TMP/logs" \
    "$TMP/client-cwd" "$TMP/tmp" "$SB_HOME/.local/share/emacs-rime" \
    || fail "mkdir sandbox failed"

  for f in init.el early-init.el custom-set-variables.el; do
    if [ -f "$REPO/$f" ]; then
      cp -a "$REPO/$f" "$SANDBOX/" || fail "copy $f"
    fi
  done
  cp -a "$REPO/lisp" "$REPO/site-lisp" "$SANDBOX/" \
    || fail "copy lisp/site-lisp"
  [ -f "$SANDBOX/init.el" ] || fail "init.el missing from sandbox"
  [ -f "$SANDBOX/early-init.el" ] || fail "early-init.el missing from sandbox"
  [ -d "$ELPA_DIR" ] || fail "elpa missing: $ELPA_DIR (run make install first)"
  cp -a "$ELPA_DIR" "$SANDBOX/elpa" || fail "copy elpa"
  # With `--init-directory $SANDBOX' (direct/daemon) or `-l $SANDBOX/init.el'
  # (batch, which sets `user-emacs-directory' from the init file), the
  # quickstart file lives in $SANDBOX itself, not in elpa/.  Remove both
  # the source and the compiled file so every mode starts with the
  # per-package activation path; each mode also removes them right before
  # it runs, since the previous mode's init may have recreated them.
  rm -f "$SANDBOX/package-quickstart.el" "$SANDBOX/package-quickstart.elc"

  # Load the real early-init after pointing package-user-dir at the copied
  # elpa, and stop package installation from reaching the network.
  mv "$SANDBOX/early-init.el" "$SANDBOX/early-init-real.el"
  cat > "$SANDBOX/early-init.el" <<'EOF'
;;; -*- lexical-binding: t; -*-
;; Generated by tests/startup-matrix.sh.
(setq package-user-dir
      (expand-file-name "elpa"
                        (file-name-directory (or load-file-name buffer-file-name))))
(setq my-ask-elpa-mirror nil)
(setq my-treesit-auto-install-grammars nil)
(setq my-color-themes nil)
(defun my-startup-matrix-block-install (&rest _args)
  "Refuse package installation in the startup-matrix sandbox."
  (error "startup-matrix: package installation is blocked"))
(with-eval-after-load 'package
  (advice-add 'package-install :override #'my-startup-matrix-block-install)
  (advice-add 'package-vc-install :override #'my-startup-matrix-block-install)
  (advice-add 'package-refresh-contents :override #'my-startup-matrix-block-install))
(load (expand-file-name "early-init-real.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)
EOF
  check_elisp "$SANDBOX/early-init.el"

  HOME=$SB_HOME
  XDG_RUNTIME_DIR=$SB_RUN
  XDG_CACHE_HOME=$TMP/cache
  XDG_CONFIG_HOME=$TMP/config
  XDG_DATA_HOME=$TMP/data
  TMPDIR=$TMP/tmp
  export HOME XDG_RUNTIME_DIR XDG_CACHE_HOME XDG_CONFIG_HOME XDG_DATA_HOME \
    TMPDIR
  unset DISPLAY EMACS_SOCKET_NAME EMACS_SERVER_FILE
  TERM=${TERM:-xterm-256color}
  export TERM

  DRIVER=$REPO/tests/startup-matrix-driver.el
  FRAME_HOOK=$REPO/tests/startup-matrix-frame-hook.el
  check_elisp "$DRIVER"
  check_elisp "$FRAME_HOOK"
}

# write_runner FILE MODE REQUIRE_AGENT EXIT DELETE_FRAME
write_runner() {
  _file=$1
  _mode=$2
  _require=$3
  _exit=$4
  _delete=$5
  cat > "$_file" <<EOF
(setenv "MATRIX_MODE" "$_mode")
(setenv "MATRIX_RESULT_FILE" "$TMP/results/$_mode.txt")
(setenv "MATRIX_REQUIRE_AGENT" "$_require")
(setenv "MATRIX_EXIT" "$_exit")
(setenv "MATRIX_DELETE_FRAME" "$_delete")
(load "$DRIVER")
EOF
  check_elisp "$_file"
}

result_file() {
  printf '%s/results/%s.txt\n' "$TMP" "$1"
}

have_result() {
  [ -s "$(result_file "$1")" ] || fail_log "$TMP/logs/$1.log" \
    "mode $1 produced no result"
}

check_mode() {
  _mode=$1
  shift
  have_result "$_mode"
  _file=$(result_file "$_mode")
  expect "$_mode" mode "$_mode"
  expect "$_mode" init-loaded t
  for _spec in "$@"; do
    _key=${_spec%%=*}
    _want=${_spec#*=}
    expect "$_mode" "$_key" "$_want"
  done
}

expect() {
  _mode=$1
  _key=$2
  _want=$3
  _file=$(result_file "$_mode")
  _got=$(sed -n "s/^$_key=//p" "$_file" | head -n 1)
  CHECKS=$((CHECKS + 1))
  if [ "$_got" = "$_want" ]; then
    say "ok   $_mode $_key=$_got"
  else
    FAILURES=$((FAILURES + 1))
    say "FAIL $_mode $_key: expected $_want, got ${_got:-<missing>}" >&2
  fi
}

expect_absent() { # FILE LABEL
  CHECKS=$((CHECKS + 1))
  if [ -e "$1" ]; then
    FAILURES=$((FAILURES + 1))
    say "FAIL $2: $1 exists" >&2
  else
    say "ok   $2"
  fi
}

expect_present() { # FILE LABEL
  CHECKS=$((CHECKS + 1))
  if [ -e "$1" ]; then
    say "ok   $2"
  else
    FAILURES=$((FAILURES + 1))
    say "FAIL $2: $1 missing" >&2
  fi
}

start_xvfb() {
  _gui_probe=$(timeout 15 "$EMACS" --batch -Q \
    --eval '(princ (if (or (featurep (quote x)) (featurep (quote pgtk)))
                       "yes" "no"))' 2>/dev/null) \
    || fail "could not probe Emacs GUI support"
  case "$_gui_probe" in
    yes) ;;
    no)
      if [ "${MATRIX_REQUIRE_GUI:-0}" = 1 ]; then
        fail "this Emacs has no X/PGTK support; cannot run GUI modes"
      fi
      say "skip GUI modes: this Emacs has no X/PGTK support"
      GUI=0
      return 0
      ;;
    *)
      fail "unexpected Emacs GUI probe output: $_gui_probe"
      ;;
  esac
  if ! command -v Xvfb >/dev/null 2>&1; then
    if [ "${MATRIX_REQUIRE_GUI:-0}" = 1 ]; then
      fail "Xvfb is required but was not found"
    fi
    say "skip GUI modes: Xvfb not found"
    GUI=0
    return 0
  fi
  _n=90
  while [ "$_n" -le 110 ]; do
    if [ ! -e "/tmp/.X11-unix/X$_n" ] && [ ! -e "/tmp/.X$_n-lock" ]; then
      DISPLAY_N=$_n
      MATRIX_DISPLAY=:$DISPLAY_N
      Xvfb "$MATRIX_DISPLAY" -screen 0 1280x800x24 -ac -nolisten tcp \
        >"$TMP/logs/xvfb.log" 2>&1 &
      XVFB_PID=$!
      _i=0
      while [ "$_i" -lt 150 ]; do
        if [ -S "/tmp/.X11-unix/X$DISPLAY_N" ]; then
          GUI=1
          say "Xvfb ready on $MATRIX_DISPLAY"
          return 0
        fi
        kill -0 "$XVFB_PID" 2>/dev/null || break
        sleep 0.1
        _i=$((_i + 1))
      done
      kill_xvfb
    fi
    _n=$((_n + 1))
  done
  if [ "${MATRIX_REQUIRE_GUI:-0}" = 1 ]; then
    fail "could not start Xvfb"
  fi
  say "skip GUI modes: could not start Xvfb"
  GUI=0
}

run_batch() {
  _log=$TMP/logs/batch.log
  _runner=$TMP/runner-batch.el
  write_runner "$_runner" batch 1 0 0
  timeout --kill-after=5 "$START_TIMEOUT" "$EMACS" --batch -Q \
    --eval "(setq package-user-dir \"$SANDBOX/elpa\")" \
    --eval '(setq my-ask-elpa-mirror nil)' \
    --eval '(setq my-treesit-auto-install-grammars nil)' \
    --eval '(setq my-color-themes nil)' \
    --eval '(progn
              (require (quote package))
              (defun my-startup-matrix-block-install (&rest _args)
                (error "startup-matrix: package installation is blocked"))
              (advice-add (quote package-install) :override
                          (quote my-startup-matrix-block-install))
              (advice-add (quote package-vc-install) :override
                          (quote my-startup-matrix-block-install))
              (advice-add (quote package-refresh-contents) :override
                          (quote my-startup-matrix-block-install)))' \
    -l "$SANDBOX/init.el" -l "$_runner" >"$_log" 2>&1 \
    || fail_log "$_log" "batch startup failed"
}

run_direct() { # MODE GUI-P
  _mode=$1
  _gui=$2
  _log=$TMP/logs/$_mode.log
  _runner=$TMP/runner-$_mode.el
  _shell=$TMP/run-$_mode.sh
  write_runner "$_runner" "$_mode" 1 1 0
  # A previous mode's init recreated the quickstart file (see make_sandbox);
  # drop it again so this mode really exercises per-package activation.
  rm -f "$SANDBOX/package-quickstart.el" "$SANDBOX/package-quickstart.elc"
  if [ "$_gui" = 1 ]; then
    cat > "$_shell" <<EOF
#!/bin/sh
export DISPLAY='$MATRIX_DISPLAY'
exec '$EMACS' --init-directory '$SANDBOX' -l '$_runner'
EOF
    sh -n "$_shell" || fail "shell syntax check failed: $_shell"
    timeout --kill-after=5 "$START_TIMEOUT" sh "$_shell" >"$_log" 2>&1 \
      || fail_log "$_log" "$_mode startup failed"
  else
    cat > "$_shell" <<EOF
#!/bin/sh
unset DISPLAY
exec '$EMACS' -nw --init-directory '$SANDBOX' -l '$_runner'
EOF
    sh -n "$_shell" || fail "shell syntax check failed: $_shell"
    timeout --kill-after=5 "$START_TIMEOUT" script -q -e -c "sh '$_shell'" \
      /dev/null >"$_log" 2>&1 \
      || fail_log "$_log" "$_mode startup failed"
  fi
}

start_daemon() { # PRELOAD
  _preload=${1:-0}
  DAEMON_SEQ=$((DAEMON_SEQ + 1))
  DAEMON_NAME="startup-matrix-$$-$DAEMON_SEQ"
  _log=$TMP/logs/daemon-start-$DAEMON_SEQ.log
  # See run_direct: drop the quickstart file so the daemon starts with
  # per-package activation.
  rm -f "$SANDBOX/package-quickstart.el" "$SANDBOX/package-quickstart.elc"
  if [ "$GUI" = 1 ]; then
    env MATRIX_DAEMON_ENV="daemon-$DAEMON_SEQ" DISPLAY="$MATRIX_DISPLAY" \
      "$EMACS" --init-directory "$SANDBOX" \
      --fg-daemon="$DAEMON_NAME" >"$_log" 2>&1 &
  else
    env MATRIX_DAEMON_ENV="daemon-$DAEMON_SEQ" \
      "$EMACS" --init-directory "$SANDBOX" \
      --fg-daemon="$DAEMON_NAME" >"$_log" 2>&1 &
  fi
  DAEMON_PID=$!

  _ready=0
  _deadline=$(( $(date +%s) + START_TIMEOUT ))
  while [ "$(date +%s)" -lt "$_deadline" ]; do
    kill -0 "$DAEMON_PID" 2>/dev/null || break
    if timeout 2 "$EMACSCLIENT" -s "$DAEMON_NAME" -e t \
        >/dev/null 2>&1; then
      _ready=1
      break
    fi
    sleep 0.1
  done
  [ "$_ready" = 1 ] || fail_log "$_log" "daemon did not become ready"

  # Load agent-shell before any frame so the daemon's init-time
  # (display-graphic-p) branch is fixed; the GUI client then proves the
  # value from daemon-init time survives into the client frame.  The
  # late-load daemon below deliberately skips this step.
  if [ "$_preload" = 1 ]; then
    timeout "$CLIENT_TIMEOUT" "$EMACSCLIENT" -s "$DAEMON_NAME" \
      -e '(require (quote agent-shell) nil t)' >/dev/null 2>&1 \
      || fail "could not preload agent-shell in daemon"
  fi
  timeout "$CLIENT_TIMEOUT" "$EMACSCLIENT" -s "$DAEMON_NAME" \
    -e "(load \"$FRAME_HOOK\" nil t)" >/dev/null 2>&1 \
    || fail "could not install frame hook in daemon"
  timeout "$CLIENT_TIMEOUT" "$EMACSCLIENT" -s "$DAEMON_NAME" \
    -e "(add-hook 'kill-emacs-hook
                  (lambda ()
                    (with-temp-file \"$TMP/kill-hook-$DAEMON_SEQ.txt\"
                      (insert \"ran\"))))" >/dev/null 2>&1 \
    || fail "could not install kill-emacs probe in daemon"
}

daemon_reset_hook() {
  timeout 5 "$EMACSCLIENT" -s "$DAEMON_NAME" \
    -e '(setq my-test-frame-hook nil)' >/dev/null 2>&1 \
    || fail "could not reset frame hook in daemon"
}

run_daemon_eval() {
  _log=$TMP/logs/daemon.log
  _runner=$TMP/runner-daemon.el
  _shell=$TMP/run-daemon-eval.sh
  write_runner "$_runner" daemon 0 0 0
  # Run from a known client cwd: the server uses the emacsclient cwd as
  # default-directory for the evaluation.  The driver is loaded from a
  # file, so its buffer-name is an implementation detail; the cwd, the
  # absence of a client frame, and the environment are the assertions.
  cat > "$_shell" <<EOF
#!/bin/sh
cd '$TMP/client-cwd'
MATRIX_CLIENT_ENV='client-$DAEMON_SEQ' exec '$EMACSCLIENT' \\
  -s '$DAEMON_NAME' -e '(load "$_runner")'
EOF
  sh -n "$_shell" || fail "shell syntax check failed: $_shell"
  timeout "$CLIENT_TIMEOUT" sh "$_shell" >"$_log" 2>&1 \
    || fail_log "$_log" "daemon eval failed"
}

run_daemon_client() { # MODE GUI-P REQUIRE_AGENT
  _mode=$1
  _gui=$2
  _require=$3
  _log=$TMP/logs/$_mode.log
  _runner=$TMP/runner-$_mode.el
  _shell=$TMP/run-$_mode.sh
  write_runner "$_runner" "$_mode" "$_require" 0 1
  daemon_reset_hook
  if [ "$_gui" = 1 ]; then
    cat > "$_shell" <<EOF
#!/bin/sh
export DISPLAY='$MATRIX_DISPLAY'
MATRIX_CLIENT_ENV='client-$DAEMON_SEQ' exec '$EMACSCLIENT' \\
  -s '$DAEMON_NAME' -c -d '$MATRIX_DISPLAY' -e '(load "$_runner")'
EOF
    sh -n "$_shell" || fail "shell syntax check failed: $_shell"
    timeout --kill-after=5 "$CLIENT_TIMEOUT" script -q -e \
      -c "sh '$_shell'" /dev/null >"$_log" 2>&1 \
      || fail_log "$_log" "$_mode failed"
  else
    cat > "$_shell" <<EOF
#!/bin/sh
MATRIX_CLIENT_ENV='client-$DAEMON_SEQ' exec '$EMACSCLIENT' \\
  -s '$DAEMON_NAME' -t -e '(load "$_runner")'
EOF
    sh -n "$_shell" || fail "shell syntax check failed: $_shell"
    timeout --kill-after=5 "$CLIENT_TIMEOUT" script -q -e \
      -c "sh '$_shell'" /dev/null >"$_log" 2>&1 \
      || fail_log "$_log" "$_mode failed"
  fi
}

command -v "$EMACS" >/dev/null 2>&1 || fail "Emacs not found: $EMACS"
command -v "$EMACSCLIENT" >/dev/null 2>&1 \
  || fail "emacsclient not found: $EMACSCLIENT"
command -v script >/dev/null 2>&1 || fail "script(1) not found"
command -v timeout >/dev/null 2>&1 || fail "timeout(1) not found"

make_sandbox
start_xvfb

say "== startup matrix =="
run_batch
run_direct tty-direct 0
if [ "$GUI" = 1 ]; then
  run_direct gui-direct 1
fi

start_daemon 1
run_daemon_eval
run_daemon_client daemon-tty-client 0 0
if [ "$GUI" = 1 ]; then
  run_daemon_client daemon-gui-client 1 0
fi
expect_absent "$TMP/kill-hook-$DAEMON_SEQ.txt" \
  "daemon client quit must not run kill-emacs-hook"
stop_daemon
expect_present "$TMP/kill-hook-$DAEMON_SEQ.txt" \
  "daemon kill-emacs must run kill-emacs-hook"

if [ "$GUI" = 1 ]; then
  start_daemon 0
  run_daemon_client daemon-gui-client-late 1 1
  expect_absent "$TMP/kill-hook-$DAEMON_SEQ.txt" \
    "daemon client quit must not run kill-emacs-hook (late)"
  stop_daemon
  expect_present "$TMP/kill-hook-$DAEMON_SEQ.txt" \
    "daemon kill-emacs must run kill-emacs-hook (late)"
fi

# The batch mode is the bare `emacs --batch -Q -l init.el` path.  The
# Makefile's make test entry additionally sets my-disable-idle-timer t, so
# this is the stricter baseline: idle timers are not forced on.
check_mode batch \
  daemonp=nil noninteractive=t graphic=nil package-enable=t \
  disable-idle=nil table-borders=nil xterm-mouse=t frame-hook=none \
  daemon-env=nil client-env=nil agent-loaded=t
check_mode tty-direct \
  daemonp=nil noninteractive=nil graphic=nil package-enable=t \
  disable-idle=nil table-borders=nil xterm-mouse=t frame-hook=none \
  daemon-env=nil client-env=nil agent-loaded=t
if [ "$GUI" = 1 ]; then
  check_mode gui-direct \
    daemonp=nil noninteractive=nil graphic=t package-enable=t \
    disable-idle=nil table-borders=t xterm-mouse=nil frame-hook=none \
    daemon-env=nil client-env=nil agent-loaded=t
fi
check_mode daemon \
  daemonp=t noninteractive=nil graphic=nil package-enable=nil \
  disable-idle=t table-borders=nil xterm-mouse=t frame-hook=none \
  default-directory="$TMP/client-cwd/" \
  daemon-env=daemon-1 client-env=nil agent-loaded=t
check_mode daemon-tty-client \
  daemonp=t noninteractive=nil graphic=nil package-enable=nil \
  disable-idle=t table-borders=nil xterm-mouse=t frame-hook=tty \
  daemon-env=daemon-1 client-env=nil agent-loaded=t
if [ "$GUI" = 1 ]; then
  check_mode daemon-gui-client \
    daemonp=t noninteractive=nil graphic=t package-enable=nil \
    disable-idle=t table-borders=nil xterm-mouse=t frame-hook=gui \
    daemon-env=daemon-1 client-env=nil agent-loaded=t
  # Same daemon startup without the preload: agent-shell loads inside the
  # GUI client, the natural lazy-load path, and must see the GUI frame.
  check_mode daemon-gui-client-late \
    daemonp=t noninteractive=nil graphic=t package-enable=nil \
    disable-idle=t table-borders=t xterm-mouse=t frame-hook=gui \
    daemon-env=daemon-2 client-env=nil agent-loaded=t
fi

check_elpa_untouched

if [ "$GUI" = 0 ]; then
  say "unverified (GUI modes skipped): $GUI_MODES"
fi

if [ "$FAILURES" -ne 0 ]; then
  say "startup matrix: $FAILURES/$CHECKS checks failed"
  exit 1
fi
say "startup matrix: $CHECKS checks passed"
