;;; gptel-drawer.eld --- gptel drawer window toggle regression -*- mode: emacs-lisp; -*-

(:name "gptel drawer toggle"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 30 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init, including the AI layer.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils)
                            (featurep 'init-evil) (featurep 'init-ai))"
         :timeout 60)

  (:comment "`, c w' is bound on the evil normal/visual leader.")
  (:assert (:eval "(commandp 'my-gptel-toggle-drawer)"))
  (:assert (:eval "(and (eq (lookup-key evil-normal-state-map (kbd \", c w\"))
                            'my-gptel-toggle-drawer)
                        (eq (lookup-key evil-visual-state-map (kbd \", c w\"))
                            'my-gptel-toggle-drawer))"))

  (:comment "Provide the model catalog the real LiteLLM backend reads.")
  (:eval "(progn
            (make-directory (expand-file-name \"~/.config/litellm\") t)
            (with-temp-file (expand-file-name
                             \"~/.config/litellm/gptel-models.txt\")
              (insert \"ds-deepseek-flash\\n\"))
            t)")

  (:comment "Open a plain main buffer in evil normal state.")
  (:eval "(progn
            (switch-to-buffer (get-buffer-create \"*elate-gptel-main*\"))
            (fundamental-mode)
            (erase-buffer)
            (insert \"main\")
            (when (fboundp 'evil-normal-state) (evil-normal-state))
            (delete-other-windows)
            t)")
  (:wait "idle")
  (:assert (:eval "(and (not (get-buffer \"*LiteLLM*\"))
                        (= (length (window-list)) 1))"))

  (:comment "`, c w' opens *LiteLLM* in a focused bottom side window.")
  (:keys ",cw")
  (:wait "idle")
  (:assert (:eval "(let ((win (get-buffer-window \"*LiteLLM*\")))
                     (and win
                          (eq (window-buffer win) (get-buffer \"*LiteLLM*\"))
                          (eq (selected-window) win)
                          (eq (window-parameter win 'window-side) 'bottom)
                          (get-buffer-window \"*elate-gptel-main*\")
                          (= (length (window-list)) 2)))"))

  (:comment "`, c w' in the drawer closes it and returns to the main window.")
  (:keys ",cw")
  (:wait "idle")
  (:assert (:eval "(and (not (get-buffer-window \"*LiteLLM*\"))
                        (eq (current-buffer) (get-buffer \"*elate-gptel-main*\"))
                        (= (length (window-list)) 1))"))

  (:comment "Reopening reuses the existing gptel buffer.")
  (:keys ",cw")
  (:wait "idle")
  (:assert (:eval "(let ((win (get-buffer-window \"*LiteLLM*\")))
                     (and win
                          (eq (window-buffer win) (get-buffer \"*LiteLLM*\"))
                          (eq (selected-window) win)
                          (= (length (window-list)) 2)))"))

  (:comment "Toggling from another window selects the existing drawer.")
  (:eval "(progn
            (defvar my-elate-gptel-drawer-window nil)
            (setq my-elate-gptel-drawer-window
                  (get-buffer-window \"*LiteLLM*\"))
            (select-window (get-buffer-window \"*elate-gptel-main*\"))
            t)")
  (:wait "idle")
  (:keys ",cw")
  (:wait "idle")
  (:assert (:eval "(and (eq (selected-window) my-elate-gptel-drawer-window)
                        (= (length (window-list)) 2))"))

  (:comment "Toggling once more closes the re-selected drawer.")
  (:keys ",cw")
  (:wait "idle")
  (:assert (:eval "(and (not (get-buffer-window \"*LiteLLM*\"))
                        (eq (current-buffer) (get-buffer \"*elate-gptel-main*\"))
                        (= (length (window-list)) 1))"))))
