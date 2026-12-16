;;; my-byte-compile.el --- syntax check the code  -*- lexical-binding: t -*-

;; Copyright (C) 2022 Chen Bin
;;
;; Author: Chen Bin <chenbin.sh@gmail.com>

;; This file is NOT part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation; either version 3, or (at your option)
;; any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program; if not, see <https://www.gnu.org/licenses/>.

;;; Commentary:
;;  Syntax check the code.  It's used in Emacs cli.
;;

;;; Code:

(require 'find-lisp)
(require 'scroll-bar)
(require 'eww)
(require 'ibuffer)
(require 'org)
(require 'diff-mode)
(require 'cliphist)
(require 'eacl)
(require 'tramp)
(require 'dired)
(require 'doom-modeline)
(require 'shellcop)
(require 'fastctags)
(require 'typewriter-mode)
(require 'emms)
(require 'emms-playlist-mode)
(require 'gnus)
(require 'gnus-sum)
(require 'gnus-msg)
(require 'gnus-topic)
(require 'magit)
(require 'magit-refs)
(require 'gnus-art)
(require 'git-link)
(require 'ace-window)
(require 'js2-mode)
(require 'yasnippet)
(require 'ediff)
(require 'company)
(require 'evil-nerd-commenter)
(require 'git-timemachine)
(require 'pyim)
(require 'cal-china-x)
(require 'wucuo)
(require 'web-mode)
(require 'bbdb)
(require 'gmail2bbdb)
(require 'org-mime)
(require 'pdf-tools)
(require 'recentf)
(require 'bookmark)
(require 'find-file-in-project)
(require 'flymake)
(require 'elec-pair)
(require 'rjsx-mode)
(require 'simple-httpd)
(require 'vc)
(require 'stardict)
(require 'wgrep)
(require 'mybigword)
(require 'yaml-mode)
(require 'octave)
(require 'undo-fu)
(require 'wc-mode)
(require 'exec-path-from-shell)
(require 'dictionary)
(require 'company-ispell)
(require 'ob-sagemath)

;; Lazily loaded families referenced by lisp/init-*.el (init-ai,
;; init-LaTeX-mode, init-citar, init-preview, init-evil).  They must be
;; required here, before the init files are compiled: an in-file
;; `eval-when-compile' require also runs when the file is loaded
;; interpreted from source (defeating lazy loading), and guarding it with
;; `byte-compile-current-file' makes the compiler flag every call site
;; with "might not be defined at runtime" because the library was loaded
;; during compilation.  Keep in sync with those files' lazy families.
(dolist (lib '(;; agent-shell family (init-ai.el)
               agent-shell agent-shell-project agent-shell-viewport
               agent-shell-completion agent-shell-anthropic agent-shell-openai
               agent-shell-opencode agent-shell-markdown agent-shell-omp
               agent-shell-manager agent-shell-dashboard
               agent-shell-attention agent-shell-links
               agent-shell-permission-transient agent-recall
               shell-maker acp bookmark
               ;; AUCTeX family (init-LaTeX-mode.el)
               tex-mode tex latex font-latex tex-fold preview
               reftex amsreftex cdlatex evil-tex preview-auto
               auctex-cont-latexmk auctex-label-numbers
               ;; citar family (init-citar.el, init-LaTeX-mode.el)
               citar citar-latex citar-embark
               ;; misc lazy packages (init-preview.el, init-evil.el)
               grip-mode markdown-mode))
  (require lib))

(let ((files (find-lisp-find-files-internal
              "."
              (lambda (file dir)
                (and (not (file-directory-p (expand-file-name file dir)))
                     (string-match "\\.el$" file)
                     (not (member file '(".dir-locals.el"
                                         "package-quickstart.el"
                                         "company-statistics-cache.el"
                                         "custom-set-variables.el"
                                         "init-misc.el"
                                         "early-init.el")))))
              (lambda (dir parent)
                (member dir '("lisp"))))))
  (dolist (file files)
    ;; (message "file=%s" file)
    (byte-compile-file file)))

(provide 'my-byte-compile)
;;; my-byte-compile.el ends here
