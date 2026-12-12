;;; startup-matrix-driver.el --- record startup state for tests/startup-matrix.sh -*- lexical-binding: t; -*-

;;; Commentary:
;; Loaded by tests/startup-matrix.sh after the real init in batch, TTY,
;; GUI, daemon, and daemon-client modes.  It writes KEY=VALUE lines
;; describing which startup path was taken; the shell harness asserts
;; those values.  This is deliberately not an ERT test: the values only
;; make sense in a fresh process started as that mode.

;;; Code:

(defun startup-matrix--line (key value)
  "Return a KEY=VALUE line for the startup matrix report."
  (format "%s=%s\n" key value))

(let* ((mode (or (getenv "MATRIX_MODE") "unknown"))
       (file (getenv "MATRIX_RESULT_FILE"))
       (require-agent (equal (getenv "MATRIX_REQUIRE_AGENT") "1"))
       (hook (and (boundp 'my-test-frame-hook)
                  my-test-frame-hook))
       (entry-buffer (buffer-name))
       (entry-dir default-directory))
  (when require-agent
    (require 'agent-shell nil t))
  (when file
    (with-temp-file file
      (insert
       (startup-matrix--line "mode" mode)
       (startup-matrix--line
        "init-loaded"
        (if (and (boundp 'my-emacs-d) (featurep 'init-utils)) "t" "nil"))
       (startup-matrix--line "daemonp" (if (daemonp) "t" "nil"))
       (startup-matrix--line "noninteractive" (if noninteractive "t" "nil"))
       (startup-matrix--line "graphic" (if (display-graphic-p) "t" "nil"))
       (startup-matrix--line
        "package-enable"
        (if (bound-and-true-p package-enable-at-startup) "t" "nil"))
       (startup-matrix--line
        "disable-idle"
        (if (and (boundp 'my-disable-idle-timer) my-disable-idle-timer)
            "t" "nil"))
       (startup-matrix--line
        "table-borders"
        (if (and (boundp 'agent-shell-markdown-table-use-unicode-borders)
                 agent-shell-markdown-table-use-unicode-borders)
            "t" "nil"))
       (startup-matrix--line
        "xterm-mouse"
        (if (bound-and-true-p xterm-mouse-mode) "t" "nil"))
       (startup-matrix--line
        "agent-loaded"
        (if (featurep 'agent-shell) "t" "nil"))
       (startup-matrix--line
        "frame-hook"
        (cond ((null hook) "none")
              ((equal (plist-get hook :kind) "gui") "gui")
              (t "tty")))
       (startup-matrix--line
        "buffer" (prin1-to-string entry-buffer))
       (startup-matrix--line "default-directory" (or entry-dir "nil"))
       (startup-matrix--line
        "daemon-env" (or (getenv "MATRIX_DAEMON_ENV") "nil"))
       (startup-matrix--line
        "client-env" (or (getenv "MATRIX_CLIENT_ENV") "nil")))))
  (when (equal (getenv "MATRIX_DELETE_FRAME") "1")
    (ignore-errors (delete-frame)))
  (when (equal (getenv "MATRIX_EXIT") "1")
    (kill-emacs)))

(provide 'startup-matrix-driver)
;;; startup-matrix-driver.el ends here
