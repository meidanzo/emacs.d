;;; citar.eld --- real bibliography workflow regression -*- mode: emacs-lisp; -*-

(:name "citar LaTeX workflow"
 :session (:ui "tty" :size "120x36" :config "init-file"
           :init_file "harness.el")
 :defaults (:timeout 60 :keys_delivery "events")
 :steps
 ((:comment "Wait for the full sandboxed real init, not just its early files.")
  (:wait "until" :pred "(and (boundp 'my-emacs-d) (featurep 'init-utils)
                            (featurep 'init-LaTeX-mode)
                            (featurep 'init-citar))"
         :timeout 90)
  (:assert (:eval "(and (featurep 'init-citar)
                        (null citar-notes-paths)
                        (not (featurep 'citar))
                        (not (featurep 'citar-latex))
                        (not (featurep 'citar-embark))
                        (not (featurep 'tex)))"))

  (:comment "Create a real .tex file, local bibliography, and library PDF.")
  (:eval "(progn
            (defvar my-elate-citar-temp
              (make-temp-file \"elate-citar\" t))
            (defvar my-elate-citar-bib
              (expand-file-name \"Main.bib\" my-elate-citar-temp))
            (defvar my-elate-citar-library
              (expand-file-name \"library\" my-elate-citar-temp))
            (defvar my-elate-citar-pdf
              (expand-file-name \"emacs.pdf\" my-elate-citar-library))
            (make-directory my-elate-citar-library)
            (with-temp-file my-elate-citar-bib
              (insert \"@book{Knuth1997,\\n author={Donald E. Knuth},\\n\"
                      \" title={The Art of Computer Programming},\\n year={1997}}\\n\"
                      \"@article{Alice13,\\n author={Alice Axford},\\n\"
                      \" title={Demonstration},\\n year={2013}}\\n\"))
            (with-temp-file my-elate-citar-pdf (insert \"sandbox PDF\"))
            (with-temp-file (expand-file-name \"paper.tex\" my-elate-citar-temp)
              (insert \"\\\\documentclass{article}\\n\\\\begin{document}\\n\"
                      \"\\\\bibliography{Main}\\n\\\\end{document}\\n\"))
            (setq citar-bibliography (list my-elate-citar-bib)
                  citar-library-paths (list my-elate-citar-library)
                  citar-notes-paths nil)
            t)")
  (:eval "(find-file (expand-file-name \"paper.tex\" my-elate-citar-temp))")
  (:wait "idle")
  (:assert (:eval "(and (derived-mode-p 'LaTeX-mode 'latex-mode)
                        (bound-and-true-p cdlatex-mode)
                        (featurep 'citar)
                        (featurep 'citar-embark)
                        (not (featurep 'citar-latex))
                        (memq #'citar-capf completion-at-point-functions)
                        (eq (citar--get-major-mode-function 'insert-edit)
                            #'citar-latex-insert-edit))"))

  (:comment "Real insertion-state cte TAB dispatches through CDLaTeX and vertico.")
  (:eval "(progn
            (goto-char (point-max))
            (evil-insert-state)
            (insert \"cte\")
            t)")
  (:keys "TAB")
  (:wait "prompt")
  (:keys "Knuth1997 RET RET")
  (:wait "idle")
  (:assert (:eval "(string-match-p
                    (regexp-quote \"\\\\cite{Knuth1997}\")
                    (buffer-string))"))
  (:assert (:eval "(and (featurep 'citar-latex)
                        (null citar-latex-prompt-for-extra-arguments)
                        (equal citar-latex-default-cite-command \"cite\")
                        (null citar-latex-prompt-for-cite-style))"))

  (:comment "The leader binding edits in a second entry that has no PDF.")
  (:eval "(evil-normal-state)")
  (:keys ",ci")
  (:wait "prompt")
  (:keys "Alice13 RET RET")
  (:wait "idle")
  (:assert (:eval "(string-match-p
                    (regexp-quote \"\\\\cite{Knuth1997,Alice13}\")
                    (buffer-string))"))

  (:comment "citar-open discovers the library PDF and sends it to zathura.")
  (:eval "(let (process-args)
            (cl-letf (((symbol-function 'completing-read)
                       (lambda (_prompt collection &rest _)
                         (seq-find (lambda (candidate)
                                     (string-suffix-p \".pdf\" candidate))
                                   (all-completions \"\" collection))))
                      ((symbol-function 'start-process)
                       (lambda (&rest args) (setq process-args args) nil)))
              (citar-open '(\"emacs\")))
            (setq my-elate-citar-processes process-args))")
  (:assert (:eval "(equal my-elate-citar-processes
                          (list \"zathura\" \"*citar-zathura*\"
                                (or (executable-find \"zathura\") \"zathura\")
                                my-elate-citar-pdf))"))

  (:eval "(progn
            (set-buffer-modified-p nil)
            (kill-buffer)
            (delete-directory my-elate-citar-temp t)
            t)")))
