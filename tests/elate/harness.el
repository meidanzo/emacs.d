;;; harness.el --- load the real config in an elate sandbox -*- lexical-binding: t; -*-

(let* ((here (file-name-directory (or load-file-name buffer-file-name)))
       (repo (expand-file-name "../.." here))
       (sandbox (expand-file-name "~/elate-config/emacs.d"))
       (elpa-dir (or (getenv "ELPA_DIR")
                     (expand-file-name "elpa" repo))))
  (make-directory sandbox t)
  (setq my-ask-elpa-mirror nil
        my-treesit-auto-install-grammars nil
        my-color-themes nil)
  (copy-directory elpa-dir
                  (expand-file-name "elpa" sandbox) nil t t)
  (setq package-user-dir (expand-file-name "elpa" sandbox))
  (require 'package)
  (defun my-elate-block-install (&rest _args)
    "Refuse package installation in the elate interactive sandbox."
    (error "elate interactive: package installation is blocked"))
  (advice-add 'package-install :override #'my-elate-block-install)
  (advice-add 'package-vc-install :override #'my-elate-block-install)
  (advice-add 'package-refresh-contents :override #'my-elate-block-install)
  (package-initialize)
  (make-directory (expand-file-name "~/.local/share/emacs-rime") t)
  (dolist (f '("init.el" "early-init.el" "custom-set-variables.el"))
    (let ((src (expand-file-name f repo)))
      (when (file-exists-p src)
        (copy-file src (expand-file-name f sandbox) t))))
  (dolist (d '("lisp" "site-lisp"))
    (copy-directory (expand-file-name d repo)
                    (expand-file-name d sandbox) nil t t))
  (dolist (f (directory-files-recursively (expand-file-name "lisp" sandbox)
                                          "\\.elc\\'"))
    (delete-file f))
  ;; Scenarios reach fixtures that are not copied into the sandbox (e.g.
  ;; tests/elate/mock-acp.py) through this real repository path.
  (defvar my-elate-repo repo
    "Repository root the sandboxed config was copied from.")
  (setq user-emacs-directory (file-name-as-directory sandbox))
  (load (expand-file-name "early-init.el" sandbox) nil t)
  (load (expand-file-name "init.el" sandbox) nil t))

(provide 'elate-harness)
