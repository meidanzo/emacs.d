# Emacs 配置开发规则

本文件只保留无法机械检查的过程规则。静态检查已转移到 `make lint`
（CI 每次执行）与 `make compile`，见 Makefile 与 .github/workflows/test.yml。

## 0. 维护指南

- 当自动化检查规则变化时（如 make lint 增加新检查项），更新相应章节
- 跨项目的文档维护元规则见全局 ~/.claude/CLAUDE.md「维护指南」

## 1. 通用规则

- 使用地道、符合 GNU 约定的 Emacs Lisp（docstring 约定由 `make lint`
  的 checkdoc 项强制；风格仍需人工）。
- 保持现有配置架构。
- 修改 Emacs 配置数据时用 Lisp 读写，不做字符串替换（例如提示历史文件）。
- 不要修改无关的配置文件。
- 避免不必要的包依赖。
- 除非明确要求，否则保持现有行为。

## 2. 代码质量（自动检查，无需人工逐条核对）

静态检查项清单以 tests/lint.el 注释与 `make lint` / `make compile` 的
失败输出为准，不在此复述。人工只需知道三类信息：

- 基线/白名单：checkdoc 基线 tests/checkdoc-baseline.eld（`make
  lint-baseline` 重生成）；byte-compile 警告总数基线
  tests/bytecompile-baseline（`make compile-baseline` 重生成，只减不增）；
  obsolete 豁免 tests/obsolete-whitelist.eld；重复配置白名单
  tests/dup-whitelist.eld。新增代码零新增债务，新文件必须零 issue。
- lint 覆盖缺口：键绑定重复检测只扫顶层 form（写法清单见 tests/lint.el），
  嵌套或计算式绑定不在覆盖内；变量与函数命名无自动检查。
- 例外：init-hydra.el 文件尾部局部关闭了 docstrings-wide 警告（原因见
  该处注释）。

## 3. 测试

选型与范围：
- 对可测试函数使用 ERT。是否能用 ERT 的判断要有依据；
  可以用 ERT 的，使用 ERT。
- 不能用 ERT（依赖真实 daemon、窗口、定时器，或涉及交互行为）时，
  用 elate 沙箱实测（可用 `elate_run_script` 场景）或集成冒烟测试，
  并告知用户换了测试方法。
- "只修改某个文件"不自动等于"禁止新增测试"。
  如果补测试需要新增文件或超出修改范围，先询问，不要自行猜测。

运行（怎么跑）：
- 经项目测试入口运行 ERT（入口内部可用 batch Emacs）。
- 启动/显示矩阵：`make test-matrix`（batch、直接 TTY、daemon、
  daemon+client；GUI 在 Xvfb 下跑，Emacs 无 X 支持或 Xvfb 缺失时 GUI 项
  SKIP；CI 的 setup-emacs 无 X，只跑 TTY/daemon，GUI 本地跑；
  `MATRIX_REQUIRE_GUI=1` 仅用于本地强制；pre-commit 不跑）。
- 交互场景：`make test-elate`（需要 elate；跑 `tests/elate/interactive.eld`，
  覆盖 post-command-hook、minibuffer/C-g、undo、keyboard macro；
  pre-commit/CI 不跑）。
- agent-shell 交互行为改动后，跑对应的 `make test-elate-*` 场景目标
  （清单与断言契约见 Makefile 注释；与 `test-elate` 同一沙箱契约，
  pre-commit/CI 同样不跑）；修改 tests/lint.el 后跑 `make mutation`
  验证 lint 检查本身。
- 隔离加载验证走项目自带 test/build 入口；没有入口时用 elate 沙箱。
- 有活 daemon/server 时，改完经 `emacsclient` eval 做只读确认；
  没有时用 `make test-matrix` 的隔离 daemon 或 elate 确认，不强行启动用户会话。
- 尽可能测试配置加载；检查依赖项和包可用性。
- 绝不在没有实际运行证据的情况下声称测试通过。

报告：
- 最终报告写明新增的 ERT/集成测试（或为什么不适合新增）
  以及剩余的 byte-compile 警告。

## 4. 代码审查

本节是审查方（/code-review、codex/ltcodex 或独立复审子代理）的项目附加约束。
可见性按通道而定：Claude Code 的 /code-review、普通子代理与 fork 启动时
均加载本文件（Explore/Plan 类内置只读代理不加载）；codex/ltcodex 只读
AGENTS.md，看不到本文件。对看不到本文件的通道，调用审查时必须把本节
相关条目显式传给审查方；审查工具与模型选择见全局 CLAUDE.md 路由表。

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
- 检查加载顺序（依赖可解析已由 `make lint` 覆盖）。
- 检查 advice 是否仍必要、能否用 hook/配置替代，是否与上游修复重复。
- 检查宏展开与加载顺序：宏必须在调用前定义；确认
  `with-eval-after-load`/`eval-and-compile`/native-comp 的时机。
- 检查 ERT/集成测试是否写真实配置、elpa、网络或用户状态；
  测试必须使用临时目录/沙箱并清理。
- 涉及运行时行为的复审结论须附最小复现（ERT 或 elate 场景），
  主会话复现后再采纳。
- 检查版本条件与 `init.el` 的 minver 一致（数值以 init.el 声明为准，
  文档不写死）；不得写低于 minver 的分支；若要升级 minver，先改
  init.el 并清理旧分支。
- 检查性能影响。
- 报告潜在的兼容性问题。

## 5. Emacs 测试脚本与沙箱

- Emacs 的测试脚本放入该项目的 tests 目录。~/.emacs.d 项目即
  ~/.emacs.d/tests（位置由 `make lint` 强制）。
- 同时更新 Makefile、测试入口等相关文件。
- 交互式测试脚本（elate 场景等）不放进 git hook 自动执行；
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
