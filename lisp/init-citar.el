;;; init-citar.el --- Bibliography management with citar -*- lexical-binding: t; -*-
;; Copyright (C) 2026 meidanzo <meidanzo@foxmail.com> and others
;; SPDX-License-Identifier: GPL-3.0-or-later
;;; Commentary:

;; my-citar-open-pdf-zathura is adapted from the external PDF opener in
;; https://gitee.com/mickey991/emacs-config.git.  The former ivy-specific
;; setup and citation formatter were removed during the citar migration.
;; Original source:
;;   https://gitee.com/mickey991/emacs-config.git
;; Copyright (c) 2023 金色飞贼 (小米)
;; Licensed under the MIT License

;;; Code:

;; The citar family is lazily loaded at runtime.  Compile-time symbol
;; visibility is provided by tests/my-byte-compile.el, which requires it
;; before compiling lisp/.  Do not use an in-file `eval-when-compile'
;; require: its body also runs when this file is loaded interpreted from
;; source, defeating lazy loading (see the note in init-ai.el).

(defun my-citar-existing-paths (paths)
  "Return expanded elements of PATHS that currently exist."
  (delq nil
        (mapcar (lambda (path)
                  (let ((expanded (expand-file-name path)))
                    (when (file-exists-p expanded)
                      expanded)))
                paths)))

(defun my-citar-latex-insert-edit (&optional arg)
  "Insert or edit a LaTeX citation, optionally rebuilding the cache with ARG."
  (interactive "P")
  ;; citar 1.4.0 omits `interactive' from its adapter; make this command
  ;; available both to CDLaTeX's funcall and to normal interactive dispatch.
  (require 'citar-latex)
  (citar-latex-insert-edit arg))

(defun my-citar-open-pdf-zathura (file)
  "Open bibliography FILE with zathura."
  (start-process "zathura" "*citar-zathura*"
                 (or (executable-find "zathura") "zathura") file))

;; Preserve the `:safe 'always' properties the citar-latex defcustoms would
;; otherwise only provide once the library is loaded.
(put 'citar-latex-prompt-for-cite-style 'safe-local-variable 'always)
(put 'citar-latex-default-cite-command 'safe-local-variable 'always)

;; citar and citar-latex load lazily, so set their options with
;; `setq-default': it assigns the global default without creating lexical
;; variables, and the later defcustoms keep the already-bound values.
(setq-default citar-bibliography
      (my-citar-existing-paths
       '("~/Documents/math/LaTeX/Zotero-Library/Ref-setting/Main.bib"))
      citar-library-paths
      (my-citar-existing-paths
       '("~/Documents/math/LaTeX/Zotero-Library/"))
      ;; Do not pass a missing notes directory to citar's path normalization.
      citar-notes-paths
      (my-citar-existing-paths '("~/repos/notes/ref/"))
      citar-library-file-extensions '("pdf" "djvu" "jpg")
      ;; Match KEY-suffix.pdf, KEY_suffix.pdf, and KEY suffix.pdf as well as
      ;; KEY.pdf, approximating bibtex-completion's additional-PDF discovery.
      citar-file-additional-files-separator "[-_ ]"
      citar-file-open-functions
      `(("pdf" . my-citar-open-pdf-zathura)
        ("djvu" . my-citar-open-pdf-zathura)
        ("jpg" . my-citar-open-pdf-zathura)
        ("html" . citar-file-open-external)
        (t . find-file))
      citar-latex-prompt-for-extra-arguments nil
      citar-latex-default-cite-command "cite"
      citar-latex-prompt-for-cite-style nil
      citar-default-action #'citar-insert-citation)

(add-hook 'LaTeX-mode-hook #'citar-capf-setup)

(with-eval-after-load 'citar
  ;; Preserve the old file and note glyphs without dropping link/cited icons.
  (setq citar-indicators
        (list citar-indicator-links
              (citar-indicator-create
               :symbol "⌘" :function #'citar-has-files :tag "has:files")
              (citar-indicator-create
               :symbol "✎" :function #'citar-has-notes :tag "has:notes")
              citar-indicator-cited))
  (require 'citar-embark))

(with-eval-after-load 'citar-embark
  (citar-embark-mode 1))

(provide 'init-citar)
;;; init-citar.el ends here
