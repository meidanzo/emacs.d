;;; init-bash.el --- Bash IDE: Eglot, shellcheck, shfmt, script commands  -*- lexical-binding: t; -*-
;; Copyright (C) 2026 meidanzo <meidanzo@foxmail.com>
;; SPDX-License-Identifier: GPL-3.0-or-later
;;; Commentary:
;; The Bash layer, in one place:
;;   1. Modes                 bash-ts-mode and sh-mode, configured the same
;;   2. Style                 4-space indentation, no tabs
;;   3. Completion            company-capf driven by bash-language-server
;;   4. LSP                   Eglot + bash-language-server (Emacs' own entry)
;;   5. Diagnostics           Flymake (shellcheck and the server); no Flycheck
;;   6. Formatting            apheleia + shfmt on save
;;   7. Script commands       run, check, lint, test, trace and project command
;;   8. Shared operations     registrations for init-ide.el's keys
;;   9. Keybindings           script-specific "," leader keys under "t"
;;
;; The keys shared with every language layer (build/test/debug/lint/
;; format and the LSP rename/actions/references/reconnect keys) live
;; in init-ide.el; this file registers its implementations with
;; `my-ide-register' and keeps only the script-specific keys here.
;;
;; Script-specific "," + "t" keys (the prefix is shared with the other
;; language layers; the buffer's mode decides which function fires):
;;   ,tr 运行  ,tc 语法检查 (bash -n)  ,tb 任意项目命令
;;
;; bash-ts-mode and sh-mode: bash-ts-mode (built into Emacs 29+) gives
;; tree-sitter font-lock and navigation and is what treesit-auto
;; remaps sh-mode to once the Bash grammar exists (init-tree-sitter.el
;; installs it); sh-mode is what remains without the grammar, and what
;; bash-ts-mode falls back to for a file whose interpreter is another
;; shell.  Both inherit from sh-base-mode, so this layer configures
;; both identically.  Tree-sitter only does font-lock and navigation
;; here: indentation stays with sh-mode's SMIE setup and is set through
;; `sh-basic-offset'.
;;
;; Shell dialects: sh-mode also edits zsh, ksh and other shells' scripts.
;; Commands that hand the script to Bash (`my-bash-check', `my-bash-run',
;; `my-bash-debug') and shfmt formatting require a Bash or POSIX sh
;; dialect and refuse the others; shellcheck is told the buffer's dialect
;; so it works for every shell it supports.
;;
;; Loaded by `require-init' from init.el after init-ide, init-tree-sitter
;; and init-evil; the `t' flag keeps it disabled in light weight mode.
;;
;; Dependencies (all loaded earlier by init.el or built in):
;; - `my-buffer-file-temp-p' from init-utils.el
;; - `my-comma-leader-def' from init-evil.el (requires evil)
;; - `my-ide-register', `my-ide-register-company-backends' and
;;   `my-ide-flycheck-exclude' from init-ide.el
;; - `my-bash-langserver-exist' from init-tree-sitter.el (optional: a
;;   built-in `executable-find' check is used when it is not defined)
;; - company, apheleia (from init-elpa.el); Eglot is built in
;; - sh-script.el (bash-ts-mode and sh-mode) is not loaded at startup:
;;   its keys are bound when the first shell script opens
;;; Code:

(require 'compile)
(require 'subr-x)

;;; Modes

(defconst my-bash-modes '(bash-ts-mode sh-mode)
  "Major modes treated as Bash by this configuration.
The order matches the key Emacs 30 uses for bash-language-server in
`eglot-server-programs', which `my-ide-doctor-report' looks up.")

(defconst my-bash-mode-hooks '(bash-ts-mode-hook sh-mode-hook)
  "Mode hooks matching `my-bash-modes'.")

(defun my-bash--script-buffer-p ()
  "Return non-nil when the current buffer visits a real file.
Temporary buffers are left alone: there is nothing to check, run or
format in them, and no language server should be started for them."
  (and buffer-file-name
       (not (and (fboundp 'my-buffer-file-temp-p)
                 (my-buffer-file-temp-p)))))

;; Defined by sh-script.el; the declaration silences the byte compiler.
(defvar sh-shell)

(defconst my-bash-dialects '(bash sh dash)
  "Shell dialects (`sh-shell' symbols) that Bash can interpret.
A script written for any other shell is not passed to Bash or shfmt.")

(defun my-bash--bash-dialect-p ()
  "Return non-nil when the current buffer's dialect is one Bash can run.
See `my-bash-dialects'."
  (and (boundp 'sh-shell) (memq sh-shell my-bash-dialects)))

(defconst my-bash-shellcheck-dialects
  '((bash . "bash") (sh . "sh") (dash . "dash") (ksh . "ksh")
    (pdksh . "ksh") (mksh . "ksh"))
  "Alist mapping a `sh-shell' symbol to the dialect name shellcheck takes.
Shells shellcheck cannot check have no entry.")

;;; Style

;; sh-basic-offset defaults to 4 already; set it explicitly like the other
;; layers do.  SMIE uses it for indentation in both modes (bash-ts-mode has
;; no tree-sitter indent rules of its own), and sh-script.el makes it
;; buffer-local, so `setq-local' here does not affect other buffers.
(defvar sh-basic-offset)

(defun my-bash-style-setup ()
  "Four-space indentation and no tabs in the current Bash buffer.
Skipped in temporary buffers."
  (unless (and (fboundp 'my-buffer-file-temp-p)
               (my-buffer-file-temp-p))
    (setq-local sh-basic-offset 4
                indent-tabs-mode nil)))

(dolist (hook my-bash-mode-hooks)
  (add-hook hook #'my-bash-style-setup))

;;; Completion

;; Company is the completion UI; `company-capf' presents the language
;; server's completion-at-point results.  `company-dabbrev-code' only kicks
;; in when the server is unavailable, so editing still works without
;; bash-language-server.  The list is also registered with
;; `my-ide-register-company-backends' so init-ide.el restores it after
;; Eglot's managed mode narrows `company-backends' to company-capf
;; (Emacs 30 behavior).
(defconst my-bash-company-backends
  '(company-capf company-dabbrev-code company-files)
  "Company backend list for Bash buffers.")

(defun my-bash-company-setup ()
  "Prefer the server's semantic completion in the current Bash buffer."
  (setq-local company-backends my-bash-company-backends))

(my-ide-register-company-backends my-bash-modes my-bash-company-backends)

(dolist (hook my-bash-mode-hooks)
  (add-hook hook #'my-bash-company-setup))

;;; LSP: Eglot + bash-language-server

;; Both modes add `sh-shellcheck-flymake' to `flymake-diagnostic-functions'
;; themselves, and Eglot reports the server's diagnostics through Flymake
;; too, so keep Flycheck's global mode out of these buffers: with it on,
;; a finding could be reported twice.  The exclusion is additive (see
;; init-ide.el), so it keeps the other layers' exclusions.
(my-ide-flycheck-exclude my-bash-modes)

;; Eglot already knows how to start bash-language-server: Emacs 30.1 ships
;; the entry ((bash-ts-mode sh-mode) . ("bash-language-server" "start")) in
;; `eglot-server-programs', and `my-ide-doctor-report' checks that it is
;; still there.  Nothing is added here.

(defun my-bash-eglot-ensure ()
  "Start Eglot in a Bash buffer, skipping temporary buffers.
Also skipped when bash-language-server is not installed, so that editing
still works with dabbrev-based completion alone."
  (when (and (my-bash--script-buffer-p)
             (if (fboundp 'my-bash-langserver-exist)
                 (my-bash-langserver-exist)
               (executable-find "bash-language-server")))
    (eglot-ensure)))

(dolist (hook my-bash-mode-hooks)
  (add-hook hook #'my-bash-eglot-ensure))

;;; Formatting: apheleia + shfmt

(defun my-bash-enable-apheleia ()
  "Enable Apheleia formatting in the current Bash buffer.
shfmt cannot parse scripts written for other shells, so formatting stays
off in those buffers and saving them does not report a formatter error."
  ;; apheleia's autoload file inlines `apheleia-mode', but the rest of the
  ;; package (formatters, mode-alist) only exists after `require'.
  (when (and (my-bash--bash-dialect-p)
             (fboundp 'apheleia-mode)
             (ignore-errors (require 'apheleia)))
    (apheleia-mode 1)))

(dolist (hook my-bash-mode-hooks)
  (add-hook hook #'my-bash-enable-apheleia))

;; Defined by apheleia.el; the declaration silences the byte compiler.
(defvar apheleia-mode-alist)

(with-eval-after-load 'apheleia
  ;; Apheleia already maps bash-ts-mode to shfmt; spell the mapping out for
  ;; both modes so formatting does not depend on the installed Apheleia
  ;; version, and so the two modes stay in step.
  (dolist (mode my-bash-modes)
    (setf (alist-get mode apheleia-mode-alist) 'shfmt)))

;;; Script commands

;; Script commands run in compilation buffers in Comint mode (like the
;; other language layers): error messages are clickable, and the buffer
;; accepts stdin, so a script that reads input can be driven from Emacs.
(defun my-bash-project-directory ()
  "Return the directory to run script commands in.
That is the root of the current project, or the buffer's directory when
the buffer does not belong to a project."
  (file-name-as-directory
   (expand-file-name
    (or (when-let* ((project (ignore-errors (project-current))))
          (ignore-errors (project-root project)))
        default-directory))))

(defun my-bash--compile (command &optional arguments)
  "Run COMMAND in the project directory, or signal an error.
COMMAND is the command line without the script's arguments; with
ARGUMENTS non-nil, prompt for them and append them."
  (let ((default-directory (my-bash-project-directory)))
    (compile (concat command
                     (when arguments
                       (concat " " (read-string "Script arguments: "))))
             t)))

(defun my-bash--script-file ()
  "Return the visited file of a script Bash can run, or signal a `user-error'."
  (unless buffer-file-name
    (user-error "This buffer is not visiting a shell script"))
  (unless (my-bash--bash-dialect-p)
    (user-error "Bash cannot run this %s script" sh-shell))
  buffer-file-name)

(defun my-bash--bash-command (option)
  "Return \"bash OPTION FILE\" for the current script, quoted for a shell."
  (concat "bash " option " "
          (shell-quote-argument (my-bash--script-file))))

(defun my-bash-run (&optional arguments)
  "Run the current script with Bash in a compilation (comint) buffer.
The compilation buffer accepts stdin, so scripts that read input work.
With prefix argument ARGUMENTS, prompt for extra script arguments."
  (interactive "P")
  (my-bash--compile (my-bash--bash-command "") arguments))

(defun my-bash-check ()
  "Check the current script for syntax errors with `bash -n'.
Nothing is executed.  This is the Bash implementation behind the shared
`,nb' build key bound by init-ide.el."
  (interactive)
  (my-bash--compile (my-bash--bash-command "-n")))

(defun my-bash-debug (&optional arguments)
  "Trace the current script with `bash -x' in a compilation (comint) buffer.
Every command is echoed before it runs, with its expansions, and the
buffer accepts stdin, so the script can still ask for input.
With prefix argument ARGUMENTS, prompt for extra script arguments."
  (interactive "P")
  (my-bash--compile (my-bash--bash-command "-x") arguments))

(defun my-bash-lint ()
  "Run shellcheck on the current script.
The buffer's shell dialect is passed to shellcheck, so a file without a
shebang (a .bashrc, say) is checked as the shell `sh-mode' identified.
This is the Bash implementation behind the shared `,nl' lint key bound
by init-ide.el."
  (interactive)
  (let ((shellcheck (executable-find "shellcheck"))
        (dialect (and (boundp 'sh-shell)
                      (alist-get sh-shell my-bash-shellcheck-dialects))))
    (unless shellcheck
      (user-error "ShellCheck is not installed"))
    (unless buffer-file-name
      (user-error "This buffer is not visiting a shell script"))
    (unless dialect
      (user-error "ShellCheck cannot check %s scripts" sh-shell))
    (my-bash--compile
     (concat (shell-quote-argument shellcheck)
             " -s " dialect " "
             (shell-quote-argument buffer-file-name)))))

(defun my-bash-format ()
  "Format the current Bash buffer with apheleia (shfmt).
This is the Bash implementation behind the shared `,nf' format key
bound by init-ide.el."
  (interactive)
  (unless (my-bash--bash-dialect-p)
    (user-error "Shfmt cannot format this %s script" sh-shell))
  (if (fboundp 'apheleia-format-buffer)
      (call-interactively #'apheleia-format-buffer)
    (user-error "Apheleia is not available; cannot format the buffer")))

(defconst my-bash-test-skipped-directories '("." "node_modules")
  "Directory names `my-bash-test' does not descend into.
Each entry is matched against the start of a directory's name, so \".\"
skips every hidden directory.")

(defun my-bash-test (&optional arguments)
  "Run the project's Bats test suite in a compilation (comint) buffer.
Every file named *.bats under the project root is passed to `bats'.
With prefix argument ARGUMENTS, prompt for extra Bats arguments.
This is the Bash implementation behind the shared `,nt' test key bound
by init-ide.el."
  (interactive "P")
  (let ((bats (executable-find "bats"))
        (root (my-bash-project-directory))
        (skip (lambda (directory)
                (not (seq-some (lambda (name)
                                 (string-prefix-p
                                  name (file-name-nondirectory
                                        (directory-file-name directory))))
                               my-bash-test-skipped-directories)))))
    (unless bats
      (user-error "Bats is not installed"))
    (let ((files (directory-files-recursively root "\\.bats\\'" nil skip)))
      (unless files
        (user-error "No .bats test files found under %s" root))
      (my-bash--compile
       (concat (shell-quote-argument bats) " "
               (mapconcat #'shell-quote-argument files " "))
       arguments))))

(defun my-bash-command (command)
  "Run COMMAND as a project command in the project directory."
  (interactive (list (read-string "Project command: ")))
  (when (string-empty-p command)
    (user-error "Enter a command"))
  (let ((default-directory (my-bash-project-directory)))
    (compile command t)))

;;; Shared operations

;; Register the Bash implementations behind init-ide.el's shared ","
;; "n" keys: ,nb check (bash -n), ,nt test, ,nd debug, ,nl lint, ,nf format.
;; init-ide.el loads before this file, so the registrations run at once;
;; the guard keeps a manual reload of this file working on its own.
(with-eval-after-load 'init-ide
  (my-ide-register 'build my-bash-modes #'my-bash-check)
  (my-ide-register 'test my-bash-modes #'my-bash-test)
  (my-ide-register 'debug my-bash-modes #'my-bash-debug)
  (my-ide-register 'lint my-bash-modes #'my-bash-lint)
  (my-ide-register 'format my-bash-modes #'my-bash-format))

;;; Keybindings

;; The language layers share one prefix, "," "t" (left index): the script
;; keys are bound in the shell mode maps, the cargo keys in the Rust mode
;; maps (init-rust.el), and so on, so the mode decides which function
;; fires.  The shared operations are bound under "," "n" by init-ide.el.
;;
;; The mode scoping keeps this language layer out of unrelated buffers;
;; the global "," keys stay available in shell buffers through keymap
;; fallback.
;;
;; `bash-ts-mode-map' has no parent and does not inherit `sh-mode-map'
;; (verified on Emacs 30.1), so a key must be bound in both maps.  Neither
;; map binds "," or the "t" that follows it, so the prefix is free.
(defconst my-bash-keymaps '(sh-mode-map bash-ts-mode-map)
  "Mode maps where the script-specific ,t keys are active.")

(defmacro my-bash-bind-t-keys ()
  "Bind the script ,t keys in every shell mode map that exists yet.
Does nothing while no mode map exists: an empty `:keymaps' would make
`general-def' bind into the global evil map."
  '(let ((maps (seq-filter #'boundp my-bash-keymaps)))
     (when maps
       ;; Expand at run time: `my-comma-leader-def' is a macro without a
       ;; function cell, so a file compiled without init-evil loaded would
       ;; turn a direct call into a broken function call.
       (eval (macroexpand
              `(my-comma-leader-def
                :keymaps ',maps
                "tr" #'my-bash-run
                "tc" #'my-bash-check
                "tb" #'my-bash-command))))))

;; Wait for init-evil rather than for evil itself (like init-python.el):
;; `my-comma-leader-def' is defined in init-evil.el, and evil finishes
;; loading inside it, before the definer exists.  sh-script.el loads with
;; the first shell script, after both, so its `with-eval-after-load' runs
;; the binding right away; the nested wait covers loading it earlier.
(with-eval-after-load 'sh-script
  (with-eval-after-load 'init-evil
    (my-bash-bind-t-keys)))

(provide 'init-bash)
;;; init-bash.el ends here
