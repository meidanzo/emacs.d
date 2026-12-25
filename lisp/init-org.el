;; -*- coding: utf-8; lexical-binding: t; -*-
;; Copyright (C) 2026 meidanzo <meidanzo@foxmail.com> and others
;; Derived from redguardtoo/emacs.d (GPL-3.0-or-later); modified by meidanzo, 2026.
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Code:

;; `doc-view-current-page' 与 `pdf-view-current-page' 都是宏, 编译期加载
;; doc-view / pdf-macs 才能正确展开 (否则 .elc 会编成函数调用, 运行时对应
;; mode 分支报 invalid-function); 用 byte-compile-current-file 守卫避免
;; 解释加载源码时也加载它们.
;; `org-tempo-setup' 运行时经 my-ensure 懒加载.
(eval-when-compile
  (when (bound-and-true-p byte-compile-current-file)
    (require 'doc-view)
    (require 'pdf-macs)))
(declare-function org-tempo-setup "org-tempo" ())

;; some cool org tricks
;; @see http://emacs.stackexchange.com/questions/13820/inline-verbatim-and-code-with-quotes-in-org-mode

(with-eval-after-load 'org-clock
  ;; Change task state to STARTED when clocking in
  (setq org-clock-in-switch-to-state "STARTED")
  ;; Save clock data and notes in the LOGBOOK drawer
  (setq org-clock-into-drawer t)
  ;; Removes clocked tasks with 0:00 duration
  (setq org-clock-out-remove-zero-time-clocks t)

  ;; Show the clocked-in task - if any - in the header line
  (defun my-show-org-clock-in-header-line ()
    (setq header-line-format '((" " org-mode-line-string " "))))

  (defun my-hide-org-clock-from-header-line ()
    (setq header-line-format nil))

  (add-hook 'org-clock-in-hook 'my-show-org-clock-in-header-line)
  (add-hook 'org-clock-out-hook 'my-hide-org-clock-from-header-line)
  (add-hook 'org-clock-cancel-hook 'my-hide-org-clock-from-header-line)

  (define-key org-clock-mode-line-map [header-line mouse-2] 'org-clock-goto)
  (define-key org-clock-mode-line-map [header-line mouse-1] 'org-clock-menu))

;; {{ org2nikola set up
(setq org2nikola-output-root-directory "~/.config/nikola")
;; }}

;; {{ @see http://orgmode.org/worg/org-contrib/org-mime.html
(with-eval-after-load 'org-mime
  (setq org-mime-export-options '(:section-numbers nil :with-author nil :with-toc nil))
  (defun org-mime-html-hook-setup ()
    (org-mime-change-element-style "pre"
                                   "color:#E6E1DC; background-color:#232323; padding:0.5em;")
    (org-mime-change-element-style "blockquote"
                                   "border-left: 2px solid gray; padding-left: 4px;"))
  (add-hook 'org-mime-html-hook 'org-mime-html-hook-setup))
;; }}

(defun org-mode-hook-setup ()
  "Set up `org-mode'."
  (unless (my-buffer-file-temp-p)
    (setq-local evil-auto-indent nil)

    ;; org-mime setup, run this command in org-file, than yank in `message-mode'
    (local-set-key (kbd "C-c M-o") 'org-mime-org-buffer-htmlize)

    ;; don't spell check double words
    (setq-local wucuo-flyspell-check-doublon nil)

    ;; create updated table of contents of org file
    ;; @see https://github.com/snosov1/toc-org
    (toc-org-enable)

    ;; default `org-indent-line' inserts extra spaces at the beginning of lines
    (setq-local indent-line-function 'indent-relative)

    ;; display wrapped lines instead of truncated lines
    (setq-local truncate-lines nil)
    (setq-local word-wrap t)))
(add-hook 'org-mode-hook 'org-mode-hook-setup)

(defvar my-pdf-view-from-history nil
  "PDF view FROM history as a list of PDF path and page strings.")

(defvar my-pdf-view-to-history nil
  "PDF view TO history as a list of PDF path and page strings.")

(with-eval-after-load 'org
  (my-ensure 'imenu) ; set up org imenu function
  ;; {{
  (defvar my-org-src--saved-temp-window-config nil
    "Window layout before edit special element.")
  (defun my-org-edit-special (&optional arg)
    "Save current window layout before `org-edit' buffer is open.
ARG is ignored."
    (ignore arg)
    (unless my-org-src--saved-temp-window-config
      (setq my-org-src--saved-temp-window-config
            (current-window-configuration))))

  (defun my-org-edit-src-exit ()
    "Restore the window layout that was saved before `org-edit-special' is called."
    (when my-org-src--saved-temp-window-config
      (set-window-configuration my-org-src--saved-temp-window-config)
      (setq my-org-src--saved-temp-window-config nil)))


  ;; org 9.3 do not restore windows layout when editing special element
  (advice-add 'org-edit-special :before 'my-org-edit-special)
  (advice-add 'org-edit-src-exit :after 'my-org-edit-src-exit)
  ;; }}

  ;; for `org-latex-preview', cli tool dvisvgm is required.
  (setq org-preview-latex-default-process 'dvisvgm) ; dvi => svg
  ;; (setq org-latex-preview-auto-mode t) ; may hang GUI emacs
  (plist-put org-format-latex-options :scale 2.0) ; adjust svg image in `org-latex-preview'

  (my-ensure 'org-clock)

  ;; org-re-reveal requires org 8.3
  (my-ensure 'org-re-reveal)

  ;; odt export
  (push 'odt org-export-backends)

  ;; markdown export
  (my-ensure 'ox-md)
  (add-to-list 'org-export-backends 'md)

  ;; {{ org pdf link
  (defun my-org-docview-open-hack (orig-func &rest args)
    (ignore orig-func)
    (let ((link (car args)) path page pdf-from-page)
      (string-match "\\(.*?\\)\\(?:::\\([0-9]+\\)\\)?$" link)
      (setq path (match-string 1 link))
      (setq page (and (match-beginning 2)
                      (string-to-number (match-string 2 link))))

      ;; record FROM
      (my-focus-on-pdf-window-then-back
       (lambda (pdf-file)
         (when (and page (string= (file-name-base pdf-file) (file-name-base path)))
           ;; select pdf-window
           (when (and (memq major-mode '(doc-view-mode pdf-view-mode))
                      (setq pdf-from-page
                            (if (eq major-mode 'pdf-view-mode)
                                (pdf-view-current-page)
                              (doc-view-current-page)))
                      (> (abs (- page pdf-from-page)) 2))
             (my-push-if-uniq (format "%s:::%s" pdf-file pdf-from-page) my-pdf-view-from-history)))))
      ;; open pdf file
      (org-open-file path 1)
      (when page
        ;; record TO
        (my-push-if-uniq (format "%s:::%s" path page) my-pdf-view-to-history)
        ;; goto page
        (my-pdf-view-goto-page page))))
  (advice-add 'org-docview-open :around #'my-org-docview-open-hack)
  ;; }}

  (defun my-org-publish-hack (orig-func &rest args)
    "Stop running `major-mode' hook when `org-publish'."
    (let* ((my-load-user-customized-major-mode-hook nil))
      (apply orig-func args)))
  (advice-add 'org-publish :around #'my-org-publish-hack)

  ;; {{ convert from odt to other format (doc, pdf, ...)
  (defun my-setup-odt-org-convert-process ()
    (interactive)
    (let* ((cmd "/Applications/LibreOffice.app/Contents/MacOS/soffice"))
      (when (and my-macos-p (file-exists-p cmd))
        ;; org v8
        (setq org-odt-convert-processes
              '(("LibreOffice" "/Applications/LibreOffice.app/Contents/MacOS/soffice --headless --convert-to %f%x --outdir %d %i"))))))
  (my-setup-odt-org-convert-process)
  ;; }}

  (defun my-org-refile-hack (orig-func &rest args)
    "When `org-refile' scans org files, skip user's own code in `org-mode-hook'."
    (let* ((my-force-buffer-file-temp-p t))
      (apply orig-func args)))
  (advice-add 'org-refile :around #'my-org-refile-hack)

  ;; {{ export org-mode in Chinese into PDF
  ;; @see http://freizl.github.io/posts/tech/2012-04-06-export-orgmode-file-in-Chinese.html
  ;; and you need install texlive-xetex on different platforms
  ;; To install texlive-xetex:
  ;;    `sudo USE="cjk" emerge texlive-xetex` on Gentoo Linux
  (setq org-latex-pdf-process
        '("xelatex -shell-escape -file-line-error -halt-on-error -interaction=nonstopmode -output-directory=%o %f"
          "xelatex -shell-escape -file-line-error -halt-on-error -interaction=nonstopmode -output-directory=%o %f"
          "xelatex -shell-escape -file-line-error -halt-on-error -interaction=nonstopmode -output-directory=%o %f")) ;; org v8
  ;; }}

  ;; {{ org-babel
  (org-babel-do-load-languages
   'org-babel-load-languages
   `((emacs-lisp . t)
     (julia . t)
     (python . t)
     (C . t)
     (lisp . t)
     (latex . t)
     (shell . t)
     (lua . t)
     (js . t)
     (makefile . t)
     (sql . t)
     (sqlite . t)
     ,@(when  (and (or my-linux-p my-wsl-p) (executable-find "jupyter"))
         '((jupyter . t)))))

  ;; disable prompt when executing code block in org mode
  (setq org-confirm-babel-evaluate nil)
  ;; }}

  (when (my-dir-check-p "~/Documents/usernote/" t)
    (setq org-directory "~/Documents/usernote/"))

  ;; misc
  ;; Org 9.8 (Emacs 31) 改名 `org-edit-src-content-indentation' ->
  ;; `org-src-content-indentation'; Emacs 30 自带的 Org 9.7 只有旧名.
  (if (boundp 'org-src-content-indentation)
      (setq org-src-content-indentation 0)
    (with-no-warnings
      (setq org-edit-src-content-indentation 0)))
  (setq org-log-done 'time
        org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-edit-timestamp-down-means-later t
        org-agenda-start-on-weekday nil ; start on the current day
        org-agenda-include-diary t
        org-agenda-window-setup 'current-window
        org-fast-tag-selection-single-key 'expert
        org-export-kill-product-buffer-when-displayed t
        org-startup-indented t ;; 按层级自动缩进
        org-ellipsis " ▾" ;; 设置 Org 标题折叠时显示的符号
        org-hide-emphasis-markers t ;; 隐藏 *bold* /italic/ 等标记符号.
                                    ;; 对表格/链接里的强调可能显示异常,若发现渲染错乱可临时
                                    ;; M-x org-toggle-link-display 排查
                                    ;; = / ~ 的配色改为下方 org-faces 的 face 定制；
                                    ;; 其余 * / _ + 用 Org 默认 emphasis-alist 即可
        ;; {{ org 8.2.6 has some performance issue. Here is the workaround.
        ;; @see http://punchagan.muse-amuse.in/posts/how-i-learnt-to-use-emacs-profiler.html
        org-agenda-inhibit-startup t       ;; ~50x speedup
        org-agenda-use-tag-inheritance nil ;; 3-4x speedup
        ;; }}
        ;; org v8
        org-odt-preferred-output-format "doc"
        org-tags-column 80

        ;; Refile targets include this file and any file contributing to the agenda - up to 5 levels deep
        org-refile-targets '((nil :maxlevel . 5) (org-agenda-files :maxlevel . 5))
        org-refile-use-outline-path 'file
        org-outline-path-complete-in-steps nil
        org-todo-keywords (quote ((sequence "TODO(t)" "STARTED(s)" "|" "DONE(d!/!)")
                                  (sequence "WAITING(w@/!)" "SOMEDAY(S)" "PROJECT(P@)" "|" "CANCELLED(c@/!)")))
        org-imenu-depth 5))

(with-eval-after-load 'org-indent
  ;; 缩进模式下标题也缩进(默认只有正文缩进)
  (setq-default org-indent-indentation-per-level 2))

;; 自定义 Org 等宽、代码、折叠符的颜色
;; 使用 face-override-spec 覆盖主题和 Custom 的 Face spec
(with-eval-after-load 'org-faces
  ;; Org emphasis faces
  (face-spec-set 'org-verbatim '((t :foreground "#00BFFF")) 'face-override-spec) ; 等宽
  (face-spec-set 'org-code '((t :foreground "green")) 'face-override-spec)   ; 代码
  ;; Org folding indicator
  (face-spec-set 'org-ellipsis
                 '((t :foreground "#51afef"
                      :underline nil
                      :weight normal))
                 'face-override-spec))

;; executing sage in org babel
(with-eval-after-load 'ob-sagemath
  ;; Ob-sagemath supports only evaluating with a session.
  (setq org-babel-default-header-args:sage '((:session . t)
                                             (:results . "drawer")))
  (setq sage-shell:input-history-cache-file "~/data/sage_history")
  (add-hook 'sage-shell-after-prompt-hook #'sage-shell-view-mode))


;; {{
;; org文件快速添加代码快
;; my-org-tempo-setting函数改编自 https://gitee.com/mickey991/emacs-config.git
;; Original source:
;;   https://gitee.com/mickey991/emacs-config.git
;; Copyright (c) 2023 金色飞贼 (小米)
;; Licensed under the MIT License
(defun my-org-tempo-setting ()
  "Load `org-tempo' and install custom structure templates."
  (interactive)
  (my-ensure 'org-tempo)    ; 加载 org-tempo，激活 <el 等 tempo 触发器
  (setq org-structure-template-alist  ; 用 org-tempo 快速插入代码块
        '(("el" . "src elisp")
          ("la" . "src latex")
          ("sh" . "src shell")
          ("sc" . "src c")
          ("sp" . "src cpp")
          ("a"  . "export ascii")
          ("c"  . "center")
          ("C"  . "comment")
          ("e"  . "example")
          ("E"  . "export")
          ("h"  . "export html")
          ("l"  . "export latex")
          ("q"  . "quote")
          ("sr" . "src")
          ("v"  . "verse")))
  (org-tempo-setup))

(add-hook 'org-mode-hook #'my-org-tempo-setting t)
;; }}
(provide 'init-org)
;;; init-org.el ends here
