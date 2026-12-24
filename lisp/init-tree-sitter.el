;;; init-tree-sitter.el --- tree-sitter grammars, auto-install, ts modes -*- lexical-binding: t; -*-
;; Copyright (C) 2026 meidanzo <meidanzo@foxmail.com>
;; SPDX-License-Identifier: GPL-3.0-or-later
;;; Commentary:
;;   1. Tell Emacs where grammar shared libraries live.
;;   2. Register grammar recipes and auto-install missing ones.
;;   3. Switch c/c++/python/rust buffers to their tree-sitter modes via
;;      treesit-auto once init-elpa has installed that package.
;;
;; The `my-*-langserver-exist' guards live here because the grammar
;; guards use them; the language layers call them too.
;;; Code:

(require 'treesit)
(require 'seq)

(defcustom my-treesit-grammar-directory
  (expand-file-name "tree-sitter" user-emacs-directory)
  "Directory grammar shared libraries are installed into and loaded from.
This is also where `treesit-install-language-grammar' installs by default
and where Emacs always looks, so grammars installed by hand land here too."
  :type 'directory
  :group 'tools)

(add-to-list 'treesit-extra-load-path my-treesit-grammar-directory)

;; Keep searching the old hard-coded location for libraries there.
(let ((legacy (expand-file-name "~/.emacs.d/tree-sitter")))
  (when (and (file-directory-p legacy)
             (not (file-equal-p legacy my-treesit-grammar-directory)))
    (add-to-list 'treesit-extra-load-path legacy)))

;;; Language spec table.
;; Each entry: (LANG URL ABI14-REVISION GUARD &optional SOURCE-DIR)
;;   URL            grammar repository (grammar.js + generated parser.c)
;;   ABI14-REVISION tag compatible with tree-sitter ABI < 15; newer
;;                  runtimes use "master" instead
;;   GUARD          function deciding whether auto-install is allowed
;;                  (only install when a matching language server exists);
;;                  nil allows the install unconditionally
;;   SOURCE-DIR     subdirectory in URL that holds parser.c; nil means
;;                  the default "src" (only typescript/tsx need this)
(defvar my-treesit-language-specs
  '((c      "https://github.com/tree-sitter/tree-sitter-c"      "v0.23.6" my-cpp-langserver-exist)
    (cpp    "https://github.com/tree-sitter/tree-sitter-cpp"    "v0.23.4" my-cpp-langserver-exist)
    ;; tree-sitter-cmake's master branch still vendors an old parser.h, so
    ;; it compiles against both ABI 14 and newer runtimes.
    (cmake  "https://github.com/uyha/tree-sitter-cmake"         "master"  my-cmake-langserver-exist)
    (python "https://github.com/tree-sitter/tree-sitter-python" "v0.23.6" my-python-langserver-exist)
    (rust   "https://github.com/tree-sitter/tree-sitter-rust"   "v0.23.2" my-rust-langserver-exist)
    ;; bash: installed unconditionally so tree-sitter font-lock and
    ;; navigation work without bash-language-server.
    ;; typescript/tsx: this configuration starts no server for them.
    (bash       "https://github.com/tree-sitter/tree-sitter-bash"       "v0.23.3" nil nil)
    (typescript "https://github.com/tree-sitter/tree-sitter-typescript" "v0.23.2" nil "typescript/src")
    (tsx        "https://github.com/tree-sitter/tree-sitter-typescript" "v0.23.2" nil "tsx/src"))
  "Grammar specs for the languages this configuration uses.
See `my-treesit-auto-install-grammars'.")

(defun my-treesit-grammar-revision (abi14 latest)
  "Return the grammar revision compatible with the tree-sitter runtime.
Use LATEST when the runtime supports ABI 15, ABI14 otherwise.
`treesit-library-abi-version' was added after Emacs 29, whose bundled
runtime is ABI 14, so a missing function means ABI 14, not LATEST:
grammar revisions on master require ABI 15 and would fail to load."
  (if (and (fboundp 'treesit-library-abi-version)
           (>= (treesit-library-abi-version) 15))
      latest
    abi14))

(defun my-treesit-register-recipes ()
  "Fill `treesit-language-source-alist' from `my-treesit-language-specs'.
Emacs 30.1 ships this alist empty, so `treesit-install-language-grammar'
cannot work until these recipes are registered."
  (dolist (spec my-treesit-language-specs)
    (let ((recipe (list (nth 1 spec)
                        (my-treesit-grammar-revision (nth 2 spec) "master"))))
      (when (nth 4 spec)
        (setq recipe (append recipe (list (nth 4 spec)))))
      (setf (alist-get (nth 0 spec) treesit-language-source-alist)
            recipe))))

;;; Language server guards.
(defconst my-treesit-guard-search-directories
  (list (expand-file-name "~/.local/bin")
        (expand-file-name "~/.cargo/bin"))
  "Extra directories the guards search for language servers.
The guards run while init.el loads, before init-python.el adds
~/.local/bin to the variable `exec-path' and before
`exec-path-from-shell' imports the login shell PATH, so
`executable-find' alone can miss tools installed there.")

(defun my-treesit--langserver-executable-find (program)
  "Return PROGRAM's executable path, or nil.
Searches the variable `exec-path' first, then
`my-treesit-guard-search-directories'."
  (or (executable-find program)
      (let ((exec-path (append exec-path
                               my-treesit-guard-search-directories)))
        (executable-find program))))

(defun my-cpp-langserver-exist ()
  "Return an installed C/C++ language server executable, or nil.
Looks for the program init-CIDE.el starts (`my-cpp-clangd-program'), so
the grammar guard and the Eglot hook always agree."
  (my-treesit--langserver-executable-find
   (if (boundp 'my-cpp-clangd-program)
       my-cpp-clangd-program
     "clangd")))

(defun my-python-langserver-exist ()
  "Return an installed Python language server executable, or nil.
Also used by `my-python-eglot-ensure' in init-python.el."
  (or (my-treesit--langserver-executable-find "basedpyright-langserver")
      (my-treesit--langserver-executable-find "pyrefly")
      (my-treesit--langserver-executable-find "pyright-langserver")
      (my-treesit--langserver-executable-find "pylsp")))

(defun my-cmake-langserver-exist ()
  "Return an installed CMake language server executable, or nil."
  (or (my-treesit--langserver-executable-find "neocmakelsp")
      (my-treesit--langserver-executable-find "cmake-language-server")))

(defun my-rust-langserver-exist ()
  "Return an installed Rust language server executable, or nil.
Also used by `my-rust-eglot-ensure' in init-rust.el."
  (my-treesit--langserver-executable-find "rust-analyzer"))

(defun my-bash-langserver-exist ()
  "Return an installed Bash language server executable, or nil.
Also used by `my-bash-eglot-ensure' in init-bash.el and by
`my-ide-doctor-report'.  Unlike the other guards it does not gate a
grammar install: the Bash grammar is installed without the server."
  (my-treesit--langserver-executable-find "bash-language-server"))

;;; Grammar installation.
(defcustom my-treesit-auto-install-grammars t
  "Whether to auto-install missing grammars when Emacs starts.
Interactive sessions start the build while init is still loading; a
daemon starts it after init so the language-server guards see the
final variable `exec-path'.  Installation requires Git and a C
compiler.  Each grammar is only installed when its GUARD in
`my-treesit-language-specs' succeeds."
  :type 'boolean
  :group 'tools)

(defcustom my-treesit-install-asynchronously t
  "Whether grammars are built in a background Emacs process.
Installing a grammar clones its repository and compiles C code, which
takes from seconds to a minute each.  In the foreground that freezes
Emacs; in the background Emacs stays usable, and the grammar takes effect
once the process has finished.  Nil installs in the foreground."
  :type 'boolean
  :group 'tools)

(defvar my-treesit--install-process nil
  "The running background grammar installation, or nil.")

(defun my-treesit-grammar-available-p (lang)
  "Return non-nil when LANG's grammar can be loaded."
  (and (fboundp 'treesit-available-p)
       (treesit-available-p)
       (fboundp 'treesit-language-available-p)
       (treesit-language-available-p lang)))

(defun my-treesit--install-language-grammar (language)
  "Install LANGUAGE's grammar into `my-treesit-grammar-directory'.
Emacs 30's `treesit-install-language-grammar' accepts an output
directory; Emacs 29's accepts only LANGUAGE and always installs under
`user-emacs-directory'.  Call the internal installer behind it on
Emacs 29 so a customized `my-treesit-grammar-directory' still works."
  (let ((recipe (cdr (assq language treesit-language-source-alist))))
    (if (>= (cdr (func-arity #'treesit-install-language-grammar)) 2)
        (treesit-install-language-grammar language
                                          my-treesit-grammar-directory)
      (unless recipe
        (error "No tree-sitter recipe for %s" language))
      (apply #'treesit--install-language-grammar-1
             my-treesit-grammar-directory language recipe))))

(defun my-treesit-ensure-grammar (lang &optional force)
  "Install LANG's grammar from `my-treesit-language-specs' when missing.
With FORCE, install it even when a library is already present.  This runs
in the foreground and returns when the build is done; the background path
is `my-treesit-ensure-grammars'."
  (when (or force (not (my-treesit-grammar-available-p lang)))
    (condition-case err
        (progn
          (my-treesit--install-language-grammar lang)
          (unless (my-treesit-grammar-available-p lang)
            (message "%s tree-sitter grammar still unavailable after install."
                     lang)))
      (error (message "%s tree-sitter grammar install failed: %s"
                      lang (error-message-string err))))))

(defun my-treesit--languages-to-install (&optional force)
  "Return the languages whose guard succeeds and whose grammar is missing.
With FORCE, every language whose guard succeeds, installed or not."
  (let (languages)
    (dolist (spec my-treesit-language-specs)
      (let ((language (nth 0 spec))
            (guard (nth 3 spec)))
        (when (and (or (null guard)
                       (and (fboundp guard) (funcall guard)))
                   (or force (not (my-treesit-grammar-available-p language))))
          (push language languages))))
    (nreverse languages)))

(defun my-treesit--install-form (languages)
  "Return the form for a background Emacs to install LANGUAGES.
The process exits 0 when no error escapes the form.  Do not use the exit
status to decide success: `treesit-install-language-grammar' reports most
failures as warnings instead of signalling them (Emacs 29 and later), so
a failed build usually still exits 0.  `my-treesit--install-finished'
checks whether each grammar actually loads afterwards."
  `(progn
     ;; Load treesit before touching its variables, so they are bound
     ;; dynamically.
     (require 'treesit)
     (setq treesit-language-source-alist ',treesit-language-source-alist)
     (let ((out-dir ,my-treesit-grammar-directory)
           (failed nil))
       (dolist (language ',languages)
         (condition-case err
             ;; Emacs 29's public installer takes no output directory.
             (if (>= (cdr (func-arity #'treesit-install-language-grammar)) 2)
                 (treesit-install-language-grammar language out-dir)
               (let ((recipe (cdr (assq language
                                        treesit-language-source-alist))))
                 (unless recipe
                   (error "No tree-sitter recipe for %s" language))
                 (apply #'treesit--install-language-grammar-1
                        out-dir language recipe)))
           (error (push language failed)
                  (message "my-treesit: %s failed: %s"
                           language (error-message-string err)))))
       (kill-emacs (if failed 1 0)))))

(defun my-treesit--refresh-modes ()
  "Let treesit-auto notice grammars installed after it was enabled.
Buffers that are already open switch modes on their next `normal-mode'."
  (when (fboundp 'treesit-auto-add-to-auto-mode-alist)
    (ignore-errors (treesit-auto-add-to-auto-mode-alist))))

(defvar my-treesit-grammars-ready-hook nil
  "Hook run after a grammar installation has made grammars available.
The language layers use it to load built-in tree-sitter mode files that
they deliberately keep unloaded while the matching grammar is missing:
files like `c-ts-mode.el' and `cmake-ts-mode.el' emit a warning when
they load without their grammar.  Loading them only after the grammar
exists keeps a fresh first session warning-free.")

(defun my-treesit--install-finished (process languages)
  "Report the result of the background installation PROCESS of LANGUAGES."
  (when (memq (process-status process) '(exit signal))
    (setq my-treesit--install-process nil)
    (let ((missing (seq-remove #'my-treesit-grammar-available-p languages)))
      (if missing
          (message "tree-sitter grammars still unavailable: %s (see buffer *treesit install*)"
                   (mapconcat #'symbol-name missing ", "))
        (message "tree-sitter grammars installed: %s"
                 (mapconcat #'symbol-name languages ", ")))
      (unless (equal missing languages)
        (my-treesit--refresh-modes)
        (run-hooks 'my-treesit-grammars-ready-hook)))))

(defun my-treesit--install-in-background (languages)
  "Install LANGUAGES in a background Emacs process."
  (let ((buffer (get-buffer-create "*treesit install*")))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)))
    (message "Installing tree-sitter grammars in the background: %s"
             (mapconcat #'symbol-name languages ", "))
    (setq my-treesit--install-process
          (make-process
           :name "treesit-install"
           :buffer buffer
           :command (list (expand-file-name invocation-name invocation-directory)
                          "-Q" "--batch"
                          "--eval" (prin1-to-string
                                    (my-treesit--install-form languages)))
           :noquery t
           :sentinel (lambda (process _event)
                       (my-treesit--install-finished process languages))))))

(defun my-treesit-ensure-grammars (&optional force)
  "Install missing grammars whose language-server guard succeeds.
Interactive counterpart of the startup auto-install.  With prefix argument
FORCE, rebuild every grammar whose guard succeeds, for example after
changing a revision in `my-treesit-language-specs' or upgrading Emacs.
See `my-treesit-install-asynchronously' for where the build runs."
  (interactive "P")
  (cond
   ((not (and (fboundp 'treesit-available-p) (treesit-available-p)))
    (message "This Emacs build has no tree-sitter support."))
   ((and my-treesit--install-process
         (process-live-p my-treesit--install-process))
    (message "A tree-sitter grammar installation is already running."))
   (t
    (let ((languages (my-treesit--languages-to-install force)))
      (cond
       ((null languages)
        (when (called-interactively-p 'interactive)
          (message "No tree-sitter grammar to install.")))
       (my-treesit-install-asynchronously
        (my-treesit--install-in-background languages))
       (t
        (dolist (language languages)
          (my-treesit-ensure-grammar language force))
        (run-hooks 'my-treesit-grammars-ready-hook)))))))

(defun my-treesit-auto-install ()
  "Install missing grammars when `my-treesit-auto-install-grammars' is set."
  (when (and my-treesit-auto-install-grammars
             (not noninteractive))
    (my-treesit-ensure-grammars)))

(my-treesit-register-recipes)

;; Interactive sessions start the build here, before init-elpa.el's
;; synchronous package installation, so it overlaps package install.
;; A daemon waits for `emacs-startup-hook' so the guards see the final
;; `exec-path' set by `exec-path-from-shell'.
(if (daemonp)
    (add-hook 'emacs-startup-hook #'my-treesit-auto-install)
  (my-treesit-auto-install))

;;; Tree-sitter modes via treesit-auto.
;; Called from init.el after init-elpa has installed the package.
;; Keep `treesit-auto-install' nil so opening a file never downloads.
(defun my-treesit-enable-treesit-auto ()
  "Enable `treesit-auto' when its package is installed."
  (when (require 'treesit-auto nil t)
    (setq treesit-auto-install nil)
    (global-treesit-auto-mode 1)))

(provide 'init-tree-sitter)
;;; init-tree-sitter.el ends here
