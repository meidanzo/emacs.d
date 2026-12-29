;;; early-init.el ---   -*- lexical-binding: t -*-

;; Copyright (C) 2022 Chen Bin
;;
;; Keywords: keyword1 keyword2
;; Author: Chen Bin <chenbin@gmail.com>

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

;; Modified by meidanzo <meidanzo@foxmail.com>, 2026.
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;;

;;; Code:

;; Debian latex-cjk-common 4.8.5-1 的 site-start 文件
;; (/etc/emacs/site-start.d/50latex-cjk-{common,thai}.el) 引用了 emacsen-common 3.x
;; 已移除的遗留变量 `flavor', 启动时报 "Symbol's value as variable is void: flavor",
;; 且 cjk-enc 未被加载 (CJK LaTeX 编码支持缺失)。
;; early-init.el 先于 site-start 加载, 在此补上定义。
(defvar flavor 'emacs)

(when (or (featurep 'esup-child)
          (fboundp 'profile-dotemacs)
          (daemonp)
          (boundp 'startup-now)
          noninteractive)
  (setq package-enable-at-startup nil))

;; Make user-installed binaries available even when Emacs is started
;; from a desktop environment with a minimal PATH.
(let ((local-bin (expand-file-name "~/.local/bin"))
      (sep (if (characterp path-separator)
               (char-to-string path-separator)
             path-separator)))
  (when (file-directory-p local-bin)
    (add-to-list 'exec-path local-bin)
    (let ((dirs (parse-colon-path (or (getenv "PATH") ""))))
      (unless (member (file-name-as-directory local-bin) dirs)
        (setenv "PATH"
                (mapconcat #'identity
                           (cons local-bin dirs)
                           sep))))))

(defvar my-computer-has-smaller-memory-p nil
  "Installing&Compiling many packages could cost too much memory.")

;; @see https://www.reddit.com/r/emacs/comments/ofhket/further_boost_start_up_time_with_a_simple_tweak/
;; 10% speed up of startup for my configuration
(unless my-computer-has-smaller-memory-p
  (setq gc-cons-percentage 0.6)
  (setq gc-cons-threshold most-positive-fixnum))

;; {{ Character encoding
;; 统一使用 UTF-8 编码
(prefer-coding-system 'utf-8)
(set-default-coding-systems 'utf-8)
;; 新建文件默认使用 UTF-8 Unix 换行符
(setq-default buffer-file-coding-system 'utf-8-unix)
;; }}

(setq read-process-output-max (* 1024 1024)) ;; <=$(cat /proc/sys/fs/pipe-max-size)

;; 加载策略
(setq load-prefer-newer t)   ; 让修改后的 .el 优先于旧的 .elc

;; 显示与交互性能优化
(setq-default bidi-display-reordering t)
(setq-default bidi-paragraph-direction 'left-to-right)
(setq bidi-inhibit-bpa t)
(setq redisplay-skip-fontification-on-input t)           ;; Skip Fontification During Input

(setq inhibit-startup-screen t)

;; no menu bar, toolbar, scroll bar
(setq default-frame-alist
      '((menu-bar-lines . 0)
        (tool-bar-lines . 0)
        (horizontal-scroll-bars)
        (vertical-scroll-bars)))

;; `package-quickstart' stays nil here on purpose: enabling it before
;; init-elpa.el's bulk install makes every `package-install' pay a full
;; `package-quickstart-refresh'.  `my-package-quickstart-ensure' in
;; lisp/init-elpa.el enables it once, after all installs.
(when (fboundp #'neomacs-visual-effects-mode)
  (neomacs-visual-effects-mode -1))

(provide 'early-init)
;;; early-init.el ends here
