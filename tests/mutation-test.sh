#!/bin/sh
# Mutation-testing harness for the checks converted from CLAUDE.md.
#
# For each mutation: build a throwaway sandbox copy of the repo, inject
# one violation, run the real entry (`make lint`, or `make compile` for
# M3), and require it to fail with the expected marker in its output.
# A clean control sandbox must pass both entries.  Exit 0 only when
# every mutation is caught and the control is clean.
#
# Sandbox rules (CLAUDE.md section 5): the real elpa/ is only ever
# READ.  Lint mutations symlink it (locate-library only reads).  The
# M3 compile mutation runs with a sandbox HOME on the same filesystem
# as the repo and a hardlink copy of elpa, so package machinery can
# never write through to the real directory.  After every run we check
# that nothing in the real elpa/ was modified.

set -u

REPO=$(cd "$(dirname "$0")/.." && pwd)
MARK=$(mktemp) || exit 1
TMPBASE="${TMPDIR:-/tmp}/mutation"
RESULTS=""
FAILURES=0

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

check_elpa_untouched() {
  if find "$REPO/elpa" -newer "$MARK" -print -quit 2>/dev/null | grep -q .; then
    echo "FAIL: real elpa/ was modified by a mutation run" >&2
    rm -f "$MARK"
    exit 1
  fi
}

# Lint sandbox: full lint corpus + symlinked (read-only) elpa.
make_sandbox() { # $1 = name; prints the sandbox directory
  d=$(mktemp -d "$TMPBASE-$1-XXXXXX") || fail "mktemp $1"
  (cd "$REPO" && cp -a lisp tests tools site-lisp Makefile \
      init.el early-init.el custom-set-variables.el "$d/") || fail "copy for $1"
  ln -s "$REPO/elpa" "$d/elpa"
  echo "$d"
}

# Compile sandbox (M3, control-compile): whole repo minus .git/elpa/
# eln-cache/auto-save-list, hardlink copy of elpa, sandbox HOME.
# Must live on the same filesystem as the real elpa for hardlinks.
make_compile_sandbox() { # $1 = name; prints the sandbox HOME
  base="${XDG_CACHE_HOME:-$HOME/.cache}/mutation-$1-$$"
  H="$base/home"
  mkdir -p "$H/.emacs.d" || fail "mkdir $H"
  if [ "$(stat -c %d "$REPO/elpa" 2>/dev/null)" != \
       "$(stat -c %d "$H/.emacs.d" 2>/dev/null)" ]; then
    fail "sandbox ($H) not on the same filesystem as elpa; hardlinks impossible"
  fi
  (cd "$REPO" && tar cf - --exclude=.git --exclude=elpa \
      --exclude=eln-cache --exclude=auto-save-list .) | \
      (cd "$H/.emacs.d" && tar xf -) || fail "copy for $1"
  cp -al "$REPO/elpa" "$H/.emacs.d/elpa" || fail "hardlink elpa for $1"
  echo "$H"
}

inject() { # $1 = sandbox dir, $2 = file (relative), $3 = content
  printf '\n%s\n' "$3" >> "$1/$2" || fail "inject into $1/$2"
}

# run_lint SANDBOX; sets LINT_STATUS/LINT_LOG
run_lint() {
  LINT_LOG="$1/lint.log"
  (cd "$1" && make lint > lint.log 2>&1)
  LINT_STATUS=$?
}

# run_compile HOME; sets COMPILE_STATUS/COMPILE_LOG
run_compile() {
  COMPILE_LOG="$1/.emacs.d/compile.log"
  (cd "$1/.emacs.d" && HOME="$1" make compile > compile.log 2>&1)
  COMPILE_STATUS=$?
}

expect_lint_fail() { # $1 = name, $2 = marker regex (grep -E), $3 = log
  if [ "$LINT_STATUS" -ne 0 ] && grep -qE "$2" "$3"; then
    RESULTS="$RESULTS $1:caught"
    echo "[$1] caught"
  else
    RESULTS="$RESULTS $1:NOT-CAUGHT"
    FAILURES=$((FAILURES + 1))
    echo "[$1] NOT CAUGHT (exit=$LINT_STATUS, marker=$2)"
    tail -3 "$3" >&2
  fi
}

echo "== mutation matrix (lint checks + compile obsolete gate) =="

# --- M1: unclosed form at end of file
d=$(make_sandbox m1-broken-paren)
inject "$d" lisp/init-utils.el "(defun broken-parse-test ("
run_lint "$d"
expect_lint_fail M1-broken-paren "init-utils.el" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- M2: defun without docstring (checkdoc debt)
d=$(make_sandbox m2-checkdoc)
inject "$d" lisp/init-utils.el "(defun mutation-no-docstring () t)"
run_lint "$d"
expect_lint_fail M2-checkdoc "checkdoc" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- M3: new obsolete call (lsh, obsolete since 29.1; not whitelisted)
H=$(make_compile_sandbox m3-obsolete)
inject "$H/.emacs.d" lisp/init-utils.el "(defun mutation-lsh-helper (x) \"doc\" (lsh x 1))"
run_compile "$H"
if [ "$COMPILE_STATUS" -ne 0 ] && grep -qE "obsolete" "$COMPILE_LOG"; then
  RESULTS="$RESULTS M3-obsolete:caught"
  echo "[M3-obsolete] caught"
else
  RESULTS="$RESULTS M3-obsolete:NOT-CAUGHT"
  FAILURES=$((FAILURES + 1))
  echo "[M3-obsolete] NOT CAUGHT (exit=$COMPILE_STATUS)"
  grep -i obsolete "$COMPILE_LOG" | head -3 >&2
fi
check_elpa_untouched
rm -rf "$(dirname "$H")"

# --- M4: nonexistent package
d=$(make_sandbox m4-deps)
inject "$d" lisp/init-utils.el "(use-package mutation-nonexistent-pkg-xyz :ensure nil)"
run_lint "$d"
expect_lint_fail M4-deps "mutation-nonexistent-pkg-xyz" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- M5: conflicting top-level setq
d=$(make_sandbox m5-setq)
inject "$d" lisp/init-utils.el '(setq default-input-method "mutated")'
run_lint "$d"
expect_lint_fail M5-setq "default-input-method" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- M6: duplicate defun
d=$(make_sandbox m6-defun)
inject "$d" lisp/init-utils.el '(defun my-evil-mode-p () "mutation" t)'
run_lint "$d"
expect_lint_fail M6-defun "no-dup-config" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- M7: duplicate keybindings (global-set-key + leader definer)
d=$(make_sandbox m7-keybind)
inject "$d" lisp/init-utils.el "(global-set-key (kbd \"C-c P\") 'ignore)
(my-comma-leader-def \"/\" 'ignore)"
run_lint "$d"
if [ "$LINT_STATUS" -ne 0 ] \
   && grep -qE "C-c P" "$LINT_LOG" \
   && grep -qE "leader:" "$LINT_LOG"; then
  RESULTS="$RESULTS M7-keybind:caught"
  echo "[M7-keybind] caught (both)"
else
  RESULTS="$RESULTS M7-keybind:NOT-CAUGHT"
  FAILURES=$((FAILURES + 1))
  echo "[M7-keybind] NOT CAUGHT (exit=$LINT_STATUS)"
fi
check_elpa_untouched
rm -rf "$d"

# --- M8: duplicate advice
d=$(make_sandbox m8-advice)
inject "$d" lisp/init-utils.el "(advice-add 'evil-insert-state :around #'ignore)"
run_lint "$d"
expect_lint_fail M8-advice "no-dup-config" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- M9: ert-deftest outside tests/
d=$(make_sandbox m9-placement)
printf '(ert-deftest stray-mutation-test () t)\n' > "$d/lisp/stray-ert-test.el"
run_lint "$d"
expect_lint_fail M9-placement "stray-ert-test" "$LINT_LOG"
check_elpa_untouched
rm -rf "$d"

# --- N1 (negative): distinct advice where keywords are NOT a conflict
d=$(make_sandbox n1-advice-distinct)
inject "$d" lisp/init-utils.el "(advice-add 'evil-insert-state :after #'ignore)"
run_lint "$d"
if [ "$LINT_STATUS" -eq 0 ]; then
  RESULTS="$RESULTS N1-advice-distinct:clean"
  echo "[N1-advice-distinct] clean (distinct where accepted)"
else
  RESULTS="$RESULTS N1-advice-distinct:FALSE-POSITIVE"
  FAILURES=$((FAILURES + 1))
  echo "[N1-advice-distinct] FALSE POSITIVE (exit=$LINT_STATUS)"
  tail -5 "$LINT_LOG" >&2
fi
check_elpa_untouched
rm -rf "$d"

# --- Control: clean sandbox passes lint
d=$(make_sandbox control)
run_lint "$d"
if [ "$LINT_STATUS" -eq 0 ]; then
  RESULTS="$RESULTS control-lint:clean"
  echo "[control-lint] clean"
else
  RESULTS="$RESULTS control-lint:DIRTY"
  FAILURES=$((FAILURES + 1))
  echo "[control-lint] DIRTY (exit=$LINT_STATUS)"
  tail -5 "$LINT_LOG" >&2
fi
check_elpa_untouched
rm -rf "$d"

# --- Control: clean compile sandbox passes make compile
H=$(make_compile_sandbox control-compile)
run_compile "$H"
if [ "$COMPILE_STATUS" -eq 0 ]; then
  RESULTS="$RESULTS control-compile:clean"
  echo "[control-compile] clean"
else
  RESULTS="$RESULTS control-compile:DIRTY"
  FAILURES=$((FAILURES + 1))
  echo "[control-compile] DIRTY (exit=$COMPILE_STATUS)"
  tail -5 "$COMPILE_LOG" >&2
fi
check_elpa_untouched
rm -rf "$(dirname "$H")"

rm -f "$MARK"
echo "== results:$RESULTS =="
if [ "$FAILURES" -eq 0 ]; then
  echo "mutation matrix: 9/9 caught, 1/1 negative clean, control clean"
  exit 0
else
  echo "mutation matrix: $FAILURES failure(s)"
  exit 1
fi
