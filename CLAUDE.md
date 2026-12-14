# Emacs 配置开发规则

本文件只保留无法机械检查的过程规则。静态检查已转移到 `make lint`
（CI 每次执行）与 `make compile`，见 Makefile 与 .github/workflows/test.yml。

## 0. 维护指南

- 当自动化检查规则变化时（如 make lint 增加新检查项），更新相应章节
- 当发现规则与实际冲突时，先在报告中说明，再更新文档
- 不要在此文件中记录可以通过代码或配置表达的规则

## 1. 通用规则

- 使用地道、符合 GNU 约定的 Emacs Lisp（docstring 约定由 `make lint`
  的 checkdoc 项强制；风格仍需人工）。
- 保持现有配置架构。
- 修改 Emacs 配置数据时用 Lisp 读写，不做字符串替换（例如提示历史文件）。
- 不要修改无关的配置文件。
- 避免不必要的包依赖。
- 除非明确要求，否则保持现有行为。

## 2. 代码质量（自动检查，无需人工逐条核对）

`make lint` 强制：

- 括号与语法：所有 .el 文件可被完整 read（原 `check-parens` 对字符
  字面量有误报，见 tests/lint.el）。
- Checkdoc：每个文件的实际 issue 数（计数见 tests/lint.el 的
  lint-count-checkdoc）不得超过 tests/checkdoc-baseline.eld 基线；
  基线经 `make lint-baseline` 重新生成。新增代码零新增债务，
  新文件必须零 issue。
- 过时函数：`make compile` 对 obsolete 警告硬失败
  （豁免见 tests/obsolete-whitelist.eld）。
- 包兼容性：lisp/ 里每个 use-package/require 必须在 elpa 或 site-lisp
  中可解析；site-lisp 头部的 Emacs 版本要求不得超过运行版本。
- 重复配置：重复 setq（同变量不同值）、重复 defun、同一键绑不同命令、
  重复 advice 一律失败（白名单 tests/dup-whitelist.eld）。键位只静态
  扫描顶层 form 的 define-key/global-set-key/evil-define-key/
  general-define-key/my-comma-leader-def 五种写法（global-set-key
  视作 define-key global-map）；嵌套或计算式绑定不在覆盖内。
- 测试脚本放置：ert-deftest 只允许出现在 tests/。

`make compile`（pre-commit 与 CI 已跑）继续报告 byte-compile 警告数；
当前基线 103，理想趋势是只减不增。新增代码不应引入新警告。变量与函数命名仍需人工留意。
init-hydra.el 文件尾部局部关闭了 docstrings-wide 警告（原因见该处注释）。

## 3. 测试

选型与范围：
- 对可测试函数使用 ERT。是否能用 ERT 的判断要有依据；
  可以用 ERT 的，使用 ERT。
- 不能用 ERT（依赖真实 daemon、窗口、定时器，或涉及交互行为）时，
  用 elate 沙箱实测（可用 `elate_run_script` 场景）或集成冒烟测试，
  并告知用户换了测试方法。
- "只修改某个文件"不自动等于"禁止新增测试"。
  如果补测试需要新增文件或超出修改范围，先询问，不要自行猜测。
- 对于测试要求和实际不符的，需要用户决断。

运行（怎么跑）：
- 经项目测试入口运行 ERT（入口内部可用 batch Emacs）。
- 启动/显示矩阵：`make test-matrix`（batch、直接 TTY、daemon、
  daemon+client；GUI 在 Xvfb 下跑，Emacs 无 X 支持或 Xvfb 缺失时 GUI 项
  SKIP；CI 的 setup-emacs 无 X，只跑 TTY/daemon，GUI 本地跑；
  `MATRIX_REQUIRE_GUI=1` 仅用于本地强制；pre-commit 不跑）。
- 交互场景：`make test-elate`（需要 elate；跑 `tests/elate/interactive.eld`，
  覆盖 post-command-hook、minibuffer/C-g、undo、keyboard macro；
  pre-commit/CI 不跑）。
- 隔离加载验证走项目自带 test/build 入口；没有入口时用 elate 沙箱。
- 有活 daemon/server 时，改完经 `emacsclient` eval 做只读确认；
  没有时用 `make test-matrix` 的隔离 daemon 或 elate 确认，不强行启动用户会话。
- 尽可能测试配置加载；检查依赖项和包可用性。
- 绝不在没有实际运行证据的情况下声称测试通过。

报告：
- 最终报告写明新增的 ERT/集成测试（或为什么不适合新增）
  以及剩余的 byte-compile 警告。

## 4. 代码审查

- 审查 Emacs 配置时用隔离 daemon（`make test-matrix`）或 elate 验证，
  避免污染用户活会话；需要交互行为（键、minibuffer、transient）时用 elate。
- `make test-matrix` 里 batch/daemon 通过**不等于**直接启动通过：
  `daemonp`、`noninteractive`、`display-graphic-p` 分支只在对应模式里才执行。
  例如 `lisp/init-elpa.el` 的 popup 被 `(not noninteractive)` 挡住，batch 下
  整段不跑，坏掉的 popup 表单在 batch 里永远不会报错。复审涉及这些分支时，
  对照矩阵的模式逐个确认（`tests/startup-matrix.sh` 的 `check_mode` 列表）。
- 无 X 支持或无 Xvfb 时，`gui-direct`、`daemon-gui-client`、
  `daemon-gui-client-late` 是 SKIP 而非失败，`display-graphic-p=t` 那半分支
  未被验证；矩阵结尾会打印 `unverified (GUI modes skipped)`。需要真验证时用
  `MATRIX_REQUIRE_GUI=1 make test-matrix`。
- 审查完整的 Git diff。
- 复审输入包含完整 diff、被改文件全文及其 require/加载链（含 elpa 包源码），
  不能只给 diff。
- 检查非预期的行为变更。
- 检查重复配置（已由 `make lint` 覆盖）。
- 检查加载顺序和依赖关系（依赖可解析已由 `make lint` 覆盖；
  加载顺序仍需人工）。
- 检查钩子和建议（advice）（重复 advice 已由 `make lint` 覆盖）。
- 检查 advice 是否仍必要、能否用 hook/配置替代，是否与上游修复重复。
- 检查宏展开与加载顺序：宏必须在调用前定义；确认
  `with-eval-after-load`/`eval-and-compile`/native-comp 的时机。
- 检查 ERT/集成测试是否写真实配置、elpa、网络或用户状态；
  测试必须使用临时目录/沙箱并清理。
- 涉及运行时行为的复审结论须附最小复现（ERT 或 elate 场景），
  主会话复现后再采纳。
- 检查版本条件与 `init.el` 的 minver 一致；当前最低版本是 30.1，
  不得写低于 30.1 的分支；若要升级 minver，先改 init.el 并清理旧分支。
- 检查性能影响。
- 报告潜在的兼容性问题。

## 5. Emacs 测试脚本与沙箱

- Emacs 的测试脚本放入该项目的 tests 目录。~/.emacs.d 项目即
  ~/.emacs.d/tests（位置由 `make lint` 强制）。
- 同时更新 Makefile、测试入口等相关文件。
- 交互式测试脚本（elate 场景等）不放进 Hook 自动执行；
  pre-commit 只跑批处理 make test。
- elate 沙箱：`tests/elate/harness.el` 把真实配置和 elpa 复制到 sandbox
  HOME；`make test-elate` 运行后检查真实 elpa 未被修改。
- `make test-matrix` / `make test-elate` 使用 GNU/Linux 工具特性
  （`timeout --kill-after`、`script -e`、`pgrep`、`find -quit`）.
- `make test-matrix` 是非交互的启动/显示矩阵；键、minibuffer、transient
  等交互行为仍用 elate，矩阵不能代替。

## 6. batch Emacs 例外

- 只读解析、括号检查、byte-compile 检查优先走项目入口或 `emacsclient`；两者都不可用时，才允许 ad-hoc `emacs --batch -Q`。
- 项目自带 test/build 入口（`make test`、`make test-matrix`、`make compile`）
  可以加载配置；本例外只限制 ad-hoc batch 检查。
- ad-hoc 检查必须带超时，不加载用户配置，不连接用户 daemon，不 load 被检查文件
  （byte-compile 检查除外：编译会求值被编译文件的部分顶层 form，
  如 require、eval-and-compile，做不到零执行）。
- 这是对"只用 emacsclient"规则的明确例外，仅限上述用途。

## 7. 第三方源码（site-lisp）

- 修改 site-lisp/ 第三方源码前，先说明上游项目/版本（文件头 Package-Version/URL
  或 git 历史）与本次本地改动范围，便于后续合并上游。
- 修改第三方源码时保留原有的 lexical-binding、Copyright/SPDX 头部和
  ;;;###autoload cookie，不要顺手补齐缺失的 header。
