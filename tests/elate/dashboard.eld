;;; dashboard.eld --- agent-shell dashboard keybinding regression -*- mode: emacs-lisp; -*-

(:name "agent-shell dashboard keybindings"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 30 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init to finish.  `init-utils' is
loaded early, before init-ai installs the dashboard keys, so wait for
init-ai itself.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-ai))"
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
  (:assert (:eval "(eq (current-buffer) (get-buffer \"*elate-dash-comma*\"))"))

  (:comment "Same-window arrival at a viewport clears the unseen flag.
window-selection-change-functions does not fire when the selected
window's buffer changes in place, so this path goes through the
window-buffer-change-functions entry installed by the config.")
  (:eval "(progn
            (require 'agent-shell-viewport)
            (require 'agent-shell-dashboard)
            (let ((shell (get-buffer-create \"*elate-fake-shell*\")))
              (with-current-buffer shell
                (setq major-mode 'agent-shell-mode))
              (get-buffer-create
               (concat \"*elate-fake-shell*\" agent-shell-viewport--suffix))
              (puthash shell t agent-shell-dashboard--unseen))
            t)")
  (:eval "(switch-to-buffer (concat \"*elate-fake-shell*\" agent-shell-viewport--suffix))")
  (:wait "until" :pred "(not (gethash (get-buffer \"*elate-fake-shell*\") agent-shell-dashboard--unseen))" :timeout 10)
  (:eval "(progn
            (remhash (get-buffer \"*elate-fake-shell*\") agent-shell-dashboard--unseen)
            (kill-buffer (concat \"*elate-fake-shell*\" agent-shell-viewport--suffix))
            (kill-buffer \"*elate-fake-shell*\")
            t)")))
