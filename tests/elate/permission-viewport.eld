;;; permission-viewport.eld --- permission transient in viewport -*- mode: emacs-lisp; -*-
;; Run with:
;;   make test-elate-permission-viewport
;; The session block loads tests/elate/harness.el, which copies the real
;; config into the elate sandbox and loads it.  The steps then drive real
;; keys through the command loop.
;;
;; Regression: agent-shell-permission-transient anchors the permission
;; menu on the shell buffer's window (`--target-window').  Under
;; `agent-shell-prefer-viewport-interaction' the shell stays hidden, so
;; the automatic popup never fired and `agent-shell-permission-transient-menu'
;; raised "Select the requesting agent-shell window".  The config reroutes
;; the target to the session's on-screen viewport and binds C-c C-q in the
;; viewport keymaps.

(:name "agent-shell permission transient in viewport"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 30 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init to finish.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils))"
         :timeout 60)

  (:comment "The rerouting advice is installed on the real package.")
  (:eval "(require 'agent-shell-permission-transient)")
  (:assert (:eval "(advice-member-p
                    'my/agent-shell-permission-transient-target-window
                    'agent-shell-permission-transient--target-window)"))

  (:comment "Fixture: an agent-shell-mode buffer whose viewport, not the
shell itself, is displayed in the selected window.  A pending permission
request is queued the same way `--enqueue' does (reminder overlay,
lifecycle subscriptions, current request).")
  (:eval "(progn
            (setq my-ptv-shell (get-buffer-create \" *ptv-shell*\"))
            (with-current-buffer my-ptv-shell
              (agent-shell-mode)
              (setq-local agent-shell--state
                          (list :agent-config
                                (list :mode-line-name \"Mock\"
                                      :buffer-name \"Mock\")
                                :client nil))
              ;; view-mode's header walks the shell history, which needs
              ;; the shell-maker config the real shells carry.
              (setq-local shell-maker--config
                          (make-shell-maker-config
                           :name \"agent\"
                           :prompt \"Mock> \"
                           :prompt-regexp \"Mock> \"))
              (setq-local comint-prompt-regexp \"Mock> \")
              (setq agent-shell-permission-transient--bypass-permissions nil))
            (setq my-ptv-viewport
                  (get-buffer-create (concat (buffer-name my-ptv-shell)
                                             agent-shell-viewport--suffix)))
            (with-current-buffer my-ptv-viewport
              (agent-shell-viewport-view-mode))
            (switch-to-buffer my-ptv-viewport)
            t)")
  (:wait "idle")
  (:assert (:eval "(eq (window-buffer) my-ptv-viewport)"))

  (:comment "Queue a permission request through the package's own entry.")
  (:eval "(progn
            (setq my-ptv-permission
                  (list (cons :tool-call
                              (list (cons :kind \"edit\")
                                    (cons :permission-request-id \"req-1\")))
                        (cons :options
                              (list (list (cons :kind \"allow_once\")
                                          (cons :option-id \"opt-allow\"))
                                    (list (cons :kind \"reject_once\")
                                          (cons :option-id \"opt-reject\"))))
                        (cons :respond (lambda (_option-id)
                                         (setq my-ptv-responded t)))))
            (with-current-buffer my-ptv-shell
              (agent-shell-permission-transient--enqueue
               my-ptv-permission my-ptv-shell))
            t)")
  (:wait "idle")
  (:assert (:eval "(= (agent-shell-permission-transient-pending-count) 1)"))

  (:comment "The rerouted target window is the viewport window the user
is looking at, so every consumer of `--target-window' now sees the
window the permission belongs to (pre-fix this returned nil because the
shell buffer is hidden).")
  (:eval "(with-current-buffer my-ptv-viewport
            (setq my-ptv-target
                  (agent-shell-permission-transient--target-window)))")
  (:assert (:eval "(eq my-ptv-target (selected-window))"))

  (:comment "C-c C-q in the viewport opens the transient (pre-fix this
raised \"Select the requesting agent-shell window\").")
  (:keys "C-c C-q")
  (:wait "idle")
  (:assert (:eval "(transient-active-prefix
                    'agent-shell-permission-transient--menu)"))

  (:comment "Allow-once answers the queued request and empties the queue.")
  (:keys "y")
  (:wait "idle")
  (:assert (:eval "my-ptv-responded"))
  (:assert (:eval "(= (agent-shell-permission-transient-pending-count) 0)"))

  (:comment "Clean up the fixture buffers and the transient window.")
  (:eval "(progn
            (ignore-errors (agent-shell-permission-transient--clear-owner))
            (with-current-buffer my-ptv-viewport
              (agent-shell-permission-transient-mode -1))
            (kill-buffer my-ptv-viewport)
            (kill-buffer my-ptv-shell)
            t)")))
