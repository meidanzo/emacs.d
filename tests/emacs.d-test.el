;; emacs.d-test.el --- unit tests for redguardtoo/emacs.d -*- coding: utf-8; lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'rx)

(add-to-list 'load-path
             (expand-file-name "../lisp" (file-name-directory load-file-name)))
(require 'init-spelling)
(require 'init-ai)

(defvar agent-recall-extra-transcript-dirs)
(defvar agent-shell--state)
(defvar agent-shell--transcript-file)
(defvar agent-shell-cwd-function)
(defvar agent-shell-dot-subdir-function)
(defvar agent-shell-org-transcript-directory)
(defvar agent-shell-org-transcript-use-agent-shell-dot-subdir)
(defvar agent-shell-prefer-viewport-interaction)
(defvar agent-shell-session-strategy)
(defvar agent-shell-gc-mode)
(defvar agent-shell-gc-poll-interval)
(defvar agent-shell-gc-store-file)
(defvar agent-shell-permission-transient--current)
(defvar agent-shell-dashboard-buffer-name)
(defvar mcp-hub-servers)
(defvar mcp-server-connections)
;; Options defined by mcp.el; init-ai.el only declares them, so they are
;; unbound here until mcp.el loads.  Tests that bind them need them special.
(defvar mcp-server-start-time)
(defvar mcp-server-wait-initial-time)
(defvar my-agent-shell-transcript-export--process)
(defvar org-roam-directory)
(defvar projectile-mode)

(ert-deftest test-general ()
  (should t))

(ert-deftest test-general-create-definer-docstring-style ()
  "Generated definer docstrings must satisfy byte-compile style rules."
  (let* ((form '(general-create-definer test-definer
                  :prefix ";"
                  :non-normal-prefix "M-;"
                  :states '(normal motion visual)
                  :keymaps 'org-mode-map))
         (expansion (macroexpand-1 form))
         (doc (nth 3 expansion)))
    (should (eq (car-safe expansion) 'defmacro))
    (should (stringp doc))
    (dolist (line (split-string doc "\n"))
      (should (<= (length line) 80)))
    (should-not (string-match-p
                 (rx (| (in " \t") bol) (? (in "\"#")) "'" (in "A-Za-z" "("))
                 doc))
    (should (string-match-p "A wrapper for `general-def'\\." doc))
    (should (member "It has the following defaults:"
                    (split-string doc "\n")))
    (should (string-match-p "normal motion visual"
                            (replace-regexp-in-string
                             "[ \t\n]+" " " (substitute-command-keys doc))))
    (should-not (string-match-p "\\\\=" (substitute-command-keys doc)))))

(ert-deftest my-print-json-path-supports-optional-array-index ()
  "`my-print-json-path' accepts and forwards the optional array index."
  (should (equal (interactive-form 'my-print-json-path) '(interactive "P")))
  (let ((major-mode 'js2-mode)
        captured)
    (cl-letf (((symbol-function 'js2-print-json-path)
               (lambda (&optional hardcoded-array-index)
                 (setq captured hardcoded-array-index)
                 'printed)))
      (should (eq (my-print-json-path 7) 'printed))
      (should (equal captured 7))
      (setq captured 'unset)
      (should (eq (my-print-json-path '(4)) 'printed))
      (should (equal captured 4))
      (setq captured 'unset)
      (should (eq (my-print-json-path) 'printed))
      (should (null captured)))))

(ert-deftest my-print-json-path-forwards-index-in-fallback-branch ()
  "The fallback branch forwards the optional array index.
The js2 parser is stubbed out, so this covers argument forwarding
only, not the actual reparse."
  (let (captured)
    (with-temp-buffer
      (setq-local major-mode 'js-mode)
      (setq buffer-file-name "data.json")
      (cl-letf (((symbol-function 'my-buffer-str) (lambda () "{}"))
                ((symbol-function 'my-ensure) (lambda (_feature) t))
                ((symbol-function 'js2-init-scanner) (lambda () nil))
                ((symbol-function 'js2-do-parse) (lambda () nil))
                ((symbol-function 'js2-print-json-path)
                 (lambda (&optional hardcoded-array-index)
                   (setq captured hardcoded-array-index)
                   'printed)))
        (should (eq (my-print-json-path 7) 'printed))
        (should (equal captured 7))))))

(ert-deftest my-print-json-path-tolerates-buffer-without-file ()
  "A buffer with nil `buffer-file-name' must not signal in the fallback."
  (let (seen)
    (with-temp-buffer
      (cl-letf (((symbol-function 'my-buffer-str) (lambda () "{}"))
                ((symbol-function 'my-ensure) (lambda (_feature) t))
                ((symbol-function 'js2-init-scanner) (lambda () nil))
                ((symbol-function 'js2-do-parse) (lambda () nil))
                ((symbol-function 'js2-print-json-path)
                 (lambda (&optional _hardcoded-array-index)
                   (setq seen (buffer-string))
                   'printed)))
        (should (eq (my-print-json-path) 'printed))
        (should (equal seen "{}"))))))

(ert-deftest my-print-json-path-json-wrapper-is-case-insensitive ()
  "Uppercase .JSON files get the same `var a=' wrapper as .json."
  (let (seen)
    (with-temp-buffer
      (setq-local major-mode 'js-mode)
      (setq buffer-file-name "DATA.JSON")
      (cl-letf (((symbol-function 'my-buffer-str) (lambda () "{}"))
                ((symbol-function 'my-ensure) (lambda (_feature) t))
                ((symbol-function 'js2-init-scanner) (lambda () nil))
                ((symbol-function 'js2-do-parse) (lambda () nil))
                ((symbol-function 'js2-print-json-path)
                 (lambda (&optional _hardcoded-array-index)
                   (setq seen (buffer-string))
                   'printed)))
        (should (eq (my-print-json-path) 'printed))
        (should (equal seen "var a={};"))))))

(ert-deftest init-company-uses-current-options ()
  "init-company sets the post-0.10 company option names."
  (require 'init-company)
  (require 'company)
  (should (null company-insertion-on-trigger))
  (should (equal company-insertion-triggers "\\).,;"))
  (should (eq company-show-quick-access t)))

(ert-deftest init-git-gutter-key-uses-current-command ()
  "C-x C-g is bound to `git-gutter-mode' rather than its obsolete alias."
  (should (eq (lookup-key (current-global-map) (kbd "C-x C-g"))
              'git-gutter-mode)))

(ert-deftest my-optimize-evil-uses-current-command-window ()
  "`my-optimize-evil' binds C-s to `evil-command-window-ex'."
  (require 'evil)
  (my-optimize-evil)
  (should (fboundp 'evil-command-window-ex))
  (should (eq (lookup-key evil-ex-completion-map (kbd "C-s"))
              'evil-command-window-ex)))

(ert-deftest my-spell-check-buffer-reports-missing-backend ()
  (cl-letf (((symbol-value 'ispell-program-name) nil)
            ((symbol-function 'executable-find) (lambda (_program) nil)))
    (let ((error-data (should-error (my-spell-check-buffer) :type 'user-error)))
      (should (string-match-p "Install aspell or hunspell"
                              (error-message-string error-data))))))

(ert-deftest my-spell-check-buffer-runs-wucuo-in-normal-mode ()
  (let (checked-mode)
    (cl-letf (((symbol-value 'ispell-program-name) "aspell")
              ((symbol-function 'executable-find) (lambda (_program) "/fake/aspell"))
              ((symbol-function 'my-ensure) (lambda (_feature) t))
              ((symbol-function 'wucuo-spell-check-internal)
               (lambda () (setq checked-mode wucuo-flyspell-start-mode))))
      (my-spell-check-buffer)
      (should (equal checked-mode "normal")))))

(ert-deftest my-flyspell-word-with-local-quit-runs-with-quit-enabled ()
  "advice 执行期间 `inhibit-quit' 必须为 nil.
C 层警告的触发条件就是 Vinhibit_quit 非空 (process.c), 让 advice
进入时临时置空即可消除警告并使 C-g 可中断 ispell 等待."
  (let ((inside-inhibit-quit 'unset))
    (my-flyspell-word-with-local-quit
     (lambda (&rest _args) (setq inside-inhibit-quit inhibit-quit)))
    (should (null inside-inhibit-quit))))

(ert-deftest my-flyspell-word-with-local-quit-passes-through ()
  "advice 必须透传参数并返回原始函数的返回值."
  (should (equal 3 (my-flyspell-word-with-local-quit
                    (lambda (&rest args) (apply #'+ args))
                    1 2))))

(ert-deftest my-flyspell-word-advice-registered ()
  "advice 必须以 :around 形式挂在 `flyspell-word' 上."
  (require 'flyspell)
  (let (found)
    (advice-mapc (lambda (ad _props)
                   (when (eq ad #'my-flyspell-word-with-local-quit)
                     (setq found t)))
                 'flyspell-word)
    (should found)))

(ert-deftest my-combobulate-buffer-p-nil-outside-treesit ()
  (with-temp-buffer
    (fundamental-mode)
    (should-not (my-combobulate-buffer-p))))

(ert-deftest my-combobulate-or-window-falls-back-to-evil ()
  (let (called)
    (cl-letf (((symbol-function 'my-combobulate-buffer-p) (lambda () nil))
              ((symbol-function 'evil-window-top)
               (lambda (&optional _arg) (setq called 'evil-window-top))))
      (my-combobulate-navigate-previous-or-window-top 1))
    (should (eq called 'evil-window-top))))

(ert-deftest my-combobulate-or-window-uses-combobulate ()
  (let (called)
    (cl-letf (((symbol-function 'my-combobulate-buffer-p) (lambda () t))
              ((symbol-function 'combobulate-navigate-next)
               (lambda (&optional _arg) (setq called 'combobulate))))
      (my-combobulate-navigate-next-or-window-bottom 1))
    (should (eq called 'combobulate))))

(ert-deftest my-treesit-tsx-option-default-keeps-existing-modes ()
  (let ((auto-mode-alist '(("\\.tsx\\'" . web-mode)))
        (my-treesit-prefer-tsx-mode nil))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) t)))
      (my-treesit-remap-tsx-mode))
    (should-not (assoc "\\.[jt]sx\\'" auto-mode-alist))
    (should (eq (cdr (assoc "\\.tsx\\'" auto-mode-alist)) 'web-mode))))

(ert-deftest my-treesit-tsx-option-adds-tsx-mode ()
  (skip-unless (fboundp 'tsx-ts-mode))
  (let ((auto-mode-alist '(("\\.tsx\\'" . web-mode)))
        (my-treesit-prefer-tsx-mode t))
    (cl-letf (((symbol-function 'treesit-ready-p) (lambda (&rest _) t)))
      (my-treesit-remap-tsx-mode))
    (should (eq (cdr (assoc "\\.[jt]sx\\'" auto-mode-alist))
                'tsx-ts-mode))))

(ert-deftest my-agent-recall-index-lives-under-cache ()
  "The transcript index must not be written inside `~/.emacs.d'."
  (should (equal agent-recall-index-file
                 (expand-file-name "~/.cache/emacs/agent-recall/index.el")))
  (should-not (string-prefix-p (expand-file-name "~/.emacs.d/")
                               (expand-file-name agent-recall-index-file))))

(ert-deftest my-agent-recall-cache-dirs-map-transcript-projects ()
  "Discover cache projects that contain a transcripts subdirectory."
  (let ((root (make-temp-file "agent-shell-cache-" t)))
    (unwind-protect
        (progn
          (make-directory (expand-file-name "aeon/transcripts" root) t)
          (make-directory (expand-file-name "other" root) t)
          (let ((dirs (my-agent-recall--cache-transcript-dirs root)))
            (should (= 1 (length dirs)))
            (should (equal (directory-file-name (plist-get (car dirs) :dir))
                           (expand-file-name "aeon/transcripts" root)))
            (should (equal (plist-get (car dirs) :project) "aeon"))))
      (delete-directory root t))))

(ert-deftest my-agent-recall-cache-dirs-nil-without-root ()
  "Return nil when the agent-shell cache directory does not exist."
  (let ((not-a-dir (make-temp-file "agent-shell-cache-missing-")))
    (unwind-protect
        (should-not (my-agent-recall--cache-transcript-dirs not-a-dir))
      (delete-file not-a-dir))))

(ert-deftest my-agent-recall-refresh-appends-and-dedups ()
  "Keep configured extra dirs while adding resolved dirs without duplicates."
  (let ((agent-recall-extra-transcript-dirs
         '((:dir "/cache/aeon/transcripts" :project "aeon")
           (:dir "/custom/notes" :project "notes")))
        (my-agent-recall--managed-transcript-dirs nil))
    (cl-letf (((symbol-function 'my-agent-shell-transcript-dirs)
               (lambda ()
                 '("/cache/aeon/transcripts" "/cache/new/transcripts"))))
      (my-agent-recall-refresh-transcript-dirs)
      (should (equal agent-recall-extra-transcript-dirs
                     '((:dir "/cache/aeon/transcripts" :project "aeon")
                       (:dir "/cache/new/transcripts" :project "new")
                       (:dir "/custom/notes" :project "notes")))))))

(ert-deftest my-agent-recall-refresh-replaces-stale-managed-dirs ()
  "Drop auto-added dirs that disappeared while keeping user extra dirs."
  (let ((agent-recall-extra-transcript-dirs
         '((:dir "/user/notes" :project "notes")))
        (my-agent-recall--managed-transcript-dirs nil)
        (dirs '("/cache/old/transcripts")))
    (cl-letf (((symbol-function 'my-agent-shell-transcript-dirs)
               (lambda () dirs)))
      (my-agent-recall-refresh-transcript-dirs)
      (should (equal agent-recall-extra-transcript-dirs
                     '((:dir "/cache/old/transcripts" :project "old")
                       (:dir "/user/notes" :project "notes"))))
      (setq dirs '("/cache/new/transcripts"))
      (my-agent-recall-refresh-transcript-dirs)
      (should (equal agent-recall-extra-transcript-dirs
                     '((:dir "/cache/new/transcripts" :project "new")
                       (:dir "/user/notes" :project "notes")))))))

(ert-deftest my-agent-shell-transcript-dirs-follow-custom-resolver ()
  "Resolve transcripts through the customized dot-subdir function.
Legacy `.agent-shell/transcripts' and the org-transcript fallback
directory stay visible as well."
  (require 'agent-shell)
  (let* ((base (make-temp-file "agent-shell-dirs-" t))
         (project (expand-file-name "proj" base))
         (resolved (expand-file-name "custom-transcripts" project))
         (legacy (expand-file-name ".agent-shell/transcripts" project))
         (fallback (expand-file-name "fallback" base)))
    (unwind-protect
        (progn
          (make-directory resolved t)
          (make-directory legacy t)
          (make-directory fallback t)
          (let ((default-directory project)
                (my-agent-shell-data-directory (expand-file-name "data" base))
                (agent-shell-dot-subdir-function
                 (lambda (subdir)
                   (expand-file-name (format "custom-%s" subdir) project))))
            (cl-letf (((symbol-function 'my-agent-shell--project-roots)
                       (lambda () (list project)))
                      ((symbol-function 'my-agent-shell--org-transcript-fallback-directory)
                       (lambda () fallback))
                      ((symbol-function 'agent-shell-dashboard--transcript-dirs)
                       (lambda () nil)))
              (let ((dirs (my-agent-shell-transcript-dirs)))
                (should (member resolved dirs))
                (should (member legacy dirs))
                (should (member fallback dirs))))))
      (delete-directory base t))))

(ert-deftest my-agent-shell-transcript-dirs-scan-cache ()
  "Scan the cache regardless of the resolver's identity."
  (require 'agent-shell)
  (let* ((base (make-temp-file "agent-shell-cache-dirs-" t))
         (project (expand-file-name "proj" base))
         (data (expand-file-name "data" base))
         (project-cache (expand-file-name "proj/transcripts" data))
         (other-cache (expand-file-name "other/transcripts" data)))
    (unwind-protect
        (progn
          (make-directory project t)
          (make-directory project-cache t)
          (make-directory other-cache t)
          (let ((default-directory project)
                (my-agent-shell-data-directory data)
                (agent-shell-dot-subdir-function
                 (lambda (subdir) (expand-file-name subdir project))))
            (cl-letf (((symbol-function 'my-agent-shell--project-roots)
                       (lambda () (list project)))
                      ((symbol-function 'my-agent-shell--org-transcript-fallback-directory)
                       (lambda () nil))
                      ((symbol-function 'agent-shell-dashboard--transcript-dirs)
                       (lambda () nil)))
              (let ((dirs (my-agent-shell-transcript-dirs)))
                (should (member project-cache dirs))
                (should (member other-cache dirs))))))
      (delete-directory base t))))

(ert-deftest my-agent-shell-transcript-dirs-default-keeps-fallback ()
  "An unset resolver falls back to core's in-repo resolver."
  (require 'agent-shell)
  (let* ((base (make-temp-file "agent-shell-default-dirs-" t))
         (project (expand-file-name "proj" base))
         (legacy (expand-file-name ".agent-shell/transcripts" project))
         (default-resolved (expand-file-name "resolved-by-default" project))
         (fallback (expand-file-name "org-fallback" base)))
    (unwind-protect
        (progn
          (make-directory legacy t)
          (make-directory default-resolved t)
          (make-directory fallback t)
          (let ((default-directory project)
                (my-agent-shell-data-directory (expand-file-name "data" base))
                (agent-shell-dot-subdir-function nil))
            (cl-letf (((symbol-function 'my-agent-shell--project-roots)
                       (lambda () (list project)))
                      ((symbol-function 'agent-shell--dot-subdir-in-repo)
                       (lambda (_subdir) default-resolved))
                      ((symbol-function 'my-agent-shell--org-transcript-fallback-directory)
                       (lambda () fallback))
                      ((symbol-function 'agent-shell-dashboard--transcript-dirs)
                       (lambda () nil)))
              (let ((dirs (my-agent-shell-transcript-dirs)))
                (should (member default-resolved dirs))
                (should (member legacy dirs))
                (should (member fallback dirs))))))
      (delete-directory base t))))

(ert-deftest my-agent-shell-transcript-dirs-normalize-duplicates ()
  "Deduplicate transcript dirs regardless of trailing slash."
  (require 'agent-shell)
  (let* ((base (make-temp-file "agent-shell-normalize-" t))
         (project (expand-file-name "proj" base))
         (legacy (expand-file-name ".agent-shell/transcripts" project)))
    (unwind-protect
        (progn
          (make-directory legacy t)
          (let ((default-directory project)
                (my-agent-shell-data-directory (expand-file-name "data" base))
                (agent-shell-dot-subdir-function
                 (lambda (_subdir) (file-name-as-directory legacy))))
            (cl-letf (((symbol-function 'my-agent-shell--project-roots)
                       (lambda () (list project)))
                      ((symbol-function 'my-agent-shell--org-transcript-fallback-directory)
                       (lambda () nil))
                      ((symbol-function 'agent-shell-dashboard--transcript-dirs)
                       (lambda () (list (file-name-as-directory legacy)))))
              (should (equal (my-agent-shell-transcript-dirs)
                             (list legacy))))))
      (delete-directory base t))))

(ert-deftest my-agent-shell-org-transcript-fallback-respects-dot-subdir ()
  "Use the fallback directory only when the package would not follow dot-subdir.
The package follows the dot-subdir function only when following is
enabled AND the resolver is customized; the core default resolver keeps
writing to the fallback directory."
  (let ((agent-shell-org-transcript-directory "/tmp/org-transcript")
        (org-roam-directory "/tmp/roam")
        (agent-shell-org-transcript-use-agent-shell-dot-subdir t)
        (agent-shell-dot-subdir-function #'ignore))
    (should-not (my-agent-shell--org-transcript-fallback-directory)))
  (let ((agent-shell-org-transcript-directory "/tmp/org-transcript")
        (org-roam-directory "/tmp/roam")
        (agent-shell-org-transcript-use-agent-shell-dot-subdir t)
        (agent-shell-dot-subdir-function #'agent-shell--dot-subdir-in-repo))
    (should (equal (my-agent-shell--org-transcript-fallback-directory)
                   "/tmp/org-transcript")))
  (let ((agent-shell-org-transcript-directory "/tmp/org-transcript")
        (org-roam-directory "/tmp/roam")
        (agent-shell-org-transcript-use-agent-shell-dot-subdir nil))
    (should (equal (my-agent-shell--org-transcript-fallback-directory)
                   "/tmp/org-transcript")))
  (let ((agent-shell-org-transcript-directory nil)
        (org-roam-directory "/tmp/roam")
        (agent-shell-org-transcript-use-agent-shell-dot-subdir nil))
    (should (equal (my-agent-shell--org-transcript-fallback-directory)
                   "/tmp/roam"))))

(ert-deftest my-agent-shell-dot-subdir-for-root-ignores-cwd-function ()
  "Resolve each ROOT against itself, not against `agent-shell-cwd-function'.
`agent-shell-cwd' prefers `agent-shell-cwd-function' over
`default-directory'; without masking, every root would resolve to the
function's current return value."
  (require 'agent-shell)
  (let ((projectile-mode nil)
        (agent-shell-dot-subdir-function
         (lambda (subdir)
           (expand-file-name
            subdir
            (expand-file-name
             (file-name-nondirectory
              (directory-file-name (agent-shell-cwd)))
             "/cache"))))
        (agent-shell-cwd-function (lambda () "/gamma")))
    (should (equal (my-agent-shell--dot-subdir-for-root "/alpha" "transcripts")
                   "/cache/alpha/transcripts"))
    (should (equal (my-agent-shell--dot-subdir-for-root "/beta" "transcripts")
                   "/cache/beta/transcripts"))))

(ert-deftest my-agent-shell-dashboard-transcript-dirs-delegates ()
  "The dashboard scanner follows the shared transcript-dir discovery."
  (cl-letf (((symbol-function 'my-agent-shell-transcript-dirs)
             (lambda () '("/tmp/a/transcripts"))))
    (should (equal (my/agent-shell-dashboard--transcript-dirs)
                   '("/tmp/a/transcripts")))))

(ert-deftest my-agent-shell-dashboard-resume-session-uses-prompt-strategy ()
  "Dashboard `R' starts a shell with the prompt session strategy."
  (let (captured)
    (cl-letf (((symbol-function 'agent-shell-new-shell)
               (lambda (&optional arg)
                 (setq captured (list arg agent-shell-session-strategy)))))
      (let ((agent-shell-session-strategy 'new))
        (my-agent-shell-dashboard-resume-session))
      (should (equal captured '(nil prompt))))))

(ert-deftest my-agent-shell-dashboard-dashboard-settings ()
  "Dashboard `R' and recent-session count use the custom settings."
  (require 'agent-shell)
  (require 'agent-shell-dashboard)
  (should (eq agent-shell-dashboard-resume-session-function
              #'my-agent-shell-dashboard-resume-session))
  (should (= agent-shell-dashboard-recent-sessions-count 20)))

(ert-deftest my-agent-shell-dashboard-viewport-tracking ()
  "A visible viewport counts as seen for dashboard activity tracking."
  (require 'agent-shell-dashboard)
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        (agent-shell-dashboard--unseen (make-hash-table :test 'eq)))
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (puthash shell t agent-shell-dashboard--unseen)
          (cl-letf (((symbol-function 'agent-shell-viewport--buffer)
                     (lambda (&rest _args) viewport))
                    ((symbol-function 'get-buffer-window)
                     (lambda (buffer &optional _allframes)
                       (and (eq buffer viewport) 'viewport-window))))
            (let ((agent-shell-prefer-viewport-interaction t))
              (with-current-buffer shell
                (my/agent-shell-dashboard-record-activity #'ignore))
              (should-not (gethash shell agent-shell-dashboard--unseen))))
          (puthash shell t agent-shell-dashboard--unseen)
          ;; `window-selection-change-functions' passes a frame, not a window.
          (let ((frame (selected-frame))
                (window (frame-selected-window (selected-frame))))
            (cl-letf (((symbol-function 'window-live-p)
                       (lambda (w) (eq w window)))
                      ((symbol-function 'window-buffer)
                       (lambda (w) (and (eq w window) viewport)))
                      ((symbol-function 'agent-shell-viewport--shell-buffer)
                       (lambda (_buffer) shell)))
              (let ((agent-shell-prefer-viewport-interaction t))
                (my/agent-shell-dashboard-track-seen #'ignore frame)
                (should-not (gethash shell agent-shell-dashboard--unseen)))))
          ;; Same-window arrivals at the viewport (switch-to-buffer,
          ;; `my/agent-shell-goto-viewport') do not run
          ;; `window-selection-change-functions'; the buffer-change hook
          ;; passes a frame and must clear the flag as well.
          (puthash shell t agent-shell-dashboard--unseen)
          (let ((frame (selected-frame))
                (window (frame-selected-window (selected-frame))))
            (cl-letf (((symbol-function 'window-live-p)
                       (lambda (w) (eq w window)))
                      ((symbol-function 'window-buffer)
                       (lambda (w) (and (eq w window) viewport)))
                      ((symbol-function 'agent-shell-viewport--shell-buffer)
                       (lambda (_buffer) shell)))
              (let ((agent-shell-prefer-viewport-interaction t))
                (my/agent-shell-dashboard--mark-viewport-shell-seen frame)
                (should-not (gethash shell agent-shell-dashboard--unseen)))))
          (should (advice-member-p 'my/agent-shell-dashboard-record-activity
                                   'agent-shell-dashboard--record-activity))
          (should (advice-member-p 'my/agent-shell-dashboard-track-seen
                                   'agent-shell-dashboard--track-seen))
          (should (memq #'my/agent-shell-dashboard--mark-viewport-shell-seen
                        window-buffer-change-functions)))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-recall-consult-globs-quote-patterns ()
  "Render file patterns as double-quoted ripgrep --glob arguments."
  (cl-letf (((symbol-function 'agent-recall--file-patterns)
             (lambda () '("*.md" "*.org"))))
    (should (equal (my-agent-recall--consult-globs)
                   "--glob \"*.md\" --glob \"*.org\""))))

(ert-deftest my-agent-shell-clipboard-image-handler-configured ()
  "Loading agent-shell filters its handlers for the display server."
  (require 'agent-shell)
  (should (equal (mapcar (lambda (handler) (map-elt handler :command))
                         agent-shell-clipboard-image-handlers)
                 (list (if (getenv "WAYLAND_DISPLAY") "wl-paste" "xclip"))))
  (should (functionp (map-elt (car agent-shell-clipboard-image-handlers) :save))))

(ert-deftest my-agent-shell-clipboard-image-handler-matches-display-server ()
  "Keep only wl-paste on Wayland and only xclip otherwise."
  (let ((handlers '(((:command . "wl-paste") (:save . wayland-save))
                    ((:command . "pngpaste") (:save . mac-save))
                    ((:command . "xclip") (:save . x11-save)))))
    (dolist (case '(("wayland-0" "wl-paste" wayland-save)
                    (nil "xclip" x11-save)))
      (let ((agent-shell-clipboard-image-handlers (copy-tree handlers))
            (process-environment (copy-sequence process-environment)))
        (setenv "WAYLAND_DISPLAY" (car case))
        (my/agent-shell-select-clipboard-image-handler)
        (should (= 1 (length agent-shell-clipboard-image-handlers)))
        (let ((handler (car agent-shell-clipboard-image-handlers)))
          (should (equal (map-elt handler :command) (nth 1 case)))
          (should (eq (map-elt handler :save) (nth 2 case))))))))

(ert-deftest my-agent-shell-shorten-description-collapses-lines ()
  "Collapse newlines and trim surrounding whitespace."
  (let ((my-agent-shell-command-desc-width 60))
    (should (equal (my-agent-shell-shorten-description "  first\nsecond\r\n ")
                   "first second"))))

(ert-deftest my-agent-shell-shorten-description-truncates ()
  "Truncate an overlong description to the configured width with an ellipsis."
  (let ((my-agent-shell-command-desc-width 10))
    (let ((result (my-agent-shell-shorten-description "abcdefghijklmnop")))
      (should (= 10 (string-width result)))
      (should (string-suffix-p "…" result)))))

(ert-deftest my-agent-shell-truncate-annotation-shortens ()
  "Wrap an existing annotation function with a shortened, padded description."
  (let* ((my-agent-shell-command-desc-width 12)
         (result (my-agent-shell-truncate-command-annotation
                  (lambda (&rest _)
                    (list "cmd" 0 1 :annotation-function
                          (lambda (_name) "a long description")))))
         (annotation (plist-get (nthcdr 3 result) :annotation-function)))
    (should annotation)
    (should (equal (funcall annotation "cmd")
                   (concat "  " (my-agent-shell-shorten-description
                                  "a long description"))))))

(ert-deftest my-agent-shell-truncate-annotation-passes-through ()
  "Leave candidates without an annotation alone."
  (should (equal '("cmd" 0 1)
                 (my-agent-shell-truncate-command-annotation
                  (lambda (&rest _) '("cmd" 0 1)))))
  (let* ((result (my-agent-shell-truncate-command-annotation
                  (lambda (&rest _)
                    '("cmd" 0 1 :annotation-function
                      (lambda (_name) nil)))))
         (annotation (plist-get (nthcdr 3 result) :annotation-function)))
    (should-not (funcall annotation "cmd"))))

(ert-deftest my-agent-shell-shell-buffer-p-detects-live-shell ()
  "Return non-nil only for live buffers in `agent-shell-mode'."
  (with-temp-buffer
    (setq major-mode 'agent-shell-mode)
    (should (my/agent-shell-shell-buffer-p (current-buffer))))
  (with-temp-buffer
    (fundamental-mode)
    (should-not (my/agent-shell-shell-buffer-p (current-buffer))))
  (let ((buffer (generate-new-buffer " *agent-shell-dead*")))
    (kill-buffer buffer)
    (should-not (my/agent-shell-shell-buffer-p buffer))))

(ert-deftest my-agent-shell-manager-pending-face-highlights ()
  "Highlight a numeric pending count but leave the dash placeholder alone."
  (should (string= (my/agent-shell-manager-pending-face "-") "-"))
  (let ((face (my/agent-shell-manager-pending-face "3")))
    (should (string= (substring-no-properties face) "3"))
    (should (eq (get-text-property 0 'face face)
                'my/agent-shell-pending-face))))

(ert-deftest my-agent-shell-manager-waiting-face-highlights ()
  "Highlight the Waiting status and leave other statuses unchanged."
  (should (string= (my/agent-shell-manager-waiting-face "Idle") "Idle"))
  (let ((face (my/agent-shell-manager-waiting-face "Waiting")))
    (should (string= (substring-no-properties face) "Waiting"))
    (should (eq (get-text-property 0 'face face)
                'my/agent-shell-pending-face))))

(ert-deftest my-agent-shell-attention-props-without-face-keeps-extras ()
  "Strip face properties while preserving help, mouse, and keymap props."
  (let* ((string (propertize "x" 'face 'error
                             'font-lock-face 'bold
                             'help-echo "tip"
                             'mouse-face 'highlight))
         (props (my/agent-shell-attention--props-without-face string)))
    (should (equal (plist-get props 'help-echo) "tip"))
    (should (eq (plist-get props 'mouse-face) 'highlight))
    (should-not (plist-get props 'face))
    (should-not (plist-get props 'font-lock-face)))
  (should-not (my/agent-shell-attention--props-without-face "")))

(ert-deftest my-agent-shell-goto-viewport-reuses-existing-without-compose ()
  "Display an existing viewport as-is instead of routing through compose."
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        displayed composed)
    (unwind-protect
        (progn
          (with-current-buffer shell
            (setq-local agent-shell-session-strategy 'new)
            (setq-local agent-shell--state '(:session (:id "sess"))))
          (cl-letf (((symbol-function 'agent-shell-viewport--buffer)
                     (lambda (&rest _args) viewport))
                    ((symbol-function 'agent-shell--display-buffer)
                     (lambda (buffer) (setq displayed buffer)))
                    ((symbol-function 'agent-shell--display-viewport-when-ready)
                     (lambda (&rest _args) (setq composed 'when-ready)))
                    ((symbol-function 'agent-shell-viewport--show-buffer)
                     (lambda (&rest _args) (setq composed 'show-buffer)))
                    ((symbol-function 'agent-shell-subscribe-to)
                     (lambda (&rest _args) (setq composed 'subscribe))))
            (my/agent-shell-goto-viewport shell)
            (should (eq displayed viewport))
            (should-not composed)))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-shell-goto-viewport-creates-and-views-last ()
  "Create a missing viewport and render history, not a compose buffer."
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        displayed rendered composed)
    (unwind-protect
        (progn
          (with-current-buffer shell
            (setq-local agent-shell-session-strategy 'new)
            (setq-local agent-shell--state '(:session (:id "sess"))))
          (cl-letf (((symbol-function 'agent-shell-viewport--buffer)
                     (lambda (&rest args)
                       (if (plist-get args :existing-only) nil viewport)))
                    ((symbol-function 'shell-maker-history-position)
                     (lambda () '((:current . 1) (:total . 1))))
                    ((symbol-function 'agent-shell--display-buffer)
                     (lambda (buffer) (setq displayed buffer)))
                    ((symbol-function 'agent-shell-viewport-view-last)
                     (lambda () (setq rendered t)))
                    ((symbol-function 'agent-shell--display-viewport-when-ready)
                     (lambda (&rest _args) (setq composed 'when-ready)))
                    ((symbol-function 'agent-shell-viewport--show-buffer)
                     (lambda (&rest _args) (setq composed 'show-buffer))))
            (my/agent-shell-goto-viewport shell)
            (should (eq displayed viewport))
            (should rendered)
            (should-not composed)))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-shell-goto-viewport-skips-empty-history ()
  "Display a new viewport without rendering when there is no history."
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        displayed rendered)
    (unwind-protect
        (progn
          (with-current-buffer shell
            (setq-local agent-shell-session-strategy 'new)
            (setq-local agent-shell--state '(:session (:id "sess"))))
          (cl-letf (((symbol-function 'agent-shell-viewport--buffer)
                     (lambda (&rest args)
                       (if (plist-get args :existing-only) nil viewport)))
                    ((symbol-function 'shell-maker-history-position)
                     (lambda () nil))
                    ((symbol-function 'agent-shell--display-buffer)
                     (lambda (buffer) (setq displayed buffer)))
                    ((symbol-function 'agent-shell-viewport-view-last)
                     (lambda () (setq rendered t))))
            (my/agent-shell-goto-viewport shell)
            (should (eq displayed viewport))
            (should-not rendered)))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-shell-goto-viewport-defers-until-ready ()
  "Wait for `session-selected' before creating a viewport for a new shell."
  (let ((shell (generate-new-buffer " *test-shell*"))
        subscribed displayed)
    (unwind-protect
        (progn
          (with-current-buffer shell
            (setq-local agent-shell-session-strategy 'prompt)
            (setq-local agent-shell--state '(:session nil)))
          (cl-letf (((symbol-function 'agent-shell-subscribe-to)
                     (lambda (&rest args) (setq subscribed args)))
                    ((symbol-function 'agent-shell--preserving-display-override)
                     (lambda (function) function))
                    ((symbol-function 'agent-shell-viewport--buffer)
                     (lambda (&rest _args) nil))
                    ((symbol-function 'agent-shell--display-buffer)
                     (lambda (_buffer) (setq displayed t))))
            (my/agent-shell-goto-viewport shell)
            (should subscribed)
            (should-not displayed)
            (should (eq (plist-get subscribed :event) 'session-selected))))
      (kill-buffer shell))))

(defun my-test-agent-shell-restored-buffer (turns &optional trailer)
  "Create a shell-like buffer holding TURNS, a list of (PROMPT . RESPONSE).
Lay each turn out as shell-maker does for a live submission: the prompt
line (propertized with `comint-highlight-prompt'), the end-of-prompt
delimiter on its own line (with the `shell-maker--marker' property, as
restored sessions render it), then the response.  Add TRAILER after the
last turn, then a live prompt.  Return a plist with :buffer, :marker
\(last delimiter) and :prompt-start (start of the last real prompt)."
  (let ((buffer (generate-new-buffer " *test-shell*"))
        marker prompt-start)
    (with-current-buffer buffer
      (setq-local comint-prompt-regexp "^Mock> ")
      (insert "welcome\n")
      (dolist (turn turns)
        (setq prompt-start (point))
        (insert (propertize "Mock> " 'font-lock-face 'comint-highlight-prompt))
        (insert (car turn) "\n")
        (setq marker (point))
        (insert (propertize "<shell-maker-end-of-prompt>"
                            'shell-maker--marker t)
                "\n" (cdr turn) "\n\n"))
      (when trailer
        (insert trailer))
      (insert (propertize "Mock> " 'font-lock-face 'comint-highlight-prompt)))
    (list :buffer buffer :marker marker :prompt-start prompt-start)))

(ert-deftest my-agent-shell-goto-last-interaction-recovers-stale-point ()
  "Land on the last restored prompt when `comint-last-input-start' is stale.
Restored sessions replay history without updating the marker, so the
original function lands before the first interaction.  ORIG's return
value must be preserved."
  (let ((fixture (my-test-agent-shell-restored-buffer
                  '(("q1" . "a1") ("q2" . "a2")))))
    (unwind-protect
        (with-current-buffer (plist-get fixture :buffer)
          (cl-letf (((symbol-function 'agent-shell--shell-buffer)
                     (lambda (&rest _args) (plist-get fixture :buffer))))
            (should (eq (my/agent-shell-goto-last-interaction
                         (lambda (&rest _args)
                           (goto-char (point-min))
                           'orig-result))
                        'orig-result))
            (should (= (point) (plist-get fixture :prompt-start)))))
      (kill-buffer (plist-get fixture :buffer)))))

(ert-deftest my-agent-shell-goto-last-interaction-single-restored-turn ()
  "Find the only interaction even though history-position clamps to 1/1."
  (let ((fixture (my-test-agent-shell-restored-buffer '(("q1" . "a1")))))
    (unwind-protect
        (with-current-buffer (plist-get fixture :buffer)
          (cl-letf (((symbol-function 'agent-shell--shell-buffer)
                     (lambda (&rest _args) (plist-get fixture :buffer))))
            (my/agent-shell-goto-last-interaction
             (lambda (&rest _args) (goto-char (point-min))))
            (should (= (point) (plist-get fixture :prompt-start)))))
      (kill-buffer (plist-get fixture :buffer)))))

(ert-deftest my-agent-shell-goto-last-interaction-keeps-live-point ()
  "Leave point alone when it already sits in the last interaction.
ORIG lands on `comint-last-input-start', just after the last prompt and
before the delimiter line; the advice must not pull it forward."
  (let ((fixture (my-test-agent-shell-restored-buffer
                  '(("q1" . "a1") ("q2" . "a2")))))
    (unwind-protect
        (with-current-buffer (plist-get fixture :buffer)
          (let ((input-start (+ (plist-get fixture :prompt-start)
                                (length "Mock> "))))
            (cl-letf (((symbol-function 'agent-shell--shell-buffer)
                       (lambda (&rest _args) (plist-get fixture :buffer))))
              (my/agent-shell-goto-last-interaction
               (lambda (&rest _args) (goto-char input-start)))
              (should (= (point) input-start)))))
      (kill-buffer (plist-get fixture :buffer)))))

(ert-deftest my-agent-shell-goto-last-interaction-skips-quoted-markers ()
  "Ignore the delimiter literal quoted in response text without the property."
  (let ((fixture (my-test-agent-shell-restored-buffer
                  '(("q1" . "a1") ("q2" . "a2"))
                  "quoted <shell-maker-end-of-prompt> text\n\n")))
    (unwind-protect
        (with-current-buffer (plist-get fixture :buffer)
          (cl-letf (((symbol-function 'agent-shell--shell-buffer)
                     (lambda (&rest _args) (plist-get fixture :buffer))))
            (my/agent-shell-goto-last-interaction
             (lambda (&rest _args) (goto-char (point-min))))
            (should (= (point) (plist-get fixture :prompt-start)))))
      (kill-buffer (plist-get fixture :buffer)))))

(ert-deftest my-agent-shell-goto-last-interaction-skips-prompt-text ()
  "Do not mistake prompt-like text in the submitted input for the prompt."
  (let ((fixture (my-test-agent-shell-restored-buffer
                  '(("q1" . "a1") ("ask about Mock> prompt" . "a2")))))
    (unwind-protect
        (with-current-buffer (plist-get fixture :buffer)
          (cl-letf (((symbol-function 'agent-shell--shell-buffer)
                     (lambda (&rest _args) (plist-get fixture :buffer))))
            (my/agent-shell-goto-last-interaction
             (lambda (&rest _args) (goto-char (point-min))))
            (should (= (point) (plist-get fixture :prompt-start)))))
      (kill-buffer (plist-get fixture :buffer)))))

(ert-deftest my-agent-shell-goto-last-interaction-without-history ()
  "Do nothing when the buffer has no interaction delimiter."
  (let ((fixture (my-test-agent-shell-restored-buffer nil))
        (shell nil))
    (setq shell (plist-get fixture :buffer))
    (unwind-protect
        (with-current-buffer shell
          (cl-letf (((symbol-function 'agent-shell--shell-buffer)
                     (lambda (&rest _args) shell)))
            (should (eq (my/agent-shell-goto-last-interaction
                         (lambda (&rest _args)
                           (goto-char (point-min))
                           'orig-result))
                        'orig-result))
            (should (= (point) (point-min)))))
      (kill-buffer shell))))

(ert-deftest my-agent-shell-goto-last-interaction-advice-installed ()
  "The advice is installed when agent-shell loads."
  (require 'agent-shell)
  (should (advice-member-p 'my/agent-shell-goto-last-interaction
                           'agent-shell-goto-last-interaction)))

(defun my-test-reset-window-params (window)
  "Clear window parameters the manager routing tests set on WINDOW.
`set-window-configuration' does not restore parameters of windows that
survive it (the root window), so fixtures reset them on entry and exit."
  (set-window-parameter window 'window-side nil)
  (set-window-parameter window 'my/agent-shell-manager-origin nil)
  (set-window-dedicated-p window nil))

(ert-deftest my-agent-shell-manager-record-origin-stores-on-manager-window ()
  "Toggle's show path stores the invoking window on the manager window.
Detection goes through `agent-shell-manager-mode', not the buffer name,
so an upstream rename cannot silently disable it."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager-renamed*"))
        origin manager)
    (unwind-protect
        (progn
          (setq origin (selected-window))
          (my-test-reset-window-params origin)
          (setq manager (split-window origin))
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (select-window origin)
          (my/agent-shell-manager--record-origin
           (lambda ()
             (set-window-buffer manager mgr-buf)
             (select-window manager)))
          (should (eq (window-parameter manager 'my/agent-shell-manager-origin)
                      origin)))
      (set-window-configuration wc)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-record-origin-skips-hide-path ()
  "Toggle's hide path deletes the origin window; nothing is recorded."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        origin manager)
    (unwind-protect
        (progn
          (setq origin (selected-window))
          (my-test-reset-window-params origin)
          (setq manager (split-window origin))
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (select-window manager)
          (my/agent-shell-manager--record-origin
           (lambda () (delete-window manager)))
          (should-not (window-parameter (selected-window)
                                        'my/agent-shell-manager-origin)))
      (set-window-configuration wc)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-target-window-prefers-recorded-origin ()
  "The origin recorded on the manager window wins over window order."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        w1 w2 manager)
    (unwind-protect
        (progn
          (setq w1 (selected-window))
          (my-test-reset-window-params w1)
          (setq w2 (split-window w1)
                manager (split-window w2))
          (set-window-parameter manager 'window-side 'bottom)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (set-window-parameter manager 'my/agent-shell-manager-origin w2)
          (select-window manager)
          (should (eq (my/agent-shell-manager--target-window) w2)))
      (set-window-configuration wc)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-target-window-rejects-dedicated-origin ()
  "A dedicated origin is refused by `display-buffer-same-window'; fall back."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        w1 w2 manager)
    (unwind-protect
        (progn
          (setq w1 (selected-window))
          (my-test-reset-window-params w1)
          (setq w2 (split-window w1)
                manager (split-window w2))
          (set-window-parameter manager 'window-side 'bottom)
          (set-window-dedicated-p w2 t)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (set-window-parameter manager 'my/agent-shell-manager-origin w2)
          (select-window manager)
          (should (eq (my/agent-shell-manager--target-window) w1)))
      (set-window-configuration wc)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-target-window-rejects-minibuffer-origin ()
  "A minibuffer origin (e.g. from `M-: toggle') must fall back."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        w1 manager)
    (unwind-protect
        (progn
          (setq w1 (selected-window))
          (my-test-reset-window-params w1)
          (setq manager (split-window w1))
          (set-window-parameter manager 'window-side 'bottom)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (set-window-parameter manager 'my/agent-shell-manager-origin
                                (minibuffer-window))
          (select-window manager)
          (let ((target (my/agent-shell-manager--target-window)))
            (should (eq target w1))
            (should-not (window-minibuffer-p target))))
      (set-window-configuration wc)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-target-window-rejects-side-origin ()
  "A stale origin that became a side window must fall back."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        w1 w2 manager)
    (unwind-protect
        (progn
          (setq w1 (selected-window))
          (my-test-reset-window-params w1)
          (setq w2 (split-window w1)
                manager (split-window w2))
          (set-window-parameter manager 'window-side 'bottom)
          (set-window-parameter w2 'window-side 'right)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (set-window-parameter manager 'my/agent-shell-manager-origin w2)
          (select-window manager)
          (should (eq (my/agent-shell-manager--target-window) w1)))
      (set-window-configuration wc)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-target-window-fallback-skips-unusable ()
  "The fallback scan skips side and dedicated windows too."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        w1 w2 manager)
    (unwind-protect
        (progn
          (setq w1 (selected-window))
          (my-test-reset-window-params w1)
          (setq w2 (split-window w1)
                manager (split-window w2))
          (set-window-parameter manager 'window-side 'bottom)
          (set-window-dedicated-p w1 t)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (select-window manager)
          (should (eq (my/agent-shell-manager--target-window) w2)))
      (set-window-configuration wc)
      (my-test-reset-window-params w1)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-target-window-nil-without-candidates ()
  "No usable non-side window means nil; the caller keeps old behaviour."
  (let ((wc (current-window-configuration))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        w1 manager)
    (unwind-protect
        (progn
          (setq w1 (selected-window))
          (my-test-reset-window-params w1)
          (setq manager (split-window w1))
          (set-window-parameter w1 'window-side 'top)
          (set-window-parameter manager 'window-side 'bottom)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode))
          (set-window-buffer manager mgr-buf)
          (select-window manager)
          (should-not (my/agent-shell-manager--target-window)))
      (set-window-configuration wc)
      (my-test-reset-window-params w1)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-goto-viewport-selects-target-first ()
  "The viewport branch selects the target before display and hides after.
`display-buffer-same-window' lands in the selected window; selecting the
manager's dedicated side window instead would push the viewport into a
fallback window."
  (let ((wc (current-window-configuration))
        (shell (generate-new-buffer " *test-shell*"))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        origin manager seen hide-called)
    (unwind-protect
        (progn
          (setq origin (selected-window))
          (my-test-reset-window-params origin)
          (setq manager (split-window origin))
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (set-window-parameter manager 'window-side 'bottom)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode)
            (insert "row")
            (put-text-property 1 4 'tabulated-list-id shell)
            (goto-char 1))
          (set-window-buffer manager mgr-buf)
          (set-window-parameter manager 'my/agent-shell-manager-origin origin)
          (select-window manager)
          (let ((agent-shell-prefer-viewport-interaction t))
            (cl-letf (((symbol-function 'my/agent-shell-goto-viewport)
                       (lambda (_buffer) (setq seen (selected-window))))
                      ((symbol-function 'agent-shell-manager--hide-window)
                       (lambda () (setq hide-called t))))
              (with-current-buffer mgr-buf
                (my/agent-shell-manager-goto-viewport
                 (lambda (&rest _args) (ert-fail "orig must not run")))))
            (should (eq seen origin))
            (should hide-called)))
      (set-window-configuration wc)
      (kill-buffer shell)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-goto-viewport-applies-orig-otherwise ()
  "Non-shell rows and a disabled preference pass through to upstream."
  (let ((wc (current-window-configuration))
        (shell (generate-new-buffer " *test-shell*"))
        (plain (generate-new-buffer " *test-plain*"))
        (mgr-buf (generate-new-buffer " *test-manager*"))
        root manager orig-ran)
    (unwind-protect
        (progn
          (setq root (selected-window))
          (my-test-reset-window-params root)
          (setq manager (split-window root))
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (set-window-parameter manager 'window-side 'bottom)
          (with-current-buffer mgr-buf
            (setq major-mode 'agent-shell-manager-mode)
            (insert "row")
            (goto-char 1))
          (set-window-buffer manager mgr-buf)
          (select-window manager)
          (cl-letf (((symbol-function 'agent-shell-manager--hide-window)
                     (lambda () (ert-fail "hide must not run")))
                    ((symbol-function 'my/agent-shell-goto-viewport)
                     (lambda (_buffer) (ert-fail "viewport must not run"))))
            (let ((agent-shell-prefer-viewport-interaction t))
              (with-current-buffer mgr-buf
                (put-text-property 1 4 'tabulated-list-id plain)
                (setq orig-ran
                      (my/agent-shell-manager-goto-viewport
                       (lambda (&rest _args) 'orig-result))))
              (should (eq orig-ran 'orig-result)))
            (let ((agent-shell-prefer-viewport-interaction nil))
              (with-current-buffer mgr-buf
                (put-text-property 1 4 'tabulated-list-id shell)
                (setq orig-ran
                      (my/agent-shell-manager-goto-viewport
                       (lambda (&rest _args) 'orig-result2))))
              (should (eq orig-ran 'orig-result2)))))
      (set-window-configuration wc)
      (kill-buffer shell)
      (kill-buffer plain)
      (kill-buffer mgr-buf))))

(ert-deftest my-agent-shell-manager-config-and-advices-installed ()
  "Loading agent-shell wires the routing advices and transient config."
  (require 'agent-shell)
  (require 'agent-shell-manager)
  (should (advice-member-p 'my/agent-shell-manager--record-origin
                           'agent-shell-manager-toggle))
  (should (advice-member-p 'my/agent-shell-manager-goto-viewport
                           'agent-shell-manager-goto))
  (should (eq agent-shell-manager-transient t))
  (should (eq agent-shell-manager-side 'bottom)))

(ert-deftest my-agent-shell-manager-evil-normal-q-quits-window ()
  "In evil normal state q closes the manager window.
evil binds q to `evil-record-macro', shadowing the major-mode map's
`quit-window'; the config restores it via the normal aux keymap."
  (require 'agent-shell)
  (require 'agent-shell-manager)
  (with-temp-buffer
    (agent-shell-manager-mode)
    (unless evil-local-mode
      (evil-local-mode 1))
    (evil-normal-state)
    (should (eq (key-binding (kbd "q")) #'quit-window))))

(ert-deftest my-agent-shell-permission-transient-viewport-window-gates ()
  "Return the viewport window only for a live shell with the preference on."
  (let ((agent-shell-prefer-viewport-interaction t)
        (shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        window)
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (should-not (my/agent-shell-permission-transient--viewport-window
                       shell))
          (cl-letf (((symbol-function 'agent-shell-viewport--buffer)
                     (lambda (&rest _args) viewport))
                    ((symbol-function 'get-buffer-window)
                     (lambda (buffer &optional _frame)
                       (and (eq buffer viewport) 'fake-window))))
            (setq window (my/agent-shell-permission-transient--viewport-window
                          shell))
            (should (eq window 'fake-window))
            (setq agent-shell-prefer-viewport-interaction nil)
            (should-not
             (my/agent-shell-permission-transient--viewport-window shell))
            (setq agent-shell-prefer-viewport-interaction t)
            (with-current-buffer shell (setq major-mode 'fundamental-mode))
            (should-not
             (my/agent-shell-permission-transient--viewport-window shell))))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-shell-permission-transient-target-window-falls-back ()
  "Reroute the target window to the viewport when the shell has none."
  (require 'agent-shell-permission-transient)
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*")))
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (let ((agent-shell-permission-transient--current
                 (agent-shell-permission-transient--request-create
                  :shell-buffer shell)))
            (cl-letf (((symbol-function 'agent-shell-viewport--buffer)
                       (lambda (&rest _args) viewport))
                      ((symbol-function 'get-buffer-window)
                       (lambda (buffer &optional _frame)
                         (cond ((eq buffer viewport) 'viewport-window)
                               ((eq buffer shell) 'shell-window)
                               (t nil)))))
              (let ((agent-shell-prefer-viewport-interaction t))
                (should (eq (my/agent-shell-permission-transient-target-window
                             (lambda () nil))
                            'viewport-window)))
              (let ((agent-shell-prefer-viewport-interaction nil))
                (should-not (my/agent-shell-permission-transient-target-window
                             (lambda () nil))))
              (let ((agent-shell-prefer-viewport-interaction t))
                (should (eq (my/agent-shell-permission-transient-target-window
                             (lambda () 'shell-window))
                            'shell-window))))))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-shell-permission-transient-target-window-no-request ()
  "Stay nil when nothing is pending, without consulting the viewport."
  (let ((agent-shell-permission-transient--current nil))
    (should-not (my/agent-shell-permission-transient-target-window
                 (lambda () nil)))))

(ert-deftest my-agent-shell-permission-transient-advice-installed ()
  "Both advices are installed when the package loads."
  (require 'agent-shell-permission-transient)
  (should (advice-member-p 'my/agent-shell-permission-transient-target-window
                           'agent-shell-permission-transient--target-window))
  (should (advice-member-p 'my/agent-shell-permission-transient-notify
                           'agent-shell-permission-transient--responder)))

(ert-deftest my-agent-shell-transcript-export-command-resolves ()
  "The export command points at a real script next to app_config."
  ;; The script lives in the sibling debian_setup checkout, which is not
  ;; part of this repo and is absent on CI runners.
  (skip-unless (file-directory-p (expand-file-name "~/debian_setup")))
  (should (file-exists-p (nth 1 my-agent-shell-transcript-export-command))))

(defun my-test-export-process-stub (counter)
  "Return a `make-process' stub counting launches into COUNTER.
The stub returns nil (no live process), so the in-flight guard never
suppresses a launch the throttle would allow."
  (lambda (&rest _) (setcar counter (1+ (car counter))) nil))

(ert-deftest my-agent-shell-transcript-export-refresh-throttles ()
  "A second refresh within the throttle window is skipped."
  (let ((my-agent-shell-transcript-export-last-run (float-time))
        (my-agent-shell-transcript-export--process nil)
        (runs (list 0)))
    (cl-letf (((symbol-function 'make-process)
               (my-test-export-process-stub runs))
              ((symbol-function 'process-file-shell-command)
               (lambda (&rest _) (error "blocking export"))))
      (my/agent-shell-transcript-export-refresh)
      (should (= (car runs) 0))
      (my/agent-shell-transcript-export-refresh 'force)
      (should (= (car runs) 1))
      (setq my-agent-shell-transcript-export-last-run 0)
      (my/agent-shell-transcript-export-refresh)
      (should (= (car runs) 2)))))

(ert-deftest my-agent-shell-transcript-export-refresh-survives-failure ()
  "An export failure is reported, never raised into the dashboard scan."
  (let ((my-agent-shell-transcript-export-last-run 0)
        (my-agent-shell-transcript-export--process nil))
    (cl-letf (((symbol-function 'make-process)
               (lambda (&rest _) (error "boom")))
              ((symbol-function 'process-file-shell-command)
               (lambda (&rest _) (error "blocking export"))))
      (should-not (my/agent-shell-transcript-export-refresh 'force)))))

(ert-deftest my-agent-shell-transcript-export-refresh-is-async ()
  "The export launches via `make-process' with the configured command."
  (let ((my-agent-shell-transcript-export-last-run 0)
        (my-agent-shell-transcript-export--process nil)
        (args nil))
    (cl-letf (((symbol-function 'make-process)
               (lambda (&rest plist) (setq args plist) nil))
              ((symbol-function 'process-file-shell-command)
               (lambda (&rest _) (error "blocking export"))))
      (should (my/agent-shell-transcript-export-refresh 'force))
      (should (equal (plist-get args :command)
                     my-agent-shell-transcript-export-command))
      (should (functionp (plist-get args :sentinel))))))

(ert-deftest my-agent-shell-transcript-export-refresh-dedups-inflight ()
  "A live export process suppresses a second launch, even with FORCE."
  (let ((my-agent-shell-transcript-export-last-run 0)
        (my-agent-shell-transcript-export--process 'fake-proc)
        (runs (list 0)))
    (cl-letf (((symbol-function 'process-live-p)
               (lambda (proc) (eq proc 'fake-proc)))
              ((symbol-function 'make-process)
               (my-test-export-process-stub runs))
              ((symbol-function 'process-file-shell-command)
               (lambda (&rest _) (error "blocking export"))))
      (should-not (my/agent-shell-transcript-export-refresh 'force))
      (should (= (car runs) 0)))))

(defun my-test-wait-for-export (deadline-secs)
  "Wait until the export process sentinel ran, or DEADLINE-SECS elapsed."
  (let ((deadline (+ (float-time) deadline-secs)))
    (while (and my-agent-shell-transcript-export--process
                (< (float-time) deadline))
      (accept-process-output nil 0.05))))

(ert-deftest my-agent-shell-transcript-export-sentinel-refreshes-dashboard ()
  "A successful export refreshes an existing dashboard buffer."
  (skip-unless (executable-find "true"))
  (let* ((my-agent-shell-transcript-export-last-run 0)
         (my-agent-shell-transcript-export--process nil)
         (my-agent-shell-transcript-export-command '("true"))
         (agent-shell-dashboard-buffer-name
          (generate-new-buffer-name "*test-export-dashboard*"))
         (buf (get-buffer-create agent-shell-dashboard-buffer-name))
         (refreshes 0))
    (unwind-protect
        (cl-letf (((symbol-function 'agent-shell-dashboard-refresh)
                   (lambda () (setq refreshes (1+ refreshes)))))
          (should (my/agent-shell-transcript-export-refresh 'force))
          (my-test-wait-for-export 10)
          (should-not my-agent-shell-transcript-export--process)
          (should (= refreshes 1)))
      (kill-buffer buf))))

(ert-deftest my-agent-shell-transcript-export-sentinel-skips-without-dashboard ()
  "Without a dashboard buffer the sentinel does not render anything."
  (skip-unless (executable-find "true"))
  (let ((my-agent-shell-transcript-export-last-run 0)
        (my-agent-shell-transcript-export--process nil)
        (my-agent-shell-transcript-export-command '("true"))
        (agent-shell-dashboard-buffer-name
         (generate-new-buffer-name "*test-export-absent*"))
        (refreshes 0))
    (cl-letf (((symbol-function 'agent-shell-dashboard-refresh)
               (lambda () (setq refreshes (1+ refreshes)))))
      (should (my/agent-shell-transcript-export-refresh 'force))
      (my-test-wait-for-export 10)
      (should-not my-agent-shell-transcript-export--process)
      (should (= refreshes 0)))))

(ert-deftest my-agent-shell-transcript-export-sentinel-reports-failure ()
  "A failed export is reported and does not refresh the dashboard."
  (skip-unless (executable-find "false"))
  (let* ((my-agent-shell-transcript-export-last-run 0)
         (my-agent-shell-transcript-export--process nil)
         (my-agent-shell-transcript-export-command '("false"))
         (agent-shell-dashboard-buffer-name
          (generate-new-buffer-name "*test-export-fail*"))
         (buf (get-buffer-create agent-shell-dashboard-buffer-name))
         (refreshes 0)
         (messages '()))
    (unwind-protect
        (cl-letf (((symbol-function 'agent-shell-dashboard-refresh)
                   (lambda () (setq refreshes (1+ refreshes))))
                  ((symbol-function 'message)
                   (lambda (fmt &rest args)
                     (push (apply #'format fmt args) messages))))
          (should (my/agent-shell-transcript-export-refresh 'force))
          (my-test-wait-for-export 10)
          (should-not my-agent-shell-transcript-export--process)
          (should (= refreshes 0))
          (should (seq-some
                   (lambda (m)
                     (string-match-p "agent-transcript-export failed" m))
                   messages)))
      (kill-buffer buf))))

(ert-deftest my-agent-shell-dashboard-recent-sessions-parses-imports ()
  "Imported org transcripts (with Source property) parse like native ones."
  (skip-unless (and (fboundp 'my/agent-shell-dashboard--parse-org-transcript)
                    (fboundp 'my/agent-shell-dashboard--org-property)))
  (let ((file (make-temp-file "import-test-" nil ".org")))
    (unwind-protect
        (progn
          (with-temp-file file
            (insert ":PROPERTIES:\n:ID:       abc\n:END:\n"
                    "#+TITLE: Transcript: claude 2026-12-15 00:00:00\n"
                    "#+DATE: 2026-12-15 00:00:00\n"
                    "#+PROPERTY: Agent claude\n"
                    "#+PROPERTY: Working_Directory /tmp/proj\n"
                    "#+PROPERTY: Session_ID ext-123\n"
                    "#+PROPERTY: Source claude\n"
                    "\n** User (2026-12-15 00:00:01)\n\nhello\n"))
          (let ((session (my/agent-shell-dashboard--parse-org-transcript file)))
            (should (equal (plist-get session :id) "ext-123"))
            (should (equal (plist-get session :agent) "claude"))
            (should (equal (plist-get session :cwd) "/tmp/proj"))))
      (delete-file file))))

(defun my-test-with-transcript-file (content fn)
  "Write CONTENT to a temporary file, call FN with it, then delete it."
  (let ((file (make-temp-file "emacs-d-test-" nil ".md")))
    (unwind-protect
        (progn
          (with-temp-file file (insert content))
          (funcall fn file))
      (delete-file file))))

(defconst my-test-frontmatter
  (concat "**Session:** abc\n\n"
          "---\n"
          "session_id: \"sess-123\"\n"
          "working_directory: \"/tmp/proj\"\n"
          "agent: \"Claude\"\n"
          "started: 2026-12-04T06:28:07+08:00\n"
          "---\n\nBody\n")
  "Transcript frontmatter fixture with a session line above it.")

(ert-deftest my-agent-shell-dashboard-parse-time-iso8601 ()
  "Parse an ISO 8601 timestamp into float time."
  (let ((timestamp "2026-12-04T06:28:07+08:00"))
    (should (= (float-time (encode-time (iso8601-parse timestamp)))
               (my/agent-shell-dashboard--parse-time timestamp)))))

(ert-deftest my-agent-shell-dashboard-parse-time-fallback ()
  "Fall back to `date-to-time' for non-ISO timestamps."
  (let ((timestamp "2026-12-04 06:28:07"))
    (should (= (float-time (date-to-time timestamp))
               (my/agent-shell-dashboard--parse-time timestamp)))))

(ert-deftest my-agent-shell-dashboard-parse-time-empty ()
  "Return nil for nil and empty timestamps."
  (should-not (my/agent-shell-dashboard--parse-time nil))
  (should-not (my/agent-shell-dashboard--parse-time "")))

(ert-deftest my-agent-shell-dashboard-frontmatter-parses-yaml ()
  "Parse YAML frontmatter even when a session line precedes it."
  (my-test-with-transcript-file
   my-test-frontmatter
   (lambda (file)
     (let ((fm (my/agent-shell-dashboard--frontmatter file)))
       (should (equal (cdr (assoc "session_id" fm)) "sess-123"))
       (should (equal (cdr (assoc "working_directory" fm)) "/tmp/proj"))
       (should (equal (cdr (assoc "agent" fm)) "Claude"))
       (should (equal (cdr (assoc "started" fm))
                      "2026-12-04T06:28:07+08:00"))))))

(ert-deftest my-agent-shell-dashboard-frontmatter-missing ()
  "Return nil for a file without YAML frontmatter."
  (my-test-with-transcript-file
   "plain markdown\n"
   (lambda (file)
     (should-not (my/agent-shell-dashboard--frontmatter file)))))

(ert-deftest my-agent-shell-dashboard-parse-md-transcript ()
  "Parse a markdown transcript into a dashboard session plist."
  (my-test-with-transcript-file
   my-test-frontmatter
   (lambda (file)
     (let ((session (my/agent-shell-dashboard--parse-md-transcript file)))
       (should (equal (plist-get session :id) "sess-123"))
       (should (equal (plist-get session :cwd) "/tmp/proj"))
       (should (equal (plist-get session :agent) "Claude"))
       (should (numberp (plist-get session :opened)))
       (should (equal (plist-get session :file) file))))))

(ert-deftest my-agent-shell-dashboard-parse-md-transcript-needs-id ()
  "Return nil when the frontmatter has no session id."
  (my-test-with-transcript-file
   "---\nworking_directory: /tmp/proj\n---\n"
   (lambda (file)
     (should-not (my/agent-shell-dashboard--parse-md-transcript file)))))

(ert-deftest my-agent-shell-dashboard-org-property-and-keyword ()
  "Read org PROPERTY and keyword values from the current buffer."
  (with-temp-buffer
    (insert "#+PROPERTY: Session_ID sess-123\n"
            "#+PROPERTY: Working_Directory /tmp/proj\n"
            "#+DATE: 2026-12-04T06:28:07+08:00\n")
    (should (equal (my/agent-shell-dashboard--org-property "Session_ID")
                   "sess-123"))
    (should (equal (my/agent-shell-dashboard--org-property
                    "Working_Directory")
                   "/tmp/proj"))
    (should (equal (my/agent-shell-dashboard--org-keyword "DATE")
                   "2026-12-04T06:28:07+08:00"))
    (should-not (my/agent-shell-dashboard--org-property "Missing"))))

(ert-deftest my-agent-shell-dashboard-parse-org-transcript ()
  "Parse an org transcript with agent-shell properties."
  (my-test-with-transcript-file
   (concat "#+PROPERTY: Session_ID sess-123\n"
           "#+PROPERTY: Working_Directory /tmp/proj\n"
           "#+PROPERTY: Agent Claude\n"
           "#+DATE: 2026-12-04T06:28:07+08:00\n")
   (lambda (file)
     (let ((session (my/agent-shell-dashboard--parse-org-transcript file)))
       (should (equal (plist-get session :id) "sess-123"))
       (should (equal (plist-get session :cwd) "/tmp/proj"))
       (should (equal (plist-get session :agent) "Claude"))
       (should (numberp (plist-get session :opened)))
       (should (equal (plist-get session :file) file))))))

(ert-deftest my-agent-shell-dashboard-parse-org-transcript-without-properties ()
  "Return nil for an org transcript without agent-shell properties."
  (my-test-with-transcript-file
   "#+TITLE: notes\n\nbody\n"
   (lambda (file)
     (should-not (my/agent-shell-dashboard--parse-org-transcript file)))))

(ert-deftest my-agent-shell-dashboard-transcript-files ()
  "Return only regular md/org files, newest first."
  (let ((dir (make-temp-file "emacs-d-transcripts-" t)))
    (unwind-protect
        (let ((old (expand-file-name "old.md" dir))
              (new (expand-file-name "new.org" dir))
              (txt (expand-file-name "skip.txt" dir))
              (sub (expand-file-name "sub.md" dir)))
          (with-temp-file old (insert "old"))
          (with-temp-file new (insert "new"))
          (with-temp-file txt (insert "skip"))
          (make-directory sub)
          (set-file-times old (seconds-to-time 1000))
          (set-file-times new (seconds-to-time 2000))
          (let ((files (my/agent-shell-dashboard--transcript-files
                        (list dir))))
            (should (equal (mapcar #'car files) (list new old)))))
      (delete-directory dir t))))

(ert-deftest my-agent-shell-org-transcript-add-session-id-inserts ()
  "Insert Session_ID after Working_Directory and stay idempotent."
  (let ((agent-shell--state '(:session (:id "sess-1")))
        (header "#+PROPERTY: Working_Directory /tmp/proj\n#+TITLE: x\n"))
    (let ((once (my/agent-shell-org-transcript-add-session-id header)))
      (should (equal once
                     (concat "#+PROPERTY: Working_Directory /tmp/proj\n"
                             "#+PROPERTY: Session_ID sess-1\n"
                             "#+TITLE: x\n")))
      (should (equal (my/agent-shell-org-transcript-add-session-id once)
                     once)))))

(ert-deftest my-agent-shell-org-transcript-add-session-id-without-id ()
  "Leave the header unchanged when the session has no id."
  (let ((agent-shell--state '(:session nil))
        (header "#+PROPERTY: Working_Directory /tmp/proj\n"))
    (should (equal (my/agent-shell-org-transcript-add-session-id header)
                   header))))

(ert-deftest my-agent-shell-transcript-notification-advice-binds-entry-type ()
  "The notification advice exposes the sessionUpdate type to the filter."
  (let (seen)
    (my/agent-shell--record-transcript-entry-type
     (lambda (&rest _args)
       (setq seen my-agent-shell--transcript-entry-type))
     :state 'state
     :acp-notification
     '((method . "session/update")
       (params . ((update . ((sessionUpdate . "agent_thought_chunk")))))))
    (should (equal seen "agent_thought_chunk"))))

(ert-deftest my-agent-shell-transcript-drops-process-updates ()
  "Thought and tool-call updates never reach the transcript."
  (let* ((texts nil)
         (file "/tmp/my-transcript-filter.org")
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start nil)
      (dolist (entry
               (list
                (list "agent_thought_chunk"
                      "## Agent's Thoughts (2026-12-17 10:00:01)\n\n")
                (list "agent_thought_chunk" "thinking\n")
                (list "agent_thought_chunk"
                      "## Agent (looks like a header but is thought)\n")
                (list "tool_call_update"
                      "\n\n### Tool Call [completed]: Bash\n\n**Command:** ls\n")))
        (let ((my-agent-shell--transcript-entry-type (car entry)))
          (my/agent-shell-transcript-append-conclusions-only
           orig :text (cadr entry) :file-path file)))
      (should-not texts))))

(ert-deftest my-agent-shell-transcript-keeps-message-continuation ()
  "A message continuation after a thought is kept without a section header."
  (let* ((texts nil)
         (file "/tmp/my-transcript-filter.org")
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start (cons file t))
      (dolist (entry
               (list
                (list "agent_message_chunk"
                      "\n## Agent (2026-12-17 10:00:00)\n\n")
                (list "agent_message_chunk" "part A\n")
                (list "agent_thought_chunk"
                      "## Agent's Thoughts (2026-12-17 10:00:01)\n\n")
                (list "agent_thought_chunk" "thinking\n")
                (list "agent_message_chunk" "part B\n")))
        (let ((my-agent-shell--transcript-entry-type (car entry)))
          (my/agent-shell-transcript-append-conclusions-only
           orig :text (cadr entry) :file-path file)))
      (should (equal (nreverse texts)
                     (list "\n## Agent (2026-12-17 10:00:00)\n\n"
                           "part A\n"
                           "part B\n"))))))

(ert-deftest my-agent-shell-transcript-prepends-newline-mid-line ()
  "A kept append after a dropped section starts on a new line."
  (let* ((texts nil)
         (file "/tmp/my-transcript-filter.org")
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start (cons file nil))
      (let ((my-agent-shell--transcript-entry-type nil))
        (my/agent-shell-transcript-append-conclusions-only
         orig :text "## User (2026-12-17 11:00:05)\n\nnext prompt\n\n"
         :file-path file))
      (should (equal texts
                     (list "\n## User (2026-12-17 11:00:05)\n\nnext prompt\n\n")))
      (should (cdr my-agent-shell--transcript-line-start)))))

(ert-deftest my-agent-shell-transcript-keeps-streamed-chunks-verbatim ()
  "Streamed message chunks keep their exact text, newlines included."
  (let* ((texts nil)
         (file "/tmp/my-transcript-filter.org")
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start (cons file t))
      (dolist (chunk '("Hello" " world" "!\n"))
        (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
          (my/agent-shell-transcript-append-conclusions-only
           orig :text chunk :file-path file)))
      (should (equal (nreverse texts) '("Hello" " world" "!\n"))))
    (setq texts nil)
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start (cons file nil))
      (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
        (my/agent-shell-transcript-append-conclusions-only
         orig :text "\nworld\n" :file-path file))
      (should (equal texts '("\nworld\n"))))))

(ert-deftest my-agent-shell-transcript-empty-append-preserves-line-start-state ()
  "Empty kept appends write nothing and leave the line-start state alone."
  (let* ((texts nil)
         (file "/tmp/my-transcript-filter.org")
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start (cons file t))
      (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
        (my/agent-shell-transcript-append-conclusions-only
         orig :text "" :file-path file))
      (should (equal texts '("")))
      (should (cdr my-agent-shell--transcript-line-start)))
    (setq texts nil)
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start (cons file nil))
      (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
        (my/agent-shell-transcript-append-conclusions-only
         orig :text "" :file-path file))
      (should (equal texts '("")))
      (should-not (cdr my-agent-shell--transcript-line-start)))))

(ert-deftest my-agent-shell-transcript-reads-existing-file-line-start ()
  "The first kept append reads whether the transcript ends with a newline."
  (let* ((dir (make-temp-file "transcript-line-start-" t))
         (file (expand-file-name "t.org" dir))
         (texts nil)
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (unwind-protect
        (progn
          (with-temp-file file (insert "** Agent (x)\n\nno newline"))
          (with-temp-buffer
            (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
              (my/agent-shell-transcript-append-conclusions-only
               orig :text "## User (y)\n\nhi\n\n" :file-path file)))
          (with-temp-file file (insert "** Agent (x)\n\nends with newline\n"))
          (with-temp-buffer
            (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
              (my/agent-shell-transcript-append-conclusions-only
               orig :text "## User (z)\n\nhi\n\n" :file-path file)))
          (should (equal texts
                         (list "## User (z)\n\nhi\n\n"
                               "\n## User (y)\n\nhi\n\n"))))
      (delete-directory dir t))))

(ert-deftest my-agent-shell-transcript-unreadable-file-assumes-line-start ()
  "An unreadable .org path is a line start, not an error."
  (let* ((dir (make-temp-file "transcript-dir-" t))
         (file (expand-file-name "x.org" dir))
         (texts nil)
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (unwind-protect
        (progn
          (make-directory file)         ; readable attributes, unreadable bytes
          (with-temp-buffer
            (setq my-agent-shell--transcript-line-start nil)
            (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
              (my/agent-shell-transcript-append-conclusions-only
               orig :text "## User (y)\n\nhi\n\n" :file-path file))
            (should (equal texts (list "## User (y)\n\nhi\n\n")))))
      (delete-directory dir t))))

(ert-deftest my-agent-shell-transcript-append-advice-ignores-non-org-files ()
  "Markdown transcripts pass through unfiltered and stateless."
  (let* ((texts nil)
         (md-file "/tmp/whatever.md")
         (orig (lambda (&rest args) (push (plist-get args :text) texts))))
    (with-temp-buffer
      (setq my-agent-shell--transcript-line-start nil)
      (let ((my-agent-shell--transcript-entry-type "agent_thought_chunk"))
        (my/agent-shell-transcript-append-conclusions-only
         orig :text "## Agent's Thoughts (2026-12-17 10:00:01)\n\n"
         :file-path md-file))
      (should-not my-agent-shell--transcript-line-start)
      (should (equal texts
                     (list "## Agent's Thoughts (2026-12-17 10:00:01)\n\n"))))))

(ert-deftest my-agent-shell-transcript-append-advice-passes-through-without-file ()
  "Appends without a transcript file reach the original function unchanged."
  (let* ((calls nil)
         (orig (lambda (&rest args) (push args calls))))
    (with-temp-buffer
      (let ((my-agent-shell--transcript-entry-type "agent_thought_chunk"))
        (my/agent-shell-transcript-append-conclusions-only
         orig :text "## Agent's Thoughts (2026-12-17 10:00:01)\n\n"
         :file-path nil))
      (should (equal calls
                     (list (list :text
                                 "## Agent's Thoughts (2026-12-17 10:00:01)\n\n"
                                 :file-path nil))))
      (should-not my-agent-shell--transcript-line-start))))

(ert-deftest my-agent-shell-transcript-append-advice-installed ()
  "The filter and entry-type advices are registered once agent-shell loads."
  (require 'agent-shell)
  (should (advice-member-p
           'my/agent-shell-transcript-append-conclusions-only
           'agent-shell--append-transcript))
  (should (advice-member-p
           'my/agent-shell--record-transcript-entry-type
           'agent-shell--on-notification)))

(ert-deftest my-agent-shell-org-transcript-chain-keeps-only-conclusions ()
  "The real advice chain writes an org transcript without process sections."
  (require 'agent-shell)
  (let* ((dir (make-temp-file "transcript-chain-" t))
         (file (expand-file-name "chain.org" dir)))
    (unwind-protect
        (with-temp-buffer
          (let ((agent-shell--transcript-file file))
            (cl-letf (((symbol-function 'agent-shell--ensure-transcript-file)
                       (lambda () file)))
              (dolist (entry
                       (list
                        (list nil "## User (2026-12-17 10:00:00)\n\nplease help\n\n")
                        (list "agent_thought_chunk"
                              "## Agent's Thoughts (2026-12-17 10:00:01)\n\n")
                        (list "agent_thought_chunk"
                              "Let me look at the files first.\n")
                        (list "tool_call_update"
                              (concat "\n\n### Tool Call [completed]: Bash\n\n"
                                      "**Command:** ls\n\n```\ninit.el\n```\n"))
                        (list "agent_message_chunk"
                              "\n## Agent (2026-12-17 10:00:03)\n\n")
                        (list "agent_message_chunk" "All done.\n")
                        (list nil "\n\n")))
                (let ((my-agent-shell--transcript-entry-type (car entry)))
                  (agent-shell--append-transcript
                   :text (cadr entry) :file-path file))))
            (should (equal (with-temp-buffer
                             (insert-file-contents file)
                             (buffer-string))
                           (concat
                            "** User (2026-12-17 10:00:00)\n\nplease help\n\n"
                            "\n** Agent (2026-12-17 10:00:03)\n\n"
                            "All done.\n"
                            "\n\n")))))
      (delete-directory dir t))))

(ert-deftest my-agent-shell-org-transcript-chain-restores-line-start ()
  "A dropped tool entry no longer glues the next user section to the text."
  (require 'agent-shell)
  (let* ((dir (make-temp-file "transcript-chain-" t))
         (file (expand-file-name "chain.org" dir)))
    (unwind-protect
        (with-temp-buffer
          (let ((agent-shell--transcript-file file))
            (cl-letf (((symbol-function 'agent-shell--ensure-transcript-file)
                       (lambda () file)))
              (dolist (entry
                       (list
                        (list "agent_message_chunk"
                              "\n## Agent (2026-12-17 11:00:00)\n\n")
                        (list "agent_message_chunk" "I'll check the files.")
                        (list "tool_call_update"
                              (concat "\n\n### Tool Call [completed]: Bash\n\n"
                                      "**Command:** ls\n\n```\ninit.el\n```\n"))
                        (list nil
                              "## User (2026-12-17 11:00:05)\n\nnext prompt\n\n")
                        (list "agent_message_chunk"
                              "\n## Agent (2026-12-17 11:00:06)\n\n")
                        (list "agent_message_chunk" "answer\n")
                        (list nil "\n\n")))
                (let ((my-agent-shell--transcript-entry-type (car entry)))
                  (agent-shell--append-transcript
                   :text (cadr entry) :file-path file))))
            (should (equal (with-temp-buffer
                             (insert-file-contents file)
                             (buffer-string))
                           (concat
                            "\n** Agent (2026-12-17 11:00:00)\n\n"
                            "I'll check the files."
                            "\n** User (2026-12-17 11:00:05)\n\nnext prompt\n\n"
                            "\n** Agent (2026-12-17 11:00:06)\n\n"
                            "answer\n"
                            "\n\n")))))
      (delete-directory dir t))))

(ert-deftest my-agent-shell-org-transcript-chain-streams-content-verbatim ()
  "Consecutive streamed chunks reach the org transcript unchanged."
  (require 'agent-shell)
  (let* ((dir (make-temp-file "transcript-chain-" t))
         (file (expand-file-name "stream.org" dir)))
    (unwind-protect
        (with-temp-buffer
          (let ((agent-shell--transcript-file file))
            (cl-letf (((symbol-function 'agent-shell--ensure-transcript-file)
                       (lambda () file)))
              (dolist (chunk '("Hello" " world" "!\n"))
                (let ((my-agent-shell--transcript-entry-type "agent_message_chunk"))
                  (agent-shell--append-transcript
                   :text chunk :file-path file))))
            (should (equal (with-temp-buffer
                             (insert-file-contents file)
                             (buffer-string))
                           "Hello world!\n"))))
      (delete-directory dir t))))

(ert-deftest my-gptel-add-project-context-uses-git-root ()
  "Add the dominating Git root and do nothing outside a Git project."
  (let* ((root (file-name-as-directory (make-temp-file "my-gptel-" t)))
         (default-directory root)
         (added nil))
    (unwind-protect
        (progn
          (make-directory (expand-file-name ".git" root))
          (cl-letf (((symbol-function 'my-ensure) (lambda (_feature) t))
                    ((symbol-function 'gptel-add-file)
                     (lambda (file) (setq added file)))
                    ((symbol-function 'message) (lambda (&rest _args) nil)))
            (my-gptel-add-project-context)
            (should (equal (directory-file-name (expand-file-name added))
                           (directory-file-name (expand-file-name root))))
            (setq added nil)
            (delete-directory (expand-file-name ".git" root))
            (cl-letf (((symbol-function 'locate-dominating-file)
                       (lambda (&rest _args) nil)))
              (my-gptel-add-project-context))
            (should-not added)))
      (delete-directory root t))))

(ert-deftest my-agent-shell-links-bookmark-record-branches ()
  "Prefer a session bookmark in a viewport, otherwise use the default record."
  (let ((agent-shell-prefer-viewport-interaction t)
        (used nil))
    (cl-letf (((symbol-function 'agent-shell-links--current-session)
               (lambda () "session"))
              ((symbol-function 'agent-shell-links-bookmark-make-record)
               (lambda () (setq used 'session)))
              ((symbol-function 'bookmark-make-record-default)
               (lambda (&rest _args) (setq used 'default))))
      (my/agent-shell-links-viewport-bookmark-make-record)
      (should (eq used 'session))
      (setq used nil)
      (setq agent-shell-prefer-viewport-interaction nil)
      (my/agent-shell-links-viewport-bookmark-make-record)
      (should (eq used 'default))
      (setq used nil)
      (setq agent-shell-prefer-viewport-interaction t)
      (cl-letf (((symbol-function 'agent-shell-links--current-session)
                 (lambda () nil)))
        (my/agent-shell-links-viewport-bookmark-make-record)
        (should (eq used 'default))))))

(ert-deftest my-agent-shell-links-display-buffer-prefers-viewport ()
  "Following a session link navigates the viewport instead of composing."
  (let ((shell (generate-new-buffer " *test-shell*"))
        (shown nil)
        (orig-buffer nil))
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (cl-letf (((symbol-function 'my/agent-shell-goto-viewport)
                     (lambda (buffer) (setq shown buffer))))
            (let ((agent-shell-prefer-viewport-interaction t))
              (my/agent-shell-links-display-buffer
               (lambda (buffer) (setq orig-buffer buffer)) shell)
              (should (eq shown shell))
              (should-not orig-buffer))
            (setq shown nil)
            (let ((agent-shell-prefer-viewport-interaction nil))
              (my/agent-shell-links-display-buffer
               (lambda (buffer) (setq orig-buffer buffer)) shell)
              (should (eq orig-buffer shell))
              (should-not shown))))
      (kill-buffer shell))))

(ert-deftest my-agent-recall-display-buffer-prefers-viewport ()
  "Resuming from agent-recall navigates the viewport instead of composing."
  (let ((shell (generate-new-buffer " *test-shell*"))
        (shown nil)
        (orig-buffer nil))
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (cl-letf (((symbol-function 'my/agent-shell-goto-viewport)
                     (lambda (buffer) (setq shown buffer))))
            (let ((agent-shell-prefer-viewport-interaction t))
              (my-agent-recall--display-buffer-viewport
               (lambda (buffer) (setq orig-buffer buffer)) shell)
              (should (eq shown shell))
              (should-not orig-buffer))
            (setq shown nil)
            (let ((agent-shell-prefer-viewport-interaction nil))
              (my-agent-recall--display-buffer-viewport
               (lambda (buffer) (setq orig-buffer buffer)) shell)
              (should (eq orig-buffer shell))
              (should-not shown))))
      (kill-buffer shell))))

(ert-deftest my-agent-shell-viewport-display-advices-installed ()
  "Links and recall display advices are wired when the packages load."
  (require 'agent-shell-links)
  (let ((my-agent-shell-data-directory
         (make-temp-file "agent-shell-test-data-" t))
        (agent-recall-extra-transcript-dirs nil)
        (my-agent-recall--managed-transcript-dirs nil))
    (unwind-protect
        (progn
          (cl-letf (((symbol-function 'my-agent-shell--project-roots)
                     (lambda () nil))
                    ((symbol-function 'my-agent-shell--org-transcript-fallback-directory)
                     (lambda () nil))
                    ((symbol-function 'agent-shell-dashboard--transcript-dirs)
                     (lambda () nil)))
            (require 'agent-recall))
          (should (advice-member-p 'my/agent-shell-links-display-buffer
                                   'agent-shell-links--display-buffer))
          (should (advice-member-p 'my-agent-recall--display-buffer-viewport
                                   'agent-recall--display-buffer)))
      (delete-directory my-agent-shell-data-directory t))))

(ert-deftest my-agent-shell-attention-other-window-uses-viewport ()
  "Attention dashboard `o' opens the viewport in another window."
  (require 'agent-shell-attention)
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        (dash (generate-new-buffer " *test-dash*"))
        (plain (generate-new-buffer " *plain*"))
        (switched nil)
        (hook-buffer nil)
        (cleared nil)
        (orig-called nil))
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          ;; tabulated-list-get-id is inlined by byte-compile, so exercise
          ;; the same text property the dashboard sets on each row.
          (with-current-buffer dash
            (insert "row\n")
            (put-text-property (point-min) (point-max) 'tabulated-list-id shell)
            (goto-char (point-min)))
          (cl-letf (((symbol-function 'run-hook-with-args)
                     (lambda (_hook &rest args) (setq hook-buffer (car args))))
                    ((symbol-function 'agent-shell-attention--permission-pending-p)
                     (lambda (_buffer) nil))
                    ((symbol-function 'agent-shell-attention--clear-buffer)
                     (lambda (_buffer) (setq cleared t)))
                    ((symbol-function 'my/agent-shell--viewport-for)
                     (lambda (buffer) (and (eq buffer shell) viewport)))
                    ((symbol-function 'switch-to-buffer-other-window)
                     (lambda (buffer) (setq switched buffer))))
            (let ((agent-shell-prefer-viewport-interaction t))
              (with-current-buffer dash
                (my/agent-shell-attention-visit-other-window-viewport
                 (lambda (&rest _args) (setq orig-called t))))
              (should (eq switched viewport))
              (should (eq hook-buffer shell))
              (should cleared)
              (should-not orig-called))
            (setq switched nil cleared nil hook-buffer nil)
            (let ((agent-shell-prefer-viewport-interaction t))
              (with-current-buffer plain
                (my/agent-shell-attention-visit-other-window-viewport
                 (lambda (&rest _args) (setq orig-called t)))
                (should orig-called)
                (should-not switched)))))
      (kill-buffer shell)
      (kill-buffer viewport)
      (kill-buffer dash)
      (kill-buffer plain))))

(ert-deftest my-permission-menu-anywhere-creates-viewport ()
  "The global permission shortcut creates and selects a viewport."
  (require 'agent-shell-permission-transient)
  (let ((shell (generate-new-buffer " *test-shell*"))
        (viewport (generate-new-buffer " *test-viewport*"))
        (goto-called nil)
        (selected nil)
        (menu-called nil))
    (unwind-protect
        (progn
          (with-current-buffer shell (setq major-mode 'agent-shell-mode))
          (let ((request (agent-shell-permission-transient--request-create
                          :shell-buffer shell)))
            (cl-letf (((symbol-function 'get-buffer-window)
                       (lambda (buffer &optional _frame)
                         (and (eq buffer viewport) 'viewport-window)))
                      ((symbol-function 'select-window)
                       (lambda (window) (setq selected window)))
                      ((symbol-function 'call-interactively)
                       (lambda (command &rest _args)
                         (setq menu-called command)))
                      ((symbol-function 'my/agent-shell-goto-viewport)
                       (lambda (buffer) (setq goto-called buffer)))
                      ((symbol-function 'agent-shell-viewport--buffer)
                       (lambda (&rest args)
                         (and (plist-get args :existing-only) viewport))))
              (let ((agent-shell-prefer-viewport-interaction t)
                    (agent-shell-permission-transient--current request)
                    (agent-shell-permission-transient--queue nil))
                (my-permission-menu-anywhere)
                (should (eq goto-called shell))
                (should (eq selected 'viewport-window))
                (should (eq menu-called
                            'agent-shell-permission-transient-menu))))))
      (kill-buffer shell)
      (kill-buffer viewport))))

(ert-deftest my-agent-shell-gc-enable-restarts-on-settings-change ()
  "Enable once, stay put when settings match, and restart after a change."
  (let ((agent-shell-gc-mode nil)
        (agent-shell-gc-poll-interval 60)
        (agent-shell-gc-store-file "state.eld")
        (my-agent-shell-gc-settings nil)
        (timer-list nil)
        (calls nil))
    (cl-letf (((symbol-function 'agent-shell-gc-mode)
               (lambda (arg)
                 (push arg calls)
                 (setq agent-shell-gc-mode (> arg 0))))
              ((symbol-function 'cancel-timer) #'ignore))
      (my/agent-shell-gc-enable)
      (should (equal (nreverse calls) '(1)))
      (setq calls nil)
      (my/agent-shell-gc-enable)
      (should-not calls)
      (setq calls nil)
      (setq agent-shell-gc-poll-interval 120)
      (my/agent-shell-gc-enable)
      (should (equal (nreverse calls) '(-1 1))))))

(ert-deftest my-agent-shell-dashboard-keybindings ()
  "Bind the dashboard to the chosen evil and emacs-state keys."
  (should (commandp 'my-agent-shell-dashboard))
  (should (eq (lookup-key global-map (kbd "C-c o d"))
              'my-agent-shell-dashboard))
  (should (eq (lookup-key evil-normal-state-map (kbd ", s d"))
              'my-agent-shell-dashboard))
  (should (eq (lookup-key evil-visual-state-map (kbd ", s d"))
              'my-agent-shell-dashboard)))

(ert-deftest my-gptel-keybindings ()
  "Bind gptel-menu, gptel-send and the drawer in the agent-shell key style."
  (should (eq (lookup-key global-map (kbd "C-c g")) 'gptel-menu))
  (should (eq (lookup-key global-map (kbd "C-c RET")) 'gptel-send))
  (should (eq (lookup-key evil-normal-state-map (kbd ", c m"))
              'gptel-menu))
  (should (eq (lookup-key evil-visual-state-map (kbd ", c m"))
              'gptel-menu))
  (should (commandp 'my-gptel-toggle-drawer))
  (should (eq (lookup-key evil-normal-state-map (kbd ", c w"))
              'my-gptel-toggle-drawer))
  (should (eq (lookup-key evil-visual-state-map (kbd ", c w"))
              'my-gptel-toggle-drawer))
  ;; The global ",cc" comment command stays intact outside gptel buffers.
  (should (eq (lookup-key evil-normal-state-map (kbd ", c c"))
              'evilnc-copy-and-comment-lines))
  ;; Inside gptel-mode buffers ", c c" sends instead.
  (dolist (state '(normal visual))
    (should (eq (lookup-key (evil-get-minor-mode-keymap state 'gptel-mode)
                            (kbd ", c c"))
                'gptel-send))))

(ert-deftest my-agent-shell-dashboard-requires-agent-shell-first ()
  "Load agent-shell before calling the dashboard command.
The dashboard's autoload requires agent-shell itself; loading it
first keeps the `use-package :after' handler from re-entering the
dashboard file and evaluating the package twice.  The dashboard is
called with `call-interactively' (the package only displays itself
on an interactive call), so the stub is an interactive command."
  (let (calls)
    (cl-letf (((symbol-function 'require)
               (lambda (feature &rest _args)
                 (push feature calls)
                 nil))
              ((symbol-function 'agent-shell-dashboard)
               (lambda ()
                 (interactive)
                 (push 'dashboard calls))))
      (my-agent-shell-dashboard))
    (should (equal (nreverse calls) '(agent-shell dashboard)))))

(ert-deftest my-agent-shell-dashboard-toggles-back-from-dashboard ()
  "From a dashboard buffer the wrapper returns to the previous buffer.
Like `my-switch-to-previous-buffer' it must not reopen the dashboard
or load agent-shell."
  (with-temp-buffer
    (setq major-mode 'agent-shell-dashboard-mode)
    (let (calls)
      (cl-letf (((symbol-function 'my-switch-to-previous-buffer)
                 (lambda () (interactive) (push 'previous calls)))
                ((symbol-function 'require)
                 (lambda (feature &rest _args)
                   (push (list 'require feature) calls) nil))
                ((symbol-function 'agent-shell-dashboard)
                 (lambda () (interactive) (push 'dashboard calls))))
        (my-agent-shell-dashboard))
      (should (equal calls '(previous))))))

(ert-deftest my-agent-shell-dashboard-opens-outside-dashboard ()
  "From a non-dashboard buffer the wrapper opens the dashboard.
The previous-buffer switch must not fire."
  (with-temp-buffer
    (fundamental-mode)
    (let (calls)
      (cl-letf (((symbol-function 'my-switch-to-previous-buffer)
                 (lambda () (interactive) (push 'previous calls)))
                ((symbol-function 'require)
                 (lambda (feature &rest _args)
                   (push feature calls) nil))
                ((symbol-function 'agent-shell-dashboard)
                 (lambda () (interactive) (push 'dashboard calls))))
        (my-agent-shell-dashboard))
      (should (equal (nreverse calls) '(agent-shell dashboard))))))

(ert-deftest my-agent-shell-viewport-evil-normal-keybindings ()
  "Viewport view mode keys survive Evil's normal-state keymap.
The package binds them in its major-mode map, but Evil's normal
state takes precedence; the config restores the ones shadowed."
  (require 'agent-shell)
  (with-temp-buffer
    (cl-letf (((symbol-function 'agent-shell-viewport--update-header)
               #'ignore))
      (agent-shell-viewport-view-mode))
    (unless evil-local-mode
      (evil-local-mode 1))
    (evil-normal-state)
    (dolist (binding '(("a" . agent-shell-viewport-reply-again)
                       ("c" . agent-shell-viewport-reply-continue)
                       ("r" . agent-shell-viewport-reply)
                       ("R" . agent-shell-viewport-quote-reply)
                       ("s" . agent-shell-viewport-set-session-mode)
                       ("t" . agent-shell-viewport-set-session-thought-level)
                       ("?" . agent-shell-viewport-help-menu)
                       ("o" . agent-shell-other-buffer)
                       ("+" . agent-shell-markdown-image-scale-increase)
                       ("-" . agent-shell-markdown-image-scale-decrease)
                       ("q" . bury-buffer)))
      (should (eq (key-binding (kbd (car binding)))
                  (cdr binding))))))

(ert-deftest my-package-partial-dir-p-detects-missing-autoloads ()
  "A dir with -pkg.el but no -autoloads.el is partial; others are not."
  (let* ((tmp (make-temp-file "pkg-partial" t))
         (partial (expand-file-name "foo-1.0" tmp))
         (complete (expand-file-name "bar-1.0" tmp))
         (plain (expand-file-name "notpkg" tmp)))
    (unwind-protect
        (progn
          (make-directory partial)
          (write-region "" nil (expand-file-name "foo-pkg.el" partial))
          (make-directory complete)
          (write-region "" nil (expand-file-name "bar-pkg.el" complete))
          (write-region "" nil (expand-file-name "bar-autoloads.el" complete))
          (make-directory plain)
          (should (my-package-partial-dir-p partial))
          (should-not (my-package-partial-dir-p complete))
          (should-not (my-package-partial-dir-p plain)))
      (delete-directory tmp t))))

(ert-deftest my-package-clean-partials-removes-only-partials ()
  "Cleaning removes partial package dirs and keeps complete ones."
  (let* ((tmp (make-temp-file "pkg-clean" t))
         (package-user-dir tmp))
    (unwind-protect
        (progn
          (make-directory (expand-file-name "foo-1.0" tmp))
          (write-region "" nil (expand-file-name "foo-1.0/foo-pkg.el" tmp))
          (make-directory (expand-file-name "bar-1.0" tmp))
          (write-region "" nil (expand-file-name "bar-1.0/bar-pkg.el" tmp))
          (write-region "" nil (expand-file-name "bar-1.0/bar-autoloads.el" tmp))
          (my-package-clean-partials)
          (should-not (file-directory-p (expand-file-name "foo-1.0" tmp)))
          (should (file-directory-p (expand-file-name "bar-1.0" tmp))))
      (delete-directory tmp t))))

(ert-deftest my-package-clean-partials-noop-when-dir-missing ()
  "Cleaning is a no-op (no error) when `package-user-dir' is absent.
Regression: a fresh checkout has no elpa/ dir yet; `directory-files'
on it would signal \"Opening directory\" and abort init."
  (let* ((tmp (make-temp-file "pkg-missing" t))
         (package-user-dir (expand-file-name "no-such-elpa" tmp)))
    (unwind-protect
        (progn
          (should-not (file-directory-p package-user-dir))
          (my-package-clean-partials))
      (delete-directory tmp t))))

(ert-deftest require-package-retries-after-cleaning-partial ()
  "A failed install is cleaned up and retried, then succeeds."
  (let* ((tmp (make-temp-file "pkg-retry" t))
         (package-user-dir tmp)
         (package-archive-contents '((foo . nil)))
         (calls 0))
    (unwind-protect
        (cl-letf (((symbol-function 'package-installed-p)
                   (lambda (&rest _) nil))
                  ((symbol-function 'package-install)
                   (lambda (_pkg)
                     (setq calls (1+ calls))
                     (make-directory (expand-file-name "foo-1.0" tmp))
                     (write-region "" nil
                                   (expand-file-name "foo-1.0/foo-pkg.el" tmp))
                     (if (= calls 1)
                         (error "simulated truncated download")
                       (write-region
                        "" nil
                        (expand-file-name "foo-1.0/foo-autoloads.el" tmp))))))
          (require-package 'foo)
          (should (= calls 2))
          (should (file-exists-p
                   (expand-file-name "foo-1.0/foo-autoloads.el" tmp))))
      (delete-directory tmp t))))

(ert-deftest require-package-signals-and-cleans-after-persistent-failure ()
  "After three failed attempts it signals and leaves no partial dir."
  (let* ((tmp (make-temp-file "pkg-fail" t))
         (package-user-dir tmp)
         (package-archive-contents '((foo . nil)))
         (calls 0))
    (unwind-protect
        (cl-letf (((symbol-function 'package-installed-p)
                   (lambda (&rest _) nil))
                  ((symbol-function 'package-install)
                   (lambda (_pkg)
                     (setq calls (1+ calls))
                     (make-directory (expand-file-name "foo-1.0" tmp))
                     (write-region "" nil
                                   (expand-file-name "foo-1.0/foo-pkg.el" tmp))
                     (error "simulated persistent failure"))))
          (should-error (require-package 'foo))
          (should (= calls 3))
          (should-not (file-directory-p (expand-file-name "foo-1.0" tmp))))
      (delete-directory tmp t))))

(defun my-package-quickstart-test-write-both ()
  "Write both quickstart files, mirroring a successful refresh."
  (write-region "" nil package-quickstart-file)
  (write-region "" nil (concat package-quickstart-file "c")))

(ert-deftest my-package-quickstart-ensure-creates-missing-file-once ()
  "A missing compiled quickstart file is created exactly once; flag ends up t."
  (let* ((tmp (make-temp-file "pkg-qs" t))
         (package-user-dir tmp)
         (package-quickstart-file (expand-file-name "package-quickstart.el" tmp))
         (refreshes 0)
         (my-win64-p nil)
         (my-cygwin-p nil)
         (my-package-quickstart-ensured nil)
         (package-quickstart nil))
    (unwind-protect
        (cl-letf (((symbol-function 'package-quickstart-refresh)
                   (lambda (&rest _)
                     (setq refreshes (1+ refreshes))
                     (my-package-quickstart-test-write-both))))
          (my-package-quickstart-ensure)
          (should (eq package-quickstart t))
          (should (= refreshes 1))
          (should (file-exists-p package-quickstart-file))
          (should (file-exists-p (concat package-quickstart-file "c")))
          (delete-file package-quickstart-file)
          (delete-file (concat package-quickstart-file "c"))
          (my-package-quickstart-ensure)
          (should (= refreshes 1)))
      (delete-directory tmp t))))

(ert-deftest my-package-quickstart-ensure-noop-when-file-present ()
  "With the compiled file already present, nothing runs."
  (let* ((tmp (make-temp-file "pkg-qs" t))
         (package-user-dir tmp)
         (package-quickstart-file (expand-file-name "package-quickstart.el" tmp))
         (my-win64-p nil)
         (my-cygwin-p nil)
         (my-package-quickstart-ensured nil)
         (package-quickstart nil))
    (unwind-protect
        (cl-letf (((symbol-function 'package-quickstart-refresh)
                   (lambda (&rest _) (error "must not refresh when file exists"))))
          (my-package-quickstart-test-write-both)
          (my-package-quickstart-ensure)
          (should (eq package-quickstart t))
          (should (file-exists-p package-quickstart-file)))
      (delete-directory tmp t))))

(ert-deftest my-package-quickstart-ensure-repairs-source-only-file ()
  "A source-only file (interrupted refresh) is repaired with a refresh."
  (let* ((tmp (make-temp-file "pkg-qs" t))
         (package-user-dir tmp)
         (package-quickstart-file (expand-file-name "package-quickstart.el" tmp))
         (refreshes 0)
         (my-win64-p nil)
         (my-cygwin-p nil)
         (my-package-quickstart-ensured nil)
         (package-quickstart nil))
    (unwind-protect
        (cl-letf (((symbol-function 'package-quickstart-refresh)
                   (lambda (&rest _)
                     (setq refreshes (1+ refreshes))
                     (my-package-quickstart-test-write-both))))
          (write-region "" nil package-quickstart-file)
          (my-package-quickstart-ensure)
          (should (= refreshes 1))
          (should (file-exists-p (concat package-quickstart-file "c")))
          (should my-package-quickstart-ensured))
      (delete-directory tmp t))))

(ert-deftest my-package-quickstart-ensure-skipped-on-windows ()
  "Windows/Cygwin share emacs.d across systems, so quickstart stays off."
  (let ((tmp (make-temp-file "pkg-qs" t))
        (package-quickstart nil)
        (my-package-quickstart-ensured nil)
        (refreshes 0))
    (unwind-protect
        (cl-letf (((symbol-function 'package-quickstart-refresh)
                   (lambda (&rest _) (setq refreshes (1+ refreshes)))))
          (let ((my-win64-p t) (my-cygwin-p nil))
            (my-package-quickstart-ensure))
          (should (eq package-quickstart nil))
          (should (= refreshes 0))
          (should-not my-package-quickstart-ensured))
      (delete-directory tmp t))))

(ert-deftest my-citar-latex-insert-citation-without-prompts ()
  "Citar inserts comma-separated keys in an unadorned \\cite command."
  (require 'latex)
  (require 'citar-latex)
  (with-temp-buffer
    (LaTeX-mode)
    (let ((citar-latex-prompt-for-extra-arguments nil)
          (citar-latex-default-cite-command "cite")
          (citar-latex-prompt-for-cite-style nil))
      (citar-latex-insert-citation '("Knuth1997" "Alice13")))
    (should (equal (buffer-string) "\\cite{Knuth1997,Alice13}"))))

(ert-deftest my-citar-latex-insert-edit-loads-adapter ()
  "The cte entry point loads citar-latex on demand."
  (let ((orig-require (symbol-function 'require))
        requested
        called-with)
    (cl-letf (((symbol-function 'require)
               (lambda (feature &rest args)
                 (if (eq feature 'citar-latex)
                     (setq requested t)
                   (apply orig-require feature args))))
              ((symbol-function 'citar-latex-insert-edit)
               (lambda (&optional arg)
                 (setq called-with arg)
                 'inserted)))
      (should (eq (my-citar-latex-insert-edit 4) 'inserted)))
    (should requested)
    (should (equal called-with 4))))

(ert-deftest my-citar-open-pdf-zathura-starts-viewer ()
  "The external bibliography opener invokes zathura with the target file."
  (let (process-args)
    (cl-letf (((symbol-function 'start-process)
               (lambda (&rest args) (setq process-args args) nil))
              ((symbol-function 'executable-find)
               (lambda (program) (concat "/fake/bin/" program))))
      (my-citar-open-pdf-zathura "/tmp/Knuth1997.pdf"))
    (should (equal process-args
                   '("zathura" "*citar-zathura*"
                     "/fake/bin/zathura" "/tmp/Knuth1997.pdf")))))

(ert-deftest my-citar-existing-paths-filters-missing-notes ()
  "Only existing bibliography, library, or notes paths are retained."
  (let* ((directory (make-temp-file "citar-paths" t))
         (existing (expand-file-name "existing" directory))
         (missing (expand-file-name "missing" directory))
         (missing-notes (expand-file-name "notes/ref/" directory)))
    (unwind-protect
        (progn
          (make-directory existing)
          (should (equal (my-citar-existing-paths
                          (list missing existing missing-notes))
                         (list existing))))
      (delete-directory directory t))))

;; init-ai: gptel 的 MCP 服务器条目 (与 Claude Code 同一套服务)

(ert-deftest my-mcp-servers-matches-claude-code-set ()
  "Provide the five MCP services Claude Code uses on this machine."
  (cl-letf (((symbol-function 'my/context7-key) (lambda () "ctx7-key"))
            ((symbol-function 'my/firecrawl-key) (lambda () nil))
            ((symbol-function 'executable-find)
             (lambda (program &rest _) (concat "/fake/bin/" program))))
    (let* ((entries (my-mcp-servers))
           (names (sort (mapcar #'car entries) #'string<)))
      (should (equal names '("codebase-memory-mcp" "context7" "elate"
                             "firecrawl" "sentry")))
      (should (equal (cdr (assoc "context7" entries))
                     '(:command "/fake/bin/npx"
                       :args ("-y" "@upstash/context7-mcp")
                       :env (:CONTEXT7_API_KEY "ctx7-key")
                       :timeout 60)))
      (should (equal (cdr (assoc "codebase-memory-mcp" entries))
                     '(:command "/fake/bin/codebase-memory-mcp"
                       :timeout 600)))
      (should (equal (cdr (assoc "elate" entries))
                     '(:command "/fake/bin/elate" :args ("mcp")
                       :timeout 300)))
      (should (equal (cdr (assoc "sentry" entries))
                     '(:command "/fake/bin/sentry" :args ("mcp")
                       :timeout 60)))
      (should (equal (cdr (assoc "firecrawl" entries))
                     '(:url "https://mcp.firecrawl.dev/v2/mcp"
                       :token nil :timeout 300)))
      ;; Every entry must override mcp.el's request deadline: a timed-out
      ;; tool call neither succeeds nor reports, so gptel waits forever.
      (dolist (entry entries)
        (should (integerp (plist-get (cdr entry) :timeout)))))))

(ert-deftest my-mcp-servers-omits-context7-without-key ()
  "A missing Context7 key drops only the context7 entry."
  (cl-letf (((symbol-function 'my/context7-key) (lambda () nil))
            ((symbol-function 'my/firecrawl-key) (lambda () nil))
            ((symbol-function 'executable-find)
             (lambda (program &rest _) (concat "/fake/bin/" program))))
    (let ((entries (my-mcp-servers)))
      (should-not (assoc "context7" entries))
      (should (= (length entries) 4)))))

(ert-deftest my-context7-key-nil-without-script ()
  "Without the helper script, no Context7 key is resolved."
  (cl-letf (((symbol-function 'file-executable-p) (lambda (_) nil)))
    (should-not (my/context7-key))))

(ert-deftest my-context7-key-nil-when-script-cannot-exec ()
  "A helper that cannot be executed supplies no key.
Stubbing a primitive can trigger native-compiler trampoline
installation, which itself runs `call-process' and
`file-executable-p', so both stubs delegate non-helper calls."
  (let ((real-call-process (symbol-function 'call-process)))
    (cl-letf (((symbol-function 'file-executable-p) (lambda (_) t))
              ((symbol-function 'call-process)
               (lambda (program infile dest display &rest args)
                 (if (string-suffix-p "context7-api-key" program)
                     (signal 'file-missing (list "Doing vfork" "ENOENT"))
                   (apply real-call-process program infile dest display args)))))
      (should-not (my/context7-key)))))

(ert-deftest my-mcp-servers-survives-unrunnable-helper ()
  "A helper that cannot be executed drops only its own server."
  (let ((real-call-process (symbol-function 'call-process)))
    (cl-letf (((symbol-function 'file-executable-p) (lambda (_) t))
              ((symbol-function 'call-process)
               (lambda (program infile dest display &rest args)
                 (if (string-suffix-p "-api-key" program)
                     (signal 'file-missing (list "Doing vfork" "ENOENT"))
                   (apply real-call-process program infile dest display args))))
              ((symbol-function 'executable-find)
               (lambda (program &rest _) (concat "/fake/bin/" program))))
      (let ((names (sort (mapcar #'car (my-mcp-servers)) #'string<)))
        (should (equal names '("codebase-memory-mcp" "elate"
                               "firecrawl" "sentry")))))))

(ert-deftest my/firecrawl-key-nil-when-script-fails ()
  "A helper that exits non-zero must not supply a key.
Its error text must not be mistaken for the token either.  Standard
error must be discarded rather than mixed into the output buffer."
  (let ((real-call-process (symbol-function 'call-process))
        stdout-buffer-p stderr-file)
    (cl-letf (((symbol-function 'file-executable-p) (lambda (_) t))
              ((symbol-function 'call-process)
               (lambda (program infile dest display &rest args)
                 (if (string-suffix-p "firecrawl-api-key" program)
                     (progn
                       (setq stdout-buffer-p (bufferp (car dest))
                             stderr-file (cadr dest))
                       (with-current-buffer (car dest)
                         (insert "systemd-creds: access denied\n"))
                       1)
                   (apply real-call-process program infile dest display args)))))
      (should-not (my/firecrawl-key)))
    (should stdout-buffer-p)
    (should (null stderr-file))))

(ert-deftest my/firecrawl-key-nil-without-script ()
  "Without the helper script, no Firecrawl key is resolved."
  (cl-letf (((symbol-function 'file-executable-p) (lambda (_) nil)))
    (should-not (my/firecrawl-key))))

(ert-deftest my-firecrawl-mcp-server-uses-installed-key ()
  "An installed key script switches Firecrawl to Bearer auth."
  (let ((real-call-process (symbol-function 'call-process)))
    (cl-letf (((symbol-function 'file-executable-p) (lambda (_) t))
              ((symbol-function 'call-process)
               (lambda (program infile dest display &rest args)
                 (if (string-suffix-p "firecrawl-api-key" program)
                     (progn
                       (with-current-buffer (car dest)
                         (insert "fc-key\n"))
                       0)
                   (apply real-call-process program infile dest display args)))))
      (should (equal (cdr (my-firecrawl-mcp-server))
                     '(:url "https://mcp.firecrawl.dev/v2/mcp"
                       :token "fc-key" :timeout 300))))))

(defmacro my-mcp-test-with-servers (servers &rest body)
  "Run BODY with `mcp-hub-servers' bound to SERVERS, without timers.
`my-gptel-mcp-connect' schedules a recheck with `run-with-timer'.  That
function is replaced by one that creates an inactive timer and records
its delay argument in the variable `recheck-delay', which the test can
assert.  `mcp-hub-get-servers' is replaced by one that reads statuses
from the fresh hash table `mcp-server-connections', which the test fills
through `my-mcp-test-connect'; an unregistered server counts as
stopped, as with mcp-hub's own function.  The mcp.el options the delay
is computed from get fixed values, since mcp.el itself is not loaded
here."
  (declare (indent 1) (debug (form body)))
  `(let ((recheck-delay nil)
         (mcp-server-start-time 60)
         (mcp-server-wait-initial-time 2)
         (mcp-server-connections (make-hash-table :test #'equal))
         (my-gptel-mcp-connect--recheck nil))
     (cl-letf (((symbol-function 'run-with-timer)
                (lambda (seconds &rest _)
                  (setq recheck-delay seconds)
                  (timer-create)))
               ((symbol-function 'mcp-hub-get-servers)
                (lambda ()
                  (mapcar (lambda (server)
                            (list :name (car server)
                                  :status (or (gethash (car server)
                                                       mcp-server-connections)
                                              'stop)))
                          mcp-hub-servers)))
               ((symbol-function 'require)
                (lambda (&rest _) 'mcp-hub))
               (mcp-hub-servers ,servers)
               (my-gptel-mcp-connect-attempted nil))
       ,@body)))

(defun my-mcp-test-connect (name status)
  "Register connection status STATUS for the server NAME."
  (puthash name status mcp-server-connections))

(ert-deftest my-gptel-mcp-connect-skips-without-servers ()
  "The mode hook stays quiet when no server got registered."
  (my-mcp-test-with-servers nil
    (let (called)
      (cl-letf (((symbol-function 'gptel-mcp-connect)
                 (lambda (&rest args) (push args called))))
        (my-gptel-mcp-connect))
      (should-not called)
      (should-not recheck-delay))))

(ert-deftest my-gptel-mcp-connect-passes-registered-names ()
  "The hook connects each registered server in its own call.
One failing server must not keep the others' tools from registering."
  (my-mcp-test-with-servers '(("a" :command "x") ("b" :url "y"))
    (let (called)
      (cl-letf (((symbol-function 'gptel-mcp-connect)
                 (lambda (&rest args) (push (car args) called))))
        (my-gptel-mcp-connect))
      (should (equal (nreverse called) '(("a") ("b"))))
      ;; mcp.el starts a server 1s later, allows `mcp-server-start-time'
      ;; for the handshake and waits `mcp-server-wait-initial-time'
      ;; before listing tools.  The recheck must not run before that.
      (should (= recheck-delay (+ 1 mcp-server-start-time
                                  mcp-server-wait-initial-time 5)))
      (should (timerp my-gptel-mcp-connect--recheck)))))

(ert-deftest my-gptel-mcp-connect-recheck-waits-while-server-starts ()
  "A recheck that runs while a server is starting reschedules.
mcp.el starts servers from an idle timer, which a busy Emacs can
delay past the fixed recheck delay.  The attempt must stay open
until the server connects or fails."
  (my-mcp-test-with-servers '(("a" :command "x"))
    (let ((calls 0))
      (cl-letf (((symbol-function 'gptel-mcp-connect)
                 (lambda (&rest _) (cl-incf calls))))
        (my-gptel-mcp-connect)
        (should (= calls 1))
        (my-mcp-test-connect "a" 'init)
        (my-gptel-mcp-connect--recheck)
        (should my-gptel-mcp-connect-attempted)
        (should (timerp my-gptel-mcp-connect--recheck))
        (should (= recheck-delay
                   (+ 1 mcp-server-start-time
                      mcp-server-wait-initial-time 5)))
        ;; The next gptel buffer must still wait while it starts.
        (my-gptel-mcp-connect)
        (should (= calls 1))
        ;; Once it settles as failed, a recheck allows the next retry.
        (my-mcp-test-connect "a" 'stop)
        (my-gptel-mcp-connect--recheck)
        (should-not my-gptel-mcp-connect-attempted)
        (my-gptel-mcp-connect)
        (should (= calls 2))))))

(ert-deftest my-gptel-mcp-connect-recheck-recovers-from-status-error ()
  "A status lookup error must not leave retries disabled forever.
The recheck reports the error and clears `my-gptel-mcp-connect-attempted'
so the next gptel buffer tries again."
  (my-mcp-test-with-servers '(("a" :command "x"))
    (let (captured errored)
      (cl-letf (((symbol-function 'mcp-hub-get-servers)
                 (lambda () (error "status unavailable")))
                ((symbol-function 'message)
                 (lambda (fmt &rest args)
                   (setq captured (apply #'format fmt args)))))
        (setq my-gptel-mcp-connect-attempted t)
        (condition-case err
            (my-gptel-mcp-connect--recheck)
          (error (setq errored err)))
        (should-not errored)
        (should-not my-gptel-mcp-connect-attempted)
        (should-not my-gptel-mcp-connect--recheck))
      (should (string-match-p "status unavailable" (or captured ""))))))

(ert-deftest my-gptel-mcp-connect-does-not-retry-before-recheck ()
  "A second gptel buffer must not restart the servers right away.
Each attempt on a failing server spawns another failing process, so
the mode hook waits for the recheck."
  (my-mcp-test-with-servers '(("a" :command "x"))
    (let ((calls 0))
      (cl-letf (((symbol-function 'gptel-mcp-connect)
                 (lambda (&rest _) (cl-incf calls))))
        (my-gptel-mcp-connect)
        (my-gptel-mcp-connect))
      (should (= calls 1))
      (should my-gptel-mcp-connect-attempted))))

(ert-deftest my-gptel-mcp-connect-recheck-retries-failed-server ()
  "After the recheck, a server that is not connected is tried again.
A first attempt can fail for a temporary reason: `npx' is not on
`exec-path' yet, or mcp.el started the server so late that the
handshake timed out.  The next buffer must start it again."
  (my-mcp-test-with-servers '(("a" :command "x") ("b" :url "y"))
    (let ((calls 0))
      (cl-letf (((symbol-function 'gptel-mcp-connect)
                 (lambda (&rest _) (cl-incf calls))))
        (my-gptel-mcp-connect)
        (should (= calls 2))
        (my-gptel-mcp-connect)             ;still waiting for the recheck
        (should (= calls 2))
        ;; The servers have settled: one connected, one failed.
        (my-mcp-test-connect "a" 'connected)
        (my-mcp-test-connect "b" 'stop)
        (my-gptel-mcp-connect--recheck)
        (should-not my-gptel-mcp-connect-attempted)
        (my-gptel-mcp-connect)
        (should (= calls 4))))))

(ert-deftest my-gptel-mcp-connect-recheck-keeps-session-when-connected ()
  "Once every server is connected there is nothing left to retry.
The next gptel buffer must not start the servers again."
  (my-mcp-test-with-servers '(("a" :command "x") ("b" :url "y"))
    (let ((calls 0))
      (cl-letf (((symbol-function 'gptel-mcp-connect)
                 (lambda (&rest _) (cl-incf calls))))
        (my-gptel-mcp-connect)
        (my-mcp-test-connect "a" 'connected)
        (my-mcp-test-connect "b" 'connected)
        (my-gptel-mcp-connect--recheck)
        (should my-gptel-mcp-connect-attempted)
        (should-not my-gptel-mcp-connect--recheck)
        (my-gptel-mcp-connect)
        (should (= calls 2))))))

(ert-deftest my-gptel-mcp-connected-p-treats-missing-connection-as-failed ()
  "A registered server that never started counts as not connected.
With no server registered there is nothing outstanding."
  (my-mcp-test-with-servers '(("a" :command "x") ("b" :url "y"))
    (my-mcp-test-connect "a" 'connected)
    (should-not (my-gptel-mcp-connected-p))
    (my-mcp-test-connect "b" 'connected)
    (should (my-gptel-mcp-connected-p)))
  (my-mcp-test-with-servers nil
    (should (my-gptel-mcp-connected-p))))

(ert-deftest my-gptel-mcp-connect-interactive-cancels-recheck ()
  "Calling the command again cancels the recheck still pending.
Otherwise that recheck could clear the flag of the later attempt."
  (my-mcp-test-with-servers '(("a" :command "x"))
    (let ((old-recheck (timer-create))
          (new-recheck (timer-create))
          (cancelled nil))
      ;; A real timer object, so `timerp' holds; it is never activated.
      (setq my-gptel-mcp-connect--recheck old-recheck)
      (cl-letf (((symbol-function 'gptel-mcp-connect) #'ignore)
                ((symbol-function 'cancel-timer)
                 (lambda (timer) (push timer cancelled) timer))
                ((symbol-function 'run-with-timer)
                 (lambda (&rest _) new-recheck)))
        (call-interactively #'my-gptel-mcp-connect))
      (should (equal cancelled (list old-recheck)))
      (should (eq my-gptel-mcp-connect--recheck new-recheck)))))

(ert-run-tests-batch-and-exit)
