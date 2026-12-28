SHELL = /bin/sh
EMACS ?= emacs
EMACSCLIENT ?= emacsclient
ELATE ?= elate
ELPA_DIR ?= $(HOME)/.emacs.d/elpa
PROFILER =
RM = @rm -rf
EMACS_BATCH_OPTS = --batch -Q --debug-init --eval "(setq my-disable-idle-timer t)"

.PHONY: test test-matrix test-elate test-elate-dashboard test-elate-permission-viewport test-elate-manager-viewport test-elate-transcript test-elate-gptel-drawer clean githooks spellcheck compile compile-baseline install lint mutation lint-baseline

# Delete byte-compiled files etc.
clean:
	$(RM) *~
	$(RM) \#*\#
	$(RM) *.elc
	$(RM) lisp/*.elc

githooks:
	cd `git rev-parse --show-toplevel`/.git/hooks && ln -s ../../githooks/pre-commit pre-commit && cd -

install: clean
	@$(EMACS) $(EMACS_BATCH_OPTS) -l init.el

# Delete byte-compiled files etc.
spellcheck:
	@LANG=en_US.UTF-8 $(EMACS) $(EMACS_BATCH_OPTS) -L site-lisp/wucuo -l site-lisp/wucuo/wucuo.el -l tools/spellcheck.el

# Compile the personal Lisp files.  `byte-compile-file' reports syntax
# errors by returning nil while Emacs still exits 0, so collect those
# failures and fail only on them; warnings are counted and must stay at
# or below the total in tests/bytecompile-baseline (regenerate after a
# reduction with: make compile-baseline).
# Obsolete usage is the exception: any obsolete function/variable
# warning not matched by tests/obsolete-whitelist.eld (one anchored
# grep -E pattern per line, no comments; format: file:.*‘symbol’)
# fails the target.
compile: install
	@log=$$(mktemp); \
	$(EMACS) $(EMACS_BATCH_OPTS) \
	  -l init.el \
	  --eval "(defvar my-byte-compile-failed nil)" \
	  --eval "(advice-add 'byte-compile-file :around (lambda (orig file &rest args) (let ((result (apply orig file args))) (unless result (push file my-byte-compile-failed)) result)))" \
	  -l tests/my-byte-compile.el \
	  --eval "(when my-byte-compile-failed (message \"Byte-compile failed: %S\" (nreverse my-byte-compile-failed)) (kill-emacs 1))" \
	  > $$log 2>&1; \
	status=$$?; \
	if [ $$status -ne 0 ]; then \
	  cat $$log; \
	  rm -f $$log; \
	  exit 1; \
	fi; \
	warnings=$$(grep -c "Warning:" $$log || true); \
	obsolete=$$(grep -E "‘[^’]*’ is an obsolete (function|variable)|avoid ‘[^’]*’" $$log | grep -vE -f tests/obsolete-whitelist.eld || true); \
	if [ -n "$$obsolete" ]; then \
	  echo "New obsolete usage (whitelist: tests/obsolete-whitelist.eld):"; \
	  echo "$$obsolete"; \
	  rm -f $$log; \
	  exit 1; \
	fi; \
	if [ -n "$$BASELINE_UPDATE" ]; then \
		echo "$$warnings" > tests/bytecompile-baseline; \
		echo "tests/bytecompile-baseline updated to $$warnings"; \
		rm -f $$log; \
		exit 0; \
	fi; \
	if [ ! -f tests/bytecompile-baseline ]; then \
		echo "missing tests/bytecompile-baseline (run: make compile-baseline)"; \
		rm -f $$log; \
		exit 1; \
	fi; \
	baseline=$$(cat tests/bytecompile-baseline); \
	if [ "$$warnings" -gt "$$baseline" ]; then \
		echo "Byte-compile warnings $$warnings exceed baseline $$baseline (tests/bytecompile-baseline):"; \
		grep "Warning:" $$log | tail -n 20; \
		rm -f $$log; \
		exit 1; \
	fi; \
	echo "Byte-compile OK ($$warnings warning(s), baseline $$baseline)"; \
	rm -f $$log

# Regenerate tests/bytecompile-baseline from the current tree (uses the
# same count as the compile check).  Ratchet down only; an increase is
# visible in the file's diff.
compile-baseline:
	@$(MAKE) --no-print-directory compile BASELINE_UPDATE=1

# Run tests.
test: compile spellcheck
	@$(EMACS) $(EMACS_BATCH_OPTS) -l init.el -l tests/emacs.d-test.el
	@$(EMACS) -Q --batch -l tests/test-ide-config.el -f ert-run-tests-batch-and-exit

# Exercise the real init in batch, direct TTY, daemon, and daemon-client
# modes; direct GUI and daemon+GUI run under Xvfb when Emacs has X support.
# This covers the daemonp/display-graphic-p branches that plain batch or
# daemon-only tests cannot both see.  CI runs the headless part; GUI runs
# locally.  pre-commit does not run this target.
test-matrix: install
	@ELPA_DIR="$(ELPA_DIR)" EMACS="$(EMACS)" EMACSCLIENT="$(EMACSCLIENT)" sh tests/startup-matrix.sh

# Interactive smoke test on the real config in an elate TTY sandbox.
# Requires elate on PATH; not part of pre-commit or CI.  The scenario
# harness copies the config and elpa into the sandbox; this target
# verifies the real elpa was not modified.
test-elate: install
	@ELPA_DIR="$(ELPA_DIR)" ELATE="$(ELATE)" sh tests/elate/run.sh

# Keybinding regression for the agent-shell dashboard: ", s d" in evil
# normal/visual state and "C-c o d" in emacs state must jump to the
# dashboard window, not merely render its buffer.  Same sandbox contract
# as test-elate (copied config/elpa, real elpa verified unmodified).
test-elate-dashboard: install
	@ELPA_DIR="$(ELPA_DIR)" ELATE="$(ELATE)" SCENARIO="$(CURDIR)/tests/elate/dashboard.eld" sh tests/elate/run.sh

# Permission-transient-in-viewport regression: under
# `agent-shell-prefer-viewport-interaction' the permission menu must open
# (C-c C-q) and answer from the viewport even though the shell buffer is
# hidden.  Same sandbox contract as test-elate.
test-elate-permission-viewport: install
	@ELPA_DIR="$(ELPA_DIR)" ELATE="$(ELATE)" SCENARIO="$(CURDIR)/tests/elate/permission-viewport.eld" sh tests/elate/run.sh

# Manager window-routing regression: RET on a manager row must place the
# session viewport in the window the manager was opened from (recorded as
# a window parameter on the manager window), hide the transient manager,
# and q must close the manager in evil emacs and normal state.  Same
# sandbox contract as test-elate.
test-elate-manager-viewport: install
	@ELPA_DIR="$(ELPA_DIR)" ELATE="$(ELATE)" SCENARIO="$(CURDIR)/tests/elate/manager-viewport.eld" sh tests/elate/run.sh

# Conclusions-only org-transcript regression: a real agent-shell session
# driven through the real submit entry point and notification handler, with
# a scripted ACP agent (tests/elate/mock-acp.py, needs python3 on PATH).
# Asserts on the transcript: thought and tool-call updates never reach an
# org transcript; user prompts and agent messages do; streamed message
# chunks (empty, leading-newline, heading split across chunks, a "## "
# heading in one chunk) stay byte-for-byte; a section heading never shares a
# line with earlier text, including after a turn left the file mid-line; a
# .md transcript stays unfiltered.  Same sandbox contract as test-elate.
test-elate-transcript: install
	@ELPA_DIR="$(ELPA_DIR)" ELATE="$(ELATE)" SCENARIO="$(CURDIR)/tests/elate/transcript.eld" sh tests/elate/run.sh

# gptel drawer regression: ", c w" opens the gptel chat buffer in a focused
# bottom side window, closes it when selected, and selects the existing window
# instead of splitting again when it is already visible.  Same sandbox
# contract as test-elate.
test-elate-gptel-drawer: install
	@ELPA_DIR="$(ELPA_DIR)" ELATE="$(ELATE)" SCENARIO="$(CURDIR)/tests/elate/gptel-drawer.eld" sh tests/elate/run.sh

# Run static lint checks converted from CLAUDE.md rules
# (tests/lint.el: parse, checkdoc baseline, dependency resolution,
# duplicate config, test placement).
lint:
	@$(EMACS) --batch -Q -l tests/lint.el -f ert-run-tests-batch-and-exit

# Mutation-test the lint checks: inject each violation into a sandbox
# copy and require the corresponding check to catch it (tests/mutation-test.sh).
mutation:
	@sh tests/mutation-test.sh

# Regenerate tests/checkdoc-baseline.eld from the current tree (uses
# the same counter as the lint check itself).
lint-baseline:
	@$(EMACS) --batch -Q -l tests/lint.el --eval "(lint-generate-checkdoc-baseline)"
