;;; dashboard.eld --- agent-shell dashboard keybinding regression -*- mode: emacs-lisp; -*-
;; Run with: make test-elate-dashboard
;; The session block loads tests/elate/harness.el, which copies the real
;; config into the elate sandbox and loads it.  The steps then drive real
;; keys through the command loop.
;;
;; Regression: `my-agent-shell-dashboard' requires `agent-shell' before
;; calling the dashboard autoload (avoids a `use-package :after'
;; re-entry), but the dashboard package only pops to its buffer when
;; called interactively.  A plain call renders the buffer without showing
;; it, so the keys below would appear to do nothing; the call must go
;; through `call-interactively'.
;;
;; Toggle: pressing the same keys inside the dashboard must return to
;; the previous buffer (like , b b), and pressing them again must come
;; back to the dashboard — in both evil normal (, s d) and emacs
;; (C-c o d) state.

(:name "agent-shell dashboard keybindings"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 30 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init to finish.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils))"
         :timeout 60)

  (:comment "Both keys resolve to the dashboard wrapper.")
  (:assert (:eval "(eq (lookup-key global-map (kbd \"C-c o d\"))
                       'my-agent-shell-dashboard)"))
  (:assert (:eval "(and (boundp 'evil-normal-state-map)
                        (eq (lookup-key evil-normal-state-map (kbd \",sd\"))
                            'my-agent-shell-dashboard))"))
  (:assert (:eval "(and (boundp 'evil-visual-state-map)
                        (eq (lookup-key evil-visual-state-map (kbd \",sd\"))
                            'my-agent-shell-dashboard))"))

  (:comment "C-c o d in a plain buffer (emacs state) jumps to the dashboard.")
  (:eval "(progn
            (switch-to-buffer (get-buffer-create \"*elate-dash-c-c*\"))
            (fundamental-mode)
            (when (fboundp 'evil-emacs-state) (evil-emacs-state))
            t)")
  (:wait "idle")
  (:keys "C-c o d")
  (:wait "idle")
  (:assert (:eval "(and (get-buffer-window \"*agent-shell-dashboard*\")
                        (eq (window-buffer)
                            (get-buffer \"*agent-shell-dashboard*\")))"))

  (:comment ", s d in evil normal state jumps to the dashboard.")
  (:eval "(progn
            (switch-to-buffer (get-buffer-create \"*elate-dash-comma*\"))
            (fundamental-mode)
            (when (fboundp 'evil-normal-state) (evil-normal-state))
            t)")
  (:wait "idle")
  (:keys ",sd")
  (:wait "idle")
  (:assert (:eval "(and (get-buffer-window \"*agent-shell-dashboard*\")
                        (eq (window-buffer)
                            (get-buffer \"*agent-shell-dashboard*\")))"))

  (:comment ", s d inside the dashboard toggles back to the previous buffer.")
  (:wait "idle")
  (:keys ",sd")
  (:wait "idle")
  (:assert (:eval "(eq (current-buffer) (get-buffer \"*elate-dash-comma*\"))"))

  (:comment ", s d again returns to the dashboard.")
  (:keys ",sd")
  (:wait "idle")
  (:assert (:eval "(eq (window-buffer)
                       (get-buffer \"*agent-shell-dashboard*\"))"))

  (:comment "C-c o d in emacs state also toggles back from the dashboard.")
  (:eval "(progn (when (fboundp 'evil-emacs-state) (evil-emacs-state)) t)")
  (:wait "idle")
  (:keys "C-c o d")
  (:wait "idle")
  (:assert (:eval "(eq (current-buffer) (get-buffer \"*elate-dash-comma*\"))"))))
