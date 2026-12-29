;;; init-ai.el --- AI setup  -*- lexical-binding: t -*-
;; Derived from redguardtoo/emacs.d (GPL-3.0-or-later).
;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Code:

;; `evil-define-key' 是宏: 字节编译时若 evil 未加载, 编译器会把
;; `with-eval-after-load' 体内的调用原样编成函数调用, 运行时报
;; "Invalid function: evil-define-key". 编译期加载 evil 让宏正常展开;
;; 运行时 evil 已由 init-evil 加载, 此处 require 为空操作.
(eval-and-compile (require 'evil))

;; agent-shell 全家桶 (含依赖 shell-maker/acp/bookmark) 运行时懒加载,
;; 编译期符号可见性由 tests/my-byte-compile.el 在编译 lisp/ 前统一 require
;; 提供. 不要改回本文件内 eval-when-compile require: 其 body 在解释加载
;; 源码时也会执行 (只有加载 .elc 才跳过), 会使源码启动立即加载全家桶,
;; after-load 钩子在非 GUI 上下文提前触发, 破坏懒加载语义 (曾使
;; startup-matrix 的 daemon-gui-client-late table-borders 检查回归);
;; 而加 byte-compile-current-file 守卫后, 编译器又会把编译期加载的库标成
;; "might not be defined at runtime", 对每个引用处告警.
;; 包升级删改符号后, 引用处会重新出现编译警告 (tests/bytecompile-baseline
;; 的只减不增棘轮兜底), 便于跟进.

(defun my-gptel-mode-setup ()
  "Setup of gptel."
  ;; Auto-scroll responses.
  (setq-local window-point-insertion-type t)
  ;; Wrap lines.
  (visual-line-mode 1))

(use-package gptel
  :bind
  (("C-c RET" . gptel-send)
   ("C-c g" . gptel-menu))

  :custom
  (gptel-default-mode 'org-mode)
  (gptel-include-reasoning nil)
  (gptel-use-tools t)

  :hook
  (gptel-mode . my-gptel-mode-setup)

  :config
  (dolist (p '((english . "Translate the following to English")
               (chinese . "Translate the following to Chinese:")
               (mathematician . "I want you to act as a mathematician. I will type mathematical expressions and you will respond with the result of calculating the expressions. Use latex notation inside \\( and \\) when appropriate. When I need to tell you something in English, I'll do it by putting the text inside curly braces {like this}.")
               (rewrite-tech-english . "You are a professional English writer. Please rewrite in professional technical English.")
               (snippet . "You are a multilingual software engineer. Based on the user's request, generate clean, idiomatic code in the specified language, and briefly explain how it works.")
               (typo . "Fix typos, grammar and style of the following:")))
    (add-to-list 'gptel-directives p)))

;; gptel 抽屉窗口, 思路来自:
;; https://skyefreeman.com/blog/2026/04/15/how-im-using-llms-with-emacs
;; 未照搬原实现: 改用 side window, 复用已有 buffer/window, 不占用全局 M-RET.
(defun my-gptel-toggle-drawer ()
  "Toggle a bottom side window showing the gptel chat buffer.
Reuse an existing window when the buffer is already visible; create
the session buffer only when it does not exist."
  (interactive)
  (require 'gptel)
  (let* ((name (format "*%s*"
                       (gptel-backend-name (default-value 'gptel-backend))))
         (buffer (or (get-buffer name) (gptel name)))
         (window (get-buffer-window buffer)))
    (cond
     ((eq window (selected-window))
      (delete-window window))
     (window
      (select-window window))
     (t
      (select-window
       (display-buffer buffer
                       '((display-buffer-in-side-window)
                         (side . bottom)
                         (slot . 0)
                         (window-height . 0.3))))))))

;; gptel 键位: 参照 agent-shell 的 ", c ..." evil leader 风格.
;; `C-c g' (所有状态) 与 `, c m' (normal/visual) 打开 `gptel-menu';
;; agent-shell 的 `, c m' 是会话模式设置, 同位置且全局 leader 该键空闲.
;; `, c w' (normal/visual) 开关 gptel 抽屉窗口; 全局 leader 与
;; LaTeX/agent-shell 局部 `, c` 键均未占用 cw.
;; gptel-mode buffer 内 `, c c' 发送(对应 agent-shell viewport edit 的
;; `, c c' compose-send), 绑在 minor mode 的 evil 键映射上, 优先于全局
;; evil-normal-state-map, 只在 gptel-mode 生效, 不遮蔽其他 buffer 的全局
;; `,cc' 注释复制. 全局发送仍由 C-c RET 提供.
;; 这些绑定不放进 gptel 的 `:config': `:bind' 会让 use-package 延迟加载
;; gptel, `:config' 要到首次加载后才会执行; 这里用 minor mode 符号,
;; 无需 gptel 预先加载.
(with-eval-after-load 'init-evil
  (evil-define-key '(normal visual) 'gptel-mode
    (kbd ", c c") #'gptel-send)
  (eval (macroexpand
         '(my-comma-leader-def
           "cm" #'gptel-menu
           "cw" #'my-gptel-toggle-drawer))))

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
  (macher-enable))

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

;; gptel: LiteLLM backend.  Helper defuns sit at top level so the byte
;; compiler records them; only the wiring needs gptel loaded.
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

;; MCP 服务: 通过 mcp.el/mcp-hub 为 gptel 提供工具调用, 与本机 Claude Code
;; (claude mcp list) 同一套:
;; - context7             库/框架文档查询 (stdio, npx)
;; - codebase-memory-mcp  代码结构图谱查询 (stdio, 本地二进制)
;; - elate                Emacs 沙箱交互测试 (stdio; Claude Code 经
;;                        `uvx elate mcp' 启动, 这里直接用 uv-tool 装好的
;;                        `elate' 二进制, 省去 uvx 每次解析环境)
;; - sentry               错误/线上监控 (stdio; `sentry mcp' 即 sentry-cli,
;;                        复用 `sentry auth login' 的登录态, 无需在此配置
;;                        token.  对应 Claude Code 的 plugin:sentry-mcp:sentry,
;;                        其 HTTP 端走 OAuth, mcp.el 无法完成交互授权)
;; - firecrawl            网页抓取/搜索 (远程 Streamable HTTP; OAuth 端点
;;                        同样不可用, 改走 keyless 免费层端点: scrape/search/
;;                        parse 限速可用, 装上 key 脚本后经 Bearer 解锁全量)
;; 每个条目都设 :timeout: mcp.el 把请求期限固定在连接建立时的
;; `jsonrpc-default-request-timeout' (默认 10s, Eglot 加载后 60s), 而
;; `mcp-async-call-tool' 不带超时回调, 期限一到工具调用既不成功也不报错,
;; gptel 只能一直等; 仓库索引、沙箱、抓取这类长任务必须自己放宽.
;; 密钥一律经 systemd-creds 解密的 helper 脚本或 CLI 自身登录态, 不写入本仓库.
;; 条目在 mcp-hub 加载时 (第一次进 gptel buffer) 生成一次, 之后装入或轮换
;; key 脚本要重启 Emacs 才生效.
(defvar mcp-hub-servers)

(defun my--read-credential (script)
  "Return the trimmed output of SCRIPT, or nil when it is unusable.
SCRIPT must be executable and exit with status 0; its standard error
is discarded, so a helper's error text never becomes a secret.  Empty
output, a non-zero exit, or a failure to execute SCRIPT yields nil."
  (when (file-executable-p script)
    (with-temp-buffer
      (when (eq 0 (ignore-errors
                    (call-process script nil (list (current-buffer) nil) nil)))
        (let ((secret (string-trim (buffer-string))))
          (unless (string-empty-p secret) secret))))))

(defun my/context7-key ()
  "Read the Context7 API key through systemd-creds.
Return nil when the helper script is missing, fails, or prints
nothing: an error message must never be passed off as a key."
  (my--read-credential (expand-file-name "~/.local/bin/context7-api-key")))

(defun my-context7-mcp-server ()
  "Return the Context7 server entry for `mcp-hub-servers`."
  (when-let* ((key (my/context7-key)))
    (cons "context7"
          (list :command (or (executable-find "npx") "npx")
                :args '("-y" "@upstash/context7-mcp")
                :env (list :CONTEXT7_API_KEY key)
                :timeout 60))))

(defun my-codebase-memory-mcp-server ()
  "Return the codebase-memory server entry for `mcp-hub-servers`.
`index_repository' can run for minutes on a large repository, which
mcp.el's default request timeout would cut short."
  (cons "codebase-memory-mcp"
        (list :command (or (executable-find "codebase-memory-mcp")
                           "codebase-memory-mcp")
              :timeout 600)))

(defun my-elate-mcp-server ()
  "Return the elate server entry for `mcp-hub-servers`.
Starting a sandbox session or running a scenario outlives mcp.el's
default request timeout."
  (cons "elate"
        (list :command (or (executable-find "elate") "elate")
              :args '("mcp")
              :timeout 300)))

(defun my-sentry-mcp-server ()
  "Return the Sentry server entry for `mcp-hub-servers`.
`sentry mcp' (sentry-cli) serves the Sentry tools over stdio and
refreshes the CLI's stored login itself, so no token is set here."
  (cons "sentry"
        (list :command (or (executable-find "sentry") "sentry")
              :args '("mcp")
              :timeout 60)))

(defun my/firecrawl-key ()
  "Read the Firecrawl API key through systemd-creds, when installed.
Return nil when ~/.local/bin/firecrawl-api-key is missing, fails, or
yields no key; `my-firecrawl-mcp-server' then stays on the keyless
tier."
  (my--read-credential (expand-file-name "~/.local/bin/firecrawl-api-key")))

(defun my-firecrawl-mcp-server ()
  "Return the Firecrawl server entry for `mcp-hub-servers`.
Keyless by default: the free tier serves scrape/search/parse
rate-limited.  With `my/firecrawl-key' available, the key is sent
as a Bearer token and unlocks the full tool set; the key is read
when the entry is built, so installing the script later needs a
restart.  A scrape or crawl outlives mcp.el's default request
timeout."
  (cons "firecrawl"
        (list :url "https://mcp.firecrawl.dev/v2/mcp"
              :token (my/firecrawl-key)
              :timeout 300)))

(defun my-mcp-servers ()
  "Return every MCP server entry this config provides to gptel.
Entries whose credentials are unavailable (the Context7 key) are
omitted."
  (delq nil (list (my-context7-mcp-server)
                  (my-codebase-memory-mcp-server)
                  (my-elate-mcp-server)
                  (my-sentry-mcp-server)
                  (my-firecrawl-mcp-server))))

(defvar my-gptel-mcp-connect-attempted nil
  "Non-nil once `my-gptel-mcp-connect' has started the servers.
The tools live in the global `gptel-tools', so one successful pass
serves every gptel buffer.  The flag stays set while a recheck is
pending or every server is connected, and is cleared when a recheck
finds a server that settled as failed.  The next gptel buffer
created after that then retries it: a failure can be temporary,
since mcp.el starts a server from an idle timer.")

(defvar my-gptel-mcp-connect--recheck nil
  "Timer of the recheck scheduled by `my-gptel-mcp-connect', or nil.")

;; Defined by mcp.el and mcp-hub.el, which load lazily.
(defvar mcp-server-start-time)
(defvar mcp-server-wait-initial-time)
(declare-function mcp-hub-get-servers "mcp-hub" ())

(defun my-gptel-mcp-connected-p ()
  "Return non-nil if every server in `mcp-hub-servers' is connected."
  (cl-every (lambda (server)
              (eq (plist-get server :status) 'connected))
            (mcp-hub-get-servers)))

(defun my-gptel-mcp-connecting-p ()
  "Return non-nil if any server in `mcp-hub-servers' is still connecting."
  (cl-some (lambda (server)
             (eq (plist-get server :status) 'init))
           (mcp-hub-get-servers)))

(defun my-gptel-mcp-connect--schedule-recheck ()
  "Schedule `my-gptel-mcp-connect--recheck' after mcp.el's startup delay.
mcp.el starts each server from an idle timer a second later and
allows `mcp-server-start-time' for the handshake, so no server has
succeeded or failed when `gptel-mcp-connect' returns.  Look again
once that is over, plus a margin for the status to settle.  A server
that fails early still waits out this delay; one still connecting
when the timer fires is waited for by another recheck."
  (setq my-gptel-mcp-connect--recheck
        (run-with-timer
         (+ 1 mcp-server-start-time mcp-server-wait-initial-time 5)
         nil #'my-gptel-mcp-connect--recheck)))

(defun my-gptel-mcp-connect--recheck ()
  "Reconcile `my-gptel-mcp-connect-attempted' with the MCP status.
Keep the flag set when every server is connected or one is still
connecting (the latter schedules another recheck); clear it when a
server settled as failed so the next gptel buffer retries.  A status
lookup error also clears the flag after a message, so retries do not
stay disabled.  Clear `my-gptel-mcp-connect--recheck' first."
  (setq my-gptel-mcp-connect--recheck nil)
  (condition-case err
      (cond
       ((my-gptel-mcp-connected-p))
       ((my-gptel-mcp-connecting-p)
        (my-gptel-mcp-connect--schedule-recheck))
       (t (setq my-gptel-mcp-connect-attempted nil)))
    (error
     (message "my-gptel-mcp-connect: recheck failed: %s"
              (error-message-string err))
     (setq my-gptel-mcp-connect-attempted nil))))

(defun my-gptel-mcp-connect ()
  "Connect gptel to the servers registered in `mcp-hub-servers`.
Require `mcp-hub' first so the after-load hook below has populated
the list; stay quiet when nothing got registered, because
`gptel-mcp-connect' signals a `user-error' on an empty list.  Start
each server in its own call: mcp-hub only runs `gptel-mcp-connect's
completion callback after every requested server initialized, so one
failing or timed-out server would drop every server's tools.

A server that failed is started again by the next gptel buffer
created after the recheck allows it; connected servers are left
alone.  Call \\[my-gptel-mcp-connect] interactively to retry
without waiting for the recheck."
  (interactive)
  (when (called-interactively-p 'any)
    (when (timerp my-gptel-mcp-connect--recheck)
      (cancel-timer my-gptel-mcp-connect--recheck))
    (setq my-gptel-mcp-connect--recheck nil
          my-gptel-mcp-connect-attempted nil))
  (when (and (not my-gptel-mcp-connect-attempted)
             (fboundp 'gptel-mcp-connect)
             (require 'mcp-hub nil t)
             mcp-hub-servers)
    (dolist (name (mapcar #'car mcp-hub-servers))
      (gptel-mcp-connect (list name)))
    (setq my-gptel-mcp-connect-attempted t)
    (my-gptel-mcp-connect--schedule-recheck)))

(with-eval-after-load 'gptel
  (setq gptel-backend
        (gptel-make-openai "LiteLLM"
          :host "127.0.0.1:4000"
          :protocol "http"
          :endpoint "/v1/chat/completions"
          :key #'my-litellm-key
          :stream t
          :models (my-litellm-models)))

  (setq gptel-model 'ds-deepseek-flash)

  (require 'gptel-integrations)

  (with-eval-after-load 'mcp-hub
    (dolist (server (my-mcp-servers))
      (add-to-list 'mcp-hub-servers server)))

  (add-hook 'gptel-mode-hook #'my-gptel-mcp-connect))

;;; agent-shell: LiteLLM (migrated from ~/.custom.el)
;; 复用已有的 LiteLLM 客户端包装脚本: Claude Code 走 ltclaude, Codex 走 ltcodex,
;; OpenCode 走 ltopencode-acp, Oh-My-Pi (omp) 走 ltomp; 各 wrapper 负责注入
;; LiteLLM master key 与模型目录. 终端下开 xterm 鼠标, 便于点击状态栏切换模型.
(unless (display-graphic-p)
  (xterm-mouse-mode 1))

(defun my/agent-shell-select-clipboard-image-handler ()
  "Select the clipboard image handler for the current display server."
  (setq agent-shell-clipboard-image-handlers
        (seq-filter
         (lambda (handler)
           (equal (map-elt handler :command)
                  (if (getenv "WAYLAND_DISPLAY") "wl-paste" "xclip")))
         agent-shell-clipboard-image-handlers)))

(with-eval-after-load 'agent-shell
  ;; 只保留当前显示服务器的工具, 避免 X11 下误选上游默认优先的 wl-paste.
  (my/agent-shell-select-clipboard-image-handler)
  ;;获得 compose/viewport 混合体验
  (setq agent-shell-prefer-viewport-interaction t)
  ;; 修复终端下表格边框折返问题: GUI 用 unicode 边框, 终端用 ASCII.
  (setq agent-shell-markdown-table-use-unicode-borders
        (and (display-graphic-p) t))
  ;; 避免临时把当前行标成选区带到 viewport Edit
  (setq agent-shell-context-sources '(files region error))
  ;; 显示成本
  (setopt agent-shell-show-cost-indicator t)
  ;;@ 补全
  (setq agent-shell-file-completion-enabled t)
  (setq agent-shell-command-completion-enabled t)
  ;; 不启动日志记录
  (setq acp-logging-enabled nil)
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

;;; ---------- viewport-first 跳转 (纯配置层, 不改插件源码) ----------
;; `agent-shell-prefer-viewport-interaction' 是 core 的 defcustom, 但只约束
;; core 的部分入口和 links/recall/attention(仅复用已存在的 viewport).
;; 下列跳转仍会落在 shell buffer:
;;   - `agent-shell-manager-goto' 的三个分支 (选中可见窗口 / 复用 shell
;;     窗口 / `agent-shell--display-buffer');
;;   - `agent-shell-dashboard-open' 的 live-session 行 (pop-to-buffer);
;;   - core `agent-shell-start' / `agent-shell-resume-session' 的启动显示
;;     (`agent-shell--start' 不看 preference; links 新建会话与 dashboard
;;     recent 行恢复都经过它).
;; 这里用 exposed display action + advice 统一改道到 viewport. 不动 core
;; 里"显式切到 shell"的入口 (session picker 的 :other-shell、prompt-queue
;; 的 Switch to shell 按钮、`agent-shell--insert-to-shell-buffer' 等).
;; 注意: 依赖的 viewport 入口是包内 double-hyphen API, 上游改名时需跟进.

(defun my/agent-shell-shell-buffer-p (buffer)
  "Return non-nil when BUFFER is a live `agent-shell-mode' shell buffer."
  (and (buffer-live-p buffer)
       (eq (buffer-local-value 'major-mode buffer) 'agent-shell-mode)))

;; `agent-shell-viewport--show-buffer' 是 compose 入口: 它会把调用者
;; 当前 buffer 的 `agent-shell--context' 填进 viewport. 在 manager/
;; dashboard 里, 那正是当前会话行, 会清空视图或追加进草稿; 导航必须
;; 复用/创建 viewport 后直接显示, 不要经过这个入口.
(defun my/agent-shell--viewport-for (shell-buffer)
  "Return SHELL-BUFFER's viewport, creating it if needed.
Reuse an existing viewport as-is.  When none exists, create one and
render the last interaction if the shell has history.  Does not display."
  (or (agent-shell-viewport--buffer :shell-buffer shell-buffer
                                    :existing-only t)
      (let ((viewport (agent-shell-viewport--buffer :shell-buffer shell-buffer)))
        (when (with-current-buffer shell-buffer
                (shell-maker-history-position))
          (with-current-buffer viewport
            (agent-shell-viewport-view-last)))
        viewport)))

(defun my/agent-shell--show-viewport (shell-buffer)
  "Show SHELL-BUFFER's viewport without composing into it.
Reuse an existing viewport as-is.  When none exists, create one and
render the last interaction if the shell has history."
  (agent-shell--display-buffer (my/agent-shell--viewport-for shell-buffer)))

;; `agent-shell-goto-last-interaction' 用 `comint-last-input-start' 定位最后
;; 一轮, 但恢复会话的历史是由通知回放渲染的, 不经过 `comint-send-input';
;; 该 marker 停在 buffer 起点, 于是刚恢复会话时 C-c C-p (peek last) 显示
;; 的是第一轮对话. 改按最后一个真实 prompt (带 `comint-highlight-prompt'
;; 面, 可避开用户输入里引用的 prompt 字面量) 定位; point 已在最后一轮的
;; prompt 之后 (正常会话) 时不动它.
(defun my/agent-shell--last-prompt-start (last)
  "Return the start of the last real prompt before LAST.
Only regexp matches carrying `comint-highlight-prompt' count, so
prompt-like text inside a submitted prompt or a response is skipped."
  (save-excursion
    (goto-char last)
    (let (start)
      (while (and (not start)
                  (re-search-backward comint-prompt-regexp nil t))
        (when (memq 'comint-highlight-prompt
                    (ensure-list
                     (get-text-property (match-beginning 0) 'font-lock-face)))
          (setq start (match-beginning 0))))
      start)))

(defun my/agent-shell-goto-last-interaction (orig &rest args)
  "Advice for `agent-shell-goto-last-interaction'.
ORIG and ARGS are the advised function and its arguments.
Restored sessions replay their history without calling
`comint-send-input', so `comint-last-input-start' can stay before
the first interaction.  Locate the last interaction by its
`<shell-maker-end-of-prompt>' delimiter and land on that
interaction's prompt, leaving point alone when it already sits
there or later."
  (prog1 (apply orig args)
    (when-let* ((shell-buffer (agent-shell--shell-buffer
                               :no-create t :no-error t)))
      (with-current-buffer shell-buffer
        (let ((last nil))
          (save-excursion
            (goto-char (point-max))
            ;; 响应里引用的同名字面量没有 `shell-maker--marker' 属性.
            (while (and (not last)
                        (search-backward "<shell-maker-end-of-prompt>" nil t))
              (when (get-text-property (match-beginning 0) 'shell-maker--marker)
                (setq last (match-beginning 0)))))
          (when-let* ((prompt-start (and last
                                         (my/agent-shell--last-prompt-start last))))
            (when (< (point) prompt-start)
              (goto-char prompt-start))))))))

(defun my/agent-shell-goto-viewport (shell-buffer)
  "Display SHELL-BUFFER's viewport, creating it if needed.
Defer until the session is ready when the shell still has to pick one.
Unlike `agent-shell--display-viewport-when-ready', this navigation entry
never goes through the compose entry, so a manager/dashboard line is not
injected into the viewport and an existing draft is left intact."
  (let ((show (lambda (&rest _event)
                (my/agent-shell--show-viewport shell-buffer))))
    (if (and (eq (buffer-local-value 'agent-shell-session-strategy shell-buffer)
                 'prompt)
             (not (map-nested-elt (buffer-local-value 'agent-shell--state shell-buffer)
                                  '(:session :id))))
        (agent-shell-subscribe-to
         :shell-buffer shell-buffer
         :event 'session-selected
         :on-event (agent-shell--preserving-display-override show))
      (funcall show))))

(defun my/agent-shell-attention-viewport-action (buffer _alist)
  "Display BUFFER's viewport and return its window, or nil to fall through.
Prepended to `agent-shell-attention-display-buffer-action' so attention
jumps reach the viewport even when none exists yet (upstream only reuses
an existing one)."
  (when (and agent-shell-prefer-viewport-interaction
             (my/agent-shell-shell-buffer-p buffer))
    (my/agent-shell-goto-viewport buffer)
    ;; viewport 尚未建好时 --buffer 返回 nil; 不能 (get-buffer-window nil)
    ;; (那会返回当前窗口, 假装成功而吞掉兜底), 须返回 nil 让后续 action 接手.
    (let ((viewport (agent-shell-viewport--buffer :shell-buffer buffer
                                                  :existing-only t)))
      (and viewport (get-buffer-window viewport)))))

(defun my/agent-shell-manager--record-origin (orig &rest args)
  "Record the window `agent-shell-manager-toggle' was invoked from.
ORIG and ARGS are the advised function and its arguments.  The record
lives in a window parameter on the manager window itself: each frame's
manager keeps its own origin, and the record dies with the window.
Show detection goes through `agent-shell-manager-mode' rather than the
buffer name, so an upstream rename cannot silently disable it."
  (let ((origin (selected-window)))
    (prog1 (apply orig args)
      (let ((manager (selected-window)))
        (when (and (window-live-p origin)
                   (not (eq origin manager))
                   (with-current-buffer (window-buffer manager)
                     (derived-mode-p 'agent-shell-manager-mode)))
          (set-window-parameter manager
                                'my/agent-shell-manager-origin origin))))))

(defun my/agent-shell-manager--usable-target-p (window)
  "Return non-nil when WINDOW can host the viewport via same-window display.
`display-buffer-same-window' refuses side, dedicated and minibuffer
windows; picking one would silently push the viewport into a fallback
window while point stays behind."
  (and (not (window-parameter window 'window-side))
       (not (window-dedicated-p window))
       (not (window-minibuffer-p window))))

(defun my/agent-shell-manager--target-window ()
  "Return the live window the viewport should replace, or nil.
Prefer the origin window recorded on the selected manager window;
fall back to the first window of the manager's frame that
`my/agent-shell-manager--usable-target-p' accepts."
  (let* ((manager (selected-window))
         (origin (window-parameter manager 'my/agent-shell-manager-origin)))
    (if (and (window-live-p origin)
             (not (eq origin manager))
             (my/agent-shell-manager--usable-target-p origin))
        origin
      (seq-find (lambda (w)
                  (and (not (eq w manager))
                       (my/agent-shell-manager--usable-target-p w)))
                (window-list (window-frame manager) 'no-minibuf)))))

(defun my/agent-shell-manager-goto-viewport (orig &rest args)
  "Advice for `agent-shell-manager-goto': prefer the viewport when set."
  (let ((buffer (tabulated-list-get-id)))
    (if (and agent-shell-prefer-viewport-interaction
             (my/agent-shell-shell-buffer-p buffer))
        (progn
          ;; 先选中 viewport 要替换的窗口(原 buffer A 所在窗口):
          ;; `agent-shell--display-buffer' 的 `display-buffer-same-window'
          ;; 会落到这里, 而不是因 manager 侧窗 dedicated 而另开窗口.
          (when-let* ((target (my/agent-shell-manager--target-window)))
            (select-window target))
          (my/agent-shell-goto-viewport buffer)
          (agent-shell-manager--hide-window))
      (apply orig args))))

(defun my/agent-shell-dashboard-open-viewport (orig &rest args)
  "Advice for `agent-shell-dashboard-open': prefer viewport for live rows."
  (let ((buffer (agent-shell-dashboard--buffer-at-point)))
    (if (and agent-shell-prefer-viewport-interaction
             (my/agent-shell-shell-buffer-p buffer))
        (my/agent-shell-goto-viewport buffer)
      (apply orig args))))

(defun my/agent-shell-dashboard--viewport-visible-p (shell-buffer)
  "Return non-nil when SHELL-BUFFER's viewport is visible."
  (and (bound-and-true-p agent-shell-prefer-viewport-interaction)
       (fboundp 'agent-shell-viewport--buffer)
       (when-let* ((viewport (agent-shell-viewport--buffer
                              :shell-buffer shell-buffer :existing-only t)))
         (get-buffer-window viewport 'visible))))

(defun my/agent-shell-dashboard-record-activity (orig &rest args)
  "Advice for `agent-shell-dashboard--record-activity'.
Apply ORIG to ARGS, then with viewport interaction the shell buffer
stays hidden while the viewport is on screen; do not mark its activity
unseen in that case."
  (prog1 (apply orig args)
    (when (and (boundp 'agent-shell-dashboard--unseen)
               (my/agent-shell-dashboard--viewport-visible-p (current-buffer)))
      (remhash (current-buffer) agent-shell-dashboard--unseen))))

(defun my/agent-shell-dashboard--mark-viewport-shell-seen (&optional window)
  "Mark the shell seen when WINDOW's buffer is its viewport.
WINDOW may be a window, a frame (meaning its selected window) or
nil (meaning the selected window)."
  (when-let* ((window (cond
                       ((windowp window) window)
                       ((frame-live-p window)
                        (frame-selected-window window))
                       (t (selected-window))))
              ((window-live-p window))
              (viewport (window-buffer window))
              (shell (and (bound-and-true-p agent-shell-prefer-viewport-interaction)
                          (fboundp 'agent-shell-viewport--shell-buffer)
                          (ignore-errors
                            (agent-shell-viewport--shell-buffer viewport)))))
    (when (my/agent-shell-shell-buffer-p shell)
      (agent-shell-dashboard--mark-seen shell))))

(defun my/agent-shell-dashboard-track-seen (orig &optional window)
  "Advice for `agent-shell-dashboard--track-seen'.
Call ORIG with WINDOW, then also mark the shell seen when the selected
window shows its viewport.  WINDOW may be a frame because the default
value of `window-selection-change-functions' passes a frame."
  (funcall orig window)
  (my/agent-shell-dashboard--mark-viewport-shell-seen window))

(defun my/agent-shell-start-viewport (orig &rest args)
  "Advice for `agent-shell-start' and `agent-shell-resume-session'.
Call ORIG with ARGS, then display the viewport instead of the shell.
`agent-shell--start' is called with `:no-focus nil', so core itself
subscribes `session-selected' to display the shell buffer.  Subscriptions
dispatch newest-first, so core's shell display would run after, and
replace, the viewport under `agent-shell-session-strategy' `prompt'.
Start with `:no-focus t' instead (as `agent-shell--new-shell' does) and
leave the display to `my/agent-shell-goto-viewport'."
  (if (not agent-shell-prefer-viewport-interaction)
      (apply orig args)
    (cl-letf* ((orig-start (symbol-function 'agent-shell--start))
               ((symbol-function 'agent-shell--start)
                (lambda (&rest start-args)
                  (apply orig-start :no-focus t start-args))))
      (let ((buffer (apply orig args)))
        (when (my/agent-shell-shell-buffer-p buffer)
          (my/agent-shell-goto-viewport buffer))
        buffer))))

(with-eval-after-load 'agent-shell-manager
  (advice-add 'agent-shell-manager-toggle :around
              #'my/agent-shell-manager--record-origin)
  (advice-add 'agent-shell-manager-goto :around
              #'my/agent-shell-manager-goto-viewport))
(with-eval-after-load 'agent-shell-dashboard
  (advice-add 'agent-shell-dashboard-open :around
              #'my/agent-shell-dashboard-open-viewport)
  (advice-add 'agent-shell-dashboard--record-activity :around
              #'my/agent-shell-dashboard-record-activity)
  (advice-add 'agent-shell-dashboard--track-seen :around
              #'my/agent-shell-dashboard-track-seen)
  ;; `window-selection-change-functions' 只在被选中的窗口对象变化时触发;
  ;; 同一窗口里经 switch-to-buffer 或 `my/agent-shell-goto-viewport' 到达
  ;; viewport 不触发它, 由 buffer-change 钩子补上这条路径(传入 frame).
  (add-hook 'window-buffer-change-functions
            #'my/agent-shell-dashboard--mark-viewport-shell-seen))
(with-eval-after-load 'agent-shell
  (advice-add 'agent-shell-goto-last-interaction :around
              #'my/agent-shell-goto-last-interaction)
  (advice-add 'agent-shell-start :around #'my/agent-shell-start-viewport)
  (advice-add 'agent-shell-resume-session :around
              #'my/agent-shell-start-viewport))

;;; agent-shell-links: 会话书签与 Org 链接 (个人 fork)
;; 仓库: https://github.com/meidanzo/agent-shell-links.el
(defun my/agent-shell-links-current-session (orig &rest args)
  "Advice for `agent-shell-links--current-session'.
Call ORIG with ARGS in the shell buffer when the current buffer is a
viewport and `agent-shell-prefer-viewport-interaction' is on.  links
only recognises `agent-shell-mode' buffers, but with that option the
user sits in the viewport buffer.  There, record the session of the
viewport's shell buffer so `bookmark-set' and `org-store-link' keep
working."
  (if (and agent-shell-prefer-viewport-interaction
           (derived-mode-p 'agent-shell-viewport-view-mode
                           'agent-shell-viewport-edit-mode))
      (when-let* ((shell (agent-shell-viewport--shell-buffer (current-buffer))))
        (with-current-buffer shell
          (apply orig args)))
    (apply orig args)))

(defun my/agent-shell-links-viewport-bookmark-make-record ()
  "Make a session bookmark in a viewport when viewport interaction is preferred.
Otherwise defer to `bookmark-make-record-default', so `bookmark-set' in a
viewport behaves exactly as it would without this configuration."
  (if (and agent-shell-prefer-viewport-interaction
           (agent-shell-links--current-session))
      (agent-shell-links-bookmark-make-record)
    (bookmark-make-record-default)))

(defun my/agent-shell-links-viewport-bookmark-enable ()
  "Make `bookmark-set' in a viewport store its shell's session."
  (setq-local bookmark-make-record-function
              #'my/agent-shell-links-viewport-bookmark-make-record))

(defun my/agent-shell-links-display-buffer (orig buffer)
  "Advice for `agent-shell-links--display-buffer': navigate, don't compose.
When BUFFER is a shell buffer and viewport interaction is enabled,
reuse or create its viewport like the other navigation entries instead
of composing.  Upstream shows an existing session through
`agent-shell-viewport--show-buffer', the compose entry, which injects
the caller's context (for example the Org buffer a link was followed
from) and can replace a view with an empty compose buffer.  Otherwise
fall back to ORIG."
  (if (and agent-shell-prefer-viewport-interaction
           (my/agent-shell-shell-buffer-p buffer))
      (my/agent-shell-goto-viewport buffer)
    (funcall orig buffer)))

(use-package agent-shell-links
  :vc (:url "https://github.com/meidanzo/agent-shell-links.el" :rev :newest)
  :after agent-shell
  :config
  ;; 让 agent-shell buffer 里的 `bookmark-set' 记录会话
  (agent-shell-links-bookmark-setup)
  ;; viewport 里同样记录会话 (见 `my/agent-shell-links-current-session').
  (advice-add 'agent-shell-links--current-session :around
              #'my/agent-shell-links-current-session)
  ;; 打开已有会话时走安全 viewport 导航, 不经过 compose 入口.
  (advice-add 'agent-shell-links--display-buffer :around
              #'my/agent-shell-links-display-buffer)
  (with-eval-after-load 'agent-shell-viewport
    (dolist (hook '(agent-shell-viewport-view-mode-hook
                    agent-shell-viewport-edit-mode-hook))
      (add-hook hook #'my/agent-shell-links-viewport-bookmark-enable))
    (dolist (buffer (buffer-list))
      (with-current-buffer buffer
        (when (derived-mode-p 'agent-shell-viewport-view-mode
                              'agent-shell-viewport-edit-mode)
          (my/agent-shell-links-viewport-bookmark-enable)))))
  ;; Org 链接类型 agent-shell:ID?agent=...&dir=...
  (with-eval-after-load 'ol
    (org-link-set-parameters
     "agent-shell"
     :follow #'agent-shell-links-org-follow
     :store #'agent-shell-links-org-store)))

;;; agent-shell dot 文件位置: 按项目名放到 ~/.cache/agent-shell/ 下
;; (如 ~/proj/foo 里 → ~/.cache/agent-shell/foo/screenshots), 替代默认的
;; <项目>/.agent-shell/, 避免把截图/转录等数据写进项目目录.
(defvar my-agent-shell-data-directory "~/.cache/agent-shell"
  "Root directory for `my/agent-shell-dot-subdir' data.
Changing it moves the cache layout; transcript discovery and
`my/agent-shell-dot-subdir' both follow this variable.")

(defun my/agent-shell-dot-subdir (subdir)
  "Return <data-directory>/<project>/SUBDIR for agent-shell data."
  (expand-file-name
   (file-name-concat my-agent-shell-data-directory
                     (file-name-nondirectory
                      (directory-file-name (agent-shell-cwd)))
                     subdir)))
(with-eval-after-load 'agent-shell
  (setq agent-shell-dot-subdir-function #'my/agent-shell-dot-subdir))

;;; transcript 目录发现: 跟随 `agent-shell-dot-subdir-function'
;; dashboard 的 Recent sessions 与 agent-recall 共用这套发现逻辑.
;; 1. 对候选项目根目录调用 `agent-shell-dot-subdir-function'
;;    (未定制时即 core 默认的 <项目>/.agent-shell/transcripts).
;; 2. 只要 `<data-directory>' 存在就扫描 `<data-directory>/*/transcripts',
;;    这样不在最近项目列表里的历史项目仍能找到 (保持旧 dashboard 行为),
;;    切回默认 resolver 或自定义 lambda 时也不会丢失缓存里的转录.
;; 3. 始终保留旧布局 `<项目>/.agent-shell/transcripts' 与 org-transcript
;;    的回退目录, 使 `agent-shell-dot-subdir-function' 保持默认时功能不变.
(defun my-agent-shell--project-roots ()
  "Return candidate project root directories for transcript discovery."
  (delete-dups
   (delq nil
         (append
          (when (fboundp 'projectile-relevant-known-projects)
            (ignore-errors (funcall 'projectile-relevant-known-projects)))
          (when (fboundp 'agent-shell-buffers)
            (ignore-errors
              (mapcar (lambda (buffer)
                        (and (buffer-live-p buffer)
                             (buffer-local-value 'default-directory buffer)))
                      (agent-shell-buffers))))
          (list default-directory
                (when (fboundp 'project-current)
                  (ignore-errors
                    (when-let* ((project (funcall 'project-current)))
                      (funcall 'project-root project)))))))))

;; agent-shell 定义; 此处只声明为 special, 让下面的 let 动态绑定生效.
(defvar agent-shell-cwd-function)
(defvar agent-shell-session-strategy)
(declare-function agent-shell-new-shell "agent-shell" (&optional arg))

(defun my-agent-shell--dot-subdir-for-root (root subdir)
  "Resolve SUBDIR under project ROOT using `agent-shell-dot-subdir-function'.
Falls back to the core default resolver when the function is unset.
Returns nil when resolution fails or produces no directory."
  (let* ((resolver
          (cond
           ((and (boundp 'agent-shell-dot-subdir-function)
                 (functionp agent-shell-dot-subdir-function))
            agent-shell-dot-subdir-function)
           ((fboundp 'agent-shell--dot-subdir-in-repo)
            #'agent-shell--dot-subdir-in-repo)))
         ;; `agent-shell-cwd' 在 shell 之外优先用 `agent-shell-cwd-function',
         ;; 不摘掉的话每个 ROOT 都解析到该函数的当前返回值而非 ROOT 本身.
         (agent-shell-cwd-function nil)
         (default-directory (file-name-as-directory (expand-file-name root))))
    (when resolver
      (ignore-errors
        (let ((dir (funcall resolver subdir)))
          (and (stringp dir)
               (not (string-empty-p (string-trim dir)))
               (expand-file-name dir)))))))

(defun my-agent-shell--cache-transcript-dirs (&optional root)
  "Return transcript directories under cache ROOT's project directories.
ROOT defaults to `my-agent-shell-data-directory'.  Dot-directories are
admitted while `.` and `..' are skipped."
  (let ((root (expand-file-name (or root
                                    my-agent-shell-data-directory))))
    (when (file-directory-p root)
      (delq nil
            (mapcar
             (lambda (project)
               (let ((dir (expand-file-name "transcripts" project)))
                 (and (file-directory-p dir)
                      (directory-file-name dir))))
             (directory-files root t "\\`\\(?:[^.]\\|\\.[^.]\\)" t))))))

(defun my-agent-shell--org-transcript-fallback-directory ()
  "Return the org-transcript fallback directory, or nil when following dot-subdir.
Mirror the package's precedence in
`agent-shell--org-transcript-destination-directory': org transcripts
follow the dot-subdir function only when
`agent-shell-org-transcript-use-agent-shell-dot-subdir' is non-nil and
`agent-shell-dot-subdir-function' is customized (not the core default
`agent-shell--dot-subdir-in-repo').  Otherwise the package writes to
`agent-shell-org-transcript-directory' when set, otherwise
`org-roam-directory'."
  (unless (and (boundp 'agent-shell-org-transcript-use-agent-shell-dot-subdir)
               (symbol-value 'agent-shell-org-transcript-use-agent-shell-dot-subdir)
               (if (fboundp 'agent-shell--org-transcript-dot-subdir-customized-p)
                   (funcall 'agent-shell--org-transcript-dot-subdir-customized-p)
                 ;; org-transcript 未加载时复制它的 customized-p 判定.
                 (and (boundp 'agent-shell-dot-subdir-function)
                      (functionp agent-shell-dot-subdir-function)
                      (not (eq agent-shell-dot-subdir-function
                               #'agent-shell--dot-subdir-in-repo)))))
    (or (and (boundp 'agent-shell-org-transcript-directory)
             (symbol-value 'agent-shell-org-transcript-directory))
        (and (boundp 'org-roam-directory)
             (symbol-value 'org-roam-directory)))))

(defun my-agent-shell-transcript-dirs ()
  "Return existing agent-shell transcript directories to scan.
Resolves `agent-shell-dot-subdir-function' per candidate project root,
scans every project under `my-agent-shell-data-directory' when it
exists, and keeps legacy `.agent-shell/transcripts' directories plus the
org-transcript fallback directory so an uncustomized
`agent-shell-dot-subdir-function' keeps working."
  (let* ((roots (my-agent-shell--project-roots))
         (resolved
          (delq nil
                (mapcar (lambda (root)
                          (my-agent-shell--dot-subdir-for-root
                           root "transcripts"))
                        roots)))
         (cache (my-agent-shell--cache-transcript-dirs))
         (legacy (mapcar (lambda (root)
                           (expand-file-name ".agent-shell/transcripts"
                                             (expand-file-name root)))
                         roots))
         (fallback (list (my-agent-shell--org-transcript-fallback-directory)))
         (upstream (when (fboundp 'agent-shell-dashboard--transcript-dirs)
                     (ignore-errors
                       (agent-shell-dashboard--transcript-dirs)))))
    (delete-dups
     (mapcar #'directory-file-name
             (seq-filter #'file-directory-p
                         (delq nil (append cache resolved legacy fallback upstream)))))))

;;; agent-shell 键位 (migrated from ~/.custom.el)
;; evil 的 normal/visual 态按键优先于 major-mode map, 会遮蔽包自带的 TAB/r/R/+/-/q
;; 等键; 用 evil-define-key 绑回 evil 状态 map.
;; insert 态不被遮蔽, 只显式改 RET 的语义: 包默认 insert 态 RET 落到
;; comint-send-input(经包内 remap 即 agent-shell-submit), 这里改成换行,
;; 发送挪到 normal 态 RET, 两条要一起改.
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
  ;; insert 态 RET = 换行(写多行 prompt); 回到 normal 态 RET 才发送.
  (evil-define-key 'insert agent-shell-mode-map (kbd "RET") #'newline)
  ;; evil normal 态: 恢复被遮蔽的包自带键, 并新增 ", c ..." leader 键.
  (evil-define-key 'normal agent-shell-mode-map
    (kbd "RET") #'comint-send-input                ; 发送(insert 态 RET 已改为换行)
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
  ;; view 的 ", c ..." leader 键与包自带的单键(normal 态).
  ;; m/a/c/o/s/t/? 原被 evil 的 set-marker/append/change/open-below/
  ;; substitute/find-char-to/search-backward 遮蔽, 在只读 view buffer 里
  ;; 无意义或报错, 恢复为包命令; q 遮蔽 evil 录制宏, , c t 遮蔽全局
  ;; ,ct(注释 HTML 标签).  r/R 已在上一块恢复.
  (evil-define-key 'normal agent-shell-viewport-view-mode-map
    (kbd ", c m") #'agent-shell-viewport-set-session-mode
    (kbd ", c n") #'agent-shell-viewport-cycle-session-mode
    (kbd ", c o") #'agent-shell-other-buffer
    (kbd ", c h") #'agent-shell-viewport-help-menu
    (kbd ", c v") #'agent-shell-viewport-set-session-model
    (kbd ", c t") #'agent-shell-viewport-set-session-thought-level
    "a" #'agent-shell-viewport-reply-again
    "c" #'agent-shell-viewport-reply-continue
    "s" #'agent-shell-viewport-set-session-mode
    "t" #'agent-shell-viewport-set-session-thought-level
    "o" #'agent-shell-other-buffer
    "?" #'agent-shell-viewport-help-menu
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


(use-package claude-code-ide
  :vc (:url "https://github.com/manzaltu/claude-code-ide.el" :rev :newest)
  :bind ("C-c C-'" . claude-code-ide-menu) ; Set your favorite keybinding
  :config
  ;; 展开 `~': claude-code-ide--ensure-cli / check-status 用 `call-process'
  ;; 直接执行此路径 (不经过 shell), eat 后端的 `eat-exec' 同样不展开 `~'.
  (setq claude-code-ide-cli-path (expand-file-name "~/.local/bin/ltclaude"))
  (setq claude-code-ide-use-side-window nil)
  (setq claude-code-ide-terminal-backend 'vterm)
  ;; vterm 渲染优化
  ;; Enable/disable vterm anti-flicker optimization (enabled by default)
  (setq claude-code-ide-vterm-anti-flicker t)
  ;; Adjust the render delay for batching updates (default is 0.005 seconds)
  (setq claude-code-ide-vterm-render-delay 0.01)  ; Increase for smoother but less responsive
  ;; Claude CLI 调试模式
  (setq claude-code-ide-cli-debug t)
  ;; Emacs 调试日志记录
  (setq claude-code-ide-debug t)
  ;; Set up the built-in Emacs tools
  (claude-code-ide-emacs-tools-setup))


(defun my/agent-shell-permission-transient-notify (orig permission)
  "Advice for the transient's permission responder.
Call ORIG with PERMISSION, then re-emit the `permission-request' event
for a request it queued.  See `agent-shell-permission-transient--responder',
which answers core's permission responder with non-nil, so core skips its
own event.  Every subscriber then misses the request:
`agent-shell-attention' never counts it as pending and `agent-shell-gc'
does not record the activity.  Answering still makes core emit
`permission-response', which clears the pending mark."
  (let ((handled (funcall orig permission)))
    (when-let* ((handled)
                ((derived-mode-p 'agent-shell-mode))
                (request-id (map-nested-elt permission
                                            '(:tool-call :permission-request-id)))
                ;; Only for a request the responder queued.  In bypass mode it
                ;; answers at once and core emits the response event itself.
                ((agent-shell-permission-transient--find (current-buffer)
                                                         request-id))
                (tool-call-id
                 (seq-find (lambda (id)
                             (equal (map-nested-elt agent-shell--state
                                                    (list :tool-calls id
                                                          :permission-request-id))
                                    request-id))
                           (map-keys (map-elt agent-shell--state :tool-calls)))))
      (let ((data (list (cons :request-id request-id)
                        (cons :tool-call-id tool-call-id)
                        (cons :tool-call
                              (map-nested-elt agent-shell--state
                                              (list :tool-calls tool-call-id)))
                        (cons :meta nil))))
        ;; Same as core does for a request that no responder handled.
        (agent-shell--emit-event :event 'permission-request :data data)
        (agent-shell--start-idle-timer :event 'permission-request :data data)))
    handled))

;; agent-shell-permission-transient
;; 权限请求弹窗: 用 Transient 替换内联权限卡片.
;; README 建议 C-c C-p, 但该键已绑定 comint-previous-prompt, 改用空闲的 C-c C-q.
;;
;; viewport-first 兼容: 包把"会话窗口"锚定在 shell buffer 上
;; (`--target-window' 只找 `agent-shell-mode' buffer 的窗口).  在
;; viewport-first 交互下 shell buffer 常驻隐藏, target-window 为 nil,
;; 自动弹窗 (`--popup-safe-p')、手动打开 (`agent-shell-permission-transient-menu'
;; 的 user-error) 和菜单摆放 (`--display-buffer') 全部失效.  三条路径都经
;; `--target-window' 取窗口, 所以 :around 它一个就能整体改道; 菜单渲染
;; 之后 owner 也据此判定 (`--set-owner'), 跳转窗口一致.
;; 依赖包内 double-hyphen API, 上游改名时需跟进.
(defun my/agent-shell-permission-transient--viewport-window (shell-buffer)
  "Return SHELL-BUFFER's on-screen viewport window, or nil.
Non-nil only when `agent-shell-prefer-viewport-interaction' is on,
SHELL-BUFFER is a live `agent-shell-mode' buffer, and its viewport is
displayed in some visible window."
  (and agent-shell-prefer-viewport-interaction
       (my/agent-shell-shell-buffer-p shell-buffer)
       (when-let* ((viewport (agent-shell-viewport--buffer
                              :shell-buffer shell-buffer
                              :existing-only t)))
         (get-buffer-window viewport 'visible))))

(defun my/agent-shell-permission-transient-target-window (orig)
  "Advice for `agent-shell-permission-transient--target-window'.
ORIG only finds the shell buffer's window, which stays hidden under
`agent-shell-prefer-viewport-interaction'; fall back to the session's
displayed viewport window.  Returns nil in the same cases ORIG does
when the preference is off, keeping upstream behaviour unchanged."
  (or (funcall orig)
      (when-let* ((request agent-shell-permission-transient--current)
                  (shell-buffer
                   (agent-shell-permission-transient--request-shell-buffer
                    request)))
        (my/agent-shell-permission-transient--viewport-window
         shell-buffer))))

(use-package agent-shell-permission-transient
  :vc (:url "https://github.com/Jamie-Cui/agent-shell-permission-transient"
            :rev :newest)
  :after agent-shell
  :config
  (define-key agent-shell-mode-map (kbd "C-c C-q")
              #'agent-shell-permission-transient-menu)
  ;; C-c C-q 在 viewport 两个 keymap 里都空闲 (view 的 C-c C-p 是 peek
  ;; last, 不能占), 补绑让权限菜单在 viewport buffer 里同样可达.
  (with-eval-after-load 'agent-shell-viewport
    (dolist (map (list agent-shell-viewport-view-mode-map
                       agent-shell-viewport-edit-mode-map))
      (define-key map (kbd "C-c C-q")
                  #'agent-shell-permission-transient-menu)))
  (agent-shell-permission-transient-mode 1)
  ;; transient 接管权限请求后, 模式栏"待确认"计数不再变红, 见上面函数的说明.
  (advice-add 'agent-shell-permission-transient--responder :around
              #'my/agent-shell-permission-transient-notify)
  ;; viewport-first 下把 target 窗口改道到 viewport (见上面的说明).
  (advice-add 'agent-shell-permission-transient--target-window :around
              #'my/agent-shell-permission-transient-target-window))


;; org 转录
;; 注意: `agent-shell-dot-subdir-function' 已被定制, 且
;; `agent-shell-org-transcript-use-agent-shell-dot-subdir' 默认为 t, 所以
;; org 文件实际写到 ~/.cache/agent-shell/<项目>/transcripts, 并非下面这个
;; 目录. `agent-shell-org-transcript-directory' 只在 use-...dot-subdir 为
;; nil 时生效, 保留作为不跟随 dot-subdir 时的回退.

;; 转录只保留结论: 去掉"思考"(sessionUpdate 为 agent_thought_chunk)与
;; 工具调用 (tool_call / tool_call_update) 两类过程段落, 用户提示与模型
;; 最终回复原样保留. 过滤依据是 `agent-shell--on-notification' 正在处理的
;; sessionUpdate 类型, 不看文本, 所以思考正文以段头行开头、或同一条消息在
;; 思考后继续流式输出, 都不会误判. 上游对转录内容没有开关, 只能在写入处
;; 过滤. 只作用于 .org 转录.
;;
;; 被丢弃的段落可能带着上一段与下一段之间的换行 (工具条目以 "\n\n" 开头,
;; 用户段头则没有前导换行), 所以保留的段头若让文件停在行中, 先补一个换行,
;; 避免用户标题粘在正文行尾. 流式消息的正文 chunk 逐个追加, 必须原样写入:
;; 不能按文件行首状态给它们补换行, 否则每个 chunk 都会被拆到新行. 段头以
;; "## " 开头 (允许前导换行); 模型正文已经过
;; `agent-shell--indent-markdown-headers' 把标题下移两级, 不会以 "## " 开头.
(defvar my-agent-shell--transcript-entry-type nil
  "Session-update type of the notification currently being handled.
Dynamically bound by `my/agent-shell--record-transcript-entry-type'.")

(defconst my-agent-shell--transcript-dropped-entry-types
  '("agent_thought_chunk" "tool_call" "tool_call_update")
  "Session-update types whose org transcript appends are dropped.")

(defvar-local my-agent-shell--transcript-line-start nil
  "Cons (FILE . AT-LINE-START) for the current org transcript, or nil.
AT-LINE-START is non-nil when FILE ends with a newline; nil means the
next kept append needs a leading newline.  Recomputed when FILE changes.")

(defun my/agent-shell--transcript-file-ends-with-newline-p (file)
  "Return non-nil when FILE is missing, empty, or ends with a newline.
An unreadable FILE counts as at a line start, so a read failure never
breaks the notification handler that is appending."
  (condition-case nil
      (let ((attrs (file-attributes file)))
        (or (not attrs)
            (let ((size (file-attribute-size attrs)))
              (or (zerop size)
                  (with-temp-buffer
                    (insert-file-contents file nil (1- size) size)
                    (eq (char-before (point-max)) ?\n))))))
    (error t)))

(defun my/agent-shell--transcript-line-start-p (file)
  "Return non-nil when FILE is at a line boundary for the next append."
  (unless (and (consp my-agent-shell--transcript-line-start)
               (equal (car my-agent-shell--transcript-line-start) file))
    (setq-local my-agent-shell--transcript-line-start
                (cons file
                      (my/agent-shell--transcript-file-ends-with-newline-p
                       file))))
  (cdr my-agent-shell--transcript-line-start))

(defun my/agent-shell--transcript-section-heading-p (text)
  "Return non-nil when TEXT begins with a transcript section heading.
Accepts leading newlines before the \"## \" heading.  Agent message
chunks are indented by `agent-shell--indent-markdown-headers' first, so
their headings cannot start this way."
  (string-match-p "\\`\n*## " text))

(defun my/agent-shell--transcript-keep-text (text file)
  "Return TEXT ready to append to FILE and update the line-start state.
A section heading that would start mid-line gets a leading newline.
Other TEXT, including streamed message chunks, is returned unchanged;
an empty TEXT leaves the recorded line-start state untouched."
  (if (string-empty-p text)
      text
    (let* ((at-line-start (my/agent-shell--transcript-line-start-p file))
           (text (if (and (not at-line-start)
                          (my/agent-shell--transcript-section-heading-p text))
                     (concat "\n" text)
                   text)))
      (setcdr my-agent-shell--transcript-line-start
              (string-suffix-p "\n" text))
      text)))

(defun my/agent-shell--record-transcript-entry-type (orig-fun &rest args)
  "Around advice for `agent-shell--on-notification'.
Bind `my-agent-shell--transcript-entry-type' to the notification's
sessionUpdate type, then call ORIG-FUN with ARGS so the transcript
filter can drop process sections."
  (let ((my-agent-shell--transcript-entry-type
         (map-nested-elt (plist-get args :acp-notification)
                         '(params update sessionUpdate))))
    (apply orig-fun args)))

(defun my/agent-shell-transcript-append-conclusions-only (orig-fun &rest args)
  "Around advice for `agent-shell--append-transcript': conclusions only.
Drop appends made while handling a thought or tool-call update from .org
transcripts, so only user prompts and final agent messages are written;
other transcript files pass through unchanged.  A kept section heading
that would start mid-line gets a leading newline; streamed message
chunks pass through verbatim.  ARGS holds :text and :file-path; ORIG-FUN
is the wrapped writer."
  (let ((file-path (plist-get args :file-path))
        (text (plist-get args :text)))
    (cond
     ((not (and (stringp file-path)
                (string-suffix-p ".org" file-path)
                (stringp text)))
      (apply orig-fun args))
     ((member my-agent-shell--transcript-entry-type
              my-agent-shell--transcript-dropped-entry-types)
      nil)
     (t
      (apply orig-fun (plist-put args :text
                                 (my/agent-shell--transcript-keep-text
                                  text file-path)))))))

(with-eval-after-load 'agent-shell
  (local-require 'agent-shell-org-transcript)
  (setopt agent-shell-org-transcript-use-agent-shell-dot-subdir t
          agent-shell-org-transcript-directory "~/.cache/agent-shell-org-transcript/")
  ;; 在 org 转换 advice 加载之后注册, 处于 advice 链外层: 先按
  ;; sessionUpdate 类型过滤, 剩下的再交给它转换成 org.
  (advice-add 'agent-shell--on-notification :around
              #'my/agent-shell--record-transcript-entry-type)
  (advice-add 'agent-shell--append-transcript :around
              #'my/agent-shell-transcript-append-conclusions-only))

;;; ---------- 1. 模式栏配色：待确认=红，忙碌=黄 ----------
(defgroup my/agent-shell nil
  "Personal agent-shell tweaks."
  :group 'agent-shell)

(defface my/agent-shell-pending-face
  '((t :inherit error :weight bold))      ; error = 红；想同 dashboard 的 rust 色见文末
  "需要你确认/回复的会话数（模式栏）。")

(defface my/agent-shell-active-face
  '((t :inherit warning :weight bold))    ; warning = 黄
  "正在忙碌的会话数（模式栏）。")

(defcustom my/agent-shell-attention-dim-zeros t
  "Non-nil 时计数为 0 的部分显示为暗色，而不是红/黄。"
  :type 'boolean
  :group 'my/agent-shell)

(defun my/agent-shell-attention--props-without-face (string)
  "取出 STRING 上的文本属性，但去掉 face，用于保留点击菜单 / 提示 / 键映射。"
  (let ((plist (and (> (length string) 0) (text-properties-at 0 string)))
        (props nil))
    (while plist
      (unless (memq (car plist) '(face font-lock-face))
        (setq props (plist-put props (car plist) (cadr plist))))
      (setq plist (cddr plist)))
    props))

(defun my/agent-shell-attention-render (pending active)
  "替代 `agent-shell-attention-render-active'：PENDING 红色，ACTIVE 黄色。
格式仍取自 `agent-shell-attention-active-lighter'，鼠标菜单、help-echo 和
键映射则原样继承自内建渲染器。"
  ;; lighter 为 nil 时与内建一致: 关闭指示器 (返回空串), 不回退硬编码格式.
  (if (or (null agent-shell-attention-active-lighter)
          (and (zerop pending) (zerop active)
               (not agent-shell-attention-show-zeros)))
      ""
    (let* ((fmt agent-shell-attention-active-lighter)
           (m (and (string-match "\\`\\(.*?\\)%d\\(.*?\\)%d\\(.*\\)" fmt)
                   (match-data)))
           (prefix (if m (match-string 1 fmt) " 🤖:"))
           (sep    (if m (match-string 2 fmt) "/"))
           (suffix (if m (match-string 3 fmt) ""))
           (props (my/agent-shell-attention--props-without-face
                   (agent-shell-attention-render-active pending active)))
           (dim (and my/agent-shell-attention-dim-zeros 'shadow))
           (pending-face (if (and (zerop pending) dim) dim 'my/agent-shell-pending-face))
           (active-face  (if (and (zerop active)  dim) dim 'my/agent-shell-active-face)))
      (concat
       (apply #'propertize prefix 'face 'shadow props)
       (apply #'propertize (number-to-string pending) 'face pending-face props)
       (apply #'propertize sep 'face 'shadow props)
       (apply #'propertize (number-to-string active) 'face active-face props)
       (apply #'propertize suffix 'face 'shadow props)))))


(defun my/agent-shell-attention-switch-workspace (buffer)
  "Switch to the workspace containing BUFFER before an attention jump."
  (when (fboundp 'my-switch-to-workspace-containing-buffer)
    (my-switch-to-workspace-containing-buffer buffer)))

(defun my/agent-shell-attention-visit-other-window-viewport (orig &rest args)
  "Advice for `agent-shell-attention-dashboard-visit-other-window'.
Call ORIG with ARGS when not using a viewport.  Otherwise prefer the
session's viewport in another window: upstream switches to the shell
buffer directly, bypassing the `display-buffer' action that the other
attention jumps route through."
  (let ((buffer (ignore-errors (funcall 'tabulated-list-get-id))))
    (if (and agent-shell-prefer-viewport-interaction
             (my/agent-shell-shell-buffer-p buffer))
        (let ((agent-shell-attention--dashboard-preserve-row t))
          (run-hook-with-args 'agent-shell-attention-before-jump-hook buffer)
          (unless (agent-shell-attention--permission-pending-p buffer)
            (agent-shell-attention--clear-buffer buffer))
          (switch-to-buffer-other-window (my/agent-shell--viewport-for buffer)))
      (apply orig args))))

;;; ---------- 2. agent-shell-attention：模式栏指示器 ----------
(use-package agent-shell-attention
  :vc (:url "https://github.com/ultronozm/agent-shell-attention.el" :rev :newest)
  :after agent-shell
  :demand
  ;; :bind (("C-z a" . agent-shell-attention-jump))
  :config
  (setopt agent-shell-attention-lighter " 🤖:%d"
          agent-shell-attention-active-lighter " 🤖:%d/%d"
          agent-shell-attention-message-prefix "[Agent]"
          agent-shell-attention-show-zeros t
          agent-shell-attention-render-function #'my/agent-shell-attention-render
          agent-shell-attention-indicator-location 'global-mode-string)

  (setopt agent-shell-attention-jump-show-groups t
          ;; 管理器窗口是 dedicated side window：选中的是它时 same-window 会失败，
          ;; 所以再加一层 some-window 兜底.
          ;; 首个 action 把"尚无 viewport 的会话"也改道到 viewport (上游只
          ;; 复用已存在的 viewport); 返回 nil 时按原有顺序兜底.
          agent-shell-attention-display-buffer-action
          ;; 形状必须是 ((FUNCTIONS...)): 外层列表包一个函数列表, display-buffer
          ;; 才按序尝试每个函数. 写成 (f (g h) ...) 会被当成 (FUNCTION . ALIST),
          ;; 只跑首个函数, 其余沦为被忽略的 alist 项, 兜底链 (含 across-tabs) 全失效.
          '((my/agent-shell-attention-viewport-action
             display-buffer-reuse-window
             agent-shell-attention-display-buffer-across-tabs
             display-buffer-same-window
             display-buffer-use-some-window)))

  (setopt agent-shell-attention-dashboard-buffer-name "*AI Sessions*"
          agent-shell-attention-dashboard-max-reason-length 120
          agent-shell-attention-dashboard-buffer-column-width 40
          agent-shell-attention-dashboard-time-format "%Y-%m-%d %H:%M"
          agent-shell-attention-dashboard-permission-detail-length 60)

  ;; 桌面通知
  (setopt agent-shell-attention-notify-function #'agent-shell-attention-notify-default)

  ;; 跳转前切到会话所在的 workspace（函数未定义时静默跳过）
  (add-hook 'agent-shell-attention-before-jump-hook
            #'my/agent-shell-attention-switch-workspace)

  ;; dashboard 的 o (other-window) 直接 switch-to-buffer 到 shell; 改道 viewport.
  (advice-add 'agent-shell-attention-dashboard-visit-other-window :around
              #'my/agent-shell-attention-visit-other-window-viewport)

  (agent-shell-attention-mode 1))

(defun my/agent-shell-manager-pending-face (s)
  "给管理器待确认权限计数 S 着红色 `my/agent-shell-pending-face'。"
  (if (string= (substring-no-properties s) "-")
      s
    (propertize (substring-no-properties s) 'face 'my/agent-shell-pending-face)))

(defun my/agent-shell-manager-waiting-face (s)
  "给管理器 \"Waiting\" 状态 S 着红色 `my/agent-shell-pending-face'。"
  (if (string= (substring-no-properties s) "Waiting")
      (propertize "Waiting" 'face 'my/agent-shell-pending-face)
    s))

;;; ---------- 3. agent-shell-manager：侧栏列表（放在 dashboard 之前加载） ----------
(use-package agent-shell-manager
  :vc (:url "https://github.com/jethrokuan/agent-shell-manager" :rev :newest)
  :after agent-shell
  :config
  (setopt agent-shell-manager-side 'bottom      ; left/right/top/bottom/nil
          agent-shell-manager-transient t)      ; t = 动作后自动收起
  ;; evil normal 态默认把 q 绑定为宏录制，遮蔽 major-mode map 里的
  ;; q (`quit-window`)；绑回 evil normal 状态 map，使 q 关闭管理器窗口。
  (evil-define-key 'normal agent-shell-manager-mode-map
    "q" #'quit-window)
  ;; 管理器默认把"待确认权限数"标成黄色 warning、"Waiting" 用 keyword-face，
  ;; 与"待确认=红"的约定不一致，这里改成同一个红色 face。
  ;; 上游同时设置了 face 和 font-lock-face，substring-no-properties 会把两者一起去掉。
  ;; 具名函数: advice-add 按符号去重, 反复加载不会叠加匿名 lambda.
  (advice-add 'agent-shell-manager--count-pending-permissions :filter-return
              #'my/agent-shell-manager-pending-face)
  (advice-add 'agent-shell-manager--get-combined-status :filter-return
              #'my/agent-shell-manager-waiting-face))

;;; ---------- 4. agent-shell-dashboard：纯解析函数 ----------
;; 下列函数不依赖 dashboard 包加载, 放在顶层: dashboard 登录页之外也能用,
;; batch 测试入口也可直接用 ERT 覆盖.
(eval-and-compile (require 'iso8601))
(eval-and-compile (require 'map))

(defun my/agent-shell-dashboard--parse-time (s)
  "Parse transcript timestamp S to `float-time', or nil."
  (when (and s (not (string-empty-p s)))
    (or (ignore-errors
          (float-time (encode-time (iso8601-parse s))))
        (ignore-errors (float-time (date-to-time s))))))

(defun my/agent-shell-dashboard--frontmatter (file)
  "Return FILE's YAML frontmatter as an alist of (KEY . VALUE).
The frontmatter need not start at the beginning of the file:
agent-recall's tracking hook inserts a `**Session:**' line above it."
  (with-temp-buffer
    (insert-file-contents file nil 0 8192)
    (goto-char (point-min))
    (when (re-search-forward "^---[ \t]*$" nil t)
      (forward-line 1)
      (when (looking-at "^[A-Za-z0-9_]+:")
        (let (fields)
          (while (and (not (eobp))
                      (not (looking-at "^---[ \t]*$")))
            (when (looking-at "^\\([A-Za-z0-9_]+\\):[ \t]*\\(.*\\)$")
              (let ((key (match-string 1))
                    (value (string-trim (match-string 2))))
                ;; YAML 字符串是 JSON 双引号形式, 时间戳是裸值.
                (when (and (>= (length value) 2)
                           (string-prefix-p "\"" value)
                           (string-suffix-p "\"" value))
                  (setq value (condition-case nil
                                  (json-parse-string value)
                                (error (substring value 1 -1)))))
                (push (cons key value) fields)))
            (forward-line 1))
          fields)))))

(defun my/agent-shell-dashboard--parse-md-transcript (file)
  "Parse markdown transcript FILE into a dashboard session plist."
  (let* ((fm (my/agent-shell-dashboard--frontmatter file))
         (id (cdr (assoc "session_id" fm))))
    (when (and id (not (string-empty-p id)))
      (list :id id
            :cwd (or (cdr (assoc "working_directory" fm))
                     default-directory)
            :agent (or (cdr (assoc "agent" fm)) "Agent")
            :opened (my/agent-shell-dashboard--parse-time
                     (cdr (assoc "started" fm)))
            :file file))))

(defun my/agent-shell-dashboard--org-property (name)
  "Return the value of `#+PROPERTY: NAME value' in the current buffer."
  (save-excursion
    (goto-char (point-min))
    (when (re-search-forward
           (format "^#\\+PROPERTY:[ \t]+%s[ \t]+\\(.+\\)$"
                   (regexp-quote name))
           nil t)
      (string-trim (match-string 1)))))

(defun my/agent-shell-dashboard--org-keyword (name)
  "Return the value of `#+NAME: value' in the current buffer."
  (save-excursion
    (goto-char (point-min))
    (when (re-search-forward
           (format "^#\\+%s:[ \t]+\\(.+\\)$" (regexp-quote name))
           nil t)
      (string-trim (match-string 1)))))

(defun my/agent-shell-dashboard--parse-org-transcript (file)
  "Parse org transcript FILE into a dashboard session plist.
Newer files carry the agent-shell session id in a `Session_ID' property
\(see `my/agent-shell-org-transcript-add-session-id'); older ones have
none, so `:id' is nil and the dashboard falls back to opening FILE."
  (with-temp-buffer
    (insert-file-contents file nil 0 8192)
    (let ((id (my/agent-shell-dashboard--org-property "Session_ID"))
          (cwd (my/agent-shell-dashboard--org-property
                "Working_Directory"))
          (agent (my/agent-shell-dashboard--org-property "Agent"))
          (date (my/agent-shell-dashboard--org-keyword "DATE")))
      (when (or id cwd agent)
        (list :id (and id (not (string-empty-p id)) id)
              :cwd (or cwd default-directory)
              :agent (or agent "Agent")
              :opened (my/agent-shell-dashboard--parse-time date)
              :file file)))))

(defun my/agent-shell-dashboard--transcript-files (dirs)
  "Return (FILE . MTIME) pairs for .md/.org files in DIRS, newest first."
  (let (files)
    (dolist (dir dirs)
      (dolist (file (ignore-errors
                      (directory-files dir t "\\.\\(?:md\\|org\\)\\'")))
        (when (file-regular-p file)
          ;; 文件可能在扫描与 stat 之间被 gc/外部进程删除; attrs 为 nil 时跳过,
          ;; 否则抛错会被上层 ignore-errors 吞掉, 整个 Recent 段静默消失.
          (when-let* ((attrs (file-attributes file)))
            (push (cons file
                        (float-time
                         (file-attribute-modification-time attrs)))
                  files)))))
    (sort files (lambda (a b) (> (cdr a) (cdr b))))))

(defun my/agent-shell-dashboard--transcript-dirs ()
  "Return transcript directories to scan.
Delegates to `my-agent-shell-transcript-dirs' so the dashboard follows
`agent-shell-dot-subdir-function', the cache layout, legacy
`.agent-shell/transcripts' directories, and the org-transcript fallback."
  (my-agent-shell-transcript-dirs))

(defun my/agent-shell-dashboard--recent-sessions ()
  "Return recent sessions from cache and legacy transcript dirs.
Kick off a background refresh of external CLI transcripts first
\(idempotent, throttled), then scan; the export's sentinel re-renders
the dashboard when new transcripts land.  Newest first, excluding live
sessions and duplicate ids.  Entries from old org transcripts have no
`:id' and are still listed so the transcript can be opened with RET."
  (my/agent-shell-transcript-export-refresh)
  (let ((limit (or agent-shell-dashboard-recent-sessions-count 4))
        (live (if (fboundp 'agent-shell-dashboard--live-session-ids)
                  (agent-shell-dashboard--live-session-ids)
                (make-hash-table :test 'equal)))
        (seen (make-hash-table :test 'equal))
        (out '()))
    (catch 'done
      (dolist (entry (my/agent-shell-dashboard--transcript-files
                      (my/agent-shell-dashboard--transcript-dirs)))
        (let* ((file (car entry))
               (session (ignore-errors
                          (if (string-suffix-p ".org" file)
                              (my/agent-shell-dashboard--parse-org-transcript
                               file)
                            (my/agent-shell-dashboard--parse-md-transcript
                             file))))
               (id (plist-get session :id)))
          (when (and session
                     (or (null id)
                         (and (not (gethash id live))
                              (not (gethash id seen)))))
            ;; 先判上限再 push: limit=0 时直接返回空 (原写法 push 后才判会漏 1 条).
            (when (>= (length out) limit) (throw 'done nil))
            (when id (puthash id t seen))
            (push (plist-put session :time (cdr entry)) out)))))
    (nreverse out)))

(defun my/agent-shell-dashboard--resume-recent (session)
  "Resume SESSION, or visit its transcript when it has no session id.
Sessions with an id resume in their working directory via
`agent-shell-resume-session'; old org transcripts (no `Session_ID')
open as a plain file."
  (let ((id (plist-get session :id))
        (file (plist-get session :file)))
    (cond
     ((and id (not (string-empty-p id)))
      (let ((default-directory (or (plist-get session :cwd)
                                   default-directory)))
        (agent-shell-resume-session id)))
     (file (find-file-other-window file))
     (t (user-error "Session has no id to resume")))))

;;; ---------- 4b. 外部 CLI 会话转录导入 (ltclaude/ltcodex/ltomp/ltopencode) ----------
;; 终端里的四个 LiteLLM wrapper 各自把会话存在原生格式里 (claude/codex 是
;; jsonl, omp 是 jsonl+sqlite, opencode 是 sqlite).  `agent-transcript-export.py'
;; (app_config/litellm/) 把它们翻译成 agent-shell org 转录, 写进
;; ~/.cache/agent-shell/<项目>/transcripts/import-<agent>-<id>.org, 头部带
;; Session_ID/Agent/Source 属性.  这里在 dashboard 扫描前惰性触发一次导出
;; (幂等: 无变化零写入), 使外部会话与 agent-shell 自己的会话同列显示, RET
;; 直接经 `agent-shell-resume-session' 恢复; agent-recall 的 ripgrep 索引
;; 同样覆盖这些文件.
(defcustom my-agent-shell-transcript-export-command
  (list "python3"
        (expand-file-name
         "app_config/litellm/agent-transcript-export.py"
         (or (locate-dominating-file default-directory "app_config")
             "~/debian_setup/"))
        "--quiet")
  "Command refreshing external CLI session transcripts before a scan."
  :type '(repeat string)
  :group 'my/agent-shell)

(defvar my-agent-shell-transcript-export-last-run 0
  "Time of the last export refresh; throttles repeated scans.")

(defvar my-agent-shell-transcript-export--process nil
  "Live background export process, or nil; dedups concurrent launches.")

(defun my/agent-shell-transcript-export--sentinel (proc _event)
  "Handle export PROC completion: refresh the dashboard or report failure."
  (when (memq (process-status proc) '(exit signal))
    (setq my-agent-shell-transcript-export--process nil)
    (let ((status (process-exit-status proc))
          (buf (process-buffer proc)))
      (when (buffer-live-p buf)
        (let ((output (with-current-buffer buf
                        (string-trim (buffer-string)))))
          (kill-buffer buf)
          (if (zerop status)
              ;; 导出落地后重渲染, 让新转录无需手动 g 即可出现.
              ;; 渲染里的 refresh 受 300s 节流, 不会再次启动导出.
              (when (and (fboundp 'agent-shell-dashboard-refresh)
                         (bound-and-true-p agent-shell-dashboard-buffer-name)
                         (get-buffer agent-shell-dashboard-buffer-name))
                (agent-shell-dashboard-refresh))
            (message "agent-transcript-export failed: %s"
                     (if (string-empty-p output)
                         (format "exit status %s" status)
                       output))))))))

(defun my/agent-shell-transcript-export-refresh (&optional force)
  "Start `my-agent-shell-transcript-export-command' in the background.
Skipped when it ran within the last 300 seconds (FORCE bypasses the
throttle) or when an earlier export is still running.  Returns non-nil
when a new process was started.  The export reads the whole external
CLI session store, so it must never run synchronously on the dashboard
render path; the sentinel refreshes the dashboard once it finishes.
Failures are reported in the echo area but never block the dashboard."
  (when (and (or force
                 (> (float-time)
                    (+ my-agent-shell-transcript-export-last-run 300)))
             (or (null my-agent-shell-transcript-export--process)
                 (not (process-live-p
                       my-agent-shell-transcript-export--process))))
    (setq my-agent-shell-transcript-export-last-run (float-time))
    (let ((default-directory "~/"))
      (condition-case err
          (progn
            (setq my-agent-shell-transcript-export--process
                  (make-process
                   :name "agent-transcript-export"
                   :buffer " *agent-transcript-export*"
                   :command my-agent-shell-transcript-export-command
                   :noquery t
                   :sentinel #'my/agent-shell-transcript-export--sentinel))
            t)
        (error
         (message "agent-transcript-export failed: %s"
                  (error-message-string err))
         nil)))))

;; org-transcript 只写 org-id (#+PROPERTY 里没有会话 ID), dashboard
;; 无法据此恢复. 在生成头部时补上 agent-shell 的 session id; 只影响之后
;; 新建的转录. 同时用 Session_ID 是否存在做幂等保护.
(defun my/agent-shell-org-transcript-add-session-id (header)
  "Return org transcript HEADER with a resumable `Session_ID' property."
  (let ((id (ignore-errors
              (map-nested-elt (and (boundp 'agent-shell--state)
                                   agent-shell--state)
                              '(:session :id)))))
    (if (and id
             (not (string-empty-p id))
             (not (string-match-p "^#\\+PROPERTY:[ \t]+Session_ID"
                                  header)))
        (replace-regexp-in-string
         "^\\(#\\+PROPERTY:[ \t]+Working_Directory[^\n]*\\)$"
         (concat "\\1\n#+PROPERTY: Session_ID " id)
         header t)
      header)))

(defun my-agent-shell-dashboard-resume-session ()
  "Start a shell with the session picker, for the dashboard's `R' key.
Binds `agent-shell-session-strategy' to `prompt' so the agent's ACP
`session/list' picker is always offered, independent of the global
strategy.  Agents that cannot list sessions just start a new shell;
the picker lists sessions of the current project directory."
  (interactive)
  (let ((agent-shell-session-strategy 'prompt))
    (agent-shell-new-shell)))

;;; ---------- 4. agent-shell-dashboard：落地页 ----------
(use-package agent-shell-dashboard
  :vc (:url "https://github.com/wandersoncferreira/agent-shell-dashboard" :rev :newest)
  :after agent-shell
  ;; :bind ("C-z d" . agent-shell-dashboard)
  :config
  ;; 摘要命令默认是 ("claude" "-p" "--allowed-tools" ""); 改用 LiteLLM 包装,
  ;; 避免走错账号或额度. "--allowed-tools" "" 禁止摘要进程调用任何工具, 建议保留
  ;; (包装器不透传参数时再去掉). 此命令用于 dashboard 里按 a 生成"结论"报告;
  ;; 下面的 excerpt-function 若保持为 excerpt-tail, "Needs you" 行不会调用它.
  ;; 浪费 Token
  ;; (setopt agent-shell-dashboard-summary-command
  ;;         (list (expand-file-name "~/.local/bin/ltclaude") "-p" "--allowed-tools" ""))

  ;; "Needs you" 行默认会后台调用摘要命令生成摘要; 不想要就用原文结尾.
  ;; 想改用 LLM 摘要, 删掉这一行即可 (恢复默认 excerpt-summary).
  (setopt agent-shell-dashboard-excerpt-function #'agent-shell-dashboard-excerpt-tail
          ;; 最近 6 条太少 (尤其外部 CLI 会话导出后), 放到 20 条.
          agent-shell-dashboard-recent-sessions-count 20)

  ;; Recent sessions: 自带扫描器假设
  ;;   1) 转录在 <项目>/.agent-shell/transcripts/*.md;
  ;;   2) 头部是 `**Session ID:** value'.
  ;; 本机两者都不成立: agent-shell-dot-subdir-function 把数据改到
  ;; ~/.cache/agent-shell/<项目>/transcripts, 当前版本写的是 YAML
  ;; frontmatter (session_id:), org-transcript 还会写 .org. 因此自带扫描器
  ;; 永远返回空. 下面自己扫缓存目录 + 旧项目目录, 并分别解析两种格式.
  ;; 新写的 .org 通过 advice 补 `#+PROPERTY: Session_ID' 后即可恢复;
  ;; advice 生效前的旧 .org 没有会话 ID, RET 改为直接打开转录文件.

  (setopt agent-shell-dashboard-recent-sessions-function
          #'my/agent-shell-dashboard--recent-sessions
          agent-shell-dashboard-resume-recent-function
          #'my/agent-shell-dashboard--resume-recent
          ;; R (重新打开已关闭会话): 默认 `agent-shell-resume-session' 要手输
          ;; ID; 改为按 `prompt' 策略启动 shell, 由 agent 的 `session/list'
          ;; 弹会话选择器. 选择器只列当前项目目录 (dashboard buffer 的
          ;; `default-directory') 的会话.
          agent-shell-dashboard-resume-session-function
          #'my-agent-shell-dashboard-resume-session)

  (with-eval-after-load 'agent-shell-org-transcript
    (advice-add 'agent-shell--org-transcript-header :filter-return
                #'my/agent-shell-org-transcript-add-session-id))

  ;; 可选：作为启动页
  ;; (setq initial-buffer-choice #'agent-shell-dashboard)

  ;; dashboard 加载时若管理器尚未加载, 就不会挂"管理器刷新→dashboard 刷新"的
  ;; advice; 管理器加载后再补一次（--install-hooks 是幂等的）
  (with-eval-after-load 'agent-shell-manager
    (agent-shell-dashboard--install-hooks)))

;; 任意 buffer 快速打开/关闭 dashboard (toggle, 类似 , b b):
;;   - evil normal/visual 态: ", s d" (Shell Dashboard)
;;   - emacs 态: "C-c o d" (Open Dashboard)
;; 当前 buffer 已是 dashboard 时再按一次, 经 `my-switch-to-previous-buffer'
;; 回到刚才的 buffer; 否则打开/切换到 dashboard.
;; dashboard 是包自带 autoload; agent-shell 已加载时 use-package 的
;; :after 会提前加载它. 先 require agent-shell 再调用: 否则 autoload
;; 加载 dashboard 的过程中会触发 :after 处理器重入同一个文件, 把包
;; 求值两次.
(defun my-agent-shell-dashboard ()
  "Toggle the agent-shell dashboard.
In a dashboard buffer, return to the previous buffer like
`my-switch-to-previous-buffer'.  Otherwise require `agent-shell'
first so the dashboard's `use-package :after' handler cannot
re-enter the dashboard file while its autoload is still loading it.
Call the dashboard with `call-interactively':
`agent-shell-dashboard' only displays itself when called
interactively, and a plain call from this wrapper counts as a Lisp
call, which renders the dashboard but never shows it."
  (interactive)
  (if (eq major-mode 'agent-shell-dashboard-mode)
      (my-switch-to-previous-buffer)
    (require 'agent-shell)
    (call-interactively #'agent-shell-dashboard)))

;; `my-comma-leader-def' 是宏且定义于 init-evil.el; 运行期再展开, 避免
;; init-ai.el 单独字节编译时把宏调用编成普通函数调用 (同 init-ide.el).
(with-eval-after-load 'init-evil
  (eval (macroexpand
         '(my-comma-leader-def
           "sd" #'my-agent-shell-dashboard))))
(global-set-key (kbd "C-c o d") #'my-agent-shell-dashboard)


(use-package agent-review
  :vc (:url "https://github.com/nineluj/agent-review" :rev :newest)
  :after agent-shell)

(defun my-permission-menu-anywhere ()
  "Jump to the current permission requester's session window and open the menu.
With `agent-shell-prefer-viewport-interaction', jump to its viewport,
creating one when the session has none yet."
  (interactive)
  (let* ((queue (bound-and-true-p agent-shell-permission-transient--queue))
         ;; 跟随菜单当前请求 (--current) 而非队首: 菜单按 --current 算目标窗口,
         ;; 跳队首会在导航过后与菜单不一致, 触发 owner-context 报错.
         (req (or (bound-and-true-p agent-shell-permission-transient--current)
                  (car queue)))
         (shell (and req (agent-shell-permission-transient--request-shell-buffer req)))
         (prefer (and (bound-and-true-p agent-shell-prefer-viewport-interaction)
                      (my/agent-shell-shell-buffer-p shell)))
         (buf (if prefer
                  (progn
                    (my/agent-shell-goto-viewport shell)
                    (or (agent-shell-viewport--buffer :shell-buffer shell
                                                      :existing-only t)
                        shell))
                shell)))
    (unless buf (user-error "没有待处理的权限请求"))
    (let ((window (or (get-buffer-window buf t)
                      (display-buffer buf '(display-buffer-use-some-window)))))
      (unless window (user-error "无法显示权限请求所在的 buffer"))
      (select-window window)
      (call-interactively #'agent-shell-permission-transient-menu))))

(global-set-key (kbd "C-c P") #'my-permission-menu-anywhere)


(defun my/agent-shell-gc-protect-viewport (shell)
  "Protect SHELL when its viewport is on screen or has an unsent draft.
`agent-shell-gc' only inspects the shell buffer: whether it is displayed
and whether its prompt has unsubmitted text.  With
`agent-shell-prefer-viewport-interaction' the shell stays hidden; the
viewport is what the user sees and where a draft is typed, so a sweep
could otherwise close a session in front of the user and drop its draft.
As in `agent-shell-gc-protect-pending-input-p', whitespace alone is not
a draft: core gives every compose buffer a layout newline unless
`agent-shell-header-style' is `graphical'."
  (when (and agent-shell-prefer-viewport-interaction
             (fboundp 'agent-shell-viewport--buffer))
    (when-let* ((viewport (agent-shell-viewport--buffer :shell-buffer shell
                                                       :existing-only t)))
      (or (get-buffer-window viewport 'visible)
          (with-current-buffer viewport
            (and (derived-mode-p 'agent-shell-viewport-edit-mode)
                 (not (string-empty-p
                       (string-trim (buffer-substring-no-properties
                                     (point-min) (point-max)))))))))))

(defvar my/agent-shell-gc-settings nil
  "Enable-time `agent-shell-gc' settings currently in effect.
`agent-shell-gc-poll-interval' is fixed when the sweep timer is created
and `agent-shell-gc-store-file' is read when the mode is enabled.")

(defun my/agent-shell-gc-enable ()
  "Enable `agent-shell-gc-mode', restarting it only when its settings changed.
Enabling an already enabled mode is not idempotent: it adds a second
sweep timer and drops the reference to the first, which not even
disabling the mode can cancel.  A sweep timer also keeps the poll
interval it was created with.  So leave a running mode alone unless
`my/agent-shell-gc-settings' changed, and otherwise restart it cleanly."
  (let ((settings (list agent-shell-gc-poll-interval agent-shell-gc-store-file)))
    (unless (and agent-shell-gc-mode (equal settings my/agent-shell-gc-settings))
      (when agent-shell-gc-mode
        (agent-shell-gc-mode -1))
      ;; Cancel sweep timers leaked by an earlier enable-while-enabled.
      (dolist (timer (copy-sequence timer-list))
        (when (eq (timer--function timer) 'agent-shell-gc--sweep)
          (cancel-timer timer)))
      (agent-shell-gc-mode 1)
      (setq my/agent-shell-gc-settings settings))))

;; 垃圾清理
(use-package agent-shell-gc
  :vc (:url "https://github.com/izeigerman/agent-shell-gc" :rev :newest)
  :after agent-shell
  :config
  (setq agent-shell-gc-idle-session-ttl (* 3 24 60 60))     ; 3 days (default: 1 day)
  (setq agent-shell-gc-idle-worktree-ttl (* 7 24 60 60))    ; 7 days (default: nil, 不清理)
  (setq agent-shell-gc-poll-interval (* 5 60))              ; 5 min (default: 60 s)
  (setq agent-shell-gc-store-file "~/.cache/emacs/agent-shell-gc/state.eld")
  ;; viewport-first 下, 在屏的是 viewport 而非 shell, 草稿也在 viewport 里.
  (add-to-list 'agent-shell-gc-session-protect-functions
               #'my/agent-shell-gc-protect-viewport)
  ;; 重复加载本文件时不再叠加 sweep 定时器; 轮询间隔或存储文件改了才会重启.
  (my/agent-shell-gc-enable))

(defun my-agent-recall--cache-transcript-dirs (&optional root)
  "Return agent-recall entries for cached transcripts under ROOT.
ROOT defaults to `my-agent-shell-data-directory'."
  (mapcar (lambda (dir)
            (list :dir dir
                  :project
                  (file-name-nondirectory
                   (directory-file-name
                    (file-name-directory dir)))))
          (my-agent-shell--cache-transcript-dirs root)))

(defun my-agent-recall--project-for-dir (dir)
  "Return the project name for transcript DIR, or nil for per-file lookup.
Recognises the cache layout `<root>/<project>/transcripts' and legacy
`<project>/.agent-shell/transcripts'.  Other layouts (such as the
org-transcript fallback directory) return nil so agent-recall derives
the project from each transcript header."
  (let* ((dir (directory-file-name (expand-file-name dir)))
         (name (file-name-nondirectory dir))
         (parent (directory-file-name (file-name-directory dir))))
    (cond
     ((not (string= name "transcripts")) nil)
     ((string= (file-name-nondirectory parent) ".agent-shell")
      (file-name-nondirectory
       (directory-file-name (file-name-directory parent))))
     (t (file-name-nondirectory parent)))))

(defvar my-agent-recall--managed-transcript-dirs nil
  "Entries most recently added to `agent-recall-extra-transcript-dirs'.
Tracked so a refresh replaces stale auto entries when the resolved
transcript directories change, while keeping user-configured ones.")

(defun my-agent-recall-refresh-transcript-dirs (&rest _)
  "Refresh `agent-recall-extra-transcript-dirs' from agent-shell dirs.
Resolved directories come from `my-agent-shell-transcript-dirs', which
follows `agent-shell-dot-subdir-function' and keeps the legacy/default
locations.  Previously auto-added entries are replaced; user-configured
entries are preserved across reload and reindex."
  (let* ((managed
          (mapcar (lambda (dir)
                    (list :dir dir
                          :project (my-agent-recall--project-for-dir dir)))
                  (my-agent-shell-transcript-dirs)))
         (user (cl-remove-if
                (lambda (entry)
                  (member entry my-agent-recall--managed-transcript-dirs))
                agent-recall-extra-transcript-dirs)))
    (setq my-agent-recall--managed-transcript-dirs managed
          agent-recall-extra-transcript-dirs
          (delete-dups (append managed user)))))

(defun my-agent-recall--display-buffer-viewport (orig buffer)
  "Advice for `agent-recall--display-buffer': navigate, don't compose.
When BUFFER is a shell buffer and viewport interaction is enabled,
reuse or create its viewport like manager/dashboard instead of calling
ORIG.  The upstream function calls `agent-shell-viewport--show-buffer',
the compose entry, which pulls context from the current buffer and may
turn a view into an empty compose buffer.  Jumping to/resuming a
session is navigation."
  (if (and agent-shell-prefer-viewport-interaction
           (my/agent-shell-shell-buffer-p buffer))
      (my/agent-shell-goto-viewport buffer)
    (funcall orig buffer)))

(defun my-agent-recall--consult-globs ()
  "Return `agent-recall-file-patterns' as double-quoted ripgrep --glob args.
Double quotes are stripped correctly by consult's `split-string-and-unquote',
unlike the backslashes from `shell-quote-argument' (which rg then sees as a
literal \\*.md, matching nothing)."
  (mapconcat (lambda (pat) (format "--glob \"%s\"" pat))
             (agent-recall--file-patterns) " "))

(use-package agent-recall
  :ensure t
  ;; agent-recall 加载时会 (require 'agent-shell); 延迟到首次用时,
  ;; 避免把整个 `:after agent-shell' 栈拖进启动流程.
  :defer t
  ;; 索引只是可重建的转录元数据, 放到 ~/.cache/emacs 下, 不污染 ~/.emacs.d;
  ;; 搜索用的符号链接目录由包在索引文件旁自动生成.
  :init
  (setq agent-recall-index-file
        (expand-file-name "~/.cache/emacs/agent-recall/index.el"))
  ;; 自动把会话 ID 写进转录头, 让 browse/resume 能直接恢复会话.
  :hook (agent-shell-mode . agent-recall-track-sessions)
  :config
  (my-agent-recall-refresh-transcript-dirs)
  ;; consult-ripgrep: 活搜索 + consult 预览; modified-desc: 恢复过的会话排最前.
  (setq agent-recall-search-function 'consult-ripgrep
        agent-recall-browse-sort 'modified-desc)
  ;; 上游 glob 用 `shell-quote-argument', 反斜杠被 consult 原样保留导致零命中;
  ;; override 成双引号修复. 该函数仅 consult 路径调用, 不影响其他后端, 且同时
  ;; 修好 search 与 search-live (后者 consult 已装时也回退到 consult-ripgrep).
  ;; 依赖包内 double-hyphen API, 上游改名时需跟进.
  (advice-add 'agent-recall--file-patterns-as-globs :override
              #'my-agent-recall--consult-globs)
  ;; 跳转/恢复会话改道到 viewport, 不走 compose 入口 (context 注入/清草稿).
  (advice-add 'agent-recall--display-buffer :around
              #'my-agent-recall--display-buffer-viewport)
  ;; 运行期可能出现新的项目目录, reindex 前重新扫描一次.
  (advice-add 'agent-recall-reindex :before
              #'my-agent-recall-refresh-transcript-dirs))

(provide 'init-ai)
;;; init-ai.el ends here
