# Emacs 配置开发规则

本文件只保留无法机械检查的过程规则. 静态检查已转移到 make lint(CI 每次执行)与 make compile, 见 Makefile 与 .github/workflows/test.yml.

## 0. 维护指南

- 自动化检查规则变化时(如 make lint 增加新检查项)更新相应章节.
- 跨项目的文档维护元规则见全局 ~/.claude/CLAUDE.md「维护指南」.

## 1. 通用规则

- 使用地道, 符合 GNU 约定的 Emacs Lisp(docstring 约定由 make lint 的 checkdoc 项强制, 风格仍需人工).
- 保持现有配置架构; 除非明确要求, 否则保持现有行为; 不修改无关的配置文件.
- 修改 Emacs 配置数据时用 Lisp 读写, 不做字符串替换(例如提示历史文件).
- 避免不必要的包依赖.

## 2. 代码质量(自动检查, 无需人工逐条核对)

静态检查项清单以 tests/lint.el 注释与 make lint / make compile 的失败输出为准, 不在此复述. 人工只需知道:

## 3. 测试

选型与范围:
- 能用 ERT 的用 ERT, 判断要有依据; 不能用 ERT(依赖真实 daemon, 窗口, 定时器或交互行为)时用 elate 沙箱实测或集成冒烟测试, 并告知用户换了测试方法.
- 「只修改某个文件」不自动等于「禁止新增测试」; 补测试需要新增文件或超出修改范围时, 先询问, 不自行猜测.

运行:
- ERT 经项目测试入口运行(入口内部可用 batch Emacs).
- 启动/显示矩阵: make test-matrix(batch, 直接 TTY, daemon, daemon+client; GUI 在 Xvfb 下跑, Emacs 无 X 支持或 Xvfb 缺失时 GUI 项 SKIP; CI 的 setup-emacs 无 X, 只跑 TTY/daemon; MATRIX_REQUIRE_GUI=1 仅用于本地强制; pre-commit 不跑). batch/daemon 通过不等价于直接启动通过及 GUI SKIP 的含义, 见 Instructions/review-checklist.org「验证环境」.
- 交互场景: make test-elate(覆盖 post-command-hook, minibuffer/C-g, undo, keyboard macro; pre-commit/CI 不跑); agent-shell 交互行为改动后跑对应的 make test-elate-* 场景(清单与断言契约见 Makefile 注释); 修改 tests/lint.el 后跑 make mutation 验证 lint 检查本身.
- 隔离加载验证走项目自带 test/build 入口, 没有入口时用 elate 沙箱.
- elate 输出按需取字段: elate run 加 --format human|tap 看摘要, --field NAME 取单字段, state --since TOKEN 取增量; 失败细节看 tests/elate/run.sh 打印的原始 JSON 路径或保存的沙箱日志路径, 不把整块 JSON state dump 读进上下文.
- 有活 daemon/server 时, 改完经 emacsclient eval 做只读确认; 没有时用 make test-matrix 的隔离 daemon 或 elate 确认, 不强行启动用户会话.
- 尽可能测试配置加载; 检查依赖项和包可用性.
- 绝不在没有实际运行证据的情况下声称测试通过.

报告: 最终报告写明新增的 ERT/集成测试(或为什么不适合新增)以及剩余的 byte-compile 警告.

## 4. 代码审查

审查约束清单在 Instructions/review-checklist.org. 可见性按通道而定: Claude Code 的 /code-review, 普通子代理与 fork 启动时加载本文件(Explore/Plan 类内置只读代理不加载), codex/ltcodex 只读 AGENTS.md; 因此调用任何审查通道时都必须把该清单显式传给审查方. 审查工具与模型选择见全局 CLAUDE.md 路由表.

## 5. Emacs 测试脚本与沙箱

- 测试脚本放入项目的 tests 目录(~/.emacs.d 项目即 ~/.emacs.d/tests, 位置由 make lint 强制); 同时更新 Makefile, 测试入口等相关文件.
- 交互式测试脚本(elate 场景等)不放进 git hook 自动执行; pre-commit 只跑批处理 make test.
- elate 沙箱: tests/elate/harness.el 把真实配置和 elpa 复制到 sandbox HOME; make test-elate 运行后检查真实 elpa 未被修改.
- tests/elate/run.sh 失败时只打印摘要和失败断言; 完整 JSON 写到 /tmp/elate-fail-*.json, 失败沙箱日志复制到同名 .logs/ 目录, 并在最后打印路径(可用 ELATE_FAIL_LOG_DIR 改目录).
- 写或改 .eld 用 Write/Edit, 不用 shell heredoc 拼带引号的代码; 局部修改用 Edit. 嵌套字符串/正则用 rx, regexp-quote, string-prefix-p, 优先写 .eld 裸 form 避开 JSON 双重转义.
- .el/.eld/.json/.py/.sh 写入后由 post_script_check hook 自动做廉价语法检查(check-parens, elate convert, json/ast 解析); hook 不可用时起沙箱前手动检查.
- make test-matrix / make test-elate 使用 GNU/Linux 工具特性(timeout --kill-after, script -e, pgrep, find -quit).
- make test-matrix 是非交互的启动/显示矩阵; 键, minibuffer, transient 等交互行为仍用 elate, 矩阵不能代替.

## 6. batch Emacs 例外

- 只读解析, 括号检查, byte-compile 检查优先走项目入口或 emacsclient; 两者都不可用时, 才允许 ad-hoc emacs --batch -Q.
- 项目自带 test/build 入口(make test, make test-matrix, make compile)可以加载配置; 本例外只限制 ad-hoc batch 检查.
- ad-hoc 检查必须带超时, 不加载用户配置, 不连接用户 daemon, 不 load 被检查文件(byte-compile 检查除外: 编译会求值被编译文件的部分顶层 form, 如 require, eval-and-compile, 做不到零执行).
- 这是对「只用 emacsclient」规则的明确例外, 仅限上述用途.
