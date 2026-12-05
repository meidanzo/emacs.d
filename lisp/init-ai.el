;;; init-ai.el --- AI setup  -*- lexical-binding: t -*-
;; Derived from redguardtoo/emacs.d (GPL-3.0-or-later).
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Code:

(defun my-gptel-mode-setup ()
  "Setup of gptel."
  ;; Auto-scroll responses.
  (setq-local window-point-insertion-type t)
  ;; Wrap lines.
  (visual-line-mode 1))

(use-package gptel
  :bind
  (("C-c RET" . gptel-send))

  :custom
  (gptel-default-mode 'org-mode)
  (gptel-include-reasoning nil)
  (gptel-use-tools t)

  :hook
  (gptel-mode . my-gptel-mode-setup)

  :config
  (when my-emacs30-p (require 'macher))
  (dolist (p '((english . "Translate the following to English")
               (chinese . "Translate the following to Chinese:")
               (mathematician . "I want you to act as a mathematician. I will type mathematical expressions and you will respond with the result of calculating the expressions. Use latex notation inside \\( and \\) when appropriate. When I need to tell you something in English, I'll do it by putting the text inside curly braces {like this}.")
               (rewrite-tech-english . "You are a professional English writer. Please rewrite in professional technical English.")
               (snippet . "You are a multilingual software engineer. Based on the user's request, generate clean, idiomatic code in the specified language, and briefly explain how it works.")
               (typo . "Fix typos, grammar and style of the following:")))
    (add-to-list 'gptel-directives p)))

(when my-emacs30-p
  (use-package macher
    :after gptel
    :custom
    ;; The org UI has structured conversations and nice content folding.
    (macher-action-buffer-ui 'org)

    :config
    ;; Recommended - register macher tools and presets with gptel.
    (macher-install)

    ;; Recommended - enable macher infrastructure for tools/prompts in
    ;; any buffer.  (Actions and presets will still work without this.)
    (macher-enable)))

(defun my-gptel-add-project-context ()
  "Add the current Git project as context."
  (interactive)
  (my-ensure 'gptel)
  (let ((project-root (locate-dominating-file default-directory ".git")))
    (when project-root
      (gptel-add-file project-root)
      (message "Project context added to GPTel session."))))

(with-eval-after-load 'agent-shell
  ;; (setq agent-shell-transcript-file-path-function
  ;;       (lambda (subdir)
  ;;         (let* ((cache-dir "~/.cache/agent-shell/"))
  ;;           (unless (file-exists-p cache-dir) (make-directory cache-dir))
  ;;           (expand-file-name subdir))))

  (defun my-deepseek-harness-make-agent-config ()
    "为 DeepSeek Harness 创建 agent-shell 配置。"
    (agent-shell-make-agent-config
     :identifier 'deepseek-harness
     :mode-line-name "DeepSeek"
     :buffer-name "DeepSeek"
     :shell-prompt "DS> "
     :shell-prompt-regexp "DS> "
     :client-maker (lambda (buffer)
                     (agent-shell--make-acp-client
                      :command "npx"
                      :command-params '("@deepseek-ai/dsh" "--profile" "acp")
                      :context-buffer buffer))
     :needs-authentication nil
     :install-instructions "Make sure CLI 'npx @deepseek-ai/dsh --profile acp' works!"))

  ;; 只列出 CLI 已安装的代理, 免得选择器里全是装不上的条目.
  ;; 函数形式为包官方支持: 每次访问都会调用, 动态继承上游默认列表.
  ;; 若过滤后为空(PATH 尚未就绪, 如 exec-path-from-shell 未跑), 回退到
  ;; 未过滤的完整列表, 避免选择器无代理可选.
  (setq agent-shell-agent-configs
        (lambda ()
          (let ((makers
                 (delq nil
                       (cons (when (fboundp 'my-deepseek-harness-make-agent-config)
                               #'my-deepseek-harness-make-agent-config)
                             (agent-shell-default-agent-config-makers)))))
            (or (seq-filter
                 (lambda (maker)
                   (when-let* ((config (ignore-errors (funcall maker)))
                               (client-maker (map-elt config :client-maker))
                               (client (ignore-errors
                                         (funcall client-maker (current-buffer))))
                               (command (map-elt client :command)))
                     (executable-find command)))
                 makers)
                ;; PATH 尚未导入(如 exec-path-from-shell 未跑)时别把列表清空
                makers)))))

(require 'auth-source)

;; Only use encrypted authinfo.
(setq auth-sources
      '("~/.authinfo.gpg"))

(with-eval-after-load 'gptel
  (defvar my-litellm-key-cache nil)

  (defun my-litellm-key ()
    "Read the LiteLLM master key through systemd-creds."
    (or my-litellm-key-cache
        (let ((key (string-trim
                    (shell-command-to-string
                     (expand-file-name "~/.local/bin/litellm-master-key")))))
          (unless (string-empty-p key)
            (setq my-litellm-key-cache key)))))

  (defun my-litellm-models ()
    "Read the tested OpenAI-compatible model aliases."
    (let ((file (expand-file-name "~/.config/litellm/gptel-models.txt")))
      (when (file-readable-p file)
        (with-temp-buffer
          (insert-file-contents file)
          (mapcar #'intern
                  (split-string (buffer-string) "\n" t))))))

  (setq gptel-backend
        (gptel-make-openai "LiteLLM"
          :host "127.0.0.1:4000"
          :protocol "http"
          :endpoint "/v1/chat/completions"
          :key #'my-litellm-key
          :stream t
          :models (my-litellm-models)))

  (setq gptel-model 'ds-deepseek-flash)

  ;; Context7 MCP: 通过 mcp.el 为 gptel 提供文档查询工具. 密钥由
  ;; ~/.local/bin/context7-api-key 从 systemd-creds 解密, 不写入本仓库.
  (require 'gptel-integrations)

  (defun my/context7-key ()
    "Read the Context7 API key through systemd-creds."
    (string-trim
     (shell-command-to-string
      (expand-file-name "~/.local/bin/context7-api-key"))))

  (defun my-context7-mcp-server ()
    "Return the Context7 server entry for `mcp-hub-servers`."
    (when-let* ((key (my/context7-key))
                ((not (string-empty-p key))))
      (cons "context7"
            (list :command (or (executable-find "npx") "npx")
                  :args '("-y" "@upstash/context7-mcp")
                  :env (list :CONTEXT7_API_KEY key)))))

  (with-eval-after-load 'mcp-hub
    (when-let* ((server (my-context7-mcp-server)))
      (add-to-list 'mcp-hub-servers server)))

  (defun my-gptel-mcp-connect ()
    "Connect gptel to the Context7 MCP server."
    (when (and (fboundp 'gptel-mcp-connect)
               (locate-library "mcp-hub")
               (my-context7-mcp-server))
      (gptel-mcp-connect '("context7"))))

  (add-hook 'gptel-mode-hook #'my-gptel-mcp-connect))

;;; agent-shell: LiteLLM (migrated from ~/.custom.el)
;; 复用已有的 LiteLLM 客户端包装脚本: Claude Code 走 ltclaude, Codex 走 ltcodex,
;; OpenCode 走 ltopencode-acp, Oh-My-Pi (omp) 走 ltomp; 各 wrapper 负责注入
;; LiteLLM master key 与模型目录. 终端下开 xterm 鼠标, 便于点击状态栏切换模型.
(unless (display-graphic-p)
  (xterm-mouse-mode 1))

(with-eval-after-load 'agent-shell
  ;;获得 compose/viewport 混合体验
  (setq agent-shell-prefer-viewport-interaction t)
  ;; 修复终端下表格边框折返问题: GUI 用 unicode 边框, 终端用 ASCII.
  (setq agent-shell-markdown-table-use-unicode-borders
        (and (display-graphic-p) t))
  ;; 显示成本
  (setopt agent-shell-show-cost-indicator t)
  ;;@ 补全
  (setq agent-shell-file-completion-enabled t)
  (setq agent-shell-command-completion-enabled t)
  ;; 启动日志记录
  (setq acp-logging-enabled t)
  ;; 在头部和会话选择中显示会话 ID
  ;; (setq agent-shell-show-session-id t)
  ;; 分叉并显示历史记录
  (setopt agent-shell-session-fork-restore-history t)
  ;; 设置首选代理
  ;; (setq agent-shell-new-shell-config (agent-shell-anthropic-make-claude-code-config))
  ;; 每次启动都弹出一个会话选择器
  ;; new:  永远新建会话，不弹选择
  ;; latest: 永远恢复最近一次会话，不弹选择
  (setq agent-shell-session-strategy 'prompt)
  ;; 恢复会话回放历史
  ;; minimal: 只显示会话标题, 走 session/resume, 最快
  ;; last / first-last: 回放最后一轮 / 首末两轮, 中间显示 truncated history 分隔
  ;; full: 走 session/load 回放全部对话
  (setq agent-shell-session-restore-verbosity  'full)
  ;; 保留选择器，但默认预选 Claude
  ;; (setq agent-shell-preferred-agent-config '(preselect . claude-code))
  ;; 在 agent 回合结束时显示用量信息
  (setq agent-shell-show-usage-at-turn-end t)
  ;; 设置codex推理努力
  (setopt agent-shell-openai-default-config-options
          '(("reasoning_effort" . "max")))
  ;; Claude Code -> ltclaude
  (setq agent-shell-anthropic-authentication
        (agent-shell-anthropic-make-authentication :login t))
  (setq agent-shell-anthropic-claude-environment
        (agent-shell-make-environment-variables
         "ANTHROPIC_API_KEY" ""
         ;; 让 adapter 的内层 CLI 走 ltclaude.
         "CLAUDE_CODE_EXECUTABLE" (expand-file-name "~/.local/bin/ltclaude")
         ;; 让 adapter 初始就报告正确的 LiteLLM 模型; ltclaude 也会设置.
         "ANTHROPIC_MODEL" "ds-deepseek-flash-anthropic"))

  ;; Codex -> ltcodex
  (setq agent-shell-openai-authentication
        (agent-shell-openai-make-authentication :login t))
  (setq agent-shell-openai-codex-environment
        (agent-shell-make-environment-variables
         ;; 让 codex-acp 通过 ltcodex 启动 Codex.
         "CODEX_PATH" (expand-file-name "~/.local/bin/ltcodex")
         ;; 让 adapter 的会话状态与内层 Codex 使用同一个 home.
         "CODEX_HOME" (expand-file-name "~/.config/codex-litellm")
         ;; LiteLLM 不需要 ChatGPT 登录; 防止意外弹浏览器.
         "NO_BROWSER" "1"))

  ;; OpenCode -> ltopencode-acp (LiteLLM config + master key).
  (setq agent-shell-opencode-authentication
        (agent-shell-opencode-make-authentication :none t))
  (setq agent-shell-opencode-acp-command
        (list (expand-file-name "~/.local/bin/ltopencode-acp")))
  (setq agent-shell-opencode-default-model-id "litellm/ds-deepseek-flash")

  ;; Oh-My-Pi (omp) -> ltomp (LiteLLM config + master key).
  ;; ltomp 只透传 "$@" 给 omp, 不补 acp 子命令; 默认命令是 ("omp" "acp"),
  ;; 故这里在 wrapper 之后补上 "acp".
  (setq agent-shell-omp-acp-command
        (list (expand-file-name "~/.local/bin/ltomp") "acp")))

;;; agent-shell dot 文件位置: 按项目名放到 ~/.cache/agent-shell/ 下
;; (如 ~/proj/foo 里 → ~/.cache/agent-shell/foo/screenshots), 替代默认的
;; <项目>/.agent-shell/, 避免把截图/转录等数据写进项目目录.
(with-eval-after-load 'agent-shell
  (defun my/agent-shell-dot-subdir (subdir)
    "Return ~/.cache/agent-shell/<project>/SUBDIR for agent-shell data."
    (expand-file-name
     (file-name-concat "~/.cache/agent-shell"
                       (file-name-nondirectory
                        (directory-file-name (agent-shell-cwd)))
                       subdir)))
  (setq agent-shell-dot-subdir-function #'my/agent-shell-dot-subdir))

;;; agent-shell 键位 (migrated from ~/.custom.el)
;; evil 的 normal/visual 态按键优先于 major-mode map, 会遮蔽包自带的 TAB/r/R/+/-/q
;; 等键; 用 evil-define-key 绑回 evil 状态 map(insert 态本就不被遮蔽, 不动).
;; ", c ..." leader 键只遮蔽明确列出的键(,cc ,cp ,ct), 全局 leader 其余键不受影响.
;; 语义注意: ,c c 在 view=中断、edit=发送; ,c s/C-c C-s 只在 agent-shell 绑定
;; (config-option), viewport 无对应命令; peek/cancel 只有 viewport edit 有.
(with-eval-after-load 'agent-shell
  ;; C-c 键: C-c C-h 原先无绑定, 补帮助菜单(与 viewport edit 的 C-c C-h 对齐);
  ;; C-c C-s 包默认已绑 config-option, 显式固定防上游改动.
  (define-key agent-shell-mode-map (kbd "C-c C-n") #'agent-shell-cycle-session-mode)
  (define-key agent-shell-mode-map (kbd "C-c C-h") #'agent-shell-help-menu)
  (define-key agent-shell-mode-map (kbd "C-c C-s")
              #'agent-shell-set-session-config-option)
  ;; evil normal 态: 恢复被遮蔽的包自带键, 并新增 ", c ..." leader 键.
  (evil-define-key 'normal agent-shell-mode-map
    (kbd "TAB") #'agent-shell-next-item            ; 原被 evil-jump-forward 遮蔽
    "r" #'agent-shell-quote-region                 ; 原被 evil-replace 遮蔽
    (kbd ", c n") #'agent-shell-cycle-session-mode
    (kbd ", c m") #'agent-shell-set-session-mode
    (kbd ", c c") #'agent-shell-interrupt          ; 发送/取消
    (kbd ", c o") #'agent-shell-other-buffer
    (kbd ", c h") #'agent-shell-help-menu
    (kbd ", c v") #'agent-shell-set-session-model
    (kbd ", c t") #'agent-shell-set-session-thought-level
    (kbd ", c s") #'agent-shell-set-session-config-option))

(with-eval-after-load 'agent-shell-viewport
  ;; C-c 键: 绑进 major-mode map(所有 evil 状态生效), 与包默认 C-c C-c/C-c C-o
  ;; 的做法一致. 终端下 C-c C-m 与 C-c RET 是同一事件, 绑上后不再落到全局的
  ;; gptel-send.
  (define-key agent-shell-viewport-edit-mode-map (kbd "C-c C-n")
              #'agent-shell-viewport-cycle-session-mode)
  (define-key agent-shell-viewport-view-mode-map (kbd "C-c C-n")
              #'agent-shell-viewport-cycle-session-mode)
  (define-key agent-shell-viewport-view-mode-map (kbd "C-c C-m")
              #'agent-shell-viewport-set-session-mode)
  (define-key agent-shell-viewport-view-mode-map (kbd "C-c C-h")
              #'agent-shell-viewport-help-menu)
  (define-key agent-shell-viewport-view-mode-map (kbd "C-c C-v")
              #'agent-shell-viewport-set-session-model)
  (define-key agent-shell-viewport-view-mode-map (kbd "C-c C-t")
              #'agent-shell-viewport-set-session-thought-level)
  ;; evil normal/visual 态: 恢复 view 侧被遮蔽的包自带键.
  (evil-define-key '(normal visual) agent-shell-viewport-view-mode-map
    (kbd "TAB") #'agent-shell-viewport-next-item  ; 原被 evil-jump-forward 遮蔽
    "r" #'agent-shell-viewport-reply              ; 有选区时引用进 compose
    "R" #'agent-shell-viewport-quote-reply        ; 原被 evil-enter-replace-state 遮蔽
    "+" #'agent-shell-markdown-image-scale-increase
    "-" #'agent-shell-markdown-image-scale-decrease
    (kbd ", c c") #'agent-shell-viewport-interrupt) ; 中断(遮蔽全局 ,cc 注释复制)
  ;; view 的 ", c ..." leader 键(normal 态)与 q(原被 evil 录制宏遮蔽);
  ;; , c t 遮蔽全局 ,ct(注释 HTML 标签).
  (evil-define-key 'normal agent-shell-viewport-view-mode-map
    (kbd ", c m") #'agent-shell-viewport-set-session-mode
    (kbd ", c n") #'agent-shell-viewport-cycle-session-mode
    (kbd ", c o") #'agent-shell-other-buffer
    (kbd ", c h") #'agent-shell-viewport-help-menu
    (kbd ", c v") #'agent-shell-viewport-set-session-model
    (kbd ", c t") #'agent-shell-viewport-set-session-thought-level
    "q" #'bury-buffer)
  ;; edit 侧的 ", c ..." leader 键(normal 态; ,c c 是发送而非中断).
  (evil-define-key 'normal agent-shell-viewport-edit-mode-map
    (kbd ", c n") #'agent-shell-viewport-cycle-session-mode
    (kbd ", c m") #'agent-shell-viewport-set-session-mode
    (kbd ", c c") #'agent-shell-viewport-compose-send
    (kbd ", c o") #'agent-shell-other-buffer
    (kbd ", c p") #'agent-shell-viewport-compose-peek-last
    (kbd ", c k") #'agent-shell-viewport-compose-cancel
    (kbd ", c h") #'agent-shell-viewport-compose-help-menu
    (kbd ", c v") #'agent-shell-viewport-set-session-model
    (kbd ", c t") #'agent-shell-viewport-set-session-thought-level))

;;; agent-shell completion annotation truncation (migrated from ~/.custom.el)
(defvar my-agent-shell-command-desc-width 60
  "/ 补全注释的最大列宽,超过截断.")

(defun my-agent-shell-shorten-description (desc)
  "把 DESC 压成单行并截到 `my-agent-shell-command-desc-width' 列."
  (let ((desc (string-trim (replace-regexp-in-string "[\r\n]+" " " desc))))
    (truncate-string-to-width desc my-agent-shell-command-desc-width nil nil "…")))

(defun my-agent-shell-truncate-command-annotation (orig-fun &rest args)
  "截短 `agent-shell--command-completion-at-point' 生成的注释."
  (let* ((result (apply orig-fun args))
         (props (nthcdr 3 result))
         (orig-annotation (plist-get props :annotation-function)))
    (when orig-annotation
      (plist-put props :annotation-function
                 (lambda (name)
                   (when-let* ((desc (funcall orig-annotation name)))
                     (concat "  " (my-agent-shell-shorten-description desc))))))
    result))

(with-eval-after-load 'agent-shell-completion
  (advice-add 'agent-shell--command-completion-at-point :around
              #'my-agent-shell-truncate-command-annotation))

(provide 'init-ai)
;;; init-ai.el ends here
