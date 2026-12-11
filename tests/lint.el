;;; lint.el --- executable checks for ~/.emacs.d CLAUDE.md rules -*- lexical-binding: t -*-

;;; Commentary:
;; Static lint suite, run by `make lint':
;;   emacs --batch -Q -l tests/lint.el -f ert-run-tests-batch-and-exit
;;
;; Each ERT test converts one checkable rule from CLAUDE.md into an
;; executable check.  The corpus constants below define which files
;; each check covers; all paths are relative to the repository root
;; (the parent of this file's tests/ directory).

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'checkdoc)

(defconst lint-root
  (file-name-directory (directory-file-name
                        (file-name-directory (or load-file-name
                                                 (expand-file-name "tests/lint.el")))))
  "Repository root; this file lives in tests/ under it.")

(defconst lint-parse-files
  '("lisp" "tests" "tools" "site-lisp"
    "init.el" "early-init.el" "custom-set-variables.el")
  "Files and directories checked by `lint-files-parse'.
Directories are searched recursively for .el files.")

(defun lint-el-files (roots)
  "Expand ROOTS (directories or files) to the .el files they contain.
ROOTS entries are relative to `lint-root'."
  (let (files)
    (dolist (root roots)
      (let ((path (expand-file-name root lint-root)))
        (cond ((file-directory-p path)
               (setq files (nconc files (directory-files-recursively path "\\.el\\'"))))
              ((file-exists-p path)
               (push path files)))))
    (sort (delete-dups files) #'string<)))

(defun lint-read-all-forms (file)
  "Read all top-level forms in FILE, returning them as a list.
Signal an error if FILE ends inside an unclosed form or string.
`read' signals `end-of-file' both at a clean end and mid-form, so
after catching it we consult the syntax state at the end of the
buffer: a non-zero paren depth or an unterminated string means the
file is broken.  A file ending inside a line comment is fine (the
end of the buffer closes it), so the comment state is ignored."
  (with-temp-buffer
    (insert-file-contents file)
    (emacs-lisp-mode)
    (goto-char (point-min))
    (let (forms)
      (condition-case nil
          (while t (push (read (current-buffer)) forms))
        (end-of-file
         (syntax-propertize (point-max))
         (let ((state (syntax-ppss)))
           (when (or (> (nth 0 state) 0)   ; paren depth
                     (nth 3 state))        ; inside string
             (error "Unclosed form or string at end of %s" file)))))
      (nreverse forms))))

(ert-deftest lint-files-parse ()
  "Every .el file in the parse corpus must be fully readable.
Covers the CLAUDE.md rule about checking parens and syntax."
  (dolist (file (lint-el-files lint-parse-files))
    (lint-read-all-forms file)))

(defconst lint-checkdoc-files
  '("lisp" "init.el" "early-init.el" "custom-set-variables.el")
  "Files and directories covered by `lint-checkdoc-baseline'.")

(defconst lint-checkdoc-baseline-file
  (expand-file-name "tests/checkdoc-baseline.eld" lint-root)
  "Alist of (\"relative-path\" . issue-count) checkdoc baselines.")

(defconst lint-checkdoc-scaffolding-lines 4
  "Fixed line count checkdoc adds per report (blank + form-feed +
header + trailing blank), even for a file with zero issues.
Subtracted by `lint-count-checkdoc' so the metric is real issues.")

(defun lint-count-checkdoc (file)
  "Count real checkdoc issues in FILE (report lines minus scaffolding).
Both `lint-checkdoc-baseline' and `lint-generate-checkdoc-baseline'
use this function, so the baseline and the check always agree."
  (with-temp-buffer
    (emacs-lisp-mode)
    (insert-file-contents file)
    (let ((checkdoc-diagnostic-buffer (make-temp-name " *checkdoc-report-"))
          (checkdoc-spellcheck-documentation-flag nil))
      (checkdoc-current-buffer t)
      (prog1 (if (get-buffer checkdoc-diagnostic-buffer)
                 (max 0 (- (with-current-buffer checkdoc-diagnostic-buffer
                             (count-lines (point-min) (point-max)))
                           lint-checkdoc-scaffolding-lines))
               0)
        (when (get-buffer checkdoc-diagnostic-buffer)
          (kill-buffer checkdoc-diagnostic-buffer))))))

(defun lint-generate-checkdoc-baseline ()
  "Rewrite tests/checkdoc-baseline.eld from the current tree.
Uses `lint-count-checkdoc' itself, preserving the same-source
property between the baseline and the check."
  (with-temp-buffer
    (prin1 (mapcar (lambda (file)
                     (cons (file-relative-name file lint-root)
                           (lint-count-checkdoc file)))
                   (lint-el-files lint-checkdoc-files))
           (current-buffer))
    (write-region (point-min) (point-max) lint-checkdoc-baseline-file))
  (message "checkdoc baseline regenerated: %s" lint-checkdoc-baseline-file))

(ert-deftest lint-checkdoc-baseline ()
  "No new checkdoc debt beyond tests/checkdoc-baseline.eld.
Covers the CLAUDE.md checkdoc rule.  A file missing from the
baseline is treated as allowed-zero, so new files must be clean."
  (let (baseline)
    (with-temp-buffer
      (insert-file-contents lint-checkdoc-baseline-file)
      (setq baseline (read (current-buffer))))
    (dolist (file (lint-el-files lint-checkdoc-files))
      (let* ((rel (file-relative-name file lint-root))
             (allowed (or (cdr (assoc rel baseline)) 0))
             (current (lint-count-checkdoc file)))
        (unless (<= current allowed)
          (ert-fail (format "%s: %d checkdoc issues (baseline allows %d)"
                            rel current allowed)))))))

(defconst lint-deps-files
  '("lisp" "init.el")
  "Files and directories covered by `lint-deps-resolve'.")

(defconst lint-deps-use-package-keywords
  '(:ensure :defer :demand :after :bind :bind* :bind-keymap :bind-keymap*
    :commands :hook :hook* :init :config :load-path :mode :interpreter
    :magic :custom :custom-face :preface :if :when :unless :requires
    :no-require :pin :diminish :delight :functions :defines :straight
    :vc :quelpa :recipe :general :keymaps :local :catch :blackout)
  "use-package keywords whose values are not package names.")

(defun lint-elpa-load-path ()
  "Return load-path entries covering elpa/, site-lisp/ and lisp/.
Elpa packages are looked up in the repo's own elpa/ (the local
layout) and in `package-user-dir's default location
(`locate-user-emacs-file \"elpa\"'), which is where `make install'
actually installs packages when the checkout is not the user's
~/.emacs.d (as on CI: package.el computes `package-user-dir'
before init.el redirects `user-emacs-directory').  Signal a clear
precondition error only when neither exists."
  (let* ((repo-elpa (expand-file-name "elpa" lint-root))
         (home-elpa (locate-user-emacs-file "elpa"))
         (elpa-dirs (delete-dups (cl-remove-if-not #'file-directory-p
                                                  (list repo-elpa home-elpa))))
         (site-lisp (expand-file-name "site-lisp" lint-root))
         paths)
    (unless elpa-dirs
      (error "no elpa/ directory found (checked %s and %s) — run make install first"
             repo-elpa home-elpa))
    (dolist (dir elpa-dirs)
      (dolist (pkg (directory-files dir t "^[^.]"))
        (when (file-directory-p pkg) (push pkg paths))))
    (dolist (dir (directory-files site-lisp t "^[^.]"))
      (when (file-directory-p dir) (push dir paths)))
    (push (expand-file-name "lisp" lint-root) paths)
    (delete-dups paths)))

(defun lint-resolve (name)
  "Non-nil if feature/package NAME resolves on `load-path'."
  (and (locate-library (if (symbolp name) (symbol-name name) name)) t))

(defun lint-scan-deps ()
  "Return (UNRESOLVED BAD-VERSIONS) for the dependency corpus.
UNRESOLVED and BAD-VERSIONS are alists of (relative-file . name).
Also flags site-lisp Package-Requires entries asking for an Emacs
newer than the running one."
  (let ((unresolved nil)
        (bad-versions nil))
    (dolist (file (lint-el-files lint-deps-files))
      (dolist (form (lint-read-all-forms file))
        (when (consp form)
          (pcase (car form)
            (`use-package
             (let ((name (cadr form)))
               (when (and (symbolp name)
                          (not (memq name lint-deps-use-package-keywords))
                          (not (memq name '(t nil emacs)))
                          (not (string-prefix-p ":" (symbol-name name))))
                 (unless (lint-resolve name)
                   (push (cons (file-relative-name file lint-root) name)
                         unresolved)))))
            (`require
             (let* ((feat (cadr form))
                    ;; (require 'foo) reads as (require (quote foo));
                    ;; (require foo) reads as (require foo).
                    (name (cond ((symbolp feat) feat)
                                ((and (consp feat)
                                      (eq (car feat) 'quote)
                                      (symbolp (cadr feat)))
                                 (cadr feat)))))
               (when (and name (not (lint-resolve name)))
                 (push (cons (file-relative-name file lint-root) name)
                       unresolved))))))))
    (dolist (file (directory-files-recursively
                   (expand-file-name "site-lisp" lint-root) "\\.el\\'"))
      (with-temp-buffer
        (insert-file-contents file)
        (goto-char (point-min))
        (when (re-search-forward "^;; Package-Requires: \\(.*\\)$" nil t)
          (dolist (req (read (match-string 1)))
            (when (eq (car req) 'emacs)
              (let ((ver (string-to-number (cadr req))))
                (when (> ver emacs-major-version)
                  (push (cons (file-relative-name file lint-root)
                              (format "emacs %s" (cadr req)))
                        bad-versions))))))))
    (list unresolved bad-versions)))

(ert-deftest lint-deps-resolve ()
  "Every use-package/require in the config must resolve.
Covers the CLAUDE.md package-compatibility rule."
  (dolist (path (lint-elpa-load-path))
    (add-to-list 'load-path path))
  (cl-destructuring-bind (unresolved bad-versions) (lint-scan-deps)
    (when unresolved
      (ert-fail
       (format "Unresolved dependencies:\n%s"
               (mapconcat (lambda (entry)
                            (format "  %s -> %s" (car entry) (cdr entry)))
                          unresolved "\n"))))
    (when bad-versions
      (ert-fail
       (format "Emacs version requirements exceed the running version:\n%s"
               (mapconcat (lambda (entry)
                            (format "  %s -> %s" (car entry) (cdr entry)))
                          bad-versions "\n"))))))

(defconst lint-dup-files
  '("lisp" "tests" "tools" "init.el" "early-init.el" "custom-set-variables.el")
  "Files and directories covered by `lint-no-dup-config'.")

(defconst lint-dup-whitelist-file
  (expand-file-name "tests/dup-whitelist.eld" lint-root)
  "Alist of (((category . key) . reason) ...) entries exempt from dup checks.
category is one of `defun', `setq', `key', `advice'; key is the
conflicted symbol for defun/setq, the bucket string for `key', and
the (target . where) pair for `advice'.")

(defun lint-dup-quoted-symbol (form)
  "Return the symbol in `(quote SYM)' or `(function SYM)', or FORM itself."
  (cond ((symbolp form) form)
        ((and (consp form) (memq (car form) '(quote function))
              (symbolp (cadr form)))
         (cadr form))))

(defun lint-collect-dups ()
  "Scan `lint-dup-files' for duplicate configuration.
Return a list of ((category . key) . occurrences), where each
occurrence is (file . detail).  categories: defun (symbol key),
setq (symbol key, conflict only when values differ), key (bucket
string key, conflict only when commands differ), advice (target
symbol key, conflict when the same target+where repeats)."
  (let ((table (make-hash-table :test #'equal)))
    (cl-labels
        ((put (category key file detail)
           (push (cons file detail)
                 (gethash (cons category key) table))))
      (dolist (file (lint-el-files lint-dup-files))
        (dolist (form (lint-read-all-forms file))
          (when (consp form)
            (pcase (car form)
              (`setq
               (let ((i 1) (n (length form)))
                 (while (< i n)
                   (when (and (symbolp (nth i form)) (< (1+ i) n))
                     (put 'setq (nth i form) file
                          (prin1-to-string (nth (1+ i) form))))
                   (setq i (+ i 2)))))
              ((or `defun `defmacro `defsubst `cl-defun)
               (when (symbolp (cadr form))
                 (put 'defun (cadr form) file
                      (prin1-to-string (cddr form)))))
              ((or `global-set-key `define-key)
               (let* ((key (if (eq (car form) 'global-set-key)
                               (cadr form)
                             (caddr form)))
                      (cmd (lint-dup-quoted-symbol
                            (if (eq (car form) 'global-set-key)
                                (caddr form)
                              (cadddr form))))
                      ;; global-set-key is sugar for
                      ;; (define-key global-map ...): same bucket.
                      (map (if (eq (car form) 'global-set-key)
                               'global-map
                             (cadr form))))
                 (when (and (or (stringp key) (vectorp key) (consp key))
                            (symbolp cmd))
                   (put 'key
                        (format "key:%s:%s"
                                (prin1-to-string map)
                                (prin1-to-string key))
                        file (symbol-name cmd)))))
              (`evil-define-key
               ;; (evil-define-key STATE MAP KEY CMD ...): same key on
               ;; different state/map is normal; bucket by both.
               (let ((i 3) (n (length form))
                     (state (cadr form))
                     (map (caddr form)))
                 (while (< i n)
                   (let ((key (nth i form))
                         (cmd (lint-dup-quoted-symbol (nth (1+ i) form))))
                     (when (and (or (stringp key) (vectorp key))
                                (symbolp cmd))
                       (put 'key
                            (format "evil:%s:%s:%s"
                                    (prin1-to-string state)
                                    (prin1-to-string map)
                                    (prin1-to-string key))
                            file (symbol-name cmd))))
                   (setq i (+ i 2)))))
              (`general-define-key
               (let ((i 1) (n (length form)))
                 (while (< i n)
                   (let ((key (nth i form))
                         (cmd (lint-dup-quoted-symbol (nth (1+ i) form))))
                     (when (and (or (stringp key) (vectorp key))
                                (symbolp cmd))
                       (put 'key
                            (format "general:%s" (prin1-to-string key))
                            file (symbol-name cmd))))
                   (setq i (1+ i)))))
              (`my-comma-leader-def
               (let ((i 1) (n (length form)))
                 (while (< i n)
                   (let ((key (nth i form))
                         (cmd (lint-dup-quoted-symbol (nth (1+ i) form))))
                     (when (and (stringp key) (symbolp cmd))
                       (put 'key (format "leader:%s" key)
                            file (symbol-name cmd))))
                   (setq i (1+ i)))))
              (`advice-add
               ;; Conflict only when the same target+where pair repeats;
               ;; advising one function with different where keywords is
               ;; legitimate.  key = (fn . where).
               (let ((fn (lint-dup-quoted-symbol (cadr form)))
                     (where (lint-dup-quoted-symbol (caddr form))))
                 (when (and (symbolp fn) (symbolp where))
                   (put 'advice (cons fn where) file "advice"))))))))
      (let (dups)
        (maphash
         (lambda (key occurrences)
           (let* ((category (car key))
                  (details (delete-dups (mapcar #'cdr occurrences)))
                  (conflict (if (memq category '(defun advice))
                                (> (length occurrences) 1)
                              (> (length details) 1))))
             (when conflict
               (push (cons key (nreverse occurrences)) dups))))
         table)
        dups))))

(defun lint-dup-format (entry)
  "Format a `lint-collect-dups' entry for error output."
  (let* ((key (car entry))
         (occurrences (cdr entry))
         (files (mapconcat (lambda (o) (car o))
                           (delete-dups occurrences) ", ")))
    (format "  %S %S: %s"
            (car key) (cdr key) files)))

(ert-deftest lint-no-dup-config ()
  "No duplicate setq/defun/keybind/advice beyond the whitelist.
Covers the CLAUDE.md duplicate-config rule."
  (let (whitelist)
    (with-temp-buffer
      (insert-file-contents lint-dup-whitelist-file)
      (setq whitelist (read (current-buffer))))
    (let ((violations
           (cl-remove-if (lambda (entry)
                           (assoc (car entry) whitelist))
                         (lint-collect-dups))))
      (when violations
        (ert-fail
         (format "Duplicate configuration:\n%s"
                 (mapconcat #'lint-dup-format violations "\n")))))))

(defconst lint-test-allowed-locations
  '(("tests" . nil) ("lisp/test-ide-config.el" . t))
  "Where ert-deftest may appear: (prefix . exact-file-p).")

(defconst lint-test-excluded-dirs
  '(".git" "elpa" "eln-cache" "auto-save-list" "transient" "site-lisp"
    ".superpowers" "agent" "agent-recall" ".claude" ".agents" ".opencode" ".pi")
  "Top-level directories excluded from the ert placement scan.
Third-party and state directories are not ours to police.")

(ert-deftest lint-tests-in-tests-dir ()
  "ert-deftest must live in tests/ or lisp/test-ide-config.el.
Covers the CLAUDE.md rule that test scripts go in tests/."
  (let ((violations nil))
    (dolist (file (directory-files-recursively lint-root "\\.el\\'"))
      (let ((rel (file-relative-name file lint-root)))
        (unless (cl-some (lambda (excl)
                           (or (string-prefix-p (concat excl "/") rel)
                               (equal rel excl)))
                         lint-test-excluded-dirs)
          (when (cl-some (lambda (form)
                           (and (consp form) (eq (car form) 'ert-deftest)))
                         (lint-read-all-forms file))
            (unless (cl-some (lambda (loc)
                               (if (cdr loc)
                                   (equal rel (car loc))
                                 (string-prefix-p (car loc) rel)))
                             lint-test-allowed-locations)
              (push rel violations))))))
    (when violations
      (ert-fail
       (format "ert-deftest outside tests/ or lisp/test-ide-config.el:\n%s"
               (mapconcat (lambda (violation)
                            (format "  %s" violation))
                          violations "\n"))))))

(provide 'lint)
;;; lint.el ends here
