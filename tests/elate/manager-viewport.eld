;;; manager-viewport.eld --- manager routes viewport to origin window -*- mode: emacs-lisp; -*-
;; Run with:
;;   make test-elate-manager-viewport
;; The session block loads tests/elate/harness.el, which copies the real
;; config into the elate sandbox and loads it.  The steps then drive real
;; keys through the command loop.
;;
;; Regression: `agent-shell-manager-goto' runs with the manager's
;; dedicated bottom side window selected, and `agent-shell-display-action'
;; is `display-buffer-same-window', which refuses dedicated windows —
;; the viewport used to land in an arbitrary fallback window.  The config
;; records the window the manager was opened from as a window parameter
;; ON THE MANAGER WINDOW (per-frame, dies with the window), selects it
;; before showing the viewport, and the transient manager hides itself
;; afterwards.  Also covers q closing the manager in evil emacs state
;; (upstream major-mode binding) and in evil normal state (the config's
;; evil-define-key aux binding, restoring q from evil-record-macro).

(:name "agent-shell manager routes the viewport to the origin window"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 30 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init to finish.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils))"
         :timeout 90)

  (:comment "Startup noise (a *Compile-Log* split) would pollute the
window checks; start from a single clean window.")
  (:eval "(progn (switch-to-buffer \"*scratch*\") (delete-other-windows) t)")

  (:comment "The routing advices are installed on the real package.")
  (:eval "(progn (require 'agent-shell) (require 'agent-shell-manager) t)")
  (:assert (:eval "(and (advice-member-p
                         #'my/agent-shell-manager--record-origin
                         'agent-shell-manager-toggle)
                        (advice-member-p
                         #'my/agent-shell-manager-goto-viewport
                         'agent-shell-manager-goto))"))

  (:comment "Fixture: an agent-shell-mode buffer carrying a selected
session id (so `my/agent-shell-goto-viewport' shows immediately instead
of deferring to session-selected), plus a plain origin buffer in the
root window.")
  (:eval "(progn
            (setq my-mgr-shell (get-buffer-create \"Mock Agent @ probe\"))
            (with-current-buffer my-mgr-shell
              (agent-shell-mode)
              (setq-local agent-shell--state
                          (list :agent-config
                                (list :mode-line-name \"Mock\"
                                      :buffer-name \"Mock Agent @ probe\")
                                :client nil
                                :session (list :id \"sess-probe-1\")))
              (setq-local shell-maker--config
                          (make-shell-maker-config
                           :name \"agent\"
                           :prompt \"Mock> \"
                           :prompt-regexp \"Mock> \"))
              (setq-local comint-prompt-regexp \"Mock> \"))
            (switch-to-buffer (get-buffer-create \" *mgr-origin-buf*\"))
            (setq my-mgr-origin-window (selected-window))
            t)")
  (:wait "idle")

  (:comment "Open the manager through the real entry (M-x).")
  (:keys "M-x agent-shell-manager-toggle RET")
  (:wait "idle")
  (:assert (:eval "(and (eq (window-buffer (selected-window))
                            (get-buffer \"*Agent-Shell Buffers*\"))
                        (eq (window-parameter (selected-window) 'window-side)
                            'bottom))"))

  (:comment "The toggle advice recorded the origin window as a window
parameter on the manager window itself.")
  (:assert (:eval "(eq (window-parameter (selected-window)
                                         'my/agent-shell-manager-origin)
                       my-mgr-origin-window)"))

  (:comment "The fixture session is the listed row; the manager opens in
evil emacs state (special-mode parent chain), so RET reaches the
major-mode map's `agent-shell-manager-goto'.")
  (:assert (:eval "(with-current-buffer \"*Agent-Shell Buffers*\"
                     (and (eq (tabulated-list-get-id) my-mgr-shell)
                          (eq evil-state 'emacs)))"))

  (:comment "RET shows the viewport in the ORIGIN window and hides the
transient manager (pre-fix the viewport landed in a fallback window
because same-window refuses the dedicated manager side window).")
  (:keys "RET")
  (:wait "idle")
  (:assert (:eval "(null (get-buffer-window \"*Agent-Shell Buffers*\"))"))
  (:assert (:eval "(eq (window-buffer my-mgr-origin-window)
                       (get-buffer (concat (buffer-name my-mgr-shell)
                                           agent-shell-viewport--suffix)))"))
  (:assert (:eval "(eq (selected-window) my-mgr-origin-window)"))

  (:comment "q closes the manager in evil emacs state (upstream binding).")
  (:keys "M-x agent-shell-manager-toggle RET")
  (:wait "idle")
  (:keys "q")
  (:wait "idle")
  (:assert (:eval "(null (get-buffer-window \"*Agent-Shell Buffers*\"))"))

  (:comment "q also closes it in evil NORMAL state, where evil binds q
to evil-record-macro; the config's evil-define-key aux binding restores
quit-window.")
  (:keys "M-x agent-shell-manager-toggle RET")
  (:wait "idle")
  (:eval "(progn (evil-normal-state) t)")
  (:keys "q")
  (:wait "idle")
  (:assert (:eval "(and (null (get-buffer-window \"*Agent-Shell Buffers*\"))
                        (not (eq last-command 'evil-record-macro)))"))

  (:comment "Clean up fixture buffers and windows.")
  (:eval "(progn
            (dolist (b (list my-mgr-shell
                             (get-buffer (concat (buffer-name my-mgr-shell)
                                                 agent-shell-viewport--suffix))
                             (get-buffer \" *mgr-origin-buf*\")
                             (get-buffer \"*Agent-Shell Buffers*\")))
              (when (buffer-live-p b) (kill-buffer b)))
            (delete-other-windows)
            t)")))
