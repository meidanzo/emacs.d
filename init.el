;; -*- coding: utf-8; lexical-binding: t; -*-
;; Copyright (C) 2026 meidanzo <meidanzo@foxmail.com> and others
;; Derived from purcell/emacs.d (BSD-2-Clause) and redguardtoo/emacs.d (GPL-3.0-or-later); modified by meidanzo, 2026.
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Code:

(let ((minver "30.1"))
  (when (version< emacs-version minver)
    (error "Emacs v%s or higher is required" minver)))

(setq user-init-file (or load-file-name (buffer-file-name)))
(setq user-emacs-directory (file-name-directory user-init-file))

;; Never JIT-compile the personal init files: they rely on macros that
;; only exist at runtime (`my-comma-leader-def' from init-evil.el, evil's
;; text-object macros) and on cross-file functions, so an async-native-
;; compiled copy can load before its dependencies and break every later
;; session (observed: "Invalid function: my-comma-leader-def", then
;; "void-variable inner-name" from a stale init-evil eln).  This must run
;; before the first `require-init'.  The option comes from comp.el
;; (Emacs 29) / comp-run.el (Emacs 30), which load only when a compilation
;; is about to start, so it is void here: create it here; a later
;; `defcustom' never overwrites a bound variable.  The old
;; `native-comp-deferred-compilation-deny-list' is an obsolete, unread
;; name since Emacs 29.1, so it is deliberately not set.
(setq native-comp-jit-compilation-deny-list
      (list (concat (regexp-quote user-emacs-directory) "lisp/")))

(defvar my-debug nil "Enable debug mode.")

(defconst my-wsl-p (and (eq system-type 'gnu/linux)
                        (or (executable-find "powershell.exe")
                            (executable-find "clip.exe")
                            (file-exists-p "/proc/sys/fs/binfmt_misc/WSLInterop"))))
(defconst my-cygwin-p (eq system-type 'cygwin))
(defconst my-macos-p (eq system-type 'darwin))
(defconst my-win64-p (eq system-type 'windows-nt))
(defconst my-linux-p (or (eq system-type 'gnu/linux) (eq system-type 'linux)))
(defconst my-emacs31-p (>= emacs-major-version 31))

;; don't GC during startup to save time
(unless (bound-and-true-p my-computer-has-smaller-memory-p)
  (setq gc-cons-percentage 0.6)
  (setq gc-cons-threshold most-positive-fixnum))

;; {{ emergency security fix
;; https://bugs.debian.org/766397
(with-eval-after-load 'enriched
  (defun enriched-decode-display-prop (start end &optional param)
    (list start end)))
;; }}

(defconst my-emacs-d (file-name-as-directory user-emacs-directory)
  "Directory of emacs.d.")

(defconst my-site-lisp-dir (concat my-emacs-d "site-lisp")
  "Directory of site-lisp.")

(defconst my-lisp-dir (concat my-emacs-d "lisp")
  "Directory of personal configuration.")

;; Light weight mode, fewer packages are used.
(defconst my-lightweight-mode-p (bound-and-true-p startup-now)
  "Test if it's in light weight mode.")

;; @see https://www.reddit.com/r/emacs/comments/4q4ixw/how_to_forbid_emacs_to_touch_configuration_files/
;; See `custom-file' for details.
(setq custom-file (expand-file-name "custom-set-variables.el" my-emacs-d))
(load custom-file t t)

(defun require-init (pkg &optional maybe-disabled)
  "Load PKG unless MAYBE-DISABLED and running in lightweight mode."
  (when (or (not maybe-disabled)
            (not my-lightweight-mode-p))
    (load (expand-file-name (symbol-name pkg) my-lisp-dir) t t)))

(defun my-add-subdirs-to-load-path (lisp-dir)
  "Add sub-directories under LISP-DIR into `load-path'."
  (let* ((default-directory lisp-dir))
    (setq load-path
          (append
           (delq nil
                 (mapcar (lambda (dir)
                           (unless (string-match "^\\." dir)
                             (expand-file-name dir)))
                         (directory-files lisp-dir)))
           load-path))))

;; @see https://www.reddit.com/r/emacs/comments/3kqt6e/2_easy_little_known_steps_to_speed_up_emacs_start/
;; Normally file-name-handler-alist is set to
;; (("\\`/[^/]*\\'" . tramp-completion-file-name-handler)
;; ("\\`/[^/|:][^/|]*:" . tramp-file-name-handler)
;; ("\\`/:" . file-name-non-special))
;; Which means on every .el and .elc file loaded during start up, it has to runs those regexps against the filename.
(let ((file-name-handler-alist nil))

  (require-init 'init-autoload) ; packages in site-lisp/ can be required
  ;; `package-initialize' takes 35% of startup time
  ;; need check https://github.com/hlissner/doom-emacs/wiki/FAQ#how-is-dooms-startup-so-fast for solution
  (require-init 'init-modeline)
  (require-init 'init-utils)
  (require-init 'init-file-type)
  ;; Loaded before init-elpa so the background grammar build overlaps the
  ;; synchronous package installation; the tree-sitter mode package is
  ;; enabled after init-elpa below, once it is installed.
  (require-init 'init-tree-sitter t)
  (require-init 'init-elpa)

  ;; @see https://github.com/hlissner/doom-emacs/wiki/FAQ
  ;; Adding directories under "site-lisp/" to `load-path' could slow down startup
  (my-add-subdirs-to-load-path (file-name-as-directory my-site-lisp-dir))

  ;; Any file use flyspell should be initialized after init-spelling.el
  (require-init 'init-spelling t)
  (require-init 'init-ibuffer t)
  (require-init 'init-bookmark)
  ;; (require-init 'init-ivy)
  (require-init 'init-windows)
  (require-init 'init-javascript t)
  (require-init 'init-org t)
  ;; Enable the tree-sitter mode package (installed by init-elpa) at the
  ;; position this layer used to occupy, before init-python and the
  ;; language layers.
  (when (fboundp 'my-treesit-enable-treesit-auto)
    (my-treesit-enable-treesit-auto))
  (require-init 'init-python t)
  (require-init 'init-lisp t)
  (require-init 'init-yasnippet)
  (require-init 'init-cc-mode t)
  (require-init 'init-linum-mode)
  (require-init 'init-git)
  (require-init 'init-clipboard)
  (require-init 'init-gnus t)
  (require-init 'init-term-mode t)
  ;; (require-init 'init-chinese t) ;; cannot be idle-required
  ;; need statistics of keyfreq asap
  (require-init 'init-keyfreq t)

  ;; projectile costs 7% startup time

  ;; don't play with color-theme in light weight mode
  ;; color themes are already installed in `init-elpa.el'
  ;; (require-init 'init-theme)

  ;; essential tools
  (require-init 'init-essential)

  ;; use evil mode (vi key binding)
  (require-init 'init-evil) ; init-evil dependent on init-clipboard
  (require-init 'init-hydra) ; hotkey is required everywhere
  (require-init 'init-company)
  (require-init 'init-completing-read)
  (require-init 'init-citar)

  ;; tools nice to have
  (require-init 'init-ai t)
  (require-init 'init-dictionary t)
  (require-init 'init-emms t)
  (require-init 'init-browser t)
  (require-init 'init-shackle t)
  (require-init 'init-dired t)
  (require-init 'init-pdf t)
  (require-init 'init-misc t)
  (require-init 'init-LaTeX-mode)
  (require-init 'init-org2latex)
  (require-init 'init-preview) ; 用于 org-mode markdown 文件预览
  (require-init 'init-rime-ui)
  (require-init 'init-rime) ;; init-rime需要使用 site-lisp 中的 im-cursor-chg

  ;; Language-neutral IDE operations (set C): the shared build/test/debug/
  ;; lint/format dispatch and LSP keys.  Must load before init-CIDE,
  ;; init-rust and init-bash, which register their implementations with
  ;; my-ide-register.  Depends on init-evil (my-comma-leader-def), loaded
  ;; above.
  (require-init 'init-ide t)

  ;; C/C++ IDE: depends on init-utils (my-buffer-file-temp-p), init-evil
  ;; (my-comma-leader-def), and init-ide (my-ide-register), all loaded
  ;; above.
  (require-init 'init-CIDE t)

  ;; Rust IDE: depends on init-tree-sitter (my-rust-langserver-exist and
  ;; the rust grammar auto-install), init-utils, init-evil, and init-ide
  ;; (my-ide-register), all loaded above.
  (require-init 'init-rust t)

  ;; Bash IDE: depends on init-tree-sitter (the Bash grammar auto-install
  ;; and my-bash-langserver-exist), init-utils, init-evil and init-ide
  ;; (my-ide-register), all loaded above.
  (require-init 'init-bash t)

  ;; ediff configuration should be last so it can override
  ;; the key bindings in previous configuration
  (when my-lightweight-mode-p
    (require-init 'init-ediff))

  (require-init 'init-no-byte-compile t)

  (unless my-lightweight-mode-p
    ;; my personal setup, other major-mode specific setup need it.
    ;; It's dependent on *.el in `my-site-lisp-dir'
    (my-run-with-idle-timer 1 (lambda () (load (expand-file-name "~/.custom.el") t nil)))))

;; @see https://www.reddit.com/r/emacs/comments/55ork0/is_emacs_251_noticeably_slower_than_245_on_windows/
;; Emacs 25 does gc too frequently
;; (setq garbage-collection-messages t) ; for debug
(defun my-cleanup-gc ()
  "Clean up gc."
  (setq gc-cons-threshold  (* 64 1024 1024)) ; 64M
  (setq gc-cons-percentage 0.1) ; original value
  (garbage-collect))

(run-with-idle-timer 4 nil #'my-cleanup-gc)

(defun my-report-startup-time ()
  "Report Emacs startup time."
  (message "*** Emacs loaded in %.2f seconds with %d garbage collections."
           (float-time (time-subtract after-init-time before-init-time))
           gcs-done))
(add-hook 'after-init-hook #'my-report-startup-time)

;; 解决中英文混排的时候折行错误
(global-visual-line-mode 1)
(setq word-wrap-by-category t)

;; 启动自动开启 xclip-mode
(require 'xclip)
(xclip-mode 1)
(require 'rime)
(put 'erase-buffer 'disabled nil)
(provide 'init)
;;; Local Variables:
;;; no-byte-compile: t
;;; End:
;;; init.el ends here
