;;; interactive.eld --- interactive smoke test for the real config -*- mode: emacs-lisp; -*-
;; Run with: make test-elate
;; The session block loads tests/elate/harness.el, which copies the real
;; config into the elate sandbox and loads it.  The steps then drive real
;; keys through the command loop.

(:name "emacs.d interactive smoke"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 30 :keys_delivery "events")
 :steps
 ((:comment "Wait for the sandboxed real init to finish.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils))"
         :timeout 60)
  (:assert (:eval "(and (not (daemonp)) (not noninteractive) (not (display-graphic-p)))"))

  (:comment "post-command-hook runs for a real command.")
  (:eval "(progn
            (setq my-elate-post-command-runs 0)
            (add-hook 'post-command-hook
                      (lambda ()
                        (setq my-elate-post-command-runs
                              (1+ my-elate-post-command-runs))))
            t)")
  (:eval "(progn
            (switch-to-buffer (get-buffer-create \"*elate-interactive*\"))
            (erase-buffer)
            (fundamental-mode)
            (when (fboundp 'evil-emacs-state) (evil-emacs-state))
            (goto-char (point-min))
            t)")
  (:keys "C-f")
  (:wait "idle")
  (:assert (:eval "(> my-elate-post-command-runs 0)"))

  (:comment "The minibuffer opens and C-g unwinds it.")
  (:keys "M-x")
  (:wait "prompt")
  (:assert (:eval "(and (minibufferp) (= (minibuffer-depth) 1))"))
  (:keys "C-g")
  (:wait "idle")
  (:assert (:eval "(not (minibufferp))"))

  (:comment "Keys insert text and C-/ undoes it.")
  (:eval "(progn
            (with-current-buffer \"*elate-interactive*\"
              (erase-buffer)
              (goto-char (point-min)))
            t)")
  (:keys "abc")
  (:wait "idle")
  (:assert (:eval "(equal (with-current-buffer \"*elate-interactive*\"
                            (buffer-string))
                          \"abc\")"))
  (:keys "C-/")
  (:wait "idle")
  (:assert (:eval "(equal (with-current-buffer \"*elate-interactive*\"
                            (buffer-string))
                          \"\")"))

  (:comment "A keyboard macro records and replays through the command loop.")
  (:eval "(progn
            (with-current-buffer \"*elate-interactive*\"
              (erase-buffer)
              (goto-char (point-min)))
            (setq last-kbd-macro nil)
            t)")
  (:keys "C-x (")
  (:wait "idle")
  (:keys "abc")
  (:wait "idle")
  (:keys "C-x )")
  (:wait "idle")
  (:assert (:eval "(equal last-kbd-macro [97 98 99])"))
  (:keys "C-x e")
  (:wait "idle")
  (:assert (:eval "(equal (with-current-buffer \"*elate-interactive*\"
                            (buffer-string))
                          \"abcabc\")"))))
