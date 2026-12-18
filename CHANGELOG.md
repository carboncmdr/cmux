# Changelog

All notable changes to cmux are documented here.

## [Unreleased]

### 变更（AGENTS.md 角色口径改为四级 agentLeader / projLeader / agentWorker / projWorker，2026-12-18）

- **为什么改**：用户 2026-12-18 重定义全团队会话角色——`subLeader` 更名 `projLeader`，`Worker` 按所属项目拆成 `agentWorker` / `projWorker`，子项目会话改用 `<项目名>-projLeader` / `<项目名>-projWorker` 命名、不用负责人名字；本仓 `AGENTS.md` 里的三级口径已过期。
- **改了什么**：`AGENTS.md`「你的角色」节把本项目主工作区 main 的角色改为 projLeader、非 main 分支 worktree 改为 projWorker（并补上「不合并 PR、不发版」的边界），规则索引表术语同步为「agentLeader / projLeader / agentWorker / projWorker 分工」。
- **回归检查**：只改角色表述，项目硬约束、验证要求、构建与发布流程一字未动；版本号不动（文档类改动，不触发 bump / 发版）。

## [0.65.2.2-r38] - 2026-12-17

### 修复（锁屏在 macOS 26 上完全失效：`CGSession` 被系统删除，2026-12-17）

- **为什么改**：用户装 r37 后按 ⌘L 毫无反应，Sleepy Mode 的「Lock Mac」按钮同样是死的。根因不在 r37 的分派逻辑：`SleepyPowerControls.lockMacNow()` 调的是 `/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession -suspend`，本机 macOS 26.5.2（25F84）上该二进制**已被彻底删除**（不是搬家：`find /System/Library /usr/bin -maxdepth 5 -name CGSession` 无结果）；`SystemCommandRunner` 对启动失败静默（`try? process.run()`），所以表现是「按了没反应」而不是报错。旧系统上 `CGSession` 仍然存在，只是 macOS 26 起没了。
- **改了什么**：① `Sources/SleepyPowerControls.swift` 新增 `SystemLoginLock`（实现 `SleepyLoginLocking`），锁屏改为三级回退——先 `dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/A/login")` + `dlsym("SACLockScreenImmediate")` 同步调用（macOS 26 上符号仍在，无需 sudo、无需辅助功能权限；返回 0 视为已处理，不再叠加后面的机制，非 0 才继续回退）；取不到符号 → 旧系统的 `CGSession -suspend`（先 `isExecutableFile` 探测，避免又一次静默失败）；再兜底 `/usr/bin/pmset displaysleepnow`（只有配了「睡眠后立即要求密码」才有锁屏语义，故放最后）；② `Sources/SleepyPowerControlling.swift` 新增 `SleepyLoginLocking` 协议作为注入接缝（`lockThroughLoginFramework()` / `hasLegacySessionHelper()`），`SleepyPowerControls.init` 多一个 `loginLock:` 参数（默认 `SystemLoginLock()`），两级机制都能用假实现驱动。
- **怎么验证**：`swiftc -typecheck` 过 `SystemLoginLock` 独立片段（`dlopen` / `dlsym` / `@convention(c)` 转换）；`swiftc -parse -enable-bare-slash-regex` 过全部改动 Swift 文件（与 PR `checks` 同口径）；本机 macOS 26.5.2 实测 `login.framework` 的 `SACLockScreenImmediate` 符号存在、`CGSession` 路径不存在；真编译与单元测试由 CI 的 `build-macos` / `unit-tests` 执行。功能验证待装 r38：⌘L、菜单「cmux → Lock Screen」、命令面板同名项都应立刻进登录锁屏；Sleepy Mode 的「Lock Mac」同样恢复。
- **边界**：① `SACLockScreenImmediate` 是私有 API（`login.framework`），Apple 若在后续系统移除该符号会自动落到后两级，不会静默失效（三级都失败才无声，且此时 `pmset` 兜底仍有可见反馈——屏幕熄灭）；② 只改锁屏机制，不动 r37 的快捷键分派、配置与命令面板；③ 不改 `SystemCommandRunner` 的静默语义（影响面太大，另评）。

## [0.65.2.2-r37] - 2026-12-16

### 新增（App 内置「锁屏」动作，`shortcuts.bindings.lockScreen` 可绑定，2026-12-16）

- **为什么改**：用户把系统锁屏快捷键设成 ⌘L（`NSGlobalDomain` 的 `NSUserKeyEquivalents` 里 `"Lock Screen" = "@l"`），在 Ghostty 等 App 里有效，在 cmux 终端里无效。根因不是配置：终端聚焦时 `AppDelegate.cmux_performKeyEquivalent` 先把带 Cmd 的键交给主菜单，未命中再交给 Ghostty 的 `performKeyEquivalentAfterMenuMiss`，该方法对「无 Ghostty 绑定」的 Cmd 组合 `keyDown` 后直接返回 true——事件被吞，App 层菜单等效键（用户自定义的 Lock Screen）再也收不到。凡依赖 App 层菜单等效键的全局快捷键，在 cmux 终端里都会失效。
- **改了什么**：① `KeyboardShortcutSettings.Action` 新增 `lockScreen`（默认未绑定），`AppDelegate.handleCustomShortcut` 在 App 级分派里处理它，执行 `SleepyModeController.shared.powerControls.lockMacNow()`（`CGSession -suspend`，与 Sleepy Mode 的「Lock Mac」同一路径）——不经终端，前台跑 pi / vim 也照常锁屏；② `CmuxSettings.ShortcutAction` 同步新增 `lockScreen`（App 组、显示名、默认无快捷键），设置页快捷键列表与 `cmux.json` 的 `shortcuts.bindings` 都能认；③ 命令面板新增 `palette.lockScreen`（含快捷键提示映射），App 菜单新增「Lock Screen」项（显示用户配置的快捷键）；④ `schemas/config/cmux.schema.json` 的 `shortcuts.bindings` 允许值加 `lockScreen`，并重新生成内嵌 schema；⑤ 本地化补 `menu.app.lockScreen` / `shortcut.lockScreen.label` / `command.lockScreen.*` 三条文案（英 / 日 / 简体中文）。
- **怎么验证**：`swiftc -parse` 过全部改动 Swift 文件（与 PR `checks` 同口径）；`python3 scripts/generate-cmux-config-schema.py --check` 通过；`Resources/Localizable.xcstrings` 解析无重复键。**功能验证待装新版走一遍**（本机不替换正在运行的 cmux）：`~/.config/cmux/cmux.json` 写入 `{"shortcuts": {"bindings": {"lockScreen": "cmd+l"}}}`，在终端（pi / vim 等 TUI 前台）按 ⌘L 应立刻进入登录锁屏；菜单「cmux → Lock Screen」与命令面板同名项同样生效；旧版本按同样的键不锁屏。编译与单元测试由 CI 的 `build-macos` / `unit-tests` 执行，`cmuxTests/SystemWideHotkeyShortcutPolicyTests.swift` 的 sharedShortcutCatalogCoversEveryAppActionAndPreservesDefaults 会强制两个枚举的 action id 集合一致。
- **边界**：① 默认未绑定，不动任何现有键位，⌘L 要用户在 `cmux.json` 显式绑定后才由 cmux 接管；② 只做锁屏，不附带任何改动系统快捷键的行为；③ 不改 Ghostty「未绑定 Cmd 组合吞键」的通用行为（影响所有未绑定 Cmd 组合，风险另评）；④ 锁的是本机登录会话，终端里的 SSH 远端不感知该快捷键。

## [0.65.2.2-r36] - 2026-12-11

### 修复（纯文本文件预览面板的 Cmd+F 查找失效，移植上游 `eba70e732`，2026-12-11）

- **为什么改**：用户打开一个 `.py` 文件（FilePreviewPanel 的 text 模式）按 Cmd+F 没反应。现状是 `TabManager.startSearch()` 只分派 terminal / browser / markdown 三类面板，file preview 一律返回 false——菜单项把快捷键吃掉后什么都不做；`findNext` / `findPrevious` / `hideFind` / `canUseSelectionForFind` 同样没有 file preview 分支，Find 菜单的可用状态也不跟文本预览的真实查找栏走。
- **改了什么**（上游 commit `eba70e732` 的移植，实现逐行一致）：① `Sources/Panels/FilePreviewTextEditor.swift`：`makeFilePreviewTextView()` 增加 `usesFindBar = true`；新增 `extension FilePreviewPanel` 暴露 `isTextFindBarVisible` / `canUseSelectionForFind` / `startFind` / `findNext` / `findPrevious` / `useSelectionForFind` / `hideFind` / `performTextFindAction`，走 NSTextFinder 原生内联查找栏；隐藏时若焦点在查找栏就还给文档。② `Sources/TabManager.swift`：`isFindVisible` 与 `canUseSelectionForFind` 各加文本预览项；`startSearch` / `searchSelection` / `findNext` / `findPrevious` / `hideFind` 按 MarkdownPanel 的写法补 `focusedTextFilePreviewPanel` 分支，非 text 预览模式返回 false 继续穿透。
- **怎么验证**：`cmuxTests/PaneFocusFindResponderTests.swift` 新增两个上游 suite——`FilePreviewTextFindRoutingTests` 覆盖文本模式 Cmd+F 被处理、查找栏显示、`isFindVisible` 跟随真实可见性、隐藏后焦点回文档、Cmd+E 选中内容可用、非文本（Quick Look / 二进制）预览继续穿透；`FilePreviewTextFindBarTests` 覆盖查找栏显示与搜索框焦点、下一个 / 上一个、用选中内容作查找串。`swiftc -parse` 过改动文件（与 PR `checks` 同口径），单元测试与完整编译由 CI 的 `unit-tests` / `build-macos` 验证。
- **边界**：只影响 FilePreviewPanel 的 text 模式；PDF / 图片 / Quick Look 等非文本预览不响应查找、路由穿透不变；终端 / 浏览器 / Markdown 面板的查找行为不变。

## [0.65.2.2-r35] - 2026-12-08

### 移除（Phone 功能与 Devices 设备联动，Issue #160 / #101，2026-12-06）

- **为什么改**：用户明确「Phone 那部分功能不需要了」（2026-12-05）。Phone（iPhone/iPad 配对、推送、模拟器/浏览器串流、手机端 Agent Chat 数据通道）与 Devices（同一账号其它 Mac 的发现、配对、终端镜像、侧边栏 My Devices 入口）占据约一成代码量与对应测试面积，且与 Cloud / Auth 装配点深度耦合，是 #101「移除 Cloud / Mobile / Devices / Auth，只保留 Remote」的第一组。
- **改了什么**：① 删除 `Sources/Mobile`（62 个文件）、`Sources/Devices`（53 个）、`Sources/TerminalController+Mobile*.swift`（20 个）、`Packages/macOS/CmuxMobileHost`（44 个）与 `CmuxPhonePush`（11 个）；② Cloud 目录删除 13 个 Phone/Presence 文件，并删除 `CmuxCloud` 包里只服务手机推送的 `PhonePush/` 12 个文件与其测试；③ 移除全部装配点：`TerminalController`（mobile host v2 RPC 与视图上报共约 1800 行）、`AppDelegate`（配对/推送/设备注册/presence 装配）、Host Settings 的 Mobile / Iroh 面板实现、通知页「转发到 iPhone」整段、浏览器面板的 Mobile 串流与配对面板、Cloud 树的 My Devices 入口与设备行、Workspace / Surface 的 Device 终端与布局宿主、`MacAuthComposition` 的登出清理、pbxproj 的 469 处引用；④ `cmuxTests` 删除 Mobile/Phone/Device/Devices 专用测试 55 个，pbxproj 同步清理。
- **保留**：Remote（SSH/tmux）一行未动——`Sources/RemoteTmux*`、`Packages/macOS/CmuxRemoteSession` / `CmuxRemoteWorkspace` / `CmuxRemoteDaemon` 及其测试；共享包 `CMUXMobileCore`、`CmuxAgentChat`、`CmuxFoundation`、`CmuxTerminalSharing` 保留。Agent Chat 的会话注册表/转写服务（桌面侧会话列表、全局搜索、Current Work 使用）从 `Sources/Mobile/AgentChat` 与 `CmuxMobileHost/AgentChat` 迁到 `Sources/AgentChat/`；CLI 浏览器对话框仲裁需要的 `MobileBrowserDialogBroker` 迁到 `Sources/BrowserDialogBroker.swift`；诊断环改名为 `AppDiagnostics`。
- **怎么验证**：`python3 scripts/tests/test_phone_devices_removed.py` 6 项全绿；`grep -rn "MobileHostService\|MobileStateSync\|MobilePairingPanel\|DeviceLinkRuntime\|DevicePresenceSubscriber" Sources` 无输出；`swiftc -parse -enable-bare-slash-regex` 过全部改动的 Swift 文件（与 PR `checks` 同口径）；`./scripts/lint-pbxproj-test-wiring.sh` 通过；`plutil -convert json` 校验 pbxproj 结构合法、无新增悬空引用。真编译由分支上的 `build-macos` 验证（本机无完整 Xcode）。
- **风险与边界**：① 这是约 1.3 万行的删除，`TerminalController` / `AppDelegate` / Cloud 树 / 浏览器对话框是耦合最深的四处，编译错误需靠 2~3 轮 `build-macos` 收敛；② 混合测试文件（`NotificationFeedHistoryTests`、`TerminalAndGhosttyTests`、`WorkspaceCreateWorkingDirectoryTests`、`ManagedPolicy*Tests`、AgentChat 系列等）仍引用被删的 mobile RPC / `CmuxMobileHost` 模块，需测试责任方按保留功能裁剪（Worker 不改测试）；③ 测试主机（Settings 的 Networking / My Devices 面板）由 `CmuxSettingsUI` 包提供，本次只移除了其宿主实现，面板本身留待第二组清理；④ Cloud 树里的设备行渲染代码保留但数据源已断（tree source 改为 `.cloud`），随第二组删 Cloud 时一并清理。

## [0.65.2.2-r34] - 2026-12-07

### 修复（Markdown 就地编辑：含行内公式的段落 / 列表 / 标题点不开，数学笔记像编辑失效，Issue #162，2026-12-07）

- **为什么改**：用户报告一篇数学笔记在「就地编辑」模式下滑钮拨到「笔」后点内容毫无反应。实测该文档 125 个块里只有 42 块能编辑、81 块因含行内公式被**静默拒绝**——`canEditBlock` 把 `.cmux-math` / `.katex` 整类判为不可编辑，而点击被拒绝时既没有提示也没有光标，看起来就是功能失效。另有一个叠加问题：KaTeX 渲染时执行 `el.innerHTML = …` 把原本用于回写的隐藏 `.cmux-source` 覆盖掉了，所以即使放开限制也无法无损写回公式源码。
- **改了什么**：① `Resources/markdown-viewer/shell.html`：`renderKaTeXBlocks` 渲染前摘下 `.cmux-source`、渲染后原样挂回，保留公式的原始 TeX；`__cmuxRenderMarkdown` 在开头比较 `CmuxMarkdownEditor.currentSource()`，宿主回声（面板把页面刚提交的文档推回来、保存重推同一份）直接跳过整篇重渲染，只重新打块区间——数学文档的 KaTeX 后处理 DOM 永远不可能与重新解析的 HTML 相等，旧比较会在每次回声时整篇替换、把用户刚点开的下一块连同光标一起冲掉。② `Resources/markdown-viewer/markdown-editor.js`：行内公式改成 `contenteditable=false` 的原子岛——块的普通文字照常编辑，光标落在岛外，提交时按 `.cmux-source` 的原始 TeX 写回；`canEditBlock` 只拒绝独立 `$$` 公式块、表格、Mermaid / Vega、图片、frontmatter 与只剩公式的块，并且忽略 KaTeX 内部的 `<svg>`（`\sqrt` 等符号会生成 SVG，但它在公式岛内、可从源码回写）；Backspace / Delete 与 `beforeinput` 在删除会带走公式岛时阻止删除，避免提交时静默丢公式；IME 组合输入不拦。
- **怎么验证**：`swift scripts/tests/test_markdown_editor_inplace.swift` 73 项全绿（原 63 项 + 新增场景 14：段落 / 列表 / 标题 / 引用里的行内公式可编辑且源码原样保留、独立公式块仍只读；场景 15：宿主回声保留另一个块的编辑态），实现前这 10 条断言是红的；`node --check` 过 `markdown-editor.js`；真实数学文档（125 块）可编辑块从 42 升到 87（其余 38 块是独立公式块、表格与分隔线），`\sqrt` 标题可编辑、公式源码不变；连续 Backspace / `beforeinput` 在公式岛旁的删除均被拦下（`keydownPrevented` / `beforeinputPrevented` 为 true）且公式源码保留。
- **边界**：① 公式本身仍不在就地编辑里改（岛内是 KaTeX 渲染结果），需要改公式请切 TextEdit；② 独立 `$$` 公式块、表格、Mermaid / Vega、图片、frontmatter 保持只读且仍无提示（后续可在拒绝时给可见反馈）；③ 只拦截键盘 Backspace / Delete 与 `beforeinput` 删除，`document.execCommand('delete')` 这类非用户路径不在保护范围内；④ 宿主回声跳过只以「页面当前 source 与推送的 md 完全相同」为条件——外部改成不同内容时仍会重渲染，dirty 保护仍由面板负责。

### 修复（unit-tests 的 llbuild 改为按内容比对：缓存恢复后主 target 不再全量重编，Issue #156，2026-12-06）

- **为什么改**：PR #158 还原源文件 mtime 之后，第三轮实测（run2b 47545547501）依赖包确实增量了，但主 target `cmux` 仍有 5,451 个编译任务全量重编、和冷构建一模一样（SwiftCompile 7,709 行 vs 冷 12,838 行，构建 75.4 分钟）。根因不在源文件 mtime，而在 llbuild 的文件比对模式：它默认按 mtime 判断输入是否变化，而跨 runner 恢复的缓存产物与本次 checkout 的源文件之间，mtime 本来就不可重现。
- **改了什么**：`.github/workflows/unit-tests.yml` 的 job 级 `env` 加 `XCBUILD_FILE_SYSTEM_MODE: checksum-only`——GitHub Actions 的 env 会 export 给 xcodebuild，Swift Build 从启动它的 xcodebuild 环境里读这个设置，所以「运行 cmuxTests」与「失败用例二次调用」两个跑 xcodebuild 的 step 同时生效。项目里 `scripts/ci/compile-app-host-test-product.sh` 早已用同一设置解决同一问题（run 36022099083：1,616 个 Xcode 文件「只差 mtime」也被重编），它同时记下了「build database 在一个模式里写过之后换模式会重跑全部任务」这条前提。
- **怎么验证**：`python3 scripts/tests/test_unit_tests_workflow_cache.py` 8 项全绿（新增断言锁住 job env 里的 `XCBUILD_FILE_SYSTEM_MODE: checksum-only`，被删或写错就变红）；`actionlint` 与 YAML 解析通过。真实效果看两次 dispatch：第一次启用时 build database 的模式变了，会重跑一次全量（预期，与冷构建同量级）；第二次起主 target 的 SwiftCompile 行数与构建时长应显著下降——这两项 summary 里本来就有。
- **边界**：① checksum 比对的是**内容**，内容变了必然重编、不会漏编（比 mtime 更严格的方向）；② 按 commit 时间还原 mtime 的脚本保留：checksum-only 下它不参与判定，但仍是设置被移除 / 其它工具读 mtime 时的兜底，两者不冲突；③ 缓存 key 不用改：模式由环境决定，同一份缓存被另一模式读取时 build database 自己认定「模式不同」并重跑全部任务，自愈成正确结果、不会产出错误的增量；④ 该变量只作用于本 job，不影响 build-macos 的 Release 构建。

### 修复（unit-tests 缓存恢复后仍全量重编：按 commit 时间还原源文件 mtime，Issue #156，2026-12-05）

- **为什么改**：PR #157 给 unit-tests 加了 `/tmp/cmux-build` 缓存，两轮 `workflow_dispatch` 实测缓存确实恢复成功（10GB），但编译量几乎没降——SwiftCompile 12,838 行，冷构建 12,313 行，只省了 7 分钟。根因不在缓存本身：`actions/checkout` 写出的源文件 mtime 是**本次 checkout 的时间**，比缓存里 `.o` / `.swiftmodule` 的 mtime 新，xcodebuild 据此认定每个源文件都变了，缓存里的产物一个都用不上——缓存命中成立的前提是「文件没变」能被看见，而 mtime 是它唯一能看见的东西。
- **改了什么**：① 新增 `scripts/ci/restore_file_mtimes.py`（纯标准库）：一次 `git log --format=%ct --name-only --no-renames HEAD` 走出每个被跟踪文件的「最后修改 commit 时间」（从新到旧遍历、第一次出现即最后修改），再批量 `os.utime` 还原；只处理 `isfile` 存在的常规文件、跳过 `.git`、不碰未跟踪文件；子模块从 `git submodule status --recursive` 逐个取自己的 `HEAD` 时间，递归刷新其下所有文件与目录（跳过各自的 `.git`；未初始化的子模块跳过，不能拿父仓库的答案顶上）；非 git 仓库 / git 命令失败 → stderr 说明原因 + exit 2，绝不降级成「全部设成现在」。实测 13,271 个文件 1.25 秒（第二次 0.76 秒）。② `.github/workflows/unit-tests.yml`：checkout 之后、缓存 restore 之前加一步「恢复源文件 mtime（让缓存 DerivedData 变成增量）」，注释写清两轮实测数据与根因。③ `.github/workflows/pr-checks.yml`：Issue #156 那条门禁 step 追加 `test_restore_file_mtimes.py`，脚本被删 / mtime 逻辑被改掉时门禁变红。
- **怎么验证**：`python3 scripts/tests/test_restore_file_mtimes.py` 4 项全绿（最后修改时间归属、幂等、未跟踪文件不动、非 git 目录大声失败）；`python3 -m py_compile scripts/ci/restore_file_mtimes.py`；`actionlint` 过两个 workflow；在本仓库根实跑一次，13,271 个文件耗时 1.25 秒、`git status --porcelain` 只有新增脚本本身（mtime 不变 git status）。真实提速由合并后的 dispatch 观察：同一缓存被第二次复用时 `SwiftCompile` 行数应显著下降。
- **边界**：① 子模块按「自己的 HEAD 时间」整体刷新——子模块指针一变就整体重编，粒度粗但不会漏编（保守方向正确）；② 不写 git index、不改工作区内容、不动未跟踪文件，只改 mtime；③ 只在 CI 用：本机开发不需要也不建议跑（本机文件的 mtime 是真实编辑时间，覆盖它反而会误导增量构建）；④ checkout 用 `fetch-depth: 1`，当前所有文件落到该 commit 的时间、粒度较粗（仍早于缓存产物，增量成立），拿到更深历史后自动变细；⑤ 缓存仍只影响速度、不影响断言。

### 变更（unit-tests 缓存 Debug 构建 + 耗时基线进 job summary，Issue #156，2026-12-05）

- **为什么改**：tag 触发的 `unit-tests` 是全量回归的唯一执行点，但基线很慢，且看不出慢在哪：r32（run 45554930037）82 分钟，其中构建 57.3 分钟——`/tmp/cmux-build` 每轮都是空的，126 个 target 全部从头编；r33（run 47485537813）target 集合与用例数完全相同（3,236 条 XCTest / 9,454 条 Swift Testing），却跑到 160 分钟（构建 115.9 分钟），是 runner 性能波动，而且要靠事后翻日志才发现。这次只做两件事：把 Debug DerivedData 缓存起来、把分段耗时每轮写进 job summary，为后续分片压低测试阶段提供基线。
- **改了什么**：① `.github/workflows/unit-tests.yml`：checkout 之后加 `actions/cache/restore@v4`（`path: /tmp/cmux-build`；key 为 `unit-dd2-<runner.os>-xcode26-<Package.resolved hash>-<run_id>`，`restore-keys` 先退到「同 Xcode + 同依赖」前缀、再退到「同 Xcode」），「运行 cmuxTests」之后、artifacts 上传之后加 `actions/cache/save@v4`（`if: always()`，同一 key 表达式含 run id，缓存每轮向前滚动）；恢复后与保存前各跑一次 `du -sh`（总 / `Build` / `SourcePackages`），连同缓存命中状态写进 `$GITHUB_STEP_SUMMARY`。② 新增 `scripts/ci/summarize_unit_tests.py`（纯标准库）：读 `/tmp/cmux-tests-raw.log`，把构建（首条日志时间戳 → `Test Suite 'Selected tests' started`）、XCTest（`Executed … tests … in S`）、Swift Testing（`Test run with … after S seconds`）三段耗时与用例数写成 Markdown，缺段写「未找到」，日志不存在时 stderr 报错并 exit 1；它只读日志、不参与判定。③ `.github/workflows/pr-checks.yml`：新增一步跑 `scripts/tests/test_unit_tests_workflow_cache.py` 与 `scripts/tests/test_summarize_unit_tests.py`，缓存顺序、key 隔离或 summary 基线被改掉时门禁变红。④ key 里的 `Package.resolved` 用仓库里实际存在的路径（`cmux.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` + `Packages/**/Package.resolved`）——仓库根没有 `Package.resolved`，写裸文件名会让 `hashFiles` 算出空串、丢掉依赖版本隔离。
- **怎么验证**：`python3 scripts/tests/test_unit_tests_workflow_cache.py`、`python3 scripts/tests/test_summarize_unit_tests.py` 全绿（测试文件由测试责任方维护，实现未改任何断言）；`python3 -m py_compile scripts/ci/summarize_unit_tests.py`；`actionlint` 与 `yaml.safe_load` 过两个 workflow。真实效果需合并后在 main 上 `workflow_dispatch` 一次再观察下一次：summary 里的「构建」一段应显著低于 57 分钟，「恢复后体积 / 缓存命中」两项给出真实缓存状态。
- **边界**：① 缓存只影响速度、不影响断言——任何「因为恢复缓存而变绿」都按假绿处理，测试红了照旧按 summary 的三段耗时判断是慢还是坏；② 缓存按 ref 隔离（GitHub 官方文档：不同 tag 名之间的缓存互相不可见，只能恢复当前 ref 或默认分支的缓存），所以 **tag 首轮仍是冷构建**；要让 tag 吃到缓存，需先在 `main` 上 dispatch 一次，把缓存写进默认分支作用域——同一分支连续两次 dispatch 才会命中（即 Issue 的验收方式）；③ 10GB 缓存配额：先看 summary 里的真实体积，超限时按 `Build` / `SourcePackages` 的子目录数字决定排除哪一块，不盲猜；④ 跨 Xcode 大版本禁止复用：key 里写死 `xcode26`，换大版本时要改 key。

## [0.65.2.2-r33] - 2026-12-05

### 修复（标题栏的 proxy 图标跟随聚焦表面：聚焦终端等非文件表面时用该表面自己的图标，2026-12-04）

- **为什么改**：Issue #153。标题栏最左侧的可拖动 proxy 图标在上一个补丁里改成「聚焦文档时画文档图标」，但其它表面仍一律画文件夹。在终端里跑 `hc`（herdr 控制端）后，终端标题变成命令名 `hc`，窗口标题栏就成了「文件夹图标 + hc」——`hc` 是命令、不是文件夹，图标与文字对不上（用户原话：「这里 hc 是 command，不是文件夹，不应该用文件夹图标」）。
- **改了什么**：① `CmuxAppKitSupportUI` 的 `TitlebarProxyTarget` 新增 `.surface(directory:icon:)`：`path` / `menuDirectory` 都取目录、`isDirectory` 为真，另加 `iconName`（`.surface` 返回图标名，`.directory` / `.file` 返回 `nil`）；`resolve` 加 `focusedSurfaceIcon` 参数（**默认 `nil`，旧调用不受影响**），优先级为「聚焦文件 > 目录 + 表面图标 > 目录」，空白字符串按缺失处理。② `Sources/DetachedFolderDragIcon.swift`：`.surface` 用 `NSImage(systemSymbolName:)` 配 16 / 32pt 的 `SymbolConfiguration` 取值——SF Symbol 是模板图，`updateIcon()` 里给 `imageView.contentTintColor` 设 `secondaryLabelColor` 保证深色标题栏下可见（文件夹 / 文档是彩色位图，不设 tint）；符号名取不到时退回文件夹图标，不画空白；`revealInFinder()` 的 `.surface` 与 `.directory` 一样双击在 Finder 里打开该目录。拖拽载荷、拖动跟随图像、右键路径菜单本就基于 `target.path` / `target.menuDirectory`，对 `.surface` 自动正确。③ `Sources/ContentView.swift`：补 `focusedSurfaceIcon`（与 `focusedSurfaceFile` 同样从 `selectedTab.focusedPanelId` → `panels[id]?.displayIcon` 取，trim 后空串当没有），传进 `resolve`；刷新沿用既有的 `titlebarProxyIconGeneration`，没有新增信号。
- **怎么验证**：`swiftc -parse -enable-bare-slash-regex` 过三个改动文件（与 PR 门禁同口径）；`python3 scripts/check-swift-packages.py --package Packages/macOS/CmuxAppKitSupportUI --build-only` 通过；把 `DetachedFolderDragIcon.swift` + `TitlebarProxyTarget.swift` + `DetachedFolderPathLookupCache.swift` 摘成独立 harness，以非 DEBUG / `-D DEBUG` 两种模式 `swiftc -typecheck` 均通过；包内新增的 `TitlebarProxyTargetTests`（表面图标替换文件夹图标、文档优先于表面图标、空白图标回落文件夹、无目录时不画图标等）随 CI 的 Swift Testing 真实执行——本机只有 CommandLineTools，跑不了 `swift test`。界面效果（终端图标 + 命令名）需要装到本机看过；app target 的类型检查与构建仍由 `build-macos` 兜底。
- **边界**：只改**图标**——拖拽载荷仍是该表面所在的目录，双击仍是打开目录，右键路径菜单仍列目录的祖先，与改动前一致；聚焦 Markdown / 文件预览时的文档图标不变（文件优先于表面图标）。表面不报告 `displayIcon` 时仍画文件夹。

### 变更（AGENTS.md 角色口径更新为三级 agentLeader / subLeader / Worker，2026-11-25）

- **为什么改**：用户 2026-11-25 把全团队 Leader / Worker 重定义为三级角色（agentLeader = Agent 项目主工作区 main、subLeader = 子项目主工作区 main、Worker = 任何项目的非 main 分支 worktree）。原 `AGENTS.md` 写的是「本项目（或其 worktree）= Worker、建删 worktree 是 Atlas（Leader）的活」，把子项目主工作区 main 也说成了 Worker，与全局规则冲突。
- **改了什么**：`AGENTS.md`「你的角色」节改为按「当前是否停在 main」判定——本项目主工作区 main = subLeader（ff 同步 local main、建删自身 worktree、派 Worker、合并自身 PR、发自身版本、回收 Worker，对 dev-agent 与 sibling 只读），非 main 分支 worktree = Worker（只干当前 worktree，不碰 local main、不建删 worktree）；规则索引表里的「Leader / Worker 分工」改为「agentLeader / subLeader / Worker 分工」。`.pi/APPEND_SYSTEM.md` 逐条核对：没有「任何分支 / worktree = Worker」类角色定义，测试只读节里的「Leader」按全局术语口径保留，未改。
- **回归检查**：只改角色表述，项目硬约束、验证要求、测试只读约定一字未动；版本号不动（文档类改动，不触发 bump / 发版）。

## [0.65.2.2-r32] - 2026-11-25

### 修复（标题栏的拖动图标跟随聚焦的文档：焦点在 Markdown / 文件预览上时显示文档图标、拖动的也是该文件，2026-11-25）

- **为什么改**：标题栏左侧那个可拖动的图标一直画成文件夹（`DetachedFolderDragIcon` 只接受一个目录），可工作区标题常常就是当前文档的名字——把一个 Markdown 文件开成工作区时，标题栏出现「文件夹图标 + `why-ai-converges.md`」这种图文不符：聚焦的是文档，图标却是文件夹，拖出去的也是它所在目录（2026-11-25 用户截图指出）。
- **改了什么**：① 新增 `CmuxAppKitSupportUI` 的 `WindowChrome/Titlebar/TitlebarProxyTarget`（`.directory(path)` / `.file(path)`）：`path` 是拖拽载荷，`menuDirectory` 是右键路径菜单要列的文件夹（文件取父目录，与 macOS 文档窗口的原生 proxy 图标一致），`resolve(focusedDirectory:focusedFile:)` 定下「聚焦文件优先、否则目录」。② `Sources/DetachedFolderDragIcon.swift`：图标改为按目标取——目录仍是 Finder 文件夹图标，文件走 `UTType(filenameExtension:)` 的文档图标（与 Finder 显示一致；刻意不用 `icon(forFile:)`，避免 stat 卡在远程路径 / automounter 上）；拖拽载荷、拖动时的跟随图像、双击「在 Finder 中显示」（文件是选中该文件）、右键路径菜单（从文件所在文件夹往上）都一起改成基于目标。③ `ContentView`：补 `focusedSurfaceFile`（聚焦面板是 `MarkdownPanel` / `FilePreviewPanel` 时取它的 `filePath`）与 `titlebarProxyTarget`；因为 `focusedPanelId` 是从 bonsplit 树推导的、不走 `@Published`，另加 `titlebarProxyIconGeneration` 计数，在既有的 `scheduleTitlebarTextRefresh()` 里自增，让切换标签 / 切换面板时标题栏真的重算图标。
- **怎么验证**：`swiftc -parse -enable-bare-slash-regex` 过全部改动文件（与 PR 门禁同口径）；把 `DetachedFolderDragIcon.swift` 与新值类型摘成独立 harness，在 Swift 5 下分别以非 DEBUG / DEBUG 两种模式 `swiftc -typecheck` 通过；`CmuxAppKitSupportUI` 包内新增 `TitlebarProxyTargetTests`（文件优先于目录、目录回落、空白路径视为缺失、文件的菜单目录取父目录），随 PR 门禁的 `check-swift-packages.py` 真实编译并执行。界面效果（文件夹 → `MD` 文档图标、拖拽载荷变为文件）需要装到本机看过；app target 的类型检查与构建仍由 `build-macos` 兜底（本机只有 CommandLineTools，编不了 app）。
- **边界**：只在聚焦的是 `MarkdownPanel` / `FilePreviewPanel` 时改图标；终端、浏览器等目录型表面的行为一字未改（仍拖目录、双击开目录）。文档图标只由文件的 UTType 决定，与面板内的渲染模式无关，所以切换「预览 / 编辑」不会让图标跳变。

### 新增（失败用例二次调用：只重跑失败的用例，把 headless 时序噪声与真回归分开，2026-11-24，T13）

- **为什么改**：`unit-tests` 全量的红每次换一条，走的都是 headless 环境噪声（窗口服务器、运行循环泵、跨套件计数），而 `-retry-tests-on-failure -test-iterations 2` 实测是「每条用例都跑两遍」（9465→18930 条、测试阶段 1985→4223 秒），既贵又没把噪声变为绿。需要的是**只重跑失败的那几条**：通过 → 噪声；仍失败 → 真回归。
- **改了什么**：① 新增 `scripts/ci/rerun_failed_unit_tests.py`：从 `xcresulttool get test-results tests --format json` 与原始 `xcodebuild` 日志里提取失败用例的 `-only-testing:` 标识（两源取并集）。Swift Testing 的函数式命名精确到方法；只有展示名的用例退到整 suite（**绝不漏选**）；XCTest 走 `Suite/method`。提取不到任何标识时以退出码 3 失败，绝不当作「无事可做」。② `unit-tests.yml`：测试 step 加 `id` + `continue-on-error`、`-resultBundlePath`，新增「失败用例二次调用」step——只对失败清单跑一次 `xcodebuild test -only-testing:…`，通过则绿 + `::warning::` + job summary 列出被吸收的用例，仍失败则红并贴出重跑日志尾部；上传产物加上重跑日志与失败清单。③ `pr-checks.yml` 加一个 <0.1 秒的 step 跑提取器的 fixture 断言（`scripts/tests/test_rerun_failed_unit_tests.py`，9 条：三种日志方言、xcresult 嵌套树的失败叶子、并集去重与 suite 收口、漏选与猜 suite 的反例）。
- **怎么验证**：提取器用**两轮真实 CI 日志**回放（run 45157271886 的窗口契约用例 → `cmuxTests/SettingsWindowPresentationContractTests/closingTheWindowDuringTheDeminiaturizeWaitIsNotResurrected`；run 45181479936 的输入映射用例 → `cmuxTests/RemoteTmuxMirrorPaneInputMappingTests/remoteManualInputPreservesLiteralAndNamedKeyOrder`），与 fixture 断言一致；workflow 与提取器的 bash/Python 语法已在本地校验。端到端（首轮红 → 二次调用 → 绿/红两种分支）用 canary 分支在 CI 上跑了一轮验证。
- **边界**：`-only-testing:` 选择不到的用例（例如只存在于 xcresult 里、日志无踪影且 xcresult 解析也失败）会走「提取不到 → 红」，不会静默放过；长期靠重跑才绿的用例应在日志里统计（`首轮失败、重跑通过` 段落）而不是一直当噪声。
- **端到端验证通过（canary #5，run 45383031747，2026-11-24）**：首轮两条 canary（含嵌套 suite）红 → 二次调用用带括号的测试级标识只跑这两条 → `TEST SUCCEEDED` → 选择器校验退出码 0 → job 绿 + `::warning::` + job summary。同一条链路在 #1 修通主路径、#2 抓到 `nodeIdentifier` 与「0 tests 也 exit 0」、#3 抓到参数括号、#4 抓到标识书写形态、#5 收敛为绿。
- **canary 第四轮（run 45364553835）**：测试级与 suite 级两次重跑都 `TEST SUCCEEDED`，守卫却两次返回 4（未匹配）。判定为「重跑自己的 xcresult 里执行标识的书写形态与选择器不同」（Xcode 历史上用过 `Suite/test` 与 `Suite.test`，也可能丢 target 前缀）。现在比较改为**归一化后比对**（去参数表、点号当斜杠、去 target 前缀、去空白），并在守卫失败时把「实际执行到的标识」与 JSON 大小 / 开头一段打进日志——下一次红可以直接看出形态差异。
- **canary 第三轮（run 45343729378）**：守卫按设计拦下了假绿（`0 tests in 3 suites` 却 exit 0），并暴露出**第四个坑**——Swift Testing 的测试级标识带参数表（`…/failsOnceThenPasses()`），我此前把它剥掉了，于是 `-only-testing:` 只匹配到 suite、选中 0 条用例。现在标识**原样保留**；并且当测试级选择器没选中用例时，自动**退回 suite 级**再跑一次（仍只跑相关 suite），两级都不过就判红。同时修掉 macOS 自带 bash 3.2 没有 `mapfile` 的移植性问题，以及「粗化失败却仍走到成功分支」的假绿路径（本地桩件按 CI 的 `bash -e` 验过四条路径：命中 / 粗化命中 / 两级都选不中 / 重跑仍失败）。
- **canary 第二轮（run 45329468536）暴露的第三个坑**：`--explain` 读取了一个只在「xcresult 无结果」分支里赋值的变量 → `UnboundLocalError`；CI 里它被 `bash -e` 与 stderr 重定向组合成「静默退出 1」。已修，并补了 `--explain` + xcresult 同时存在的回归断言；`GITHUB_STEP_SUMMARY` 也用 `:-/dev/null` 兜底。该 step 现在把 python 版本、两个输入的大小、提取器退出码、自检结果都打进日志，诊断文件一并上传。
- **canary 暴露并修掉的两个坑（2026-11-24，run 45313220473）**：① 真实 `xcresulttool` 负载里选择器字段叫 `nodeIdentifier` / `testIdentifier`（不是 `identifier`），首版解析因此拿到 0 条，全程退化成「按文件名猜 suite」——现已三个字段名都读，且 **xcresult 有任何结果时只信它**（日志猜名对嵌套 suite 必错）；② 嵌套 suite（`extension X { @Suite struct Y }`，如 `SettingsWindowPresentationContractTests`）的可选标识带父路径、与文件名不同，选择器匹配不到时 `xcodebuild` 仍以 **0 tests 退出 0**——这会变成「假绿」。现在二次调用通过后必须用**重跑自己的 xcresult** 证明每个选择器都选中了用例（解析器 `--executed-xcresult-json`，不匹配退出码 4），否则判红。canary 首轮那条没被选中的失败用例、以及它 `-skip-testing` 未生效的事实，都是这条守卫要防的。

### 更正（xcodebuild 的 retry 两面旗不按预期工作；改为继续「按族入 SKIP」，2026-11-23，T13）

- **实测证据（run 45181479936）**：加上 `-retry-tests-on-failure -test-iterations 2` 后，测试数从 9465 变成 18930、测试阶段从 1985 秒涨到 4223 秒——**每个用例都跑了两遍**，既不是「只重跑失败的」，也没有把 headless 时序噪声吸收掉。这条参数已撤销，并在 workflow 里写明原因，避免以后又有人照着加。
- **这一轮的红**：`RemoteTmuxMirrorPaneInputMappingTests.remoteManualInputPreservesLiteralAndNamedKeyOrder`——断言「x → End → y」三条 `send-keys` 的到达顺序；同一轮两次都红，而上一轮它是绿的（1.607 秒通过）→ 输入投递顺序在 headless runner 上不稳定，与已被排除的 `RemoteTmuxMirror*` 分组同类，整组入 SKIP。
- **要「只重跑失败用例」的正确做法**：解析失败清单，再用 `-only-testing:` 二次调用 xcodebuild（而不是靠 `-test-iterations`）。这一条留作 T13 待办，需单独实现与验证，不在此次顺手改。

### 修复（`stopDuringStart` 的修复已验证；再收两条 headless 噪声：窗口契约 suite 入 SKIP + 失败用例重跑一次，2026-11-23，T13）

- **验证结果**：run 45157271886 里 `stopDuringStart` **0.004 秒通过**（此前每次 30–60 秒后红），全量 9465 条用例只剩 1 个 issue，证明「瞬时状态」判断与 gate 改法都对。
- **新的那 1 条**：`SettingsWindowPresentationContractTests.closingTheWindowDuringTheDeminiaturizeWaitIsNotResurrected` 报 `expected .failed after a mid-wait close, got .presented`——它靠「presenter 的有界 run-loop 等待期间 50ms Timer 关窗」制造竞态，headless runner 上 Timer 不一定在泵里触发，属需要真实窗口服务器 / 运行循环时序的一族，按既有四轮先例加入 CI 的 `-skip-testing` 名单（本机 `scripts/test-all-local.sh` 仍跑）。
- **~~结构性补强~~（已撤销）**：当时给 `xcodebuild test` 加了 `-retry-tests-on-failure -test-iterations 2`，期望「只重跑失败的用例」。下一轮实测证明这组旗不这么工作（见上方更正），已从 workflow 撤销。
- **边界**：真实有效的做法是「解析失败清单 + `-only-testing:` 二次调用」，见 T13 待办。

### 更正 + 修复（`CloudPortRoutePlanTests.stopDuringStart` 的真因是「断言瞬时状态」，不是主 actor 饥饿，2026-11-23，T13）

- **怎么发现的**：上一条改动落地后跑全量（run 45136803034），这条用例仍然只挂它一条，但这次新加的诊断行把环境排除了：`[MainActorWait] TIMEOUT label="CloudPortRoutePlanTests.wait" kind=actor-responsive healthy=30.00s wall=60.16s blocked=29.95s iterations=15000 maxActorStall=0.10s maxProcessStall=0.11s`——主 actor 与进程全程健康（最长停顿 0.1 秒），预算也不是被环境吃掉的。
- **真因**：测试等的是 `model.phase == .stopping`，而 `CloudLinkFirstValue.result` 是**取消感知**的（取消时立刻返回 nil）。`stop()` 先 `operation?.cancel()` 再把 `phase` 置为 `.stopping`，于是正在等 `resume.result` 的 forward 立即返回、`await pending?.value` 立即完成、`phase` 连跳 `.needsVPN`——`.stopping` 只存在于几条同步语句之间。测试每 ~4ms 轮询一次，能否看见纯属竞态，这也解释了「把预算从 10 秒加到 30 秒毫无改善」。
- **改了什么**：`stopDuringStart` 改用测试自己持有的 `InFlightForwardGate`（一个不随取消结束的 continuation）把 forward 卡在「飞行中」，`.stopping` 因此稳定可观测，断言完再放行；取消后的迟到结果仍然发生，所以「不能发布迟到的本地地址」这一核心断言没被削弱。同时把 `wait` helper 的注释从「主 actor 会被别的用例占住」改正为真实结论。
- **保留**：等待 helper 的饥饿容错与诊断行（对真正的慢环境仍然有效，且正是它定位了这次问题）、`analytics.drain()` 的 60 秒 deadline、`unit-tests.yml` 的 step 超时。
- **教训**：断言一个「模型会瞬间经过」的中间状态，本身就是 flaky 设计；要断言中间状态，必须由测试把那段状态**卡住**（或改用状态流/回调），而不是靠轮询碰运气。

### 修复（CI 全量测试的假红：等待改成饥饿容错 + 自诊断，2026-11-23，T13）

> **2026-11-23 更正**：本节把假红归因为「主 actor 被别的用例占住」。上方的更正条目用诊断数据推翻了这一判断（真因是断言了一个只有几条语句的瞬时状态）。本节的环境容错与诊断能力仍然保留，但「主 actor 饥饿」不再是这些用例红的原因。

- **为什么改**：`unit-tests` 每轮只挂 1 条，而且每次还不是同一条（r29 tag 与 run 44755916546 是 `CloudPortRoutePlanTests.stopDuringStart`，run 44688219519 是 `CloudDesktopNavigationLifecycleTests.leaveAndReenter`，run 44703813508 干脆挂 4 小时撞 job 上限）。根因不是断言写错，而是全量在**单进程**里跑 1072 个 suite：主 actor 被别的用例占住几十秒（run 45034081189 实测 72 处 ≥5 秒的全进程静默、最长 398 秒），于是「轮询 + 墙钟 deadline」把环境卡顿判成了断言失败——同一套断言在环境空闲时是绿的。
- **改了什么**：① 新增 `cmuxTests/MainActorWaitSupport.swift`：`waitForMainActorState` 只把「主 actor 跟得上」的那部分时间计入预算，环境卡顿只会让等待变长、不会变红；保留硬上限（默认 300 秒）防真挂死；超时向 stderr 打一行诊断，用 `maxActorStall` 与「脱离主 actor 的心跳间隔」区分 `actor-busy` / `process-starved` / `actor-responsive`，下次红能自证原因。② `AppKitTestEventPump.waitUntil`（149 处调用点）改用同一套记账，语义不变（仍逐次 pump 主队列）。③ `CloudPortRoutePlanTests.wait` 改为委托，删掉自带的墙钟 deadline。④ `UpgradeAnalyticsTests` 的 8 处 `analytics.drain()`（无超时、曾挂 4 小时）套上 60 秒 deadline——用一次性 continuation 竞速而不是 task group，因为后者在子任务永久挂起时会连 wrapper 一起挂住。⑤ 把 4 个「等主 actor 链路」的 suite 级 `timeLimit` 从 1 分钟放宽到 15 分钟（`CloudPortRoutePlanTests`、`CloudDesktopNavigationLifecycleTests`、`CloudDesktopAccessTests`、`GhosttyWorkspaceActionTests`；per-test 的 1 分钟上限没动）（1 分钟的墙钟上限会把「延长等待」变成另一种假红），把 `unit-tests.yml` 的「运行 cmuxTests」step 加 `timeout-minutes: 180`（job 级 360 分钟太远，挂死要烧 6 小时）。等待 helper 的硬上限设为 600 秒——比实测最长的 398 秒进程级停顿更宽，真挂死仍会在 10 分钟内失败。
- **怎么验证**：新增 `MainActorWaitSupportTests`（立即为真、等待中翻真、永不为真仍在预算耗尽时判负、deadline wrapper 按时返回 / 超时返回），随 `xcodebuild test` 在 CI 跑；本机是 CommandLineTools（无 Testing 模块），只能 `swiftc -parse` + `scripts/lint-pbxproj-test-wiring.sh` 预检，结论以分支上一次 `unit-tests` 全量为准。
- **回归检查 / 边界**：① 断言条件一条没改，只换等待机制——「条件永不成立」仍会红（受硬上限约束，只是红得晚）；② 需要「1 秒内确认某事没发生」的负数断言语义不变：条件不成立时仍返回 false，只是环境卡顿时会多等；③ 不碰产品代码，`build-macos` 不受影响；④ 真挂死的用例变成「一条带诊断的红」，不再拖垮整轮。

### 文档（TODO T13 补 #141 的验证证据 + 清掉 #141 留在 CHANGELOG 的冲突标记，2026-11-24）

- **为什么改**：`v0.65.2.2-r31` 的 tag 跑（run 45172240755 attempt 1/2）两次都红在 `CloudPortRoutePlanTests.stopDuringStart`，而那条跑的是不含 #141 的 tag；#141 合并后的 main 全量（run 45219812986）里它已转绿，同一轮换成三条不同的计数类断言红。这个对照是判断「#141 修掉了什么、还剩什么」的关键证据，只存在一次会话里会丢。
- **改了什么**：① 只改 `TODO.md` 的 T13：记录 main `7195a2e` 全量的结果（`stopDuringStart` 转绿）+ 三条新红用例与它们的断言形态（共享计数 vs 等主 actor），把下一步从「加预算」纠正为「把计数断言从跨套件时序里解耦」；② 顺手删掉 #141（`7195a2e`）合并时留在本文件里的 diff3 冲突标记 `||||||| 59e305c`——它把 r31 条目与 [未发布] 段隔开，渲染出来是一行裸标记。不动任何代码与断言。
- **怎么验证**：对照 run 45172240755（红在 `stopDuringStart`）与 run 45219812986（转绿、换三条）的失败清单；两条 run 都有 `Failing tests:` 段落。
- **回归检查**：纯文档改动；`CHANGELOG.md` 里不再有 `<<<<<<<` / `|||||||` / `>>>>>>>` 残留（`rg -n "^(<<<<<<<|\|\|\|\|\|\|\||>>>>>>>)"` 为空）。

## [0.65.2.2-r31] - 2026-11-23

### 修复（Markdown 就地编辑保存后同一段点不开（点击被残留选区 / 残留编辑态吞掉）、头部 Save 不落盘，2026-11-23，Issue #142）

- **为什么改**：用户在就地编辑（Edit in Place）模式里改 `docs/articles/why-ai-converges.md` 的第二段，保存后**同一段再点没有任何反应**，文件 mtime 也没变。三条独立成因叠在一起：① 单击判定在 `mouseup` 读**当前**选区判断「是不是拖选」，而单击的折叠依赖 WebKit，页面上留着一个非折叠选区（选中整行很常见）就把后续所有点击吞掉；② `activeBlock` 只在一组 close / discard 路径上清空，页面重渲染替换掉被编辑的元素、或 WebKit 去掉 `contenteditable` 之后它仍指向旧元素，点击「同一块」被无条件 return，这一块从此点不开；③ `saveTextContent()` 读 `textView?.string ?? textContent`，而就地编辑的内容此刻只在页面 DOM 里——面板头部 Save、`close()`、`reloadFromDisk()` 都不 flush，保存等于没保存。
- **改了什么**：① `Resources/markdown-viewer/markdown-editor.js`：`mousedown` 记录「当时是否已有非折叠选区」，`mouseup` 只把「指针位移 > 4px」「shift 扩选」「本次手势新造出的选区（双击 / 三击）」当选区动作，单击（哪怕页面上留着选区）继续进编辑，并由 `placeCaret` 把选区折叠到点击处；`openBlock` / `mouseup` 的同一块短路加上 `isBlockInEditingState`（元素 `isConnected`、仍在 `#content` 内、`contenteditable="true"`），不满足就先 `discardActiveBlock()` 再重新打开；新增 `discardDetachedActiveBlock()`，`shell.html` 的 `__cmuxRenderMarkdown` 在 `replaceChildren` 之后（含渲染报错兜底路径）调用它，清掉指向已分离元素的 `activeBlock`——未变更的宿主 echo 仍走 `normalizedHTML` 比较、不动正在编辑的块（scenario 10）。② `Sources/Panels/MarkdownPanel.swift`：新增 `MarkdownSavePath.requiresPageFlush(displayMode:hasWebView:)`（`.editor` 且有 webView 才为真）；`saveTextContent()` 成为统一入口，满足条件时先 `CmuxMarkdownEditor.flush()` 把页面提交的文本回灌 `textContent`，再走拆出来的 `writeTextContentToDisk()`（flush 路由与写盘分两层，不会递归）；`commitEditorAndSave()`（⌘S）改为同一入口；`reloadFromDisk()` 先 flush 再读盘，刷新不再丢掉正在编辑的块；`close()` 关闭前请求页面提交活动块（尽力而为、不阻塞关闭）。③ `Sources/Panels/MarkdownPanelView.swift`：`.editor` 模式下面板头部 Save 不再按 `textContent` 的脏标记灰掉——块里的编辑宿主看不见，灰掉正好把「该 flush 的那次点击」吞了；仍受 `isSaving` 约束。
- **怎么验证**：`swift scripts/tests/test_markdown_editor_inplace.swift` 全绿（58 项，含原 scenario 1~10 与新增 11 ~ 13：残留选区不吞单击、残留编辑态下一次点击自愈、保存 + 宿主 echo 之后同一块仍可编辑）；`node --check Resources/markdown-viewer/markdown-editor.js`；改动的 Swift 文件过 `swiftc -parse`（PR 门禁同款）；保存路由断言 `cmuxTests/MarkdownPanelTests.testSaveRequiresPageFlushOnlyForTheInPlaceEditor` 由 CI 的 app-host 套件跑。手动验收（装新版后）：编辑一段 → 头部 Save → 文件落盘且内容含编辑；再次点击同一段能进编辑；选中整行后单击该行也能进编辑。
- **回归检查**：拖选文本仍然只选中、不进编辑（位移判据未动，只把「残留选区」从判据里拿掉）；双击 / 三击选词选段仍不进编辑；锁定（lock）状态行为不变；未变更的宿主 echo 仍然不重渲染当前编辑块；`.preview` / `.text` 模式的保存路径与脏标记完全未变（`requiresPageFlush` 仅在 `.editor` + 有 webView 时为真，text 模式仍读 `NSTextView` 的活动内容）；关闭面板仍沿用既有「未保存不写盘」策略，本次只保证页面里的编辑先提交给宿主。

## [0.65.2.2-r30] - 2026-11-22

> **首个证书签名版本（下一个 tag）需要手动重装一次**：从 r29 及更早（ad-hoc 签名）升级会被 Sparkle 拒绝——签名身份变了。请手动重装：`./scripts/install-release.sh --tag <新版本>`；之后版本之间签名身份一致，应用内更新恢复正常。证书轮换（见 `DEVELOPMENT.md` 第十节第 8 小节）会让这句话再成立一次。

### 新增（内置文件编辑器自动保存 + 外部改动冲突保护，2026-11-22，Issue #136）

- **为什么改**：内置文件预览编辑器只有 ⌘S 一条写盘路径。一次真实事故：面板里改着内容、另一个进程（`git checkout` / 合并）重写了同一个文件，两边都以为自己在改唯一的那份——面板从未落盘，另一侧的写入也没被察觉。要的是「停手一会儿就自动存」加「文件被别人动过就绝不静默覆盖」。
- **改了什么**：① 新增 `fileEditor.autoSave`（默认开）与 `fileEditor.autoSaveDelay`（默认 600 毫秒，范围 200~5000）；② 包层新增 `FileEditorAutoSavePolicy`（判定优先级 disabled → composing → fileTooLarge → diskChanged → save，5 MB 恰等于时放行）、`FileEditorDiskState`（dev / inode / size / mtime 秒+纳秒指纹，缺文件时 `byteCount == 0`）与 `FileEditorAutoSaveController`（可取消的防抖写；到点再取一次指纹与字节数复核，漂移只报 `.conflict`、一个字节都不写；写完推进自己的基线）；③ 面板接线：写入走 `FileContentChangeCoordinator.saveTextContent(…using:excluding:)`（否则自己的自动保存会被 watcher 当成外部改动）、输入法组合中不写、手工 ⌘S 与「载入磁盘版本」都重设基线、外部改动保留脏缓冲区时显示横幅（覆盖磁盘 / 载入磁盘版本两个按钮）、关闭面板取消在途任务；④ 设置页、`cmux.json` schema（含生成的 Swift）、搜索 / 别名 / 命令面板路径、`cmux-settings` 键参考全链路补齐。
- **怎么验证**：`cmuxTests` 不新增；断言在 `CmuxFilePreviewCore` 的 `FileEditorAutoSaveTests`（策略五档、连发只写最后一次、外部改动转冲突且不写盘、重设基线后可再写、关闭 / 取消不写、组合中不写、超 5 MB 跳过）与 `CmuxSettings` 的 `FileEditorAutoSaveSettingTests`，加 `scripts/tests/test_file_editor_autosave_schema.py`（schema 与目录默认值 / 范围必须一致，已进门禁）。本机无 Testing 模块，包层行为先用等价 harness 逐条跑通，权威验证在 CI 的 `swift test`。
- **回归检查**：自动保存关闭时与改动前完全一致；⌘S / Revert / 关闭确认提示逻辑未动；标记文本与超大文件两条限制保证不会把半成品或超预期体量写进磁盘。

### 修复（CI 证书签名在长构建末尾挂死，作业撞 6 小时上限，2026-11-22，Issue #121）

- **为什么改**：三个 `CMUX_DEV_SIGNING_*` secret 配好之后，`build.yml` 两次 dispatch（run 44762116495 / 44820370848）都在「构建 Release」这一步耗到 6 小时作业上限才被取消，后面的签名校验 / 打包 / 上传全部 skipped，证书签名链路一次都没成功出包。
- **先纠正一条误判**：把「日志最后一行是 codesign」当成卡住位置是错的——GitHub 的 step 日志按体积截断（构建步骤约 6.3 MiB），成功那次 r29（run 44561499331）的日志也停在同一类编译行（16:32:39，而构建实际跑到 17:33:54）。真凭据在取消时的收尾：`Terminate orphan process: pid (76285) (codesign)`——`xcodebuild` 已经退出、只剩一个 `codesign` 活着，说明卡在 `reloads.sh` 末尾那次用证书签最终产物的 `codesign --sign` 上。
- **根因**：导入步骤把临时钥匙串设成 `set-keychain-settings -lut 3600`（空闲 1 小时自动锁定）。构建要 1.5~2 小时，中途没有任何一步使用这个钥匙串，它必然在签名之前锁上；末尾那次 `codesign` 去等 SecurityAgent 解锁，runner 上无人应答 → 无限挂起，直到作业超时。
- **改了什么**：① `build.yml` 改成 `set-keychain-settings -l`（只锁睡眠、`no-timeout`）；② `set-key-partition-list` 不再 `|| true`，失败直接构建红；③ 把 `CMUX_DEV_SIGN_KEYCHAIN` / `_PASSWORD` 写进 `$GITHUB_ENV`，`reloads.sh` 签名前显式解锁、解不开即失败；④ `reloads.sh` 给 `codesign` 套 600 秒 watchdog（`CMUX_CODESIGN_TIMEOUT` 可调），卡住就报错而不是耗到作业上限；⑤ 构建步骤加 `timeout-minutes: 270` 兜底；⑥ 签名校验步骤打印 `security show-keychain-info`，下次从日志就能看到钥匙串状态。
- **怎么验证**：`bash -n scripts/reloads.sh` 与 `ruby -ryaml` 解析 workflow 均通过；`set-keychain-settings -l` 在 macOS 上用 `security show-keychain-info` 实测显示 `no-timeout`；perl `alarm` watchdog 实测按时杀掉子进程（exit 142）；随后 dispatch 一次完整构建确认端到端（结果补在本节下方）。
- **回归检查**：未配证书时导入步骤整段跳过、`CMUX_DEV_SIGN_KEYCHAIN` 不设 → `reloads.sh` 的解锁与 watchdog 都不激活，仍走原来的 `codesign` 路径；ad-hoc 分支保留 `|| true`；证书签名失败仍让构建失败。
- **端到端验证（2026-11-22，run 45000044880）**：修复后 dispatch 一次（main、arm64、jobs=2、cache=true）**成功**——job 总时长 47m31s、构建步骤 44m54s（远低于 2 小时上限，不再挂到 6 小时）；`security show-keychain-info` 在导入后与签名后都是 `lock-on-sleep no-timeout`；产物 `codesign -d --requirements -` 为 `identifier "com.xhqing.cmux" and certificate leaf = H"a186d9902f87057d5c4090c677d3ad1797323503"`，`codesign -dv` 显示 `Authority=cmux Local Code Signing`、`Sealed Resources version=2 rules=13 files=1898`，签名校验步骤 success。

### 更正（CloudPort 那条用例不是预算太窄，是主 actor 被占着，2026-11-21）

- **为什么改**：PR #129 把 `CloudPortRoutePlanTests.wait` 的预算从 10 秒提到 30 秒，当时的理由是「轮询预算在慢 runner 上不够」。run 44755916546（main `977671a`，含该改动）推翻了这条结论：`stopDuringStart` 把 **30 秒跑满**才报错，说明状态根本没有转过去，而不是「慢一点」。
- **改了什么**：只改注释与记录，不改行为——`wait` 保持 30 秒硬上限 + `Task.sleep(2ms)` 让出（这两点本身没坏处），但注释改成真实结论：同一进程里 XCTest 与 Swift Testing 混跑、1072 个套件并行，主 actor 会被别的测试长时间占着，而本用例等的 `stop()` 任务与它同一个 actor；光调 timeout 只能让失败变慢。`TODO.md` 的 T13 补上这次证据。
- **怎么验证**：与 run 44755916546 的日志对照（`CloudPortRoutePlanTests.swift:503`，failed after 30.021 seconds）；同一次跑里 codex 那条用例是通过的（第三次），所以 #128 的修法不受影响。
- **回归检查**：本次不动任何断言条件、不动产品代码。

### 修复（CI 证书信任命令改成 `-r trustRoot`，首次证书构建才能跑通，2026-11-20，Issue #121）

- **为什么改**：三个 `CMUX_DEV_SIGNING_*` secret 配好之后首次 dispatch `build.yml`（run 44756697684）在「导入签名证书」这一步就红了：`security import` 成功、`sudo security add-trusted-cert -d -r trustAsRoot -p codeSign` 报 `SecTrustSettingsSetTrustSettings: One or more parameters passed to a function were not valid.`（`errSecParam`）。带诊断的分支实测（run 44760741998，runner macOS 26.7.2）定位：同一条命令换成 `-r trustRoot` 立即 `exit=0`、`find-identity -v -p codesigning` 出现这张证书；`-r trustAsRoot` 才是失败那一支。自签名证书自己就是根，`trustRoot` 本来就是正确口径。
- **改了什么**：① `build.yml` 导入步骤改成 `add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain`（去掉 `-p codeSign`）；② 导出 PEM 后先校一次 `BEGIN CERTIFICATE` 再交给 `add-trusted-cert`，空 / 坏文件直接报「p12 与密码不匹配」，不再让它换来一句含糊的 `errSecParam`；③ `scripts/create-dev-signing-cert.sh` 打印的本地信任命令同步改成 `-r trustRoot`（原来教的也是错的）；④ `DEVELOPMENT.md` 第十节第 4 / 8 节同步这个结论与实测 run 号。
- **怎么验证**：诊断分支上已实测 `trustRoot` 让身份可用；修复后用 `workflow_dispatch` 跑一次完整构建，产物在本机 `codesign -dv` / `codesign -d --requirements -` 复核。
- **回归检查**：未配证书时行为不变（导入步骤仍整段跳过、只打 warning）；断言步（要求 `certificate leaf`、拒绝 `cdhash`）未改；证书轮换口径未变。

### 文档（CI 证书签名已启用 + 证书轮换的代价写清楚，2026-11-20，Issue #121）

- **为什么改**：三个 `CMUX_DEV_SIGNING_*` secret 已配进仓库，r29 之后的 Release 都该是证书签名；但 `DEVELOPMENT.md` 第十节还写着「可选」，既没写非交互配法（旧写法用 `pbcopy` 与交互输入，换台机器就无从下手），也没写轮换的真正代价。
- **改了什么**：第十节第 8 节重写成「已启用」口径：三个 secret 的含义 / 缺省后果、**密码不经命令行的**非交互配法、流水线两段行为（导入、`codesign -d --requirements -` 断言）、实测的 designated requirement（`identifier "com.xhqing.cmux" and certificate leaf = H"a186d9…"`，同一张证书签两次 DR 完全一致），以及**轮换 = TCC 授权再失效 + 全体手动重装一次 + 三个 secret 与本机 `~/.zshrc` 必须同批更新**。第 7 节补了下一个 Release notes 必须用的那句「首个证书签名版需手动重装一次」。
- **怎么验证**：对着上一条 `build.yml` 的证书签名实测（产物 requirement 为 `certificate leaf`、非 `cdhash`）；本次只改文档，不涉构建行为。
- **回归检查**：只动 `DEVELOPMENT.md`，workflow / 脚本 / 产物逻辑一行未改。

### 修复（Cloud 属性测试的轮询上限按 CI 负载放宽，2026-11-20）

- **为什么改**：`unit-tests` 全量在 CI 上（1072 个 suite 并行）会随机挂一条「等异步链路到位」的属性用例，每次挂的还不是同一条：r26（run 44279417854）与 r29 rerun（run 44561495533）挂的是 `CloudPortRoutePlanTests.stopDuringStart`（`wait` 10 秒到期，`phase` 未进 `.stopping`），修复分支合并后的 main（run 44688219519）挂的是 `CloudDesktopNavigationLifecycleTests.leaveAndReenter`（8 秒到期，`documentRequests == 2 && desktopConnected` 未成立）。两者各只手挂了 1 条，而且挂的是不同的用例——这与 `coordinationContentionResolvesWithinOneWaitingRequest` 那类「断言写错」不同，是**轮询预算**在慢 runner 上不够：这些链路在空载本机远不到 1 秒，CI 上却要 8–10 秒。
- **改了什么**：① `CloudDesktopNavigationFixture.waitForDocument` 的预算提成共享常量 `documentLoadBudget = 30s`，`CloudDesktopNavigationLifecycleTests` 里三处内联的 8 秒 `waitUntil` 全改用它（同一类文档加载链路，不拆成两种预算）；② `CloudPortRoutePlanTests.wait` 的 10 秒 → 30 秒，并把 `await Task.yield()` 忙轮询改成 `Task.sleep(for: .milliseconds(2))`——它等的是**同一个主 actor 上**的 `stop()` 任务，紧循环 yield 会把自己要等的任务一起卡住，睡眠式轮询让出执行权。
- **怎么验证**：`swiftc -parse` 三个文件均通过；合并后在 main 上手动 dispatch `unit-tests` 跑全量（9460 tests / 1072 suites）转绿。
- **回归检查**：只动轮询上限与让出方式，所有断言条件一字未改；超时仍是硬上限（真挂住还是会在 30 秒内报错，只是失败反馈变慢）；不涉及任何产品代码。

### 修复（`CodexWriterAdmissionRecoveryTests` 的 coordination 争用用例不再依赖调度时序，2026-11-20）

- **为什么改**：`coordinationContentionResolvesWithinOneWaitingRequest` 先 `flock(LOCK_EX)` 占住 `.coordination.lock`，再用 `asyncAfter(+0.3s)` 在后台释放，然后才发请求，断言首次请求必须回 `recovering: true`、第二次必须 `admitted: true`。这等于把「请求的第一次探测发生在 0.3 秒内」当成前提——主 actor 一忙（CI 上 1072 个 suite 并行、还有大量 AppKit 用例），请求的第一跳 `v2MainAsync`（取 restore record）就可能被压到 0.3 秒之后，探针于是看到 coordination 锁已释放、按设计判成 `claimLaunch`：首次请求回 `admitted`、第二次回 `concurrentLaunch`。产品行为是对的，错的是断言。CI r26（run 44279417854）与 r29（run 44561495533）挂的正是第 78、82 行这两条，而 r28 全量是绿的。
- **改了什么**：只改测试。coordination 锁改成**贯穿整个首次请求**持有，首次请求必然看到 `.changing`、返回 `recovering: true`；时长上限由 4 秒放宽到 6 秒（`CodexWriterLockSettle.delays` 合计 3.57 秒，6 秒仍能区分「走完 lock-namespace 的 settle 预算」与「整段耗在 8 秒证据等待上」）；拿到首次响应后再 `LOCK_UN`，第二次请求必然 `admitted: true`。删掉 `DispatchGroup` + `asyncAfter` 的定时释放。settle 循环「命名空间一释放就提前收手」的行为由 `CodexWriterLockTests.settleRetriesOnlyNamespaceChangesUntilTheyEnd`（在 `CMUXAgentLaunch` 包里、用假 `awaitChange` 驱动）覆盖，集成层不再重复承担这条时序断言。
- **怎么验证**：`swiftc -parse` 通过；`unit-tests` 工作流在修复分支与合并后的 main 各跑一次全量（9460 tests / 1072 suites）转绿；r29 那次失败的 job 重跑同一份代码也转绿（证明是 flake 而非回归）。
- **回归检查**：只动 `cmuxTests/` 与 CHANGELOG，产品代码（`TerminalController+AgentRestoreAdmission.swift`、`CodexWriterLockSettle.swift`、`CodexWriterLockInspector.swift`）一行未改；用例仍覆盖「coordination 争用下首次请求返回 recovering 且不耗尽 8 秒证据预算、第二次请求正常 admit」，只是不再断言调度时序。

## [0.65.2.2-r29] - 2026-11-19

### 新增（标题栏铃铛的未读角标可单独关闭：`notifications.titlebarBadge`，2026-11-19）

- **为什么改**：标题栏左侧铃铛右上角一直挂着蓝色未读数字（来源是 pi agent 的 turn-complete 通知），用户不想要这个角标，但其它通知能力（侧边栏未读、通知历史 / 面板、桌面弹窗、声音）都要留着。用户原话：「cmux左上角的这个通知角标能否关掉，设置成不通知」。
- **改了什么**：① 新增设置键 `notifications.titlebarBadge`（Bool，**默认 true**，`userDefaultsKey` = `notificationTitlebarBadgeEnabled`）：true 时维持「未读 > 0 显示角标」，false 时标题栏铃铛不画这个角标。② 角标文案抽成 `CmuxNotifications` 里的纯函数 `TitlebarBadgePresentation.label(unreadCount:isEnabled:)`，用 `@LiveSetting` 驱动（设置里一关、已开着的窗口立刻消失，不用重启）；上限格式不变，仍是 `min(count, 99)`（「99+」是 Dock 角标的格式）。③ 设置页在 App 段 Dock Badge 下面加一行 Toggle，并接入搜索（`titlebar-badge` 条目 + `app:titlebar-badge` 别名）、命令面板开关、`cmux.json` schema / 模板 / 文件映射。
- **怎么验证**：新增 `TitlebarBadgePresentationTests`（关闭时任意计数都返回 nil、0 不显示、1/42 原样、99/150 仍是 `"99"`）与 `TitlebarBadgeSettingTests`（catalog id / 默认 true、存 false 读回 false、reset 回 true）；`python3 scripts/generate-cmux-config-schema.py --check`、`swiftc -parse`、xcstrings / schema / 测试接线检查全绿；真机：设置里关掉后角标立刻消失、侧边栏未读徽标与通知面板不受影响，改回开立刻恢复。
- **回归检查**：① Dock 角标（`notifications.dockBadge`）与菜单栏、未读 pane ring / pane flash、桌面弹窗、声音、sidebar 重排全部未动，读的还是各自原有的键；② 默认值 true，且文件映射缺键时回落 `defaultTitlebarBadgeEnabled`，升级后行为与现在一致；③ `99+` 只属于 Dock 角标，标题栏仍是 `99`。

### 修复（构建产物可用固定证书签名，重建不再打断 TCC 授权，2026-11-19，Issue #121）

- **为什么改**：两个构建入口都用 `codesign --sign -`（ad-hoc），没有证书时 macOS 记下的 designated requirement 只能退化成产物的 cdhash，每次重建都变，系统于是把它当成「另一个 App」——屏幕录制、辅助功能等 TCC 授权每次重装都要重给一次，「系统设置 → 隐私与安全性 → 屏幕录制」里还会堆积同一个 App 的多条旧记录。换成固定证书后 requirement 变成 `identifier "com.xhqing.cmux" and certificate leaf = H"…"`，证书不变即重建不掉授权。
- **改了什么**：① 新增 `scripts/resolve-sign-identity.sh`：读 `CMUX_DEV_SIGN_IDENTITY`，未设 / 空 / 全空白 → `-`（行为不变，stderr 说明 ad-hoc 的代价），显式 `-` 照办，其它值按名字或 SHA-1 前缀在 `security find-identity -v -p codesigning` 里匹配，**找不到非零退出、stdout 为空**（绝不静默回退 ad-hoc）；② `scripts/reload.sh` / `scripts/reloads.sh` 改成用解析出的身份，其余 flags 与 `CMUX_ALLOW_UNSIGNED_DEV_APP` 容错语义不变，构建前解析（配错时立刻失败）；`reloads.sh` 里 ad-hoc（`-`）保留原来的 `|| true`，用证书签名时失败即让构建失败（否则产物会静默停在 ad-hoc 上）；③ `build.yml` 支持三个可选 secret（`CMUX_DEV_SIGNING_CERT_P12_BASE64` / `CMUX_DEV_SIGNING_CERT_PASSWORD` / `CMUX_DEV_SIGNING_IDENTITY`）：配了才导入临时钥匙串 + `add-trusted-cert -r trustAsRoot -p codeSign`，导入失败即构建失败；构建后新增断言（`codesign -d --requirements -`，配了身份时必须出现 `certificate leaf`，出现 `cdhash` 就 fail）；④ `pr-checks.yml` 的 `checks` job 新增一个 <2 秒的 step 跑 `scripts/tests/test_resolve_sign_identity.py`（job 名与其它 step 未动）；⑤ 新增 `scripts/create-dev-signing-cert.sh`（生成 / 导入 / 导出可恢复的 p12，备份到 `~/.dev/private/cmux/signing/`，同名证书拒绝覆盖，「始终信任」只打印步骤）；⑥ `build-sign-upload.sh` 的 `SIGN_HASH` 注明是上游 Developer ID 指纹、不在本仓库发版链路，pre-flight 增加身份可用性检查；⑦ 文档同步：`DEVELOPMENT.md` 新增第十节，`PATCHES.md` 新增 P16，README 双语、`.pi/APPEND_SYSTEM.md` 把 ad-hoc 表述改准确。
- **怎么验证**：`python3 scripts/tests/test_resolve_sign_identity.py -v`（8 项，1 项因本机无证书 skip）全过；`bash -n` 五个改动脚本全通过；`ruby -ryaml` 解析两个 workflow 通过；真机验收需要先按 DEVELOPMENT.md 第十节建证书并「始终信任」，再设 `CMUX_DEV_SIGN_IDENTITY` 重建两次，确认屏幕录制授权不再失效。
- **回归检查**：① 未设 `CMUX_DEV_SIGN_IDENTITY` / CI 未配证书时，产物仍是 ad-hoc，构建行为与以前一致（多一行日志说明）；② `CMUX_ALLOW_UNSIGNED_DEV_APP` 与 `reloads.sh` 对 codesign 失败的容错语义未变；③ `checks` job 名未改，只新增一个 step；④ 完整构建仍需 `build-macos` 兜底（本机不跑）。

## [0.65.2.2-r28] - 2026-11-19

### 新增（Markdown 面板就地编辑：一个光标、点哪儿改哪儿，不再弹编辑框，2026-11-19）

- **为什么改**：旧实现点一个块会浮出一个带边框、阴影和「⌘↩ 保存 · Esc 取消」提示的编辑框；它还是 `position: fixed` 定位、按点击那一刻的视口坐标摆的，页面一滚动框就漂到别处。用户的原话是「我要和 vscode 里面的编辑功能一模一样，就是一个光标，然后直接在光标处编辑」。
- **改了什么**：① 点块不再新建任何浮层——直接给该块本身设 `contenteditable`，用 `document.caretRangeFromPoint(点击坐标)` 把光标落在指针处（`focus()` 必须在设选区之前，否则选区会被 focus 重置到块首）；拖选（mousedown/mouseup 位移 > 4px）不算激活。② 提交时只把**被编辑的那一块**重新序列化成 markdown（标题 / 段落 / 列表 / 引用 / 围栏代码 + 行内 strong / em / del / code / 链接 / br），其余块逐字节不动；`Enter` 用 `insertLineBreak` 让块保持成一块，`Esc` / `⌘↩` / 点块外都提交（`Esc` 是提交不是回滚，与 VS Code 一致）。③ 含图片 / 表格 / 数学 / Mermaid / Vega / frontmatter 的块不进入编辑——这些块无法可靠地由 HTML 反序列化回源码，宁可只读也不改坏原文（需要时切文本模式）。④ `__cmuxRenderMarkdown` 的「要不要替换 DOM」判定改为先把编辑器自己打的痕迹（块偏移属性、`cmux-block`、编辑态的 `contenteditable`）从现状里剥掉再比：否则宿主每次把提交结果回推时都会被判成「变了」并整篇替换，把用户刚在下一段点的光标冲掉。⑤ 删掉编辑框样式（`.cmux-block-editor*`、`.cmux-block[hidden]`）与块的悬停底色。
- **怎么验证**：新增 `scripts/tests/test_markdown_editor_inplace.swift`，在离屏 WKWebView 里加载真实 `shell.html` + `markdown-editor.js`，派发鼠标事件、用 `execCommand('insertText')` 打字、再经 `CmuxMarkdownEditor.flush()` 读回 markdown，**53 项断言**覆盖：点击无浮层 / 无 textarea / 无提示、块位置不位移、光标落在指针处、打字落在光标处、只改被编辑块、标题 / 列表 / 引用 / 代码围栏 / 行内强调往返、复杂块不被破坏、滚动时编辑面随文本走、锁定态只读、`Esc` 保留输入、切换块时两边改动都在、宿主回声不丢正在编辑的块。该 harness 已挂进 `checks` 门禁（约 10 秒，不需要 app 构建）。
- **回归检查**：① Swift 侧接口（`install` / `uninstall` / `setLocked` / `markRendered` / `flush` / `closeActiveBlock` 与 `change` / `readonly` 消息）未变，`.editor` 模式的保存链路（`commitEditorAndSave` → `flush` → 写盘）未变；② 锁定态点击闪光提示与 `markdown.editor.locked` 记忆保留；③ 预览模式与文本模式行为不变；④ 含 Mermaid / KaTeX / 图片的文档因为 fragment 与已后处理的 DOM 不相等，仍走整篇重渲染——那类块本来不可编辑。

## [0.65.2.2-r27] - 2026-11-19

### 修复（Markdown 面板的锁 / 笔滑钮改成 VS Code 的 1:1 复刻，2026-11-19）

- **为什么改**：蓝底激活态是 22×22 / 5px 圆角方形，VS Code 的 Markdown Editor 是 58×32 的胶囊 + 24px 正圆，锁 / 笔图标也是自己画的近似形状，与用户日常看到的 VS Code 不一致。
- **改了什么**：滑钮改成 VS Code `@vscode/markdown-editor` 的实测参数——容器 58×32、`border-radius: 999px`、内边距 3、两列 24px 网格（gap 2）、一块 24px 正圆指示垫在 `is-locked` 之间滑动 26px；锁与笔改用 VS Code 自己的 16px SVG 路径（`viewBox="0 0 16 16"`，锁是「锁体轮廓 + 锁孔」两条 path，笔是 VS Code 的实心铅笔）；未激活图标 `#cccccc` 62%（深色文档上呈 `#8a8a8a`）、激活图标纯白；胶囊空闲填充透明（VS Code Dark Modern 的 `button.secondaryBackground` 就是 `#00000000`）、描边白色 10%、蓝色 `#0078d4`（浅色主题 `#005fb8`）、阴影 / 悬停 / 焦点环 / 2s 镜面扫光都按 VS Code 的 `editor.css` 抄。`aria-pressed` 去掉，状态改由与 VS Code 相同的 `aria-label` / `title` 承担。
- **怎么验证**：`node --check Resources/markdown-viewer/markdown-editor.js`；headless Chrome 以 2x 渲染滑钮，逐项断言容器 58×32、圆垫 24×24 正圆（`border-radius` 50%）、圆垫深色态 `#0078d4`、图标 16×16 且未激活 `#8a8a8a`、激活白色、空闲填充与背景同色、浅色主题 `#005fb8`；再与参考截图同尺寸裁切比对几何位置。
- **回归检查**：块内就地编辑、锁定点击闪光泽、`markdown.editor.locked` 记忆、`readonly` 消息桥、块编辑浮层样式均未改；只动滑钮的 DOM / CSS。

## [0.65.2.2-r26] - 2026-11-18

### 新增（浏览器第四档主题 Force Dark：内置 Dark Reader，把没有深色主题的站点也变深色，2026-11-18，Issue #109）

- **为什么改**：现有「Browser Theme」只把 `WKWebView.appearance` 设成 `darkAqua`，网页收到 `prefers-color-scheme: dark` 后是否变暗完全由站点自己的 CSS 决定；站点自身不支持深色时，选 Dark 没有任何视觉变化（实测 `business.facebook.com/business/loginpage/`：`matchMedia` 已返回 true，但 `<body>` 背景固定 `rgb(233, 235, 238)`、根节点没有 `.__fb-dark-mode`）。用户日常在 Chrome 用 Dark Reader 解决这类站点，希望 cmux 内置同等能力。
- **改了什么**：① vendor npm `darkreader` 4.9.135（MIT，独立 API 构建）到 `Packages/macOS/CmuxBrowser/Sources/CmuxBrowser/Resources/ForceDark/`，`THIRD_PARTY_LICENSES.md` / `PATCHES.md` 各补一条；② 两个 `BrowserThemeMode`（`CmuxSettings` 包与 app target）加 `.forceDark`（raw value `forceDark`），`browser.theme` 的 JSON schema 同步加枚举值并重新生成内嵌 schema；③ 新增 `BrowserForceDarkPolicy`（只放行 http/https 且有 host 的页面，例外按 host 精确 / 子域匹配，归一化大小写、端口、末尾点）、`BrowserForceDarkSettings`（`browserForceDarkExcludedHosts`，写入前归一化去重，变更时发通知）、`BrowserForceDarkRuntime`（引擎 + 薄 bootstrap 拼成 `.atDocumentStart` 主框架 user script，JS 里按 `location` 复核一次，`DarkReader.enable({brightness:100,contrast:100,sepia:0})`，页面级标记防重复，异常 `console.warn`）；④ 面板与 popup（含嵌套 popup）在主题切换、主框架导航开始、profile 切换、webview 丢弃替换、workspace reattach、WebContent 崩溃重建后装配同一套脚本，切档时对已加载文档即时 enable / disable，且不进入 automation 的 `clearBrowserAutomationUserScripts` 清理范围；⑤ 工具栏「⋮」溢出菜单加「Force Dark on This Site」复选项（勾选 = 当前 host 进例外列表、页面立即恢复原样，其它已开标签页经通知同步）；⑥ 设置页 Themes → Browser Theme 自动带出第四档，补副标题说明与搜索别名（force dark / 强制深色 / dark reader），新增三条文案（9 种语言）。
- **怎么验证**：`swiftc -parse -enable-bare-slash-regex` 对全部改动文件通过；`python3 scripts/check-swift-packages.py --package Packages/macOS/CmuxBrowser --package Packages/macOS/CmuxSettings --build-only` 本机编译通过（本机是 CommandLineTools，`swift test` 只能由 CI 跑）；`python3 scripts/generate-cmux-config-schema.py --check`、`./scripts/lint-pbxproj-test-wiring.sh`、`python3 scripts/lint-xcstrings.py`、`python3 scripts/localization_defaults.py` 本机全绿（`localization_catalog.py check` 仍只有既有的 6 条 `markdown.web.mathRenderFailed` 缺 locale）。
- **回归检查**：① `.forceDark` 的 native 行为与 `.dark` 完全一致，引擎只在选中第四档且页面通过策略时注入，System / Light / Dark 三档行为不变；② `browser.theme` 旧值与废弃的 `browserForcedDarkModeEnabled` 迁移逻辑未动；③ automation 注入路径（`browser.addscript` / `addstyle`）与它们的清理范围未改；④ PR 门禁 `checks` 的检查项与 job 名未改（新增的 Swift 包测试由已有的 `check-swift-packages.py` step 覆盖）。

### 变更（测试分层：CI 只跑 headless 可信的部分，本机跑全量，2026-11-18，Issue #98）

- **为什么改**：`unit-tests` 全量实测 182 分钟，XCTest 4112 条里 137 个失败、Swift Testing 10029 个 test case 里 211 issues。失败几乎全部是「需要真实窗口服务器 / 键盘事件 / 登录账号与 Cloud、模拟器环境」的用例——headless runner 上本来就没有这些环境，红了不代表代码坏了，但一个永远红的门禁等于没有门禁。
- **改了什么**：① `unit-tests.yml` 用 `-skip-testing:` 排除 17 个 headless 不可信分组（不改测试代码、不动 `project.pbxproj`）；② 新增 `scripts/test-all-local.sh`，本机跑全量、不做任何跳过；③ `DEVELOPMENT.md` 新增 9.4a 节，写明「CI 可信层 / 本机层」的划分、跳过清单与维护规则。
- **回归检查**：① 测试代码零改动，PR 门禁 `checks` 未改；② 构建与产物链路未改；③ 从清单移除某组前必须先在 CI 上跑一轮确认稳定（每轮约 3 小时）。
- **第二轮（同日）**：第一轮实测（`44244882707`，139 分钟）后 XCTest 从 137 → **2** 个失败、耗时少 43 分钟，但 Swift Testing 仍剩 176 issues——漏掉 26 个同样依赖窗口 / 键盘 / 远端 tmux 的 suite。补齐跳过清单（共 44 条，含 `MarkdownPanelTests` 的单条远程图片用例），并把 `GhosttyKeyEquivalentRegressionTests` 整类加入。

- **第三轮（同日）**：第二轮实测（`44262621179`，125 分钟）后只剩 12 个失败点：XCTest 1 个（`AccessibilityInsertTextRegressionTests`，无障碍输入自动化）、Swift Testing 11 个（WebKit 在 headless 下抛 JS 异常、媒体播放器无音频设备、窗口/侧边栏与远端 tmux 焦点拓扑）。全部确认是环境相关、无真回归，补齐到 55 条。
- **第四轮（同日）**：第三轮实测（`44282048095`，141 分钟）后 **XCTest 3235 条 0 失败**，Swift Testing 9470 条只剩 `SidebarHiddenPresentationTests.visibilityToggleKeepsAppKitTableContainerMounted`（侧边栏隐藏/显示时的 AppKit 表格行数、Cloud 行与焦点边界断言，需真实窗口与焦点系统），补入清单后为 56 条。
## [0.65.2.2-r25] - 2026-11-16

### 变更（单元测试拆为独立 workflow，修正出包时间线，2026-11-16，Issue #93）

- **为什么改**：r24 的实测把上一轮改动的缺口暴露清楚了——构建 82 分钟、打包 + appcast + 上传产物共 54 秒（85 分钟产物就绪），但 `attach-release-asset` 由 `workflow_run: completed` 触发，而单元测试还在同一个 workflow 里跑（Debug 整套重编 90 分钟 + XCTest 20 分钟 + Swift Testing 87 分钟以上），workflow 要等它结束或超时（180 分钟）才 `completed`，资产因此晚挂 1.5~2 小时。
- **改了什么**：① 新增 `.github/workflows/unit-tests.yml`：tag 推送 / 手动 dispatch 触发，独立的 `cmuxTests` 执行通道（超时 360 分钟、始终上传测试日志），与 `build-macos` 并行；② `build.yml` 删掉单元测试 step，只负责构建与出包（约 86 分钟结束）；③ `attach-release-asset.yml` 的注释与判据说明同步（判据本身仍看「上传产物」step）；④ `DEVELOPMENT.md` 第 9.4 节改写。
- **回归检查**：① PR 门禁 `checks` 一字未改；② Release 构建、签名、产物校验、appcast 生成与校验全部未动；③ 资产挂载时点从「测试结束后」提前到「构建结束后」；④ 测试仍然每次都跑、结果独立可见（含完整日志 artifact）。

## [0.65.2.2-r24] - 2026-11-16

### 变更（单元测试移出出包关键路径 + 测试编译修复，2026-11-16，Issue #93）

- **为什么改**：r22 的单元测试 step 在 45 分钟超时；r23 把超时提到 180 分钟后测试终于开始跑，却卡在编译错误：`cmuxTests/RCChannelIdentityTests.swift` 用了 `CmuxGhosttyConfigPathResolver` 却没有 `import CmuxFoundation`（该类型在 Issue #70 之后搬进了 SwiftPM 包）。两次都因为测试 step 排在打包 / 上传之前，Release 建出来却没有 zip / sha256 / appcast，装不上新版——测试把安装包变成了陪葬品。
- **改了什么**：① `.github/workflows/build.yml` 把「单元测试（cmuxTests）」step 移到「上传产物」之后，产物先出、先挂，测试失败只让这次 workflow 标红；② `.github/workflows/attach-release-asset.yml` 的判据从「整个 run 结论是 success」改成「build job 的『上传产物』step 是 success」，手动补挂时也从最近 tag 构建里挑真正上传了产物的 run（不再用 `--status success`，否则测试红但产物完整的 run 会被漏掉）；③ `cmuxTests/RCChannelIdentityTests.swift` 补 `import CmuxFoundation`，修掉 r23 的测试编译错误。
- **回归检查**：① PR 门禁 `checks` 一字未改（job 名与检查项不变）；② Release 构建、签名、产物校验、appcast 生成与校验全部未动；③ 单元测试仍然每次都跑、结果可见，不再阻塞资产上传；④ 版本号不动（CI / 测试类改动）。

### 修复（Markdown 面板不跟随磁盘更新，Issue #94，2026-11-16）

- **为什么改**：Markdown 面板（预览 / 就地编辑 / TextEdit）在文件被外部替换后（`git checkout` 的 `unlink + create`、编辑器的原子保存）会一直显示旧内容，点工具栏 Refresh 也毫无反应，只有关掉标签重开才正常。根因不在 `FileWatcher`（用独立探针直接驱动 `CmuxFoundation` 的 `FileWatcher`，`unlink + create`、`rename`、原地写入各产生一次事件，多轮替换后仍正常重挂），而在 `MarkdownPanel` 的重载决策层，两处缺陷叠加：① `applyLoadedResult` 的 dirty 分支既不更新 `content`、也不给任何可见反馈，于是自动刷新与手动 Refresh 都被静默拦下；② `lastObservedFileState = postReadFileState` 在 dirty 判断**之前**无条件执行，被拦下的那次 reload 已经把观察指纹推到最新磁盘状态，此后 `handleObservedFileChange()` 的 `guard state != lastObservedFileState` 再也过不去，watcher 事件全被吞掉。另外自动刷新只有 watcher 一条链路，面板长时间不可见 / 系统睡眠唤醒后事件丢失就没有兜底。
- **改了什么**：`Sources/Panels/MarkdownPanel.swift` 新增 `hasPendingExternalChange` 与 `acceptPendingExternalContent()`；`applyLoadedResult` 重排成「只有真正采纳了磁盘状态的结果才推进指纹」——dirty 分支保留旧指纹并置 pending（磁盘内容与本地编辑相同时不置），成功应用与 `.unavailable` 分支推进指纹并清 pending；新增 `reconcileExternalFileState()`，供面板重新可见时比一次 `FilePreviewFileState`（不引入定时器）。`Sources/Panels/MarkdownPanelView.swift` 在 markdown 内容顶部加一条提示条（文案 +「载入磁盘版本」按钮），并在 `isVisibleInUI` 由 false 变 true 时调用 `reconcileExternalFileState()`。`Resources/Localizable.xcstrings` 补两条文案（10 种语言），`PATCHES.md` 记一条 P14（含 rebase 时必须重新保证的两条语义）。
- **怎么验证**：`swiftc -parse -enable-bare-slash-regex` 对两个改动文件通过；包层无改动（`FileWatcher` 的两个新用例是回归网，与本次实现无关）。app target 测试 `cmuxTests/MarkdownPanelTests` 的三条用例（dirty 时产生 pending、载入磁盘版本后清空、被拦下的 reload 不推进指纹）只能在 `build-macos` 的 `xcodebuild test` 或 Xcode 里跑——PR 门禁不编译 app target。真机验收：开一个 Markdown 面板 → 改文件（编辑器保存 / `git checkout`）→ 预览跟随更新；在 TextEdit 里改字不保存 → 同样的外部更新 → 出现提示条 → 点「载入磁盘版本」→ 显示磁盘内容。

## [0.65.2.2-r23] - 2026-11-13

### 变更（build-macos 单元测试 step 超时，2026-11-13）

- **为什么改**：`v0.65.2.2-r22` 的 `build-macos` 因「单元测试（cmuxTests，scheme cmux-unit）」step 在 45 分钟超时失败——日志里没有任何 `Test Suite` / `Executed N tests`，测试一条都没跑，超时那一刻仍在编译 `Sources/Panels/FilePreviewPanel.swift`。根因是 `cmux-unit.xcscheme` 的 TestAction 用 `Debug` 配置，而正式构建走 `Release`（`scripts/reloads.sh`）；配置不同，即使共用 `/tmp/cmux-build` 的 derivedData，`xcodebuild test` 也要把所有 SwiftPM 包与 app target 整套重编（完整构建 2~4 小时），45 分钟根本不够。该 step 排在打包 / 上传产物之前，一超时后面全部跳过，zip 没生成，`attach-release-asset` 被跳过，r22 的 Release 因此没有 assets。
- **改了什么**：只把该 step 的 `timeout-minutes` 从 45 提到 180（仍在 job 级 `timeout-minutes: 360` 之内），并在上方注释补一句说明为什么需要这么久；测试命令本身一字未改，PR 门禁 `checks` 与其它 step 均不变。冷构建 + 测试的真实耗时、以及是否改 `-configuration Release` 或做分片，留待实测后由单独 PR 处理（见 `TODO.md` T10）。

## [0.65.2.2-r22] - 2026-11-13

### 变更（cmuxTests 接进 build-macos；补 Worker 测试只读约束，2026-11-13）

- **为什么改**：`cmuxTests/` 下已有 17 个测试文件（含空窗口状态、标签页关闭路由等），但 PR 门禁 `checks` 只做语法 / schema / 测试接线 / gitleaks，一条测试都不跑——测试写了没人跑，等于没有防护网。PR 门禁又不能装它：`cmuxTests` 用 `@testable import cmux` 依赖整个 app target，跑一次等于再走一遍完整构建（2~4 小时），与「门禁几分钟内跑完」的取舍直接冲突。
- **改了什么**：① `.github/workflows/build.yml` 在 Release 构建之后加 `xcodebuild test -scheme cmux-unit -only-testing:cmuxTests`（复用同一 derivedDataPath、step 超时 45 分钟）——接在本来就是长任务的 `build-macos` 里，tag / dispatch 触发时把回归拦在发版前；② `DEVELOPMENT.md` 第九节改写：说明 `cmuxTests` 落在 `build-macos` 而不是 PR 门禁的原因，以及 `cmuxCLITests`（不依赖 app）才是将来可能进门禁的候选；③ `.pi/APPEND_SYSTEM.md` 新增「测试文件对 Worker 只读」节。
- **回归检查**：① PR 门禁 `checks` 一字未改（job 名与四项检查保持原样，分支保护不受影响）；② `build-macos` 的构建步骤、签名、产物校验、appcast 签名全部未动，只在构建之后多一个 step；③ 版本号不动（CI 与文档类改动）。

### Fixed
- **Markdown 面板的锁 / 笔滑钮在深色文档上是白底胶囊，跟 VS Code 的 Markdown Editor 差很远**：根因不在样式本身，而在 `MarkdownWebRenderer.applyTheme` 只把主题色（`--bgColor-muted` / `--borderColor-default` …）注入到 `document.getElementById('content')`，而滑钮挂在 `document.body` 下、在 `#content` 外面——这些变量一个都取不到，全部落回浅色主题的兜底（`#ffffff` 填充 / `rgba(31,35,40,.15)` 描边），深色面板上自然是一片白。现在 `applyTheme` 把同一批变量**同时**写入 `document.documentElement`（`--bgColor-default` 除外：它的值是 `transparent`，是为内容区准备的，注入根节点会让同样在 `#content` 外面的浮动块编辑浮层变透明）；`.markdown-body` 自己声明了同名变量，所以内容区观感不变。滑钮的填充改用 `--bgColor-muted`（与文档背景对比度 1.09：差异看得见但不刺眼）、1px 描边改用 `--borderColor-default`（1.92：比填充更亮的灰轮廓，把轮廓勾出来），正好就是用户要的「内部背景跟文档背景几乎一样、边缘一圈更浅的灰」。
- **滑钮布局与激活态对齐 VS Code：锁在左、笔在右，两个图标常驻可见**：以前 `syncLockUI()` 用 `hidden` 把非激活那个图标藏起来，视觉上像「半个胶囊」。现在两个图标始终显示，只靠 `is-locked` class 决定谁是激活态——激活的图标垫一块 `#0078d4`（VS Code 经典蓝）的 22×22 / 5px 圆角方形、图标纯白，未激活图标为 `#8a8a8a`（浅色主题覆盖成 `#616161`）；整体尺寸与位置（54×28 / 圆角 14 / 内边距 2 / gap 2）没动。
- **就地编辑的块编辑浮层在深色文档上是白底 + 浅蓝描边**：浮层同样挂在 `document.body` 下、在 `#content` 外面，`background: var(--bgColor-default, #ffffff)` 落到了白色兜底、`border` 落到了 `rgba(84,174,255,.6)` 浅蓝兜底，正文色 `var(--fgColor-default, #1f2328)` 也落到近黑（改成深底后会隐形）。`--bgColor-default` 注入的值是 `transparent`，本来就遮不住正文，所以给 `MarkdownWebTheme` 新增 `surface`（面板不透明底色，`resolve` 里取 `base.markdownCSSColor`），由 `applyTheme` 以 `--cmux-panel-surface` 注入根节点；浮层背景改用它（与文档底色完全一致）、描边改成与滑钮同一套 `--borderColor-default`（深色下 1.92 对比度的中性灰，不再是浅蓝），阴影加深到 `rgba(0,0,0,.45)`（深色底上 0.22 基本看不见），圆角 8px 与 padding 不变。文字色不靠兜底：新增 `inheritContentPalette()`，建浮层时把 `#content` 的 `--fgColor-default` / `--fgColor-muted` 计算值抄到浮层上，浮层正文与提示用的就是文档正文那一套颜色（深色下 `#e6edf3` / `#8d96a0`）。

## [0.65.2.2-r21] - 2026-11-12

r20 的 `build-macos` 因下面这条 app target 类型错误失败，Release 建出来了却没有产物；本版补上修复后重新发版（r19、r20 两个无产物的 Release 均由本版取代）。

### Fixed
- **`GhosttyTerminalView` 用实例访问 `CmuxGhosttyConfigPathResolver.releaseBundleIdentifier` 这个 `static let`，导致 app target 编译失败（r20 构建失败原因）**：Issue #70 在 `loadCmuxConfigFileIfNeeded` 里新增了「首次启动从旧 App Support 迁移配置」的逻辑，写成了 `resolver.releaseBundleIdentifier`（`resolver` 是实例）——Swift 不允许通过实例访问 static 成员，报 `static member 'releaseBundleIdentifier' cannot be used on instance of type 'CmuxGhosttyConfigPathResolver'`。改为 `CmuxGhosttyConfigPathResolver.releaseBundleIdentifier`。
  - 同一批 #70 漏改共两处，均属 **app target 类型错误，PR 门禁拦不住**：`checks` 只做 `swiftc -parse`（语法）与 `Packages/` 下 SwiftPM 包的 build/test，`CLI/` 与 `Sources/` 是 app target，只能由 `build-macos` 兜底（`TODO.md` T10 记录的缺口）。
  - 这次把 #70 / #71 删除或改名的符号做了残留引用扫描：`CmuxApplicationSupportDirectories`、`shouldIgnoreNativeLegacyBaselineForUnparsedAppearance`、`shouldLoadLegacyGhosttyConfig`、`shouldIncludeLegacyGhosttyConfigInScanPaths`、`releaseFallbackChannelSuffixes`、`allowsReleaseFallback`、`matchesChannelBundleIdentifier` 均已无引用；`CmuxGhosttyConfigPathResolver` 的其余调用点（`loadConfigURLs` / `activeOrEditableConfigURL` / `editableConfigURL` / `migrateLegacyAppSupportConfigIfNeeded`）参数与签名一致。

## [0.65.2.2-r20] - 2026-11-11

r19 的 `build-macos` 因下面这条 CLI 编译错误失败，Release 建出来了却没有产物（没有 zip / sha256 / `appcast.xml`，`attach-release-asset` 因此跳过）。本修订补上修复后重新发版，r19 那条无产物的 Release 由本版取代。

### Fixed
- **`cmux config` / `cmux docs` 的帮助与 JSON 输出里仍引用已改名的 `ghosttyConfigDisplayPath`，导致 app 编译失败（`type 'CMUXCLI' has no member 'ghosttyConfigDisplayPath'`）**：Issue #70 把该常量改名为 `cmuxGhosttyConfigDisplayPath`（因为它现在指向 cmux 自己的 `~/.config/cmux/config.ghostty`），但 `CLI/CMUXCLI+Config.swift` 的三处引用没跟着改，`cmux-cli` target 在完整构建时报 3 个类型错误。PR 门禁只做 `swiftc -parse`（语法）与 SwiftPM 包的 build/test，`CLI/` 属 app target，类型错误只在 `build-macos` 暴露——这也是 `TODO.md` T10 记录的门禁缺口。修好引用的同时把这两处文案改成与 `cmux docs` 一致的口径（cmux 只读自己的 Ghostty 格式配置，不再读 Ghostty 的配置文件）。

## [0.65.2.2-r19] - 2026-11-11

### Fixed
- **后台忙碌时偶发的 50–115 ms 按键尖峰（Issue #45）：滚动回写检查点不再在主线程格式化整段 scrollback**。`.12` 版本的探针日志里 584 个按键有 2 例 53.70 ms / 101.41 ms 落在「后台忙碌」时段（开头两例属冷启动，归 Issue #44）。定位结论：`SessionScrollbackCheckpoint` 的导出走 Ghostty 的 `write_screen_file:copy,vt`，会把该终端**整段历史**格式化在主线程上，4000 行的上限是导出**之后**由非主线程读临时文件时才截断的——而检查点只对「有后台输出」的 pane 触发，所以它天然只在用户跑构建 / 日志在流时落到输入路径上；5 s 打字静默是「导出开始前」的一次性检查，挡不住「导出跑到一半用户重新开始敲键」。现在改走 Ghostty 的有界格式化（`readBoundedScreenTailVT`，只格式化最新 N 行），与 quit 快照路径早就采用的做法一致；运行时不支持时仍回退原来的临时文件导出。导出预算、每轮最多 3 个、超预算退避 600 s、打字静默期等既有约束一条没放松。
- **终端拿到焦点后的第一个可打印键不再为「键盘布局 / 输入源」的冷加载付费（Issue #44）**：`KeyLatencyProbe` 在 `.12` 上实测第 1 键 66.30 ms、第 2 键 115.71 ms、第 3 键起 11.42 ms，稳定态 p50 6~8 ms。读代码 + 在本机做冷启动测量后确认了其中一块一次性开销：按键路径上的 `KeyboardLayout.id`、`KeyboardLayout.character(forKeyCode:)`（`unshiftedCodepointFromEvent` 用它）每次都要先 `TISCopyCurrentKeyboardInputSource()` 再 `UCKeyTranslate(..., LMGetKbdType(), ...)`，而这两步都是「进程内第一次调用才贵」——在 macmini（Intel / macOS 12.4）上实测 `TISCopyCurrentKeyboardInputSource()` 冷 30~45 ms、`LMGetKbdType()` 冷 19.3 ms，之后都是 0.00 ms；AppKit 自己的 `NSEvent.characters(byApplyingModifiers:)` 与它们共用同一份缓存（冷 30.9 ms，预热后 0.00 ms）。默认安装启动阶段不会碰这些 API（`systemWideHotkey.enabled` 默认关闭，菜单快捷键用的是存下来的字符串），所以这笔开销一直留到第一个按键。现在 `Sources/KeyboardLayout.swift` 新增 `warmCaches()` / `scheduleCacheWarmup()`，在终端 surface 就绪后 0.25 s 把这份缓存跑一遍（每进程最多一次，跑之前有守卫），不叠在 surface 创建和第一帧上。预热是纯读的：只调 `TIS*` / `LMGetKbdType` / `UCKeyTranslate`，**不构造也不解释任何 `NSEvent`**——`interpretKeyEvents` 会走 `insertText`，在终端里等于真的把字符打进 shell，还可能让输入法进入组合状态，所以那一段刻意不预热。
- **探针补了三段口径，用来定位「还慢在哪里」**：`keyEquivalent`（window 级 key-equivalent 入口，和 `keyDown` 一比就能分出「排队等主线程」还是「我们自己的 key-equivalent 路由慢」）、`keyDown.end`（这个键处理了多久，以及其中 `layoutIdMs` / `interpretMs` 两段；一个键处理得久，下一个键才会慢）、`warmKeyboardLayout`（预热自身的耗时）。都挂在原有的默认关闭开关下，关闭时每个键只多一次静态 `Bool` 判断。

### Added
- **探针日志现在能直接回答「这次尖峰是哪个后台任务造成的」**：`KeyLatencyProbe` 在同一个 `~/.local/state/cmux/key-latency.log` 里追加 span 行 `<unixTime> <activity> <durationMs> [detail]`，覆盖 `scrollbackExport`（一次检查点导出的主线程耗时）、`sessionAutosave`（一次自动保存 tick）与 `mainTurn`（主线程单回合 ≥ 20 ms，由一个只在探针开启时安装的 runloop 观察者记录，Release 版同样生效）。新增 `scripts/analyze-key-latency.py` 把尖峰与重叠 span 对起来：有 span 覆盖 → 就是它；只有 `mainTurn` → 主线程在跑没插桩的代码；连 `mainTurn` 都没有 → 事件进 app 之前就被拖住了，该去抓 `sample` / `spindump` 而不是改 cmux 代码。

- **控制 socket 启动链路在 Release 下也能留下诊断信息（Issue #43 的后半段）**：本自建版是 ad-hoc 签名、没有遥测，`StartupBreadcrumbLog` 又只对 nightly / rc / debug 身份开启，所以「监听器一直没起来」这件事在用户机器上一点痕迹都不留（#43 的根因——发布包里烤进了构建机的 home——已由 #46 修掉，但当时取证只能靠把发布 zip 里的 `Info.plist` 抠出来看）。现在：
  - `StartupBreadcrumbLog.isEnabled(bundleIdentifier:environment:)` 抽成可测的纯函数，`com.xhqing.cmux`（含带 tag 的变体）也开启启动日志，写入 `~/Library/Logs/cmux/startup-com.xhqing.cmux.log`；`CMUX_DISABLE_STARTUP_BREADCRUMBS=1` / `CMUX_STARTUP_BREADCRUMBS=1` 照旧可覆盖。
  - 新增 `SocketStartupLog`：监听器生命周期（`socket.listener.*`）落启动日志；每次启动尝试额外记 `mode` / `path` / `source` / socket 目录状态（`missing` / `writable` / `read_only` / `not_a_directory` / `not_absolute`）；监听器失败另走 `os.Logger`（subsystem `com.cmuxterm.app`、category `ControlSocket`）打 error 级日志，附 stage、errno 文本与一句 hint——目录不存在时直接点明「可能是 `CMUX_SOCKET_PATH` 在别的机器上烘焙过」。查法：`log show --predicate 'subsystem == "com.cmuxterm.app" AND category == "ControlSocket"' --last 10m`。
  - `AppDelegate` 的两条启动路径（bootstrap / `mainWindow.register`）都记一条 start attempt（不健康时带 `failureSignals`）；访问模式为 `off` 时记 `socket.listener.disabled`（带用户配置的模式值），不会再出现「什么都没发生」。
  - `cmuxTests/SocketConfigurationLifecycleTests.swift` 新增四个用例：本仓库身份开启启动日志、上游 stable 保持关闭、显式环境开关生效、socket 目录状态识别。

### 工具
- `scripts/check-latency-guardrails.py` 新增一组守卫：检查点导出必须走有界格式化，防止以后同步上游 tag 时被 rebase 掉。
- `scripts/analyze-key-latency.py` 认识新加的三种探针行（`keyEquivalent` / `keyDown.end` / `warmKeyboardLayout`）：分别列成 `routing:` / `handler:` / `warm-up:` 三段、不计入 `keys:` 统计，也不会再被误当成后台 span；`--self-test` 覆盖这三种行的解析。首键慢的时候可以直接看出是「进入 `keyDown` 之前就慢了」还是「上一个键的处理器慢」（后者看该行 `total=`）。

### 文档
- `DEVELOPMENT.md` 第二节补「socket 起不来时怎么查」：先看 `~/Library/Logs/cmux/startup-com.xhqing.cmux.log` 里有没有 `socket.listener.didStart`，再看 `socket.listener.startAttempt`（mode / path / socket 目录状态）与 `socket.listener.failed`（stage / errno / hint）；`PATCHES.md` 新增 P12 一条。
- `LATENCY.md` 新增「Issue #45」一节：实测数据、逐项排除后的定位依据（含为什么是「整场只有两例」这个形状）、用户在本机怎么开探针采集、改后怎么判断尖峰是否消失（指标 + 阈值）、以及三种归因结果各自下一步该做什么。
- `PATCHES.md` 新增 P10 条目。
- `LATENCY.md` 新增「Issue #44：终端获得焦点后的第一个按键」一节：探针口径怎么读、冷启动实测数字与测法、按键路径上谁在用这些 API、改了什么与为什么这样改、用户怎么验证与预期数字、以及这次没有解决的部分（首次 `interpretKeyEvents` 的文本输入上下文 / 输入法激活、启动期主线程忙碌）。

### Changed
- **cmux 与 Ghostty 的配置文件彻底解耦（Issue #70）：cmux 只读自己的配置，不再碰 Ghostty 的**：以前 cmux 直接复用 Ghostty 的配置加载链（`~/.config/ghostty/config`、Ghostty 的 App Support 目录），两个应用读同一份配置——任何一方为满足自己而改配置都会波及另一方（实例：为 cmux 加的 `font-family = PingFang SC` 在 Ghostty 里把 `Bold` 当样式名套用、匹配 0 个 face，中文退化成日文字形）。现在：
  - **加载路径**：cmux 只加载 `~/.config/cmux/config.ghostty`（同目录的旧名 `config` 仍作为兼容兜底）；`GhosttyConfig.resolvedConfigPaths()`、`GhosttyConfigDiscovery.loadedGhosttyConfigScanPaths()`、`liveReloadTopLevelPaths()` 全部收敛到这一处。喂给 ghostty 内核的实际加载也换了：不再调用 `ghostty_config_load_default_files`（它会读 XDG 的 `~/.config/ghostty/*` 和 App Support），改成显式加载 cmux 自己的配置文件——往 `~/.config/ghostty/config` 写东西不再影响 cmux。
  - **配置路径固定为 `~/.config/cmux/config.ghostty`**：不再按 bundle id 分目录（自定义构建与 release 构建共用一份配置，切换构建不再「丢配置」）；release-channel 回退（debug / nightly / rc / staging 读 release 配置）一并删除。**首次启动自动迁移**：旧位置（`~/Library/Application Support/<bundle-id>/config.ghostty`）存在且新路径缺失时复制过去，幂等、只在目标缺失时执行、绝不覆盖已有配置，旧文件保留不动。
  - **主题目录**：只搜 cmux bundle 内置主题库（#71 的挂点，见下）+ `~/.config/cmux/themes`；删掉 `$GHOSTTY_RESOURCES_DIR`、`$XDG_DATA_DIRS/*/ghostty/themes`、`/Applications/Ghostty.app` 内置主题、`~/.config/ghostty/themes`、Ghostty 与 cmux 的 App Support themes 目录。`GhosttyThemeDirectories` 与 `GhosttyConfig.themeSearchPaths` 两套实现同步收敛（之前它们是两份重复逻辑）。
  - **文案与设置界面**：CLI 的 import 帮助、task help、docs settings 里「cmux 会读 Ghostty 配置」的说法全部改掉；`cmux import ghostty` 的报错文案改为「cmux 不再自动读 Ghostty 配置，且尚未支持从 Ghostty 导入」；设置界面的配置编辑器删掉「synced」预览（那是 Ghostty 配置 + cmux 覆盖的合并视图，解耦后没有意义），只保留 cmux 自己的配置文件（显示 `~/.config/cmux/config.ghostty` 路径）。
  - **已知行为变化（预期）**：cmux 不再自动跟随 Ghostty 的主题与侧边栏配色，两边外观各自维护。
  - **给 #71 留的挂点**：bundle 内主题库的搜索路径保留（`GhosttyConfig.themeSearchPaths` 的 `bundleResourceURL/ghostty/themes/<name>` 与 `GhosttyThemeDirectories` 的 `bundledThemeDirectories`）；`cmuxDefaultFallbackConfigContents()` 与 `cmuxDefaultLight/DarkThemeName` 的语义这轮未动。
  - **测试**：`GhosttyConfigTests` / `GhosttyConfigPathResolverTests` / `GhosttyConfigDiscoveryTests` / `GhosttyConfigLiveReloadSnapshotTests` 全部按新语义更新；新增迁移幂等性、旧位置不再被读、Ghostty 配置不再影响 cmux 等覆盖。

- **内置 GitHub Dark Default 默认外观 + 打包完整主题库（Issue #71）**：接住 #70 留下的挂点，cmux 开箱即有一个确定的外观、且自带 463 个主题，不再依赖机器上有没有装 Ghostty：
  - **默认外观写死为 GitHub Dark Default**：`cmuxDefaultLightThemeName` / `cmuxDefaultDarkThemeName` 都改为 `"GitHub Dark Default"`，`cmuxDefaultFallbackConfigContents()` 不再分亮 / 暗，固定返回 GitHub Dark Default 全套配色（与 bundle 内的同名主题文件逐字一致）——「有主题文件」与「无主题文件」两条路径得到同一个结果，全新环境启动、切亮色都保持同一外观。
  - **`terminal.adaptiveDefaultTheme`（"Adapt Default Theme to Appearance"）保留设置项、默认改 `false`**：两种外观同色后该开关已无意义，managed 默认外观的注入不再受它门控（无 theme / 终端颜色时始终应用 GitHub Dark Default），描述文案改为「默认主题不再区分亮 / 暗」。schema 与生成 Swift、设置行副标题（9 种语言）同步更新。
  - **主题库进 bundle**：`cmux.xcodeproj` 加 folder reference（蓝色文件夹）一次性引用 `Resources/ghostty/themes`，Xcode 每次构建自动把 463 个主题拷进 `cmux.app/Contents/Resources/ghostty/themes`；主题文件本身随基线（上游 v0.65.2.2）导入、无需另拉（来源与重新导入策略见 `Resources/ghostty/README.md`，许可证见 `THIRD_PARTY_LICENSES.md`）。`build.yml` 新增校验 step：bundle 主题库与仓库源目录逐文件一致，防止后续同步漂移。
  - **主题搜索顺序**：① `~/.config/cmux/themes/<name>`（用户自定义，可覆盖内置同名主题）② bundle 内主题库 ③ 都没有 → GitHub Dark Default 兜底；`themeSearchPaths` 与 `GhosttyThemeDirectories.urls` 两套实现同步改成这个顺序。**引擎侧同样兑现**：vendored ghostty 引擎只搜 `~/.config/ghostty/themes` 与 bundle 库、不认识 `~/.config/cmux/themes`，因此 cmux 在加载配置时把解析出的主题名（用户目录命中时）以绝对路径注入引擎（`conditionalThemeOverrideConfigContents` 扩展，普通名与 light:/dark: 语法都覆盖；未命中时保持原行为）。
  - **测试**：`GhosttyConfigManagedDefaultAppearanceTests` / `GhosttyConfigAdaptiveAppearanceRegressionTests` 改为「两外观同色、注入不再受开关门控」的新语义（新增 fallback == bundle 主题文件逐字对比、fallback 即 GitHub Dark Default 两个防漂移用例），`GhosttyThemeColorsTests` 顺序断言、`GhosttyConfigDiscoveryThemeOverrideTests`（新增用户目录命中注入绝对路径）、`cmuxTests/GhosttyConfigTests` 的无效候选跳过、用户目录覆盖与 fresh-install 预览断言同步更新。
  - **边界**：CLI diff viewer 的默认外观未动（Issue #71 验收范围是终端配色）；PR 门禁 `checks` 不加打包校验（folder reference 的正确性由 `build-macos` 的新 step 兜底）。

### 工具
- **PR 门禁 `checks` 的包检查适配「本地二进制 target」包（Issue #70 首次改到 CmuxTerminalCore 时暴露）**：`scripts/check-swift-packages.py` 会对改动涉及的 SwiftPM 包跑 `swift build`，而 CmuxTerminalCore 依赖本地 binaryTarget `GhosttyKit.xcframework`——该产物由 `scripts/setup.sh` 拉取，门禁刻意不跑 setup.sh，于是任何改这个包的 PR 都会在 build 步失败（不是代码错）。现在脚本会递归检查包及其同仓库本地依赖里的 `.binaryTarget(path:)`，本地产物缺失（无 `Info.plist`）就**显式跳过**该包的 build / test，打印包名、缺失产物路径与「由 build-macos 兜底」的理由——不静默跳过、不改变门禁 job 名、不让门禁变重（完整编译正确性仍由 `build-macos` 负责）。顺带修了脚本的失败诊断：原来失败时只打印「stdout+stderr 合并后的最后 40 行」，而 `swift test` 的失败断言打在 stdout、编译进度打在 stderr，合并后尾部全是编译输出、看不到失败详情；现在失败时分别打印两个流各自的尾部（各 120 行）。
- **`build.yml` 新增 bundle 主题库完整性校验（Issue #71）**：打包前数 bundle 内 `Contents/Resources/ghostty/themes` 的文件数并与仓库 `Resources/ghostty/themes` 比对、逐文件 diff；不一致直接失败，防止主题库漂移。

### 构建与发布
- **构建产物不再把构建机的 home 烧进 `LSEnvironment`（#46）**：`scripts/reloads.sh` 以前用 `$HOME/Library/Application Support/cmux` 算 socket 路径、再写进产物 `Info.plist` 的 `LSEnvironment`；这个值在构建期就固定下来，CI 上 `$HOME=/Users/runner`，于是每个用户装到的 app 都带着 `/Users/runner/Library/Application Support/cmux/...` 这种本机不可能存在的路径，socket 只能落到 fallback 或直接失败。现在产物只保留身份键（`CMUX_BUNDLE_ID`、`CMUX_ALLOW_SOCKET_OVERRIDE`），socket 位置由 app 启动时按真实账号 home 解析（`~/.local/state/cmux/cmux.sock`，CLI 用的也是这一条）；本地 `reloads.sh` 构建的身份专属路径改由启动环境传入，`--tag` 并行构建照样各用各的。新增 `scripts/check-bundle-home-paths.sh`，在构建末尾与 CI 打包前各断言一次「产物里没有任何 `/Users/` 绝对路径」，谁再把机器相关的值写回产物，构建就直接失败。`scripts/install-release.sh` 装到带这类路径的旧 Release 时会打印警告（不阻断）。
  - 代价：分叉版与官方版从此共用同一个默认 socket 路径，两者并存时只能有一个占住它（本机只装本分叉，日常不受影响；需要并存时用 `CMUX_SOCKET_PATH` 手动换路径）。
  - 文档：`DEVELOPMENT.md` 第一 / 二 / 三节、`README.md` / `README_cn.md`、`PATCHES.md`（新增 P9）同步这条口径。

## [0.65.2.2-r18] - 2026-11-10

### Fixed
- **菜单里的「Check for Updates…」修好了：现在会从 `xhqing/cmux` 的 Release 检测最新版，并在应用内直接更新过去**：之前这个菜单项只会报错——`SUFeedURL` 虽然指向本仓库，但本仓库从来没有发布过 `appcast.xml`（实测 `releases/latest/download/appcast.xml` 返回 404），而且 `SUPublicEDKey` 还是上游的公钥、我们手里没有对应私钥，签不了更新包。现在本仓库有了自己的更新链路：
  - `project.pbxproj` 的两处 `SPARKLE_PUBLIC_KEY` 换成本仓库自己的 EdDSA 公钥；私钥只放在 GitHub Actions secret `SPARKLE_PRIVATE_KEY`（开发机在 macOS 钥匙串备份），不写进仓库任何文件。
  - tag 构建（`.github/workflows/build.yml`）在打包后用 `scripts/sparkle_generate_appcast.sh` 生成并签名 `appcast.xml`，再用 `scripts/ci/set-appcast-version.py` 把显示版本改成 `VERSION` 原值（`0.65.2.2-r18`，否则更新提示只会显示纯数字的 `0.65.2.2`，看不出是哪个修订）。生成前会校验 secret 私钥与 app 公钥确实是同一对、tag 与 `VERSION` 一致。
  - `attach-release-asset` workflow 把 `appcast.xml` 和 zip / sha256 一起挂到 Release；挂之前校验 appcast 的下载地址确实指向本 tag 的 zip，不一致就拒绝发布。
  - 更新弹窗里的「View Release Notes」不再跳到上游：`UpdateState.ReleaseNotes` 优先使用 appcast 自己的 `sparkle:fullReleaseNotesLink`，没有时才回退到原来的显示版本号反推逻辑（新增 `ReleaseNotesTests` 覆盖这两条）。
  - **不会静默安装**（`SUAutomaticallyUpdate=false`）：自动检查沿用上游默认（`UpdateSettings` 注册为开启，可能后台探测并在侧边栏显示更新提示），但所有检查结果都只来自本仓库的签名 appcast，安装必须由用户点「Install and Relaunch」。
  - **一次性迁移**：r17 及更早版本里的公钥是上游的，Sparkle 校验更新包时用的是「当前安装版本」的公钥，ad-hoc 签名的 designated requirement 又是 cdhash，所以旧版无法自动跨到新公钥的版本——需要手动跑一次 `scripts/install-release.sh` 重装，之后的手动更新都能在应用内完成。

### 构建与发布
- **`attach-release-asset` 的通知消息里有个 bash 引用写法错误（`${basename "…"}` → `bad substitution`），r18 构建成功但资产首次挂载中断**：改用命令替换 `$(basename …)`；随后用 `workflow_dispatch` 重跑 r18 那次构建的挂载（run 42824769839），zip / sha256 / `appcast.xml` 已补齐。r18 的安装包内容不受影响。

### 文档
- `DEVELOPMENT.md` 第四节重写：更新链路、密钥位置与轮换方法、一次性迁移、为什么不用上游通道；第三节验证清单第 7 条改为「只问本仓库 + 能检测新版本」；第六节补上 appcast 随 Release 自动挂载的说明；第八节同步 workflow 文件清单。
- `README.md` / `README_cn.md` 同步改写更新说明（双语一致）：更新只来自本仓库签名 appcast、从不静默安装（自动检查沿用上游默认，发现新版本时侧边栏会出现提示，安装需用户确认）。
- `.pi/APPEND_SYSTEM.md`：构建节新增「改公钥必须同步 secret」，发版节补 appcast 自动挂载，验证清单第 7 条更新。
- `PATCHES.md` 新增 P8 条目（问题、根因、改法、为什么生成 appcast 而不是自己写更新器、一次性迁移、验证）。

## [0.65.2.2-r17] - 2026-11-09

### Fixed
- **Markdown 面板不再把本地 SVG 图片显示成破图（README 顶部的项目 LOGO 恢复正常显示）**：问题不在 README 的写法——`Resources/markdown-viewer/shell.html` 的 `rewriteLocalImageSources()` 会把所有相对路径的 `<img>`（HTML `<img>` 与 markdown 图片一视同仁）重写成 `cmux-local-image://image?url=<file URL>`，所以 README 换成哪种写法都一样；真正的拦点是宿主 `Sources/Panels/MarkdownWebRenderer.swift` 的 `localImageMimeType(for:)` 白名单只有 png / jpg / jpeg / gif / webp / avif，`.svg` 被 `localImageFileURL(from:)` 里的 MIME guard 判掉、返回 `nil`，于是回退成空数据 + `image/png`，页面上只剩 alt 文字和问号图标。远程图片走的是另一条链路（`MarkdownRemoteImageLoader` 明确支持 `image/svg+xml`），所以同一页里 shields.io 徽章正常、只有本地 LOGO 破图。现在白名单补上 `svg` → `image/svg+xml`。
  - 安全边界没有放松：SVG 经 `<img>` 加载属于 image 上下文，WebKit 按 secure static mode 渲染——脚本不执行、也不加载外部资源；挡脚本的是 image 上下文本身，MIME 白名单不承担这个职责。`localImageFileURL` 的目录限制（必须在 markdown 文件所在目录内、`standardized` + `resolvingSymlinksInPath` 之后仍要 `hasPrefix(root)`）与 `path == "/"` 拒绝原样保留，绝对路径 / 绝对 `file:` URL 仍然根本进不到本地图片通道。`.svgz`（gzip 内容体）没有加：WebKit 不会在 image 上下文解压，加上去仍然只会是破图。
  - 测试：`cmuxTests/MarkdownPanelTests.swift` 新增 `testMarkdownRenderHandlesLocalSVGImageSources`（真实 WKWebView + `cmux-local-image://` scheme handler），断言本地 `logo.svg` 渲染成功（`complete == true`、`naturalWidth` / `naturalHeight > 0`）、目录外的 SVG 仍被拒（`naturalWidth == 0`）、显式 `file:` URL 仍不进入本地图片通道（`src` 为空）；原有的 PNG 用例（含越界路径被拒、绝对路径被拒两条断言）保持不变、照常覆盖这些保护。

### 文档
- `PATCHES.md` 新增 P7 条目：要解决的问题、根因（读代码确认）、改法、为什么放开 SVG 的 MIME 不引入脚本执行面、保留的保护、已知边界与验证方式。

## [0.65.2.2-r16] - 2026-11-09

### Added
- **新增 `scripts/install-release.sh`：一条命令完成「下载 → 校验 → 安装 → 去隔离 → 启动」，根治 Gatekeeper 拦截**：本仓库的构建是 ad-hoc 签名，既没有 Developer ID 也没有公证；用浏览器从 Release 下载的 zip 会带上 `com.apple.quarantine` 隔离属性，解压出的 `cmux.app` 双击时必然被拦（弹窗「Apple could not verify "cmux" ...」）。脚本改用 `curl` 下载（curl 不写隔离属性），安装后再补一次 `xattr -dr`，从源头上避开这个问题。
  - 支持 `--tag`（默认取最新 Release，优先 `gh release view`、回退 GitHub API）、`--dest`（默认 `/Applications`）、`--yes`、`--no-launch`、`--skip-checksum`、`-h|--help`。
  - 下载 `cmux-<版本>-macos-arm64.zip` 及同名 `.sha256`，用 `shasum -a 256` 比对；zip 缓存在 `~/Library/Caches/cmux/releases/`，校验一致时跳过重复下载。
  - 解压后校验 `CFBundleIdentifier`（`com.xhqing.cmux`）、`CFBundleShortVersionString` 与 tag 的版本段、`codesign --verify --deep --strict`；`spctl` 对 ad-hoc 签名预期为 rejected，只做提示、不当失败条件。
  - 安装前检查目标位置是否已有 cmux 在运行，是则拒绝替换并提示先退出（不提供强制开关）；用 `ditto` 拷到同目录暂存路径后原子替换，失败回滚，成功后不留下备用 app 副本。
  - 已装同版本时直接提示「已是最新」并退出；只有装到 `/Applications` 时才用 `lsregister -f` 注册 LaunchServices，测试目录不注册。

### Fixed
- **Markdown 查看器默认自动加载远程图片在 r15 里失效（P6 补丁没生效）**：r15 的 `MarkdownWebRenderer` 在 shell 文档加载完成前就把 `appliedLoadRemoteImages` 记为已推送，`didFinish` 于是判定「值没变」直接返回，页面永远停在 shell 默认的逐图确认流程，shields.io 徽章全部显示「Remote image blocked」。现在把同步状态抽成 `MarkdownRemoteImageAutoLoadSync` 纯值类型：shell 未就绪时 `pendingPush()` 不记账，`didFinish` 无条件强制推送一次；重载 / 崩溃恢复后同样会重新注入。新增 `CmuxAgentChat` 包单测覆盖该时序（PR 门禁实际执行）。行为没有回退：关掉设置仍是逐图确认，自动加载失败仍回退三个按钮，HTTP / 内网 URL 仍被拦。

### 文档
- `README.md` / `README_cn.md` 的「安装」节：把安装脚本放在最前面作为推荐路径（含免 clone 的一行用法），手工 `unzip` + `xattr -dr` 步骤保留作兜底，并说明 Gatekeeper 弹窗的根因是 ad-hoc 签名 + 浏览器下载附带的 `com.apple.quarantine`（curl 下载不带该属性）。
- `DEVELOPMENT.md` 第二节：改为先讲安装脚本（含 `--tag` / `--dest` 用法），再讲手工步骤，并补充「浏览器下载的 zip 及其解压副本会带 `com.apple.quarantine`，必须 `xattr -dr`；curl 下载不会」。
- `.pi/APPEND_SYSTEM.md`：保留手工安装必须去隔离的硬约束，补一句指向新脚本。
- `DEVELOPMENT.md` 第六节与 `.pi/APPEND_SYSTEM.md` 的「版本与发版」：去掉写死的旧版本号 `0.65.2.2-r13`——「当前版本」改为指向仓库根 `VERSION` 文件本身，tag 示例由具体版本号改成通用形式「把 `VERSION` 的值前面加个 `v`」（形如 `v<上游基线>-r<N>`），以后发版不必再回来改这两处文档。

## [0.65.2.2-r15] - 2026-11-08

### Added
- **Markdown 预览默认加载远程图片（新设置 `markdown.loadRemoteImages`，默认开启）**：用 cmux 内置 markdown 查看器打开 README 这类文档时，shields.io 徽章等远程图片原来全部显示成「Remote image blocked」占位块，必须一张张点「Load this image」才显示，跟 GitHub / VS Code 的预览体验差得远。现在预览会直接加载**通过安全校验**的远程图片；安全校验本身一点没放松——仍然只允许 HTTPS、不带用户名密码、端口只能是 443、拒绝 localhost / `.local` / 内网 IP，而且每一张图仍然要经过宿主侧的同 URL 批准记录，宿主只 fetch 它批准过的 URL。加载过程中不闪占位块；只有加载失败才把占位块显示回来，并保留「Load this image」「Copy image URL」「Open image URL」三个按钮。
  - 设置页 App 区新增「Load Remote Images in Markdown Viewer」开关（命令面板与设置搜索同样收录）；关掉它就完全恢复上游的逐图确认流程。`cmux.json` 的 `markdown.loadRemoteImages`、配置 schema、配置模板、设置搜索与命令面板一并接上。新增文案目前只有英文默认值（与 P1 的 `app.confirmCloseRunningProcess` 一样没进 `Localizable.xcstrings`，中文回退到英文默认值）。
  - 打开着的 viewer 在设置变化或 `cmux.json` 重新加载时会立即跟着变（不用重开面板）；shell 重载（含崩溃恢复）后会自动重新应用该设置。
  - 新增单元测试 `testMarkdownRenderAutoLoadsRemoteImagesWhenEnabled` 覆盖：设置先开再渲染（自动批准、占位块不闪现、失败回退三个按钮）、渲染后再开设置（补齐已渲染的图片）、以及 HTTP 图片仍然被拦。上游原有的「默认手动确认」测试照旧通过（shell 的默认仍是手动，只有宿主把设置推进去才自动）。
  - 顺带修掉 `CmuxSettingsUI` 测试包一直红的一个旧漏项：`SettingsRowAnchorResolutionTests` 的行锚点契约清单里一直没登记 P1 的 `app.confirmCloseRunningProcess`，该包一跑 `swift test` 就会报「这个搜索项没有可滚动的行」；本次把 P1 的键和新键 `markdown.loadRemoteImages` 一并补进清单。

## [0.65.2.2-r14] - 2026-11-08

### Fixed
- **空窗口的标题栏不再残留已关闭工作区的目录路径（Issue #55）**：关掉窗口里最后一个工作区后，窗口按 Issue #2 的语义保留为空状态（侧边栏与内容区都空），但顶部的自定义标题栏仍显示刚关掉那个工作区的路径（形如 `~/Developer/<项目名>`），一直不消失。原因是 `Sources/ContentView.swift` 里 `.onChange(of: tabManager.selectedTabId)` 的处理器在 `guard let authoritativeSelection else { return }` 处提前返回，跳过了末尾的 `updateTitlebarText()`；标题栏文字是 `@State` 缓存，只在这个方法里更新（它本身能处理「无选中工作区」，会清空为空字符串），nil 分支不调用就一直留着旧值。现在 nil 分支也调用 `updateTitlebarText()`，标题栏随最后一个工作区关闭一起清空。

## [0.65.2.2-r13] - 2026-11-07

### 变更
- **版本号记法去掉个人 handle：`-xhqing.N` → `-r<N>`**。旧写法把 GitHub handle 塞进版本号，作为面向使用者的发布版本号不够规范；新格式统一为 `<上游基线纯数字版本>-r<修订号>`（例如 `0.65.2.2-r13`），语义与旧记法完全等价，`-r<N>` 只表示「在上游 `0.65.2.2` 基线之上的第 N 号修订」。
  - 本版就是「同一修订换记法」的发布：修订号仍是 13，与 `0.65.2.2-xhqing.13` 属于同一修订；两者之间只有文档、CI 配置与代码注释类提交，app 行为无变化，唯一可见差异是 About 面板的 Version 显示为 `0.65.2.2-r13`。历史 tag 与历史 CHANGELOG 条目一律不动。
  - CI 同步：`build.yml` 的 tag 触发 glob 改为 `v*-r[0-9]*`，并在解析构建参数时新增一道修订后缀格式校验（后缀必须是 `r` + 纯数字，否则构建直接失败）；`attach-release-asset.yml` 的两处 tag 正则同步改为 `^v.*-r[0-9]+$`。
  - 文档同步：`DEVELOPMENT.md`、`SYNC.md`、`.pi/APPEND_SYSTEM.md`、`README.md` / `README_cn.md`（双语）、`PATCHES.md`，以及 `build.yml` / `build-app-bundled-resources.sh` / `AboutPanelView.swift` 里的注释示例。
  - 上游基线换 tag 后修订号从 1 重新开始；下一次发版 tag 形如 `v0.65.2.2-r14`。

### 文档
- `README_cn.md`：删掉 PR #50（main 改动自动搬运流程测试）留在文末的 `test` 占位行。

## [0.65.2.2-xhqing.13] - 2026-11-07

### Fixed
- **About 面板显示我们自己的发布版本号**：原来「Version」一行读的是 `CFBundleShortVersionString`，而它为了满足 Apple 的纯数字要求只能写 `0.65.2.2`，跟 GitHub Release / tag 的 `0.65.2.2-xhqing.12` 对不上。现在构建阶段把仓库根 `VERSION` 原值写进 Info.plist 的 `CMUXVersion` 键，About 优先读它（缺失时回退到旧的纯数字值）；「Commit」链接也改成指向本仓库的提交（原指向上游 `manaflow-ai/cmux`，而显示的是我们自己的 hash，点开是 404）、「GitHub」按钮改指向本仓库。CI 校验 step 新增 `CMUXVersion` 与 `VERSION` 的一致性比对。

### 文档
- 按键延迟实测数据落档：`KeyLatencyProbe` 采到 584 键 / 235.8 秒，p50 9.15 ms、p90 17.19 ms、p99 35.48 ms，稳定期 6~8 ms；尖峰集中在开头两个键（66.30 / 115.71 ms，冷启动）与后台忙碌时的偶发 53.70 / 101.41 ms。
- 按实测结果把后续工作拆成 GitHub Issue：#44（首次按键冷启动）、#45（后台忙碌尖峰）；另两个新发现单独建条：#43（`com.xhqing.cmux` 身份下控制 socket 不监听）、#46（构建产物 `LSEnvironment` 写死 CI runner 的 home）。`TODO.md` 的 T12 按「已转移」归档进 `TODO-archive.md`。

## [0.65.2.2-xhqing.12] - 2026-11-07

### Fixed
- **修掉探针在错误作用域引用 `event` 导致的编译失败（PR #41）**：`ghosttySent` 那处调用所在的函数只有 `ghostty_input_key_s`、没有 `NSEvent`，Release 构建报 `error: cannot find 'event' in scope`。删掉该调用，保留 `keyDown` 入口处（有 `event: NSEvent`）的探针——它记录的「系统排队按键 → 终端处理」延迟正是需要的那一段。

## [0.65.2.2-xhqing.11] - 2026-11-07

### Fixed
- **修掉 socket 监听被 Keychain 读取卡住的问题（PR #39）**：`makeSocketClientCapabilityAuthority` 原来只给 debug / staging 身份用临时 secret，其它 bundle id 都去读 Keychain；自建版是 ad-hoc 签名，系统会拦住这次 Keychain 读取，监听永远起不来（无 socket 文件、无崩溃、前台后台启动都一样）。现在凡是不属于上游 `com.cmuxterm.app` 家族的身份都用临时 secret。

### Added
- **按键延迟探针回归（放在 `GhosttyTitleUpdateIngress.swift` 这个小文件里）**：记录 `NSEvent.timestamp` 到 `keyDown`、以及交给 Ghostty 的延迟，写 `~/.local/state/cmux/key-latency.log`。默认关闭：`CMUX_KEY_LATENCY_PROBE=1` 或 `defaults write <bundle-id> cmuxKeyLatencyProbe -bool true`。放在小文件里而不是 1.3 万行的 `GhosttyTerminalView.swift` 顶部，避免再次触发编译期问题。

### Changed
- **构建产物自动挂到 Release（2026-11-06）**：新增 `.github/workflows/attach-release-asset.yml`——`build-macos` 成功结束且是 tag 构建时，用 `workflow_run` 自动把 `cmux-<版本>-macos-<架构>.zip` 与 `.sha256` 挂到对应 Release（Release 已存在就 `--clobber` 补资产，不存在就顺手建一条）。此前 `build.yml` 只做 `actions/upload-artifact`，从来没有把包挂到 Release，所以 `.4` 之后每个版本的 Release 页面都是空的、按 README 装不了；这条补上了最后一步。单独一条 workflow 而不是塞进构建作业，是为了让构建保持 `contents: read`（挂资产需要 `contents: write`），并且挂资产可以单独重跑、给历史构建补挂（手动 dispatch 填 `run_id`）。

## [0.65.2.2-xhqing.10] - 2026-11-06

### Added
- **Markdown 面板新增「就地编辑」模式（预览态直接编辑，2026-11-06）**：预览面板头部加一个铅笔按钮进入该模式；面板右上角是 VS Code Markdown Editor 同款的「锁 / 笔」滑动开关，锁定时点击内容只会让开关闪一道镜面光泽提醒当前只读，解锁后点任意块即把**这一块的 Markdown 原文**展开在原地编辑。设计要点是**永远不把渲染后的 HTML 反序列化成 Markdown**：每个块在渲染时就记录了它在源文件里的 `[start, end)` 区间，提交时只替换这一段字节，所以没动过的块（表格、代码块、frontmatter、手工换行）一个字节都不会变。这是本机验证过的取舍：上游那份「整篇 contenteditable + DOM→Markdown 序列化」的 PR（manaflow-ai/cmux#12479）自己承认保存会归一化整个文档；而 VS Code 真正在用的 `@vscode/markdown-editor` 依赖 Chromium 专有的 `EditContext`，在 WKWebView 里直接 `ReferenceError: Can't find variable: EditContext`（已实测），搬不进来。Cmd+S 会先提交正在编辑的块再落盘；切到其它模式前也会先提交。取舍与边界见 `PATCHES.md` P4。

### Fixed
- **修掉身份改写时的自我删除（PR #36）**：`reloads.sh` 在 `APP_NAME` 与构建产物同名（`cmux`）时，`rm -rf "$IDENTITY_APP_PATH"` 先把随后 `cp` 的源目录删掉，导致 `** BUILD SUCCEEDED **` 之后立即报 `cp: ... No such file or directory`。`.5`~`.9` 全部栽在这里，而 GitHub 截断的实时日志只显示到最后一行编译动作，看起来像被莫名杀掉。现在同名时跳过复制、原地改写 Info.plist 并重签。

## [0.65.2.2-xhqing.9] - 2026-11-06

### Fixed
- **失败时上传完整构建日志（PR #34）**：`.5`~`.8` 四次 Release 构建的 step 日志都停在完全相同的一行（`SwiftExplicitDependencyGeneratePcm ... CmuxControlSocketAtomicsC.pcm`），且没有 `error:` / `BUILD FAILED` / `Killed`——这是 GitHub 实时日志截断，真实错误不在日志里。现在构建输出用 `tee` 落盘，失败时上传 `build-log-<run>` artifact，下一次失败可以直接分析。

## [0.65.2.2-xhqing.8] - 2026-11-06

### Fixed
- **限制 xcodebuild 并行 job 数，避免 runner OOM（PR #32）**：`.5` / `.6` / `.7` 三次 Release 构建都在没有 `error:` / `BUILD FAILED` 的情况下中断（20 / 20 / 78 分钟），而 `.4` 的 tag 复跑成功（76 分钟）——说明是 7 GB macos-26 runner 在满并行度下的内存压力把构建杀掉，不是代码错误。现在固定 `-jobs 2`（可用 `CMUX_BUILD_JOBS` 覆盖），构建更慢但可预期。

## [0.65.2.2-xhqing.7] - 2026-11-06

### Fixed
- **撤掉按键延迟探针以隔离构建失败（PR #30）**：`.4` 复跑成功（76 分钟）说明 CI 环境正常，而 `.5` / `.6` 都在 20 分钟处无编译错误地中断；`.5` 相对 `.4` 只多了身份改动与这个探针，先撤探针做二分。若构建恢复，探针会以独立小文件的形式重新提交（不再塞进 1.3 万行的 `GhosttyTerminalView.swift`）。

## [0.65.2.2-xhqing.6] - 2026-11-06

### Fixed
- **修掉 Release 构建的身份覆盖（PR #28）**：`reloads.sh` 在不带 `--tag` 时把 `PRODUCT_BUNDLE_IDENTIFIER` 传给 xcodebuild，导致主 app、extension 和 `CmuxDockTilePlugin` 全部使用同一个 bundle id；`build-macos` 在构建 20-27 分钟时无编译错误地中断（两次重现）。现在只走「构建后复制产物 + 改写 Info.plist + 重签」，不再全局传 bundle id。

### Added
- **Release 按键延迟探针（PR #25）**：`KeyLatencyProbe` 记录系统排队按键（`NSEvent.timestamp`）到 `keyDown` 处理、以及交给 Ghostty 的延迟，写入 `~/.local/state/cmux/key-latency.log`。默认关闭，用 `CMUX_KEY_LATENCY_PROBE=1` 或 `defaults write <bundle-id> cmuxKeyLatencyProbe -bool true` 开启。

## [0.65.2.2-xhqing.5] - 2026-11-06

### Added
- **app 身份改为本项目自己的正式身份（2026-11-06）**：`scripts/reloads.sh` 的默认产物从 `cmux STAGING` / `com.cmuxterm.app.staging` 改为 `cmux` / `com.xhqing.cmux`；socket 从 `/tmp/cmux-staging-*.sock` 改为 `~/Library/Application Support/cmux/cmux-xhqing.sock`，并通过 `LSEnvironment` 注入 `CMUX_ALLOW_SOCKET_OVERRIDE=1`（非 staging 的 bundle id 也能用自定义 socket）。`build.yml` 不再传 `--tag`，产物路径改为 `/tmp/cmux-build/Build/Products/Release/cmux.app`，Sparkle 校验步骤额外断言 bundle id 为 `com.xhqing.cmux`。`--tag` 仍保留给并行测试构建（`cmux <tag>` / `com.xhqing.cmux.<tag>`）。README 双语与 `DEVELOPMENT.md` 的安装说明同步。
- **Release 按键延迟探针（PR #25）**：`KeyLatencyProbe` 记录系统排队按键（`NSEvent.timestamp`）到 `keyDown` 处理、以及交给 Ghostty 的延迟，写入 `~/.local/state/cmux/key-latency.log`。默认关闭，用 `CMUX_KEY_LATENCY_PROBE=1` 或 `defaults write <bundle-id> cmuxKeyLatencyProbe -bool true` 开启；关闭时每键只多一次静态检查。它补的是 CLI 端到端探针测不到的「键盘 / 输入法 → app」这一段。

## [0.65.2.2-xhqing.4] - 2026-11-06

### Added
- **本地输入延迟第一刀（PR #22）**：侧栏常规 Git 探测改走 cheap 读取，只读分支 / HEAD、跳过 `.git/index` 解析与逐文件 `lstat`；文件系统事件、分支变化、目录变化仍走精确读取，保留 dirty 状态。细节与取舍见 `PATCHES.md` P3。
- **包级类型检查与单测进 PR 门禁**：`scripts/check-swift-packages.py` 对改动涉及的 SwiftPM 包跑 `swift build` / `swift test`，补上此前只有 `swiftc -parse` 的类型检查缺口；本机 CommandLineTools 无 `Testing` 模块时用 `--build-only`。
- **端到端延迟探针**：`scripts/measure-input-latency.py` 用 `cmux send` + `cmux read-screen` 测「发键 → 字符可见」的 p50 / p99，扣除读屏基线；属相对 A/B 工具，数字含 CLI / socket / PTY 回显 / 读屏开销。

### 文档
- `LATENCY.md` 改为修复工作台，撤回「9 条 Issue 已收口」的结论；用户只用本地 cmux，#14 / #15 / #17 移出主线；`TODO.md` 把 T11 归档为已放弃、新增 T12（按实测数字改本地每键路径）。
- 说明：上一版 `0.65.2.2-xhqing.3` 的 CHANGELOG 条目因并行 bump 提前收录了 PR #22 的改动描述，但对应代码是在本版才合并进 main 的；已发布条目保持原样不动，实际发布内容以本条为准。

## [0.65.2.2-xhqing.3] - 2026-11-06

### Fixed
- **修复 `cmux diff` 的 Dock 路由冲突**：`CLI/cmux_open.swift` 的 `runDiffCommand` 原来把 `CMUX_WORKSPACE_ID` / `CMUX_SURFACE_ID` 解析出的 handle 无条件塞进 `browser.open_split` 的 `workspace_id` / `surface_id`；当终端在 Dock 里、或这两个值与当前窗口对不上时，服务端 `v2DockBrowserSelectorsConflict` 判定两个选择器互相矛盾，直接回 `invalid_params: Conflicting Dock routing selectors`，diff 面板一个也开不出来（`--last-turn` 尤其容易踩到）。现在只把用户显式指定的 `--window` / `--workspace` / `--surface` 当作面板路由，环境变量注入的 caller context 只用于定位 diff 内容来源（last-turn 的基线本来就按这两个值记录），默认不传任何路由选择器，由 cmux 按调用者所在窗口解析目标。`swiftc -parse CLI/cmux_open.swift` 语法检查通过；完整编译与运行时行为交由 CI 和构建后的 app 验证（本机与 macmini 都只有 CommandLineTools，没有完整 Xcode）。

### Added
- **本地后台 Git 探测改走 cheap 读取（P3，对应上游 #4705 / PR #5665）**：新增 `GitMetadataReadOptions`，侧栏常规探测只读分支 / HEAD、跳过 `.git/index` 解析与逐文件 `lstat`；文件系统事件 / 分支变化 / 目录变化仍走精确读取，保留 dirty 状态。改动落在 `CmuxGit` / `CmuxSidebarGit` 两个 SwiftPM 包，新增包级单测证明 cheap 读取不碰 `fileStatusReader`。取舍与文件清单见 `PATCHES.md` P3。
- **包级类型检查与单测进 PR 门禁**：新增 `scripts/check-swift-packages.py`，`pr-checks.yml` 对改动涉及的 SwiftPM 包跑 `swift build` + `swift test`（本机 CommandLineTools 无 `Testing` 模块，本地用 `--build-only`）。此前门禁只做 `swiftc -parse`，包里的类型错误能一路绿到 Release 构建才暴露。
- **端到端延迟探针**：新增 `scripts/measure-input-latency.py`，用 `cmux send` + `cmux read-screen` 测「发键 → 字符可见」的 p50 / p99 并扣除读屏基线。它是相对 A/B 工具，数字含 CLI / socket / PTY 回显 / 读屏开销，不与物理按键录屏的绝对数字比较。
- **输入延迟防护的回归守卫**：新增 `scripts/check-latency-guardrails.py`，并在 PR 门禁 `checks` 里加一步 `Input latency guardrails`。基线 `v0.65.2.2` 已经包含上游多条仍 OPEN 的输入延迟问题的等价修复（打字静默期推迟 Git 探测、进程级探测限流、无分配索引十六进制编码、标题变更合并、预测性本地回显的 alternate screen 排除、TextBox 设置、shell 集成双开守卫、输入时间戳）；以后按 `SYNC.md` 同步新上游 tag 时若被静默覆盖，PR 会直接变红。脚本只做静态存在性检查，不测毫秒数；已自测「删掉守卫只剩注释」会精确报红。

### 文档
- `LATENCY.md` 改为修复工作台：撤回「9 条 Issue 已收口」的结论，明确基线里的缓解机制不等于延迟已解决；用户只用本地 cmux，#14 / #15 / #17 从主线移除；新增「本地延迟修复进展」一节记录已落地改动、测量口径与下一步。`PATCHES.md` 新增 P3 节。
- `TODO.md`：T11（Cloud TextBox 精确版）因场景不存在归档为「已放弃」，新增 T12（按实测数字改本地每键路径），T10 背景同步包级类型检查已接入的现状。
- 新增 `LATENCY.md`：把本仓库 Issue #10 ~ #18（上游输入延迟问题的调研记录）逐条核实并给出处置——上游状态与基线源码证据分开列，明确「上游 Issue 开着 ≠ 本仓库缺修复」，写清已解决 / 不适用 / 剩余缺口三类结论、立即可用的远程打字配置、实机复测方法，以及为什么不在当前构建验证条件下新增 Swift 逻辑。
- `PATCHES.md` 的「与上游 PR / issue 的对应关系」表补上这批输入延迟条目并指向 `LATENCY.md`；`README.md` / `README_cn.md` 的文档表各加一行指向 `LATENCY.md`（中英双版同步）。
- `TODO.md` 新增 T11（实现「agent 空闲时自动显示 TextBox」的精确版，上游 #25089 方案 2）。
- `TODO.md`：T2（P1 并行安装后的真机验收）归档进 `TODO-archive.md`——用户已确认第 1 条通过，其余两条明确不需要验收（记录：2026-11-04 14:45）。

## [0.65.2.2-xhqing.2] - 2026-11-04

### Added
- **Markdown 阅读器支持数学公式渲染（KaTeX）**：` ```math ` 围栏、独占一行的 `$$...$$`、行内 `$...$` 三种写法都会渲染成公式。KaTeX 按需懒加载（文档里没有数学时不请求、纯文本阅读零开销），KaTeX 的样式表连同 woff2 字体以 data URI 内联后随库一起注入（`loadHTMLString` 的 baseURL 是用户文档所在目录，相对字体路径根本取不到 app bundle，见 `scripts/embed-katex-fonts.py`）。实现取自上游 issue manaflow-ai/cmux#6749 的未合并 PR manaflow-ai/cmux#6844，按本仓库当前代码结构（allowlist sanitizer、`cmuxLib` 懒加载桥）重写适配：sanitizer 的 class 白名单放行 `cmux-math*`，渲染走 `output: 'html'`（不产出被拦的 MathML）+ `trust: false` + `maxSize`/`maxExpand` 限制，畸形公式降级成一条本地化提示、不波及正文。在原始实现上额外加固了两处误判：闭合 `$` 后面不跟数字（Pandoc 规则，`$10~$20` 这类价格区间保持原文）、两侧带空格的纯单词 `$$`（shell 的 `echo $$ and $$`）不当公式。新增 `cmuxTests/MarkdownKaTeXTests.swift`（已 wire 进 `project.pbxproj`），资产的构建期压缩脚本改为同时压 `.css`。

### Changed
- **关闭最后一个标签页 / 工作区后保留空窗口（Issue #2，P2）**：以前窗口只剩一个 workspace、其中只有一个标签页时，点标签页 X 会弹确认、确认后整个 cmux 窗口关闭并退出应用。现在关闭最后一个标签页（X / Cmd+W / 中键）只关闭标签页，workspace 随之一并移除，窗口保留并进入空状态（没有任何 workspace、没有任何标签页），侧栏 + 号 / Cmd+T / 命令面板可新建；启动时若会话快照为空也恢复成空窗口，不再自动补一个 `Terminal 1`；**不带会话快照的普通启动与新建窗口（Cmd+N）同样默认是空窗口**，只有显式带了工作目录 / 终端输入 / 标题的调用才创建初始 workspace（`cmux <目录>` 这类用法不受影响）。保留项：侧栏 workspace 关闭确认、pinned / agent mid-turn / 未保存内容确认、窗口 Dock 进程确认、「Keep Workspace Open」开启时保留 workspace 的现有行为；窗口级关闭（红点 / Close Window / Cmd+Q）仍退出应用。
- **切换完成（2026-11-03）**：新仓库以 `xhqing/cmux` 名义接管（`isFork=false`，GitHub 侧算下来 36.5 MiB），旧 fork 让位改名为 `xhqing/cmux-upstream-fork-archive` 待删（本机 gh token 无 `delete_repo` 权限，见 `TODO.md` T9）。`main` 保护按旧仓库存档重设：禁直推、禁 force push、禁删除、线性历史、squash-only、enforce admins，并加上 required status check `checks`（strict）；PR 门禁与 `build-macos` 在新仓库均已实跑通过（后者 run 41469693363 全绿，产物 107MB）。
- **修掉构建设置转发缺失（同时解决 T6）**：`build.yml` 把 `ARCHS` / `ONLY_ACTIVE_ARCH` / `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` 写进环境变量，但 `scripts/reloads.sh` 从未把它们转成 `xcodebuild` 的构建设置——xcodebuild 不读环境变量，于是「只编 arm64」静默失效（实测 arm64 构建里仍有 4662 次 x86_64 编译调用，等于每次都编通用二进制、耗时数小时），`MARKETING_VERSION` 注入也一直不生效（Info.plist 里始终是工程硬编码的 `0.65.2`，即 T6）。现在 `reloads.sh` 统一把这几项转发为构建设置；本地不设这些环境变量时行为不变。
- **仓库脱离 fork network，重建为独立仓库（2026-11-02）**：原 fork 带着上游 20,328 个提交，仓库体积 1.11 GiB，超过 GitHub「Leave fork network」要求的 1 GiB 上限，按钮走不通。做法是把上游 `v0.65.2.2` 的树**剥掉非 macOS 构建内容**后压平成一条基线提交，再把我们自己的 14 个补丁提交逐个重放到上面，得到 15 个提交、约 137 MiB 的新历史；随后删除旧 fork、以同名新建独立仓库并推上去。上游历史需要时按 `SYNC.md` 浅拉 tag，同步流程本身不变（`rebase --onto` 的「旧基线」改为压平后的基线提交）。
- **剥离非 macOS 内容**：删除 `web/`（官网，含 62 MB 博客视频与字体）、`docs/`、`ios/`（iOS app：只保留 Xcode 工程真正依赖的 6 个 `Packages/iOS/CmuxMobile*` 包）、`cmux-tui/`、`webviews/`、`daemon/`、`coderouter/`、`agent-chat/`、`services/`、`tests/`、`tests_v2/`、`vault/`、`plans/`、`design/`、`dogfood/`、`examples/`、`experiments/`、`Prototypes/`、`KeyboardPinningLab/`、`artifacts/`、上游 24 个语种的翻译 README，以及上游的 `CLA / CODE_OF_CONDUCT / CONTRIBUTING / SECURITY / STYLE / CODEOWNERS` 等社区文件。`workers/` 只留 `cmux-paste-text`（Xcode 构建阶段要用）。剩下的部分全部落在 GPL-3.0-or-later（采用 BUSL 的服务端目录已随 `web/` 等一起删除）。
- **移除 `homebrew-cmux` 子模块**：那是上游自己的 Homebrew tap，与本 app 构建无关；子模块只剩 `ghostty`（终端内核）与 `vendor/bonsplit`。
- **删除上游继承来的 145 个 workflow**：`.github/workflows/` 现在只有 `build.yml`（构建）与 `pr-checks.yml`（PR 门禁），不再需要「批量 disable + 清队列」的 housekeeping。
- `pr-checks.yml` 的配置 schema 检查去掉 `web/data/*.schema.json` 的 JSON 校验（`web/` 已删），只保留「生成的 Swift 与源码同步」这一项。
- **仓库分支布局改回标准形态**：`main` = 分叉线，同时是默认分支并开启分支保护（禁止直推、禁止 force push、线性历史、只允许 squash 合并；required check `checks` 待仓库 Actions 恢复后补上，见 `TODO.md` T7）；上游 `main` 改为一个只读快照 ref `upstream-main`。原来是「`main` = 上游镜像、`xhqing` = 分叉线、默认分支 `xhqing`」，`xhqing` 与 `atlas-fork-base` 两条分支已删除。
- **新增 PR 门禁 `checks`**（`.github/workflows/pr-checks.yml`）：Swift 语法解析（`swiftc -parse`）、配置 schema 合法性与生成物同步、测试文件是否已 wire 进 `project.pbxproj`、改动文件的密钥扫描（gitleaks）。门禁只做几分钟内能跑完的检查；完整编译仍由 `build-macos` 兜底（理由见 `DEVELOPMENT.md` 第九节）。
- **仓库开启 Issues**（dev-workflow 要求 Issue 作需求端），并关掉 merge commit / rebase merge，只留 squash。
- 上游同步流程改为经 PR + squash 合并（`main` 受保护后不能再直推）。

### Tests
- 新增 `cmuxTests/EmptyWindowStateTests.swift`（五条新契约 + 四类回归），并更新锁定旧行为的存量用例（`AppDelegateShortcutRoutingTests` / `TabManagerUnitTests` / `TabManagerSessionSnapshotTests`）。⚠️ 本机与 macmini 均未装 Xcode，`cmuxTests` 尚未接入 CI，本批测试只做了 `swiftc -parse` 与 `lint-pbxproj-test-wiring.sh` 静态检查，尚未实际跑红 / 绿。`TODO.md` 新增 T10（把测试接入 CI）。

### 文档
- `README.md` 重写为自有的中英双版（`README.md` / `README_cn.md`）：只描述本仓库是什么、和官方版的差别、仓库结构、安装与构建，并保留上游（Manaflow / Ghostty）的版权与许可声明。
- `DEVELOPMENT.md` 新增「零、本仓库的形态」一节（fork 关系 / 历史 / 内容 / 子模块 / workflow / 许可的现状与理由，附「想恢复某个被删目录」的做法）；第八节改写为「上游继承来的 workflow」的历史遗留说明；第九节第 6 小节改写为新仓库下 `required_status_checks` 的补齐顺序。
- `SYNC.md` 按压平历史更新：原则新增第 4 条，分支布局只剩 `main`（并说明已无 fork / Sync fork 按钮），跟新 tag 升级时 `rebase --onto` 的旧基线改用 `git rev-list --max-parents=0 main`。
- `PATCHES.md` 记录压平后的本地基线提交 SHA 与剥离范围。
- `TODO.md` 更新 T7（新仓库下的 Actions / required check 验证顺序），新增 T8（剥离后首次 CI 构建复验）。
- `DEVELOPMENT.md` 新增第九节「代码改动流程（dev-workflow）与 PR 门禁 `checks`」：门禁内容、为什么是轻量门禁、以后怎么把测试套件接进门禁、门禁自身坏了的逃生办法。
- `SYNC.md` 分支布局一节重写（`main` / `upstream-main`），上游同步末尾的合并步骤改为 PR 流程。
- `DEVELOPMENT.md` 第 9.5 节改正：分支保护的 `PUT` 是整体替换语义，只传单个字段会被 422 拒绝（实测），改成写全字段的写法；补充「Actions 被平台禁用时」的排查与恢复说明。
- `TODO.md` 记 T7：仓库 Actions 目前被平台禁用，恢复后要补上 main 保护的 required check `checks` 并复验 PR 门禁链路。
- `DEVELOPMENT.md` 第九节补第 6 小节「当前状态：required check 为什么是空的」——记清 Actions 被平台禁用导致 `checks` 刻意留白，以及恢复必须走的四步顺序（网页启用 → 真实 PR 验 checks → 才加 required check → 复验整条链路）。

## [0.65.2.2-xhqing.1] - 2026-10-31

自建分叉（xhqing）第一个版本。基线上游 `v0.65.2.2`。补丁细节见 [PATCHES.md](PATCHES.md)。

### Added
- 新增设置项 `app.confirmCloseRunningProcess`（默认关闭），位于设置 → App、以及命令面板搜索：控制「有进程在运行时，关闭标签页 / 工作区 / 窗口是否先弹确认」。

### Changed
- 关闭工作区 / 标签页 / 窗口时，**不再因为里面还跑着进程就弹确认**（shell、空闲的 agent 都不再触发）。未保存内容、pinned 工作区、进行中的 agent 会话、X 按钮警告等保护保持不变。
- 关闭对话框里的 "Don't ask again" 现在**真的生效**：勾选后连同「进程保护」一起关掉，不会再出现「勾了还是弹」的情况。
- 关掉 Sparkle 自动更新（`SUEnableAutomaticChecks` → `false`，`SUFeedURL` 指向本分叉），避免自建版被官方版本更新覆盖。

### 文档
- 新增 `DEVELOPMENT.md`（构建 / 安装 / 发版）、`PATCHES.md`（补丁清单与根因）、`SYNC.md`（上游同步方法）、`TODO.md`、`VERSION`。
- 上游的 `AGENTS.md` / `CLAUDE.md`（给上游 agent 的工作守则）迁到 `docs/upstream-agent-notes.md` 保存。

## [0.65.2.2] - 2026-10-27

### Fixed
- cmux no longer trusts four leaked emSign (eMudhra) root certificates for its own network connections; it checks certificates against the macOS trust store ([#25452](https://github.com/manaflow-ai/cmux/issues/25452))

## [0.65.2] - 2026-10-14

### Changed
- The one-time Cloud welcome also shows on 0.65.2 for anyone who has not seen it yet, and only once ([#20057](https://github.com/manaflow-ai/cmux/pull/20057), [#20243](https://github.com/manaflow-ai/cmux/pull/20243))
- Cloud upgrade offers the next plan tier and no longer asks Max subscribers to buy Pro ([#20603](https://github.com/manaflow-ai/cmux/pull/20603))

### Fixed
- A new Cloud split shows its terminal sooner ([#20016](https://github.com/manaflow-ai/cmux/pull/20016))
- Cloud machine actions answer within the app's request budget and keep running in the background ([#19982](https://github.com/manaflow-ai/cmux/pull/19982))
- Fixes a Cloud workspace layout that kept rebuilding the pane it had just reused ([#20198](https://github.com/manaflow-ai/cmux/pull/20198))
- Fn-Left and Fn-Right send Home and End in the terminal ([#18671](https://github.com/manaflow-ai/cmux/pull/18671)) -- thanks @theoklitosBam7 for the report!
- The terminal reports its real color scheme to CSI 996 queries ([#20024](https://github.com/manaflow-ai/cmux/pull/20024)) -- thanks @teamleaderleo, and thanks @sebushi113 for the report!
- Fixes invisible terminal text on light themes when `minimum-contrast` is set ([#19921](https://github.com/manaflow-ai/cmux/pull/19921)) -- thanks @teamleaderleo, and thanks @travisp for the report!
- Canvas mode shows the translucent window backdrop when `background-opacity` is below 1 ([#17548](https://github.com/manaflow-ai/cmux/pull/17548)) -- thanks @csyio, and thanks @CinnamonRolls1 for the report!
- The Cloud CLI bridge keeps its owner across remote reconnects ([#16213](https://github.com/manaflow-ai/cmux/pull/16213)) -- thanks @teamleaderleo!
- `cmux browser` rejects invalid automation arguments instead of running them ([#18838](https://github.com/manaflow-ai/cmux/pull/18838)) -- thanks @soyeladice-svg, and thanks @teamleaderleo for the report!
- Sign-in refreshes its token only when it is close to expiring, retries when the sign-in service is busy instead of failing, and shows the error details when sign-in fails ([#20237](https://github.com/manaflow-ai/cmux/pull/20237), [#20270](https://github.com/manaflow-ai/cmux/pull/20270))
- Cmd-N and the controls that share it run a custom `ui.newWorkspace.action` again ([#20287](https://github.com/manaflow-ai/cmux/pull/20287)) -- thanks @nebullii, and thanks @clain23 for the report!
- Restored `cmux ssh` workspaces keep connecting instead of showing SSH errors, and cmux's private route marker no longer leaks into `scp` and `ssh` ([#20586](https://github.com/manaflow-ai/cmux/pull/20586), [#20279](https://github.com/manaflow-ai/cmux/pull/20279)) -- thanks @nebullii, and thanks @dericknwq for the report!
- Agent Running/Idle status stays accurate when a Stop hook never arrives, and Claude stays idle after a helper's PreToolUse follows Stop ([#20564](https://github.com/manaflow-ai/cmux/pull/20564), [#20262](https://github.com/manaflow-ai/cmux/pull/20262)) -- thanks @BMeyendriesch for the report!
- Acknowledged agent notifications stay dismissed ([#20547](https://github.com/manaflow-ai/cmux/pull/20547))
- Agent sessions restore more reliably after a relaunch: Codex lock contention is retried, a Claude session that never wrote a transcript is not restored, Claude Code resumes in the right directory, and agy and OpenCode auto-resume ([#20246](https://github.com/manaflow-ai/cmux/pull/20246), [#20499](https://github.com/manaflow-ai/cmux/pull/20499), [#20498](https://github.com/manaflow-ai/cmux/pull/20498), [#20249](https://github.com/manaflow-ai/cmux/pull/20249), [#20226](https://github.com/manaflow-ai/cmux/pull/20226), [#20441](https://github.com/manaflow-ai/cmux/pull/20441))
- OpenCode lifecycle notifications work again ([#20444](https://github.com/manaflow-ai/cmux/pull/20444))
- Codex no longer asks to review cmux's own hooks, locally or on Cloud machines ([#20482](https://github.com/manaflow-ai/cmux/pull/20482), [#20524](https://github.com/manaflow-ai/cmux/pull/20524))
- Backspace no longer drops text an input method commits on the same keypress ([#20466](https://github.com/manaflow-ai/cmux/pull/20466)) -- thanks @vjintageboy!
- Return reaches forms in browser panes ([#20449](https://github.com/manaflow-ai/cmux/pull/20449))
- Windows stay on their own Space after a display reconnects ([#20428](https://github.com/manaflow-ai/cmux/pull/20428)) -- thanks @MinsehKim for the report!
- Remote tmux split shortcuts go to the projected panes ([#18333](https://github.com/manaflow-ai/cmux/pull/18333)) -- thanks @Mirksen, and thanks @dev-fennek for the report!
- Surfaces created through the control API no longer replay inherited startup work ([#20312](https://github.com/manaflow-ai/cmux/pull/20312)) -- thanks @SeanPedersen for the report!
- A custom upload command gets the right remote paths ([#20260](https://github.com/manaflow-ai/cmux/pull/20260))
- Fixes hangs from per-render tab-strip work ([#20238](https://github.com/manaflow-ai/cmux/pull/20238))
- Shared team members can enable Cloud, a failed team or plan fetch is no longer read as no team or the free plan, a full Cloud resource pool is explained instead of reported as a missing plan, and the first upgrade click opens checkout ([#20425](https://github.com/manaflow-ai/cmux/pull/20425), [#20056](https://github.com/manaflow-ai/cmux/pull/20056), [#20066](https://github.com/manaflow-ai/cmux/pull/20066), [#20252](https://github.com/manaflow-ai/cmux/pull/20252))
- Cloud machines recover when frozen, machine stats and pause no longer hang on an unresponsive machine, wedged terminal links recover, and `cmux vm restart` prints OK like pause and resume ([#20361](https://github.com/manaflow-ai/cmux/pull/20361), [#20345](https://github.com/manaflow-ai/cmux/pull/20345), [#20376](https://github.com/manaflow-ai/cmux/pull/20376), [#20526](https://github.com/manaflow-ai/cmux/pull/20526))

### Removed
- Claude Code and Codex terminals no longer draw the agent turn rail or the restoring-session banner, so their text lines up with plain terminals again after a relaunch; the Previous/Next Agent Turn shortcuts (Cmd-Shift-Up/Down) and their command palette entries are gone with it ([#20060](https://github.com/manaflow-ai/cmux/pull/20060))
- Terminal panes no longer show a Jump to Bottom button ([#20180](https://github.com/manaflow-ai/cmux/pull/20180))

### Thanks to 18 contributors!

- [@austinywang](https://github.com/austinywang)
- [@BMeyendriesch](https://github.com/BMeyendriesch)
- [@CinnamonRolls1](https://github.com/CinnamonRolls1)
- [@clain23](https://github.com/clain23)
- [@csyio](https://github.com/csyio)
- [@dericknwq](https://github.com/dericknwq)
- [@dev-fennek](https://github.com/dev-fennek)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@MinsehKim](https://github.com/MinsehKim)
- [@Mirksen](https://github.com/Mirksen)
- [@nebullii](https://github.com/nebullii)
- [@SeanPedersen](https://github.com/SeanPedersen)
- [@sebushi113](https://github.com/sebushi113)
- [@soyeladice-svg](https://github.com/soyeladice-svg)
- [@teamleaderleo](https://github.com/teamleaderleo)
- [@theoklitosBam7](https://github.com/theoklitosBam7)
- [@travisp](https://github.com/travisp)
- [@vjintageboy](https://github.com/vjintageboy)

## [0.65.1] - 2026-10-12

### Added
- Ctrl-Cmd-E focuses the workspace sidebar, and Ctrl-Cmd-1…9 focuses a pane by number; all are rebindable ([#19324](https://github.com/manaflow-ai/cmux/pull/19324), [#19263](https://github.com/manaflow-ai/cmux/pull/19263))
- Cmd-Shift-B jumps back to the pane where you last sent a prompt ([#18951](https://github.com/manaflow-ai/cmux/pull/18951)) -- thanks @lucasr1b!
- Cmd-Option-F global search finds open Claude Code and Codex sessions by what was said in them ([#18962](https://github.com/manaflow-ai/cmux/pull/18962)) -- thanks @lucasr1b!
- Programs can report idle, working, blocked, done, or error status with OSC 7501, shown in the workspace sidebar and published as `program_status.changed` on the `cmux-events` stream ([#18742](https://github.com/manaflow-ai/cmux/pull/18742), [#19091](https://github.com/manaflow-ai/cmux/pull/19091))
- `cmux ssh-tmux <destination> list` and `cmux ssh-tmux <destination> attach <session>` list and attach remote tmux sessions ([#18645](https://github.com/manaflow-ai/cmux/pull/18645)) -- thanks @dev-fennek for the report!
- Browser panes show a link's URL at the bottom-left on hover or keyboard focus (`browser.showLinkHoverURL`) ([#17258](https://github.com/manaflow-ai/cmux/pull/17258)) -- thanks @jfexyz!
- My Devices finds your Macs on the same account even when they have different teams selected ([#17394](https://github.com/manaflow-ai/cmux/pull/17394), [#17390](https://github.com/manaflow-ai/cmux/pull/17390))
- `workspaceColors.brightenInDarkMode` can be turned off to show workspace colors exactly as chosen in dark mode ([#17308](https://github.com/manaflow-ai/cmux/pull/17308)) -- thanks @csyio, and thanks @jalnanco for the report!
- Settings has a separate Warn Before Closing Active Agent Session option (`app.warnBeforeClosingAgentSession`) ([#17430](https://github.com/manaflow-ai/cmux/pull/17430))
- `cmux.json` covers classic font sizes, Sleepy Mode, and more settings sections, and edits apply live without a restart ([#17467](https://github.com/manaflow-ai/cmux/pull/17467), [#17466](https://github.com/manaflow-ai/cmux/pull/17466), [#17446](https://github.com/manaflow-ai/cmux/pull/17446), [#17442](https://github.com/manaflow-ai/cmux/pull/17442))
- Settings > Sidebar > Show Cloud and Device Icons in Sidebar shows or hides the Cloud and device icons in the sidebar ([#18630](https://github.com/manaflow-ai/cmux/pull/18630))
- A one-time Cloud welcome shows what's new in 0.65.1, and Cmd-Y and Cmd-Shift-Y introduce Cloud when it is off ([#17243](https://github.com/manaflow-ai/cmux/pull/17243), [#18886](https://github.com/manaflow-ai/cmux/pull/18886), [#19093](https://github.com/manaflow-ai/cmux/pull/19093), [#19689](https://github.com/manaflow-ai/cmux/pull/19689), [#19876](https://github.com/manaflow-ai/cmux/pull/19876)) -- thanks @lucasr1b!
- Claude Code and Codex terminals have an agent turn rail: one tick per prompt, hover for a preview, click to jump, and Cmd-Shift-Up/Down for the previous or next turn ([#15398](https://github.com/manaflow-ai/cmux/pull/15398)) -- thanks @Arktomson for the report!
- Drag a sidebar workspace onto a pane to merge its tabs into that pane ([#18837](https://github.com/manaflow-ai/cmux/pull/18837))
- Click by Hint (beta): with Beta Features > Click by Hint on, Cmd-J labels sidebar rows, the sidebar footer, titlebar buttons, and browser page elements so you can click them from the keyboard ([#19338](https://github.com/manaflow-ai/cmux/pull/19338), [#19577](https://github.com/manaflow-ai/cmux/pull/19577), [#19520](https://github.com/manaflow-ai/cmux/pull/19520), [#19523](https://github.com/manaflow-ai/cmux/pull/19523), [#19496](https://github.com/manaflow-ai/cmux/pull/19496), [#19484](https://github.com/manaflow-ai/cmux/pull/19484))
- Go to Workspace can list workspaces by most recent focus with `app.goToWorkspaceOrder: "recent"` (opt-in) ([#18646](https://github.com/manaflow-ai/cmux/pull/18646)) -- thanks @s4ff0x for the report!
- Remote tmux (beta): `cmux ssh-tmux --transport et` connects over EternalTerminal, and hosts can share one connection so you approve sign-in once ([#8721](https://github.com/manaflow-ai/cmux/pull/8721)) -- thanks @ejc3!
- Agent chat panes (beta) notify when a turn finishes or fails, and OpenCode events stream again ([#19617](https://github.com/manaflow-ai/cmux/pull/19617), [#19684](https://github.com/manaflow-ai/cmux/pull/19684))

### Changed
- Cmd-N always creates a local workspace, Cmd-Y creates a Cloud workspace, and Cmd-Shift-Y opens New Cloud Machine ([#18895](https://github.com/manaflow-ai/cmux/pull/18895))
- Cmd-click on a path opens relative paths as files, opens folders in Finder, opens `notes.md:12` in the Markdown viewer, and does nothing for missing paths; Cmd-hover underlines only paths that exist ([#19376](https://github.com/manaflow-ai/cmux/pull/19376), [#19397](https://github.com/manaflow-ai/cmux/pull/19397), [#19443](https://github.com/manaflow-ai/cmux/pull/19443), [#19452](https://github.com/manaflow-ai/cmux/pull/19452))
- cmux downloads are smaller: stable ships thin arm64 and x86_64 builds in an LZMA-compressed DMG with a one-hop update path, and the app drops duplicate binaries and unused libraries ([#19255](https://github.com/manaflow-ai/cmux/pull/19255), [#19211](https://github.com/manaflow-ai/cmux/pull/19211), [#19386](https://github.com/manaflow-ai/cmux/pull/19386), [#19356](https://github.com/manaflow-ai/cmux/pull/19356), [#19428](https://github.com/manaflow-ai/cmux/pull/19428), [#19379](https://github.com/manaflow-ai/cmux/pull/19379), [#19355](https://github.com/manaflow-ai/cmux/pull/19355))
- SSH helper payloads for Linux and macOS hosts download on demand instead of shipping inside the app ([#19305](https://github.com/manaflow-ai/cmux/pull/19305), [#19361](https://github.com/manaflow-ai/cmux/pull/19361))
- When the `cmux` CLI and the app are different versions, the CLI explains the mismatch instead of printing `method_not_found`, and strips terminal control characters from printed errors ([#17561](https://github.com/manaflow-ai/cmux/pull/17561), [#18171](https://github.com/manaflow-ai/cmux/pull/18171), [#18190](https://github.com/manaflow-ai/cmux/pull/18190))
- Agent auto-resume waits for the retry time the error gives, plus jitter, and clears its marker after recovery ([#18096](https://github.com/manaflow-ai/cmux/pull/18096))
- Collaborators who have a workspace open but not focused stay in the sidebar as dimmed avatars, and focused collaborators get the visible slots first ([#18501](https://github.com/manaflow-ai/cmux/pull/18501))
- `cmux welcome` lists the default shortcuts again ([#18110](https://github.com/manaflow-ai/cmux/pull/18110))
- Cloud and the Upgrade badge are available to everyone without a rollout gate, Pro accounts no longer see the Upgrade badge, and the in-app Upgrade page shows your signed-in plan ([#18279](https://github.com/manaflow-ai/cmux/pull/18279), [#18292](https://github.com/manaflow-ai/cmux/pull/18292), [#19865](https://github.com/manaflow-ai/cmux/pull/19865)) -- thanks @azooz2003-bit for the report!
- A dragged tab settles smoothly into its slot in the tab bar ([#19593](https://github.com/manaflow-ai/cmux/pull/19593))
- The OpenCode Go provider in the Cloud sidebar's CodeRouter section is labeled Opencode, and `cmux` suggests your Claude Code login email as the account label ([#18499](https://github.com/manaflow-ai/cmux/pull/18499), [#18538](https://github.com/manaflow-ai/cmux/pull/18538), [#19231](https://github.com/manaflow-ai/cmux/pull/19231)) -- thanks @samuelpatro!
- cmux Cloud (beta): Cloud machine create and resize options follow your plan's limits, and the Cloud sidebar gets hover, copy, refresh, empty-row, and tab-switch polish ([#18481](https://github.com/manaflow-ai/cmux/pull/18481), [#18303](https://github.com/manaflow-ai/cmux/pull/18303), [#18693](https://github.com/manaflow-ai/cmux/pull/18693), [#19085](https://github.com/manaflow-ai/cmux/pull/19085)) -- thanks @lucasr1b, @azooz2003-bit!

### Fixed
- The Cloud VM limit header names the machines it counts and no longer counts paused ones ([#19968](https://github.com/manaflow-ai/cmux/pull/19968))
- Fixes dragging a sidebar workspace to reorder it, and a crash when the drag ends ([#20015](https://github.com/manaflow-ai/cmux/pull/20015), [#20018](https://github.com/manaflow-ai/cmux/pull/20018))
- Cloud connects on the first try, re-enrolls a dead tunnel instead of timing out on every machine, and scopes sign-out to its own build ([#19961](https://github.com/manaflow-ai/cmux/pull/19961), [#19977](https://github.com/manaflow-ai/cmux/pull/19977))
- Account-owned Macs stay in My Devices across team switches ([#18518](https://github.com/manaflow-ai/cmux/pull/18518)) -- thanks @azooz2003-bit!
- Fixes the terminal mode reset after a hibernated agent is reaped ([#19806](https://github.com/manaflow-ai/cmux/pull/19806)) -- thanks @russell7 for the report!
- Agent status is reported in `cmux ssh-tmux` mirrors ([#19104](https://github.com/manaflow-ai/cmux/pull/19104))
- Cloud workspaces are selected in the window that owns them, and a window closed during Cloud workspace creation is released ([#19970](https://github.com/manaflow-ai/cmux/pull/19970), [#20001](https://github.com/manaflow-ai/cmux/pull/20001))
- New Machine is created in process ([#18700](https://github.com/manaflow-ai/cmux/pull/18700))
- Fixes a startup exception crash in CmuxMain ([#18452](https://github.com/manaflow-ai/cmux/pull/18452))
- Fixes a crash from a stack overflow while the Settings window is built ([#18457](https://github.com/manaflow-ai/cmux/pull/18457))
- Fixes a crash on Edit > Undo after a text editor was closed ([#18467](https://github.com/manaflow-ai/cmux/pull/18467))
- Fixes a crash when a focused SwiftUI view outlives its hosting view, and makes Quick Look teardown reentrant-safe ([#18250](https://github.com/manaflow-ai/cmux/pull/18250))
- Fixes a crash from the terminal display callback firing after a surface was freed ([#17524](https://github.com/manaflow-ai/cmux/pull/17524), [#17547](https://github.com/manaflow-ai/cmux/pull/17547))
- Fixes crashes when two error reports were built at once and in the right sidebar mode bar ([#18315](https://github.com/manaflow-ai/cmux/pull/18315), [#18299](https://github.com/manaflow-ai/cmux/pull/18299))
- Fixes a browser crash when pasting as plain text, and reduces browser pane crashes from WebKit callbacks ([#18790](https://github.com/manaflow-ai/cmux/pull/18790), [#18318](https://github.com/manaflow-ai/cmux/pull/18318)) -- thanks @monmacllc for the report!
- Fixes a crash on macOS 14 when opening a Cloud terminal pane ([#18300](https://github.com/manaflow-ai/cmux/pull/18300))
- Reduces long main-thread hangs from repeated workspace layout work ([#18879](https://github.com/manaflow-ai/cmux/pull/18879))
- Deep split chains no longer freeze the main thread when they first appear ([#19606](https://github.com/manaflow-ai/cmux/pull/19606), [#19672](https://github.com/manaflow-ai/cmux/pull/19672))
- The control socket no longer serializes on the main thread or hangs on disconnect under heavy agent load ([#17216](https://github.com/manaflow-ai/cmux/pull/17216)) -- thanks @matellis!
- Settings search and Keyboard Shortcuts search stay responsive while typing ([#17517](https://github.com/manaflow-ai/cmux/pull/17517), [#17603](https://github.com/manaflow-ai/cmux/pull/17603), [#18134](https://github.com/manaflow-ai/cmux/pull/18134), [#18118](https://github.com/manaflow-ai/cmux/pull/18118))
- Removes a startup delay from CJK font fallback ([#18679](https://github.com/manaflow-ai/cmux/pull/18679))
- Cmd-Q skips an unneeded synchronous scan for unsaved work ([#18644](https://github.com/manaflow-ai/cmux/pull/18644))
- Browser TLS challenges no longer evaluate trust on the main thread ([#19731](https://github.com/manaflow-ai/cmux/pull/19731)) -- thanks @AdamDureyAtWillship for the report!
- Typing in the browser address bar stays responsive with large history ([#19098](https://github.com/manaflow-ai/cmux/pull/19098))
- Dropping a screenshot into a browser pane no longer freezes cmux ([#18643](https://github.com/manaflow-ai/cmux/pull/18643)) -- thanks @alinbui for the report!
- Text pastes no longer wait behind slow image or file pastes, and the image paste deadline starts only once its worker is running ([#18650](https://github.com/manaflow-ai/cmux/pull/18650), [#19164](https://github.com/manaflow-ai/cmux/pull/19164)) -- thanks @pengqun for the report!
- Fixes memory growth in idle Claude inbox-wait hooks ([#18632](https://github.com/manaflow-ai/cmux/pull/18632)) -- thanks @RuslanTar for the report!
- A blocking `feed.push` no longer holds a control-socket slot ([#19680](https://github.com/manaflow-ai/cmux/pull/19680)) -- thanks @zelig81 for the report!
- Terminal panes no longer stay black after switching back to a workspace ([#18432](https://github.com/manaflow-ai/cmux/pull/18432)) -- thanks @Hoyass for the report!
- Terminal text stays crisp on external displays ([#18163](https://github.com/manaflow-ai/cmux/pull/18163))
- Chinese and Japanese text renders correctly: punctuation no longer overlaps the next character, and fallback glyphs keep the expected size ([#18469](https://github.com/manaflow-ai/cmux/pull/18469), [#17562](https://github.com/manaflow-ai/cmux/pull/17562)) -- thanks @AlainOUYANG, @hiromasa-hayashi for the reports!
- The prompt resets mouse reporting, bracketed paste, and screen modes left on by a killed program ([#19786](https://github.com/manaflow-ai/cmux/pull/19786))
- View menu zoom changes the focused terminal's font size ([#19632](https://github.com/manaflow-ai/cmux/pull/19632)) -- thanks @DaikiHayata for the report!
- Cmd-C and Edit > Copy reach TUIs that capture the mouse or run in the alternate screen ([#19604](https://github.com/manaflow-ai/cmux/pull/19604)) -- thanks @azooz2003-bit!
- Escape in a find field closes only its own find bar ([#19563](https://github.com/manaflow-ai/cmux/pull/19563))
- Command palette text fields can select to the start and end of the line ([#17369](https://github.com/manaflow-ai/cmux/pull/17369)) -- thanks @jacob-carlborg, and thanks @jacob-carlborg-apoex for the report!
- New terminals honor Ghostty's inherit-working-directory keys ([#19685](https://github.com/manaflow-ai/cmux/pull/19685)) -- thanks @dansisan for the report!
- Deferred focus no longer pulls cmux in front of another app ([#19814](https://github.com/manaflow-ai/cmux/pull/19814)) -- thanks @apoorvdarshan for the report!
- The global show/hide hotkey leaves minimized windows in the Dock ([#18533](https://github.com/manaflow-ai/cmux/pull/18533)) -- thanks @jacob-carlborg, and thanks @jacob-carlborg-apoex for the report!
- No more spurious startup config errors for cmux-owned Ghostty keys such as `surface-tab-bar-font-size` ([#18272](https://github.com/manaflow-ai/cmux/pull/18272)) -- thanks @ernotuovinen for the report!
- `cmux ssh` browser panes load pages, forward localhost to the SSH host, and stop their forward when cmux exits ([#18956](https://github.com/manaflow-ai/cmux/pull/18956), [#19808](https://github.com/manaflow-ai/cmux/pull/19808)) -- thanks @lucasr1b, and thanks @dericknwq for the report!
- `cmux ssh` panes restore copy-on-select, and mirror panes copy with Cmd-C and Edit > Copy ([#19099](https://github.com/manaflow-ai/cmux/pull/19099), [#19630](https://github.com/manaflow-ai/cmux/pull/19630)) -- thanks @kj648, @f1shb0n3 for the reports!
- Pasting or dropping images and files into SSH terminals uploads them and inserts absolute remote paths ([#18160](https://github.com/manaflow-ai/cmux/pull/18160), [#18280](https://github.com/manaflow-ai/cmux/pull/18280)) -- thanks @hpasic, @jeremywhelchel for the reports!
- `cmux ssh` passes the full local environment to ProxyCommand, fixes agent environment and relay auth errors, and retries the recovery read before failing an open ([#18285](https://github.com/manaflow-ai/cmux/pull/18285), [#18662](https://github.com/manaflow-ai/cmux/pull/18662), [#19330](https://github.com/manaflow-ai/cmux/pull/19330)) -- thanks @xybio, @ataraxiat for the reports!
- Codex agent status shows in remote SSH workspaces ([#18792](https://github.com/manaflow-ai/cmux/pull/18792))
- Local tmux detached-session recovery is reliable, and remote tmux mirrored panes no longer race during grid resize ([#18654](https://github.com/manaflow-ai/cmux/pull/18654), [#18663](https://github.com/manaflow-ai/cmux/pull/18663))
- Restored agent sessions reattach their live views after relaunch, take their status from live evidence, and keep a running `cmux restore` ([#17435](https://github.com/manaflow-ai/cmux/pull/17435), [#17475](https://github.com/manaflow-ai/cmux/pull/17475), [#17521](https://github.com/manaflow-ai/cmux/pull/17521))
- Panes showing a Claude Code background session reattach after relaunch, including Dock panes ([#18599](https://github.com/manaflow-ai/cmux/pull/18599), [#18651](https://github.com/manaflow-ai/cmux/pull/18651))
- The sidebar shows the running state right after agent input, and Claude questions and plan approvals show Needs input immediately ([#17456](https://github.com/manaflow-ai/cmux/pull/17456), [#17454](https://github.com/manaflow-ai/cmux/pull/17454))
- Claude sessions that completed normally auto-resume, recovered StopFailure states are retired, and late idle reminders no longer revive completed agents ([#18668](https://github.com/manaflow-ai/cmux/pull/18668), [#18970](https://github.com/manaflow-ai/cmux/pull/18970), [#18631](https://github.com/manaflow-ai/cmux/pull/18631)) -- thanks @PEKEW, @T-Necat for the reports!
- Restoring an agent keeps its original executable, including OMP behind a Bun shim, and Copilot sessions launched with value flags restore ([#18658](https://github.com/manaflow-ai/cmux/pull/18658), [#18660](https://github.com/manaflow-ai/cmux/pull/18660), [#18470](https://github.com/manaflow-ai/cmux/pull/18470)) -- thanks @BlueRaddish, @bbeirouti1990, and thanks @Junyeopp for the report!
- OpenCode V2 restore, Feed events, and replies go to the TUI that owns the session ([#18659](https://github.com/manaflow-ai/cmux/pull/18659)) -- thanks @swarajban for the report!
- Pi is found in PATH directories containing wildcard characters, and Pi one-shot flags no longer skip the cmux wrapper ([#17567](https://github.com/manaflow-ai/cmux/pull/17567), [#18269](https://github.com/manaflow-ai/cmux/pull/18269)) -- thanks @tizerluo for the report!
- Queued agent messages are kept in hooks, and Claude user-settings hooks route inside tmux on macOS hosts ([#19105](https://github.com/manaflow-ai/cmux/pull/19105), [#19163](https://github.com/manaflow-ai/cmux/pull/19163)) -- thanks @marcioaltoe for the report!
- Claude sessions can reach the cmux Computer Use MCP again ([#18288](https://github.com/manaflow-ai/cmux/pull/18288)) -- thanks @jfearnside for the report!
- Codex completion hooks keep working when Codex's notify is set to Computer Use, and Codex Computer Use clicks blocked by another window retry in the foreground ([#18666](https://github.com/manaflow-ai/cmux/pull/18666), [#18629](https://github.com/manaflow-ai/cmux/pull/18629)) -- thanks @bigbrainw for the report!
- `cmux claude-teams` launches when Claude Code integration is off, and Codex Teams remote resume and fork keep prompt text after `--` and drop the bypass-sandbox flag ([#18276](https://github.com/manaflow-ai/cmux/pull/18276), [#18167](https://github.com/manaflow-ai/cmux/pull/18167)) -- thanks @globalsecurepayments for the report!
- Claude background-session settings are no longer written to TMPDIR, and Claude managed policies keep their per-key defaults ([#18284](https://github.com/manaflow-ai/cmux/pull/18284), [#18982](https://github.com/manaflow-ai/cmux/pull/18982)) -- thanks @busyagent for the report!
- Codex sessions are no longer blank after being dragged between panes ([#18283](https://github.com/manaflow-ai/cmux/pull/18283))
- Hermes install and uninstall keep hook entries other tools added, and skip source venvs built for another Python version ([#19068](https://github.com/manaflow-ai/cmux/pull/19068), [#19160](https://github.com/manaflow-ai/cmux/pull/19160)) -- thanks @nebullii, and thanks @cavemanriju, @counterposition for the reports!
- The OMX HUD pane is recognized by how it was launched, not by text that mentions omx and hud ([#18576](https://github.com/manaflow-ai/cmux/pull/18576)) -- thanks @nebullii, and thanks @STRML for the report!
- tmux compatibility renders `#{socket_path}` and `#{pid}`, so OMC 5.6+ team startup works, and `tmux list-panes` no longer lists Dock panes ([#18396](https://github.com/manaflow-ai/cmux/pull/18396), [#18623](https://github.com/manaflow-ai/cmux/pull/18623)) -- thanks @aidaodedjl, and thanks @maschenborn for the report!
- Markdown panel links follow your browser link settings, and local file URLs open in cmux preview ([#19159](https://github.com/manaflow-ai/cmux/pull/19159), [#19097](https://github.com/manaflow-ai/cmux/pull/19097)) -- thanks @pipitmart, @zhechenzhu for the reports!
- The browser REPL runtime is bundled again ([#18373](https://github.com/manaflow-ai/cmux/pull/18373)) -- thanks @tarsis-viana for the report!
- CLI browser dialog accept and dismiss complete the right dialog, even while the page is blocked ([#19753](https://github.com/manaflow-ai/cmux/pull/19753)) -- thanks @FabianSperrle for the report!
- Browser automation clears the selected frame and element refs when the page navigates, and `cmux browser storage get` keeps `__proto__` keys ([#18577](https://github.com/manaflow-ai/cmux/pull/18577), [#18527](https://github.com/manaflow-ai/cmux/pull/18527)) -- thanks @nebullii, @scs0209!
- Automated input reaches browser panes in a background workspace during workspace switches ([#18479](https://github.com/manaflow-ai/cmux/pull/18479))
- Middle-click closes pane tabs again, and minimal-mode pane tab clicks no longer start a window drag ([#17688](https://github.com/manaflow-ai/cmux/pull/17688), [#19100](https://github.com/manaflow-ai/cmux/pull/19100)) -- thanks @knpwrs, and thanks @bengry, @ANRlm for the reports!
- Surface commands such as `close-surface` reach a moved pane by its surface ID ([#19073](https://github.com/manaflow-ai/cmux/pull/19073)) -- thanks @nebullii, and thanks @roypadina for the report!
- A rejected confirmed tab close no longer leaves a force-close bypass behind ([#18414](https://github.com/manaflow-ai/cmux/pull/18414)) -- thanks @tk1475!
- `cmux vault fork` rejects `--checkpoint` and `--turn` used together ([#18415](https://github.com/manaflow-ai/cmux/pull/18415)) -- thanks @tk1475!
- Workspace color swatches, Design Mode composer card clicks, and aggregate memory coverage work on macOS 27 ([#18884](https://github.com/manaflow-ai/cmux/pull/18884), [#19190](https://github.com/manaflow-ai/cmux/pull/19190), [#19095](https://github.com/manaflow-ai/cmux/pull/19095)) -- thanks @nilbus, and thanks @myeolinmalchi for the report!
- The shortcut discovery popover and Settings in a small window lay out correctly ([#18513](https://github.com/manaflow-ai/cmux/pull/18513), [#18784](https://github.com/manaflow-ai/cmux/pull/18784))
- The cmux accent color shows again in the titlebar and update notification views ([#17382](https://github.com/manaflow-ai/cmux/pull/17382))
- Team role changes in Settings > Account > Members show right away and revert if the save fails, and Members no longer says unreachable right after sign-in ([#18475](https://github.com/manaflow-ai/cmux/pull/18475), [#18703](https://github.com/manaflow-ai/cmux/pull/18703))
- Launching cmux a second time no longer terminates the running instance ([#18520](https://github.com/manaflow-ai/cmux/pull/18520))
- Install and Relaunch no longer stops at the quit confirmation, and the control socket stays up while an automatic update prepares to relaunch ([#17459](https://github.com/manaflow-ai/cmux/pull/17459), [#18161](https://github.com/manaflow-ai/cmux/pull/18161)) -- thanks @benjaminbelaga for the report!
- Restore falls back to session history instead of starting with no workspaces when snapshots are unreadable ([#18857](https://github.com/manaflow-ai/cmux/pull/18857))
- Typing from an iPhone makes that phone the Follow Latest owner ([#18766](https://github.com/manaflow-ai/cmux/pull/18766)) -- thanks @azooz2003-bit!
- cmux Cloud (beta): Cloud workspace browsers route to the remote machine, New Cloud Machine keeps reconnecting until its deadline, Cloud activation no longer waits for the local WireGuard hub, imported Claude accounts are visible to the team, and Cmd-Y Cloud creation no longer retains a closed window ([#19032](https://github.com/manaflow-ai/cmux/pull/19032), [#13981](https://github.com/manaflow-ai/cmux/pull/13981), [#18585](https://github.com/manaflow-ai/cmux/pull/18585), [#18672](https://github.com/manaflow-ai/cmux/pull/18672), [#18656](https://github.com/manaflow-ai/cmux/pull/18656), [#19153](https://github.com/manaflow-ai/cmux/pull/19153))
- cmux Cloud (beta): CodeRouter accounts belong to the selected team, removed accounts stay hidden, refresh stops after the CLI exits, account setup opens in a new terminal, and the help guide opens as a pane ([#18946](https://github.com/manaflow-ai/cmux/pull/18946), [#18948](https://github.com/manaflow-ai/cmux/pull/18948)) -- thanks @azooz2003-bit!
- `cmux vpn` rejects invalid or trailing arguments before connecting ([#19253](https://github.com/manaflow-ai/cmux/pull/19253), [#18704](https://github.com/manaflow-ai/cmux/pull/18704)) -- thanks @soyeladice-svg!
- Remote tmux (beta): New Workspace can be routed to the host, origin colors and host suffixes are repaired, and detach no longer adds a second replacement terminal ([#19112](https://github.com/manaflow-ai/cmux/pull/19112), [#19096](https://github.com/manaflow-ai/cmux/pull/19096), [#19148](https://github.com/manaflow-ai/cmux/pull/19148))
- Custom sidebars (beta) autofocus only after a user gesture, and `clipboard.write` is gesture-gated and write-only ([#19372](https://github.com/manaflow-ai/cmux/pull/19372), [#19333](https://github.com/manaflow-ai/cmux/pull/19333))

### Thanks to 68 contributors!

- [@AdamDureyAtWillship](https://github.com/AdamDureyAtWillship)
- [@aidaodedjl](https://github.com/aidaodedjl)
- [@AlainOUYANG](https://github.com/AlainOUYANG)
- [@alinbui](https://github.com/alinbui)
- [@ANRlm](https://github.com/ANRlm)
- [@apoorvdarshan](https://github.com/apoorvdarshan)
- [@Arktomson](https://github.com/Arktomson)
- [@ataraxiat](https://github.com/ataraxiat)
- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@bbeirouti1990](https://github.com/bbeirouti1990)
- [@bengry](https://github.com/bengry)
- [@benjaminbelaga](https://github.com/benjaminbelaga)
- [@bigbrainw](https://github.com/bigbrainw)
- [@BlueRaddish](https://github.com/BlueRaddish)
- [@busyagent](https://github.com/busyagent)
- [@cavemanriju](https://github.com/cavemanriju)
- [@counterposition](https://github.com/counterposition)
- [@csyio](https://github.com/csyio)
- [@DaikiHayata](https://github.com/DaikiHayata)
- [@dansisan](https://github.com/dansisan)
- [@dericknwq](https://github.com/dericknwq)
- [@dev-fennek](https://github.com/dev-fennek)
- [@ejc3](https://github.com/ejc3)
- [@ernotuovinen](https://github.com/ernotuovinen)
- [@f1shb0n3](https://github.com/f1shb0n3)
- [@FabianSperrle](https://github.com/FabianSperrle)
- [@globalsecurepayments](https://github.com/globalsecurepayments)
- [@hiromasa-hayashi](https://github.com/hiromasa-hayashi)
- [@Hoyass](https://github.com/Hoyass)
- [@hpasic](https://github.com/hpasic)
- [@jacob-carlborg](https://github.com/jacob-carlborg)
- [@jacob-carlborg-apoex](https://github.com/jacob-carlborg-apoex)
- [@jalnanco](https://github.com/jalnanco)
- [@jeremywhelchel](https://github.com/jeremywhelchel)
- [@jfearnside](https://github.com/jfearnside)
- [@jfexyz](https://github.com/jfexyz)
- [@Junyeopp](https://github.com/Junyeopp)
- [@kj648](https://github.com/kj648)
- [@knpwrs](https://github.com/knpwrs)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@lucasr1b](https://github.com/lucasr1b)
- [@marcioaltoe](https://github.com/marcioaltoe)
- [@maschenborn](https://github.com/maschenborn)
- [@matellis](https://github.com/matellis)
- [@monmacllc](https://github.com/monmacllc)
- [@myeolinmalchi](https://github.com/myeolinmalchi)
- [@nebullii](https://github.com/nebullii)
- [@nilbus](https://github.com/nilbus)
- [@PEKEW](https://github.com/PEKEW)
- [@pengqun](https://github.com/pengqun)
- [@pipitmart](https://github.com/pipitmart)
- [@roypadina](https://github.com/roypadina)
- [@RuslanTar](https://github.com/RuslanTar)
- [@russell7](https://github.com/russell7)
- [@s4ff0x](https://github.com/s4ff0x)
- [@samuelpatro](https://github.com/samuelpatro)
- [@scs0209](https://github.com/scs0209)
- [@soyeladice-svg](https://github.com/soyeladice-svg)
- [@STRML](https://github.com/STRML)
- [@swarajban](https://github.com/swarajban)
- [@T-Necat](https://github.com/T-Necat)
- [@tarsis-viana](https://github.com/tarsis-viana)
- [@tizerluo](https://github.com/tizerluo)
- [@tk1475](https://github.com/tk1475)
- [@xybio](https://github.com/xybio)
- [@zelig81](https://github.com/zelig81)
- [@zhechenzhu](https://github.com/zhechenzhu)

## [0.65.0] - 2026-10-05

### Added
- `cmux session move <session-id> --to <ssh-destination|local>` moves a stopped Claude Code session, its transcript, memory and git working tree, between this Mac and an SSH host and resumes it there ([#14959](https://github.com/manaflow-ai/cmux/pull/14959))
- Claude Code and Codex agents on a `cmux ssh` host show Running, Needs input, or Idle in the sidebar; cmux installs their hooks on the host when the Integrations toggles are on, including under proxy or account-switching launchers ([#14902](https://github.com/manaflow-ai/cmux/pull/14902), [#14908](https://github.com/manaflow-ai/cmux/pull/14908))
- Settings > Terminal > Reflow Hard-Wrapped Text on Copy (`terminal.reflowHardWrapOnCopy`, off by default) rejoins lines a program wrapped at exactly the terminal width when you copy ([#6923](https://github.com/manaflow-ai/cmux/pull/6923)) -- thanks @mvanhorn!
- Pi is offered in the Machines Open Cloud Agent menu, `vm.cloud_agent_open`, and `cmux vm prompt --open pi` ([#14819](https://github.com/manaflow-ai/cmux/pull/14819)) -- thanks @aliyansajid!
- `cmux resize-window --window <handle> --width <w> --height <h>` resizes a window from the CLI or socket, keeping its top-left corner in place ([#9826](https://github.com/manaflow-ai/cmux/pull/9826)) -- thanks @ejc3!
- Global search finds text in the scrollback of open terminals, and Return on a terminal hit opens that pane's find bar on the match ([#11665](https://github.com/manaflow-ai/cmux/pull/11665)) -- thanks @smoreg, and thanks @azooz2003-bit for the report!
- Open Folder dialogs have a New Folder button, so you can create a directory and open it as a workspace without going to Finder ([#5559](https://github.com/manaflow-ai/cmux/pull/5559)) -- thanks @bcharleson!
- `cmux sessions --json` shows `launch_rejection_reason`, explaining why a captured agent launch command was rejected for restore ([#10347](https://github.com/manaflow-ai/cmux/pull/10347), [#10440](https://github.com/manaflow-ai/cmux/pull/10440)) -- thanks @smoreg, and thanks @WTF-Am-ID for the report!
- `agents.launchers` in `cmux.json` declares an external wrapper (such as a multi-account router) so session restore resumes the agent through it instead of dropping it ([#10503](https://github.com/manaflow-ai/cmux/pull/10503)) -- thanks @smoreg!
- My Devices can discover your other Macs on the same account (opt-in) and open their workspaces as mirrors that keep splits, tab order, and scrollback ([#12105](https://github.com/manaflow-ai/cmux/pull/12105), [#13472](https://github.com/manaflow-ai/cmux/pull/13472))
- Option-Z toggles word wrap in the focused file editor, with the state shown in the View menu (rebindable as `shortcuts.bindings.toggleFileEditorWordWrap`) ([#12814](https://github.com/manaflow-ai/cmux/pull/12814))
- A managed `SocketControlMode` profile key (`com.cmuxterm.app`) forces the automation socket to `cmuxOnly` or `off`, and `cmux socket-status --json` reports the effective mode ([#12955](https://github.com/manaflow-ai/cmux/pull/12955))
- `cmux config doctor` (also `check` and `validate`) checks cmux.json values against the settings schema, and invalid setting writes from the CLI or Settings leave the file unchanged ([#13146](https://github.com/manaflow-ai/cmux/pull/13146))
- The Command Palette can launch Claude Code Teams and Codex Teams in a new terminal tab when those agents are installed ([#13147](https://github.com/manaflow-ai/cmux/pull/13147))
- Headless OMP and Pi subagents appear as children of their parent session in custom sidebars ([#13161](https://github.com/manaflow-ai/cmux/pull/13161)) -- thanks @BedirT!
- `cmux docs workflows` (or `cmux docs templates`) lists the bundled workflow examples, what each creates and needs, and the commands for saved layouts ([#13189](https://github.com/manaflow-ai/cmux/pull/13189))
- Vault's Sessions sidebar has a Reload Vault button again ([#13203](https://github.com/manaflow-ai/cmux/pull/13203)) -- thanks @takuhirokosa, and thanks @mensa23 for the report!
- Settings > Terminal > Keep Local Sessions Alive lists local tmux sessions with Start and Attach actions for `cmux local-tmux` ([#13210](https://github.com/manaflow-ai/cmux/pull/13210))
- The sidebar Help menu has a Settings item ([#13211](https://github.com/manaflow-ai/cmux/pull/13211))
- Settings > Automation shows an Automation Rules card with rule counts and Edit Rules and Reload buttons ([#13223](https://github.com/manaflow-ai/cmux/pull/13223))
- Settings > Terminal > Theme has a Choose button that opens the interactive `cmux themes` picker with live preview ([#13224](https://github.com/manaflow-ai/cmux/pull/13224))
- Settings > Custom Sidebars can create a starter sidebar, install a bundled example, open the sidebars folder, and edit discovered sidebars ([#13230](https://github.com/manaflow-ai/cmux/pull/13230))
- Surface catalog reads include `stable_surface_id` and `stable_workspace_id`, so scripts can find a surface again after restore ([#13247](https://github.com/manaflow-ai/cmux/pull/13247))
- `cmux current [--json] [--limit <n>]` and Find Work in the Command Palette list your current workspaces, agents, attention and PRs, local and Cloud ([#13269](https://github.com/manaflow-ai/cmux/pull/13269), [#13274](https://github.com/manaflow-ai/cmux/pull/13274))
- `cmux ssh-tmux --name <title>` sets the local workspace title without renaming the remote tmux session ([#13287](https://github.com/manaflow-ai/cmux/pull/13287)) -- thanks @iamcobolt!
- `cmux.json` can list local config packs under `packs` (directories resolve through `cmux.pack.json`), adding their actions, commands, workspaces, and buttons; direct config still wins ([#13356](https://github.com/manaflow-ai/cmux/pull/13356))
- The terminal scrollbar shows a marker for each submitted agent prompt; click a marker to jump to that prompt in scrollback ([#13595](https://github.com/manaflow-ai/cmux/pull/13595)) -- thanks @hamaney for the report!
- Settings > Sidebar > Workspace Description Color (`sidebar.workspaceDescriptionColor`) sets the sidebar workspace description color; unset, it follows the theme ([#13597](https://github.com/manaflow-ai/cmux/pull/13597)) -- thanks @godfreyponce for the report!
- Swap With Session… in the terminal context menu and command palette lets you click another pane to swap places with; Escape cancels ([#13601](https://github.com/manaflow-ai/cmux/pull/13601)) -- thanks @moonfruit for the report!
- Custom JavaScript sidebars can show drop-target feedback while a row is dragged, via `Reorderable({ onDragChange })` ([#13841](https://github.com/manaflow-ai/cmux/pull/13841), [#14117](https://github.com/manaflow-ai/cmux/pull/14117))
- `terminal.paste` returns `delivery: delivered` or `queued`, so scripts can tell whether text reached a live terminal or was queued ([#13849](https://github.com/manaflow-ai/cmux/pull/13849)) -- thanks @chriskr7 for the report!
- After relaunch, restored zsh and Bash terminals recall their own commands first in shell history; new terminals keep global history ([#13851](https://github.com/manaflow-ai/cmux/pull/13851))
- Cmd-clicking a file path printed in a `cmux ssh` terminal downloads the remote file and opens it in cmux's preview, instead of doing nothing or opening a same-named local file ([#13866](https://github.com/manaflow-ai/cmux/pull/13866))
- Settings > Terminal > Text Editing Gestures (`terminal.textEditingGestures`, off by default) makes Cmd/Option arrows and deletes move and delete by line and word at the shell prompt ([#13921](https://github.com/manaflow-ai/cmux/pull/13921))
- Settings > Terminal > Predictive Local Echo (on by default, opt out with `terminal.predictiveLocalEcho: false`) shows characters typed over a slow remote link immediately, underlined until the remote confirms them ([#13967](https://github.com/manaflow-ai/cmux/pull/13967), [#14860](https://github.com/manaflow-ai/cmux/pull/14860), [#15217](https://github.com/manaflow-ai/cmux/pull/15217))
- `agent.hook.UserPromptSubmit` events in `cmux events` include `prompt_length`, the submitted prompt's length in characters ([#14045](https://github.com/manaflow-ai/cmux/pull/14045)) -- thanks @jtsternberg for the report!
- `app.defaultWorkspacePath` in cmux.json sets the folder Open Folder starts in, from both the File menu and the command palette ([#14455](https://github.com/manaflow-ai/cmux/pull/14455)) -- thanks @su-record for the report!
- Right-clicking a file path in a terminal offers Reveal in Finder, which selects that file in Finder ([#14697](https://github.com/manaflow-ai/cmux/pull/14697)) -- thanks @masterleopold for the report!
- Focus Last (History menu, `focusHistoryLast`, no default shortcut) jumps back to where focus just was; pressing it again toggles between the last two positions ([#14700](https://github.com/manaflow-ai/cmux/pull/14700)) -- thanks @idr4n for the report!
- Settings > App > Equalize Splits on Create (`app.equalizeSplitsOnCreate`, off by default) gives each new split equal-sized panes in that row or column ([#14703](https://github.com/manaflow-ai/cmux/pull/14703)) -- thanks @aibakun for the report!
- The command palette lists fourteen actions that were only reachable by shortcut, including Toggle Terminal Copy Mode, workspace font size, pane focus moves and Group Selected Workspaces ([#14815](https://github.com/manaflow-ai/cmux/pull/14815), [#14848](https://github.com/manaflow-ai/cmux/pull/14848))
- `cmux paste --surface <ref>` sends text from an argument or stdin as a Cmd+V paste, keeping multi-line prompts intact; `--submit` presses the agent's submit key ([#14837](https://github.com/manaflow-ai/cmux/pull/14837))
- Settings > Terminal > Password Input Indicator (`terminal.showPasswordInputIndicator`, on by default) shows a lock badge while a program reads a password with echo off; Show Typed Password Dots adds one dot per key ([#14867](https://github.com/manaflow-ai/cmux/pull/14867), [#14905](https://github.com/manaflow-ai/cmux/pull/14905))
- Claude Code agents in `cmux ssh` panes report their Claude session id to the Mac, so cmux can resume them ([#14906](https://github.com/manaflow-ai/cmux/pull/14906))
- cmux appears in Finder's Open With menu for Markdown, source code, JSON, YAML and plain text files, and opens them in its viewer without running executable scripts ([#14968](https://github.com/manaflow-ai/cmux/pull/14968)) -- thanks @Jamie-z-Jianmin for the report!
- With more tabs than fit, a mouse wheel over a pane's tab strip scrolls it sideways; trackpad scrolling is unchanged ([#14985](https://github.com/manaflow-ai/cmux/pull/14985)) -- thanks @NestDream for the report!
- cmux TUI: short aliases (`ws`, `p`, `ls`, `rm`) and tmux-style commands (`splitw`, `selectp`, `neww`, `send-keys` and more); `cmux help shorthands` lists them ([#12863](https://github.com/manaflow-ai/cmux/pull/12863))
- cmux TUI: move a tab to another workspace by dragging it onto a sidebar workspace or + new workspace, or with Move tab to workspace in its context menu ([#12864](https://github.com/manaflow-ai/cmux/pull/12864))
- cmux Cloud (beta): Links in Cloud terminals open the VM's private address in a browser pane, with a separate origin per VM and no system VPN ([#12669](https://github.com/manaflow-ai/cmux/pull/12669))
- cmux Cloud (beta): Cloud machines have an expandable Resources section showing CPU, RAM, Disk, and token usage ([#12740](https://github.com/manaflow-ai/cmux/pull/12740), [#13084](https://github.com/manaflow-ai/cmux/pull/13084))
- cmux Cloud (beta): Browser sign-in URLs opened by CLI tools inside a Cloud VM open on your Mac instead of in the VM's hidden browser ([#12741](https://github.com/manaflow-ai/cmux/pull/12741))
- cmux Cloud (beta): The Cloud panel has a team picker for switching and creating teams, which scopes Cloud; `cmux auth team list|use|create` does the same from the CLI ([#13051](https://github.com/manaflow-ai/cmux/pull/13051), [#14337](https://github.com/manaflow-ai/cmux/pull/14337))
- cmux Cloud (beta): Cloud machines can be dragged to reorder them in the Cloud sidebar, within their pinned or unpinned section, or moved from the context menu and workspace-reorder shortcuts ([#13090](https://github.com/manaflow-ai/cmux/pull/13090))
- cmux Cloud (beta): Double-clicking a Cloud machine or remote workspace row in the Cloud sidebar renames it ([#13164](https://github.com/manaflow-ai/cmux/pull/13164))
- cmux Cloud (beta): A New Display action on Cloud machines opens additional independent remote desktops, and each display shows its own connection progress and errors ([#13196](https://github.com/manaflow-ai/cmux/pull/13196))
- cmux Cloud (beta): Cloud workspace rows in the right sidebar show profile heads for the people currently viewing that workspace, with names on hover ([#13307](https://github.com/manaflow-ai/cmux/pull/13307))
- iOS (beta): Push notifications and replies sent from the iPhone are end-to-end encrypted ([#12384](https://github.com/manaflow-ai/cmux/pull/12384)) -- thanks @azooz2003-bit!
- iOS (beta): Full-screen terminal apps fit the visible area above the keyboard and toolbar; Settings > Terminal > Use Full Terminal Height restores the old sizing ([#12844](https://github.com/manaflow-ai/cmux/pull/12844)) -- thanks @azooz2003-bit!
- iOS (beta): Settings > Diagnostics > Copy Debug Information copies account, build, device, and connection details for support ([#13007](https://github.com/manaflow-ai/cmux/pull/13007))
- iOS (beta): Settings > About has a Support Information action that copies your account, install, and device IDs plus app version for support requests ([#13448](https://github.com/manaflow-ai/cmux/pull/13448)) -- thanks @azooz2003-bit!
- iOS (beta): Version 1.0.6 shows a one-time notice with the minimum Mac versions it needs, then opens the Mac pairing guide ([#14112](https://github.com/manaflow-ai/cmux/pull/14112)) -- thanks @azooz2003-bit!
- iOS (beta): Settings > Reset > Erase All Data on This Device signs out and returns the app to a fresh-install state ([#14140](https://github.com/manaflow-ai/cmux/pull/14140))
- Settings > App > Warn Before Closing Workspace (`app.warnBeforeClosingWorkspace`, on by default) turns off the "Close workspace?" prompts; pinned workspaces still ask ([#14979](https://github.com/manaflow-ai/cmux/pull/14979))
- Close confirmation dialogs for tabs, panes and workspaces have a "Don’t ask again" checkbox that turns off the warning behind that dialog; "Close pinned workspace?" still always asks ([#15052](https://github.com/manaflow-ai/cmux/pull/15052))
- `cmux.copyWorkingDirectory`, `cmux.copyProjectRoot`, and `cmux.copyScreen` built-in actions copy a terminal's working directory, its git project root, or its visible screen from a tab bar button, shortcut, or the Command Palette ([#14858](https://github.com/manaflow-ai/cmux/pull/14858))
- `cmux pr <url-or-number>` attaches, replaces, or clears a workspace's pull request link without changing app focus ([#12809](https://github.com/manaflow-ai/cmux/pull/12809))
- Actions · cmux.json lists configured actions and their placements; setting actions, presets, and `cmux config set` apply validated settings through the shared config writer ([#13232](https://github.com/manaflow-ai/cmux/pull/13232), [#14868](https://github.com/manaflow-ai/cmux/pull/14868), [#16222](https://github.com/manaflow-ai/cmux/pull/16222), [#16223](https://github.com/manaflow-ai/cmux/pull/16223))
- Setting changes can return an undo receipt that restores the previous value only while the changed setting still holds its installed value; unrelated existing config issues no longer prevent Computer Use toggles from saving ([#13254](https://github.com/manaflow-ai/cmux/pull/13254), [#14183](https://github.com/manaflow-ai/cmux/pull/14183))
- Conversations sidebar (beta): The opt-in Conversations sidebar lists live agent sessions and searchable history across providers, with provider filters and normal workspace routing for reopening sessions ([#13322](https://github.com/manaflow-ai/cmux/pull/13322))
- Import Browser Data recognizes Aside and its Chromium profiles ([#13379](https://github.com/manaflow-ai/cmux/pull/13379)) -- thanks @gurbaaz27!
- `notifications.suppressWhenAppFocused` can suppress notifications while cmux is the active app (off by default) ([#14701](https://github.com/manaflow-ai/cmux/pull/14701))
- Settings > Sidebar > Compact Agent Status (`sidebar.compactAgentStatus`, off by default) combines agent, PR, and branch state into a compact status glyph with tooltip and VoiceOver details ([#14838](https://github.com/manaflow-ai/cmux/pull/14838))
- Terminal scrollback is checkpointed, and interrupted Claude sessions can be recovered from the agent journal after a crash or through `cmux session restore`; recovery preserves account routing and avoids duplicate launches ([#14852](https://github.com/manaflow-ai/cmux/pull/14852), [#14870](https://github.com/manaflow-ai/cmux/pull/14870), [#15324](https://github.com/manaflow-ai/cmux/pull/15324), [#15375](https://github.com/manaflow-ai/cmux/pull/15375))
- Ghostty config and theme files reload when saved, including under `XDG_CONFIG_HOME`, and invalid config appears in a visible error card ([#14859](https://github.com/manaflow-ai/cmux/pull/14859), [#15191](https://github.com/manaflow-ai/cmux/pull/15191))
- `cmux restore-session --from` imports another cmux install's saved windows, and `--export` writes a portable session snapshot ([#14861](https://github.com/manaflow-ai/cmux/pull/14861))
- Settings > Sidebar offers an opt-in subtle selection highlight ([#14890](https://github.com/manaflow-ai/cmux/pull/14890))
- `cmux send --paste` sends multi-line text through bracketed paste, and large multi-line sends explain when to use it ([#14937](https://github.com/manaflow-ai/cmux/pull/14937))
- `terminal.confirmUnsafePaste` can require confirmation in a window sheet before an unsafe paste ([#14951](https://github.com/manaflow-ai/cmux/pull/14951))
- Paste Last Screenshot inserts the most recent screenshot into the terminal, with an editable shortcut that is unbound by default ([#14955](https://github.com/manaflow-ai/cmux/pull/14955))
- Settings > Appearance has preset and custom accent colors, shared by cmux chrome ([#14988](https://github.com/manaflow-ai/cmux/pull/14988), [#15510](https://github.com/manaflow-ai/cmux/pull/15510))
- Settings > Terminal has a native theme gallery with searchable previews and live theme selection ([#14996](https://github.com/manaflow-ai/cmux/pull/14996))
- Settings > Keyboard Shortcuts has Base Keymap presets for users coming from other terminals, with matching Command Palette actions ([#15003](https://github.com/manaflow-ai/cmux/pull/15003))
- `cmux import` discovers and imports terminal settings from iTerm2, Terminal, Alacritty, Kitty, WezTerm, and Warp through the shared Ghostty config writers ([#15004](https://github.com/manaflow-ai/cmux/pull/15004), [#15055](https://github.com/manaflow-ai/cmux/pull/15055))
- Settings > Terminal edits Ghostty font, size, cursor, padding, opacity, blur, Option as Alt, and scrollback options without hand-editing config ([#15005](https://github.com/manaflow-ai/cmux/pull/15005))
- Directional pane focus remembers the previously focused pane, and New Pane (Auto Layout), bound to Ctrl-Cmd-N by default, picks a split automatically ([#15125](https://github.com/manaflow-ai/cmux/pull/15125))
- Workspace auto-reordering has an Agent Activity mode that surfaces finished turns and requests for attention without reordering on every tool event ([#15216](https://github.com/manaflow-ai/cmux/pull/15216), [#15362](https://github.com/manaflow-ai/cmux/pull/15362))
- Paste as One Line in the terminal context menu removes line breaks before pasting ([#15230](https://github.com/manaflow-ai/cmux/pull/15230))
- Cloud machine lists and sidebar rows show who created each machine ([#15261](https://github.com/manaflow-ai/cmux/pull/15261), [#16001](https://github.com/manaflow-ai/cmux/pull/16001))
- `cmux agent message` delivers messages through a separate agent inbox instead of inserting them into a person's prompt draft; owned remote sessions can use it through the SSH relay ([#15279](https://github.com/manaflow-ai/cmux/pull/15279), [#15863](https://github.com/manaflow-ai/cmux/pull/15863))
- `app.tabBarVisibility` can hide a pane's tab bar when it has only one tab ([#15294](https://github.com/manaflow-ai/cmux/pull/15294))
- `cmux agent hibernate` and `wake` control an individual agent, preserving safety checks and verifying that a resumed agent came back ([#15308](https://github.com/manaflow-ai/cmux/pull/15308), [#15312](https://github.com/manaflow-ai/cmux/pull/15312))
- The web dashboard and Mac app support team invitations and member management, the dashboard has a Settings hub and in-app plan changes, and Pro teams support three members ([#15348](https://github.com/manaflow-ai/cmux/pull/15348), [#16006](https://github.com/manaflow-ai/cmux/pull/16006), [#16219](https://github.com/manaflow-ai/cmux/pull/16219), [#16265](https://github.com/manaflow-ai/cmux/pull/16265))
- Agents whose turn ends on a retryable error, such as model capacity or a dropped connection, are told to continue automatically; authentication, billing, usage-limit, and invalid-request failures stay visible for you to resolve. Turn this off in Settings > Automation > Auto-Resume Agents After Errors ([#15373](https://github.com/manaflow-ai/cmux/pull/15373))
- A bundled btop-style custom sidebar shows recent agent activity, status, and progress per workspace ([#15393](https://github.com/manaflow-ai/cmux/pull/15393))
- Opt-in `automation.canonicalAgentScratch` gives native Claude, Codex, and OpenCode sessions an owned per-session temporary directory, with ownership metadata in session listings ([#15610](https://github.com/manaflow-ai/cmux/pull/15610), [#15615](https://github.com/manaflow-ai/cmux/pull/15615))
- A Codex `/goal` resume action is clickable ([#15639](https://github.com/manaflow-ai/cmux/pull/15639))
- Agent state distinguishes pending background work from an idle completed turn, keeping those sessions protected from hibernation ([#15666](https://github.com/manaflow-ai/cmux/pull/15666))
- View > Focus TextBox Input focuses an editable text field through a configurable action ([#15730](https://github.com/manaflow-ai/cmux/pull/15730))
- Custom Sidebars has a gallery of six bundled templates with live previews and editable installed copies ([#15931](https://github.com/manaflow-ai/cmux/pull/15931))
- Cloud browser and display rows can be named and renamed ([#15999](https://github.com/manaflow-ai/cmux/pull/15999))
- Custom sidebars support a pointer cursor modifier ([#16263](https://github.com/manaflow-ai/cmux/pull/16263))
- The Cloud team menu includes Sign Out ([#16363](https://github.com/manaflow-ai/cmux/pull/16363)) -- thanks @lucasr1b!
- iOS (beta): Feed combines agent activity and notification history across paired Macs, with replies and a full-text Markdown reader ([#10218](https://github.com/manaflow-ai/cmux/pull/10218)) -- thanks @azooz2003-bit!
- iOS (beta): Direct SSH connects to computers without a paired Mac or cmux account, with host-key pinning, keys, jump hosts, SFTP, and local port forwarding ([#14149](https://github.com/manaflow-ai/cmux/pull/14149)) -- thanks @azooz2003-bit!
- iOS (beta): The On iPhone browser can load paired-Mac workspace services through the Mac ([#14301](https://github.com/manaflow-ai/cmux/pull/14301)) -- thanks @azooz2003-bit!
- iOS (beta): Connected Devices is available from the app's navigation ([#15883](https://github.com/manaflow-ai/cmux/pull/15883))
- Browser file-input uploads are available through the CLI ([#14550](https://github.com/manaflow-ai/cmux/pull/14550))

### Changed
- Cloud is available to everyone: the Cloud tab appears in Settings and the right sidebar, where you can enable Cloud Machines
- Dock is now enabled by default for new and existing users, and its former Beta Features toggle has been removed; hide or reorder it under Settings > Sidebar > Right Sidebar Tabs ([#15453](https://github.com/manaflow-ai/cmux/issues/15453), [#15456](https://github.com/manaflow-ai/cmux/pull/15456))
- Each Settings toggle and picker row shows one fixed subtitle instead of text that changes with the selected value, and localized Settings titles and Feed, Dock, and Cloud Machines labels use corrected wording ([#14883](https://github.com/manaflow-ai/cmux/pull/14883)) -- thanks @agoodkind!
- The Settings > Mobile pairing row says Open Pairing and no longer promises a Tailscale QR code, which pairing does not use ([#14817](https://github.com/manaflow-ai/cmux/pull/14817)) -- thanks @aliyansajid!
- `cmux browser snapshot` names form fields by their `<label>` text, so plain HTML form inputs are no longer nameless ([#10231](https://github.com/manaflow-ai/cmux/pull/10231)) -- thanks @thingnoy!
- `agent.resolve_delivery_target` socket responses echo the requested PID ([#11166](https://github.com/manaflow-ai/cmux/pull/11166)) -- thanks @danielraffel!
- OMP integration reads `OMP_AGENT_DIR` before `PI_CODING_AGENT_DIR`, so OMP and Pi can use separate directories ([#11483](https://github.com/manaflow-ai/cmux/pull/11483)) -- thanks @STRML!
- Persistent `cmux ssh` sessions run on cmux-tui, keeping reconnect, restore, splits, and tabs on the same remote session ([#12956](https://github.com/manaflow-ai/cmux/pull/12956))
- Settings shows one section at a time instead of one long scrolling page ([#12993](https://github.com/manaflow-ai/cmux/pull/12993)) -- thanks @agoodkind and @scarere for the reports!
- Socket and RPC requests that spell a target as `surfaceId` or another camelCase alias are rejected with an error naming the snake_case key, instead of acting on the focused terminal ([#13214](https://github.com/manaflow-ai/cmux/pull/13214)) -- thanks @jtsternberg for the report!
- The Settings sidebar groups its sections into categories such as General, Workspace, Sidebar & Dock, and Agents & Automation ([#13222](https://github.com/manaflow-ai/cmux/pull/13222))
- `cmux --help` groups commands by task, and `cmux help <topic>` shows one group ([#13233](https://github.com/manaflow-ai/cmux/pull/13233))
- Diff viewer window titles include the repository name, and the repo selector tooltip shows the repository's full path ([#13587](https://github.com/manaflow-ai/cmux/pull/13587)) -- thanks @xhqing for the report!
- `cmux last-window` and the tmux `-` window target toggle between the two most recent workspaces, like Focus Last in the History menu, instead of walking further back ([#14760](https://github.com/manaflow-ai/cmux/pull/14760))
- The first-launch welcome banner prints from shell startup instead of typing `cmux welcome`, so it no longer lands in your shell history ([#14809](https://github.com/manaflow-ai/cmux/pull/14809), [#14857](https://github.com/manaflow-ai/cmux/pull/14857))
- `cmux welcome` points to the command palette and Settings > Keyboard Shortcuts (or `cmux shortcuts`) instead of listing fixed default shortcuts ([#14810](https://github.com/manaflow-ai/cmux/pull/14810))
- `cmux set-buffer` stores text exactly as given (keeping leading spaces and trailing newlines) and reads from stdin when no text or `-` is passed ([#14836](https://github.com/manaflow-ai/cmux/pull/14836))
- Unfocused terminal panes redraw at about 30 FPS, so agents streaming into background panes cost less; scrolling an unfocused pane is also paced until it takes focus ([#14843](https://github.com/manaflow-ai/cmux/pull/14843))
- Shortcut hint pills, titlebar controls and button hover highlights appear instantly and only fade out, the pane drop-zone overlay no longer slides between zones, and canvas focus moves pan only when the target pane is off screen ([#14984](https://github.com/manaflow-ai/cmux/pull/14984))
- cmux Cloud (beta): Cmd-Y creates a new Cloud machine and Cmd-N creates a workspace on the selected Cloud machine; Cmd-Shift-Y stays New Cloud Workspace ([#12604](https://github.com/manaflow-ai/cmux/pull/12604))
- cmux Cloud (beta): Cloud terminal creation failures show in a card centered in the failed terminal, with Retry and a right-click Copy Error ([#12609](https://github.com/manaflow-ai/cmux/pull/12609))
- cmux Cloud (beta): Cloud machine pins appear immediately and are saved per account and team, Cloud tree rows are more compact, and workspace renames and deletes show right away ([#12743](https://github.com/manaflow-ai/cmux/pull/12743))
- cmux Cloud (beta): New Machine in Cloud shows the new workspace and a pending machine row right away while the machine is created ([#12919](https://github.com/manaflow-ai/cmux/pull/12919))
- cmux Cloud (beta): New Cloud terminals opened with Cmd-D or Cmd-T show `terminal` without a tab spinner ([#12979](https://github.com/manaflow-ai/cmux/pull/12979))
- cmux Cloud (beta): Cloud workspace rows in the sidebar show the machine's friendly name once, and Show Branch + Directory in Sidebar and Hide All Sidebar Details hide Cloud badges and directories too ([#13082](https://github.com/manaflow-ai/cmux/pull/13082))
- cmux Cloud (beta): In Cloud VMs, `cmux coderouter`, `cmux cr`, `coderouter` and `cr` all run the full CodeRouter CLI, including interactive `add` ([#13100](https://github.com/manaflow-ai/cmux/pull/13100))
- cmux Cloud (beta): Creating a Cloud workspace shows the new workspace with a loading pane in both sidebars right away, instead of waiting for the remote terminal ([#13152](https://github.com/manaflow-ai/cmux/pull/13152), [#13155](https://github.com/manaflow-ai/cmux/pull/13155))
- cmux Cloud (beta): New Cloud Workspace (⇧⌘Y) opens on the machine of your most recent Cloud workspace, or the first machine in the Cloud sidebar; the default machine star is removed ([#13193](https://github.com/manaflow-ai/cmux/pull/13193))
- cmux Cloud (beta): Tab and Cloud sidebar agent icons follow the detected agent instead of guessing from the tab title, and new Cloud machines connect faster after creation ([#13299](https://github.com/manaflow-ai/cmux/pull/13299))
- cmux Cloud (beta): New Cloud machines boot with their first terminal's shell already running, so the first prompt appears sooner ([#14125](https://github.com/manaflow-ai/cmux/pull/14125))
- iOS (beta): The "No workspaces yet" screen offers Retry and Set Up cmux iOS actions ([#12926](https://github.com/manaflow-ai/cmux/pull/12926)) -- thanks @azooz2003-bit!
- iOS (beta): Task Composer's Photo Library attachment accepts videos and other media, not just images ([#13441](https://github.com/manaflow-ai/cmux/pull/13441)) -- thanks @azooz2003-bit!
- iOS (beta): The pairing onboarding page shows a Mac Settings screenshot pointing to the Enable iOS pairing row ([#13457](https://github.com/manaflow-ai/cmux/pull/13457)) -- thanks @azooz2003-bit!
- iOS (beta): Retry on the empty computer picker keeps its button in place and shows progress in the Reconnecting status line, and See Docs opens in an in-app browser ([#13469](https://github.com/manaflow-ai/cmux/pull/13469)) -- thanks @azooz2003-bit!
- iOS (beta): Bursts of terminal output render in larger batches, so the terminal keeps up with fast agent output ([#13487](https://github.com/manaflow-ai/cmux/pull/13487))
- iOS (beta): The Files filter chips scroll with an edge fade, and the sort control stays fixed at the trailing edge ([#13584](https://github.com/manaflow-ai/cmux/pull/13584)) -- thanks @azooz2003-bit!
- iOS (beta): The empty workspace list hides its Retry and See Docs buttons while the app is reconnecting ([#13719](https://github.com/manaflow-ai/cmux/pull/13719)) -- thanks @azooz2003-bit!
- iOS (beta): Tapping a notification while the Mac is disconnected no longer shows a blocking "Connection unavailable" alert; it waits and retries on its own ([#13746](https://github.com/manaflow-ai/cmux/pull/13746)) -- thanks @azooz2003-bit!
- iOS (beta): The team picker shows your selection right away instead of waiting for the server ([#13762](https://github.com/manaflow-ai/cmux/pull/13762)) -- thanks @azooz2003-bit!
- iOS (beta): The computer picker remembers your selection across launches ([#13772](https://github.com/manaflow-ai/cmux/pull/13772)) -- thanks @azooz2003-bit!
- iOS (beta): Busy agent terminals send fewer screen updates (about 11 per second, slower on a congested link) while your keystrokes still echo immediately ([#14031](https://github.com/manaflow-ai/cmux/pull/14031)) -- thanks @azooz2003-bit!
- iOS (beta): Pairing onboarding shows a still photo of the Mac Mobile settings in light or dark appearance instead of a zooming animation ([#14266](https://github.com/manaflow-ai/cmux/pull/14266)) -- thanks @azooz2003-bit!
- Local port discovery and zsh watchers avoid repeatedly launching `lsof`, `ps`, and `sleep`; local port scans stop when port details are hidden ([#6032](https://github.com/manaflow-ai/cmux/pull/6032), [#10277](https://github.com/manaflow-ai/cmux/pull/10277), [#15353](https://github.com/manaflow-ai/cmux/pull/15353)) -- thanks @jsamuel1, @hyzyla!
- Sidebar notification previews strip inline Markdown formatting into readable plain text ([#12030](https://github.com/manaflow-ai/cmux/pull/12030)) -- thanks @kate-jiang!
- Mobile devices has a clearer dashboard with connection state and device cards in its own Settings section under Remote & Devices ([#13156](https://github.com/manaflow-ai/cmux/pull/13156), [#13286](https://github.com/manaflow-ai/cmux/pull/13286), [#13428](https://github.com/manaflow-ai/cmux/pull/13428), [#14772](https://github.com/manaflow-ai/cmux/pull/14772)) -- thanks @azooz2003-bit!
- Max pricing clarifies that up to 50 Cloud VMs share 64 GB RAM and 16 vCPUs ([#13159](https://github.com/manaflow-ai/cmux/pull/13159))
- Cloud Ports lists services by port and filters internal listeners; Cloud section headers use hover actions, New Machine, and plan usage without misleading resource counts or zero-cap fractions ([#13239](https://github.com/manaflow-ai/cmux/pull/13239), [#13555](https://github.com/manaflow-ai/cmux/pull/13555), [#14773](https://github.com/manaflow-ai/cmux/pull/14773), [#15180](https://github.com/manaflow-ai/cmux/pull/15180), [#16012](https://github.com/manaflow-ai/cmux/pull/16012))
- Profile and team menus use native opening animations, and the Cloud team picker opens as an anchored dropdown ([#13295](https://github.com/manaflow-ai/cmux/pull/13295), [#13311](https://github.com/manaflow-ai/cmux/pull/13311), [#15078](https://github.com/manaflow-ai/cmux/pull/15078))
- Cloud rows, pane indicators, and file headers use consistent spacing and shared chrome metrics, with more room for machine and team names ([#13306](https://github.com/manaflow-ai/cmux/pull/13306), [#14982](https://github.com/manaflow-ai/cmux/pull/14982), [#15149](https://github.com/manaflow-ai/cmux/pull/15149), [#15150](https://github.com/manaflow-ai/cmux/pull/15150), [#16004](https://github.com/manaflow-ai/cmux/pull/16004))
- Workspace todos (beta): Todo edits and mutations save immediately instead of waiting for focus loss or the autosave timer ([#13429](https://github.com/manaflow-ai/cmux/pull/13429)) -- thanks @azooz2003-bit!
- Dashboard team selection changes immediately and rolls back if the server rejects the switch ([#13570](https://github.com/manaflow-ai/cmux/pull/13570)) -- thanks @azooz2003-bit!
- Cloud API-equivalent usage estimates include GPT-6 models and their long-context pricing ([#13892](https://github.com/manaflow-ai/cmux/pull/13892))
- `new-window` accepts a name when creating a window ([#14500](https://github.com/manaflow-ai/cmux/pull/14500))
- OpenCode v2 plugins and Pi have fuller native agent integration ([#14509](https://github.com/manaflow-ai/cmux/pull/14509), [#14522](https://github.com/manaflow-ai/cmux/pull/14522))
- Team members can reach shared Cloud VMs concurrently, keep surfaces from several teams open, and lose access promptly when removed from a team ([#14818](https://github.com/manaflow-ai/cmux/pull/14818), [#15869](https://github.com/manaflow-ai/cmux/pull/15869), [#16169](https://github.com/manaflow-ai/cmux/pull/16169))
- JavaScript custom sidebars support `fixedSize` and reactive frame specifications ([#14845](https://github.com/manaflow-ai/cmux/pull/14845)) -- thanks @bquigley1!
- Renaming edits inline or in the Command Palette instead of opening an alert ([#14986](https://github.com/manaflow-ai/cmux/pull/14986))
- cmux honors macOS Differentiate Without Color, Increase Contrast, and Reduce Transparency preferences ([#14991](https://github.com/manaflow-ai/cmux/pull/14991))
- Closing a window or tab asks for confirmation when work would be lost, and close controls stay usable in narrow tabs ([#15041](https://github.com/manaflow-ai/cmux/pull/15041), [#15613](https://github.com/manaflow-ai/cmux/pull/15613), [#15957](https://github.com/manaflow-ai/cmux/pull/15957))
- `cmux ssh` opens faster, avoids typing lag, restores after relaunch, and opens splits in the focused remote location ([#15079](https://github.com/manaflow-ai/cmux/pull/15079))
- Browser Memory Saver preserves hidden page state, and browser state restores in the correct order ([#15154](https://github.com/manaflow-ai/cmux/pull/15154), [#16204](https://github.com/manaflow-ai/cmux/pull/16204))
- Deleting a Cloud machine updates the sidebar immediately and reconciles with the server result ([#15190](https://github.com/manaflow-ai/cmux/pull/15190))
- Terminal scrollbars use the macOS overlay style unless Show scroll bars is set to Always ([#15214](https://github.com/manaflow-ai/cmux/pull/15214))
- Ghostty config errors appear below the tab bar instead of covering its controls ([#15218](https://github.com/manaflow-ai/cmux/pull/15218))
- Claude sessions stopped by an API error show their failure instead of remaining Running ([#15232](https://github.com/manaflow-ai/cmux/pull/15232))
- Focused-pane notifications remain silent unless enabled, and a pending banner becomes quiet once its pane is focused ([#15233](https://github.com/manaflow-ai/cmux/pull/15233), [#15357](https://github.com/manaflow-ai/cmux/pull/15357))
- Cloud machine and CLI tree failures explain sleeping or unavailable machines instead of showing a generic connection error ([#15236](https://github.com/manaflow-ai/cmux/pull/15236), [#15895](https://github.com/manaflow-ai/cmux/pull/15895), [#16003](https://github.com/manaflow-ai/cmux/pull/16003), [#16149](https://github.com/manaflow-ai/cmux/pull/16149))
- Agent- and script-opened workspaces and panes stay in the background ([#15281](https://github.com/manaflow-ai/cmux/pull/15281))
- CodeRouter holds and retries capacity failures on the requested model instead of failing immediately ([#15310](https://github.com/manaflow-ai/cmux/pull/15310))
- Splits refuse layouts that would leave a pane below its minimum size, including after sidebar pane changes ([#15392](https://github.com/manaflow-ai/cmux/pull/15392), [#15422](https://github.com/manaflow-ai/cmux/pull/15422))
- In-app dialogs use the Ghostty theme's colors ([#15515](https://github.com/manaflow-ai/cmux/pull/15515))
- The diff viewer tracks viewed files, filters files, collapses generated and large diffs, and loads syntax grammars only when needed ([#15536](https://github.com/manaflow-ai/cmux/pull/15536), [#15576](https://github.com/manaflow-ai/cmux/pull/15576))
- Making this Mac discoverable requires an explicit confirmation ([#15677](https://github.com/manaflow-ai/cmux/pull/15677))
- On macOS 26, holding Cmd shows Liquid Glass shortcut hints ([#15821](https://github.com/manaflow-ai/cmux/pull/15821))
- The workspace close button is exposed to accessibility tools ([#15965](https://github.com/manaflow-ai/cmux/pull/15965)) -- thanks @soyeladice-svg!
- iOS (beta): Pinned group members stay above unpinned workspace rows ([#16104](https://github.com/manaflow-ai/cmux/pull/16104)) -- thanks @azooz2003-bit!
- iOS (beta): The terminal arrow pad has an accessible label and explains that directional drags send arrow keys ([#10685](https://github.com/manaflow-ai/cmux/pull/10685))
- iOS (beta): Read notifications clear when the app returns to the foreground ([#14725](https://github.com/manaflow-ai/cmux/pull/14725)) -- thanks @azooz2003-bit!
- iOS (beta): Adding a computer leaves the active Mac connection undisturbed ([#15102](https://github.com/manaflow-ai/cmux/pull/15102)) -- thanks @azooz2003-bit!
- iOS (beta): Task Composer prefetches and remembers picker choices ([#15797](https://github.com/manaflow-ai/cmux/pull/15797)) -- thanks @azooz2003-bit!
- Settings > Members shows a plain member list with progress on the row being changed ([#15806](https://github.com/manaflow-ai/cmux/pull/15806))

### Fixed
- VoiceOver no longer reads a symbol name such as "gearshape" or "Mostly Cloudy" before each Settings sidebar entry ([#14989](https://github.com/manaflow-ai/cmux/pull/14989))
- VoiceOver now names the browser toolbar's Back, Forward, Reload/Stop, Developer Tools, Profile, and Theme buttons and the notification clear buttons, no longer reads internal command ids on command palette rows, and the Xcode project panel's reload, dismiss, picker, and status text is localized ([#14926](https://github.com/manaflow-ai/cmux/pull/14926)).
- The Settings notification sound preview button has a tooltip and VoiceOver label, and German, French, Spanish, Arabic, Korean, and Chinese menus and buttons no longer show the wrong sense of Clear, Open, Back, Refresh, Preview, Rename, Stop, or Fork (for example German "Klar" instead of "Löschen", or Spanish "Abierto" instead of "Abrir") ([#14983](https://github.com/manaflow-ai/cmux/pull/14983)).
- In canvas mode, panes an agent or the CLI creates no longer scroll the canvas away from what you're watching, socket canvas commands apply without animation, and canvas pans and the overview toggle respect Reduce Motion ([#14939](https://github.com/manaflow-ai/cmux/pull/14939))
- Hovering a command palette or session index row no longer looks as strong as (or erases) the selection; terminal and browser find fields show a focus stroke; group header unread badges follow the Notification Badge color; and the feed's Deny and Allow Once buttons stay visible in both light and dark mode ([#14941](https://github.com/manaflow-ai/cmux/pull/14941)).
- Hovering a sidebar workspace swaps its unread badge for the close button in the same frame, feed selection with j/k no longer eases between rows, clearing a notification closes the gap at once, and holding Command no longer animates unrelated right sidebar changes ([#14927](https://github.com/manaflow-ai/cmux/pull/14927)).
- In a split, a pane you switch to no longer shows a dimmed frame before it brightens; the unfocused-pane dim now changes in the same frame as focus ([#14892](https://github.com/manaflow-ai/cmux/pull/14892)).
- Clicking a sidebar workspace keeps its highlight steady while the selection lands, instead of flickering off when the pointer moves away, and rapid clicks never show two rows selected ([#14871](https://github.com/manaflow-ai/cmux/pull/14871)).
- Closing a workspace no longer briefly flashes the close (X) button on every sidebar row, and the X no longer appears on the row that slides under a context menu's old position ([#14826](https://github.com/manaflow-ai/cmux/pull/14826)).
- Closing or creating a workspace no longer rebuilds every sidebar row, so a rename, checklist edit, or popover open on another row survives it ([#14866](https://github.com/manaflow-ai/cmux/pull/14866)).
- In pane tab bars, the tab that slides under the pointer after a close shows its hover and close button without moving the mouse, and VoiceOver can close any tab with a Close Tab action ([manaflow-ai/bonsplit#253](https://github.com/manaflow-ai/bonsplit/pull/253), [#14885](https://github.com/manaflow-ai/cmux/pull/14885)).
- Context-menu submenus built with `Menu` in custom sidebars appear instead of being dropped ([#14808](https://github.com/manaflow-ai/cmux/pull/14808)) -- thanks @aliyansajid!
- Closing the last workspace no longer unfolds a collapsed sidebar group above it ([#10169](https://github.com/manaflow-ai/cmux/pull/10169)) -- thanks @AvoChang!
- The focused pane border follows a zoomed terminal or browser pane instead of remaining at its pre-zoom split size, including when window chrome changes the overlay reference coordinates ([#14646](https://github.com/manaflow-ai/cmux/pull/14646)) -- thanks @classicluna!
- Reopening an agent pane no longer tries to resume through the pane's shell (for example `bash --resume <id>`) when the captured launch command was the shell bootstrap ([#5848](https://github.com/manaflow-ai/cmux/pull/5848)) -- thanks @STRML!
- Edits to a symlinked `~/.config/cmux/cmux.json` apply on reload instead of needing an app restart ([#8562](https://github.com/manaflow-ai/cmux/pull/8562)) -- thanks @lucidash!
- `cmux ssh-tmux <host> --new-window` works in release builds instead of failing with `method_not_found` ([#8608](https://github.com/manaflow-ai/cmux/pull/8608)) -- thanks @thejiajun!
- Agent hook commands no longer leave idle cmux app processes running when CLI forwarding loops back to the app binary ([#8788](https://github.com/manaflow-ai/cmux/pull/8788)) -- thanks @kunsanglee!
- Signing in with a YubiKey or other hardware security key in the browser no longer crashes cmux when the key returns no user handle ([#9060](https://github.com/manaflow-ai/cmux/pull/9060)) -- thanks @marius-jacobs!
- The Files pane shows files added or removed inside an expanded folder, keeping expanded folders and the selection ([#9589](https://github.com/manaflow-ai/cmux/pull/9589)) -- thanks @jiancui-research!
- Remote PTY sessions report `TERM_PROGRAM=ghostty` and `COLORTERM=truecolor` instead of inheriting the remote host's terminal identity ([#9610](https://github.com/manaflow-ai/cmux/pull/9610)) -- thanks @hdimer!
- cmux no longer crashes when a `cmux` command (for example from a shell rc file) arrives while the previous session is still restoring at launch ([#9627](https://github.com/manaflow-ai/cmux/pull/9627)) -- thanks @hdimer, and thanks @bondijois for the report!
- Double-clicking the empty sidebar area runs your `ui.newWorkspace.action`, like the `+` button and File > New Workspace ([#10248](https://github.com/manaflow-ai/cmux/pull/10248)) -- thanks @smoreg, and thanks @CarlRodabaugh for the report!
- A finished Claude subagent no longer marks the pane as needing input while the main agent is still working ([#10343](https://github.com/manaflow-ai/cmux/pull/10343)) -- thanks @smoreg, and thanks @Daniel-Brestoiu for the report!
- Agent spinner titles keep animating in the tab without waking the sidebar and titlebar on every frame ([#10351](https://github.com/manaflow-ai/cmux/pull/10351)) -- thanks @STRML!
- Shell prompts keep a block cursor instead of switching to a bar cursor after each command ([#10670](https://github.com/manaflow-ai/cmux/pull/10670)) -- thanks @sabinm677 for the report!
- `cmux --json list-panes` and `list-pane-surfaces` include pane and surface UUIDs alongside refs, fixing oh-my-claudecode worker pane splits ([#10674](https://github.com/manaflow-ai/cmux/pull/10674)) -- thanks @basselalsayed for the report!
- A terminal editor such as `nvim` set as the preferred editor no longer leaves hidden editor processes running; cmux opens the file with the system default app instead ([#10681](https://github.com/manaflow-ai/cmux/pull/10681)) -- thanks @josonchou for the report!
- `cmux events` run from outside cmux shows a clear access-denied message instead of a JSON parse error ([#10712](https://github.com/manaflow-ai/cmux/pull/10712)) -- thanks @taiseii for the report!
- Remote tmux (beta): `cmux ssh-tmux` mirrored splits keep pane titles set in tmux (for example with `select-pane -T`) instead of showing only the window name and index ([#10714](https://github.com/manaflow-ai/cmux/pull/10714))
- The native resize cursor appears at the main window's edges instead of being covered by the terminal cursor ([#10835](https://github.com/manaflow-ai/cmux/pull/10835)) -- thanks @ctopherwilliams for the report!
- The sidebar edge, tab bar underline, and pane borders are visible in light mode ([#10967](https://github.com/manaflow-ai/cmux/pull/10967)) -- thanks @lrytz!
- Shell PR and git watchers exit when their pane closes even after macOS reuses the shell's PID, so they no longer pile up and spawn many `gh` processes ([#11035](https://github.com/manaflow-ai/cmux/pull/11035)) -- thanks @geonguk for the report!
- Remote tmux (beta): A mirrored tmux window with one pane no longer shows a second tab bar repeating the workspace tab above it ([#11248](https://github.com/manaflow-ai/cmux/pull/11248)) -- thanks @ejc3!
- A failed file upload to a remote host shows a notification with the reason instead of only beeping ([#11476](https://github.com/manaflow-ai/cmux/pull/11476)) -- thanks @ejc3!
- `terminal.uploadCommands` rules match on the ssh `HostName` for hosts reached through a ProxyCommand or jump host ([#11477](https://github.com/manaflow-ai/cmux/pull/11477)) -- thanks @ejc3!
- Windows no longer end up off-screen or smaller than the display after display changes, and zoomed windows stay zoomed after a titlebar click ([#12053](https://github.com/manaflow-ai/cmux/pull/12053)) -- thanks @aparente for the report!
- Ghostty's `split-divider-color` (including named colors like `orange`) sets the pane divider color, unless a cmux pane border color is set ([#12066](https://github.com/manaflow-ai/cmux/pull/12066)) -- thanks @wooters for the report!
- Custom upload commands and notification hooks no longer stall until their own timeouts because of signals blocked in cmux ([#12383](https://github.com/manaflow-ai/cmux/pull/12383)) -- thanks @ejc3!
- `goto_split` left and right move to the adjacent column in nested layouts instead of skipping to the far pane ([#12397](https://github.com/manaflow-ai/cmux/pull/12397)) -- thanks @brodynies, and thanks @geodimm for the report!
- `goto_split` at the edge of the layout reports that focus did not move, matching Ghostty ([#12401](https://github.com/manaflow-ai/cmux/pull/12401)) -- thanks @brodynies, and thanks @geodimm for the report!
- Trackpad scrolling and system-wide multi-finger gestures stay responsive with many workspaces open ([#12607](https://github.com/manaflow-ai/cmux/pull/12607))
- cmux no longer crashes when a session snapshot reads text from a terminal that just closed ([#12623](https://github.com/manaflow-ai/cmux/pull/12623)) -- thanks @ejc3!
- The Computer Use cursor follows pane divider drags instead of jumping to the end when released ([#12665](https://github.com/manaflow-ai/cmux/pull/12665))
- Relay connections trust certificate authorities in the macOS System keychain (enterprise TLS), and Settings shows the certificate error when trust fails ([#12723](https://github.com/manaflow-ai/cmux/pull/12723))
- Resizing or splitting terminals no longer hangs cmux in nested geometry updates ([#12725](https://github.com/manaflow-ai/cmux/pull/12725))
- A cancelled or timed-out paste no longer lets a clipboard write run while the paste is still reading the clipboard ([#12727](https://github.com/manaflow-ai/cmux/pull/12727))
- Workspace todos (beta): Checklist remove buttons show an X instead of a solid gray dot, and appear when a row is already under the pointer ([#12783](https://github.com/manaflow-ai/cmux/pull/12783)) -- thanks @azooz2003-bit!
- Copy Mode scrolls scrollback with the wheel and Page Up/Page Down in programs that use mouse reporting or the alternate screen ([#12817](https://github.com/manaflow-ai/cmux/pull/12817))
- Quitting cmux waits for Codex to exit, so restored Codex sessions no longer open read-only ([#12822](https://github.com/manaflow-ai/cmux/pull/12822))
- Korean filenames with decomposed Hangul render correctly with fonts like D2Coding instead of showing unrelated symbols ([#12826](https://github.com/manaflow-ai/cmux/pull/12826)) -- thanks @bigtruth for the report!
- tmux-compatible commands such as `display-message -t` and Claude Code teammate `split-window` no longer fail with `rate_limited` ([#12832](https://github.com/manaflow-ai/cmux/pull/12832)) -- thanks @jonahscohen for the report!
- Creating and closing many workspaces no longer grows sidebar memory, and browser discovery and file watching no longer block the main thread ([#12834](https://github.com/manaflow-ai/cmux/pull/12834))
- Closing a tab in a zoomed pane keeps the pane zoomed when it has other tabs ([#12853](https://github.com/manaflow-ai/cmux/pull/12853)) -- thanks @kugesh-Rajasekaran!
- Pi extensions that wake an idle agent show its running status and completion notification, including after Pi reloads ([#12861](https://github.com/manaflow-ai/cmux/pull/12861)) -- thanks @jayjanssen!
- Minimal Mode sidebar and titlebar no longer break when an overlay appears ([#12929](https://github.com/manaflow-ai/cmux/pull/12929)) -- thanks @jaeyongjaykim for the report!
- cmux no longer keeps the macOS `lsd` process at high CPU, even when cmux is not running ([#12990](https://github.com/manaflow-ai/cmux/pull/12990)) -- thanks @Bug-Proof for the report!
- The Hermes gateway works when the venv Python is a symlink (uv or Homebrew installs) ([#12996](https://github.com/manaflow-ai/cmux/pull/12996)) -- thanks @tizerluo for the report!
- Option dead keys (for example Option-E on a US layout) compose accented characters in the terminal ([#12997](https://github.com/manaflow-ai/cmux/pull/12997)) -- thanks @imTHAI for the report!
- Reloading a page after a failed form submission resends the original request instead of turning it into a GET ([#13003](https://github.com/manaflow-ai/cmux/pull/13003))
- Very long or multiline automatic terminal titles are trimmed to 256 characters, keeping saved sessions small ([#13009](https://github.com/manaflow-ai/cmux/pull/13009))
- On Command-swapped layouts such as Dvorak - QWERTY ⌘, Cmd-C with no selection no longer types a stray character and Cmd-I is no longer swallowed ([#13015](https://github.com/manaflow-ai/cmux/pull/13015)) -- thanks @aliyansajid, and thanks @jimmy623 for the report!
- With the browser disabled in Settings, the Dock's New Browser button and File > New Browser Workspace are hidden ([#13023](https://github.com/manaflow-ai/cmux/pull/13023)) -- thanks @aliyansajid, and thanks @hemingtsai for the report!
- Computer Use no longer stays blocked on "onboarding is still in progress" after permissions are granted, and Settings offers Finish Setup to complete it ([#13055](https://github.com/manaflow-ai/cmux/pull/13055), [#13599](https://github.com/manaflow-ai/cmux/pull/13599)) -- thanks @jdereg for the report!
- The Codex monitor helper no longer grows in memory as a long session's transcript updates ([#13057](https://github.com/manaflow-ai/cmux/pull/13057), [#13606](https://github.com/manaflow-ai/cmux/pull/13606)) -- thanks @napaholic for the report!
- Plain-text paste into a terminal no longer takes over a second on a fresh clipboard ([#13110](https://github.com/manaflow-ai/cmux/pull/13110)) -- thanks @ChenYunerer and @stormjing for the reports!
- SSH retry notices read correctly in every language, including immediate retries, and SSH connection sharing respects your OpenSSH config defaults ([#13190](https://github.com/manaflow-ai/cmux/pull/13190))
- Changing a setting from Settings or `cmux-settings` keeps the comments, ordering and formatting in your cmux.json ([#13218](https://github.com/manaflow-ai/cmux/pull/13218))
- The Resume Commands menu no longer offers to override a Dock terminal whose resume command an agent manages ([#13219](https://github.com/manaflow-ai/cmux/pull/13219))
- With several windows open, the sidebar's new workspace button creates the workspace in its own window ([#13228](https://github.com/manaflow-ai/cmux/pull/13228))
- The control socket recovers when its socket file is deleted or replaced while starting up ([#13229](https://github.com/manaflow-ai/cmux/pull/13229))
- `cmux --json ping`, `capabilities` and `list-workspaces` work again from an SSH or Mosh session through the relay ([#13237](https://github.com/manaflow-ai/cmux/pull/13237)) -- thanks @poof86 for the report!
- `cmux-settings validate` in the bundled skill accepts every supported setting path, such as `sidebar.showPorts` ([#13250](https://github.com/manaflow-ai/cmux/pull/13250))
- Grok hooks run again when cmux socket environment variables are not set ([#13271](https://github.com/manaflow-ai/cmux/pull/13271))
- Browser automation commands no longer time out waiting for a page that already loaded after the web view is rebuilt or its content process restarts ([#13288](https://github.com/manaflow-ai/cmux/pull/13288))
- cmux no longer crashes when a control socket connection closes while it is being read or written ([#13292](https://github.com/manaflow-ai/cmux/pull/13292)) -- thanks @attrip for the report!
- Running `open` inside a cmux terminal with a multibyte argument, such as a Japanese filename, no longer crashes with a segmentation fault ([#13301](https://github.com/manaflow-ai/cmux/pull/13301)) -- thanks @aerosmooth!
- Mouse clicks in browser panes work again, including after a Finder drag ends over the pane ([#13376](https://github.com/manaflow-ai/cmux/pull/13376))
- Splitting a pane no longer briefly shows the source terminal's content under the new pane's tab bar ([#13404](https://github.com/manaflow-ai/cmux/pull/13404))
- Local panes running a noninteractive `ssh -T` helper are no longer treated as remote SSH panes for image transfer ([#13509](https://github.com/manaflow-ai/cmux/pull/13509)) -- thanks @cameronsjo for the report!
- A window resized by an accessibility tool or window manager no longer snaps back to its zoomed size when you switch back to cmux ([#13574](https://github.com/manaflow-ai/cmux/pull/13574)) -- thanks @artisticmedic for the report!
- Backspace during Japanese IME conversion deletes only the requested character instead of the whole composition ([#13581](https://github.com/manaflow-ai/cmux/pull/13581)) -- thanks @ShotaNagafuchi for the report!
- Exiting the last terminal with `exit` or Ctrl-D honors the quit confirmation setting, including "Don't warn again" ([#13583](https://github.com/manaflow-ai/cmux/pull/13583)) -- thanks @mykelscappin for the report!
- After `/clear`, a Claude session shows as idle instead of running until you submit the next prompt ([#13586](https://github.com/manaflow-ai/cmux/pull/13586)) -- thanks @ddarbyson for the report!
- Turning off the Claude Code integration setting also stops cmux from wrapping the `claude` command in new terminals ([#13590](https://github.com/manaflow-ai/cmux/pull/13590)) -- thanks @gorosun for the report!
- An empty Dock pane no longer breaks Claude Teams pane discovery through the tmux shim ([#13604](https://github.com/manaflow-ai/cmux/pull/13604)) -- thanks @Idan-Or for the report!
- The tmux shim expands short format aliases such as `#S`, `#I`, `#P` and `#W`, in local and SSH sessions ([#13608](https://github.com/manaflow-ai/cmux/pull/13608)) -- thanks @hohoShin and @hongmono for the reports!
- cmux no longer crashes on Intel Macs shortly after waking from sleep ([#13611](https://github.com/manaflow-ai/cmux/pull/13611))
- A short ref such as `surface:7` saved before an app restart fails as unknown instead of targeting a different terminal ([#13633](https://github.com/manaflow-ai/cmux/pull/13633))
- Codex hooks no longer create a stray `~/.cmuxterm` folder inside the project directory ([#13635](https://github.com/manaflow-ai/cmux/pull/13635)) -- thanks @bobguo for the report!
- Moving the anchor workspace of a pinned sidebar group no longer crashes cmux ([#13688](https://github.com/manaflow-ai/cmux/pull/13688))
- `surface.resume.set` from the socket or CLI no longer hangs the socket behind an approval dialog; its reply includes `approval_required` ([#13704](https://github.com/manaflow-ai/cmux/pull/13704))
- `workspace.prompt.submitted` events report the full prompt length in `message_length` instead of capping it at 240 ([#13728](https://github.com/manaflow-ai/cmux/pull/13728)) -- thanks @jtsternberg for the report!
- Gatekeeper no longer asks to open "cmux Computer Use" again after each cmux update, Homebrew upgrade, or quarantined download ([#13819](https://github.com/manaflow-ai/cmux/pull/13819), [#13602](https://github.com/manaflow-ai/cmux/pull/13602)) -- thanks @ptntp for the report!
- Claude Code subcommands run in a cmux terminal reach Claude unchanged instead of starting a session with the command as the prompt, including commands added in newer Claude releases ([#13826](https://github.com/manaflow-ai/cmux/pull/13826)) -- thanks @mtnjwr for the report!
- Workspace auto-naming with OMP generates titles again instead of failing on Pi-only flags ([#13840](https://github.com/manaflow-ai/cmux/pull/13840)) -- thanks @enterprisetrapper for the report!
- `cmux reorder-workspace` with an unknown `--before`, `--after`, or `--workspace` ref fails with an error naming that ref, instead of "Specify exactly one target" or naming the wrong workspace ([#13843](https://github.com/manaflow-ai/cmux/pull/13843), [#13961](https://github.com/manaflow-ai/cmux/pull/13961), [#13964](https://github.com/manaflow-ai/cmux/pull/13964))
- cmux no longer quits unrelated helper apps (such as Expo's) that register under cmux's bundle identifier ([#13845](https://github.com/manaflow-ai/cmux/pull/13845)) -- thanks @alechemy for the report!
- `cmux events --reconnect` no longer exits with "Failed to configure socket receive timeout" when replaying a backlog of events ([#13888](https://github.com/manaflow-ai/cmux/pull/13888)) -- thanks @LuckVd, and thanks @sebikoux for the report!
- Restoring a Codex session no longer types a `printf` notice into a shell that is not ready yet, and keeps the saved conversation when the ownership check times out ([#13891](https://github.com/manaflow-ai/cmux/pull/13891))
- `CMUX_SSH_RECONNECT_LIMIT` values above 20 (up to 86400) are honored for SSH terminals, and an unusable value prints a warning naming the fallback ([#13959](https://github.com/manaflow-ai/cmux/pull/13959))
- A terminal pane focused while its shell is still starting comes up focused instead of waiting for a keystroke or window switch ([#13968](https://github.com/manaflow-ai/cmux/pull/13968))
- The Computer Use helper no longer shows a Finder alert every few seconds when it fails to launch in the background ([#14028](https://github.com/manaflow-ai/cmux/pull/14028)) -- thanks @azooz2003-bit!
- Switching to a connected `cmux ssh` workspace no longer stalls on a redundant terminal refresh when its screen is already drawn ([#14044](https://github.com/manaflow-ai/cmux/pull/14044))
- Changing a setting or resizing a pane no longer re-renders the whole window and sidebar, reducing lag ([#14058](https://github.com/manaflow-ai/cmux/pull/14058))
- Terminals no longer flicker when a display is connected or disconnected ([#14116](https://github.com/manaflow-ai/cmux/pull/14116))
- Cmd-V paste is fast again when copied text also carries HTML or RTF formatting ([#14121](https://github.com/manaflow-ai/cmux/pull/14121))
- cmux no longer hangs in a layout loop when displays are reconfigured ([#14122](https://github.com/manaflow-ai/cmux/pull/14122))
- Remote tmux (beta): Native tmux mirrors report the pane's real foreground and background colors, so apps that query terminal colors no longer see black on black ([#14175](https://github.com/manaflow-ai/cmux/pull/14175)) -- thanks @ArtixZ!
- With Settings > App > Dock Badge on, the unread count shows on the Dock icon once you enable Badge application icon for cmux in System Settings > Notifications ([#14242](https://github.com/manaflow-ai/cmux/pull/14242)) -- thanks @sergeykaplich, and thanks @gilsiun and @tuzisang for the reports!
- A terminal no longer takes keyboard focus while it is hidden or zero-sized; focus is applied once it becomes visible ([#14276](https://github.com/manaflow-ai/cmux/pull/14276))
- Clicking a custom sidebar tab that targets a surface in another workspace focuses it on the first click instead of the second ([#14284](https://github.com/manaflow-ai/cmux/pull/14284)) -- thanks @matheusslg for the report!
- `cmux restore codex <session>` no longer fails when the Codex session database is briefly unreadable ([#14291](https://github.com/manaflow-ai/cmux/pull/14291))
- Dragging a split or Dock divider no longer resizes terminals as if no drag were happening when another window handled the previous event ([#14355](https://github.com/manaflow-ai/cmux/pull/14355))
- Updating the Computer Use helper from a read-only app location no longer fills the disk with repeated helper copies ([#14371](https://github.com/manaflow-ai/cmux/pull/14371)) -- thanks @levonk for the report!
- A URL in a workspace description no longer crashes cmux when an accessibility client such as VoiceOver reads the sidebar ([#14382](https://github.com/manaflow-ai/cmux/pull/14382)) -- thanks @yann-lauwers for the report!
- The "Hold Shift to open as split" hint no longer stays on screen after a file drag ends or its window loses focus ([#14384](https://github.com/manaflow-ai/cmux/pull/14384))
- A deferred agent restore resumes once the old agent process exits instead of leaving a plain shell ([#14392](https://github.com/manaflow-ai/cmux/pull/14392))
- Concurrent workspace-create requests from the iOS app can no longer crash cmux ([#14395](https://github.com/manaflow-ai/cmux/pull/14395))
- Claude sessions started through a routed launcher's proxy resume through that proxy again when a workspace is restored ([#14412](https://github.com/manaflow-ai/cmux/pull/14412)) -- thanks @danielraffel!
- Installing cmux from the Homebrew tap no longer prints a deprecation warning about `depends_on macos` ([#14424](https://github.com/manaflow-ai/cmux/pull/14424)) -- thanks @jacula for the report!
- `cmux ssh` sessions see your own `ZDOTDIR`, so zsh setups like zimfw and oh-my-zsh load your prompt and stop reinstalling modules on every connect ([#14441](https://github.com/manaflow-ai/cmux/pull/14441)) -- thanks @nguyenlc1993 for the report!
- Pasting text that contains a few separate question marks, like two questions or two URLs with query strings, takes the fast plain-text path again ([#14442](https://github.com/manaflow-ai/cmux/pull/14442)) -- thanks @thehaffk for the report!
- Ctrl-clicking a row in the Files sidebar no longer crashes cmux ([#14451](https://github.com/manaflow-ai/cmux/pull/14451)) -- thanks @atsukanrock for the report!
- Edit > Copy and Cmd+C work again on agent TUI panes like Claude Code and Codex when text is selected ([#14557](https://github.com/manaflow-ai/cmux/pull/14557))
- Korean characters drawn from a fallback font no longer show extra spacing between them ([#14653](https://github.com/manaflow-ai/cmux/pull/14653)) -- thanks @itsinseong for the report!
- The tmux compatibility shim accepts a whole command in one argument, so Claude Code agent teammate spawns no longer fail with "Could not determine current tmux pane/window" ([#14670](https://github.com/manaflow-ai/cmux/pull/14670)) -- thanks @Y72253 for the report!
- `surface.read_text` and `read_screen` work on a terminal in a background workspace that has never been shown, instead of failing ([#14673](https://github.com/manaflow-ai/cmux/pull/14673)) -- thanks @EtanHey for the report!
- `cmux close-surface` reports the ref of the surface it closed instead of a new, unknown ref ([#14698](https://github.com/manaflow-ai/cmux/pull/14698))
- Closing a surface whose tab mapping was lost no longer closes a different tab; `surface.close` returns an error instead ([#14704](https://github.com/manaflow-ai/cmux/pull/14704))
- `cmux close-surface` with a blank `--workspace` or `--window` fails with an error instead of closing the focused surface ([#14706](https://github.com/manaflow-ai/cmux/pull/14706))
- The Cancel button in close-tab, close-workspace and Dock split confirmation dialogs is translated in all supported languages ([#14780](https://github.com/manaflow-ai/cmux/pull/14780))
- opencode notifications target the pane the agent runs in instead of falling back to the focused pane ([#14781](https://github.com/manaflow-ai/cmux/pull/14781))
- Session autosave no longer hangs the app when a terminal renderer is stuck ([#14784](https://github.com/manaflow-ai/cmux/pull/14784))
- A very deep chain of child processes no longer crashes cmux while it builds the process tree ([#14785](https://github.com/manaflow-ai/cmux/pull/14785))
- Typing Japanese or other IME input at the end of the text box no longer crashes cmux ([#14786](https://github.com/manaflow-ai/cmux/pull/14786))
- A deeply nested split layout no longer crashes cmux during session autosave ([#14787](https://github.com/manaflow-ai/cmux/pull/14787))
- Restoring a session that holds only empty windows (for example after a power loss) no longer wedges WindowServer; those windows are dropped ([#14788](https://github.com/manaflow-ai/cmux/pull/14788))
- The fork conversation option no longer drops out right after cmux checks a freshly installed or updated agent executable ([#14799](https://github.com/manaflow-ai/cmux/pull/14799))
- `cmux hooks opencode install` no longer escapes `/` in `opencode.json`, so `{file:./AGENTS.md}` references keep loading, and a config it already broke is repaired on the next install ([#14805](https://github.com/manaflow-ai/cmux/pull/14805)) -- thanks @praxstack for the report!
- With the native Claude Code install, cmux no longer leaks its injected `NODE_OPTIONS` to programs Claude starts, which could crash-loop sandboxed apps ([#14812](https://github.com/manaflow-ai/cmux/pull/14812)) -- thanks @aliyansajid, and thanks @kensenzhao for the report!
- Node tools started from a long-running Claude session no longer fail with `MODULE_NOT_FOUND` after macOS purges the temp directory, locally and over `cmux ssh` ([#14814](https://github.com/manaflow-ai/cmux/pull/14814), [#14851](https://github.com/manaflow-ai/cmux/pull/14851)) -- thanks @dmsdc-ai for the report!
- `automation.codexIntegration` in cmux.json turns Codex hooks on or off, and `cmux config validate` accepts several keys cmux already reads ([#14816](https://github.com/manaflow-ai/cmux/pull/14816))
- Two quick restarts after a crash no longer wipe the saved layout; cmux keeps recent session snapshots and holds back a poorer early save ([#14824](https://github.com/manaflow-ai/cmux/pull/14824))
- With several agent sessions running, cmux uses less idle CPU writing its event log ([#14828](https://github.com/manaflow-ai/cmux/pull/14828), [#14829](https://github.com/manaflow-ai/cmux/pull/14829))
- An open sidebar checklist popover no longer disappears when its workspace row is moved or redrawn ([#14830](https://github.com/manaflow-ai/cmux/pull/14830), [#14895](https://github.com/manaflow-ai/cmux/pull/14895))
- Launching another cmux bundle with the same bundle id no longer force-quits the running cmux; it activates the running app instead ([#14831](https://github.com/manaflow-ai/cmux/pull/14831))
- Sidebar agent spinners animate at their own step rate and stop while hidden, so they no longer keep WindowServer busy at full display refresh ([#14832](https://github.com/manaflow-ai/cmux/pull/14832))
- Shell prompts in cmux zsh, bash and fish no longer spawn tmux on every command when tmux is installed but no server is running ([#14833](https://github.com/manaflow-ai/cmux/pull/14833))
- Codex launched through cmux starts faster, since the wrapper checks the Computer Use helper path with one process instead of dozens ([#14835](https://github.com/manaflow-ai/cmux/pull/14835))
- With the app set to Light and a dark terminal theme, a separate left sidebar draws dark text on its light background instead of white ([#14841](https://github.com/manaflow-ai/cmux/pull/14841)) -- thanks @stoptypingnow!
- New terminals open faster: shell integration no longer spawns processes for disabled git and PR watching before and between prompts ([#14847](https://github.com/manaflow-ai/cmux/pull/14847))
- The menu bar Global Search palette opens reliably, even when the menu bar is full or hidden or a previous close never finished ([#14881](https://github.com/manaflow-ai/cmux/pull/14881))
- `cmux omo` resolves relative file references in your OpenCode config, such as `{file:./prompts/chief.md}`, without loading agents or commands twice ([#14935](https://github.com/manaflow-ai/cmux/pull/14935)) -- thanks @aliyansajid!
- Settings panes open at their top, section clicks no longer land partway down, and the App pane no longer grows after a search hit scrolls to it ([#14950](https://github.com/manaflow-ai/cmux/pull/14950))
- Agent sessions keep their resume bindings across an update relaunch and other background saves, so they resume afterwards ([#14971](https://github.com/manaflow-ai/cmux/pull/14971))
- The Files sidebar in SSH workspaces lists and opens files with non-ASCII names, such as Japanese or accented names, on Linux hosts ([#14978](https://github.com/manaflow-ai/cmux/pull/14978)) -- thanks @hiromasa-hayashi for the report!
- Agent turns in repositories with huge untracked trees no longer make cmux hang, and `cmux diff --last-turn` stays bounded ([#14980](https://github.com/manaflow-ai/cmux/pull/14980)) -- thanks @Crosery for the report!
- Remote tmux (beta): Files dropped onto a remote tmux mirror pane upload to that pane instead of being rejected ([#14981](https://github.com/manaflow-ai/cmux/pull/14981)) -- thanks @jeremywhelchel for the report!
- cmux Cloud (beta): Cloud VM loading and error panel text stays readable on a dark terminal theme under a light system appearance, and the reverse ([#7538](https://github.com/manaflow-ai/cmux/pull/7538))
- cmux Cloud (beta): Opening a new Cloud machine no longer fails while its tunnel is starting, and dropping onto a Cloud terminal focuses its pane ([#12612](https://github.com/manaflow-ai/cmux/pull/12612))
- cmux Cloud (beta): Cloud machine lists and stats no longer stall when a sign-in token refresh hangs, and a late refresh after sign-out no longer brings back old credentials ([#12628](https://github.com/manaflow-ai/cmux/pull/12628))
- cmux Cloud (beta): A Cloud machine is no longer marked destroyed when the provider returns a temporary 502 error that mentions a missing VM ([#12634](https://github.com/manaflow-ai/cmux/pull/12634))
- cmux Cloud (beta): Closing the last Cloud browser or Desktop view in a workspace no longer opens an unrelated terminal, and reopening it restores the split layout ([#12675](https://github.com/manaflow-ai/cmux/pull/12675))
- cmux Cloud (beta): Cloud VM file watch uploads no longer fail with `Broken pipe` after sitting idle, and Cloud Diagnostics shows transfer failures with Copy Error ([#12759](https://github.com/manaflow-ai/cmux/pull/12759))
- cmux Cloud (beta): Cancelling and reconnecting cmux Cloud VPN no longer fails, or shows Connected while private traffic goes nowhere ([#12886](https://github.com/manaflow-ai/cmux/pull/12886))
- cmux Cloud (beta): Cloud terminals no longer garble and flicker after a pane resize when macOS shows legacy scroll bars ([#12903](https://github.com/manaflow-ai/cmux/pull/12903), [#12918](https://github.com/manaflow-ai/cmux/pull/12918))
- cmux Cloud (beta): Cloud port and desktop previews stay open when their workspace refreshes, show the pane background instead of a white page while loading, and connect page WebSockets ([#12912](https://github.com/manaflow-ai/cmux/pull/12912))
- cmux Cloud (beta): Cloud workspace rows update their directory after a remote `cd`, and the Cloud icon shows the machine's name ([#12978](https://github.com/manaflow-ai/cmux/pull/12978))
- cmux Cloud (beta): Renaming a Cloud workspace shows the new name in the sidebar row, title bar, and Cloud tree ([#13002](https://github.com/manaflow-ai/cmux/pull/13002))
- cmux Cloud (beta): Dismissing a Cloud notification also clears its dot in the Cloud tree ([#13004](https://github.com/manaflow-ai/cmux/pull/13004))
- cmux Cloud (beta): The sidebar `+` menu's New Workspace creates a local workspace even when a Cloud workspace is selected ([#13020](https://github.com/manaflow-ai/cmux/pull/13020))
- cmux Cloud (beta): Cloud machine headers in the Cloud sidebar use the same icon-to-name spacing as folder and terminal rows ([#13081](https://github.com/manaflow-ai/cmux/pull/13081))
- cmux Cloud (beta): Using Cloud for the first time no longer triggers a macOS Local Network permission prompt, and the first Cloud terminal opens faster after sign-in ([#13085](https://github.com/manaflow-ai/cmux/pull/13085))
- cmux Cloud (beta): Rapid splits or new terminals in a Cloud workspace no longer open some panes as local terminals ([#13098](https://github.com/manaflow-ai/cmux/pull/13098))
- cmux Cloud (beta): Disabling Cloud, switching teams, or deleting a machine cancels terminal creates still waiting on that machine ([#13150](https://github.com/manaflow-ai/cmux/pull/13150))
- cmux Cloud (beta): Cloud shows a retryable offline state when the network changes during the first machine list load, and overlapping Cloud reads no longer pile up ([#13151](https://github.com/manaflow-ai/cmux/pull/13151))
- cmux Cloud (beta): cmux no longer crashes on macOS 14 during Cloud operations ([#13200](https://github.com/manaflow-ai/cmux/pull/13200))
- cmux Cloud (beta): Cloud no longer briefly shows a new terminal in the wrong pane or blanks the desktop view while it connects, and stays responsive with many machines ([#13202](https://github.com/manaflow-ai/cmux/pull/13202))
- cmux Cloud (beta): In a Cloud workspace, the Files and Find sidebar tools browse and search the workspace's VM instead of the local Mac ([#13302](https://github.com/manaflow-ai/cmux/pull/13302))
- cmux Cloud (beta): Dragging a single-tab pane to a split edge in a Cloud workspace creates the new terminal on the Cloud machine instead of a local shell ([#13331](https://github.com/manaflow-ai/cmux/pull/13331))
- cmux Cloud (beta): Cloud terminals no longer print repeated "No such file or directory" errors from ble.sh after the desktop session that created them closes ([#13351](https://github.com/manaflow-ai/cmux/pull/13351))
- cmux Cloud (beta): In the Cloud sidebar, the unread dot sits on the left before the pin, icon, and title, and read rows no longer reserve space for it ([#13367](https://github.com/manaflow-ai/cmux/pull/13367))
- cmux Cloud (beta): A Cloud tunnel that drops while still connecting fails right away instead of waiting out the full connect timeout ([#13433](https://github.com/manaflow-ai/cmux/pull/13433))
- cmux Cloud (beta): Cloud sidebar icons no longer intermittently render blank on Intel Macs ([#13713](https://github.com/manaflow-ai/cmux/pull/13713))
- cmux Cloud (beta): Opening a Cloud Desktop view from the Cloud sidebar goes to the workspace you clicked from and loads reliably, even if the selection changes while it opens ([#13897](https://github.com/manaflow-ai/cmux/pull/13897), [#13938](https://github.com/manaflow-ai/cmux/pull/13938))
- cmux Cloud (beta): The delete, close, and add buttons on a Cloud sidebar machine row act instead of expanding or collapsing the row ([#13982](https://github.com/manaflow-ai/cmux/pull/13982))
- cmux Cloud (beta): A restored Cloud terminal no longer shows stale or duplicated rows after a hidden pane is revealed at a different size ([#14090](https://github.com/manaflow-ai/cmux/pull/14090))
- cmux Cloud (beta): Cloud terminal rows keep showing their last known working directory while the machine is refreshing or reconnecting ([#14293](https://github.com/manaflow-ai/cmux/pull/14293))
- cmux Cloud (beta): A new Cloud machine's first workspace takes the remote workspace name instead of staying titled "Cloud VM" ([#14459](https://github.com/manaflow-ai/cmux/pull/14459))
- cmux Cloud (beta): Renaming a Cloud workspace no longer fails with "Couldn't update the machine workspace" while its terminal is producing output ([#14512](https://github.com/manaflow-ai/cmux/pull/14512))
- cmux Cloud (beta): Agent names such as Codex and OpenCode in the Machines Open Cloud Agent menu are no longer machine-translated ([#14922](https://github.com/manaflow-ai/cmux/pull/14922))
- iOS (beta): Signing out stops push notifications, including ones already being delivered ([#12924](https://github.com/manaflow-ai/cmux/pull/12924)) -- thanks @azooz2003-bit!
- iOS (beta): Active terminal accessory buttons are legible in Dark and Light Mode ([#12995](https://github.com/manaflow-ai/cmux/pull/12995))
- iOS (beta): The workspace list no longer stays clipped at the keyboard's top edge after you return from a terminal or task composer ([#13318](https://github.com/manaflow-ai/cmux/pull/13318)) -- thanks @azooz2003-bit!
- iOS (beta): Typing in a terminal no longer freezes for seconds while an agent streams heavy output ([#13432](https://github.com/manaflow-ai/cmux/pull/13432)) -- thanks @azooz2003-bit!
- iOS (beta): The composer bar no longer drops into the home-indicator area after the Mac disconnects while the keyboard is up ([#13471](https://github.com/manaflow-ai/cmux/pull/13471)) -- thanks @azooz2003-bit!
- iOS (beta): Viewing a terminal on iPhone no longer makes the Mac terminal resize over and over ([#13498](https://github.com/manaflow-ai/cmux/pull/13498), [#13548](https://github.com/manaflow-ai/cmux/pull/13548)) -- thanks @azooz2003-bit for the report!
- iOS (beta): Tapping a push notification while the Mac is reconnecting opens the right tab once the connection is ready, or shows an alert if the tab is gone ([#13542](https://github.com/manaflow-ai/cmux/pull/13542)) -- thanks @azooz2003-bit!
- iOS (beta): A transient model discovery failure no longer marks a healthy Mac unavailable in the task composer; it retries with backoff ([#13544](https://github.com/manaflow-ai/cmux/pull/13544)) -- thanks @azooz2003-bit!
- iOS (beta): Saved computers use their own connection method at startup instead of the app-wide Tailscale setting, and every visible computer gets a connection ([#13561](https://github.com/manaflow-ai/cmux/pull/13561)) -- thanks @azooz2003-bit!
- iOS (beta): Forgetting a computer no longer leaves an online Mac unavailable; the Mac re-registers and its row comes back ([#13565](https://github.com/manaflow-ai/cmux/pull/13565)) -- thanks @azooz2003-bit!
- iOS (beta): Encrypted push notifications appear on the official TestFlight build instead of being silently dropped ([#13610](https://github.com/manaflow-ai/cmux/pull/13610)) -- thanks @azooz2003-bit!
- iOS (beta): Terminals on the phone no longer resize and redraw the whole screen over and over while agent output streams ([#13734](https://github.com/manaflow-ai/cmux/pull/13734), [#13761](https://github.com/manaflow-ai/cmux/pull/13761)) -- thanks @azooz2003-bit!
- iOS (beta): A Mac paired with more than one iOS app build sends notifications to every build, not just one ([#13741](https://github.com/manaflow-ai/cmux/pull/13741)) -- thanks @azooz2003-bit!
- iOS (beta): Reconnecting at launch waits for paired Macs to load instead of treating them as missing ([#13750](https://github.com/manaflow-ai/cmux/pull/13750)) -- thanks @azooz2003-bit!
- iOS (beta): A Mac paired before build tags existed picks up its new address when it changes networks ([#14012](https://github.com/manaflow-ai/cmux/pull/14012))
- iOS (beta): Files filter chips no longer fade out and disappear before reaching the sheet edge when you swipe them ([#14038](https://github.com/manaflow-ai/cmux/pull/14038)) -- thanks @azooz2003-bit!
- iOS (beta): Push notifications show the agent's title and message instead of "An agent needs your attention" ([#14039](https://github.com/manaflow-ai/cmux/pull/14039), [#14110](https://github.com/manaflow-ai/cmux/pull/14110)) -- thanks @azooz2003-bit!
- iOS (beta): The workspace list keeps the rows you are reading in place when rows above change, and no longer shows a stale order after scrolling ([#14040](https://github.com/manaflow-ai/cmux/pull/14040)) -- thanks @azooz2003-bit!
- iOS (beta): The app no longer shows Not Connected at launch and waits about 10 seconds to connect to a reachable Mac ([#14124](https://github.com/manaflow-ai/cmux/pull/14124)) -- thanks @azooz2003-bit!
- iOS (beta): On an empty workspace list, the Retry and See Docs buttons show their labels at normal size instead of blank capsules over the tab bar ([#14377](https://github.com/manaflow-ai/cmux/pull/14377)) -- thanks @azooz2003-bit!
- iOS (beta): A control connection that goes quiet is repaired in place instead of dropping every terminal and reconnecting from scratch ([#14695](https://github.com/manaflow-ai/cmux/pull/14695)) -- thanks @azooz2003-bit!
- iOS (beta): Heavy output in one terminal no longer delays typed characters appearing in another terminal ([#14699](https://github.com/manaflow-ai/cmux/pull/14699)) -- thanks @azooz2003-bit!
- iOS (beta): The terminal composer dock stays at the bottom of the screen when you open a workspace instead of floating partway up ([#14702](https://github.com/manaflow-ai/cmux/pull/14702)) -- thanks @azooz2003-bit!
- iOS (beta): When the phone leaves Wi-Fi or changes network, terminal output moves to a working path right away instead of stalling for several seconds ([#14720](https://github.com/manaflow-ai/cmux/pull/14720)) -- thanks @azooz2003-bit!
- Detached workspaces keep process-derived titles updateable while preserving manually named tabs and explicit workspace names ([#4947](https://github.com/manaflow-ai/cmux/pull/4947)) -- thanks @gigio1023!
- Restored remote terminals keep trusted remote working directories, and local terminals no longer inherit another workspace's directory ([#8634](https://github.com/manaflow-ai/cmux/pull/8634), [#16248](https://github.com/manaflow-ai/cmux/pull/16248)) -- thanks @ejc3!
- Relay connections and persistent Cloud requests honor their deadlines and cancellation, including when the app or socket reader was suspended ([#11029](https://github.com/manaflow-ai/cmux/pull/11029), [#12631](https://github.com/manaflow-ai/cmux/pull/12631))
- Sidebar reopening and custom context menus avoid repeated expensive workspace projections and eager menu construction ([#11037](https://github.com/manaflow-ai/cmux/pull/11037), [#11837](https://github.com/manaflow-ai/cmux/pull/11837), [#13931](https://github.com/manaflow-ai/cmux/pull/13931), [#15445](https://github.com/manaflow-ai/cmux/pull/15445))
- New windows honor the configured minimum sidebar width when no width has been saved ([#11539](https://github.com/manaflow-ai/cmux/pull/11539))
- Notification hooks stop inheriting unrelated pipes that could make them time out or show false approval banners ([#11649](https://github.com/manaflow-ai/cmux/pull/11649)) -- thanks @chapati23!
- A completion notification that reorders another workspace no longer tears down the selected terminal and leaves it blank ([#11954](https://github.com/manaflow-ai/cmux/pull/11954))
- Focusing a workspace or answering an agent clears the matching unread notifications and attention rings, including notifications without a pane ID ([#12427](https://github.com/manaflow-ai/cmux/pull/12427), [#15974](https://github.com/manaflow-ai/cmux/pull/15974), [#16044](https://github.com/manaflow-ai/cmux/pull/16044)) -- thanks @hemster!
- Restored sessions discard stale listening-port snapshots and repopulate them from live processes ([#12436](https://github.com/manaflow-ai/cmux/pull/12436)) -- thanks @seanperkins!
- Cloud usage failures use bounded retries instead of repeatedly requesting usage during an authorization outage ([#12869](https://github.com/manaflow-ai/cmux/pull/12869))
- Cmd-Q allows deferred termination cleanup to finish ([#13018](https://github.com/manaflow-ai/cmux/pull/13018)) -- thanks @aliyansajid!
- Socket requests bound their main-thread waits, answer rejected clients, and expire stale jobs instead of leaving callers hanging ([#13397](https://github.com/manaflow-ai/cmux/pull/13397))
- The file editor highlights Elixir and Erlang files, opens `.exs` as text, and preserves SQL highlighting in Jinja templates ([#13732](https://github.com/manaflow-ai/cmux/pull/13732), [#15634](https://github.com/manaflow-ai/cmux/pull/15634)) -- thanks @camilohollanda!
- New mosh-tmux panes use the current shell integration after relay reconnects instead of an expired shell directory ([#13835](https://github.com/manaflow-ai/cmux/pull/13835))
- Workspace group color and icon commands accept their documented value keys, validate colors, and retain valid generated anchors ([#13877](https://github.com/manaflow-ai/cmux/pull/13877), [#15000](https://github.com/manaflow-ai/cmux/pull/15000), [#15892](https://github.com/manaflow-ai/cmux/pull/15892)) -- thanks @LuckVd!
- Cloud mirror tabs honor the requested insertion index ([#13998](https://github.com/manaflow-ai/cmux/pull/13998))
- Cloud stops redialing a refused address family and skips connection preparation while signed out ([#14059](https://github.com/manaflow-ai/cmux/pull/14059))
- Restored agents lose their tab marks when they exit back to the shell ([#14062](https://github.com/manaflow-ai/cmux/pull/14062))
- Legacy SSH configurations and file-preview restores preserve their original session ownership instead of being treated as new cmux-tui sessions ([#14119](https://github.com/manaflow-ai/cmux/pull/14119), [#14216](https://github.com/manaflow-ai/cmux/pull/14216))
- Nushell exposes the Claude integration wrapper when its toggle is enabled ([#14263](https://github.com/manaflow-ai/cmux/pull/14263))
- A Pi feed with an unresolved explicit workspace fails instead of leaking another workspace's events ([#14277](https://github.com/manaflow-ai/cmux/pull/14277))
- Codex and organization discovery in Cloud VMs accept signed VM authorization without database type errors or falling into the browser login path ([#14286](https://github.com/manaflow-ai/cmux/pull/14286), [#14328](https://github.com/manaflow-ai/cmux/pull/14328))
- Authentication-service failures no longer replace the entire website with an error after it has loaded ([#14316](https://github.com/manaflow-ai/cmux/pull/14316))
- My Devices discovery, consent, live mirror resizing, restored offline status, and retry badges recover consistently; blank hibernated agents wake correctly ([#14335](https://github.com/manaflow-ai/cmux/pull/14335), [#14363](https://github.com/manaflow-ai/cmux/pull/14363), [#14420](https://github.com/manaflow-ai/cmux/pull/14420), [#15440](https://github.com/manaflow-ai/cmux/pull/15440), [#15474](https://github.com/manaflow-ai/cmux/pull/15474))
- Team members can manage shared model accounts, transfer errors name the right team, and organization API keys stay scoped to team-shared accounts ([#14372](https://github.com/manaflow-ai/cmux/pull/14372), [#15085](https://github.com/manaflow-ai/cmux/pull/15085), [#15086](https://github.com/manaflow-ai/cmux/pull/15086))
- Agent restore keeps unknown liveness unknown and retains idle Claude sessions through transient process-census changes ([#14419](https://github.com/manaflow-ai/cmux/pull/14419), [#15467](https://github.com/manaflow-ai/cmux/pull/15467))
- Codex fork and restore bind the right session, serialize validation handoffs, and stop waiting indefinitely on live restore leases ([#13960](https://github.com/manaflow-ai/cmux/pull/13960), [#14494](https://github.com/manaflow-ai/cmux/pull/14494), [#15120](https://github.com/manaflow-ai/cmux/pull/15120), [#15133](https://github.com/manaflow-ai/cmux/pull/15133))
- The browser renders local UTF-8 text correctly ([#14502](https://github.com/manaflow-ai/cmux/pull/14502))
- Ghostty tab and window keybindings work again, and legacy Ctrl-Tab ignores Caps Lock ([#14508](https://github.com/manaflow-ai/cmux/pull/14508), [#15981](https://github.com/manaflow-ai/cmux/pull/15981)) -- thanks @soyeladice-svg!
- Diff toolbar controls remain clickable and typed diff-session patches load correctly ([#14525](https://github.com/manaflow-ai/cmux/pull/14525), [#14538](https://github.com/manaflow-ai/cmux/pull/14538))
- SSH launch acknowledgement failures retry visibly, OpenSSH errors retain their SSH context, password-only hosts keep their authentication policy, and configured commands rerun after a missing remote session ([#14540](https://github.com/manaflow-ai/cmux/pull/14540), [#14756](https://github.com/manaflow-ai/cmux/pull/14756), [#15713](https://github.com/manaflow-ai/cmux/pull/15713), [#15764](https://github.com/manaflow-ai/cmux/pull/15764))
- Dictation and dropped-path insertion work through the terminal input path without clipboard-restore races, main-thread paste freezes, or unrelated-process checks ([#14549](https://github.com/manaflow-ai/cmux/pull/14549), [#15113](https://github.com/manaflow-ai/cmux/pull/15113), [#15183](https://github.com/manaflow-ai/cmux/pull/15183), [#15262](https://github.com/manaflow-ai/cmux/pull/15262))
- Cmd-I anchors the notification popover correctly ([#14582](https://github.com/manaflow-ai/cmux/pull/14582))
- Claude and Codex hook completion survives reentry, transient ownership loss, teardown, and queue saturation, without repeatedly launching the CLI for queued hooks ([#14715](https://github.com/manaflow-ai/cmux/pull/14715), [#14931](https://github.com/manaflow-ai/cmux/pull/14931), [#15567](https://github.com/manaflow-ai/cmux/pull/15567), [#15603](https://github.com/manaflow-ai/cmux/pull/15603), [#15612](https://github.com/manaflow-ai/cmux/pull/15612), [#16122](https://github.com/manaflow-ai/cmux/pull/16122), [#16244](https://github.com/manaflow-ai/cmux/pull/16244))
- Permission refresh no longer opens Computer Use onboarding on its own ([#14752](https://github.com/manaflow-ai/cmux/pull/14752))
- Cloud machine lists recover when the app returns to the foreground, and a user's Open action can retry immediately after a background link failure ([#14777](https://github.com/manaflow-ai/cmux/pull/14777), [#15104](https://github.com/manaflow-ai/cmux/pull/15104), [#15291](https://github.com/manaflow-ai/cmux/pull/15291))
- Feedback attachment filenames discard control characters ([#14783](https://github.com/manaflow-ai/cmux/pull/14783))
- Custom sidebar functions return correctly and preserve file-scope bindings ([#14806](https://github.com/manaflow-ai/cmux/pull/14806))
- Queued agent hooks receive their reply within the agent's own hook timeout ([#14834](https://github.com/manaflow-ai/cmux/pull/14834))
- The Claude wrapper avoids redundant settings validation and overlaps startup work to reduce launch delay ([#14872](https://github.com/manaflow-ai/cmux/pull/14872))
- Current Work retains remote machine kinds instead of labeling them as local ([#14914](https://github.com/manaflow-ai/cmux/pull/14914))
- Password badge actions remain bound to the runtime that displayed them ([#14921](https://github.com/manaflow-ai/cmux/pull/14921))
- Surface listings redact custom Codex paths for each surface ([#14923](https://github.com/manaflow-ai/cmux/pull/14923))
- SSH workspaces using the v0.64.25 tmux profile reattach after an upgrade; update saves retain reattach bindings, and restored remote terminals keep replay and clipboard isolation ([#14938](https://github.com/manaflow-ai/cmux/pull/14938), [#15116](https://github.com/manaflow-ai/cmux/pull/15116), [#15187](https://github.com/manaflow-ai/cmux/pull/15187))
- Failed image pastes show a brief notice for oversized images and timeouts ([#14953](https://github.com/manaflow-ai/cmux/pull/14953))
- Sidebar popovers finish closing even when their delegate never reports completion ([#14958](https://github.com/manaflow-ai/cmux/pull/14958), [#16029](https://github.com/manaflow-ai/cmux/pull/16029))
- Close actions show one dialog, Feed banner clicks open the owning agent, and sidebar or Computer Use activity no longer interrupts focused work ([#14960](https://github.com/manaflow-ai/cmux/pull/14960), [#14961](https://github.com/manaflow-ai/cmux/pull/14961), [#15311](https://github.com/manaflow-ai/cmux/pull/15311))
- Remote Claude hooks and late sidebar observers reconcile current agent status, and Cloud terminal icons follow agent lifecycle changes ([#14974](https://github.com/manaflow-ai/cmux/pull/14974), [#15829](https://github.com/manaflow-ai/cmux/pull/15829), [#15831](https://github.com/manaflow-ai/cmux/pull/15831), [#15887](https://github.com/manaflow-ai/cmux/pull/15887), [#16337](https://github.com/manaflow-ai/cmux/pull/16337))
- SSH workspace names survive remote workspace creation ([#14976](https://github.com/manaflow-ai/cmux/pull/14976))
- The selected sidebar row stays clear of the footer ([#15013](https://github.com/manaflow-ai/cmux/pull/15013))
- Cloud Machines disclosure and recovered projections refresh without hangs or observation mutations during reads ([#15077](https://github.com/manaflow-ai/cmux/pull/15077), [#15126](https://github.com/manaflow-ai/cmux/pull/15126), [#16335](https://github.com/manaflow-ai/cmux/pull/16335))
- Cloud tab drags, tool drag-to-split, pane drop highlights, and machine reorder insertion lines target the correct destination without stale hints ([#15082](https://github.com/manaflow-ai/cmux/pull/15082), [#15123](https://github.com/manaflow-ai/cmux/pull/15123), [#15160](https://github.com/manaflow-ai/cmux/pull/15160), [#15171](https://github.com/manaflow-ai/cmux/pull/15171), [#15447](https://github.com/manaflow-ai/cmux/pull/15447), [#15550](https://github.com/manaflow-ai/cmux/pull/15550), [#16295](https://github.com/manaflow-ai/cmux/pull/16295)) -- thanks @azooz2003-bit!
- Mac pairing recovers a missing team scope instead of failing ([#15083](https://github.com/manaflow-ai/cmux/pull/15083))
- Model-account requests wait for an in-progress credential refresh instead of racing it ([#15087](https://github.com/manaflow-ai/cmux/pull/15087))
- `read_text` reports an unavailable terminal with its reason and how to wake it ([#15101](https://github.com/manaflow-ai/cmux/pull/15101), [#15159](https://github.com/manaflow-ai/cmux/pull/15159))
- Codex team watchers and auto-naming keep socket passwords and provider credentials out of process arguments ([#15140](https://github.com/manaflow-ai/cmux/pull/15140), [#16201](https://github.com/manaflow-ai/cmux/pull/16201), [#16233](https://github.com/manaflow-ai/cmux/pull/16233))
- Ghostty's config error card ignores cmux-owned keys, and restored scrollback ends on a new line ([#15152](https://github.com/manaflow-ai/cmux/pull/15152))
- Deciding a Claude permission in the terminal clears the stale Needs input badge ([#15170](https://github.com/manaflow-ai/cmux/pull/15170))
- Late tool results and delayed reminders do not make a finished Claude turn appear Running again ([#15173](https://github.com/manaflow-ai/cmux/pull/15173), [#16257](https://github.com/manaflow-ai/cmux/pull/16257))
- New and active Cloud workspaces are revealed and selected in the sidebar ([#15186](https://github.com/manaflow-ai/cmux/pull/15186), [#16370](https://github.com/manaflow-ai/cmux/pull/16370))
- My Devices notifications synchronize into the local sidebar, and Cloud notification reads retain the right unread state and pane attribution ([#15198](https://github.com/manaflow-ai/cmux/pull/15198), [#15933](https://github.com/manaflow-ai/cmux/pull/15933), [#15972](https://github.com/manaflow-ai/cmux/pull/15972))
- An exited terminal's tab edge stays consistent with its current state ([#15205](https://github.com/manaflow-ai/cmux/pull/15205))
- Predictive echo applies only to remote terminals, withdraws on pasted or sent input, and preserves terminal control replies ([#15211](https://github.com/manaflow-ai/cmux/pull/15211), [#15848](https://github.com/manaflow-ai/cmux/pull/15848), [#15849](https://github.com/manaflow-ai/cmux/pull/15849))
- Bash preserves `$?` for later `PROMPT_COMMAND` hooks ([#15255](https://github.com/manaflow-ai/cmux/pull/15255)) -- thanks @tk1475!
- When panes share an agent key, the sidebar shows the most urgent pane's status ([#15260](https://github.com/manaflow-ai/cmux/pull/15260))
- `cmux terminal screen wait` exits with status 1 on timeout ([#15282](https://github.com/manaflow-ai/cmux/pull/15282))
- Cloud graphs recover from missing cursors, equal-cursor conflicts, and overlapping forced refreshes instead of freezing ([#15283](https://github.com/manaflow-ai/cmux/pull/15283), [#15328](https://github.com/manaflow-ai/cmux/pull/15328), [#15830](https://github.com/manaflow-ai/cmux/pull/15830))
- Explicit SSH control options reach an existing idle carrier ([#15285](https://github.com/manaflow-ai/cmux/pull/15285))
- Cloud prompt names keep a machine's chosen name instead of changing to its slug ([#15288](https://github.com/manaflow-ai/cmux/pull/15288))
- `cmux send` refuses to overwrite an agent prompt draft or send through an open dialog ([#15302](https://github.com/manaflow-ai/cmux/pull/15302))
- Cloud machine accessibility and rename prompts use readable machine labels, preserving row identity at narrow widths ([#15326](https://github.com/manaflow-ai/cmux/pull/15326), [#16202](https://github.com/manaflow-ai/cmux/pull/16202), [#16287](https://github.com/manaflow-ai/cmux/pull/16287))
- SSH exit prompts no longer block draining terminal output ([#15337](https://github.com/manaflow-ai/cmux/pull/15337))
- A failed Cloud owner-network lookup rolls back the machine creation ([#15358](https://github.com/manaflow-ai/cmux/pull/15358))
- Cloud machine deletion finishes and durably retries its cleanup when the machine is first found gone ([#15359](https://github.com/manaflow-ai/cmux/pull/15359), [#15423](https://github.com/manaflow-ai/cmux/pull/15423))
- Animated window resizing respects the minimum window size and preserves the terminal area when side panels cannot fit ([#15368](https://github.com/manaflow-ai/cmux/pull/15368), [#15369](https://github.com/manaflow-ai/cmux/pull/15369))
- CLI authorization asks signed-out browsers to sign in and completes Cloud sign-in handoffs ([#15502](https://github.com/manaflow-ai/cmux/pull/15502), [#16059](https://github.com/manaflow-ai/cmux/pull/16059))
- The browser passkey bridge uses the browser's WebAuthn input limits ([#15525](https://github.com/manaflow-ai/cmux/pull/15525))
- Claude remote-control names survive session restore ([#15619](https://github.com/manaflow-ai/cmux/pull/15619))
- Cloud displays start their connection automatically, and workspace reconciliation settles without repeatedly placing already visible panes or losing membership-less previews ([#15744](https://github.com/manaflow-ai/cmux/pull/15744), [#16025](https://github.com/manaflow-ai/cmux/pull/16025), [#16030](https://github.com/manaflow-ai/cmux/pull/16030), [#16109](https://github.com/manaflow-ai/cmux/pull/16109), [#16158](https://github.com/manaflow-ai/cmux/pull/16158))
- CLI commands reject extra VM remove or send-key operands and malformed VM snapshot, clone, and tmux compatibility options instead of silently accepting them ([#15839](https://github.com/manaflow-ai/cmux/pull/15839), [#15963](https://github.com/manaflow-ai/cmux/pull/15963), [#15980](https://github.com/manaflow-ai/cmux/pull/15980), [#16373](https://github.com/manaflow-ai/cmux/pull/16373)) -- thanks @soyeladice-svg!
- A full private network returns a clear conflict response, and replaced stale tunnels are removed ([#15890](https://github.com/manaflow-ai/cmux/pull/15890))
- The Codex transcript monitor starts watching before its initial read so it cannot miss a completion ([#15913](https://github.com/manaflow-ai/cmux/pull/15913))
- Codex TUI approval prompts appear as Needs input ([#15926](https://github.com/manaflow-ai/cmux/pull/15926))
- `send-key` Ctrl-letter input works with the Kitty keyboard protocol ([#15928](https://github.com/manaflow-ai/cmux/pull/15928))
- Paused Cloud machines stay asleep while cmux is open ([#15934](https://github.com/manaflow-ai/cmux/pull/15934))
- Lost or malformed machine-create replies preserve idempotency instead of creating duplicate VMs ([#15946](https://github.com/manaflow-ai/cmux/pull/15946), [#16240](https://github.com/manaflow-ai/cmux/pull/16240))
- Codex auto-naming preserves messages containing HTML-like text ([#15984](https://github.com/manaflow-ai/cmux/pull/15984)) -- thanks @soyeladice-svg!
- Idle Cloud row clicks remain available ([#15996](https://github.com/manaflow-ai/cmux/pull/15996))
- Stripping the cmux Node preload preserves quoted `NODE_OPTIONS` values ([#16031](https://github.com/manaflow-ai/cmux/pull/16031))
- Cloud link failures retain the last relevant stderr lines while keeping diagnostics isolated to their link ([#16057](https://github.com/manaflow-ai/cmux/pull/16057), [#16303](https://github.com/manaflow-ai/cmux/pull/16303))
- New Cloud devbox images include the terminal replay fix for blank cells ([#16072](https://github.com/manaflow-ai/cmux/pull/16072))
- `cmux vm push` retries transient watch failures ([#16130](https://github.com/manaflow-ai/cmux/pull/16130))
- Cloud port publishing refuses the VM daemon's private control port ([#16144](https://github.com/manaflow-ai/cmux/pull/16144))
- OpenCode requests retain the provider address they started with ([#16165](https://github.com/manaflow-ai/cmux/pull/16165))
- Session restore ignores duplicate panel IDs instead of failing the restore ([#16182](https://github.com/manaflow-ai/cmux/pull/16182))
- Valid Claude hook sessions survive decoding changes ([#16196](https://github.com/manaflow-ai/cmux/pull/16196))
- OpenCode auto-naming is isolated to its workspace and honors XDG and database path overrides ([#16210](https://github.com/manaflow-ai/cmux/pull/16210), [#16229](https://github.com/manaflow-ai/cmux/pull/16229))
- Cloud manual input follows the active pane's focus ([#16271](https://github.com/manaflow-ai/cmux/pull/16271))
- Files roots resolve on the correct local or remote workspace host ([#16301](https://github.com/manaflow-ai/cmux/pull/16301))
- The local terminal sizing overlay no longer flickers ([#16315](https://github.com/manaflow-ai/cmux/pull/16315))
- Cloud opening status no longer claims success before the open completes ([#16316](https://github.com/manaflow-ai/cmux/pull/16316))
- Codex hook edits preserve multiline TOML strings and recognize closing delimiters after comments ([#16371](https://github.com/manaflow-ai/cmux/pull/16371), [#16378](https://github.com/manaflow-ai/cmux/pull/16378))
- Socket capability discovery advertises the Cloud methods the dispatcher actually supports ([#16460](https://github.com/manaflow-ai/cmux/pull/16460))
- iOS (beta): Computers uses the current workspace alias color ([#10695](https://github.com/manaflow-ai/cmux/pull/10695))
- iOS (beta): Startup and notification recovery keep the reconnecting state, dial available Macs without waiting on unresponsive ones, retain newer admitted connections, and start restored terminals when attached ([#13856](https://github.com/manaflow-ai/cmux/pull/13856), [#15127](https://github.com/manaflow-ai/cmux/pull/15127), [#15141](https://github.com/manaflow-ai/cmux/pull/15141), [#15197](https://github.com/manaflow-ai/cmux/pull/15197), [#15345](https://github.com/manaflow-ai/cmux/pull/15345), [#15442](https://github.com/manaflow-ai/cmux/pull/15442), [#15465](https://github.com/manaflow-ai/cmux/pull/15465), [#15471](https://github.com/manaflow-ai/cmux/pull/15471)) -- thanks @azooz2003-bit!
- iOS (beta): PureScript artifacts use the bundled Haskell syntax grammar instead of generic detection ([#14202](https://github.com/manaflow-ai/cmux/pull/14202)) -- thanks @i-am-the-slime!
- iOS (beta): Encrypted push notifications accept the paired Mac's key exchange and use the correct push environment for development installs ([#14267](https://github.com/manaflow-ai/cmux/pull/14267), [#14292](https://github.com/manaflow-ai/cmux/pull/14292), [#14296](https://github.com/manaflow-ai/cmux/pull/14296)) -- thanks @azooz2003-bit!
- iOS (beta): Local Mac connections wait for acknowledged NAT authorization so direct routes can form instead of remaining on the relay ([#14295](https://github.com/manaflow-ai/cmux/pull/14295)) -- thanks @azooz2003-bit!
- iOS (beta): Missing app identity or simulator support directories use a recoverable in-memory token store instead of crashing ([#14302](https://github.com/manaflow-ai/cmux/pull/14302), [#16032](https://github.com/manaflow-ai/cmux/pull/16032))
- iOS (beta): Terminal input reaches its named terminal exactly once ([#15432](https://github.com/manaflow-ai/cmux/pull/15432)) -- thanks @azooz2003-bit!
- iOS (beta): Background updates preserve tab-menu scroll position ([#15486](https://github.com/manaflow-ai/cmux/pull/15486)) -- thanks @azooz2003-bit!
- iOS (beta): Computer picker status text does not clip ([#15799](https://github.com/manaflow-ai/cmux/pull/15799)) -- thanks @azooz2003-bit!
- iOS (beta): Cloud workspaces gain the same open, focus, and split behavior as the other workspace hosts ([#15935](https://github.com/manaflow-ai/cmux/pull/15935)) -- thanks @azooz2003-bit!
- iOS (beta): Terminal composer input stays literal ([#15991](https://github.com/manaflow-ai/cmux/pull/15991)) -- thanks @soyeladice-svg!
- iOS (beta): The composer shortcut strip stops snapping at its edges ([#16128](https://github.com/manaflow-ai/cmux/pull/16128)) -- thanks @azooz2003-bit!
- Live terminal resize flushes its coalesced geometry update promptly ([#14297](https://github.com/manaflow-ai/cmux/pull/14297))
- Persistent SSH resumes stop attaching an unverified relay authentication value ([#14694](https://github.com/manaflow-ai/cmux/pull/14694))
- Mosh sessions discard the unused SSH launcher when Mosh takes over ([#15896](https://github.com/manaflow-ai/cmux/pull/15896))
- Agent product names remain unchanged across translations ([#15903](https://github.com/manaflow-ai/cmux/pull/15903))

### Thanks to 120 contributors!

- [@aerosmooth](https://github.com/aerosmooth)
- [@agoodkind](https://github.com/agoodkind)
- [@aibakun](https://github.com/aibakun)
- [@alechemy](https://github.com/alechemy)
- [@aliyansajid](https://github.com/aliyansajid)
- [@aparente](https://github.com/aparente)
- [@artisticmedic](https://github.com/artisticmedic)
- [@ArtixZ](https://github.com/ArtixZ)
- [@atsukanrock](https://github.com/atsukanrock)
- [@attrip](https://github.com/attrip)
- [@austinywang](https://github.com/austinywang)
- [@AvoChang](https://github.com/AvoChang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@basselalsayed](https://github.com/basselalsayed)
- [@bcharleson](https://github.com/bcharleson)
- [@BedirT](https://github.com/BedirT)
- [@bigtruth](https://github.com/bigtruth)
- [@bobguo](https://github.com/bobguo)
- [@bondijois](https://github.com/bondijois)
- [@bquigley1](https://github.com/bquigley1)
- [@brodynies](https://github.com/brodynies)
- [@Bug-Proof](https://github.com/Bug-Proof)
- [@cameronsjo](https://github.com/cameronsjo)
- [@camilohollanda](https://github.com/camilohollanda)
- [@CarlRodabaugh](https://github.com/CarlRodabaugh)
- [@chapati23](https://github.com/chapati23)
- [@ChenYunerer](https://github.com/ChenYunerer)
- [@chriskr7](https://github.com/chriskr7)
- [@classicluna](https://github.com/classicluna)
- [@Crosery](https://github.com/Crosery)
- [@ctopherwilliams](https://github.com/ctopherwilliams)
- [@Daniel-Brestoiu](https://github.com/Daniel-Brestoiu)
- [@danielraffel](https://github.com/danielraffel)
- [@ddarbyson](https://github.com/ddarbyson)
- [@dmsdc-ai](https://github.com/dmsdc-ai)
- [@ejc3](https://github.com/ejc3)
- [@enterprisetrapper](https://github.com/enterprisetrapper)
- [@EtanHey](https://github.com/EtanHey)
- [@geodimm](https://github.com/geodimm)
- [@geonguk](https://github.com/geonguk)
- [@gigio1023](https://github.com/gigio1023)
- [@gilsiun](https://github.com/gilsiun)
- [@godfreyponce](https://github.com/godfreyponce)
- [@gorosun](https://github.com/gorosun)
- [@gurbaaz27](https://github.com/gurbaaz27)
- [@hamaney](https://github.com/hamaney)
- [@hdimer](https://github.com/hdimer)
- [@hemingtsai](https://github.com/hemingtsai)
- [@hemster](https://github.com/hemster)
- [@hiromasa-hayashi](https://github.com/hiromasa-hayashi)
- [@hohoShin](https://github.com/hohoShin)
- [@hongmono](https://github.com/hongmono)
- [@hyzyla](https://github.com/hyzyla)
- [@i-am-the-slime](https://github.com/i-am-the-slime)
- [@iamcobolt](https://github.com/iamcobolt)
- [@Idan-Or](https://github.com/Idan-Or)
- [@idr4n](https://github.com/idr4n)
- [@imTHAI](https://github.com/imTHAI)
- [@itsinseong](https://github.com/itsinseong)
- [@jacula](https://github.com/jacula)
- [@jaeyongjaykim](https://github.com/jaeyongjaykim)
- [@Jamie-z-Jianmin](https://github.com/Jamie-z-Jianmin)
- [@jayjanssen](https://github.com/jayjanssen)
- [@jdereg](https://github.com/jdereg)
- [@jeremywhelchel](https://github.com/jeremywhelchel)
- [@jiancui-research](https://github.com/jiancui-research)
- [@jimmy623](https://github.com/jimmy623)
- [@jonahscohen](https://github.com/jonahscohen)
- [@josonchou](https://github.com/josonchou)
- [@jsamuel1](https://github.com/jsamuel1)
- [@jtsternberg](https://github.com/jtsternberg)
- [@kate-jiang](https://github.com/kate-jiang)
- [@kensenzhao](https://github.com/kensenzhao)
- [@kugesh-Rajasekaran](https://github.com/kugesh-Rajasekaran)
- [@kunsanglee](https://github.com/kunsanglee)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@levonk](https://github.com/levonk)
- [@lrytz](https://github.com/lrytz)
- [@lucasr1b](https://github.com/lucasr1b)
- [@lucidash](https://github.com/lucidash)
- [@LuckVd](https://github.com/LuckVd)
- [@marius-jacobs](https://github.com/marius-jacobs)
- [@masterleopold](https://github.com/masterleopold)
- [@matheusslg](https://github.com/matheusslg)
- [@mensa23](https://github.com/mensa23)
- [@moonfruit](https://github.com/moonfruit)
- [@mtnjwr](https://github.com/mtnjwr)
- [@mvanhorn](https://github.com/mvanhorn)
- [@mykelscappin](https://github.com/mykelscappin)
- [@napaholic](https://github.com/napaholic)
- [@NestDream](https://github.com/NestDream)
- [@nguyenlc1993](https://github.com/nguyenlc1993)
- [@poof86](https://github.com/poof86)
- [@praxstack](https://github.com/praxstack)
- [@ptntp](https://github.com/ptntp)
- [@sabinm677](https://github.com/sabinm677)
- [@scarere](https://github.com/scarere)
- [@seanperkins](https://github.com/seanperkins)
- [@sebikoux](https://github.com/sebikoux)
- [@sergeykaplich](https://github.com/sergeykaplich)
- [@ShotaNagafuchi](https://github.com/ShotaNagafuchi)
- [@smoreg](https://github.com/smoreg)
- [@soyeladice-svg](https://github.com/soyeladice-svg)
- [@stoptypingnow](https://github.com/stoptypingnow)
- [@stormjing](https://github.com/stormjing)
- [@STRML](https://github.com/STRML)
- [@su-record](https://github.com/su-record)
- [@taiseii](https://github.com/taiseii)
- [@takuhirokosa](https://github.com/takuhirokosa)
- [@thehaffk](https://github.com/thehaffk)
- [@thejiajun](https://github.com/thejiajun)
- [@thingnoy](https://github.com/thingnoy)
- [@tizerluo](https://github.com/tizerluo)
- [@tk1475](https://github.com/tk1475)
- [@tuzisang](https://github.com/tuzisang)
- [@wooters](https://github.com/wooters)
- [@WTF-Am-ID](https://github.com/WTF-Am-ID)
- [@xhqing](https://github.com/xhqing)
- [@Y72253](https://github.com/Y72253)
- [@yann-lauwers](https://github.com/yann-lauwers)

## [0.64.25] - 2026-09-17

### Changed
- The persistent "Terminal is not rendering" banner no longer covers terminal panes; render-health recovery, logs, and socket fields are unchanged ([#12738](https://github.com/manaflow-ai/cmux/pull/12738)).

### Fixed
- SSH workspaces connect again in released builds: the app ships a checksum-verified `cmuxd-remote` for macOS and Linux, and the release pipeline rejects a build whose daemon manifest and assets disagree ([#12720](https://github.com/manaflow-ai/cmux/pull/12720)) -- thanks @john-agi for the report!
- An SSH terminal no longer sits at `Last login` forever when its remote session cannot become ready: the session parks within 60 seconds, the pane and sidebar show the same actionable error, and Reconnect works afterwards ([#12851](https://github.com/manaflow-ai/cmux/pull/12851)).
- SSH terminals stay in raw input mode across attach and reconnect instead of falling back to echoing, line-buffered input, and a remote daemon whose version does not match the app is rejected before it touches the terminal ([#12726](https://github.com/manaflow-ai/cmux/pull/12726)).
- Splits and new terminals in an SSH workspace open in the focused pane's remote directory instead of the remote home directory ([#12054](https://github.com/manaflow-ai/cmux/pull/12054)) -- thanks @zhiyuanzhai for the report!
- Agents resumed with `cmux restore` or `cmux fork` receive terminal resizes again, so their layout no longer garbles after a restore or pane resize ([#12796](https://github.com/manaflow-ai/cmux/pull/12796)) -- thanks @rizkidarmawan21 for the report!
- Images dropped or pasted into a terminal stay on disk until cmux quits so Claude Code and Codex can read them, and a copied image that also carries a source URL pastes as an image ([#12752](https://github.com/manaflow-ai/cmux/pull/12752)) -- thanks @mgayaud-meridian for the report!
- With System appearance, a terminal no longer reloads its dark theme after macOS switches to light ([#12811](https://github.com/manaflow-ai/cmux/pull/12811)), and Light applies the light palette when the Ghostty config sets only non-color options such as a font, keybinding, or opacity ([#12812](https://github.com/manaflow-ai/cmux/pull/12812)).

### Thanks to 5 contributors!

- [@austinywang](https://github.com/austinywang)
- [@john-agi](https://github.com/john-agi)
- [@mgayaud-meridian](https://github.com/mgayaud-meridian)
- [@rizkidarmawan21](https://github.com/rizkidarmawan21)
- [@zhiyuanzhai](https://github.com/zhiyuanzhai)

## [0.64.24] - 2026-09-15

### Added
- IROH v2 Cloud connectivity now uses the Cloudflare control plane with durable pairing, relay renewal, direct-only routes, and recovery that stays alive through stalls and traffic bursts ([#12326](https://github.com/manaflow-ai/cmux/pull/12326), [#12411](https://github.com/manaflow-ai/cmux/pull/12411)) -- thanks @azooz2003-bit!
- Cloud file transfers use private SCP, and iOS Computer details can delete non-IROH routes without losing the computer ([`5f0ce77`](https://github.com/manaflow-ai/cmux/commit/5f0ce77cab82ad60496175b222ec50a0b749085f), [#12691](https://github.com/manaflow-ai/cmux/pull/12691)) -- thanks @azooz2003-bit!

### Changed
- Cloud Desktop restores authenticated transport, saved splits, and noVNC recovery; Cloud folder drags use the sidebar insertion line and persist across refreshes ([#12633](https://github.com/manaflow-ai/cmux/pull/12633), [#12589](https://github.com/manaflow-ai/cmux/pull/12589)).
- Browser feature-flag evaluations reuse complete results for five minutes, while Computer Use onboarding and preference notifications avoid startup deadlocks ([#12611](https://github.com/manaflow-ai/cmux/pull/12611), [`3a617be`](https://github.com/manaflow-ai/cmux/commit/3a617be7cd)).
- The Cloud guest CLI accepts `workspace close --workspace ... --focus false`, and CLI authorization can switch browser accounts without losing the login code ([#12470](https://github.com/manaflow-ai/cmux/pull/12470), [#12679](https://github.com/manaflow-ai/cmux/pull/12679)).

### Fixed
- Codex `--yolo` no longer calls a missing resume helper or recursively injects restore commands after repeated resumes ([#12659](https://github.com/manaflow-ai/cmux/pull/12659), [#12697](https://github.com/manaflow-ai/cmux/pull/12697)).
- Terminal panes publish their final size after pane and window geometry settles, preventing transient dimensions from corrupting TUI output ([#12662](https://github.com/manaflow-ai/cmux/pull/12662)).
- Runaway memory guardrails default to off for new configurations, and internal memory-pressure diagnostics no longer create user notifications ([#12658](https://github.com/manaflow-ai/cmux/pull/12658), [#12667](https://github.com/manaflow-ai/cmux/pull/12667)).

### Thanks to 3 contributors!

- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@austinywang](https://github.com/austinywang)
- [@lawrencecchen](https://github.com/lawrencecchen)

## [0.64.23] - 2026-09-14

### Added
- Vault: recency-first All Sessions view with day sections and filters, session search with `agent:`, `repo:`, `ws:`, `before:`, and `after:` operators, and checkpoints with fork-from-checkpoint for Claude Code, Codex, Pi, and Grok, plus `cmux vault sessions|search|checkpoints|checkpoint|fork` and `cmux fork <kind> <checkpoint>` ([#10215](https://github.com/manaflow-ai/cmux/pull/10215), [#11324](https://github.com/manaflow-ai/cmux/pull/11324)); session status dots and a native search field shared with Find ([#11915](https://github.com/manaflow-ai/cmux/pull/11915), [#12146](https://github.com/manaflow-ai/cmux/pull/12146), [#12036](https://github.com/manaflow-ai/cmux/pull/12036), [#12109](https://github.com/manaflow-ai/cmux/pull/12109))
- Reply to agent notifications inline from the macOS banner: typed replies on turn-complete and idle notifications, one button per option on AskUserQuestion banners, and Revise… on exit-plan banners; `cmux notify --reply` marks a notification replyable ([#8670](https://github.com/manaflow-ai/cmux/pull/8670), [#10511](https://github.com/manaflow-ai/cmux/pull/10511)) -- thanks @azooz2003-bit!
- cmux is now fully localized in German, French, Spanish, Arabic, Korean, and Simplified and Traditional Chinese alongside English and Japanese ([#12169](https://github.com/manaflow-ai/cmux/pull/12169), [#12171](https://github.com/manaflow-ai/cmux/pull/12171)) -- thanks @mengyang0007-dev for the Simplified Chinese translations! -- and 95 Japanese strings that sat outside the catalog now apply ([#12100](https://github.com/manaflow-ai/cmux/pull/12100))
- First-class Amp support with auto-resume, completion notifications, Vault history, and a managed `amp` shim ([#9803](https://github.com/manaflow-ai/cmux/pull/9803), [#12150](https://github.com/manaflow-ai/cmux/pull/12150), [#12166](https://github.com/manaflow-ai/cmux/pull/12166)); first-class Hermes Agent restore and notifications ([#9540](https://github.com/manaflow-ai/cmux/pull/9540)); Antigravity (`agy`) sessions restore and auto-resume ([#12151](https://github.com/manaflow-ai/cmux/pull/12151))
- Nushell support: shell integration, wrapper shim routing, and nushell-safe resume commands ([#8104](https://github.com/manaflow-ai/cmux/pull/8104)) -- thanks @RemiKalbe!
- Automations: a rule engine in `~/.cmuxterm/automations.json` with notify, RPC, run, and webhook actions, rate limits, dry-run matching, and `cmux automation list|show|test|enable|disable|logs|reload` ([#10654](https://github.com/manaflow-ai/cmux/pull/10654))
- `notifications.hooks` receive agent-event context (agent, category, subagent), so a hook can silence subagent completions or route events to a custom notifier ([#10212](https://github.com/manaflow-ai/cmux/pull/10212)); per-agent and per-alert notification sound overrides with custom sound files, in Settings and as `notifications.soundOverrides` ([#10157](https://github.com/manaflow-ai/cmux/pull/10157))
- Notifications open as a pane tab that matches the Ghostty background ([#9721](https://github.com/manaflow-ai/cmux/pull/9721), [`5223a46`](https://github.com/manaflow-ai/cmux/commit/5223a468b7bcd9e55393054b4b2bbe504bbaf329)) -- thanks @azooz2003-bit! -- with Copy in row context menus ([#11677](https://github.com/manaflow-ai/cmux/pull/11677)) and rebindable Dismiss All and Mark All Read actions ([#10337](https://github.com/manaflow-ai/cmux/pull/10337))
- Keep Mac Awake from the cmux menu and the menu bar item, and per computer from the iPhone ([#7564](https://github.com/manaflow-ai/cmux/pull/7564), [#11092](https://github.com/manaflow-ai/cmux/pull/11092), [#11334](https://github.com/manaflow-ai/cmux/pull/11334)) -- thanks @azooz2003-bit!
- Resize the focused pane from the keyboard with Ctrl+Shift+H/J/K/L, rebindable and also in the View menu and command palette, with an `app.paneResizeStepPixels` step setting ([#4025](https://github.com/manaflow-ai/cmux/pull/4025)) -- thanks @SerkanSipahi for the report!
- Next/Previous Workspace in Group actions, bindable in Settings and `cmux.json` ([#9352](https://github.com/manaflow-ai/cmux/pull/9352)) -- thanks @zelig81 for the report! -- and Cmd+Shift+R renames the focused workspace group ([#9428](https://github.com/manaflow-ai/cmux/pull/9428), [#12410](https://github.com/manaflow-ai/cmux/pull/12410))
- Show, hide, and reorder right-sidebar tabs from Settings > Sidebar or the tab context menu; Ctrl+1…9 follow the visible order ([#11950](https://github.com/manaflow-ai/cmux/pull/11950))
- `notifications.paneFlashColor` sets the pane attention flash and unread ring color under Settings > Workspace Colors ([#8563](https://github.com/manaflow-ai/cmux/pull/8563)) -- thanks @mcorcelle!
- Empty sidebar space below the workspace list drags the window ([#12162](https://github.com/manaflow-ai/cmux/pull/12162)) -- thanks @kenifxyz for the report!
- Cursor approval waits surface as Needs input ([#9349](https://github.com/manaflow-ai/cmux/pull/9349)) -- thanks @PreziosiRaffaele for the report! -- and Codex's own conversation title mirrors onto the terminal tab ([#12062](https://github.com/manaflow-ai/cmux/pull/12062)) -- thanks @cassiexflowceo for the report!
- CLI: `--command` on `new-split`, `new-pane`, and `new-surface` ([#9614](https://github.com/manaflow-ai/cmux/pull/9614)); `cmux read-selection` and `surface.read_selection` for terminal, file, Markdown, and browser panes ([#10022](https://github.com/manaflow-ai/cmux/pull/10022)) -- thanks @hummer98 for the report!; `cmux --json tree` reports split-layout geometry ([#7459](https://github.com/manaflow-ai/cmux/pull/7459)) -- thanks @owenjohnson!; `cmux comments list` reads diff review comments ([#9604](https://github.com/manaflow-ai/cmux/pull/9604)) -- thanks @haung921209!; `cmux notify` returns notification ids and supports `--clear` ([#10336](https://github.com/manaflow-ai/cmux/pull/10336)); `cmux guide` and `cmux --skill` print agent-oriented usage guides ([#12468](https://github.com/manaflow-ai/cmux/pull/12468)); `cmux sessions` appears in `--help` ([#10438](https://github.com/manaflow-ai/cmux/pull/10438))
- Browser: an MDM-enforceable URL allowlist, also available as `browser.urlAllowlist` ([#10540](https://github.com/manaflow-ai/cmux/pull/10540), [#10947](https://github.com/manaflow-ai/cmux/pull/10947)) -- thanks @artisticmedic for the report!; `cmux browser <surface> download list`, and completed downloads drag from the Downloads popover into terminals as file paths ([#12461](https://github.com/manaflow-ai/cmux/pull/12461), [#12566](https://github.com/manaflow-ai/cmux/pull/12566)); a configurable default zoom (`browser.defaultZoomLevel`, Settings > Browser) and `cmux browser zoom <factor>` ([#10207](https://github.com/manaflow-ai/cmux/pull/10207)); chromeless Dock browsers with `"chrome": false` ([#9870](https://github.com/manaflow-ai/cmux/pull/9870)) -- thanks @keyserfaty for the report!
- Managed device policies for MDM: `DisableEmbeddedBrowser` and `DisableRemoteControl` ([#10377](https://github.com/manaflow-ai/cmux/pull/10377)), `DisableRemoteConnections`, `DisableFileTransfer`, and `DisableIrohNetworking` ([#12035](https://github.com/manaflow-ai/cmux/pull/12035))
- File Preview code view with syntax colors, a line-number gutter, current-line highlight, indent guides, and `fileEditor.*` settings ([#10599](https://github.com/manaflow-ai/cmux/pull/10599)) -- thanks @justincrich!
- Cmd+F find in the Markdown viewer and the diff viewer, with Cmd+G and Shift+Cmd+G to step through matches ([#11039](https://github.com/manaflow-ai/cmux/pull/11039))
- CLI tools running inside cmux can request Calendar, Contacts, Reminders, Location, and Photos access, and macOS prompts instead of silently denying ([#1816](https://github.com/manaflow-ai/cmux/pull/1816), [#10901](https://github.com/manaflow-ai/cmux/pull/10901), [#10903](https://github.com/manaflow-ai/cmux/pull/10903)) -- thanks @DonaldoDes! -- thanks @vystrcild, @omarshahine, @SimonAB, @joelt4n, and @fbartho for the reports!
- Settings > Networking gains a connection check and a Never Use Relays policy on Mac and iPhone ([`4c05363`](https://github.com/manaflow-ai/cmux/commit/4c05363d69ae38da955dd44d1f019497c0d28e34)) -- thanks @azooz2003-bit!
- ssh-tmux mirrors deliver OSC 777/9 notifications from remote agents with no remote daemon or tmux config ([#10048](https://github.com/manaflow-ai/cmux/pull/10048)) -- thanks @alloevil! -- and Claude Code Agent Teams teammate panes in SSH workspaces run on the remote PTY ([#11231](https://github.com/manaflow-ai/cmux/pull/11231)) -- thanks @acllm for the report!
- Per-version changelog pages at cmux.com/docs/changelog/<version> ([#9543](https://github.com/manaflow-ai/cmux/pull/9543), [#9579](https://github.com/manaflow-ai/cmux/pull/9579))
- cmux TUI: a plain `cmux` starts or reuses a detached headless session owner and attaches as a client, so detaching never ends the session; `cmux server ensure|start|status|stop|reload-config` and `cmux session <name> reset-state` manage it, and new terminals start in the launch directory ([#10734](https://github.com/manaflow-ai/cmux/pull/10734), [#9840](https://github.com/manaflow-ai/cmux/pull/9840), [#9733](https://github.com/manaflow-ai/cmux/pull/9733), [#10404](https://github.com/manaflow-ai/cmux/pull/10404), [#10757](https://github.com/manaflow-ai/cmux/pull/10757), [#11856](https://github.com/manaflow-ai/cmux/pull/11856))
- cmux TUI: named sidebar profiles, user commands bound to key chords, border styles, pane padding, dim-inactive panes, powerline separators and chip styles, and headerless rails with action rows ([#9447](https://github.com/manaflow-ai/cmux/pull/9447), [#10383](https://github.com/manaflow-ai/cmux/pull/10383), [#10469](https://github.com/manaflow-ai/cmux/pull/10469), [#10522](https://github.com/manaflow-ai/cmux/pull/10522)); attach restores your last focus per client ([#10331](https://github.com/manaflow-ai/cmux/pull/10331)); `workspace|pane run --on-exit close|keep`, `terminal <id> output read`, `terminal process show` with the live cwd, and `cmux server stats` ([#10839](https://github.com/manaflow-ai/cmux/pull/10839), [#10855](https://github.com/manaflow-ai/cmux/pull/10855), [#10704](https://github.com/manaflow-ai/cmux/pull/10704), [#11772](https://github.com/manaflow-ai/cmux/pull/11772)); durable terminal input succeeds only after the PTY owner acknowledges it ([#12142](https://github.com/manaflow-ai/cmux/pull/12142)) -- thanks @teamleaderleo!
- cmux Cloud (beta): persistent Linux dev machines with preinstalled Claude Code and Codex, attached as native terminal panes from a Cloud sidebar tab ([#10478](https://github.com/manaflow-ai/cmux/pull/10478), [#10887](https://github.com/manaflow-ai/cmux/pull/10887), [#11523](https://github.com/manaflow-ai/cmux/pull/11523), [#11773](https://github.com/manaflow-ai/cmux/pull/11773)). Cloud is in beta and launches in the next major release.
- iOS (beta): each Computer picks its own connection method (Iroh, Tailscale Only, or direct addresses), Tailscale Only never falls back to relays, and Settings > Networking gains Never Use Relays, a connection check, and Reset to Defaults ([#10437](https://github.com/manaflow-ai/cmux/pull/10437), [#11267](https://github.com/manaflow-ai/cmux/pull/11267), [#11961](https://github.com/manaflow-ai/cmux/pull/11961), [#9497](https://github.com/manaflow-ai/cmux/pull/9497), [#10294](https://github.com/manaflow-ai/cmux/pull/10294), [#10184](https://github.com/manaflow-ai/cmux/pull/10184)) -- thanks @azooz2003-bit!
- iOS (beta): Task Composer drafts, image and file attachments by paste, a workspace-group picker, and New Task always visible with an offline warning ([#10588](https://github.com/manaflow-ai/cmux/pull/10588), [#10536](https://github.com/manaflow-ai/cmux/pull/10536), [#10123](https://github.com/manaflow-ai/cmux/pull/10123), [#10476](https://github.com/manaflow-ai/cmux/pull/10476), [#9892](https://github.com/manaflow-ai/cmux/pull/9892), [#10291](https://github.com/manaflow-ai/cmux/pull/10291)) -- thanks @azooz2003-bit!
- iOS (beta): Sort By for All Computers, Move to Group, groups preserved under Recent Activity and across reconnects, exact unread counts, and reopening a workspace restores its last tab ([#9828](https://github.com/manaflow-ai/cmux/pull/9828), [#10709](https://github.com/manaflow-ai/cmux/pull/10709), [#9779](https://github.com/manaflow-ai/cmux/pull/9779), [#9960](https://github.com/manaflow-ai/cmux/pull/9960), [#9509](https://github.com/manaflow-ai/cmux/pull/9509), [#10791](https://github.com/manaflow-ai/cmux/pull/10791), [#11018](https://github.com/manaflow-ai/cmux/pull/11018), [#11188](https://github.com/manaflow-ai/cmux/pull/11188), [#11279](https://github.com/manaflow-ai/cmux/pull/11279)) -- thanks @azooz2003-bit!
- iOS (beta): grouped notifications with expandable history ([#11997](https://github.com/manaflow-ai/cmux/pull/11997), [#12010](https://github.com/manaflow-ai/cmux/pull/12010)), and onboarding runs after sign-in with a push-notification page and fits every viewport ([#10789](https://github.com/manaflow-ai/cmux/pull/10789), [#11310](https://github.com/manaflow-ai/cmux/pull/11310), [#11564](https://github.com/manaflow-ai/cmux/pull/11564), [#9489](https://github.com/manaflow-ai/cmux/pull/9489), [#11963](https://github.com/manaflow-ai/cmux/pull/11963), [#9891](https://github.com/manaflow-ai/cmux/pull/9891)) -- thanks @azooz2003-bit!
- iOS (beta): Markdown documents render with the Mac's viewer, with syntax highlighting, tables, task lists, images, and Mermaid ([#10638](https://github.com/manaflow-ai/cmux/pull/10638)); workspace and group action menus, synced custom icons, and more Mac surface types listed per workspace ([#9326](https://github.com/manaflow-ai/cmux/pull/9326), [`04ff18e`](https://github.com/manaflow-ai/cmux/commit/04ff18eea6ceb793252583e5c8f9df74b130a5e9)) -- thanks @azooz2003-bit!

### Changed
- iOS (beta): the phone-to-Mac transport is rebuilt on Iroh and is now the default on both devices; existing pairings carry over, and current iOS builds require cmux 0.64.23 or newer on the Mac, which the Computers list now says outright ([#10782](https://github.com/manaflow-ai/cmux/pull/10782), [#10889](https://github.com/manaflow-ai/cmux/pull/10889), [#11163](https://github.com/manaflow-ai/cmux/pull/11163), [#11874](https://github.com/manaflow-ai/cmux/pull/11874), [#11341](https://github.com/manaflow-ai/cmux/pull/11341), [#12275](https://github.com/manaflow-ai/cmux/pull/12275), [`a9d7d4e`](https://github.com/manaflow-ai/cmux/commit/a9d7d4ef7e8ba985178f96a54de3c5d987bc88ed), [`f8d17c0`](https://github.com/manaflow-ai/cmux/commit/f8d17c07bd7c83d590c413b745ef9aadfe54e2ac)) -- thanks @azooz2003-bit!
- iOS (beta): Simulator panes stream to the iPhone as a low-latency video lane with raw touch forwarding, quality presets, simulator switching, and Refresh and Recover ([#9401](https://github.com/manaflow-ai/cmux/pull/9401), [#9886](https://github.com/manaflow-ai/cmux/pull/9886), [#10563](https://github.com/manaflow-ai/cmux/pull/10563), [#10574](https://github.com/manaflow-ai/cmux/pull/10574), [#10595](https://github.com/manaflow-ai/cmux/pull/10595), [#11089](https://github.com/manaflow-ai/cmux/pull/11089)) -- thanks @azooz2003-bit!
- iOS (beta): New Browser creates and streams a real Mac browser pane; streamed pages get a first frame without reload, focus fields under taps, and stop stray backspace navigation ([#9577](https://github.com/manaflow-ai/cmux/pull/9577), [#9498](https://github.com/manaflow-ai/cmux/pull/9498), [#9729](https://github.com/manaflow-ai/cmux/pull/9729)) -- thanks @azooz2003-bit!
- iOS (beta): reconnecting is quiet (title-bar spinner, terminal stays interactive), and workspace state, selection, artifacts, and open terminals survive reconnects and Mac switches ([#10821](https://github.com/manaflow-ai/cmux/pull/10821), [#11879](https://github.com/manaflow-ai/cmux/pull/11879), [#12000](https://github.com/manaflow-ai/cmux/pull/12000), [#9979](https://github.com/manaflow-ai/cmux/pull/9979), [#10121](https://github.com/manaflow-ai/cmux/pull/10121), [#10010](https://github.com/manaflow-ai/cmux/pull/10010), [#11328](https://github.com/manaflow-ai/cmux/pull/11328), [`a028ba2`](https://github.com/manaflow-ai/cmux/commit/a028ba24e17a311f2023e91efc48a8e4a4555076)) -- thanks @azooz2003-bit!
- The Mac pairing window becomes Tailscale Pairing with a QR-first layout and an Iroh tab ([#9493](https://github.com/manaflow-ai/cmux/pull/9493), [#10498](https://github.com/manaflow-ai/cmux/pull/10498), [#10499](https://github.com/manaflow-ai/cmux/pull/10499), [#10502](https://github.com/manaflow-ai/cmux/pull/10502)), and the Settings > Mobile Pairing Port row describes both listeners ([#10659](https://github.com/manaflow-ai/cmux/pull/10659)) -- thanks @azooz2003-bit!
- Sidebar agent status (Running, Needs input, Idle, Error) is derived from a durable agent event journal instead of text heuristics ([#10490](https://github.com/manaflow-ai/cmux/pull/10490))
- Configured Ghostty colors no longer flip with app light/dark mode; only an untouched Ghostty config uses cmux's adaptive palette (`terminal.adaptiveDefaultTheme`), and surface-scoped theme reloads no longer leave white text on a light background ([#10205](https://github.com/manaflow-ai/cmux/pull/10205), [#9764](https://github.com/manaflow-ai/cmux/pull/9764)) -- thanks @CodeMarr for the report!
- Terminals in minimized, covered, or inactive-Space windows pause rendering and release their Metal swap chains, about 40 MB per surface ([#10815](https://github.com/manaflow-ai/cmux/pull/10815), [#10922](https://github.com/manaflow-ai/cmux/pull/10922))
- Ctrl+D on the last terminal always asks before quitting, and Cancel restarts a fresh shell in place ([#9492](https://github.com/manaflow-ai/cmux/pull/9492))
- Terminals honor the macOS Show scroll bars setting ([#10632](https://github.com/manaflow-ai/cmux/pull/10632)) -- thanks @mgol for the report!
- The browser toolbar keeps Design Mode, profile, theme, and Inspect in the row and moves Focus Mode and screenshots into a More menu ([#10460](https://github.com/manaflow-ai/cmux/pull/10460))
- Every Vault resume entry point uses the shell-free `cmux restore` path, and Vault rows drop onto terminal and browser panes through one router ([#9924](https://github.com/manaflow-ai/cmux/pull/9924), [#9964](https://github.com/manaflow-ai/cmux/pull/9964), [#10032](https://github.com/manaflow-ai/cmux/pull/10032))
- The inherited file-descriptor limit is raised at launch so shells and agents can open more than 256 files ([#12364](https://github.com/manaflow-ai/cmux/pull/12364)) -- thanks @sanshengai for the report!
- The updater moves to Sparkle 2.9.5 and explains when security software delays the updater helper ([`93cb0a8`](https://github.com/manaflow-ai/cmux/commit/93cb0a8a51e777fcbad8cb1210bc374c83695766))
- The main window keeps a 400pt minimum height on every resize path ([#11321](https://github.com/manaflow-ai/cmux/pull/11321)) -- thanks @azooz2003-bit!
- cmux TUI: child PTYs advertise `COLORTERM=truecolor` and default `TERM` to `xterm-ghostty` when its terminfo resolves, scrollback capacity inherits your Ghostty `scrollback-limit`, and startup no longer spawns `ghostty +show-config` ([#10429](https://github.com/manaflow-ai/cmux/pull/10429), [#10465](https://github.com/manaflow-ai/cmux/pull/10465), [#11173](https://github.com/manaflow-ai/cmux/pull/11173), [#11196](https://github.com/manaflow-ai/cmux/pull/11196), [#9738](https://github.com/manaflow-ai/cmux/pull/9738), [#10986](https://github.com/manaflow-ai/cmux/pull/10986))

### Fixed
- Fix workspace-switch latency ([#9244](https://github.com/manaflow-ai/cmux/pull/9244)), stale pane layers ghosting over the selected workspace ([#12414](https://github.com/manaflow-ai/cmux/pull/12414)), flicker and mis-sized nested splits on switch ([#12310](https://github.com/manaflow-ai/cmux/pull/12310)), transient PTY resizes during reveal ([#11528](https://github.com/manaflow-ai/cmux/pull/11528)), and sidebar-switch layout faults on macOS 15 ([#9854](https://github.com/manaflow-ai/cmux/pull/9854)) -- thanks @crizCraig, @zacplansky, and @ngsgh for the reports!
- Fix main-thread hangs from SwiftUI relayout during workspace and portal churn ([#12521](https://github.com/manaflow-ai/cmux/pull/12521)), sidebar drag validation ([#10552](https://github.com/manaflow-ai/cmux/pull/10552)), selectable-text rows ([#12056](https://github.com/manaflow-ai/cmux/pull/12056)), terminal teardown ([#9358](https://github.com/manaflow-ai/cmux/pull/9358)), large screenshot pastes ([#8838](https://github.com/manaflow-ai/cmux/pull/8838)), device-identity disk I/O on notification dismissal ([#12459](https://github.com/manaflow-ai/cmux/pull/12459), [#12513](https://github.com/manaflow-ai/cmux/pull/12513)), and title churn freezing Dock and Spaces ([#10510](https://github.com/manaflow-ai/cmux/pull/10510)) -- thanks @RobotZQ, @dazebug, and @AlanSyue for the reports!
- Fix idle CPU burn from uncached Ghostty logging setup ([#9368](https://github.com/manaflow-ai/cmux/pull/9368)), blank opener stderr bursts ([#9486](https://github.com/manaflow-ai/cmux/pull/9486)), the sidebar git-status watcher on large worktrees ([#10133](https://github.com/manaflow-ai/cmux/pull/10133)), and idle History menu rebuilds ([#10661](https://github.com/manaflow-ai/cmux/pull/10661)) -- thanks @jtsternberg, @bningdd, and @STRML for the reports!
- Fix crashes: SIGKILL from a freed inherited terminal surface ([#8656](https://github.com/manaflow-ai/cmux/pull/8656)) -- thanks @ejc3!; a Preferences crash on macOS 27 beta ([#12235](https://github.com/manaflow-ai/cmux/pull/12235)); cold PTY spawns wedging the app after CLI bursts ([#9796](https://github.com/manaflow-ai/cmux/pull/9796)); stale socket surface bindings ([#9333](https://github.com/manaflow-ai/cmux/pull/9333)); a main-thread stack overflow on long uptimes ([#9921](https://github.com/manaflow-ai/cmux/pull/9921)); CLI SIGPIPE and SIGABRT on closed pipes ([#12503](https://github.com/manaflow-ai/cmux/pull/12503)); an NSColor launch crash ([#10627](https://github.com/manaflow-ai/cmux/pull/10627)); a Cmd+Z stale undo target ([#12570](https://github.com/manaflow-ai/cmux/pull/12570)); a session snapshot restored after a crash instead of rotating away ([#10846](https://github.com/manaflow-ai/cmux/pull/10846)) -- thanks @thiagolopes-dev, @Morkeeth, @mekaser, and @Ccheng2729111 for the reports!
- Fix beachballs and freezes: Settings on Intel Macs ([#12155](https://github.com/manaflow-ai/cmux/pull/12155)), a wedged usernotificationsd ([#9630](https://github.com/manaflow-ai/cmux/pull/9630)), a diff viewer deadlock ([#9759](https://github.com/manaflow-ai/cmux/pull/9759)), a 4s reload-config freeze ([#10564](https://github.com/manaflow-ai/cmux/pull/10564)), Settings load rewriting UserDefaults on every launch ([#8631](https://github.com/manaflow-ai/cmux/pull/8631)) -- thanks @ejc3!, blank Vault and sidebar icons on Intel and macOS 15 ([#10764](https://github.com/manaflow-ai/cmux/pull/10764), [#12145](https://github.com/manaflow-ai/cmux/pull/12145)), and 8s+ hangs materializing SF Symbols ([#10591](https://github.com/manaflow-ai/cmux/pull/10591)) -- thanks @timothygray, @AlexDemzz, and @RaviTharuma for the reports!
- Fix pane tab drags: wide tabs ([#10035](https://github.com/manaflow-ai/cmux/pull/10035)), drags never starting ([#10038](https://github.com/manaflow-ai/cmux/pull/10038)), between-tab insertion ([#9765](https://github.com/manaflow-ai/cmux/pull/9765)), middle-index reorder ([`2141de5`](https://github.com/manaflow-ai/cmux/commit/2141de57224c08cbfa0fa2e5b92de8de9c448c73)), tabs opened from the file explorer ([#12164](https://github.com/manaflow-ai/cmux/pull/12164), [#12167](https://github.com/manaflow-ai/cmux/pull/12167)), stale drag sessions ([#10804](https://github.com/manaflow-ai/cmux/pull/10804)), and CLI tab reorder by index silently no-oping ([#8600](https://github.com/manaflow-ai/cmux/pull/8600)) -- thanks @ejc3!
- Fix sidebar workspace reorder wedging Mission Control and Spaces ([#9807](https://github.com/manaflow-ai/cmux/pull/9807), [#11186](https://github.com/manaflow-ai/cmux/pull/11186)) -- thanks @qyhfrank! -- thanks @1045245078 and @yonnee-kim for the reports! -- and opt main windows out of Full Screen Tile so WindowServer cannot freeze ([#12298](https://github.com/manaflow-ai/cmux/pull/12298)) -- thanks @adigunners for the report!
- Workspace groups: release on a collapsed group's header to drop into it ([#9992](https://github.com/manaflow-ai/cmux/pull/9992)) -- thanks @AvoChang!; pinned groups survive their last workspace closing ([#10662](https://github.com/manaflow-ai/cmux/pull/10662)); selecting a group header focuses its live anchor ([#10755](https://github.com/manaflow-ai/cmux/pull/10755)); pin tint ([#9519](https://github.com/manaflow-ai/cmux/pull/9519)) and stale row alignment ([`3f3748a`](https://github.com/manaflow-ai/cmux/commit/3f3748a32bf5e4dbeeff7ec7250c3c4010c5057d)) -- thanks @azooz2003-bit! -- thanks @addisonlynch for the report!
- Fix focus: closing an unfocused pane no longer steals focus ([#10021](https://github.com/manaflow-ai/cmux/pull/10021)), drag-to-split reconciliation ([#9754](https://github.com/manaflow-ai/cmux/pull/9754)), Copy Mode selection bleeding across panes ([#10363](https://github.com/manaflow-ai/cmux/pull/10363)), viewer find fields releasing keyboard input ([#11512](https://github.com/manaflow-ai/cmux/pull/11512)), and right-sidebar file drops taking focus ([#11059](https://github.com/manaflow-ai/cmux/pull/11059)) -- thanks @ytkimirti and @Grisu1963 for the reports!
- Dock panes: new terminals and browsers accept typing immediately ([#10340](https://github.com/manaflow-ai/cmux/pull/10340)), live tab titles ([#9340](https://github.com/manaflow-ai/cmux/pull/9340)), file drag-and-drop ([#9778](https://github.com/manaflow-ai/cmux/pull/9778)), mixed light/dark chrome ([#10149](https://github.com/manaflow-ai/cmux/pull/10149)), `background-opacity` ([#10562](https://github.com/manaflow-ai/cmux/pull/10562)), and every surface shortcut routes through the focused Dock ([#9566](https://github.com/manaflow-ai/cmux/pull/9566)); Dock agents resume across owner rotation ([#9266](https://github.com/manaflow-ai/cmux/pull/9266)) and Dock notifications clear on keyboard focus ([#9427](https://github.com/manaflow-ai/cmux/pull/9427)) -- thanks @jimmyliao for the report!
- Terminal input: SGR mouse events on the click that focuses a pane ([#11349](https://github.com/manaflow-ai/cmux/pull/11349)), Option-only shortcut bindings ([#10452](https://github.com/manaflow-ai/cmux/pull/10452)), bracketed paste framing that desynced Claude Code's input parser ([#9875](https://github.com/manaflow-ai/cmux/pull/9875)), phantom selection stuck to the cursor ([#1235](https://github.com/manaflow-ai/cmux/pull/1235)), double-click word selection during drag ([`46223d8`](https://github.com/manaflow-ai/cmux/commit/46223d82457d9628e606a0e49b3d9c60c5eec716)), and Cmd+C honoring `copy_to_clipboard` ([#11515](https://github.com/manaflow-ai/cmux/pull/11515)) -- thanks @majormedical8-coder, @kevin-beaulieu-zocdoc, @kellerriedel-cyber, and @Jeff31UK for the reports!
- Scroll position survives pane resize in scrollback ([#10489](https://github.com/manaflow-ai/cmux/pull/10489)), Korean NFC and NFD text uses one font ([#9808](https://github.com/manaflow-ai/cmux/pull/9808)), literal `~` in inserted paths ([#9734](https://github.com/manaflow-ai/cmux/pull/9734)), corrupted `PATH` bytes are dropped ([#12057](https://github.com/manaflow-ai/cmux/pull/12057)), bash `PROMPT_COMMAND` is no longer exported to child shells ([#11290](https://github.com/manaflow-ai/cmux/pull/11290)), trailing-slash URL detection ([#9874](https://github.com/manaflow-ai/cmux/pull/9874)), Cmd-click on a GitHub link no longer also reveals the repo in Finder ([#10454](https://github.com/manaflow-ai/cmux/pull/10454)), and `open <url>` routes to the built-in browser again ([#9781](https://github.com/manaflow-ai/cmux/pull/9781)) -- thanks @ddotz, @juliogc, @nikhilgarg-origin, @eattker, and @kojitakemoto for the reports!
- Sidebar rows: port badges retire when listeners exit ([#9324](https://github.com/manaflow-ai/cmux/pull/9324), [#10633](https://github.com/manaflow-ai/cmux/pull/10633)) -- thanks @mykmelez!; description links are clickable ([#8612](https://github.com/manaflow-ai/cmux/pull/8612)); double-click inline rename ([#9798](https://github.com/manaflow-ai/cmux/pull/9798)); clipped or overlapping rows after close, rename, resize, or reorder ([#10089](https://github.com/manaflow-ai/cmux/pull/10089), [#10396](https://github.com/manaflow-ai/cmux/pull/10396), [#10583](https://github.com/manaflow-ai/cmux/pull/10583), [#11242](https://github.com/manaflow-ai/cmux/pull/11242), [#10074](https://github.com/manaflow-ai/cmux/pull/10074)); missing Sign In and avatar icons on Intel Macs ([#12126](https://github.com/manaflow-ai/cmux/pull/12126)); white-on-white toolbar icons with translucent themes ([#10492](https://github.com/manaflow-ai/cmux/pull/10492)); unreadable links on the selected row ([#9613](https://github.com/manaflow-ai/cmux/pull/9613)) -- thanks @aloysbr, @grandmasteri, @XueyanZhang, @tleruitte, @WKRachel, and @grant-davidson for the reports!
- Windows and restore: closed windows no longer linger as ghosts that respawn shells ([#8567](https://github.com/manaflow-ai/cmux/pull/8567)), recovered windows persist in session snapshots ([#9749](https://github.com/manaflow-ai/cmux/pull/9749)), `cmux restore` no longer overwrites restored titles ([#9621](https://github.com/manaflow-ai/cmux/pull/9621)), native fullscreen refits after display changes ([#12178](https://github.com/manaflow-ai/cmux/pull/12178)), background attention no longer raises cmux under Stage Manager ([#9776](https://github.com/manaflow-ai/cmux/pull/9776)), invisible accessibility dialog windows no longer accumulate ([#9777](https://github.com/manaflow-ai/cmux/pull/9777)), and closing a workspace owned by another window ([#8753](https://github.com/manaflow-ai/cmux/pull/8753)) -- thanks @ejc3! -- thanks @dhruv-anand-aintech, @cjprescott, @nrhys2005, @artisticmedic, and @isseeeeey55 for the reports!
- Fix Google Sheets panes hanging at 100% CPU with the unsupported-browser banner ([#9482](https://github.com/manaflow-ai/cmux/pull/9482), [#9483](https://github.com/manaflow-ai/cmux/pull/9483), [#9536](https://github.com/manaflow-ai/cmux/pull/9536)) -- thanks @lintanghui! -- thanks @ajunge for the report!
- Fix browser crashes: WebContent attach on macOS 26 ([#12519](https://github.com/manaflow-ai/cmux/pull/12519)), a dropped navigation decision handler ([#10567](https://github.com/manaflow-ai/cmux/pull/10567)), the Copy Image callback ([#10665](https://github.com/manaflow-ai/cmux/pull/10665)), duplicate Google query parameters on context-menu download ([#10480](https://github.com/manaflow-ai/cmux/pull/10480)), DOMRect results in `browser.eval` on macOS 15 ([#12237](https://github.com/manaflow-ai/cmux/pull/12237)), and reentrant layout during automation ([#9773](https://github.com/manaflow-ai/cmux/pull/9773), [#9774](https://github.com/manaflow-ai/cmux/pull/9774)); restored browser tabs stay lightweight until shown ([#11006](https://github.com/manaflow-ai/cmux/pull/11006)) -- thanks @spiky02plateau, @yishu-ziyu, @lmy20160829-hash, and @WangRouna for the reports!
- Browser: honor `browser.urlsToAlwaysOpenExternally` for in-page links and popups ([#10634](https://github.com/manaflow-ai/cmux/pull/10634)) and scope `cookies clear --url` to the URL ([#10626](https://github.com/manaflow-ai/cmux/pull/10626)) -- thanks @grandmasteri for the reports!; trusted arrow keys from `browser.press` ([#11931](https://github.com/manaflow-ai/cmux/pull/11931)) -- thanks @LanceOlsen for the report!; absolute local paths in the omnibar open as files ([#10177](https://github.com/manaflow-ai/cmux/pull/10177)) -- thanks @gazzua for the report!; Cmd+Z and Cmd+Shift+Z in web page inputs ([#9794](https://github.com/manaflow-ai/cmux/pull/9794)) -- thanks @kimdane0115 for the report!; Downloads popover contrast ([#9744](https://github.com/manaflow-ai/cmux/pull/9744)), white toolbar controls on light chrome ([#10224](https://github.com/manaflow-ai/cmux/pull/10224)), the Dock divider next to a browser pane ([#10902](https://github.com/manaflow-ai/cmux/pull/10902)), and a new browser landing one slot short of the end ([#8705](https://github.com/manaflow-ai/cmux/pull/8705)) -- thanks @ejc3!
- Persistent SSH reconnect: wake and network-change reconnects no longer abort permanently ([#9966](https://github.com/manaflow-ai/cmux/pull/9966)), one PTY-channel fault no longer yields a false host-died verdict ([#9971](https://github.com/manaflow-ai/cmux/pull/9971)), disconnect-then-reconnect wedges ([#10328](https://github.com/manaflow-ai/cmux/pull/10328)), error floods replaced by bounded backoff ([#10327](https://github.com/manaflow-ai/cmux/pull/10327)), replayed terminal queries polluting the remote shell ([#10332](https://github.com/manaflow-ai/cmux/pull/10332)), input typed during an outage discarded instead of replayed garbled ([#10624](https://github.com/manaflow-ai/cmux/pull/10624)), stale tunnel callbacks tearing down a healthy replacement ([#12424](https://github.com/manaflow-ai/cmux/pull/12424)) -- thanks @teamleaderleo!, and the persistent daemon no longer kills live remote PTYs when its relay lease lapses ([#9760](https://github.com/manaflow-ai/cmux/pull/9760)) -- thanks @alloevil, @smoreg, and @oliver-mee for the reports!
- Remote daemon bootstrap verifies uploads instead of promoting a 0-byte `cmuxd-remote` ([#10555](https://github.com/manaflow-ai/cmux/pull/10555), [#10590](https://github.com/manaflow-ai/cmux/pull/10590)), works on slow links and past a wedged ControlMaster ([#10140](https://github.com/manaflow-ai/cmux/pull/10140)), skips a ~7.5s `ssh -G` wait ([#10361](https://github.com/manaflow-ai/cmux/pull/10361)), keeps the devcontainer `-t` flag in place ([#9772](https://github.com/manaflow-ai/cmux/pull/9772)), and `cmux mosh` reports the real bootstrap stage ([#10101](https://github.com/manaflow-ai/cmux/pull/10101)) -- thanks @zy-jordan and @AshotVantsyan for the reports!
- SSH sessions get `TERM=xterm-256color` instead of `xterm-ghostty` ([#12059](https://github.com/manaflow-ai/cmux/pull/12059)), remote tmux output no longer deadlocks the main thread ([#10441](https://github.com/manaflow-ai/cmux/pull/10441)), tmux 3.7b no longer spins at 100% CPU from redundant resizes ([#10142](https://github.com/manaflow-ai/cmux/pull/10142)), ssh-tmux sizing recovers after a peer detaches ([#9530](https://github.com/manaflow-ai/cmux/pull/9530)) -- thanks @HRXWEB!, CRLF session lists parse ([#8704](https://github.com/manaflow-ai/cmux/pull/8704)) -- thanks @ejc3!, stale SSH and daemon error lines retract after recovery ([#9472](https://github.com/manaflow-ai/cmux/pull/9472), [#10652](https://github.com/manaflow-ai/cmux/pull/10652)), unknown `ssh-session-attach` ids are rejected ([#10445](https://github.com/manaflow-ai/cmux/pull/10445)), the file explorer no longer lists the old local path through a new SSH connection ([#8595](https://github.com/manaflow-ai/cmux/pull/8595)) -- thanks @ejc3!, concurrent tmux `set-buffer` calls keep their buffers ([#11291](https://github.com/manaflow-ai/cmux/pull/11291)), and `display-message` fan-out no longer trips the rate limiter ([#12061](https://github.com/manaflow-ai/cmux/pull/12061)) -- thanks @fpigeonjr, @benfinklea, @T0mSIlver, @limoragni, @EtanHey, and @robinhur for the reports!
- Agent hooks: Claude's UserPromptSubmit and SessionEnd hooks no longer time out on every prompt ([#8537](https://github.com/manaflow-ai/cmux/pull/8537)) -- thanks @ShuntaH for the report!; Pi hook timeouts are configurable via `CMUX_PI_HOOK_TIMEOUT_MS` and failures no longer print JSON into the prompt ([#10130](https://github.com/manaflow-ai/cmux/pull/10130)); Grok session-start hooks resolve their target ([#10551](https://github.com/manaflow-ai/cmux/pull/10551))
- Claude: forked tabs keep their own session id ([#10175](https://github.com/manaflow-ai/cmux/pull/10175)), a custom Claude binary path no longer loops the wrapper at 100% CPU ([#10293](https://github.com/manaflow-ai/cmux/pull/10293)), no false needs-attention on SubagentStop ([#10335](https://github.com/manaflow-ai/cmux/pull/10335)), resume bindings survive Agent Hibernation ([#12176](https://github.com/manaflow-ai/cmux/pull/12176)), stale session summaries clear at prompt boundaries ([#11529](https://github.com/manaflow-ai/cmux/pull/11529)), and workspace auto-naming works with Claude Code 2.1.220 ([#9473](https://github.com/manaflow-ai/cmux/pull/9473)); Claude Teams teammate panes keep the login PATH, resume after relaunch, and are named from `--agent-name` ([#9731](https://github.com/manaflow-ai/cmux/pull/9731), [#10198](https://github.com/manaflow-ai/cmux/pull/10198), [#10356](https://github.com/manaflow-ai/cmux/pull/10356), [#10193](https://github.com/manaflow-ai/cmux/pull/10193)) -- thanks @theunderdark, @Daniel-Brestoiu, @evanjcosgrove, @debedb, @rocjay1, and @navidemad for the reports!
- Codex: duplicate hook channels and orphaned watchdogs ([#9780](https://github.com/manaflow-ai/cmux/pull/9780)), nested `codex exec` overwriting the parent resume binding ([#10100](https://github.com/manaflow-ai/cmux/pull/10100), [#10823](https://github.com/manaflow-ai/cmux/pull/10823)), premature completion notifications while a reviewer subagent runs ([#10838](https://github.com/manaflow-ai/cmux/pull/10838)), Codex Teams app-server leaks ([#10448](https://github.com/manaflow-ai/cmux/pull/10448)), hook injection with spaces in the home path ([#11968](https://github.com/manaflow-ai/cmux/pull/11968)), user `~/.codex/hooks.json` hooks keep running ([#12140](https://github.com/manaflow-ai/cmux/pull/12140)), and PermissionRequest raises the permission notification ([#9804](https://github.com/manaflow-ai/cmux/pull/9804)) -- thanks @smomen, @dhruvja, @robinhur, @dustingelegonya, and @MysterioGhub for the reports!
- Pi: notifications carry the session title ([#9452](https://github.com/manaflow-ai/cmux/pull/9452)) and stay quiet after interrupted turns ([#9451](https://github.com/manaflow-ai/cmux/pull/9451)), Fork Conversation appears for Bun and Nix launchers ([#9549](https://github.com/manaflow-ai/cmux/pull/9549)), reload replies no longer corrupt typing ([#11527](https://github.com/manaflow-ai/cmux/pull/11527)), resume bindings survive relaunch ([#12115](https://github.com/manaflow-ai/cmux/pull/12115)), and OMP subagents no longer mark the pane idle, so Agent Hibernation stops SIGHUPing live sessions ([#9800](https://github.com/manaflow-ai/cmux/pull/9800)) -- thanks @daniel-ospina, @ykessler, and @turygo for the reports!
- Kimi Code CLI hooks install in the config the CLI reads ([#10344](https://github.com/manaflow-ai/cmux/pull/10344)) -- thanks @smoreg!; OpenCode completion notifications accept both idle forms ([#12190](https://github.com/manaflow-ai/cmux/pull/12190)); `claude attach` passes through ([#10117](https://github.com/manaflow-ai/cmux/pull/10117)) -- thanks @sjiang647!; Escape in the TextBox interrupts a running agent ([#10959](https://github.com/manaflow-ai/cmux/pull/10959)) -- thanks @rudidev08 and @kiankyars for the reports!
- Autoresume no longer launches a second agent on a still-running session ([#11358](https://github.com/manaflow-ai/cmux/pull/11358)), scheduled Agent Hibernation reclaims idle live agents ([#10658](https://github.com/manaflow-ai/cmux/pull/10658)), aggregate child memory pressure warns and hibernates before compressor exhaustion ([#10773](https://github.com/manaflow-ai/cmux/pull/10773)), notification rings fail closed instead of landing on the focused pane ([#11224](https://github.com/manaflow-ai/cmux/pull/11224)), and repeated stops no longer re-ring after dismissal ([#11976](https://github.com/manaflow-ai/cmux/pull/11976)) -- thanks @KyleOps and @Carbrex for the reports!
- Updater: "no update available" shows as success in Attempt Update ([#9435](https://github.com/manaflow-ai/cmux/pull/9435)), cancelling a delayed update no longer strands Sparkle ([#12283](https://github.com/manaflow-ai/cmux/pull/12283)), and the passive update pill appears ([#12473](https://github.com/manaflow-ai/cmux/pull/12473))
- CLI: stale sockets rebind after an unclean exit ([#10058](https://github.com/manaflow-ai/cmux/pull/10058)), socket work runs off the main thread ([#10558](https://github.com/manaflow-ai/cmux/pull/10558)), CLI exit no longer blocks 2s on Sentry ([#10553](https://github.com/manaflow-ai/cmux/pull/10553)), the listener falls back to `/tmp` when the state directory is uncreatable ([#11050](https://github.com/manaflow-ai/cmux/pull/11050)) -- thanks @azooz2003-bit!, `surface resume set` rejects unknown flags ([#9477](https://github.com/manaflow-ai/cmux/pull/9477)), and the command palette finds branch short names ([#8578](https://github.com/manaflow-ai/cmux/pull/8578)) -- thanks @ejc3! -- thanks @nengqi, @MaciejCaputa, and @WTF-Am-ID for the reports!
- The file explorer shows git status for repos reached through a symlink ([#8577](https://github.com/manaflow-ai/cmux/pull/8577)) -- thanks @ejc3!, Markdown preview refreshes when the file is saved in an editor ([#10623](https://github.com/manaflow-ai/cmux/pull/10623)), blank Markdown viewers after resize ([#10474](https://github.com/manaflow-ai/cmux/pull/10474)), file drops ghosted after pane teardown ([#10359](https://github.com/manaflow-ai/cmux/pull/10359)), and file drags lagging with many workspaces ([#10783](https://github.com/manaflow-ai/cmux/pull/10783))
- iOS (beta): terminal typing latency ([#12001](https://github.com/manaflow-ai/cmux/pull/12001), [#12007](https://github.com/manaflow-ai/cmux/pull/12007)), row corruption in long sessions ([#10809](https://github.com/manaflow-ai/cmux/pull/10809), [#12485](https://github.com/manaflow-ai/cmux/pull/12485), [`65eee0e`](https://github.com/manaflow-ai/cmux/commit/65eee0ebb659bb0d1d6bb3f6dbeff7cf7dae4a6e)), intermittent freezes ([#10125](https://github.com/manaflow-ai/cmux/pull/10125)), main-thread hangs from replay decoding ([#11076](https://github.com/manaflow-ai/cmux/pull/11076)), scrolling stays responsive during streaming output ([`90bdd12`](https://github.com/manaflow-ai/cmux/commit/90bdd1223332d7ab47efa1af1e2bb1c9361b4961)), send progress and failure states ([#9723](https://github.com/manaflow-ai/cmux/pull/9723)), Dynamic Island clearance in landscape ([#10578](https://github.com/manaflow-ai/cmux/pull/10578)), photo-picker keyboard focus ([#9371](https://github.com/manaflow-ai/cmux/pull/9371)), diff-viewer fling momentum ([#9257](https://github.com/manaflow-ai/cmux/pull/9257)), and startup crashes in Ghostty init ([#10824](https://github.com/manaflow-ai/cmux/pull/10824), [#9252](https://github.com/manaflow-ai/cmux/pull/9252)) -- thanks @azooz2003-bit!
- iOS (beta): end-to-end push notification reliability ([#9319](https://github.com/manaflow-ai/cmux/pull/9319)), inline replies from push notifications reach the terminal ([`6720b98`](https://github.com/manaflow-ai/cmux/commit/6720b9859aed35ccf0d6bc250ffe9deb655d2a5a)), rows hidden for deleted workspaces ([#10055](https://github.com/manaflow-ai/cmux/pull/10055)), the workspace list keeps its scroll position ([#10488](https://github.com/manaflow-ai/cmux/pull/10488)) and stays smooth during agent updates ([#11956](https://github.com/manaflow-ai/cmux/pull/11956)), search results open inside the search tab ([#9820](https://github.com/manaflow-ai/cmux/pull/9820), [#11275](https://github.com/manaflow-ai/cmux/pull/11275)), email-code sign-in recovers unverified accounts ([#10029](https://github.com/manaflow-ai/cmux/pull/10029)), Files viewer errors name the real cause ([#9961](https://github.com/manaflow-ai/cmux/pull/9961)), What's New preloads before presenting ([#11333](https://github.com/manaflow-ai/cmux/pull/11333)), and bounded relay retries during outages ([`9b98fb0`](https://github.com/manaflow-ai/cmux/commit/9b98fb04ac159dc1f87b4c1699a35a689420a968)) -- thanks @azooz2003-bit! -- thanks @ismael-joffroy-chandoutis for the report!
- cmux TUI: status lines and diagnostics persist to a rolling `client.log` instead of painting over the screen ([#10486](https://github.com/manaflow-ai/cmux/pull/10486), [#10606](https://github.com/manaflow-ai/cmux/pull/10606), [#10954](https://github.com/manaflow-ai/cmux/pull/10954)); self-spawns survive in-place upgrades ([#10483](https://github.com/manaflow-ai/cmux/pull/10483)); failed reconnect checkpoints degrade gracefully ([#10484](https://github.com/manaflow-ai/cmux/pull/10484), [#10485](https://github.com/manaflow-ai/cmux/pull/10485), [#10501](https://github.com/manaflow-ai/cmux/pull/10501)); transport loss is reported instead of exiting 0 ([#11045](https://github.com/manaflow-ai/cmux/pull/11045), [#10937](https://github.com/manaflow-ai/cmux/pull/10937)); concurrent attaches no longer duplicate workspaces ([#11412](https://github.com/manaflow-ai/cmux/pull/11412)); durable exit receipts, cancellable reconnect waits, and snapshot-stable journal paging ([#11723](https://github.com/manaflow-ai/cmux/pull/11723), [#11673](https://github.com/manaflow-ai/cmux/pull/11673), [#11112](https://github.com/manaflow-ai/cmux/pull/11112), [#11711](https://github.com/manaflow-ai/cmux/pull/11711), [#11886](https://github.com/manaflow-ai/cmux/pull/11886)); dimensionless clients report as passive ([#11260](https://github.com/manaflow-ai/cmux/pull/11260)) -- thanks @eggpeat!; layout is derived from the rendered frame with immediate redraws ([#10958](https://github.com/manaflow-ai/cmux/pull/10958), [#10962](https://github.com/manaflow-ai/cmux/pull/10962), [#10984](https://github.com/manaflow-ai/cmux/pull/10984)) and lock-free resource selectors roughly double hook throughput ([#11630](https://github.com/manaflow-ai/cmux/pull/11630)); owner-only config and state, secret scrubbing, and bounded CDP queues ([#10990](https://github.com/manaflow-ai/cmux/pull/10990), [#10935](https://github.com/manaflow-ai/cmux/pull/10935), [#11396](https://github.com/manaflow-ai/cmux/pull/11396), [#11722](https://github.com/manaflow-ai/cmux/pull/11722), [#10983](https://github.com/manaflow-ai/cmux/pull/10983))

### Removed
- iOS (beta): the GUI agent chat pane ([#10576](https://github.com/manaflow-ai/cmux/pull/10576)), mobile toasts ([#10087](https://github.com/manaflow-ai/cmux/pull/10087)), the Switch Computer settings screen ([#9490](https://github.com/manaflow-ai/cmux/pull/9490)), and the Beta Features toggles ([#10291](https://github.com/manaflow-ai/cmux/pull/10291), [#10083](https://github.com/manaflow-ai/cmux/pull/10083)); Mac hide and unhide swipes become row toggles ([#9727](https://github.com/manaflow-ai/cmux/pull/9727), [#10645](https://github.com/manaflow-ai/cmux/pull/10645)) -- thanks @azooz2003-bit!

### Thanks to 119 contributors!

- [@1045245078](https://github.com/1045245078)
- [@acllm](https://github.com/acllm)
- [@addisonlynch](https://github.com/addisonlynch)
- [@adigunners](https://github.com/adigunners)
- [@ajunge](https://github.com/ajunge)
- [@AlanSyue](https://github.com/AlanSyue)
- [@AlexDemzz](https://github.com/AlexDemzz)
- [@alloevil](https://github.com/alloevil)
- [@aloysbr](https://github.com/aloysbr)
- [@artisticmedic](https://github.com/artisticmedic)
- [@AshotVantsyan](https://github.com/AshotVantsyan)
- [@austinywang](https://github.com/austinywang)
- [@AvoChang](https://github.com/AvoChang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@benfinklea](https://github.com/benfinklea)
- [@bningdd](https://github.com/bningdd)
- [@Carbrex](https://github.com/Carbrex)
- [@cassiexflowceo](https://github.com/cassiexflowceo)
- [@Ccheng2729111](https://github.com/Ccheng2729111)
- [@cjprescott](https://github.com/cjprescott)
- [@CodeMarr](https://github.com/CodeMarr)
- [@crizCraig](https://github.com/crizCraig)
- [@Daniel-Brestoiu](https://github.com/Daniel-Brestoiu)
- [@daniel-ospina](https://github.com/daniel-ospina)
- [@dazebug](https://github.com/dazebug)
- [@ddotz](https://github.com/ddotz)
- [@debedb](https://github.com/debedb)
- [@dhruv-anand-aintech](https://github.com/dhruv-anand-aintech)
- [@dhruvja](https://github.com/dhruvja)
- [@DonaldoDes](https://github.com/DonaldoDes)
- [@dustingelegonya](https://github.com/dustingelegonya)
- [@eattker](https://github.com/eattker)
- [@eggpeat](https://github.com/eggpeat)
- [@ejc3](https://github.com/ejc3)
- [@EtanHey](https://github.com/EtanHey)
- [@evanjcosgrove](https://github.com/evanjcosgrove)
- [@fbartho](https://github.com/fbartho)
- [@fpigeonjr](https://github.com/fpigeonjr)
- [@gazzua](https://github.com/gazzua)
- [@grandmasteri](https://github.com/grandmasteri)
- [@grant-davidson](https://github.com/grant-davidson)
- [@Grisu1963](https://github.com/Grisu1963)
- [@haung921209](https://github.com/haung921209)
- [@HRXWEB](https://github.com/HRXWEB)
- [@hummer98](https://github.com/hummer98)
- [@ismael-joffroy-chandoutis](https://github.com/ismael-joffroy-chandoutis)
- [@isseeeeey55](https://github.com/isseeeeey55)
- [@Jeff31UK](https://github.com/Jeff31UK)
- [@jimmyliao](https://github.com/jimmyliao)
- [@joelt4n](https://github.com/joelt4n)
- [@jtsternberg](https://github.com/jtsternberg)
- [@juliogc](https://github.com/juliogc)
- [@justincrich](https://github.com/justincrich)
- [@kellerriedel-cyber](https://github.com/kellerriedel-cyber)
- [@kenifxyz](https://github.com/kenifxyz)
- [@kevin-beaulieu-zocdoc](https://github.com/kevin-beaulieu-zocdoc)
- [@keyserfaty](https://github.com/keyserfaty)
- [@kiankyars](https://github.com/kiankyars)
- [@kimdane0115](https://github.com/kimdane0115)
- [@kojitakemoto](https://github.com/kojitakemoto)
- [@KyleOps](https://github.com/KyleOps)
- [@LanceOlsen](https://github.com/LanceOlsen)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@limoragni](https://github.com/limoragni)
- [@lintanghui](https://github.com/lintanghui)
- [@lmy20160829-hash](https://github.com/lmy20160829-hash)
- [@MaciejCaputa](https://github.com/MaciejCaputa)
- [@majormedical8-coder](https://github.com/majormedical8-coder)
- [@mcorcelle](https://github.com/mcorcelle)
- [@mekaser](https://github.com/mekaser)
- [@mengyang0007-dev](https://github.com/mengyang0007-dev)
- [@mgol](https://github.com/mgol)
- [@Morkeeth](https://github.com/Morkeeth)
- [@mykmelez](https://github.com/mykmelez)
- [@MysterioGhub](https://github.com/MysterioGhub)
- [@navidemad](https://github.com/navidemad)
- [@nengqi](https://github.com/nengqi)
- [@ngsgh](https://github.com/ngsgh)
- [@nikhilgarg-origin](https://github.com/nikhilgarg-origin)
- [@nrhys2005](https://github.com/nrhys2005)
- [@oliver-mee](https://github.com/oliver-mee)
- [@omarshahine](https://github.com/omarshahine)
- [@owenjohnson](https://github.com/owenjohnson)
- [@PreziosiRaffaele](https://github.com/PreziosiRaffaele)
- [@qyhfrank](https://github.com/qyhfrank)
- [@RaviTharuma](https://github.com/RaviTharuma)
- [@RemiKalbe](https://github.com/RemiKalbe)
- [@robinhur](https://github.com/robinhur)
- [@RobotZQ](https://github.com/RobotZQ)
- [@rocjay1](https://github.com/rocjay1)
- [@rudidev08](https://github.com/rudidev08)
- [@sanshengai](https://github.com/sanshengai)
- [@SerkanSipahi](https://github.com/SerkanSipahi)
- [@ShuntaH](https://github.com/ShuntaH)
- [@SimonAB](https://github.com/SimonAB)
- [@sjiang647](https://github.com/sjiang647)
- [@smomen](https://github.com/smomen)
- [@smoreg](https://github.com/smoreg)
- [@spiky02plateau](https://github.com/spiky02plateau)
- [@STRML](https://github.com/STRML)
- [@T0mSIlver](https://github.com/T0mSIlver)
- [@teamleaderleo](https://github.com/teamleaderleo)
- [@theunderdark](https://github.com/theunderdark)
- [@thiagolopes-dev](https://github.com/thiagolopes-dev)
- [@timothygray](https://github.com/timothygray)
- [@tleruitte](https://github.com/tleruitte)
- [@turygo](https://github.com/turygo)
- [@vystrcild](https://github.com/vystrcild)
- [@WangRouna](https://github.com/WangRouna)
- [@WKRachel](https://github.com/WKRachel)
- [@WTF-Am-ID](https://github.com/WTF-Am-ID)
- [@XueyanZhang](https://github.com/XueyanZhang)
- [@yishu-ziyu](https://github.com/yishu-ziyu)
- [@ykessler](https://github.com/ykessler)
- [@yonnee-kim](https://github.com/yonnee-kim)
- [@ytkimirti](https://github.com/ytkimirti)
- [@zacplansky](https://github.com/zacplansky)
- [@zelig81](https://github.com/zelig81)
- [@zy-jordan](https://github.com/zy-jordan)

## [0.64.22] - 2026-08-03

### Fixed
- Fix a crash seconds after launch on Intel Macs; cmux is now the only process-wide crash handler, and embedded GhosttyKit no longer links Ghostty's native Sentry initializer ([#9436](https://github.com/manaflow-ai/cmux/pull/9436))
- Fix `cmux ssh <host>` failing immediately with a shell syntax error from the generated startup script ([#9425](https://github.com/manaflow-ai/cmux/pull/9425)) -- thanks @KousukeUchiyama for the report!
- Clear Dock notifications when you focus the pane that raised them ([#9418](https://github.com/manaflow-ai/cmux/pull/9418))
- Keep a restored Claude agent on its own account instead of falling back to the ambient one ([#9419](https://github.com/manaflow-ai/cmux/pull/9419)) -- thanks @seanyoungberg for the report!
- Stop bash shell integration printing `cannot overwrite existing file` on every prompt under `set -o noclobber` ([#9420](https://github.com/manaflow-ai/cmux/pull/9420)) -- thanks @8bit-void for the report!
- Fail closed when `close` or `respawn-pane` is given an explicit `--surface` that no longer exists, instead of acting on a different live surface ([#9422](https://github.com/manaflow-ai/cmux/pull/9422)) -- thanks @PhilipPinckaers for the report!

### Thanks to 5 contributors!

- [@8bit-void](https://github.com/8bit-void)
- [@austinywang](https://github.com/austinywang)
- [@KousukeUchiyama](https://github.com/KousukeUchiyama)
- [@PhilipPinckaers](https://github.com/PhilipPinckaers)
- [@seanyoungberg](https://github.com/seanyoungberg)

## [0.64.21] - 2026-08-02

### Added
- Native iPhone and iPad Simulator panes, with their own commands and automation ([#7857](https://github.com/manaflow-ai/cmux/pull/7857))
- First-class Mosh transport for remote workspaces ([#8442](https://github.com/manaflow-ai/cmux/pull/8442))
- Workspace-wide terminal font zoom on Cmd+Ctrl+= / Cmd+Ctrl+- / Cmd+Ctrl+0 ([#8791](https://github.com/manaflow-ai/cmux/pull/8791)), and per-tab zoom now persists across restarts ([#8543](https://github.com/manaflow-ai/cmux/pull/8543))
- Cmd+Shift+T reopens the last closed item ([#9132](https://github.com/manaflow-ai/cmux/pull/9132))
- Cmd+[ and Cmd+] traverse global workspace focus history, and pane cycling becomes rebindable ([#9329](https://github.com/manaflow-ai/cmux/pull/9329)) -- thanks @azooz2003-bit! -- alongside a workspace-only focus history setting ([#8654](https://github.com/manaflow-ai/cmux/pull/8654))
- Move active surfaces between panes with automatic directional splits ([#8764](https://github.com/manaflow-ai/cmux/pull/8764)); `goto_split:previous` and `goto_split:next` cycle through every pane with wrapping ([#2639](https://github.com/manaflow-ai/cmux/pull/2639)) -- thanks @mykmelez!
- Dock panes persist across session restore ([#8690](https://github.com/manaflow-ai/cmux/pull/8690)), with full Dock surface runtime parity ([#8782](https://github.com/manaflow-ai/cmux/pull/8782))
- Reopen closed workspaces with sticky repo identity ([#8841](https://github.com/manaflow-ai/cmux/pull/8841))
- Target browser profiles from the CLI ([#8874](https://github.com/manaflow-ai/cmux/pull/8874)), and Command-clicked HTML files render in browser panes ([#9096](https://github.com/manaflow-ai/cmux/pull/9096))
- Sidebar account and mobile pairing controls ([#8354](https://github.com/manaflow-ai/cmux/pull/8354)); sidebar metadata renders Markdown links ([#8663](https://github.com/manaflow-ai/cmux/pull/8663)) -- thanks @djova!
- Notification feed read state is a leading swipe with mark-unread ([#8868](https://github.com/manaflow-ai/cmux/pull/8868)) -- thanks @azooz2003-bit!
- Idle background agents hibernate under critical memory pressure even when routine Agent Hibernation is off ([#9090](https://github.com/manaflow-ai/cmux/pull/9090))
- `cmux restore` runs without a shell ([#9265](https://github.com/manaflow-ai/cmux/pull/9265))
- iOS (beta): stream Mac browser panes to the phone, interactive and pixel-perfect, with dialogs mirrored ([#8298](https://github.com/manaflow-ai/cmux/pull/8298)) -- thanks @azooz2003-bit!
- iOS (beta): chronological notification feed ([#8210](https://github.com/manaflow-ai/cmux/pull/8210)) -- thanks @azooz2003-bit!
- iOS (beta): launch agent workspaces straight from the task composer ([#7670](https://github.com/manaflow-ai/cmux/pull/7670))
- iOS (beta): Tailscale connection method opt-in with QR-authorized pairing ([#9247](https://github.com/manaflow-ai/cmux/pull/9247)) -- thanks @azooz2003-bit!
- iOS (beta): haptic feedback setting ([#8797](https://github.com/manaflow-ai/cmux/pull/8797)), Open Folders on Tap ([#8524](https://github.com/manaflow-ai/cmux/pull/8524)), unified animated toasts ([#8376](https://github.com/manaflow-ai/cmux/pull/8376)), and workspace identity customization ([#8636](https://github.com/manaflow-ai/cmux/pull/8636)) -- thanks @azooz2003-bit!

### Changed
- Workspace initial commands launch through your login shell ([#8801](https://github.com/manaflow-ai/cmux/pull/8801)) -- thanks @azooz2003-bit! -- and auto-resume uses the normal terminal shell ([#8837](https://github.com/manaflow-ai/cmux/pull/8837))
- iOS (beta): the phone-to-Mac transport is rebuilt on one connectivity authority, with authenticated discovery, named disconnect reasons, and relay-credential rollover ([#9284](https://github.com/manaflow-ai/cmux/pull/9284), [#8840](https://github.com/manaflow-ai/cmux/pull/8840), [#8716](https://github.com/manaflow-ai/cmux/pull/8716), [#8494](https://github.com/manaflow-ai/cmux/pull/8494)) -- thanks @azooz2003-bit!
- iOS (beta): terminal scrolling is local and smooth on screen-anchored render grids ([#8860](https://github.com/manaflow-ai/cmux/pull/8860)) -- thanks @azooz2003-bit!
- iOS (beta): state sync v2 replaces the invalidate-and-refetch loop with per-record deltas ([#8284](https://github.com/manaflow-ai/cmux/pull/8284)) -- thanks @azooz2003-bit!
- iOS (beta): onboarding is rebuilt around a live agent handoff ([#8418](https://github.com/manaflow-ai/cmux/pull/8418)), as a swipeable tour ([#9158](https://github.com/manaflow-ai/cmux/pull/9158)) with a Game of Life backdrop on every page ([#8880](https://github.com/manaflow-ai/cmux/pull/8880)) -- thanks @azooz2003-bit!
- iOS (beta): removing a Mac from a phone hides it for that phone only, instead of deleting it everywhere ([#8760](https://github.com/manaflow-ai/cmux/pull/8760), [#8778](https://github.com/manaflow-ai/cmux/pull/8778)) -- thanks @azooz2003-bit!

### Fixed
- Fix leaked `openThread` loops burning ~90% of cmux idle CPU ([#8851](https://github.com/manaflow-ai/cmux/pull/8851))
- Fix workspace-switch renderer freezes ([#8793](https://github.com/manaflow-ai/cmux/pull/8793)), reclaim hidden Ghostty renderer memory ([#8998](https://github.com/manaflow-ai/cmux/pull/8998)), and fix the Vault sidebar beachball at large session counts ([#8680](https://github.com/manaflow-ai/cmux/pull/8680))
- Fix Vim Mode cursor and selection rendering ([#8995](https://github.com/manaflow-ai/cmux/pull/8995))
- Fix TextBox IME composition rendering ([#8688](https://github.com/manaflow-ai/cmux/pull/8688))
- Fix zsh prompt wrap spacer lines by letting Ghostty own prompt layout ([#8964](https://github.com/manaflow-ai/cmux/pull/8964))
- Fix Settings and main window zombies under AeroSpace ([#8513](https://github.com/manaflow-ai/cmux/pull/8513)) -- thanks @fml09!
- Fix a Debug-build crash on macOS 26.5 from non-finite sidebar divider coordinates ([#9156](https://github.com/manaflow-ai/cmux/pull/9156)) -- thanks @oscarbrey!
- Fix Mermaid diagrams double-scaling under viewer zoom ([#8914](https://github.com/manaflow-ai/cmux/pull/8914)), restore the focused-read indicator after a surface-scoped mark-read ([#8927](https://github.com/manaflow-ai/cmux/pull/8927)), keep Pi launch arguments when resuming a restored session ([#8912](https://github.com/manaflow-ai/cmux/pull/8912)), and import appearance at Settings store init instead of live-applying it ([#8913](https://github.com/manaflow-ai/cmux/pull/8913)) -- thanks @ejc3!
- Notify only after the Pi agent settles ([#8574](https://github.com/manaflow-ai/cmux/pull/8574)) -- thanks @mrohan-sq!
- Tear down remote daemon PTY sessions once ([#8643](https://github.com/manaflow-ai/cmux/pull/8643)) -- thanks @ejc3! -- and support `respawn-pane` in the Go relay tmux compatibility layer ([#8660](https://github.com/manaflow-ai/cmux/pull/8660)) -- thanks @bencollins2!
- Exclude `.attrib` from watched filesystem events ([#8659](https://github.com/manaflow-ai/cmux/pull/8659)) -- thanks @varomorf!
- Preserve surface IDs in workstream events ([#8703](https://github.com/manaflow-ai/cmux/pull/8703)) -- thanks @revanthreddy-hai!
- Stop the sidebar PR poller from re-downloading every repo's full PR list on each poll ([#8521](https://github.com/manaflow-ai/cmux/pull/8521)) -- thanks @joshfree!
- Restore Codex ([#9370](https://github.com/manaflow-ai/cmux/pull/9370)), Kimi Code ([#8584](https://github.com/manaflow-ai/cmux/pull/8584)), Grok ([#9382](https://github.com/manaflow-ai/cmux/pull/9382)), and Pi ([#9399](https://github.com/manaflow-ai/cmux/pull/9399)) sessions across relaunch, and stop duplicate agent resumes ([#8619](https://github.com/manaflow-ai/cmux/pull/8619))
- ssh-tmux: fix focus after single-pane promotion ([#9020](https://github.com/manaflow-ai/cmux/pull/9020)), named-key encoding for the remote `TERM` ([#9273](https://github.com/manaflow-ai/cmux/pull/9273)), and terminal replies leaking into reattached panes ([#9272](https://github.com/manaflow-ai/cmux/pull/9272)); fix workspace shortcuts from hosted tmux terminals ([#8621](https://github.com/manaflow-ai/cmux/pull/8621))
- Fix SSH relay deadlock after app restart ([#9105](https://github.com/manaflow-ai/cmux/pull/9105)), stale SSH workspace connection status ([#9085](https://github.com/manaflow-ai/cmux/pull/9085)), remote PTY `PATH` inherited from cmuxd ([#8677](https://github.com/manaflow-ai/cmux/pull/8677)), and login-shell resolution before terminal spawn ([#8681](https://github.com/manaflow-ai/cmux/pull/8681))
- Fix sidebar reopen cutoff render ([#8626](https://github.com/manaflow-ai/cmux/pull/8626)), row clipping during height-changing reorder ([#9189](https://github.com/manaflow-ai/cmux/pull/9189)), idle layout livelock ([#8532](https://github.com/manaflow-ai/cmux/pull/8532)), and status URL clicks ([#8528](https://github.com/manaflow-ai/cmux/pull/8528))
- Fix Dock paste routing to the selected terminal ([#9112](https://github.com/manaflow-ai/cmux/pull/9112)), Dock terminal working-directory inheritance ([#8691](https://github.com/manaflow-ai/cmux/pull/8691)), and Cmd-click link opening in Dock terminals ([#8594](https://github.com/manaflow-ai/cmux/pull/8594))
- Browser: fix navigation for terminal-wrapped URL pastes ([#8601](https://github.com/manaflow-ai/cmux/pull/8601)), automation recovery after load failures ([#8548](https://github.com/manaflow-ai/cmux/pull/8548)), partial blank screenshots ([#9281](https://github.com/manaflow-ai/cmux/pull/9281)), and blurred Google Sheets canvas rendering ([#8697](https://github.com/manaflow-ai/cmux/pull/8697))
- Fix inline code escaping in the Markdown viewer ([#9274](https://github.com/manaflow-ai/cmux/pull/9274)) and composer attachment thumbnail re-rasterization ([#8817](https://github.com/manaflow-ai/cmux/pull/8817))
- Fix renderer presentation for background-created surfaces ([#8540](https://github.com/manaflow-ai/cmux/pull/8540)) and stale semantic prompts duplicating inline TUI frames ([#9275](https://github.com/manaflow-ai/cmux/pull/9275))
- Fix workspace group anchor numbering ([#9176](https://github.com/manaflow-ai/cmux/pull/9176)); closing a group's anchor keeps the group instead of scattering its members to the root ([#8925](https://github.com/manaflow-ai/cmux/pull/8925))
- Preserve workspace IDs across session restore ([#8695](https://github.com/manaflow-ai/cmux/pull/8695)) and restored resume workspace titles ([#8687](https://github.com/manaflow-ai/cmux/pull/8687)); fit same-display restored windows to visible bounds ([#8675](https://github.com/manaflow-ai/cmux/pull/8675))
- Fix a `DispatchWorkItem` chain stack overflow ([#8615](https://github.com/manaflow-ai/cmux/pull/8615)) and subprocess pipe descriptor leaks ([#9187](https://github.com/manaflow-ai/cmux/pull/9187))
- iOS (beta): preserve terminal input ordering under fast typing ([#8682](https://github.com/manaflow-ai/cmux/pull/8682)), scroll position across mid-stream verified replays ([#9032](https://github.com/manaflow-ai/cmux/pull/9032)), and keyboard focus after the photo picker ([#9287](https://github.com/manaflow-ai/cmux/pull/9287)) -- thanks @azooz2003-bit!
- iOS (beta): fix a startup crash from sentry-init racing environ mutation ([#9238](https://github.com/manaflow-ai/cmux/pull/9238)) and TestFlight crash paths ([#9034](https://github.com/manaflow-ai/cmux/pull/9034))
- iOS (beta): fix workspace-list scroll stutter from live updates ([#9139](https://github.com/manaflow-ai/cmux/pull/9139)), and make the notification feed scroll fast with thousands of items ([#9141](https://github.com/manaflow-ai/cmux/pull/9141)) -- thanks @azooz2003-bit!

### Thanks to 13 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@bencollins2](https://github.com/bencollins2)
- [@djova](https://github.com/djova)
- [@ejc3](https://github.com/ejc3)
- [@fml09](https://github.com/fml09)
- [@joshfree](https://github.com/joshfree)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@mrohan-sq](https://github.com/mrohan-sq)
- [@mykmelez](https://github.com/mykmelez)
- [@oscarbrey](https://github.com/oscarbrey)
- [@revanthreddy-hai](https://github.com/revanthreddy-hai)
- [@varomorf](https://github.com/varomorf)

## [0.64.20] - 2026-07-19

### Added
- Native AppKit workspace sidebar, now on by default: faster scrolling, precise hover and selection, and full settings fidelity ([#8270](https://github.com/manaflow-ai/cmux/pull/8270), [#8433](https://github.com/manaflow-ai/cmux/pull/8433), [#8366](https://github.com/manaflow-ai/cmux/pull/8366), [#8390](https://github.com/manaflow-ai/cmux/pull/8390), [#8415](https://github.com/manaflow-ai/cmux/pull/8415), [#8432](https://github.com/manaflow-ai/cmux/pull/8432), [#8450](https://github.com/manaflow-ai/cmux/pull/8450)) -- thanks @azooz2003-bit!
- Browser Design Mode: visually edit pages in the browser pane, annotate elements, and hand the changes to an agent ([#8034](https://github.com/manaflow-ai/cmux/pull/8034), [#8393](https://github.com/manaflow-ai/cmux/pull/8393))
- Forward mouse input to TUI applications running in the terminal ([#7759](https://github.com/manaflow-ai/cmux/pull/7759))
- Surface and workspace reorder shortcuts ([#8080](https://github.com/manaflow-ai/cmux/pull/8080))
- Session content width setting, and the previous width ceiling is removed ([#8222](https://github.com/manaflow-ai/cmux/pull/8222), [#8338](https://github.com/manaflow-ai/cmux/pull/8338))
- Attach images to todos ([#8117](https://github.com/manaflow-ai/cmux/pull/8117)) -- thanks @azooz2003-bit!
- OpenCode: Fork Conversation from the tab context menu ([#8140](https://github.com/manaflow-ai/cmux/pull/8140))
- Resize browser pane viewports ([#8072](https://github.com/manaflow-ai/cmux/pull/8072))
- CLI: `cmux ssh` accepts an initial remote command ([#8439](https://github.com/manaflow-ai/cmux/pull/8439))
- Share native SSH connections per host ([#8308](https://github.com/manaflow-ai/cmux/pull/8308))
- Notify on fatal Codex turn errors ([#8170](https://github.com/manaflow-ai/cmux/pull/8170))
- iOS (beta): files gallery with folders, previews, and a streaming viewer ([#8287](https://github.com/manaflow-ai/cmux/pull/8287)) -- thanks @azooz2003-bit!

### Changed
- Update pill installs are causal and fail visibly instead of silently ([#8375](https://github.com/manaflow-ai/cmux/pull/8375))
- The sidebar scroll indicator shows only while scrolling ([#7976](https://github.com/manaflow-ai/cmux/pull/7976))
- Group cmux TUI context menu actions ([#8225](https://github.com/manaflow-ai/cmux/pull/8225))
- Reap the persistent SSH daemon when its workspace closes ([#8073](https://github.com/manaflow-ai/cmux/pull/8073))
- Tighten terminal textbox top spacing ([#8322](https://github.com/manaflow-ai/cmux/pull/8322))

### Fixed
- Preserve Codex YOLO mode across session restore and resume repair ([#8133](https://github.com/manaflow-ai/cmux/pull/8133), [#8045](https://github.com/manaflow-ai/cmux/pull/8045))
- Preserve Pi sessions after workspace restore ([#7628](https://github.com/manaflow-ai/cmux/pull/7628)) -- thanks @silouanwright!
- Fix Pi and OMP fork actions in tab context menus ([#8173](https://github.com/manaflow-ai/cmux/pull/8173))
- Fix Cmd-click for soft-wrapped URLs ([#8110](https://github.com/manaflow-ai/cmux/pull/8110))
- Fix typing latency from title churn ([#8084](https://github.com/manaflow-ai/cmux/pull/8084), [#8155](https://github.com/manaflow-ai/cmux/pull/8155))
- Fix a sidebar scroll layout livelock ([#8211](https://github.com/manaflow-ai/cmux/pull/8211)) and sidebar GitHub polling regressions ([#8226](https://github.com/manaflow-ai/cmux/pull/8226), [#8190](https://github.com/manaflow-ai/cmux/pull/8190))
- Replace per-row sidebar hover reconcilers with a single pointer owner ([#8067](https://github.com/manaflow-ai/cmux/pull/8067)) -- thanks @azooz2003-bit!
- Fix Dock split rendering and shortcut routing ([#8142](https://github.com/manaflow-ai/cmux/pull/8142))
- Fix tmux mirror pane sizing and divider drag synchronization ([#7996](https://github.com/manaflow-ai/cmux/pull/7996)) -- thanks @ejc3!
- Fix new-surface targeting and tab rename for remote tmux panes ([#8403](https://github.com/manaflow-ai/cmux/pull/8403), [#8404](https://github.com/manaflow-ai/cmux/pull/8404)); fix ssh-tmux lifecycle and window-focus routing ([#8405](https://github.com/manaflow-ai/cmux/pull/8405), [#8402](https://github.com/manaflow-ai/cmux/pull/8402))
- SSH: clear the auth marker after successful startup ([#8410](https://github.com/manaflow-ai/cmux/pull/8410)); fix the Ghostty SSH wrapper path in embedded app bundles ([#8109](https://github.com/manaflow-ai/cmux/pull/8109))
- Coalesce terminal resizes during split-divider drags ([#8240](https://github.com/manaflow-ai/cmux/pull/8240))
- Fix interaction paths in capped session panes ([#8250](https://github.com/manaflow-ai/cmux/pull/8250))
- Fix automatic terminal top inset ([#8168](https://github.com/manaflow-ai/cmux/pull/8168))
- Fix Files panel contrast across appearances ([#8290](https://github.com/manaflow-ai/cmux/pull/8290))
- Fix inconsistent table border thickness ([#8193](https://github.com/manaflow-ai/cmux/pull/8193))
- Fix a visible popover resize crash ([#8115](https://github.com/manaflow-ai/cmux/pull/8115)) -- thanks @azooz2003-bit! -- and update-popover resize reentrancy ([#8195](https://github.com/manaflow-ai/cmux/pull/8195))
- Bound overflowing confirmation dialog content ([#8296](https://github.com/manaflow-ai/cmux/pull/8296))
- Fix Settings shortcut display for legacy overrides ([#8091](https://github.com/manaflow-ai/cmux/pull/8091))
- Browser: fix Space key handling ([#8079](https://github.com/manaflow-ai/cmux/pull/8079)), numeric eval formatting ([#8077](https://github.com/manaflow-ai/cmux/pull/8077)), and wedged automation recovery ([#8094](https://github.com/manaflow-ai/cmux/pull/8094))
- iOS (beta): authenticated Iroh transport with cold-start retries and stale-session recovery ([#7908](https://github.com/manaflow-ai/cmux/pull/7908), [#8181](https://github.com/manaflow-ai/cmux/pull/8181), [#8286](https://github.com/manaflow-ai/cmux/pull/8286), [#8196](https://github.com/manaflow-ai/cmux/pull/8196), [#8424](https://github.com/manaflow-ai/cmux/pull/8424)) -- thanks @azooz2003-bit!
- iOS (beta): match terminal themes across chrome and live reloads ([#7919](https://github.com/manaflow-ai/cmux/pull/7919))
- iOS (beta): smooth workspace-list scrolling with exact row heights ([#8186](https://github.com/manaflow-ai/cmux/pull/8186)); fix reconnect and build isolation ([#8299](https://github.com/manaflow-ai/cmux/pull/8299)) -- thanks @azooz2003-bit!

### Thanks to 5 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@ejc3](https://github.com/ejc3)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@silouanwright](https://github.com/silouanwright)

## [0.64.19] - 2026-07-14

### Fixed
- Fix overflowed tab bar scrolling to the wrong place, right-edge tabs hiding their close buttons, and a misaligned active-tab indicator ([#8071](https://github.com/manaflow-ai/cmux/pull/8071))
- Preserve the Claude Code permission mode when restoring, resuming, or forking a session, including interactively chosen auto-accept/plan/bypass modes; stop a one-word prompt after a boolean flag from being replayed on resume ([#8070](https://github.com/manaflow-ai/cmux/pull/8070))

### Thanks to 1 contributor!

- [@austinywang](https://github.com/austinywang)

## [0.64.18] - 2026-07-14

### Added
- Saved workspace layouts: capture the current split arrangement as a named layout, reopen it from the + menu, and set a default layout for new workspaces ([#7414](https://github.com/manaflow-ai/cmux/pull/7414), [#7354](https://github.com/manaflow-ai/cmux/pull/7354)) -- thanks @azooz2003-bit!
- Fork Conversation from an agent terminal's context menu into a new split, tab, or workspace ([#7259](https://github.com/manaflow-ai/cmux/pull/7259))
- Manual SSH reconnect: press Enter in a disconnected pane, or use the Reconnect Pane menu ([#7250](https://github.com/manaflow-ai/cmux/pull/7250)) -- thanks @0xJord4n!
- Remember and restore window position and size per monitor configuration ([#7477](https://github.com/manaflow-ai/cmux/pull/7477)) -- thanks @mxschmitt, and @kojitakemoto for the report!
- Rename workspaces inline by double-clicking their sidebar row ([#7395](https://github.com/manaflow-ai/cmux/pull/7395))
- Per-pane Full Width Tab mode via the command palette or tab context menu ([#7425](https://github.com/manaflow-ai/cmux/pull/7425)) -- thanks @azooz2003-bit!
- Pane border color settings, including a distinct color for the active pane ([#7239](https://github.com/manaflow-ai/cmux/pull/7239))
- Sleepy Mode: a menubar screensaver that keeps your Mac awake ([#6740](https://github.com/manaflow-ai/cmux/pull/6740))
- Native Translate Selection in the terminal context menu ([#7510](https://github.com/manaflow-ai/cmux/pull/7510)) -- thanks @timothyliu!
- Automatic compression of cold terminal scrollback to reduce memory use ([#7758](https://github.com/manaflow-ai/cmux/pull/7758))
- A coordinated memory-pressure response that reclaims hidden terminal renderers ([#7496](https://github.com/manaflow-ai/cmux/pull/7496), [#7050](https://github.com/manaflow-ai/cmux/pull/7050))
- Campfire agent support ([#5813](https://github.com/manaflow-ai/cmux/pull/5813)) -- thanks @NishantJoshi00!
- Ollama agent support: detection, turn notifications, and relaunch resume ([#7907](https://github.com/manaflow-ai/cmux/pull/7907))
- Kimi Code hook integration via `cmux hooks setup` ([#7201](https://github.com/manaflow-ai/cmux/pull/7201)) -- thanks @liruifengv!
- Updated Pi hook integration and closed oh-my-pi (omp) gaps ([#7008](https://github.com/manaflow-ai/cmux/pull/7008), [#7568](https://github.com/manaflow-ai/cmux/pull/7568))
- Per-category agent notification settings, gated on genuinely background work ([#7129](https://github.com/manaflow-ai/cmux/pull/7129))
- Workspace notification submenu ([#7263](https://github.com/manaflow-ai/cmux/pull/7263)) and a `notifications.suppressOnlyFocusedSurface` setting ([#6893](https://github.com/manaflow-ai/cmux/pull/6893))
- Bridge Claude Code's PushNotification tool into cmux notifications ([#7385](https://github.com/manaflow-ai/cmux/pull/7385))
- Durable tab deep links that survive app restarts ([#5769](https://github.com/manaflow-ai/cmux/pull/5769))
- Terminal tabs show the active agent's brand icon in a static slot ([#7607](https://github.com/manaflow-ai/cmux/pull/7607))
- Browser: HTTP basic-auth prompt ([#2500](https://github.com/manaflow-ai/cmux/pull/2500)) -- thanks @lucaspiritogit!
- Browser: proceed-anyway option on invalid TLS certificates ([#3711](https://github.com/manaflow-ai/cmux/pull/3711)) -- thanks @deftdawg!
- Browser: Arc cookie import ([#7224](https://github.com/manaflow-ai/cmux/pull/7224))
- TextBox (beta): configurable submit actions, and the last-used mode is remembered ([#6656](https://github.com/manaflow-ai/cmux/pull/6656), [#8008](https://github.com/manaflow-ai/cmux/pull/8008))
- Smooth Vim and Emacs navigation in file viewers ([#7921](https://github.com/manaflow-ai/cmux/pull/7921))
- Zoom shortcuts for text file previews ([#7157](https://github.com/manaflow-ai/cmux/pull/7157)) -- thanks @Nauxie!
- Open `file://` links from the terminal in the OS default app ([#7122](https://github.com/manaflow-ai/cmux/pull/7122))
- Entrypoints to create empty workspace groups ([#7061](https://github.com/manaflow-ai/cmux/pull/7061)) -- thanks @azooz2003-bit!
- CLI: `cmux ssh-session-attach --split` anchors in the target workspace ([#7376](https://github.com/manaflow-ai/cmux/pull/7376)); shorter unknown-command errors with suggestions ([#7329](https://github.com/manaflow-ai/cmux/pull/7329))

### Changed
- Settings opens in a reliable AppKit-owned window with modern chrome and a restored sidebar toggle ([#7783](https://github.com/manaflow-ai/cmux/pull/7783), [#8015](https://github.com/manaflow-ai/cmux/pull/8015), [#8047](https://github.com/manaflow-ai/cmux/pull/8047))
- Remote tmux mirroring (beta) mirrors into the current window by default; `--new-window` keeps a dedicated window ([#7264](https://github.com/manaflow-ai/cmux/pull/7264)) -- thanks @0xJord4n!
- Remote tmux mirroring (beta): mirror sessions as native workspaces ([#7406](https://github.com/manaflow-ai/cmux/pull/7406)); exact feed-forward pane sizing, live pane headers, and an active-pane indicator ([#7315](https://github.com/manaflow-ai/cmux/pull/7315)) -- thanks @ejc3!
- Remote tmux mirroring (beta): a friendly install hint when the remote has no tmux ([#7368](https://github.com/manaflow-ai/cmux/issues/7368)), and a clear error below the tmux 3.2 minimum ([#6755](https://github.com/manaflow-ai/cmux/pull/6755)) -- thanks @mxschmitt!
- Follow live macOS light/dark switches in system appearance mode ([#7206](https://github.com/manaflow-ai/cmux/pull/7206)) -- thanks @Diabl0269, and @gupsammy for the report!
- Updates now install the newest available version at install time ([#6853](https://github.com/manaflow-ai/cmux/pull/6853)); Sparkle 2.9.3 stops auto-update from killing running agents on macOS 26 ([#6678](https://github.com/manaflow-ai/cmux/pull/6678))
- The new-workspace (+) dropdown is reorganized into explicit sections ([#7709](https://github.com/manaflow-ai/cmux/pull/7709))
- Notification popover leads with workspace names ([#7769](https://github.com/manaflow-ai/cmux/pull/7769)); the sidebar shows more notification content ([#7965](https://github.com/manaflow-ai/cmux/pull/7965))
- Suppress codex's blocking startup update prompt on cmux-driven resumes ([#7222](https://github.com/manaflow-ai/cmux/pull/7222))
- Continue a handed-off Safari sign-in in the default browser ([#7805](https://github.com/manaflow-ai/cmux/pull/7805)); allow account switching after native sign-in ([#7146](https://github.com/manaflow-ai/cmux/pull/7146))
- Move CLI socket command handling off the main thread ([#7357](https://github.com/manaflow-ai/cmux/pull/7357))
- Open local HTML previews without stealing focus ([#6717](https://github.com/manaflow-ai/cmux/pull/6717))
- Preserve plain `ANTHROPIC_MODEL` inside cmux so Opus keeps the Max-plan 1M window ([#7059](https://github.com/manaflow-ai/cmux/pull/7059))

### Fixed
- Fix runaway scrolling with high-resolution mice ([#6449](https://github.com/manaflow-ai/cmux/pull/6449)) -- thanks @samuelpatro!
- Forward right/middle mouse drags to the terminal so tmux menus work ([#7319](https://github.com/manaflow-ai/cmux/pull/7319)); honor OSC 22 mouse-cursor-shape requests ([#7318](https://github.com/manaflow-ai/cmux/pull/7318))
- Fix light-theme white-on-white terminal text ([#6896](https://github.com/manaflow-ai/cmux/pull/6896))
- Fix malformed `LC_ALL` collapsing the spawned-shell locale to C ([#7183](https://github.com/manaflow-ai/cmux/pull/7183)) -- thanks @artisticmedic for the report!
- Fix zsh shell integration printing `file exists` under noclobber ([#6815](https://github.com/manaflow-ai/cmux/pull/6815)) -- thanks @boolafish for the report!
- Emit a fish-safe resume cwd-guard ([#6328](https://github.com/manaflow-ai/cmux/pull/6328)); pin BSD `nc` for shell-integration socket sends ([#7789](https://github.com/manaflow-ai/cmux/pull/7789))
- Allow Cmd-Space IME switching in the workspace description editor ([#6956](https://github.com/manaflow-ai/cmux/pull/6956))
- Rescue split/new-tab cwd inheritance while a resumed agent holds the pane ([#7165](https://github.com/manaflow-ai/cmux/pull/7165))
- Prevent hibernation from reaping live agent processes ([#6576](https://github.com/manaflow-ai/cmux/pull/6576))
- Fix agent hooks misrouting notifications to the focused tab ([#7228](https://github.com/manaflow-ai/cmux/pull/7228)) -- thanks @wowpotato!
- Keep Claude hooks authorized after socket rebinds ([#7953](https://github.com/manaflow-ai/cmux/pull/7953)) -- thanks @belliedmonkey for the report!
- Claude hook acks are silent JSON instead of a visible OK block in Claude Code ([#7963](https://github.com/manaflow-ai/cmux/pull/7963)) -- thanks @cameronsjo!
- Resolve agent notification targets from live identity at delivery time ([#7946](https://github.com/manaflow-ai/cmux/pull/7946))
- Fix the Claude shim mutual exec loop ([#7010](https://github.com/manaflow-ai/cmux/pull/7010)); fix oh-my-zsh agent auto-resume ([#7089](https://github.com/manaflow-ai/cmux/pull/7089))
- Fix garbled Claude Code TUI in `cmux ssh` remote workspaces ([#6831](https://github.com/manaflow-ai/cmux/pull/6831))
- Persist Claude transcript lookups across agent-index reloads ([#7350](https://github.com/manaflow-ai/cmux/pull/7350)); keep forkable sessions with stale pids ([#6803](https://github.com/manaflow-ai/cmux/pull/6803))
- Fix SSH workspaces not reattaching after the Mac sleeps ([#7987](https://github.com/manaflow-ai/cmux/pull/7987)) -- thanks @petrcernansky for the report!
- Preserve one-shot SSH output after disconnect ([#7914](https://github.com/manaflow-ai/cmux/pull/7914))
- Fix `cmux ssh` against hosts configured with RemoteCommand/RequestTTY ([#7359](https://github.com/manaflow-ai/cmux/pull/7359))
- Fix SSH PTY input loss and reordering at reconnect seams ([#7717](https://github.com/manaflow-ai/cmux/pull/7717)); stop the reattach loop aborting after one retry ([#7711](https://github.com/manaflow-ai/cmux/pull/7711)); fix a cleanup reconnect storm ([#7741](https://github.com/manaflow-ai/cmux/pull/7741))
- Fix the stale "Connected" badge on dead remote SSH workspaces ([#7828](https://github.com/manaflow-ai/cmux/pull/7828)); fix remote SSH workspace cwd tracking ([#6747](https://github.com/manaflow-ai/cmux/pull/6747))
- Remote tmux: open the shared ControlMaster before the attach burst so all sessions mirror ([#6839](https://github.com/manaflow-ai/cmux/pull/6839))
- Fix macOS 27 launch crashes from SF Symbol rasterization ([#6890](https://github.com/manaflow-ai/cmux/pull/6890), [#6728](https://github.com/manaflow-ai/cmux/pull/6728)) -- thanks @azooz2003-bit, and @vk1356 for the report!
- Fix blank app icon rendering on macOS 15 ([#7729](https://github.com/manaflow-ai/cmux/pull/7729)); restore titlebar icon sizing ([#8039](https://github.com/manaflow-ai/cmux/pull/8039))
- Fix native fullscreen being unreachable on multi-monitor setups ([#6830](https://github.com/manaflow-ai/cmux/pull/6830)) -- thanks @xoxouser00 for the report!
- Fix notification-list layout thrash on launch ([#6886](https://github.com/manaflow-ai/cmux/pull/6886)) -- thanks @sedghi for the report!
- Guard the workspace sidebar against layout re-livelock ([#6870](https://github.com/manaflow-ai/cmux/pull/6870)) -- thanks @angelobruv for the report!
- Never park the main thread waiting on a socket callback ([#6860](https://github.com/manaflow-ai/cmux/pull/6860))
- Bound app termination with a force-exit watchdog ([#6837](https://github.com/manaflow-ai/cmux/pull/6837)) -- thanks @spaceshipmike for the report!
- Fix a tab bar relayout feedback loop ([#7997](https://github.com/manaflow-ai/cmux/pull/7997)) -- thanks @nkbai for the report!
- Fix workspace switch latency from hibernation portal reconcile ([#7236](https://github.com/manaflow-ai/cmux/pull/7236), [#7231](https://github.com/manaflow-ai/cmux/pull/7231))
- Fix the minimal mode toggle relayout hang ([#7076](https://github.com/manaflow-ai/cmux/pull/7076))
- Fix sidebar hangs from sustained process-title churn and hover lifecycle reentry ([#7754](https://github.com/manaflow-ai/cmux/pull/7754), [#8007](https://github.com/manaflow-ai/cmux/pull/8007))
- Fix the sidebar scroll render storm and decouple scrolling from full-window relayout ([#7117](https://github.com/manaflow-ai/cmux/pull/7117), [#6801](https://github.com/manaflow-ai/cmux/pull/6801))
- Preserve sidebar scroll when closing workspaces ([#7594](https://github.com/manaflow-ai/cmux/pull/7594)) -- thanks @azooz2003-bit!
- Fix notification scroll restoration ([#7901](https://github.com/manaflow-ai/cmux/pull/7901))
- Fix tab icon shift during pane resize ([#7637](https://github.com/manaflow-ai/cmux/pull/7637)); fix stale terminal agent tab icons ([#7740](https://github.com/manaflow-ai/cmux/pull/7740)); restore terminal-only tab icons ([#7824](https://github.com/manaflow-ai/cmux/pull/7824))
- Fix workspace color picker hue drift ([#6762](https://github.com/manaflow-ai/cmux/pull/6762)); fix diff viewer transparency ([#6671](https://github.com/manaflow-ai/cmux/pull/6671))
- Fix Cmd+I breaking italics in browser text editors ([#6862](https://github.com/manaflow-ai/cmux/pull/6862)); fix Canvas keyboard shortcut routing ([#6704](https://github.com/manaflow-ai/cmux/pull/6704)) -- thanks @azooz2003-bit!
- Fix workspace number shortcut rebinding ([#5616](https://github.com/manaflow-ai/cmux/pull/5616))
- Make pane-divider resize cursors easier to hit and stop cursor bleed-through from occluded windows ([#7816](https://github.com/manaflow-ai/cmux/pull/7816))
- Fit main windows after display topology changes ([#7308](https://github.com/manaflow-ai/cmux/pull/7308))
- Reassert Ghostty focus before physical input ([#7278](https://github.com/manaflow-ai/cmux/pull/7278))
- Fix workspace group drag-drop intent ([#6724](https://github.com/manaflow-ai/cmux/pull/6724))
- Run file explorer git status without optional locks ([#7173](https://github.com/manaflow-ai/cmux/pull/7173)); cache git dirty snapshots between watcher events ([#6795](https://github.com/manaflow-ai/cmux/pull/6795)); cut steady-state sysctl burn from process snapshots ([#7349](https://github.com/manaflow-ai/cmux/pull/7349))
- Stabilize sidebar ports across transient scan misses ([#7952](https://github.com/manaflow-ai/cmux/pull/7952))
- Route browser-pane file drops by intent so they never silently become previews ([#7634](https://github.com/manaflow-ai/cmux/pull/7634))
- Fix browser downloads from subframes ([#6756](https://github.com/manaflow-ai/cmux/pull/6756)); fix mTLS client certificate challenges ([#7040](https://github.com/manaflow-ai/cmux/pull/7040))
- Wire PDF preview download and print toolbar actions ([#4266](https://github.com/manaflow-ai/cmux/issues/4266))
- Fix omnibar suggestion clicks falling through to the page ([#7468](https://github.com/manaflow-ai/cmux/pull/7468)); don't let an unfocused omnibar submit on physical Enter ([#6818](https://github.com/manaflow-ai/cmux/pull/6818)) -- thanks @LanceOlsen for the report!
- Fix browser panes stuck black after a failed discard-restore ([#7533](https://github.com/manaflow-ai/cmux/pull/7533))
- Keep loopback bypass for `*.localhost` under "Exclude simple hostnames" ([#6827](https://github.com/manaflow-ai/cmux/pull/6827))
- Fix Traditional Chinese (zh-Hant) showing as Simplified ([#7698](https://github.com/manaflow-ai/cmux/pull/7698))
- iOS (beta): view artifacts referenced in agent sessions ([#7674](https://github.com/manaflow-ai/cmux/pull/7674)) -- thanks @azooz2003-bit!
- iOS (beta): GitHub sign-in ([#7493](https://github.com/manaflow-ai/cmux/pull/7493)); account deletion and legal links ([#7645](https://github.com/manaflow-ai/cmux/pull/7645)) -- thanks @azooz2003-bit!
- iOS (beta): arbitrary terminal themes ([#6664](https://github.com/manaflow-ai/cmux/pull/6664))
- iOS (beta): native drag & drop in the workspace list and create-workspace-in-group ([#7384](https://github.com/manaflow-ai/cmux/pull/7384)) -- thanks @azooz2003-bit!
- iOS (beta): show which features a Mac update unlocks when the connected Mac is older ([#7960](https://github.com/manaflow-ai/cmux/pull/7960)) -- thanks @azooz2003-bit!
- iOS (beta): full-height terminal output and render/viewport fixes ([#7071](https://github.com/manaflow-ai/cmux/pull/7071), [#7150](https://github.com/manaflow-ai/cmux/pull/7150), [#7172](https://github.com/manaflow-ai/cmux/pull/7172), [#7175](https://github.com/manaflow-ai/cmux/pull/7175)) -- thanks @azooz2003-bit!
- iOS (beta): optimistically scroll to bottom when typing while scrolled up ([#7196](https://github.com/manaflow-ai/cmux/pull/7196))
- iOS (beta): `cmux mobile set-font` live-resizes the mirrored terminal ([#6674](https://github.com/manaflow-ai/cmux/pull/6674))

### Thanks to 29 contributors!

- [@0xJord4n](https://github.com/0xJord4n)
- [@angelobruv](https://github.com/angelobruv)
- [@artisticmedic](https://github.com/artisticmedic)
- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@belliedmonkey](https://github.com/belliedmonkey)
- [@boolafish](https://github.com/boolafish)
- [@cameronsjo](https://github.com/cameronsjo)
- [@deftdawg](https://github.com/deftdawg)
- [@Diabl0269](https://github.com/Diabl0269)
- [@ejc3](https://github.com/ejc3)
- [@gupsammy](https://github.com/gupsammy)
- [@kojitakemoto](https://github.com/kojitakemoto)
- [@LanceOlsen](https://github.com/LanceOlsen)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@liruifengv](https://github.com/liruifengv)
- [@lucaspiritogit](https://github.com/lucaspiritogit)
- [@mxschmitt](https://github.com/mxschmitt)
- [@Nauxie](https://github.com/Nauxie)
- [@NishantJoshi00](https://github.com/NishantJoshi00)
- [@nkbai](https://github.com/nkbai)
- [@petrcernansky](https://github.com/petrcernansky)
- [@samuelpatro](https://github.com/samuelpatro)
- [@sedghi](https://github.com/sedghi)
- [@spaceshipmike](https://github.com/spaceshipmike)
- [@timothyliu](https://github.com/timothyliu)
- [@vk1356](https://github.com/vk1356)
- [@wowpotato](https://github.com/wowpotato)
- [@xoxouser00](https://github.com/xoxouser00)

## [0.64.17] - 2026-06-23

### Added
- Remote tmux mirroring over SSH using `-CC` control mode, in beta ([#5553](https://github.com/manaflow-ai/cmux/pull/5553)) -- thanks @robertnisipeanu!
- Global font magnification to scale the whole interface ([#6554](https://github.com/manaflow-ai/cmux/pull/6554))
- Right-sidebar custom sidebar tabs ([#6430](https://github.com/manaflow-ai/cmux/pull/6430))
- Chrome-style audio-playing indicator on browser panes ([#6517](https://github.com/manaflow-ai/cmux/pull/6517))
- Browser hard-refresh shortcut ([#6256](https://github.com/manaflow-ai/cmux/pull/6256))
- Clear Screen (Keep Scrollback) command, bound to Cmd+Shift+K ([#6139](https://github.com/manaflow-ai/cmux/pull/6139))
- Configurable terminal scroll-speed multiplier via `terminal.scrollSpeed` ([#5671](https://github.com/manaflow-ai/cmux/pull/5671)) -- thanks @RubiconPerform!
- Open the selected file from the keyboard in the file explorer ([#6001](https://github.com/manaflow-ai/cmux/pull/6001))
- One-step grouped workspace creation ([#6657](https://github.com/manaflow-ai/cmux/pull/6657))
- Searchable, uncapped diff viewer branch-base picker with smart defaults ([#6484](https://github.com/manaflow-ai/cmux/pull/6484)) -- thanks @azooz2003-bit!
- Mark workspaces read/unread and clear notifications from the workspace group menu ([#6535](https://github.com/manaflow-ai/cmux/pull/6535)) -- thanks @azooz2003-bit!
- Profiling capture action with a live progress window ([#6433](https://github.com/manaflow-ai/cmux/pull/6433), [#6440](https://github.com/manaflow-ai/cmux/pull/6440))
- `cmux remotes` CLI to manage device-registry routes ([#6096](https://github.com/manaflow-ai/cmux/pull/6096))
- Flag "Needs input" for blocked AskUserQuestion and ExitPlanMode prompts under `--dangerously-skip-permissions` ([#6608](https://github.com/manaflow-ai/cmux/pull/6608))
- iOS (beta): on-device voice dictation in the composer ([#6197](https://github.com/manaflow-ai/cmux/pull/6197))
- iOS (beta): image attachments in the composer ([#6102](https://github.com/manaflow-ai/cmux/pull/6102))
- iOS (beta): Return key on the terminal accessory bar ([#6101](https://github.com/manaflow-ai/cmux/pull/6101))
- iOS (beta): mark workspaces read/unread from the terminal menu, with an unread-count badge on the back button ([#6362](https://github.com/manaflow-ai/cmux/pull/6362), [#6350](https://github.com/manaflow-ai/cmux/pull/6350))

### Changed
- Terminal and browser surface tabs hug their content instead of stretching to a fixed width ([#6653](https://github.com/manaflow-ai/cmux/pull/6653))
- Prioritize full command-palette title matches over partial ones ([#6498](https://github.com/manaflow-ai/cmux/pull/6498))
- Reduce UI lag from Settings, sidebar, git, and browser churn ([#6260](https://github.com/manaflow-ai/cmux/pull/6260)) -- thanks @azooz2003-bit!
- Evict hidden browser WebViews under memory pressure and defer restored WebViews until visible ([#6585](https://github.com/manaflow-ai/cmux/pull/6585), [#6508](https://github.com/manaflow-ai/cmux/pull/6508))
- Gate idle pollers to the active workspace ([#6583](https://github.com/manaflow-ai/cmux/pull/6583))
- Diff viewer toolbar stays responsive and never overlaps at small widths ([#6550](https://github.com/manaflow-ai/cmux/pull/6550)) -- thanks @azooz2003-bit!
- Allow `.m4r` files as notification sounds ([#6635](https://github.com/manaflow-ai/cmux/pull/6635))
- iOS (beta): collapse workspace folders per device ([#6666](https://github.com/manaflow-ai/cmux/pull/6666))

### Fixed
- Fix a sidebar lag regression from v0.64.16 by cutting per-row font-modifier and pin-state work ([#6613](https://github.com/manaflow-ai/cmux/pull/6613))
- Fix the Codex sidebar status lifecycle and stale Claude notification sidebar status ([#6609](https://github.com/manaflow-ai/cmux/pull/6609), [#6473](https://github.com/manaflow-ai/cmux/pull/6473))
- Fix sidebar tab selection highlight timing ([#6627](https://github.com/manaflow-ai/cmux/pull/6627))
- Fix Cmd+T opening in home after an agent-resume session restore ([#6621](https://github.com/manaflow-ai/cmux/pull/6621))
- Fix explicit surface routing for read-screen and send ([#6605](https://github.com/manaflow-ai/cmux/pull/6605))
- Fix stale surface-to-panel rebinding and stale agent-resume executable paths ([#6581](https://github.com/manaflow-ai/cmux/pull/6581), [#6582](https://github.com/manaflow-ai/cmux/pull/6582))
- Fix terminal input after a window key restore ([#6518](https://github.com/manaflow-ai/cmux/pull/6518))
- Fix the Cmd+grave show/hide global hotkey ([#6477](https://github.com/manaflow-ai/cmux/pull/6477))
- Fix vim copy-mode cursor, V/Y selection, and pasteboard ([#6221](https://github.com/manaflow-ai/cmux/pull/6221))
- Fix copy-on-select parity with Ghostty ([#6200](https://github.com/manaflow-ai/cmux/pull/6200))
- Fix the crash-diagnostic window restore ([#6596](https://github.com/manaflow-ai/cmux/pull/6596))
- Fix a tab-switch crash in the vertical sidebar ([#6340](https://github.com/manaflow-ai/cmux/pull/6340))
- Fix a ~100% CPU re-render loop when selecting a bundled extension sidebar ([#6341](https://github.com/manaflow-ai/cmux/pull/6341))
- Fix blank SF Symbol controls on macOS 27 ([#6396](https://github.com/manaflow-ai/cmux/pull/6396))
- Fix the audio indicator audibility signal ([#6566](https://github.com/manaflow-ai/cmux/pull/6566))
- Fix browser download trigger parity ([#6258](https://github.com/manaflow-ai/cmux/pull/6258))
- Recover Settings opened from offscreen frames, and stop a closed Settings window from reappearing ([#5806](https://github.com/manaflow-ai/cmux/pull/5806), [#6193](https://github.com/manaflow-ai/cmux/pull/6193))
- Fix title-churn beachball in transcript adoption and sidebar rows ([#6460](https://github.com/manaflow-ai/cmux/pull/6460))
- Restore the pane header title after a terminal restart ([#6333](https://github.com/manaflow-ai/cmux/pull/6333))
- Recover a blank Markdown viewer pane after dragging it to another column ([#6331](https://github.com/manaflow-ai/cmux/pull/6331))
- Vault sidebar always offers "Show more" so capped folder sections stay reachable ([#6327](https://github.com/manaflow-ai/cmux/pull/6327))
- Fix the working directory after session-restore resume for Claude and other agents ([#6458](https://github.com/manaflow-ai/cmux/pull/6458), [#6205](https://github.com/manaflow-ai/cmux/pull/6205))
- Fix Claude Code 2.1.183 agent-team teammates opening split panes again ([#6499](https://github.com/manaflow-ai/cmux/pull/6499))
- Preserve Claude Teams restore flags ([#6242](https://github.com/manaflow-ai/cmux/pull/6242))
- Fix right-sidebar surface shortcut spam routing ([#6472](https://github.com/manaflow-ai/cmux/pull/6472))
- Fix Dia browser import profile detection ([#6478](https://github.com/manaflow-ai/cmux/pull/6478))
- Fix zsh aliases after the agent return shell ([#6515](https://github.com/manaflow-ai/cmux/pull/6515))
- Fix settings search for auto-naming and broaden fuzzy settings-search matching ([#6201](https://github.com/manaflow-ai/cmux/pull/6201), [#6196](https://github.com/manaflow-ai/cmux/pull/6196))
- Fix terminal focus retry after a tiny responder handoff ([#6359](https://github.com/manaflow-ai/cmux/pull/6359))
- Avoid DevTools teardown during redock ([#6559](https://github.com/manaflow-ai/cmux/pull/6559))
- Fix hidden popover relayout and reduce hit-test CPU during SwiftUI updates and pointer movement ([#6589](https://github.com/manaflow-ai/cmux/pull/6589), [#6592](https://github.com/manaflow-ai/cmux/pull/6592))
- Cache the settings search index per runtime ([#6591](https://github.com/manaflow-ai/cmux/pull/6591))
- Move the open-diff baseline lookup off the main thread ([#6497](https://github.com/manaflow-ai/cmux/pull/6497))
- Fix the macOS notification fallback identity ([#6000](https://github.com/manaflow-ai/cmux/pull/6000))
- Fix a remote PTY restore probe reply leak ([#6070](https://github.com/manaflow-ai/cmux/pull/6070))
- Fix OpenCode bunfs worker autoresume and OpenCode resume after a TUI-settings capture ([#6680](https://github.com/manaflow-ai/cmux/pull/6680), [#6397](https://github.com/manaflow-ai/cmux/pull/6397))
- Fix notification jump-focus for nested tabs ([#6416](https://github.com/manaflow-ai/cmux/pull/6416))
- Remove a sidebar rows measurement that re-livelocked layout at scale ([#6188](https://github.com/manaflow-ai/cmux/pull/6188))
- Prevent quit hangs from analytics flushing ([#6232](https://github.com/manaflow-ai/cmux/pull/6232), [#6417](https://github.com/manaflow-ai/cmux/pull/6417)) -- thanks @azooz2003-bit!
- Reduce Sentry CLI broken-pipe crashes and hangs ([#6254](https://github.com/manaflow-ai/cmux/pull/6254)) -- thanks @azooz2003-bit!
- Release closed macOS helper windows ([#6368](https://github.com/manaflow-ai/cmux/pull/6368)) -- thanks @azooz2003-bit!
- Fix canvas tab hover hit-testing, focus canvas panes from terminal body clicks, and fix canvas zoom-animation snap at low zoom ([#6555](https://github.com/manaflow-ai/cmux/pull/6555), [#6456](https://github.com/manaflow-ai/cmux/pull/6456), [#6538](https://github.com/manaflow-ai/cmux/pull/6538)) -- thanks @azooz2003-bit!
- Avoid nested quit-confirmation modal loops ([#6461](https://github.com/manaflow-ai/cmux/pull/6461)) -- thanks @azooz2003-bit!
- Reduce redundant panel title update work ([#6552](https://github.com/manaflow-ai/cmux/pull/6552)) -- thanks @Eridanus117!
- Fix a QuickLook preview crash on a deactivated QLPreviewView ([#6402](https://github.com/manaflow-ai/cmux/pull/6402)) -- thanks @thiveeiyan!
- Fix terminal content duplication on window resize ([#6386](https://github.com/manaflow-ai/cmux/pull/6386)) -- thanks @mvanhorn!
- Stop the main window drifting down on sleep/wake ([#6305](https://github.com/manaflow-ai/cmux/pull/6305)) -- thanks @sergej-koscejev!
- Fix stale cmux ssh pane resize by reconciling remote PTY size after arming SIGWINCH, and fix resize with SSH ControlMaster ([#5989](https://github.com/manaflow-ai/cmux/pull/5989), [#6432](https://github.com/manaflow-ai/cmux/pull/6432)) -- thanks @kylejcaron!
- Sync remote tmux session renames to the mirror workspace title, and fix session discovery under a non-UTF-8 remote locale ([#6602](https://github.com/manaflow-ai/cmux/pull/6602), [#6568](https://github.com/manaflow-ai/cmux/pull/6568)) -- thanks @mxschmitt!
- Fix the cmux ssh-tmux socket path being too long for AF_UNIX ([#6465](https://github.com/manaflow-ai/cmux/pull/6465)) -- thanks @mxschmitt!
- Fix remote-tmux mirror buffer truncation on a cross-DPI display move, and restore the bonsplit pointer so ssh-tmux tab reorders sync to tmux ([#6393](https://github.com/manaflow-ai/cmux/pull/6393), [#6438](https://github.com/manaflow-ai/cmux/pull/6438)) -- thanks @robertnisipeanu!
- Merge user `--settings` into injected hook settings in the claude wrapper ([#5388](https://github.com/manaflow-ai/cmux/pull/5388)) -- thanks @choi88andys!
- Bound iOS pairing attempts and fix the Pair iPhone window (Cmd+W, sizing, layout, QR padding, failure copy) ([#6495](https://github.com/manaflow-ai/cmux/pull/6495), [#6038](https://github.com/manaflow-ai/cmux/pull/6038))
- iOS (beta): fix native pairing sign-in failures ([#6457](https://github.com/manaflow-ai/cmux/pull/6457)) -- thanks @azooz2003-bit!
- iOS (beta): fix the unread count badge contrast, stop pausing background music on text submit, and sustain hold-to-repeat Backspace ([#6524](https://github.com/manaflow-ai/cmux/pull/6524), [#6290](https://github.com/manaflow-ai/cmux/pull/6290), [#6299](https://github.com/manaflow-ai/cmux/pull/6299))
- Fix the changelog title clipping ([#6425](https://github.com/manaflow-ai/cmux/pull/6425))

### Removed
- Remove the high-memory pane warning UI (the triangle indicator and popover); the underlying guardrail engine stays ([#6619](https://github.com/manaflow-ai/cmux/pull/6619))

### Thanks to 12 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@choi88andys](https://github.com/choi88andys)
- [@Eridanus117](https://github.com/Eridanus117)
- [@kylejcaron](https://github.com/kylejcaron)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@mvanhorn](https://github.com/mvanhorn)
- [@mxschmitt](https://github.com/mxschmitt)
- [@robertnisipeanu](https://github.com/robertnisipeanu)
- [@RubiconPerform](https://github.com/RubiconPerform)
- [@sergej-koscejev](https://github.com/sergej-koscejev)
- [@thiveeiyan](https://github.com/thiveeiyan)

## [0.64.16] - 2026-06-15

### Added
- Opt-in AI auto-naming of workspaces and tabs from your agent conversations ([#5547](https://github.com/manaflow-ai/cmux/pull/5547)) -- thanks @mvanhorn!
- Per-workspace environment variables inherited by every shell in the workspace ([#6116](https://github.com/manaflow-ai/cmux/pull/6116))
- Configurable file explorer double-click action: preview, default editor, or preferred editor ([#5827](https://github.com/manaflow-ai/cmux/pull/5827))
- Setting to hide modifier shortcut hints ([#6071](https://github.com/manaflow-ai/cmux/pull/6071))
- Configurable Dock max width ([#4385](https://github.com/manaflow-ai/cmux/pull/4385)) -- thanks @sort2f for the report!
- Customizable stable window title templates ([#6059](https://github.com/manaflow-ai/cmux/pull/6059)) -- thanks @digijoebz for the report!
- Diff language highlighting aliases ([#6076](https://github.com/manaflow-ai/cmux/pull/6076))
- Expose each workspace's custom title to the control socket for scripting ([#6013](https://github.com/manaflow-ai/cmux/pull/6013))
- iOS (beta): workspace list with groups, unread dots, last-activity previews, and a shared Unread filter ([#5726](https://github.com/manaflow-ai/cmux/pull/5726))
- iOS (beta): workspace row actions ([#6022](https://github.com/manaflow-ai/cmux/pull/6022)) -- thanks @azooz2003-bit!
- iOS (beta): Shift key on the terminal keyboard toolbar ([#6104](https://github.com/manaflow-ai/cmux/pull/6104))
- Experimental freeform 2D canvas layout for workspace panes, still in progress ([#5987](https://github.com/manaflow-ai/cmux/pull/5987)) -- thanks @azooz2003-bit!

### Changed
- macos-option-as-alt now honors left and right Option independently, sending sided modifier bits to the terminal ([#6007](https://github.com/manaflow-ai/cmux/pull/6007)) -- thanks @1nto5, @ucan-lab, @MrSpock, @Sancerro, @dreasan, @alceal, @lejahmie, and @tofunori for the reports!
- Gate remote SSH port scanning on the sidebar ports setting ([#6136](https://github.com/manaflow-ai/cmux/pull/6136)) -- thanks @Fail-Safe for the report!
- Polish the experimental canvas minimap navigation ([#6105](https://github.com/manaflow-ai/cmux/pull/6105)) -- thanks @azooz2003-bit!
- Make Codex agent hooks fire-and-forget so they never block the session ([#6110](https://github.com/manaflow-ai/cmux/pull/6110))
- Detect live claude/codex processes so hook-less agent sessions stay fork-able ([#6133](https://github.com/manaflow-ai/cmux/pull/6133))
- Stagger restored terminal surface spawns to smooth session restore ([#6149](https://github.com/manaflow-ai/cmux/pull/6149))
- Reclaim offscreen terminal renderer GPU memory (IOSurface) non-destructively ([#5857](https://github.com/manaflow-ai/cmux/pull/5857))
- iOS (beta): smoother terminal scrolling with local scrollback prefetch and faster scroll rendering ([#6067](https://github.com/manaflow-ai/cmux/pull/6067), [#6035](https://github.com/manaflow-ai/cmux/pull/6035)) -- thanks @azooz2003-bit!
- iOS (beta): cross-device notification dismiss-sync and an authoritative unread badge ([#5916](https://github.com/manaflow-ai/cmux/pull/5916))
- iOS (beta): local-first, offline-safe sign-out ([#5776](https://github.com/manaflow-ai/cmux/pull/5776))
- iOS (beta): require a matching email for pairing ([#6028](https://github.com/manaflow-ai/cmux/pull/6028))

### Fixed
- Fix terminal top-row mouse event routing, including minimal-UI hit testing ([#4391](https://github.com/manaflow-ai/cmux/pull/4391), [#6073](https://github.com/manaflow-ai/cmux/pull/6073)) -- thanks @colangelo and @edouardp for the reports!
- Restore OSC 11 pane-local backgrounds ([#5997](https://github.com/manaflow-ai/cmux/pull/5997)) -- thanks @fkchang for the report!
- Fix the macOS 27 SF Symbol rasterization crash ([#5999](https://github.com/manaflow-ai/cmux/pull/5999)) -- thanks @matheustimbo and @joseluislucio for the reports!
- Fix a stale Metal drawable after terminal layer realization ([#6057](https://github.com/manaflow-ai/cmux/pull/6057)) -- thanks @robertnisipeanu for the report!
- Fix terminal arrow key routing for TUI model selection ([#6002](https://github.com/manaflow-ai/cmux/pull/6002)) -- thanks @wo4wangle for the report!
- Fix the Cmd+T working directory after session restore ([#6055](https://github.com/manaflow-ai/cmux/pull/6055)) -- thanks @WangRouna for the report!
- Preserve Pi sessions across workspace restore ([#5607](https://github.com/manaflow-ai/cmux/pull/5607)) -- thanks @bjesuiter for the report!
- Fix top-right titlebar drag chrome ([#6003](https://github.com/manaflow-ai/cmux/pull/6003)) -- thanks @dbachelder for the report!
- Fix the OpenWrt BusyBox remote platform probe ([#6056](https://github.com/manaflow-ai/cmux/pull/6056)) -- thanks @Fail-Safe for the report!
- Fix stale remote connected state after a proxy disconnect ([#4513](https://github.com/manaflow-ai/cmux/pull/4513))
- Surface a browser fallback when Safari sign-in hangs ([#6113](https://github.com/manaflow-ai/cmux/pull/6113))
- Fix the browser omnibar Return submitting stale text during fast typing ([#5923](https://github.com/manaflow-ai/cmux/pull/5923))
- Avoid mirroring web proxies as CONNECT ([#5959](https://github.com/manaflow-ai/cmux/pull/5959))
- Fall back to SSH when the Cloud VM attach endpoint is unavailable ([#6079](https://github.com/manaflow-ai/cmux/pull/6079))
- Fix sidebar row-height layout feedback ([#6111](https://github.com/manaflow-ai/cmux/pull/6111))
- Kill a sidebar LazyVStack layout livelock ([#6033](https://github.com/manaflow-ai/cmux/pull/6033)) -- thanks @azooz2003-bit!
- Fix unexpected menu-bar-only activation policy ([#6068](https://github.com/manaflow-ai/cmux/pull/6068))
- Fix Mermaid diagrams scaling in the markdown viewer zoom ([#6072](https://github.com/manaflow-ai/cmux/pull/6072))
- Honor Focus / Do Not Disturb for the fallback notification sound ([#5651](https://github.com/manaflow-ai/cmux/pull/5651)) -- thanks @Reebz!
- iOS (beta): fix compact workspace row navigation by removing redundant tap gestures ([#6124](https://github.com/manaflow-ai/cmux/pull/6124)) -- thanks @azooz2003-bit!
- iOS (beta): reduce workspace row swipe contention ([#6064](https://github.com/manaflow-ai/cmux/pull/6064)) -- thanks @azooz2003-bit!
- iOS (beta): fix a workspace swipe-delete confirmation crash ([#6051](https://github.com/manaflow-ai/cmux/pull/6051)) -- thanks @azooz2003-bit!
- iOS (beta): preserve the email code sign-in nonce ([#6097](https://github.com/manaflow-ai/cmux/pull/6097))
- iOS (beta): fix TestFlight push notifications by exporting the production APNs entitlement ([#6131](https://github.com/manaflow-ai/cmux/pull/6131))

### Thanks to 26 contributors!

- [@1nto5](https://github.com/1nto5)
- [@alceal](https://github.com/alceal)
- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@bjesuiter](https://github.com/bjesuiter)
- [@colangelo](https://github.com/colangelo)
- [@dbachelder](https://github.com/dbachelder)
- [@digijoebz](https://github.com/digijoebz)
- [@dreasan](https://github.com/dreasan)
- [@edouardp](https://github.com/edouardp)
- [@Fail-Safe](https://github.com/Fail-Safe)
- [@fkchang](https://github.com/fkchang)
- [@joseluislucio](https://github.com/joseluislucio)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@lejahmie](https://github.com/lejahmie)
- [@matheustimbo](https://github.com/matheustimbo)
- [@MrSpock](https://github.com/MrSpock)
- [@mvanhorn](https://github.com/mvanhorn)
- [@Reebz](https://github.com/Reebz)
- [@robertnisipeanu](https://github.com/robertnisipeanu)
- [@Sancerro](https://github.com/Sancerro)
- [@sort2f](https://github.com/sort2f)
- [@tofunori](https://github.com/tofunori)
- [@ucan-lab](https://github.com/ucan-lab)
- [@WangRouna](https://github.com/WangRouna)
- [@wo4wangle](https://github.com/wo4wangle)

## [0.64.15] - 2026-06-12

### Added
- Review comments in the diff viewer: comment on changed lines, persisted per repo, and attach the comment set to a terminal TextBox to hand to an agent ([#5768](https://github.com/manaflow-ai/cmux/pull/5768))
- `when` context clauses for keyboard shortcuts with VS Code-style context keys and operators, and the Select Workspace/Surface 1…9 shortcuts (⌘1–9) are now rebindable ([#5196](https://github.com/manaflow-ai/cmux/pull/5196))
- New Browser Workspace command (Option+Cmd+N) ([#5926](https://github.com/manaflow-ai/cmux/pull/5926))
- Browser view actions in the CLI (react-grab, devtools, console, focus-mode, zoom, history) with a more reliable automation lane ([#5766](https://github.com/manaflow-ai/cmux/pull/5766), [#5778](https://github.com/manaflow-ai/cmux/pull/5778))
- `cmux window display` to place a window on a named display ([#5804](https://github.com/manaflow-ai/cmux/pull/5804)) -- thanks @azooz2003-bit!
- Workspace group commands in the cloud CLI relay ([#5856](https://github.com/manaflow-ai/cmux/pull/5856)) -- thanks @azooz2003-bit!
- Fish shell integration ([#5678](https://github.com/manaflow-ai/cmux/pull/5678))
- React and Solid agent session panels ([#4429](https://github.com/manaflow-ai/cmux/pull/4429))
- iOS (beta): iMessage-style terminal composer with inline send and per-terminal drafts, plus a View as Text sheet for copying terminal output ([#5876](https://github.com/manaflow-ai/cmux/pull/5876), [#5875](https://github.com/manaflow-ai/cmux/pull/5875))
- iOS (beta): customizable terminal toolbar with custom actions and reorderable built-ins, on a redesigned default layout ([#5510](https://github.com/manaflow-ai/cmux/pull/5510), [#5579](https://github.com/manaflow-ai/cmux/pull/5579), [#5532](https://github.com/manaflow-ai/cmux/pull/5532))
- iOS (beta): multi-Mac host switcher with a hierarchical device tree, workspaces from all Mac windows, and rename/pin from the phone ([#5513](https://github.com/manaflow-ai/cmux/pull/5513), [#5648](https://github.com/manaflow-ai/cmux/pull/5648), [#5565](https://github.com/manaflow-ai/cmux/pull/5565), [#5512](https://github.com/manaflow-ai/cmux/pull/5512))
- iOS (beta): paste images from the phone clipboard into the terminal ([#5546](https://github.com/manaflow-ai/cmux/pull/5546))
- iOS (beta): first-run onboarding, Tailscale-off detection, actionable pairing failures, cancellable sign-in, and pull-to-refresh on the workspace list ([#5655](https://github.com/manaflow-ai/cmux/pull/5655), [#5714](https://github.com/manaflow-ai/cmux/pull/5714), [#5722](https://github.com/manaflow-ai/cmux/pull/5722), [#5713](https://github.com/manaflow-ai/cmux/pull/5713), [#5728](https://github.com/manaflow-ai/cmux/pull/5728), [#5654](https://github.com/manaflow-ai/cmux/pull/5654))
- iOS (beta): early browser panes (WKWebView) and a Send Feedback flow ([#5652](https://github.com/manaflow-ai/cmux/pull/5652), [#5653](https://github.com/manaflow-ai/cmux/pull/5653))

### Changed
- Custom sidebars render in-process by default, get a dedicated Settings section, remount instantly on toggle, and repaint live during resize, with new example sidebars to start from ([#5867](https://github.com/manaflow-ai/cmux/pull/5867), [#5864](https://github.com/manaflow-ai/cmux/pull/5864), [#5895](https://github.com/manaflow-ai/cmux/pull/5895)) -- thanks @azooz2003-bit!
- Terminal notifications forward to the iPhone only while you're away from the Mac ([#5912](https://github.com/manaflow-ai/cmux/pull/5912))
- Slimmer pairing QR codes that scan faster, with Copy IP/Port and no expiry ([#5727](https://github.com/manaflow-ai/cmux/pull/5727), [#5872](https://github.com/manaflow-ai/cmux/pull/5872))
- The Mac pairing window shows a connected state when the iPhone attaches ([#5542](https://github.com/manaflow-ai/cmux/pull/5542), [#5795](https://github.com/manaflow-ai/cmux/pull/5795))
- Crash reports scrub file paths, PII, and secrets before sending ([#5598](https://github.com/manaflow-ai/cmux/pull/5598))
- Webview assets are split per surface so panes load less JavaScript ([#5613](https://github.com/manaflow-ai/cmux/pull/5613))

### Fixed
- Fix the app hanging at 100% CPU on launch on macOS 26 from a FileExplorer SwiftUI update loop ([#5786](https://github.com/manaflow-ai/cmux/pull/5786), [#4937](https://github.com/manaflow-ai/cmux/pull/4937)) -- thanks @kevinsslin, and @haoranaaa for the report!
- Fix a launch crash on the macOS 27 beta and unblock Xcode 27 builds ([#5670](https://github.com/manaflow-ai/cmux/pull/5670)) -- thanks @matheustimbo!
- Fix SSH typing lag with async PTY writes ([#5594](https://github.com/manaflow-ai/cmux/pull/5594)) -- thanks @lleewwiiss!
- Fix light themes rendering white-on-white terminals ([#5826](https://github.com/manaflow-ai/cmux/pull/5826)) -- thanks @abdullahnauman2 for the report!
- Hide the sidebar scrollbar when content fits and fade the overlay knob when idle ([#4767](https://github.com/manaflow-ai/cmux/pull/4767), [#5846](https://github.com/manaflow-ai/cmux/pull/5846), [#5955](https://github.com/manaflow-ai/cmux/pull/5955)) -- thanks @yigitkonur for the report!
- Fix recurring main-thread livelocks with many workspaces and agent sessions, and a UI freeze when closing tabs ([#5708](https://github.com/manaflow-ai/cmux/pull/5708), [#5859](https://github.com/manaflow-ai/cmux/pull/5859), [#5673](https://github.com/manaflow-ai/cmux/pull/5673), [#5669](https://github.com/manaflow-ai/cmux/pull/5669))
- Cmd-click links inside fullscreen TUIs (Claude, Codex) now open in cmux's browser instead of the system default ([#5406](https://github.com/manaflow-ai/cmux/pull/5406)) -- thanks @denysshnurenko for the report!
- Fix OSC 8 Cmd-click hyperlinks in terminal panes ([#3580](https://github.com/manaflow-ai/cmux/pull/3580))
- Surface needs-input attention (sidebar status, bell, tab elevation) for blocking PermissionRequest hook decisions ([#5313](https://github.com/manaflow-ai/cmux/pull/5313)) -- thanks @Dukeman330 for the report!
- Fix resumed Claude sessions dropping cmux hooks when `claude` doesn't resolve to the wrapper ([#5721](https://github.com/manaflow-ai/cmux/pull/5721)) -- thanks @Lipdog for the report!
- Preserve user Claude settings on resume ([#5661](https://github.com/manaflow-ai/cmux/pull/5661))
- Fix forked Claude sessions restoring the parent session after a cmux restart, and restore missing Fork Conversation entries ([#5910](https://github.com/manaflow-ai/cmux/pull/5910), [#5937](https://github.com/manaflow-ai/cmux/pull/5937))
- Recover session restore from a corrupt snapshot via the rolling backup ([#5914](https://github.com/manaflow-ai/cmux/pull/5914))
- Keep Codex permission hooks non-blocking ([#5507](https://github.com/manaflow-ai/cmux/pull/5507))
- Browser: fix the context menu opening the wrong link, wrong image download filenames, and loopback URLs hitting the system proxy on local workspaces ([#5780](https://github.com/manaflow-ai/cmux/pull/5780), [#5938](https://github.com/manaflow-ai/cmux/pull/5938), [#5915](https://github.com/manaflow-ai/cmux/pull/5915))
- Fix a browser keyDown stack-overflow crash ([#5899](https://github.com/manaflow-ai/cmux/pull/5899)) -- thanks @azooz2003-bit!
- Fix crashes from key-routing replay loops in the find overlay and browser ([#5755](https://github.com/manaflow-ai/cmux/pull/5755), [#5891](https://github.com/manaflow-ai/cmux/pull/5891))
- Fix the Find pane for same-directory workspaces ([#5956](https://github.com/manaflow-ai/cmux/pull/5956))
- Stop SSH auto-reconnect when the host is unreachable and add a manual Reconnect control ([#5767](https://github.com/manaflow-ai/cmux/pull/5767))
- Keep remote shell startup responsive ([#5695](https://github.com/manaflow-ai/cmux/pull/5695))
- Stop titlebar elements shifting when toggling the sidebar ([#5707](https://github.com/manaflow-ai/cmux/pull/5707)) -- thanks @azooz2003-bit!
- Localize package display strings missing from the app catalogs ([#5829](https://github.com/manaflow-ai/cmux/pull/5829)) -- thanks @azooz2003-bit!
- Clearer updater errors when the launchd agent install fails, with a manual-download fallback ([#5760](https://github.com/manaflow-ai/cmux/pull/5760)) -- thanks @azooz2003-bit!
- Retain the Settings window so it reliably reopens ([#5801](https://github.com/manaflow-ai/cmux/pull/5801)) -- thanks @azooz2003-bit!
- Fix the diff viewer loading state showing gray instead of the terminal theme ([#5631](https://github.com/manaflow-ai/cmux/pull/5631))
- Fix the inline VS Code command palette and WebSocket startup ([#5595](https://github.com/manaflow-ai/cmux/pull/5595))
- Fix sidebar Shift-click range selection after a no-op drag ([#5601](https://github.com/manaflow-ai/cmux/pull/5601))
- Keep pinned workspaces inside their group, and fix dragging grouped workspaces above their group ([#5541](https://github.com/manaflow-ai/cmux/pull/5541), [#5612](https://github.com/manaflow-ai/cmux/pull/5612))
- Fix sidebar status pills for newly created workspaces ([#5662](https://github.com/manaflow-ai/cmux/pull/5662))
- Don't hijack ZDOTDIR when the bundled shell-integration bootstrap is missing ([#5773](https://github.com/manaflow-ai/cmux/pull/5773))
- Fix memory growth from retained publish responses and event-stream allocations ([#5664](https://github.com/manaflow-ai/cmux/pull/5664))
- Reduce background CPU from process polling and browser-availability checks ([#5759](https://github.com/manaflow-ai/cmux/pull/5759), [#5744](https://github.com/manaflow-ai/cmux/pull/5744))
- iOS (beta): park notification-tap deep links until the workspace can be opened, fix a false-fire render watchdog replay loop, cap the restoring-session wait for stale Macs, and localize push notification strings ([#5927](https://github.com/manaflow-ai/cmux/pull/5927), [#5869](https://github.com/manaflow-ai/cmux/pull/5869), [#5564](https://github.com/manaflow-ai/cmux/pull/5564), [#5519](https://github.com/manaflow-ai/cmux/pull/5519))

### Thanks to 12 contributors!

- [@abdullahnauman2](https://github.com/abdullahnauman2)
- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@denysshnurenko](https://github.com/denysshnurenko)
- [@Dukeman330](https://github.com/Dukeman330)
- [@haoranaaa](https://github.com/haoranaaa)
- [@kevinsslin](https://github.com/kevinsslin)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@Lipdog](https://github.com/Lipdog)
- [@lleewwiiss](https://github.com/lleewwiiss)
- [@matheustimbo](https://github.com/matheustimbo)
- [@yigitkonur](https://github.com/yigitkonur)

## [0.64.14] - 2026-06-06

### Added
- iPhone companion app (beta): pair an iPhone from the new Mobile Connect window (also in the command palette) and attach to your Mac's terminals from your phone, with a configurable pairing port and opt-in forwarding of terminal notifications; the iOS beta ships on TestFlight as cmux BETA ([#5079](https://github.com/manaflow-ai/cmux/pull/5079), [#5493](https://github.com/manaflow-ai/cmux/pull/5493), [#5489](https://github.com/manaflow-ai/cmux/pull/5489), [#5518](https://github.com/manaflow-ai/cmux/pull/5518))
- Drag a workspace into another window's sidebar to move it between windows, including grouped workspaces ([#5399](https://github.com/manaflow-ai/cmux/pull/5399))
- Sign In and Sign Out commands in the command palette ([#5529](https://github.com/manaflow-ai/cmux/pull/5529))
- OMP agent hook integration with notifications and session restore via `cmux hooks omp` ([#5413](https://github.com/manaflow-ai/cmux/pull/5413)) -- thanks @joshrzemien!

### Changed
- Custom sidebar extensions now run out-of-process with an isolated interpreter, so a broken sidebar can't hang or crash the app ([#5294](https://github.com/manaflow-ai/cmux/pull/5294), [#5382](https://github.com/manaflow-ai/cmux/pull/5382)) -- thanks @azooz2003-bit!
- Broader SwiftUI primitive coverage in the custom sidebar interpreter ([#5275](https://github.com/manaflow-ai/cmux/pull/5275)) -- thanks @azooz2003-bit!
- Browser omnibar: the first click that focuses the address bar selects the whole URL, later clicks place the caret (Chrome parity) ([#5462](https://github.com/manaflow-ai/cmux/pull/5462), [#5352](https://github.com/manaflow-ai/cmux/pull/5352))
- Browser chrome (omnibar font and toolbar icons) scales with the tab bar font size ([#5464](https://github.com/manaflow-ai/cmux/pull/5464))
- Sidebar workspace group headers scale with the sidebar font size ([#5401](https://github.com/manaflow-ai/cmux/pull/5401))
- Agent Hibernation defaults to a 5-second idle window when enabled ([#5449](https://github.com/manaflow-ai/cmux/pull/5449))
- Tighter fuzzy filtering for skill suggestions in the terminal textbox ([#5348](https://github.com/manaflow-ai/cmux/pull/5348))

### Fixed
- Keep actively-playing audio and video in browser panes alive when the pane is hidden ([#5412](https://github.com/manaflow-ai/cmux/pull/5412), [#5441](https://github.com/manaflow-ai/cmux/pull/5441))
- Fix a typing beachball in the browser omnibar with large browsing histories ([#5397](https://github.com/manaflow-ai/cmux/pull/5397))
- Fix the main window refusing to resize narrower than its current width ([#5474](https://github.com/manaflow-ai/cmux/pull/5474))
- Fix the sidebar close button hidden under wrapped workspace titles ([#5488](https://github.com/manaflow-ai/cmux/pull/5488))
- Fix notification sound selection so the picker previews the selected sound and notifications play it ([#5480](https://github.com/manaflow-ai/cmux/pull/5480))
- Restore the menu bar icon dropdown menu on click ([#5451](https://github.com/manaflow-ai/cmux/pull/5451))
- Fix OSC control sequences (e.g. terminal background color) printed as literal text when sent via `cmux send` ([#5509](https://github.com/manaflow-ai/cmux/pull/5509))
- Fix native Claude resume dropping cmux hooks, so notifications and status tracking keep working on resumed sessions ([#5430](https://github.com/manaflow-ai/cmux/pull/5430))
- Fix Agent Hibernation for node-backed Claude sessions ([#5433](https://github.com/manaflow-ai/cmux/pull/5433))
- Codex resume hardening: keep restored surfaces from jumbling and preserve `CODEX_HOME` so non-default Codex homes resume correctly ([#5351](https://github.com/manaflow-ai/cmux/pull/5351))
- Fix Cmd +/- zoom in the browser and Markdown viewer on non-US keyboard layouts ([#5394](https://github.com/manaflow-ai/cmux/pull/5394))
- Preserve syntax highlighting on changed lines in the diff viewer ([#5415](https://github.com/manaflow-ai/cmux/pull/5415))
- Fix a stale group name in the window title bar after renaming a workspace group ([#5408](https://github.com/manaflow-ai/cmux/pull/5408))
- Fix the Dock sidebar not rendering after closing and reopening it ([#5437](https://github.com/manaflow-ai/cmux/pull/5437))
- Fix OMO subagent pane respawn through the tmux compatibility shim ([#5465](https://github.com/manaflow-ai/cmux/pull/5465)) -- thanks @leodiegoo for the report!
- Reduce sidebar git activity by coalescing repeated metadata probes ([#5402](https://github.com/manaflow-ai/cmux/pull/5402))

### Thanks to 5 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@joshrzemien](https://github.com/joshrzemien)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@leodiegoo](https://github.com/leodiegoo)

## [0.64.13] - 2026-06-04

### Added
- Browser focus mode ([#4573](https://github.com/manaflow-ai/cmux/pull/4573))
- SSH agent forwarding for `cmux ssh`, so remote sessions can use your local SSH keys ([#5301](https://github.com/manaflow-ai/cmux/pull/5301))
- Vibe-codable custom sidebars: a runtime Swift interpreter for building your own sidebar, behind a Beta Features flag, with CLI validation and live reload ([#5254](https://github.com/manaflow-ai/cmux/pull/5254), [#5327](https://github.com/manaflow-ai/cmux/pull/5327)) -- thanks @azooz2003-bit!
- Browser mouse back and forward button support ([#5197](https://github.com/manaflow-ai/cmux/pull/5197))
- Persisted word-wrap setting for the file editor ([#5247](https://github.com/manaflow-ai/cmux/pull/5247))
- "Open Current Directory in Devin" command ([#5288](https://github.com/manaflow-ai/cmux/pull/5288)) -- thanks @MaxiAschenbrenner!
- Live status reporting in the Amp Neo session plugin, driving the cmux tab status bar ([#5235](https://github.com/manaflow-ai/cmux/pull/5235)) -- thanks @HamptonMakes!

### Changed
- Anchor the textbox autocomplete to the cursor ([#5021](https://github.com/manaflow-ai/cmux/pull/5021))
- Add a font-size popover to the Markdown viewer controls ([#5168](https://github.com/manaflow-ai/cmux/pull/5168))
- Open group config files in your configured editor ([#5250](https://github.com/manaflow-ai/cmux/pull/5250))
- Isolate browser WebKit process pools so one browser pane crashing no longer takes down the others ([#4987](https://github.com/manaflow-ai/cmux/pull/4987))
- Move large scrollback read-text work off the main actor to reduce UI hangs ([#5243](https://github.com/manaflow-ai/cmux/pull/5243)) -- thanks @azooz2003-bit!

### Fixed
- Fix a settings-observation task leak that grew the app process to 4.4 GB over ~23h ([#5310](https://github.com/manaflow-ai/cmux/pull/5310))
- Fix a browser pane render loop that re-navigated the WebView on every CoreAnimation commit (~39% main-thread CPU) ([#5311](https://github.com/manaflow-ai/cmux/pull/5311))
- Fix a WebKit post-wake crash with sleep/wake-aware hidden-webview discard scheduling ([#5315](https://github.com/manaflow-ai/cmux/pull/5315)) -- thanks @azooz2003-bit!
- Fix the Markdown and file-preview text editor hanging at 100% CPU on click or drag-select by forcing a TextKit 1 stack ([#5257](https://github.com/manaflow-ai/cmux/pull/5257))
- Stop cmux from launching child processes under Rosetta on Apple Silicon ([#5306](https://github.com/manaflow-ai/cmux/pull/5306)) -- thanks @CharlesWiltgen for the report!
- Recover terminal focus when the first responder is stranded in another window ([#5296](https://github.com/manaflow-ai/cmux/pull/5296))
- Fix the browser address bar so a single click places a caret instead of selecting the whole URL ([#5270](https://github.com/manaflow-ai/cmux/pull/5270))
- Fix copy-mode vim keys (j/k/h/l) swallowed under non-ASCII input sources (Korean, Japanese Kana, Zhuyin) ([#5292](https://github.com/manaflow-ai/cmux/pull/5292)) -- thanks @pstanton237!
- Fix terminal copy-mode cursor navigation ([#5328](https://github.com/manaflow-ai/cmux/pull/5328))
- Fix terminal selection on mouse-up while the find overlay is open ([#5335](https://github.com/manaflow-ai/cmux/pull/5335))
- Fix TextBox IME and input-source handling ([#5340](https://github.com/manaflow-ai/cmux/pull/5340))
- Fix the macOS "wants to access data from other apps" prompt on agent session start and quit by moving the control socket out of Application Support ([#5176](https://github.com/manaflow-ai/cmux/pull/5176))
- Fix Codex auto-resume emitting an invalid `-s disabled` sandbox flag ([#5276](https://github.com/manaflow-ai/cmux/pull/5276)) -- thanks @taonetm7 for the report!
- Fix agent session resume cd-ing into the wrong directory after a cwd drift, plus post-kill cwd handling ([#5300](https://github.com/manaflow-ai/cmux/pull/5300), [#5312](https://github.com/manaflow-ai/cmux/pull/5312))
- Fix restored cwd bindings after a reboot ([#5307](https://github.com/manaflow-ai/cmux/pull/5307))
- Fix a stale sidebar git branch after cd-ing out of a repo into a non-git directory ([#5279](https://github.com/manaflow-ai/cmux/pull/5279))
- Fix a TextBox teardown crash when toggling the sidebar background ([#5317](https://github.com/manaflow-ai/cmux/pull/5317))
- Fix a workspace-close teardown hang ([#5316](https://github.com/manaflow-ai/cmux/pull/5316)) -- thanks @azooz2003-bit!
- Fix the workspace-group "Delete Group" context-menu action being a no-op ([#5253](https://github.com/manaflow-ai/cmux/pull/5253))
- Fix the diff viewer showing a raw CLI error and beeping when there is no diff ([#5252](https://github.com/manaflow-ai/cmux/pull/5252))
- Fix sidebar drag-and-drop frame collection with the lazy (virtualized) sidebar ([#5325](https://github.com/manaflow-ai/cmux/pull/5325))
- Lazy-load file explorer roots to speed up opening the file tree ([#5342](https://github.com/manaflow-ai/cmux/pull/5342))
- Fix Claude workflow resume transcript resolution ([#5242](https://github.com/manaflow-ai/cmux/pull/5242)) -- thanks @azooz2003-bit!
- Fix opening the remote SSH file browser ([#5241](https://github.com/manaflow-ai/cmux/pull/5241)) -- thanks @azooz2003-bit!
- Fix custom-sidebar extension discovery for tagged builds ([#5267](https://github.com/manaflow-ai/cmux/pull/5267)) -- thanks @azooz2003-bit!
- Fix Sparkle update packaging and Claude hook transcript scaling ([#5202](https://github.com/manaflow-ai/cmux/pull/5202))

### Thanks to 8 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@CharlesWiltgen](https://github.com/CharlesWiltgen)
- [@HamptonMakes](https://github.com/HamptonMakes)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@MaxiAschenbrenner](https://github.com/MaxiAschenbrenner)
- [@pstanton237](https://github.com/pstanton237)
- [@taonetm7](https://github.com/taonetm7)

## [0.64.12] - 2026-06-02

### Added
- Configurable keyboard shortcut to open the diff viewer, editable in Settings ([#5178](https://github.com/manaflow-ai/cmux/pull/5178))
- Font size and zoom controls in the Markdown viewer ([#5163](https://github.com/manaflow-ai/cmux/pull/5163))

### Changed
- Gate the Feed behind Beta Features (mirroring Dock), off by default ([#5174](https://github.com/manaflow-ai/cmux/pull/5174))
- Improve the terminal text context menu ([#5135](https://github.com/manaflow-ai/cmux/pull/5135)) -- thanks @azooz2003-bit!
- Rank visible title matches above hidden metadata in the workspace switcher ([#5148](https://github.com/manaflow-ai/cmux/pull/5148))
- Build the release app with the macOS 26 SDK ([#5042](https://github.com/manaflow-ai/cmux/pull/5042))

### Fixed
- Fix Starship and other custom prompts going static in bash by composing the prompt bootstrap with the user's existing `PROMPT_COMMAND` ([#5187](https://github.com/manaflow-ai/cmux/pull/5187)) -- thanks @xzjncu for the report!
- Report remote PTY allocation failures loudly so `cmux ssh` no longer fails silently when remote PTY attach fails ([#5186](https://github.com/manaflow-ai/cmux/pull/5186)) -- thanks @windyslow for the report!
- Fix a main-thread hang from focus-surface broadcast re-entrancy triggered by custom shortcuts ([#5108](https://github.com/manaflow-ai/cmux/pull/5108)) -- thanks @wzh4464 for the report!
- Restore the right-click sidebar view switcher and built-in views (Default Workspaces, Project Worktrees, and others) ([#5182](https://github.com/manaflow-ai/cmux/pull/5182))
- Strip terminal-color OSC sequences from restored scrollback so old sessions no longer keep a previous theme's colors (white-on-white after a theme change) ([#5175](https://github.com/manaflow-ai/cmux/pull/5175))
- Fix the browser Web Inspector reopening by itself after manual close and navigation ([#5180](https://github.com/manaflow-ai/cmux/pull/5180))
- Honor the Settings rebinding of Global Search by parsing package object-form `cmux.json` shortcut bindings ([#5143](https://github.com/manaflow-ai/cmux/pull/5143))
- Fix Claude fork and resume failing when the session had changed directories ([#5154](https://github.com/manaflow-ai/cmux/pull/5154))
- Fix titlebar shortcut-hint pills clipped at the bottom on macOS 26.5 ([#5145](https://github.com/manaflow-ai/cmux/pull/5145))
- Fall back to the default sidebar when extensions are disabled ([#5127](https://github.com/manaflow-ai/cmux/pull/5127)) -- thanks @azooz2003-bit!
- Stabilize the git metadata FSEvents watcher to stop an event storm ([#5131](https://github.com/manaflow-ai/cmux/pull/5131)) -- thanks @azooz2003-bit! and @randybias for the report!
- Avoid E2BIG when the SSH startup script exceeds `MAX_ARG_STRLEN` ([#5133](https://github.com/manaflow-ai/cmux/pull/5133)) -- thanks @lauzierj!

### Thanks to 8 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@lauzierj](https://github.com/lauzierj)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@randybias](https://github.com/randybias)
- [@windyslow](https://github.com/windyslow)
- [@wzh4464](https://github.com/wzh4464)
- [@xzjncu](https://github.com/xzjncu)

## [0.64.11] - 2026-06-01

### Added
- Workspace groups: select sidebar workspaces and press ⌘⇧G to group them under a collapsible header, with an anchor workspace, drag-to-group, in-group reorder, per-group color and icon, unread badges on the header, and a Delete Group action that closes all members ([#4815](https://github.com/manaflow-ai/cmux/pull/4815))
- `cmux workspace-group` CLI namespace to create, remove, set-color, set-icon, move, and focus groups, with new-workspace placement configurable per group and via `cmux.json` ([#5018](https://github.com/manaflow-ai/cmux/pull/5018))
- Focus history and Recently Closed history: navigate back and forward through recently focused workspaces and windows from the titlebar, and reopen recently closed surfaces from a searchable history pane ([#4160](https://github.com/manaflow-ai/cmux/pull/4160))
- Agent Hibernation pauses idle agent sessions and restores them on demand to cut background resource use ([#4165](https://github.com/manaflow-ai/cmux/pull/4165))
- Detachable SSH PTY daemon keeps remote sessions alive across reconnects so SSH workspaces survive a dropped connection ([#4807](https://github.com/manaflow-ai/cmux/pull/4807))
- Configurable sidebar workspace font size, plus a workspace tab bar font size control capped at 14pt ([#4798](https://github.com/manaflow-ai/cmux/pull/4798))
- Browser tab audio mute toggle in the tab right-click menu, kept in sync with WebKit playback state ([#4911](https://github.com/manaflow-ai/cmux/pull/4911))
- Fork Conversation action in the tab right-click menu, with configurable fork destinations ([#4888](https://github.com/manaflow-ai/cmux/pull/4888), [#4986](https://github.com/manaflow-ai/cmux/pull/4986) -- thanks @lawrence703!)
- Xcode-style project visualizer pane ([#4996](https://github.com/manaflow-ai/cmux/pull/4996))
- `cmux diff` command opens a CodeView diff viewer, with large git diffs streamed into the viewer before full render ([#4451](https://github.com/manaflow-ai/cmux/pull/4451), [#5016](https://github.com/manaflow-ai/cmux/pull/5016))
- Send Ctrl-F to Terminal passthrough action to force-stop Claude Code agents ([#5011](https://github.com/manaflow-ai/cmux/pull/5011))
- Native Kiro CLI hook integration with notifications, task manager attribution, and session restore ([#4831](https://github.com/manaflow-ai/cmux/pull/4831))
- Default terminal registration so the system terminal preference resolves to cmux ([#4935](https://github.com/manaflow-ai/cmux/pull/4935))
- Configurable browser search providers ([#4849](https://github.com/manaflow-ai/cmux/pull/4849))
- Terminal textbox input with beta TextBox defaults settings ([#4333](https://github.com/manaflow-ai/cmux/pull/4333), [#4773](https://github.com/manaflow-ai/cmux/pull/4773))
- Viewport-aware workspace path display truncates sidebar paths to fit the available width ([#3730](https://github.com/manaflow-ai/cmux/pull/3730)) -- thanks @gonzaloserrano!
- Wrap long workspace titles in the sidebar instead of truncating ([#4848](https://github.com/manaflow-ai/cmux/pull/4848))
- Open cmd-clicked Markdown paths in the Markdown viewer ([#4864](https://github.com/manaflow-ai/cmux/pull/4864))
- Beta Features toggle gates the in-progress extension sidebar UI ([#5092](https://github.com/manaflow-ai/cmux/pull/5092))

### Changed
- Notifications popover redesigned: bigger, minimal layout with swipe-to-dismiss ([#4778](https://github.com/manaflow-ai/cmux/pull/4778))
- Use Hermes hook payloads for richer agent notifications ([#4851](https://github.com/manaflow-ai/cmux/pull/4851))
- Settings is now a top-level peer window instead of a floating child window ([#5081](https://github.com/manaflow-ai/cmux/pull/5081))
- Launch restored agent sessions through their saved startup commands ([#4777](https://github.com/manaflow-ai/cmux/pull/4777))
- Reduce browser WebView input latency ([#4863](https://github.com/manaflow-ai/cmux/pull/4863))
- Make the workspace sidebar lazy with `@Observable` drag state and batch sidebar actions for faster reorders on large sidebars ([#4736](https://github.com/manaflow-ai/cmux/pull/4736), [#4865](https://github.com/manaflow-ai/cmux/pull/4865))
- Make session index backfill linear so large session histories load faster ([#4868](https://github.com/manaflow-ai/cmux/pull/4868))
- Resolve TypeScript `.ts` files as text previews instead of routing them through QuickLook media ([#4924](https://github.com/manaflow-ai/cmux/pull/4924))
- Forward CLI subcommands from the GUI binary to the bundled CLI ([#4679](https://github.com/manaflow-ai/cmux/pull/4679)) -- thanks @tiffanysun1!

### Fixed
- Fix File Preview hang when drag-selecting large files ([#4962](https://github.com/manaflow-ai/cmux/pull/4962))
- Fix the File Preview Open With menu ([#4932](https://github.com/manaflow-ai/cmux/pull/4932))
- Stop stale closed-browser snapshots from reappearing in unrelated workspaces ([#4961](https://github.com/manaflow-ai/cmux/pull/4961))
- Fix zsh hook errors when the job table is saturated ([#4959](https://github.com/manaflow-ai/cmux/pull/4959))
- Fix bash job notification spam ([#4934](https://github.com/manaflow-ai/cmux/pull/4934))
- Fix Claude hooks-disabled environment passthrough ([#4418](https://github.com/manaflow-ai/cmux/pull/4418))
- Fix `NSFileHandle` process pipe read crashes ([#4800](https://github.com/manaflow-ai/cmux/pull/4800))
- Fix cmux terminal environment injection ([#4728](https://github.com/manaflow-ai/cmux/pull/4728))
- Recognize Eternal Terminal for remote file drops ([#4712](https://github.com/manaflow-ai/cmux/pull/4712))
- Fix Vault resume for non-ASCII paths ([#4683](https://github.com/manaflow-ai/cmux/pull/4683))
- Fix Markdown files with trailing punctuation being detected as URLs ([#4594](https://github.com/manaflow-ai/cmux/pull/4594)) -- thanks @jasonko!
- Fix the Reload Configuration menu action ([#4534](https://github.com/manaflow-ai/cmux/pull/4534))
- Fix OMO tmux compatibility session ids ([#4468](https://github.com/manaflow-ai/cmux/pull/4468))
- Fix equalize split span weighting so 3+ pane rows distribute evenly ([#4787](https://github.com/manaflow-ai/cmux/pull/4787))
- Fix matched sidebar terminal background ([#4780](https://github.com/manaflow-ai/cmux/pull/4780))
- Fix restore-previous-launch crash and preserve current work on restore ([#4982](https://github.com/manaflow-ai/cmux/pull/4982))
- Fix agent resume when the saved cwd was deleted ([#4859](https://github.com/manaflow-ai/cmux/pull/4859))
- Fix hidden Settings window burning CPU during Codex output ([#4661](https://github.com/manaflow-ai/cmux/pull/4661))
- Fix embedded Ghostty split theme resolution so split panes inherit the active theme ([#4795](https://github.com/manaflow-ai/cmux/pull/4795))
- Fix titlebar controls intercepting window drags and right-sidebar button clicks ([#5005](https://github.com/manaflow-ai/cmux/pull/5005), [#5102](https://github.com/manaflow-ai/cmux/pull/5102))
- Fix split zoom not clearing when the maximized tab is closed ([#5076](https://github.com/manaflow-ai/cmux/pull/5076))
- Fix spurious "Terminal needs approval" prompts from the Hermes pre-tool-call hook ([#5010](https://github.com/manaflow-ai/cmux/pull/5010))
- Fix Hermes session restore so a per-turn session-end is treated as a turn boundary, not a teardown ([#5009](https://github.com/manaflow-ai/cmux/pull/5009))
- Fix the JSONC comment skipper for CRLF line endings ([#4869](https://github.com/manaflow-ai/cmux/pull/4869))
- Fix Bonsplit tab indicator drift ([#4873](https://github.com/manaflow-ai/cmux/pull/4873))
- Open bare relative path arguments externally without requiring socket access ([#4812](https://github.com/manaflow-ai/cmux/pull/4812))
- Keep Cmd-Tab app switching off the session snapshot path ([#4613](https://github.com/manaflow-ai/cmux/pull/4613))
- Restore the sidebar minimum width and keep the titlebar stable at minimum width ([#5062](https://github.com/manaflow-ai/cmux/pull/5062), [#5089](https://github.com/manaflow-ai/cmux/pull/5089))

### Removed
- Remove History from the right sidebar ([#4785](https://github.com/manaflow-ai/cmux/pull/4785))
- Remove the terminal scrollbar workspace menu ([#5072](https://github.com/manaflow-ai/cmux/pull/5072))
- Stop bundling example sidebars in the app ([#4662](https://github.com/manaflow-ai/cmux/pull/4662))

### Thanks to 7 contributors!

- [@austinywang](https://github.com/austinywang)
- [@azooz2003-bit](https://github.com/azooz2003-bit)
- [@gonzaloserrano](https://github.com/gonzaloserrano)
- [@jasonko](https://github.com/jasonko)
- [@lawrence703](https://github.com/lawrence703)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@tiffanysun1](https://github.com/tiffanysun1)

## [0.64.10] - 2026-05-23

### Added
- Copy on Select setting copies the active terminal selection to the clipboard as soon as the mouse is released ([#4011](https://github.com/manaflow-ai/cmux/pull/4011)) -- thanks @kallioaleksi for the report!
- CmuxExtensionKit sidebar prototypes showcase the upcoming extension API for custom workspace sidebars ([#4309](https://github.com/manaflow-ai/cmux/pull/4309))
- Ghostty Settings command palette action opens the embedded Ghostty configuration directly ([#4654](https://github.com/manaflow-ai/cmux/pull/4654))
- Warn before, or hide, the tab close button to prevent stray accidental closes ([#4632](https://github.com/manaflow-ai/cmux/pull/4632))
- Skip the quit-confirm dialog on DEV builds and honor `app.confirmQuit` on stable/nightly ([db267718](https://github.com/manaflow-ai/cmux/commit/db26771847df84b44f585d352d1b3bd709cb9715))
- Keep Codex notifications after interrupted turns so the badge survives a ctrl-c mid-stream ([#4583](https://github.com/manaflow-ai/cmux/pull/4583))
- Move resume command approvals into `cmux.json` so per-repo configuration can preapprove agent resume invocations ([#4538](https://github.com/manaflow-ai/cmux/pull/4538))
- `cmux reorder-workspaces` accepts batch input, supports `--dry-run`, and emits reorder events ([#4507](https://github.com/manaflow-ai/cmux/pull/4507))

### Changed
- Move the browser loading spinner onto Core Animation so it stays smooth during heavy rendering ([#4600](https://github.com/manaflow-ai/cmux/pull/4600))
- Harden remote websocket PTY sessions against connection churn ([#4323](https://github.com/manaflow-ai/cmux/pull/4323))

### Fixed
- Fix the TaskManager snapshot-boundary violation that caused the 0.64.8 memory leak by keeping pane store references out of the lazy list subtree ([#4555](https://github.com/manaflow-ai/cmux/pull/4555))
- Fix the `runProcess` pipe teardown crash hit when a process exits during stdout drain ([#4568](https://github.com/manaflow-ai/cmux/pull/4568))
- Fix key repeat rendering lag in the terminal under sustained input ([#3986](https://github.com/manaflow-ai/cmux/pull/3986))
- Fix asymmetric equalize splits so a 3+ pane row distributes evenly even when one pane started larger ([#4381](https://github.com/manaflow-ai/cmux/pull/4381))
- Fix `cmux.json` split ratios so persisted ratios apply to restored splits ([#3980](https://github.com/manaflow-ai/cmux/pull/3980))
- Fix browser URL bar stealing focus on tab switch ([#4623](https://github.com/manaflow-ai/cmux/pull/4623))
- Forward Cmd+Up / Cmd+Down to the browser pane so Google Docs and other web apps can jump to top/bottom ([#4637](https://github.com/manaflow-ai/cmux/pull/4637))
- Fix close shortcuts targeting the original window when the user has moved focus to a different one ([#4615](https://github.com/manaflow-ai/cmux/pull/4615))
- Fix Ghostty split theme appearance resolution so a freshly split pane inherits the active theme ([#4567](https://github.com/manaflow-ai/cmux/pull/4567))
- Fix theme picker chrome preview sync so the swatch matches the applied chrome ([#4652](https://github.com/manaflow-ai/cmux/pull/4652))
- Fix sidebar edge fade background so the gradient blends with the active surface ([#4610](https://github.com/manaflow-ai/cmux/pull/4610))
- Fix markdown remote SVG image loading inside the markdown viewer ([#4533](https://github.com/manaflow-ai/cmux/pull/4533))
- Fix restored panel unread sidebar badges so badge state survives session restore ([6f1ecc9f](https://github.com/manaflow-ai/cmux/commit/6f1ecc9fbfdbe2a3e1bb29e3ec1c018459629e59))
- Prevent DEV builds from stealing the stable CLI socket when both run side-by-side ([5ab642a3](https://github.com/manaflow-ai/cmux/commit/5ab642a3e9f8878f76e8d525a8d0ccc8c359a69b))

### Thanks to 3 contributors!

- [@austinywang](https://github.com/austinywang)
- [@kallioaleksi](https://github.com/kallioaleksi)
- [@lawrencecchen](https://github.com/lawrencecchen)

## [0.64.9] - 2026-05-21

### Fixed
- Stop unbounded Git repository search past filesystem root so non-Git workspaces no longer grow RSS from ~450MB to 8GB and trigger the OOM killer ([#4557](https://github.com/manaflow-ai/cmux/pull/4557)) -- thanks @Luciferxie for the report!
- Restore the Browser Memory Saver default to on (discards hidden browser webview renderers after the discard delay) to mitigate the 0.64.8 memory regression ([#4545](https://github.com/manaflow-ai/cmux/pull/4545)) -- thanks @Luciferxie for the report!

### Thanks to 3 contributors!

- [@austinywang](https://github.com/austinywang)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@Luciferxie](https://github.com/Luciferxie)

## [0.64.8] - 2026-05-21

### Added
- Antigravity CLI integration with hook notifications, task manager attribution, and session restore ([bd4a31c0](https://github.com/manaflow-ai/cmux/commit/bd4a31c000fc6552e5041abe87e121fcee9162ce))
- Native Grok Vault resume support ([5708d67b](https://github.com/manaflow-ai/cmux/commit/5708d67bcdf11f76ff582217575b36facdd91705))
- `--window` routing for window-scoped CLI commands (workspace, pane, surface, SSH, VM, notifications, tree, top) ([#4211](https://github.com/manaflow-ai/cmux/pull/4211))
- Browser screenshot clipboard actions ([#4479](https://github.com/manaflow-ai/cmux/pull/4479))
- Attribute notifications to their source panel ([20691adb](https://github.com/manaflow-ai/cmux/commit/20691adb467c5989312ccce2974a9325c76d987d))

### Changed
- Keep browser webviews alive by default, reverting the 0.64.7 discard-by-default behavior ([#4388](https://github.com/manaflow-ai/cmux/pull/4388))
- Align titlebar controls with macOS traffic lights ([#4471](https://github.com/manaflow-ai/cmux/pull/4471))
- Localize Antigravity hook strings and running status ([861d43a9](https://github.com/manaflow-ai/cmux/commit/861d43a99d574a1a0f21c2805b38ed35a28de587), [b5a4d6dc](https://github.com/manaflow-ai/cmux/commit/b5a4d6dcfeaa967f2c793d1870bd494ea3290a4b))

### Fixed
- Prevent minimal-mode pane tabs from moving the window when dragged ([e7941740](https://github.com/manaflow-ai/cmux/commit/e79417400654f71f4a8a26f59d5abc316366307d))
- Fix Option dead-key accent composition so Option+n then a commits "ã" ([#4382](https://github.com/manaflow-ai/cmux/pull/4382)) -- thanks @moskoweb for the report!
- Route keyboard/menu equalize_splits through v2ProportionalEqualize so 3+ panes split evenly ([#4400](https://github.com/manaflow-ai/cmux/pull/4400)) -- thanks @mvanhorn!
- Fix Quick Look preview deactivation crash ([#4459](https://github.com/manaflow-ai/cmux/pull/4459))
- Fix QuickLook crash after proxy icon split close ([#4460](https://github.com/manaflow-ai/cmux/pull/4460))
- Fix git index.lock polling in sidebar metadata watcher ([#2797](https://github.com/manaflow-ai/cmux/pull/2797))
- Fix theme override path for channel builds (Nightly/Staging no longer retheme Release) ([#4484](https://github.com/manaflow-ai/cmux/pull/4484))
- Fix minimal-mode sidebar titlebar icon alignment ([#4481](https://github.com/manaflow-ai/cmux/pull/4481))
- Fix notification Settings open path ([#4456](https://github.com/manaflow-ai/cmux/pull/4456))
- Suppress nested agent hook notifications ([#4334](https://github.com/manaflow-ai/cmux/pull/4334))
- Fix Antigravity presentation and resume ([0f67df81](https://github.com/manaflow-ai/cmux/commit/0f67df81566d677194e469c060f2a9367db02f7b))
- Fix Antigravity Vault resume indexing ([9fa5d1d8](https://github.com/manaflow-ai/cmux/commit/9fa5d1d8724d4b65bf886d86cc7bb9e9c295a026))
- Fix Antigravity fallback session build ([80fe38d6](https://github.com/manaflow-ai/cmux/commit/80fe38d6d0b3252b8f2f3c27cd78c0ca0a183016))
- Fix Antigravity conversation sanitizer width ([8bd285a9](https://github.com/manaflow-ai/cmux/commit/8bd285a94798dd49791995b699c3c2267ae06b6a))
- Fix Grok agent-scoped Vault filtering ([12ae177f](https://github.com/manaflow-ai/cmux/commit/12ae177f19caf91389770488c8aa2d0c2a3717c1))
- Fix Grok Vault titles and icon ([84373476](https://github.com/manaflow-ai/cmux/commit/843734760f019873c68e40657e48f4c740f24867))
- Deduplicate Grok Vault sessions ([9f66dffd](https://github.com/manaflow-ai/cmux/commit/9f66dffd2c352b4bd4d817aa3fdca5b04f5edb96))
- Honor shell Grok homes in Vault, including custom hook state directories ([be8c37c4](https://github.com/manaflow-ai/cmux/commit/be8c37c4f7ca82b4acd6226a22c34f6c1bbc6414), [f95b25b9](https://github.com/manaflow-ai/cmux/commit/f95b25b996b679bf02b4db2e6b24a7e97f15e274))
- Restore compact pane tab width ([f0370709](https://github.com/manaflow-ai/cmux/commit/f0370709a008e5165457f9cfc9ad41e75ebc942c))
- Fix session search ripgrep cancellation crash ([fa623368](https://github.com/manaflow-ai/cmux/commit/fa62336863148202fdefe679f2665b5801b1443c))
- Preserve right sidebar remembered mode ([aac80054](https://github.com/manaflow-ai/cmux/commit/aac800543a098f026091ab38e0bdf78e8beba5ff))
- Persist restored pane notifications and resync restored notification badges ([e4856922](https://github.com/manaflow-ai/cmux/commit/e4856922b07f96f9d5065fc2a46da346dabd52a2), [9ffdb45a](https://github.com/manaflow-ai/cmux/commit/9ffdb45a54e2c80832e2c471c1d10db06233b474))
- Preserve workspace cwd metadata for registered agents ([9b1e186d](https://github.com/manaflow-ai/cmux/commit/9b1e186d2ea7ef67e7c624b5e011289462a56eac))
- Preserve transparent terminal hosting ([1ca56296](https://github.com/manaflow-ai/cmux/commit/1ca56296d6c47acbcb6edddb47e89bd159097e2e))
- Keep browser URL tied to committed navigation and harden provisional navigation state ([40863609](https://github.com/manaflow-ai/cmux/commit/4086360910a9f4d40312f0536fcb03cb662c4ea7), [e240c302](https://github.com/manaflow-ai/cmux/commit/e240c302a10d43dc8bbf7ff17700af514166316e))
- Fix sidebar overlay contrast scheme and keep sidebar chrome readable across themes ([452745b6](https://github.com/manaflow-ai/cmux/commit/452745b65753953fed9d66cbb26878d6f755315b), [4223df74](https://github.com/manaflow-ai/cmux/commit/4223df74efe9bf0292c0b1e420950fdcb40c4e12))
- Synchronize theme contrast on reload and align terminal scheme with live theme ([228f3abd](https://github.com/manaflow-ai/cmux/commit/228f3abdd9d1c8fb93f640c5c202e6d2c0dcd13a), [b6d34706](https://github.com/manaflow-ai/cmux/commit/b6d34706683f6f4bc5aec8a4054939c6465a854b))
- Reload themes through the cmux socket so theme changes propagate to running instances ([1be9d26c](https://github.com/manaflow-ai/cmux/commit/1be9d26c3d79c92eff85fd8693973b5d893cd29b))
- Foreground and reload after interactive theme picker ([b0f58e47](https://github.com/manaflow-ai/cmux/commit/b0f58e4761a6bce30b6a6c1abc3916134e16b234), [8a4e57cf](https://github.com/manaflow-ai/cmux/commit/8a4e57cf7db118faaa9a6e0409b4c63afde36d57))
- Ignore inherited socket context from other cmux bundles ([b361e9a2](https://github.com/manaflow-ai/cmux/commit/b361e9a2fc04902864dda8197d82000d3330d3bb))
- Preserve numbered shortcut stale-menu routing and remapped close defaults ([d198a962](https://github.com/manaflow-ai/cmux/commit/d198a96266990062d01a6d968158e64d773bd6a2), [f2b257fb](https://github.com/manaflow-ai/cmux/commit/f2b257fb452b59dc674da4cb91d9ea6e97538c88))
- Clear restored unread on workspace resume and defer dismissal to focused panel ([b24cf548](https://github.com/manaflow-ai/cmux/commit/b24cf5484f26ef14cd1b90813c695607aad3b684), [f594d5a8](https://github.com/manaflow-ai/cmux/commit/f594d5a808dcf84a9c7492a03bf074071df85877))
- Update Bonsplit minimal tab drag hit testing and keep titlebar drag handle out of pane tabs ([36fc880f](https://github.com/manaflow-ai/cmux/commit/36fc880fdd8a070a545fbb1febb04405543c00b6), [735dde1d](https://github.com/manaflow-ai/cmux/commit/735dde1dccd7e1902d13f1e46c1f99eff674f5cd))
- Gate process termination until launch succeeds and handle deferred cancellation edge cases ([a14ca57c](https://github.com/manaflow-ai/cmux/commit/a14ca57cd0621b5f0c9371bd0ac71bbf60243b90), [227305d5](https://github.com/manaflow-ai/cmux/commit/227305d522d49905c02ea4941e9578d7d1a70c7c))
- Deduplicate shell wrapper installer ([a21a21c5](https://github.com/manaflow-ai/cmux/commit/a21a21c55fc26ebf59a5dcff29d30b6f71933ea2))

### Thanks to 4 contributors!

- [@austinywang](https://github.com/austinywang)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@moskoweb](https://github.com/moskoweb)
- [@mvanhorn](https://github.com/mvanhorn)

## [0.64.7] - 2026-05-19

### Added
- Grok Build CLI integration with notifications, task manager, and session restore ([#4225](https://github.com/manaflow-ai/cmux/pull/4225))
- Surface resume bindings ([#4237](https://github.com/manaflow-ai/cmux/pull/4237))
- Allow tab header double-click to zoom panes ([#3892](https://github.com/manaflow-ai/cmux/pull/3892)) -- thanks @Litee for the report!
- Open crash diagnostics from notifications ([#4296](https://github.com/manaflow-ai/cmux/pull/4296))
- Toggle Unread shortcut ([#4231](https://github.com/manaflow-ai/cmux/pull/4231))
- Command palette toggle for file opening ([#4208](https://github.com/manaflow-ai/cmux/pull/4208))
- Agent conversation fork commands ([#4198](https://github.com/manaflow-ai/cmux/pull/4198))
- Let terminal tabs move into existing workspaces ([#3890](https://github.com/manaflow-ai/cmux/pull/3890))
- Browser: hidden webview discard settings ([#4245](https://github.com/manaflow-ai/cmux/pull/4245)) -- thanks @lidge-jun!
- Browser: expose webview lifecycle state in `top` ([#4243](https://github.com/manaflow-ai/cmux/pull/4243)) -- thanks @lidge-jun!
- Show `cmux open` in CLI help ([#4206](https://github.com/manaflow-ai/cmux/pull/4206))

### Changed
- Preload CLI-created browser panes offscreen so they're ready when the workspace becomes visible ([#4345](https://github.com/manaflow-ai/cmux/pull/4345))
- Discard hidden browser webviews to reclaim memory ([#4244](https://github.com/manaflow-ai/cmux/pull/4244)) -- thanks @lidge-jun!
- Avoid idle background terminal surface priming ([#4184](https://github.com/manaflow-ai/cmux/pull/4184))
- Reduce Cloud VM create overhead ([#4202](https://github.com/manaflow-ai/cmux/pull/4202))
- Optimize command palette search ([#4043](https://github.com/manaflow-ai/cmux/pull/4043))
- Drop runtime-only flags from agent resume commands ([#4196](https://github.com/manaflow-ai/cmux/pull/4196)) -- thanks @dangaogit for the report!
- Open markdown files through the shared markdown viewer path ([#4285](https://github.com/manaflow-ai/cmux/pull/4285))
- Mark workspace unread when any tab inside it is marked unread ([#4169](https://github.com/manaflow-ai/cmux/pull/4169))
- Preserve unread indicators across session restore ([#4130](https://github.com/manaflow-ai/cmux/pull/4130))
- Reconcile provider-deleted Cloud VMs before applying active VM limits ([94c0b709](https://github.com/manaflow-ai/cmux/commit/94c0b709a2242771db1f16d2db9360e0d9cf8fee))
- Skip the approval prompt for CLI resume commands ([1b5bc76b](https://github.com/manaflow-ai/cmux/commit/1b5bc76ba81761811695555156051a2f88631811))

### Fixed
- Fix NIGHTLY update bundle icon metadata ([#4353](https://github.com/manaflow-ai/cmux/pull/4353))
- Fix ripgrep resolution for Nix installs ([#3946](https://github.com/manaflow-ai/cmux/pull/3946)) -- thanks @afterthought for the report!
- Prevent omo plugin warning infinite loop ([#3960](https://github.com/manaflow-ai/cmux/pull/3960)) -- thanks @liyue2008 for the report!
- Don't auto-resume an agent that already exited before the snapshot ([#4269](https://github.com/manaflow-ai/cmux/pull/4269)) -- thanks @wowpotato!
- Fix markdown viewer image rendering ([#4288](https://github.com/manaflow-ai/cmux/pull/4288))
- Fix task manager process accounting accuracy ([#4132](https://github.com/manaflow-ai/cmux/pull/4132))
- Fix browser omnibar IME candidate window for Japanese / Zhuyin ([#4268](https://github.com/manaflow-ai/cmux/pull/4268))
- Fix Cmd-hover bounds for spaced file paths ([#4291](https://github.com/manaflow-ai/cmux/pull/4291))
- Fix light theme foreground rendering when using conditional `dark:X,light:Y` themes ([#4278](https://github.com/manaflow-ai/cmux/pull/4278))
- Suppress browser editing shortcut replay ([#4186](https://github.com/manaflow-ai/cmux/pull/4186))
- Discover cmux user themes so the light theme palette applies as expected ([#3956](https://github.com/manaflow-ai/cmux/pull/3956)) -- thanks @abdullahnauman2 for the report!
- Fix Web Inspector blank restore and close crash ([#4182](https://github.com/manaflow-ai/cmux/pull/4182))
- Fix variant-aware CLI socket fallback ([#3543](https://github.com/manaflow-ai/cmux/pull/3543))
- Cmd-click reload now duplicates the browser tab (Chrome parity) ([#4284](https://github.com/manaflow-ai/cmux/pull/4284))
- Fix surface tab bar action button clipping on window resize ([#4121](https://github.com/manaflow-ai/cmux/pull/4121)) -- thanks @jmoses26 for the report!
- Fix Claude sidebar resume so it no longer overrides `CLAUDE_CONFIG_DIR` and triggers first-run prompts ([#4116](https://github.com/manaflow-ai/cmux/pull/4116)) -- thanks @hexalellogram for the report!
- Keep SSH pane close from killing sibling panes ([#3995](https://github.com/manaflow-ai/cmux/pull/3995)) -- thanks @kylejcaron for the report!
- Fix background workspace PTY startup for socket-created surfaces ([#3876](https://github.com/manaflow-ai/cmux/pull/3876)) -- thanks @hummer98 for the report!
- Preserve Codex plugin config during hook setup ([#4270](https://github.com/manaflow-ai/cmux/pull/4270))
- Fix browser deep-link popups (slack://, discord://, zoom://, etc.) ([#4226](https://github.com/manaflow-ai/cmux/pull/4226))
- Fix offscreen terminal helper PTY startup ([#4233](https://github.com/manaflow-ai/cmux/pull/4233))
- Fix Cmd-N routing from the browser omnibar ([#4038](https://github.com/manaflow-ai/cmux/pull/4038))
- Fix omnibar arrow key focus races ([#4183](https://github.com/manaflow-ai/cmux/pull/4183))
- Fix browser `window.showOpenFilePicker` support ([#4122](https://github.com/manaflow-ai/cmux/pull/4122)) -- thanks @ZhuYichuan for the report!
- Fix task manager attribution for launchd-parented helpers ([#4190](https://github.com/manaflow-ai/cmux/pull/4190))
- Fix background `new-workspace` commands ([#4137](https://github.com/manaflow-ai/cmux/pull/4137))
- Fix Slack composer Cmd+C in browser panes ([#4126](https://github.com/manaflow-ai/cmux/pull/4126))
- Fix permission notifications after auto-allow ([274128ec](https://github.com/manaflow-ai/cmux/commit/274128ec607500dcfc44cfe8495dae40eee87a68))
- Fix markdown and file preview panel session reuse ([838ad59f](https://github.com/manaflow-ai/cmux/commit/838ad59fed4e34ac913dc65ab9d7e391abaa708f))
- Fix nightly startup crash ([76ba2bfd](https://github.com/manaflow-ai/cmux/commit/76ba2bfde0ee6b7ef8773c2cb5a7897924457616))

### Thanks to 14 contributors!

- [@abdullahnauman2](https://github.com/abdullahnauman2)
- [@afterthought](https://github.com/afterthought)
- [@austinywang](https://github.com/austinywang)
- [@dangaogit](https://github.com/dangaogit)
- [@hexalellogram](https://github.com/hexalellogram)
- [@hummer98](https://github.com/hummer98)
- [@jmoses26](https://github.com/jmoses26)
- [@kylejcaron](https://github.com/kylejcaron)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@lidge-jun](https://github.com/lidge-jun)
- [@Litee](https://github.com/Litee)
- [@liyue2008](https://github.com/liyue2008)
- [@wowpotato](https://github.com/wowpotato)
- [@ZhuYichuan](https://github.com/ZhuYichuan)

## [0.64.6] - 2026-05-14

### Added
- Command palette toggles for boolean Settings rows, including iMessage Mode ([f85cc56a](https://github.com/manaflow-ai/cmux/commit/f85cc56ae99c235c61ea6ef091e88ccca6d4171d))

### Changed
- Improve Cloud VM error guidance with sign-in steps, unknown-flag suggestions, and usage examples ([#4094](https://github.com/manaflow-ai/cmux/pull/4094))
- Use transparent backgrounds for file preview panels so previews follow the active Ghostty theme opacity ([#4088](https://github.com/manaflow-ai/cmux/pull/4088))

### Fixed
- Fix `cmux ssh` dropping keystrokes after connecting — the backgrounded ssh inside the startup wrapper now inherits the wrapper's stdin so typing reaches the remote shell ([#4135](https://github.com/manaflow-ai/cmux/pull/4135)) -- thanks @kays0x for the fix, @kenfdev and @liudp1988 for the reports!
- Keep the selected workspace visible after sidebar reorders ([#4083](https://github.com/manaflow-ai/cmux/pull/4083))
- Fix Pi Vault icon and JSONL session titles ([#4120](https://github.com/manaflow-ai/cmux/pull/4120))

### Thanks to 5 contributors!

- [@austinywang](https://github.com/austinywang)
- [@kays0x](https://github.com/kays0x)
- [@kenfdev](https://github.com/kenfdev)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@liudp1988](https://github.com/liudp1988)

## [0.64.5] - 2026-05-13

### Added
- Codex Teams subagent panes that map `codex-teams` sessions into native cmux panes ([#4056](https://github.com/manaflow-ai/cmux/pull/4056))
- Task Manager column sorting and Program Totals that aggregate repeated processes by name ([#4066](https://github.com/manaflow-ai/cmux/pull/4066))
- Amp built-in restore and session plugin with hook installer ([be769af3](https://github.com/manaflow-ai/cmux/commit/be769af31d1adb5d9d00237a1f29b325a09c08f6)) -- thanks @comp615!
- Menubar global search across windows, workspaces, panes, and surfaces ([#3908](https://github.com/manaflow-ai/cmux/pull/3908))
- Open right sidebar tools as panes ([#4065](https://github.com/manaflow-ai/cmux/pull/4065))
- Workspace cwd inheritance setting ([#3921](https://github.com/manaflow-ai/cmux/pull/3921))
- Right-sidebar CLI command parity ([#3810](https://github.com/manaflow-ai/cmux/pull/3810))
- Bring notification CLI to panel parity with dismiss, mark-read, open, and jump-to-unread ([#3811](https://github.com/manaflow-ai/cmux/pull/3811))
- Open supported files in cmux on cmd-click ([#4041](https://github.com/manaflow-ai/cmux/pull/4041))
- Unread defer shortcut ([#4086](https://github.com/manaflow-ai/cmux/pull/4086))
- Pi agent icon ([#4057](https://github.com/manaflow-ai/cmux/pull/4057))
- iMessage workspace ordering and live message previews ([#4062](https://github.com/manaflow-ai/cmux/pull/4062))

### Changed
- Enable Feed by default ([#3854](https://github.com/manaflow-ai/cmux/pull/3854))
- Keep manually marked workspace and tab unread state sticky until you interact with the terminal, so navigation and focus don't clear it ([#4104](https://github.com/manaflow-ai/cmux/pull/4104))
- Route markdown paths from `cmux open` and `file.open` into markdown preview panels instead of generic file preview panels ([#4085](https://github.com/manaflow-ai/cmux/pull/4085))
- Rewritten Markdown viewer with a webview-based renderer ([#3664](https://github.com/manaflow-ai/cmux/pull/3664)) -- thanks @tobi!
- Auto-preserve Vertex/Bedrock auth env when launching the Claude wrapper inside cmux ([#3714](https://github.com/manaflow-ai/cmux/pull/3714)) -- thanks @psh4607!
- Approve installed Codex hooks during initial setup ([#4075](https://github.com/manaflow-ai/cmux/pull/4075))
- Hide sidebar descriptions in title-only mode ([#4040](https://github.com/manaflow-ai/cmux/pull/4040))
- Limit Cloud VMs by active provider state ([#4046](https://github.com/manaflow-ai/cmux/pull/4046))
- Save crash diagnostics under cmux state ([#4077](https://github.com/manaflow-ai/cmux/pull/4077))
- Reset Kitty keyboard mode at shell prompt boundaries ([#3870](https://github.com/manaflow-ai/cmux/pull/3870))
- Narrow IME candidate key suppression ([#3867](https://github.com/manaflow-ai/cmux/pull/3867))
- Keep Claude running after `/clear` ([#3631](https://github.com/manaflow-ai/cmux/pull/3631))
- Clarify in `cmux --help` that `reload-config` covers Ghostty config too ([#4060](https://github.com/manaflow-ai/cmux/pull/4060))

### Fixed
- Fix Korean 2-Set IME left/right terminal arrows ([#4095](https://github.com/manaflow-ai/cmux/pull/4095))
- Fix terminal portal resize lag ([#4102](https://github.com/manaflow-ai/cmux/pull/4102))
- Fix Settings search synonyms ([#4082](https://github.com/manaflow-ai/cmux/pull/4082))
- Fix sidebar unread badge after re-marking notifications ([#4084](https://github.com/manaflow-ai/cmux/pull/4084))
- Close browser panels when pages request window close ([#4070](https://github.com/manaflow-ai/cmux/pull/4070))
- Fix new-workspace caller window routing ([#4042](https://github.com/manaflow-ai/cmux/pull/4042))
- Prevent display-link crash from terminal portal layout reentry ([#3885](https://github.com/manaflow-ai/cmux/pull/3885))
- Fix shared WebView task manager attribution
- Fix stale SSH ControlPath cleanup before pane launch ([#3894](https://github.com/manaflow-ai/cmux/pull/3894))
- Prevent Metal renderer row rebuild crash ([#3916](https://github.com/manaflow-ai/cmux/pull/3916))
- Fix garbled Chinese paste text ([#3929](https://github.com/manaflow-ai/cmux/pull/3929))
- Fix cmux frontmost state without keyboard focus ([#3907](https://github.com/manaflow-ai/cmux/pull/3907))
- Reject unsupported durable Claude cron requests ([#3905](https://github.com/manaflow-ai/cmux/pull/3905))
- Use absolute remote path for cmuxd-remote scp upload ([#3880](https://github.com/manaflow-ai/cmux/pull/3880)) -- thanks @bcb225 for the report!
- Fix browser Return beep during sign-in ([#3843](https://github.com/manaflow-ai/cmux/pull/3843))
- Honor focusPaneOnFirstClick for minimal-mode chrome and workspace sidebar ([#3881](https://github.com/manaflow-ai/cmux/pull/3881)) -- thanks @rursache for the report!
- Preserve window position across sleep/wake with multiple monitors ([#3882](https://github.com/manaflow-ai/cmux/pull/3882)) -- thanks @al3kaz for the report!
- Fix terminal TUI background seam ([#3903](https://github.com/manaflow-ai/cmux/pull/3903))
- Pass Claude subcommands through the cmux wrapper ([#3871](https://github.com/manaflow-ai/cmux/pull/3871)) -- thanks @abdelibrahim-hh for the report!
- Open bare `window.open(_blank)` without features as a tab instead of a popup ([#3245](https://github.com/manaflow-ai/cmux/pull/3245)) -- thanks @azu for the report!
- Clear sidebar freeze after color/reorder so workspace rows keep updating ([#3874](https://github.com/manaflow-ai/cmux/pull/3874)) -- thanks @michaellopez for the report!
- Keep update pill polling current after the first update ([#3833](https://github.com/manaflow-ai/cmux/pull/3833))
- Redraw cmux window on focus regain even when the cursor is over the sidebar resize handle ([#3879](https://github.com/manaflow-ai/cmux/pull/3879)) -- thanks @mikesmitty for the report!
- Fix Cloud VM SSH attach and baked tooling ([#3786](https://github.com/manaflow-ai/cmux/pull/3786))
- Fix multi-image terminal drops ([#3769](https://github.com/manaflow-ai/cmux/pull/3769))
- Cover right sidebar tool panel in search
- Skip unrestorable Claude startup sessions ([#4079](https://github.com/manaflow-ai/cmux/pull/4079))
- Fix repeated assistant iMessage completions
- Sanitize Claude Agent View passthrough env

### Thanks to 12 contributors!

- [@abdelibrahim-hh](https://github.com/abdelibrahim-hh)
- [@al3kaz](https://github.com/al3kaz)
- [@austinywang](https://github.com/austinywang)
- [@azu](https://github.com/azu)
- [@bcb225](https://github.com/bcb225)
- [@comp615](https://github.com/comp615)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@michaellopez](https://github.com/michaellopez)
- [@mikesmitty](https://github.com/mikesmitty)
- [@psh4607](https://github.com/psh4607)
- [@rursache](https://github.com/rursache)
- [@tobi](https://github.com/tobi)

## [0.64.4] - 2026-05-11

### Added
- Add `warnBeforeClosingTab` close-warning toggle to opt back into the close confirmation prompt ([#2808](https://github.com/manaflow-ai/cmux/pull/2808)) -- thanks @dandaka for the report!
- Add `cmux browser cookies import` CLI for bringing cookies into cmux browser panes ([#3770](https://github.com/manaflow-ai/cmux/pull/3770))
- Add guarded `cmux://ssh` deep links that prompt before launching SSH ([#3677](https://github.com/manaflow-ai/cmux/pull/3677))
- Restore Vault Pi agent sessions across relaunch ([#3582](https://github.com/manaflow-ai/cmux/pull/3582), [#3636](https://github.com/manaflow-ai/cmux/pull/3636)) -- thanks @garizs for the report!
- Add Hermes Agent hook support ([#3585](https://github.com/manaflow-ai/cmux/pull/3585))
- Per-agent toggles for hiding Claude, Codex, OpenCode, Gemini, and Rovo Dev session restore ([#3616](https://github.com/manaflow-ai/cmux/pull/3616))
- Add Insert Path and Insert Relative Path context menu items in the file explorer ([#3620](https://github.com/manaflow-ai/cmux/pull/3620))
- Restore SSH workspace descriptors on relaunch ([#3576](https://github.com/manaflow-ai/cmux/pull/3576))
- Follow SSH workspaces in the Files sidebar so the remote root replaces the local macOS path ([#3721](https://github.com/manaflow-ai/cmux/pull/3721)) -- thanks @Lots-ninety-nine for the report!
- Add Welcome sidebar toggle shortcuts ([#3748](https://github.com/manaflow-ai/cmux/pull/3748))

### Changed
- File drop routing now defaults to text with Shift used as the split override.
- Allow HTTP localhost subdomains in browser panes ([#3764](https://github.com/manaflow-ai/cmux/pull/3764))
- Make browser find shortcuts respect remaps ([#3728](https://github.com/manaflow-ai/cmux/pull/3728))
- Make Close Tab remaps own browser popup close ([#3830](https://github.com/manaflow-ai/cmux/pull/3830))
- Alias top-level auth commands so `cmux signin` and `cmux signout` work without the `auth` prefix.

### Fixed
- Fix stale terminal foreground after theme switch leaving white-on-white text in running sessions ([#3852](https://github.com/manaflow-ai/cmux/pull/3852))
- Fix managed defaults replay overriding user changes after every `cmux.json` reload ([#3847](https://github.com/manaflow-ai/cmux/pull/3847))
- Preserve the Claude wrapper dev channel resume flag ([#3752](https://github.com/manaflow-ai/cmux/pull/3752)) -- thanks @Clean-Cole!
- Fix SSH browser loopback fetches reaching backends on second forwarded ports ([#3820](https://github.com/manaflow-ai/cmux/pull/3820))
- Fix modified Backspace deleting more than one character when an omnibar inline completion is showing ([#3842](https://github.com/manaflow-ai/cmux/pull/3842))
- Close Web Inspector before browser host teardown to prevent a UAF crash on pane close ([#3835](https://github.com/manaflow-ai/cmux/pull/3835))
- Fix Files sidebar find result aggregation ([#3818](https://github.com/manaflow-ai/cmux/pull/3818))
- Fix Escape dismissing the command palette ([#3823](https://github.com/manaflow-ai/cmux/pull/3823))
- Resume Claude, Codex, and OpenCode sessions from the session's original cwd.
- Fix Close Other Tabs targeting all tabs in the pane right-click menu ([#3628](https://github.com/manaflow-ai/cmux/pull/3628)) -- thanks @flatsponge for the report!
- Clear surface notifications during pane teardown so workspace badges don't stay stuck ([#3744](https://github.com/manaflow-ai/cmux/pull/3744))
- Fix folder proxy icon drag ([#3804](https://github.com/manaflow-ai/cmux/pull/3804)) -- thanks @lederniermagicien!
- Fix right sidebar shortcut defaults ([#3784](https://github.com/manaflow-ai/cmux/pull/3784))
- Fix right sidebar titlebar double-click ([#3750](https://github.com/manaflow-ai/cmux/pull/3750))
- Fix right sidebar Find typing lag ([#3739](https://github.com/manaflow-ai/cmux/pull/3739))
- Route SSH image drops through the terminal text path.
- Fix terminal top-row click routing ([#3720](https://github.com/manaflow-ai/cmux/pull/3720))
- Fix Mark Workspace as Unread enablement ([#3727](https://github.com/manaflow-ai/cmux/pull/3727)) -- thanks @mfn for the report!
- Fix Cmd-W to close Task Manager and auxiliary windows.
- Fix command palette arrow keys and no-match flash.
- Restore Zhuyin IME candidate marked-text handling ([#3574](https://github.com/manaflow-ai/cmux/pull/3574)) -- thanks @yuanganai for the report!
- Fix Task Manager CPU sampling ([#3588](https://github.com/manaflow-ai/cmux/pull/3588))
- Fix Cmd+N window size after the last window closes ([#3611](https://github.com/manaflow-ai/cmux/pull/3611)) -- thanks @bigtruth for the report!
- Fix Match Terminal Background sidebar toggle snapping back on ([#3635](https://github.com/manaflow-ai/cmux/pull/3635))
- Count cmux app RSS in Task Manager totals ([#3587](https://github.com/manaflow-ai/cmux/pull/3587))
- Keep Settings layered above the main window ([#3612](https://github.com/manaflow-ai/cmux/pull/3612))
- Forward Left/Right arrow keys to the browser surface ([#3663](https://github.com/manaflow-ai/cmux/pull/3663)) -- thanks @kimdane0115 for the report!
- Fix Rovo Dev transcript previews ([#3666](https://github.com/manaflow-ai/cmux/pull/3666))

### Thanks to 12 contributors!

- [@austinywang](https://github.com/austinywang)
- [@bigtruth](https://github.com/bigtruth)
- [@Clean-Cole](https://github.com/Clean-Cole)
- [@dandaka](https://github.com/dandaka)
- [@flatsponge](https://github.com/flatsponge)
- [@garizs](https://github.com/garizs)
- [@kimdane0115](https://github.com/kimdane0115)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@lederniermagicien](https://github.com/lederniermagicien)
- [@Lots-ninety-nine](https://github.com/Lots-ninety-nine)
- [@mfn](https://github.com/mfn)
- [@yuanganai](https://github.com/yuanganai)

## [0.64.3] - 2026-05-05

### Added
- Added Show in Finder to the workspace sidebar right-click menu.
- `cmux config` CLI with `cmux config doctor` for validating `cmux.json` without a socket, plus `cmux config path`, `cmux config docs`, and `cmux config reload` aliases ([#3454](https://github.com/manaflow-ai/cmux/pull/3454))

### Fixed
- Fix launch crash from off-main-thread CoreAnimation transactions when reapplying managed settings ([#3598](https://github.com/manaflow-ai/cmux/pull/3598))
- Fix file preview drag-and-drop so Finder and sidebar drops route into the hovered pane and tab bar drops insert as preview tabs ([#3539](https://github.com/manaflow-ai/cmux/pull/3539))

### Thanks to 2 contributors!

- [@austinywang](https://github.com/austinywang)
- [@lawrencecchen](https://github.com/lawrencecchen)

## [0.64.2] - 2026-05-05

### Fixed
- Fix launch crash on v0.64.1 caused by the bundled CLI failing to load the Sentry framework ([#3565](https://github.com/manaflow-ai/cmux/pull/3565)) -- thanks @hyi1233 for the report!
- Keep SSH sessions alive when closing a pane ([#3566](https://github.com/manaflow-ai/cmux/pull/3566)) -- thanks @kylejcaron for the report!
- Restore sidebar scroller visibility to reflect real overflow state ([#3570](https://github.com/manaflow-ai/cmux/pull/3570)) -- thanks @ibagur for the report!
- Fix Finder image drops into Claude Code terminals ([#3567](https://github.com/manaflow-ai/cmux/pull/3567)) -- thanks @streeyt for the report!
- Open links in the Markdown panel via an explicit OpenURLAction ([#3558](https://github.com/manaflow-ai/cmux/pull/3558)) -- thanks @psh4607!
- Prevent recursive lock crash on cmd-clicked Markdown viewer route and stop dropping fragment/query URLs ([#3559](https://github.com/manaflow-ai/cmux/pull/3559)) -- thanks @psh4607! Reported by @addisonlynch.
- Stop the Claude wrapper from auto-adding bypass-permissions flags and preserve user-provided `ANTHROPIC_BASE_URL` and `ANTHROPIC_AUTH_TOKEN` through terminal startup ([#3564](https://github.com/manaflow-ai/cmux/pull/3564))

### Thanks to 7 contributors!

- [@addisonlynch](https://github.com/addisonlynch)
- [@austinywang](https://github.com/austinywang)
- [@hyi1233](https://github.com/hyi1233)
- [@ibagur](https://github.com/ibagur)
- [@kylejcaron](https://github.com/kylejcaron)
- [@psh4607](https://github.com/psh4607)
- [@streeyt](https://github.com/streeyt)

## [0.64.1] - 2026-05-05

### Fixed
- Fix sidebar workspace close (×) button intermittently failing to appear on hover ([#3546](https://github.com/manaflow-ai/cmux/pull/3546))

### Thanks to 1 contributor!

- [@austinywang](https://github.com/austinywang)

## [0.64.0] - 2026-05-05

### Added
- Restore prior panes and resume Claude Code, Codex, OpenCode, Gemini, and Rovo Dev sessions across relaunch, including when you close the last window with the red X ([#2936](https://github.com/manaflow-ai/cmux/pull/2936), [#2978](https://github.com/manaflow-ai/cmux/pull/2978), [#3259](https://github.com/manaflow-ai/cmux/pull/3259), [#3419](https://github.com/manaflow-ai/cmux/pull/3419), [#3429](https://github.com/manaflow-ai/cmux/pull/3429), [#3487](https://github.com/manaflow-ai/cmux/pull/3487), [#3528](https://github.com/manaflow-ai/cmux/pull/3528), [#3530](https://github.com/manaflow-ai/cmux/pull/3530), [#3535](https://github.com/manaflow-ai/cmux/pull/3535))
- Passkey, WebAuthn, and FIDO2 support in browser panes ([#2660](https://github.com/manaflow-ai/cmux/pull/2660), [#2727](https://github.com/manaflow-ai/cmux/pull/2727), [#2905](https://github.com/manaflow-ai/cmux/pull/2905), [#2908](https://github.com/manaflow-ai/cmux/pull/2908))
- Task Manager window and `cmux top` CLI for window, workspace, pane, surface, and browser webview snapshots ([#3290](https://github.com/manaflow-ai/cmux/pull/3290), [#3471](https://github.com/manaflow-ai/cmux/pull/3471))
- Finder-like file explorer sidebar with SSH support ([#1963](https://github.com/manaflow-ai/cmux/pull/1963))
- File preview panels in the sidebar ([#3139](https://github.com/manaflow-ai/cmux/pull/3139))
- Menu bar only mode ([#3181](https://github.com/manaflow-ai/cmux/pull/3181))
- System-wide hotkey to show and hide cmux windows ([#2389](https://github.com/manaflow-ai/cmux/pull/2389))
- Cursor and Gemini CLI agent integrations with `setup-hooks` ([#2717](https://github.com/manaflow-ai/cmux/pull/2717))
- iMessage mode for agent prompts ([#3252](https://github.com/manaflow-ai/cmux/pull/3252))
- Settings sidebar shell and unified config utility window with cmux, Ghostty, and synced tabs ([#3024](https://github.com/manaflow-ai/cmux/pull/3024), [#3244](https://github.com/manaflow-ai/cmux/pull/3244), [#3400](https://github.com/manaflow-ai/cmux/pull/3400))
- Make `cmux.json` the canonical settings file with JSONC parsing and legacy `settings.json` fallback ([#3409](https://github.com/manaflow-ai/cmux/pull/3409), [#3424](https://github.com/manaflow-ai/cmux/pull/3424))
- Configurable `cmux.json` workspace and tab bar plus-button actions ([#3084](https://github.com/manaflow-ai/cmux/pull/3084), [#3348](https://github.com/manaflow-ai/cmux/pull/3348))
- Configurable surface tab bar font size ([#2645](https://github.com/manaflow-ai/cmux/pull/2645))
- Configurable workspace recoloring actions, default-bound to Ctrl+Option+0 through Ctrl+Option+9 ([#3327](https://github.com/manaflow-ai/cmux/pull/3327))
- Allow space as a bindable key, allow keyboard shortcuts to be unbound, and make reload and rename shortcuts context-aware ([#3333](https://github.com/manaflow-ai/cmux/pull/3333), [#3334](https://github.com/manaflow-ai/cmux/pull/3334), [#3468](https://github.com/manaflow-ai/cmux/pull/3468))
- Inline recorder messages explaining shortcut rejections and offering localized Reassign for conflicts ([#3035](https://github.com/manaflow-ai/cmux/pull/3035))
- Help menu with cmux docs nav, Skills, Agent Integrations submenu, and `skills.sh` install flow ([#3402](https://github.com/manaflow-ai/cmux/pull/3402))
- Find in directory shortcut ([#3208](https://github.com/manaflow-ai/cmux/pull/3208))
- Move tabs into new workspaces ([#3285](https://github.com/manaflow-ai/cmux/pull/3285))
- Hover tooltips on workspace and pane tabs ([#3329](https://github.com/manaflow-ai/cmux/pull/3329))
- Command palette ID copy actions and copy ID context menu actions ([#3183](https://github.com/manaflow-ai/cmux/pull/3183), [#3247](https://github.com/manaflow-ai/cmux/pull/3247))
- Command palette actions for right sidebar modes ([#3408](https://github.com/manaflow-ai/cmux/pull/3408))
- macOS clear glass background blur support ([#3313](https://github.com/manaflow-ai/cmux/pull/3313))
- Focus-neutral split-off layout command ([#3484](https://github.com/manaflow-ai/cmux/pull/3484))
- `--layout` parameter on `workspace.create` for programmatic split layouts ([#2916](https://github.com/manaflow-ai/cmux/pull/2916)) -- thanks @talldan!
- Korean (ko) localization ([#2885](https://github.com/manaflow-ai/cmux/pull/2885)) -- thanks @say8425!
- Opt-in setting to open Cmd-clicked Markdown files in the cmux Markdown viewer ([#2904](https://github.com/manaflow-ai/cmux/pull/2904)) -- thanks @SeongJaeSong!
- cmux browser disable switch ([#3256](https://github.com/manaflow-ai/cmux/pull/3256))
- Markdown and plain-text variants for docs pages plus `/llms.txt` index for agent consumption ([#3410](https://github.com/manaflow-ai/cmux/pull/3410))

### Changed
- Coalesce sidebar PR polling per-repo, drop checks fetch, and state-machine the probe queue to avoid GitHub rate limits ([#2585](https://github.com/manaflow-ai/cmux/pull/2585), [#2662](https://github.com/manaflow-ai/cmux/pull/2662))
- Speed up large terminal pastes by skipping eager HTML/RTF decoding when plain text is available ([#3000](https://github.com/manaflow-ai/cmux/pull/3000))
- Use workspace color for selected sidebar rows and the left rail ([#3038](https://github.com/manaflow-ai/cmux/pull/3038), [#3082](https://github.com/manaflow-ai/cmux/pull/3082), [#3310](https://github.com/manaflow-ai/cmux/pull/3310))
- Improve default light and dark theme fallback ([#3123](https://github.com/manaflow-ai/cmux/pull/3123))
- Sidebar PR clickability defaults to on, with visibility split from clickability as a separate setting ([#3273](https://github.com/manaflow-ai/cmux/pull/3273), [#3492](https://github.com/manaflow-ai/cmux/pull/3492))
- Make hook notifications non-blocking ([#3218](https://github.com/manaflow-ai/cmux/pull/3218))
- Clean up Claude session titles, render slash-command markup as readable titles, and skip meta caveats ([#3211](https://github.com/manaflow-ai/cmux/pull/3211))
- Apply sidebar background to right panel and consolidate sidebar settings ([#3103](https://github.com/manaflow-ai/cmux/pull/3103), [#3400](https://github.com/manaflow-ai/cmux/pull/3400))
- Improve settings search aliases with localized variants ([#3294](https://github.com/manaflow-ai/cmux/pull/3294), [#3296](https://github.com/manaflow-ai/cmux/pull/3296))
- Disable right sidebar horizontal scroll ([#3202](https://github.com/manaflow-ai/cmux/pull/3202))
- Optimize surface config reload ([#3480](https://github.com/manaflow-ai/cmux/pull/3480))
- Auto-hide terminal scroll bar with disable setting on TUI alt-screen ([#2678](https://github.com/manaflow-ai/cmux/pull/2678), [#2729](https://github.com/manaflow-ai/cmux/pull/2729))
- Show Codex TUI errors in the sidebar ([#3212](https://github.com/manaflow-ai/cmux/pull/3212))
- Keep Cmd-Shift-N windows on the source display ([#3214](https://github.com/manaflow-ai/cmux/pull/3214))
- Select find text on repeated Cmd+F ([#3314](https://github.com/manaflow-ai/cmux/pull/3314))
- Disable Claude OSC notifications in the cmux wrapper and gate Claude OSC suppression on integration setting ([#3418](https://github.com/manaflow-ai/cmux/pull/3418), [#3474](https://github.com/manaflow-ai/cmux/pull/3474))
- Namespace agent hook CLI commands ([#3298](https://github.com/manaflow-ai/cmux/pull/3298))

### Fixed
- Fix shell integration not injected when Ghostty `ZDOTDIR` overrides the wrapper ([#2778](https://github.com/manaflow-ai/cmux/pull/2778)) -- thanks @michaeljauk!
- Allow symlinked Ghostty config files ([#2813](https://github.com/manaflow-ai/cmux/pull/2813)) -- thanks @ivanrvpereira!
- Fix paste only pasting first character ([#2847](https://github.com/manaflow-ai/cmux/pull/2847)) -- thanks @dezren39!
- Prefer UTF-8 plain text in the pasteboard to avoid Mac OS Roman character loss ([#2877](https://github.com/manaflow-ai/cmux/pull/2877)) -- thanks @dasanworld!
- Fix blank split panes after portal reveal ([#2840](https://github.com/manaflow-ai/cmux/pull/2840)) -- thanks @jaynora2026!
- Fix workspace color picker context menu blinking ([#2566](https://github.com/manaflow-ai/cmux/pull/2566))
- Hide stale startup workspace portals during teardown ([#2658](https://github.com/manaflow-ai/cmux/pull/2658))
- Fix AX window polling stalls with app hierarchy caching ([#2986](https://github.com/manaflow-ai/cmux/pull/2986))
- Fix close confirmation bypass when spamming close ([#2989](https://github.com/manaflow-ai/cmux/pull/2989))
- Fix multi-workspace close confirmation modality ([#3153](https://github.com/manaflow-ai/cmux/pull/3153))
- Fix Cmd/Ctrl shortcut hint parity ([#2994](https://github.com/manaflow-ai/cmux/pull/2994))
- Cancel drag on Escape ([#3013](https://github.com/manaflow-ai/cmux/pull/3013))
- Pin regular-weight Japanese auto-fallback face ([#3015](https://github.com/manaflow-ai/cmux/pull/3015))
- Fix 100% CPU from ContentView publisher feedback loop ([#3028](https://github.com/manaflow-ai/cmux/pull/3028))
- Fix `DebugEventLog` `NSFileHandle` ObjC exception crash ([#3034](https://github.com/manaflow-ai/cmux/pull/3034))
- Fix main-thread blocking in workspace PR refresh ([#3036](https://github.com/manaflow-ai/cmux/pull/3036))
- Fix terminal blanking after OSC completion notifications ([#3048](https://github.com/manaflow-ai/cmux/pull/3048))
- Fix blank terminal after workspace selection ([#3012](https://github.com/manaflow-ai/cmux/pull/3012))
- Fix minimal-mode traffic-light inset, new-window Bonsplit tab bar, window routing, portal hit testing, drag pass-through, and pane tab rendering ([#3055](https://github.com/manaflow-ai/cmux/pull/3055), [#3150](https://github.com/manaflow-ai/cmux/pull/3150), [#3194](https://github.com/manaflow-ai/cmux/pull/3194), [#3399](https://github.com/manaflow-ai/cmux/pull/3399))
- Drop stale merged PRs from the sidebar badge selection ([#3063](https://github.com/manaflow-ai/cmux/pull/3063))
- Fix transparent titlebar backdrop matching and sidebar tint backdrop ownership ([#3179](https://github.com/manaflow-ai/cmux/pull/3179), [#3382](https://github.com/manaflow-ai/cmux/pull/3382))
- Fix feedback editor scrolling ([#3182](https://github.com/manaflow-ai/cmux/pull/3182))
- Fix bare `window.open(_blank)` routing in browser panes ([#3262](https://github.com/manaflow-ai/cmux/pull/3262))
- Fix non-ASCII Cmd+V paste when rich clipboard payloads are lossy ([#3268](https://github.com/manaflow-ai/cmux/pull/3268))
- Fix locale separators in sidebar identifiers ([#3269](https://github.com/manaflow-ai/cmux/pull/3269))
- Deduplicate numpad input across IME full-to-half-width transition ([#3292](https://github.com/manaflow-ai/cmux/pull/3292))
- Follow up equalize splits shortcut fixes ([#3309](https://github.com/manaflow-ai/cmux/pull/3309))
- Make find escape behavior consistent ([#3330](https://github.com/manaflow-ai/cmux/pull/3330))
- Fix unbound Cmd+Shift forwarding to terminal ([#3332](https://github.com/manaflow-ai/cmux/pull/3332))
- Make Ctrl+P command palette navigation remappable and Cmd+D new-tab shortcut rebindable ([#3335](https://github.com/manaflow-ai/cmux/pull/3335), [#3338](https://github.com/manaflow-ai/cmux/pull/3338), [#3398](https://github.com/manaflow-ai/cmux/pull/3398))
- Prevent shortcut recorder keys from navigating Settings ([#3377](https://github.com/manaflow-ai/cmux/pull/3377))
- Preserve context-separated shortcuts through recorder swaps ([#3489](https://github.com/manaflow-ai/cmux/pull/3489))
- Fix browser tab drag to new workspace, drops into sidebar workspaces, and terminal portal tab drop routing ([#3299](https://github.com/manaflow-ai/cmux/pull/3299), [#3381](https://github.com/manaflow-ai/cmux/pull/3381), [#3430](https://github.com/manaflow-ai/cmux/pull/3430))
- Fix Cmd+Shift+Enter pane zoom for browser panes ([#3520](https://github.com/manaflow-ai/cmux/pull/3520))
- Fix terminal focus after browser split ([#3460](https://github.com/manaflow-ai/cmux/pull/3460))
- Fix shortcut settings dispatch_once launch crash and settings-file launch crash paths ([#3455](https://github.com/manaflow-ai/cmux/pull/3455), [#3476](https://github.com/manaflow-ai/cmux/pull/3476))
- Fix editable shortcuts from `settings.json` ([#3462](https://github.com/manaflow-ai/cmux/pull/3462))
- Fix live theme picker application, launch theme before app appearance exists, and cmux theme picker Enter from search ([#3221](https://github.com/manaflow-ai/cmux/pull/3221), [#3378](https://github.com/manaflow-ai/cmux/pull/3378), [#3431](https://github.com/manaflow-ai/cmux/pull/3431), [#3479](https://github.com/manaflow-ai/cmux/pull/3479))
- Clamp Settings window away from display edge ([#3436](https://github.com/manaflow-ai/cmux/pull/3436))
- Fix SSH `LocalCommand` incompatibility with Fish shell ([#3506](https://github.com/manaflow-ai/cmux/pull/3506), [#3534](https://github.com/manaflow-ai/cmux/pull/3534))
- Fix OMX HUD bottom pane placement ([#3516](https://github.com/manaflow-ai/cmux/pull/3516))
- Fix inherited Claude auth env in cmux terminals ([#3519](https://github.com/manaflow-ai/cmux/pull/3519))
- Fix config window to open active cmux Ghostty config ([#3525](https://github.com/manaflow-ai/cmux/pull/3525))
- Fix notification dismissal with stale app focus ([#3532](https://github.com/manaflow-ai/cmux/pull/3532))
- Persist app icon mode on the app bundle ([#2884](https://github.com/manaflow-ai/cmux/pull/2884))
- Fix appIcon=automatic crash on macOS Tahoe ([#2833](https://github.com/manaflow-ai/cmux/pull/2833))
- Fix terminal selection autoscroll past viewport edge ([#2725](https://github.com/manaflow-ai/cmux/pull/2725))
- Fix command-hold shortcut hints and prevent sidebar truncation ([#2767](https://github.com/manaflow-ai/cmux/pull/2767))
- Fix Raycast paste fallback regression ([#2768](https://github.com/manaflow-ai/cmux/pull/2768))
- Fix Cmd+Shift+V paste in browser pane ([#2779](https://github.com/manaflow-ai/cmux/pull/2779))
- Fix up/down arrow keys in browser surface ([#2780](https://github.com/manaflow-ai/cmux/pull/2780))
- Fix Cmd+click file path punctuation trimming ([#2831](https://github.com/manaflow-ai/cmux/pull/2831))
- Fix bilibili search popup opening detached window ([#2836](https://github.com/manaflow-ai/cmux/pull/2836))
- Fix macOS modifier desync causing idle terminal input corruption ([#2855](https://github.com/manaflow-ai/cmux/pull/2855))
- Fix scrollback-limit byte handling ([#2927](https://github.com/manaflow-ai/cmux/pull/2927))
- Fix LinkedIn external-link redirect handoff in browser pane ([#2930](https://github.com/manaflow-ai/cmux/pull/2930))
- Fix OpenCode bracketed paste fallback in terminal ([#2971](https://github.com/manaflow-ai/cmux/pull/2971))
- Fix startup hang from repeated file drop overlay install ([#2972](https://github.com/manaflow-ai/cmux/pull/2972))
- Fix `cmux.json` named workspace colors ([#3149](https://github.com/manaflow-ai/cmux/pull/3149))
- Keep selected workspace visible in the sidebar ([#3152](https://github.com/manaflow-ai/cmux/pull/3152))
- Hide portals for unmounted workspaces ([#3155](https://github.com/manaflow-ai/cmux/pull/3155))
- Fix Bonsplit tab bar height and selected tab separator ([#3331](https://github.com/manaflow-ai/cmux/pull/3331), [#3351](https://github.com/manaflow-ai/cmux/pull/3351))
- Fix browser omnibar typing lag with many workspaces ([#3422](https://github.com/manaflow-ai/cmux/pull/3422))
- Fix nightly codesigning for nested bundles, Sparkle executables, and dock tile plugin ([#2676](https://github.com/manaflow-ai/cmux/pull/2676), [#2677](https://github.com/manaflow-ai/cmux/pull/2677), [#2679](https://github.com/manaflow-ai/cmux/pull/2679), [#2680](https://github.com/manaflow-ai/cmux/pull/2680))

### Thanks to 10 contributors!

- [@austinywang](https://github.com/austinywang)
- [@dasanworld](https://github.com/dasanworld)
- [@dezren39](https://github.com/dezren39)
- [@ivanrvpereira](https://github.com/ivanrvpereira)
- [@jaynora2026](https://github.com/jaynora2026)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@michaeljauk](https://github.com/michaeljauk)
- [@say8425](https://github.com/say8425)
- [@SeongJaeSong](https://github.com/SeongJaeSong)
- [@talldan](https://github.com/talldan)

## [0.63.2] - 2026-04-06

### Added
- Support chorded keyboard shortcuts ([#2528](https://github.com/manaflow-ai/cmux/pull/2528))
- Detect listening ports for remote SSH workspaces ([#2398](https://github.com/manaflow-ai/cmux/pull/2398))
- Editable workspace descriptions ([#2475](https://github.com/manaflow-ai/cmux/pull/2475))
- Claude Binary Path setting ([#2514](https://github.com/manaflow-ai/cmux/pull/2514))
- `cmux omx` and `cmux omc` agent integrations ([#2619](https://github.com/manaflow-ai/cmux/pull/2619))
- "Open Folder in VS Code (Inline)" menu item and command palette entry ([#2409](https://github.com/manaflow-ai/cmux/pull/2409))
- New Window entry in the Dock menu ([#2340](https://github.com/manaflow-ai/cmux/pull/2340))
- Reset-terminal workaround in the terminal menu ([#2349](https://github.com/manaflow-ai/cmux/pull/2349))
- React Grab inject button in the browser toolbar ([#2373](https://github.com/manaflow-ai/cmux/pull/2373))
- Hover background on split action buttons ([#2271](https://github.com/manaflow-ai/cmux/pull/2271))
- Cmd-click fallback for bare filenames in `ls` output ([#2294](https://github.com/manaflow-ai/cmux/pull/2294))
- Localized tab context menu and alert strings ([#2422](https://github.com/manaflow-ai/cmux/pull/2422))

### Changed
- Relicense cmux from AGPL-3.0 to GPL-3.0 ([#2364](https://github.com/manaflow-ai/cmux/pull/2364))
- Update bundled Ghostty fork to latest upstream ([#2379](https://github.com/manaflow-ai/cmux/pull/2379))
- Sidebar PR lookups are now event-driven to reduce GitHub API load ([#2453](https://github.com/manaflow-ai/cmux/pull/2453))
- Keep the latest sidebar notification until it is explicitly cleared ([#2623](https://github.com/manaflow-ai/cmux/pull/2623))
- Switch the nightly Sparkle appcast feed to R2 ([#2335](https://github.com/manaflow-ai/cmux/pull/2335), [#2363](https://github.com/manaflow-ai/cmux/pull/2363), [#2366](https://github.com/manaflow-ai/cmux/pull/2366))

### Fixed
- Fix terminals freezing when the first responder drifts off the focused surface ([#2505](https://github.com/manaflow-ai/cmux/pull/2505))
- Fix sidebar layout loop and CLI socket deadlocks ([#2601](https://github.com/manaflow-ai/cmux/pull/2601))
- Fix sidebar LazyVStack layout loop in the workspace list ([#2328](https://github.com/manaflow-ai/cmux/pull/2328))
- Fix focus reporting leak on pane creation ([#2511](https://github.com/manaflow-ai/cmux/pull/2511))
- Fix browser pane flicker during multi-split resize ([#2574](https://github.com/manaflow-ai/cmux/pull/2574))
- Fix browser panel resize flicker during split drag ([#2513](https://github.com/manaflow-ai/cmux/pull/2513))
- Fix browser pane hangs from redundant portal refreshes ([#2353](https://github.com/manaflow-ai/cmux/pull/2353))
- Fix browser pane dark-mode leak on light pages ([#2346](https://github.com/manaflow-ai/cmux/pull/2346))
- Fix DevTools pane breaking after workspace switch round-trips ([#2621](https://github.com/manaflow-ai/cmux/pull/2621))
- Fix sidebar background: add missing locale entries and portal resync on toggle ([#2622](https://github.com/manaflow-ai/cmux/pull/2622))
- Fix session restore suppression on relaunch ([#2469](https://github.com/manaflow-ai/cmux/pull/2469))
- Fix session restore terminal cursor focus race ([#2471](https://github.com/manaflow-ai/cmux/pull/2471))
- Fix terminal focus and surface recovery after layout changes ([#2354](https://github.com/manaflow-ai/cmux/pull/2354))
- Fix missing sidebar ports for agent-run dev servers ([#2562](https://github.com/manaflow-ai/cmux/pull/2562))
- Fix missing sidebar git branch metadata for workspaces ([#2563](https://github.com/manaflow-ai/cmux/pull/2563))
- Fix sidebar live refresh for branch and PR state ([#2331](https://github.com/manaflow-ai/cmux/pull/2331))
- Fix duplicate sidebar git metadata publishes ([#2405](https://github.com/manaflow-ai/cmux/pull/2405))
- Fix SSH password-auth bootstrap race ([#2564](https://github.com/manaflow-ai/cmux/pull/2564))
- Fix remote proxy notification spam with cooldown, backoff, and SSH keepalive ([#2330](https://github.com/manaflow-ai/cmux/pull/2330))
- Fix tmux-compat `split-window` surface resolution ([#2351](https://github.com/manaflow-ai/cmux/pull/2351))
- Fix `new-split` falling back to the focused surface when the target is stale ([#2518](https://github.com/manaflow-ai/cmux/pull/2518)) — thanks @anusheel!
- Fix CLI commands briefly stealing focus ([#2464](https://github.com/manaflow-ai/cmux/pull/2464))
- Fix paste from Raycast and other apps using alternate plain-text UTIs ([#2467](https://github.com/manaflow-ai/cmux/pull/2467))
- Fix stray `C` insertion from Speakly dictation ([#2413](https://github.com/manaflow-ai/cmux/pull/2413))
- Fix Korean IME jamo leak during composition ([#2529](https://github.com/manaflow-ai/cmux/pull/2529))
- Stop swallowing `/` and `?` on ABC-QWERTZ keyboard layouts ([#2447](https://github.com/manaflow-ai/cmux/pull/2447))
- Keep prompt colors when zsh switches local `TERM` to `xterm-256color` ([#2613](https://github.com/manaflow-ai/cmux/pull/2613))
- Ensure shell integrations always dispatch `claude` through the bundled wrapper ([#2465](https://github.com/manaflow-ai/cmux/pull/2465))
- Fix shell integration review regressions ([#2466](https://github.com/manaflow-ai/cmux/pull/2466))
- Fix React Grab Cmd+Shift+G terminal round-trip ([#2615](https://github.com/manaflow-ai/cmux/pull/2615))
- Suppress cmd-hover path highlighting while terminal selection is active ([#2579](https://github.com/manaflow-ai/cmux/pull/2579))
- Keep cmux browser Find shortcuts authoritative over page handlers ([#2356](https://github.com/manaflow-ai/cmux/pull/2356))
- Fix minimal-mode tab bar disappearing in fullscreen ([#2375](https://github.com/manaflow-ai/cmux/pull/2375))
- Fix transparent background flash during sidebar toggle ([#2378](https://github.com/manaflow-ai/cmux/pull/2378))
- Fix macOS 26 glass window gating ([#2468](https://github.com/manaflow-ai/cmux/pull/2468))
- Fix fullscreen new windows opening in the current Space ([#2345](https://github.com/manaflow-ai/cmux/pull/2345))
- Fix Dock persistence for manual app icons ([#2360](https://github.com/manaflow-ai/cmux/pull/2360))
- Fix update error details dialog overflow ([#2359](https://github.com/manaflow-ai/cmux/pull/2359))
- Fix Ctrl+K reaching the command palette text editor ([#2394](https://github.com/manaflow-ai/cmux/pull/2394))
- Keep Cmd+P stable during animated workspace title updates ([#2393](https://github.com/manaflow-ai/cmux/pull/2393))
- Fix Cmd+P workspace retention for the main CI workspace ([#2412](https://github.com/manaflow-ai/cmux/pull/2412))
- Coalesce portal sync to latest geometry to fix browser overlay drift ([#2214](https://github.com/manaflow-ai/cmux/pull/2214))
- Fix `claude_vm_node` OOM behavior and hook payload retention ([#2462](https://github.com/manaflow-ai/cmux/pull/2462))
- Fix GitHub star badge `k` formatting ([#2473](https://github.com/manaflow-ai/cmux/pull/2473))
- Keep GitHub stars badge stable across navigation ([#2476](https://github.com/manaflow-ai/cmux/pull/2476))
- Fix web header overlap ([#2452](https://github.com/manaflow-ai/cmux/pull/2452))

### Thanks to 3 contributors!

- [@austinywang](https://github.com/austinywang)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@anusheel](https://github.com/anusheel)

## [0.63.1] - 2026-03-28

### Fixed
- Fix crash on startup after upgrading from older versions due to stale window geometry data ([#2306](https://github.com/manaflow-ai/cmux/pull/2306))
- Fix re-entrant `displayIfNeeded` crash during layout follow-up from SwiftUI geometry changes ([#2305](https://github.com/manaflow-ai/cmux/pull/2305)) — thanks @KyleJamesWalker!
- Fix macOS compatibility with versioned geometry persistence to prevent future upgrade crashes ([#2308](https://github.com/manaflow-ai/cmux/pull/2308))

### Thanks to 2 contributors!

- [@austinywang](https://github.com/austinywang)
- [@KyleJamesWalker](https://github.com/KyleJamesWalker)

## [0.63.0] - 2026-03-28

### Added
- Browser profile import — cookies, history, and settings from Chrome, Firefox, Safari, and more ([#318](https://github.com/manaflow-ai/cmux/pull/318), [#1582](https://github.com/manaflow-ai/cmux/pull/1582), [#1593](https://github.com/manaflow-ai/cmux/pull/1593))
- Support `window.open()` popup windows in browser panes with shared OAuth context ([#1150](https://github.com/manaflow-ai/cmux/pull/1150), [#1600](https://github.com/manaflow-ai/cmux/pull/1600))
- Minimal mode — hide the titlebar for a distraction-free terminal ([#1479](https://github.com/manaflow-ai/cmux/pull/1479), [#2218](https://github.com/manaflow-ai/cmux/pull/2218))
- `cmux.json` custom commands — define project-specific actions launched from the command palette ([#2011](https://github.com/manaflow-ai/cmux/pull/2011), [#2122](https://github.com/manaflow-ai/cmux/pull/2122))
- `cmux omo` command for oh-my-openagent integration ([#2087](https://github.com/manaflow-ai/cmux/pull/2087), [#2230](https://github.com/manaflow-ai/cmux/pull/2230), [#2280](https://github.com/manaflow-ai/cmux/pull/2280))
- Codex CLI hooks integration for terminal notifications ([#2103](https://github.com/manaflow-ai/cmux/pull/2103))
- Customizable number shortcuts for workspace switching ([#1951](https://github.com/manaflow-ai/cmux/pull/1951))
- Customizable sidebar selection highlight color ([#1824](https://github.com/manaflow-ai/cmux/pull/1824))
- Match Terminal Background sidebar color setting ([#2293](https://github.com/manaflow-ai/cmux/pull/2293))
- Optional single-click focus for inactive split panes ([#1796](https://github.com/manaflow-ai/cmux/pull/1796))
- Support image drag-and-drop into SSH terminals ([#1838](https://github.com/manaflow-ai/cmux/pull/1838))
- Support dropping folders onto the dock icon to open as workspaces ([#1571](https://github.com/manaflow-ai/cmux/pull/1571))
- Support modifier+key combinations in `send-key` CLI — ctrl+enter, shift+tab, arrow keys, home/end/delete/pageup/pagedown ([#1994](https://github.com/manaflow-ai/cmux/pull/1994), [#1920](https://github.com/manaflow-ai/cmux/pull/1920))
- `--name` flag for `new-workspace` CLI command ([#2160](https://github.com/manaflow-ai/cmux/pull/2160))
- `--no-focus` flag for `cmux ssh` ([#2227](https://github.com/manaflow-ai/cmux/pull/2227))
- `--direction` flag for markdown open command ([#1763](https://github.com/manaflow-ai/cmux/pull/1763))
- Per-surface TTY exposed in `cmux tree` output ([#2040](https://github.com/manaflow-ai/cmux/pull/2040))
- `set-color` / `clear-color` workspace actions for tab color via CLI ([#1873](https://github.com/manaflow-ai/cmux/pull/1873), [#1833](https://github.com/manaflow-ai/cmux/pull/1833))
- IntelliJ IDEA added to command palette Open Directory targets ([#1860](https://github.com/manaflow-ai/cmux/pull/1860))
- Open a new terminal tab from empty tab bar double-click ([#1601](https://github.com/manaflow-ai/cmux/pull/1601))
- Double-click custom titlebar to zoom or minimize ([#2130](https://github.com/manaflow-ai/cmux/pull/2130))
- Confirm before closing pinned workspaces ([#1895](https://github.com/manaflow-ai/cmux/pull/1895))
- Show tab name in close tab confirmation dialog ([#1845](https://github.com/manaflow-ai/cmux/pull/1845))
- Sidebar listening ports are now clickable to open in browser ([#1844](https://github.com/manaflow-ai/cmux/pull/1844))
- Ukrainian (uk) localization ([#2226](https://github.com/manaflow-ai/cmux/pull/2226))
- Hidden CLI command for live terminal debugging ([#1599](https://github.com/manaflow-ai/cmux/pull/1599))
- `rc` and `remote-control` added to command passthrough ([#1539](https://github.com/manaflow-ai/cmux/pull/1539))
- Export `CMUX_SOCKET` alongside `CMUX_SOCKET_PATH` in terminal env ([#1991](https://github.com/manaflow-ai/cmux/pull/1991))
- Dual licensing — AGPL + commercial ([#2021](https://github.com/manaflow-ai/cmux/pull/2021))
- Universal binary (arm64 + x86_64) for stable releases ([#2287](https://github.com/manaflow-ai/cmux/pull/2287))
- Add claude-teams, omo, and __tmux-compat to Go relay CLI for SSH sessions ([#2238](https://github.com/manaflow-ai/cmux/pull/2238))
- Warn Before Quit enforced when Cmd+Q arrives via app switcher ([#2186](https://github.com/manaflow-ai/cmux/pull/2186))

### Changed
- Show update-available banner automatically on launch ([#1651](https://github.com/manaflow-ai/cmux/pull/1651), [#1543](https://github.com/manaflow-ai/cmux/pull/1543), [#1575](https://github.com/manaflow-ai/cmux/pull/1575))
- Restore Sparkle scheduled update checks ([#1597](https://github.com/manaflow-ai/cmux/pull/1597))
- New window inherits size from current window ([#2124](https://github.com/manaflow-ai/cmux/pull/2124))
- Restore last-surface close preference toggle ([#1679](https://github.com/manaflow-ai/cmux/pull/1679))
- Rename "Import From Browser" to "Import Browser Data" ([#1672](https://github.com/manaflow-ai/cmux/pull/1672))
- Make founders email selectable in feedback success view ([#1733](https://github.com/manaflow-ai/cmux/pull/1733))
- Include hardware details in feedback submissions ([#1726](https://github.com/manaflow-ai/cmux/pull/1726))
- Coalesce scrollbar updates during bulk output for improved performance ([#2116](https://github.com/manaflow-ai/cmux/pull/2116))
- Reduce shell integration prompt latency ([#2109](https://github.com/manaflow-ai/cmux/pull/2109))
- Skip quit confirmation for tagged DEV builds ([#2288](https://github.com/manaflow-ai/cmux/pull/2288))
- Use dedicated setting for sidebar port link browser preference ([#2219](https://github.com/manaflow-ai/cmux/pull/2219))
- Skip sidebar PR lookup on main/master branches ([#2110](https://github.com/manaflow-ai/cmux/pull/2110))
- Stabilize sidebar directory ordering when split focus changes ([#1798](https://github.com/manaflow-ai/cmux/pull/1798))
- Improve tmux notification attention routing ([#1898](https://github.com/manaflow-ai/cmux/pull/1898))

### Fixed
- Fix Cmd+N workspace creation crashes caused by stale snapshots, ARC hotpaths, and restore-time races ([#2204](https://github.com/manaflow-ai/cmux/pull/2204), [#2183](https://github.com/manaflow-ai/cmux/pull/2183), [#2181](https://github.com/manaflow-ai/cmux/pull/2181), [#2178](https://github.com/manaflow-ai/cmux/pull/2178), [#2176](https://github.com/manaflow-ai/cmux/pull/2176), [#2173](https://github.com/manaflow-ai/cmux/pull/2173), [#2133](https://github.com/manaflow-ai/cmux/pull/2133), [#2023](https://github.com/manaflow-ai/cmux/pull/2023), [#1985](https://github.com/manaflow-ai/cmux/pull/1985), [#1930](https://github.com/manaflow-ai/cmux/pull/1930))
- Fix ARC workspace inheritance crash and native Zig helper builds ([#2283](https://github.com/manaflow-ai/cmux/pull/2283))
- Fix `EXC_BAD_ACCESS` caused by over-releasing Ghostty font ([#1496](https://github.com/manaflow-ai/cmux/pull/1496))
- Fix terminal black screen on macOS 26.3.1 by dispatching Ghostty callbacks to main thread ([#1937](https://github.com/manaflow-ai/cmux/pull/1937))
- Fix blank terminal renders after workspace switches ([#1964](https://github.com/manaflow-ai/cmux/pull/1964))
- Fix stale terminal portal after restore churn ([#2025](https://github.com/manaflow-ai/cmux/pull/2025))
- Fix floating portal terminal after nightly update relaunch ([#1696](https://github.com/manaflow-ai/cmux/pull/1696))
- Fix terminal portal resync after restore-time bind ([#1973](https://github.com/manaflow-ai/cmux/pull/1973))
- Fix terminal find overlay crash and focus handoff ([#1487](https://github.com/manaflow-ai/cmux/pull/1487))
- Fix split transparency regression ([#1568](https://github.com/manaflow-ai/cmux/pull/1568))
- Apply `background-opacity` and `background-blur` to terminal rendering area ([#1858](https://github.com/manaflow-ai/cmux/pull/1858))
- Fix keyboard shortcuts not working with CJK input sources (Korean, Japanese, Russian) ([#1649](https://github.com/manaflow-ai/cmux/pull/1649), [#1913](https://github.com/manaflow-ai/cmux/pull/1913), [#2202](https://github.com/manaflow-ai/cmux/pull/2202))
- Skip CJK fallback font injection when font-family already covers glyphs ([#2241](https://github.com/manaflow-ai/cmux/pull/2241))
- Skip Korean from CJK font-codepoint-map auto-injection ([#1700](https://github.com/manaflow-ai/cmux/pull/1700))
- Fix Japanese IME confirmation Enter from executing command prematurely ([#2075](https://github.com/manaflow-ai/cmux/pull/2075), [#1671](https://github.com/manaflow-ai/cmux/pull/1671))
- Fix Korean IME Enter handling on composition path in browser panes ([#2108](https://github.com/manaflow-ai/cmux/pull/2108))
- Fix AZERTY Option+Delete word delete in Claude Code ([#1640](https://github.com/manaflow-ai/cmux/pull/1640))
- Fix Escape key not working in terminal panels (e.g., lazygit) ([#1957](https://github.com/manaflow-ai/cmux/pull/1957))
- Fix unbound Cmd+Shift+key combos being silently swallowed ([#1959](https://github.com/manaflow-ai/cmux/pull/1959))
- Fix Cmd+W closing terminal tabs instead of About/Licenses windows ([#1473](https://github.com/manaflow-ai/cmux/pull/1473))
- Fix Cmd+O opening Documents folder — handle in custom shortcut handler ([#2034](https://github.com/manaflow-ai/cmux/pull/2034))
- Consume Cmd+number shortcuts when workspace index is out of bounds ([#2033](https://github.com/manaflow-ai/cmux/pull/2033))
- Fix arrow key glyph matching in customizable shortcuts ([#1443](https://github.com/manaflow-ai/cmux/pull/1443))
- Fix cursor movement on double-click selection ([#1709](https://github.com/manaflow-ai/cmux/pull/1709))
- Fix doomscroll when reviewing scrollback ([#1616](https://github.com/manaflow-ai/cmux/pull/1616))
- Fix browser panes rendering blank after reopen ([#2141](https://github.com/manaflow-ai/cmux/pull/2141))
- Fix browser portal leaking to other tabs on Bonsplit tab switch ([#2000](https://github.com/manaflow-ai/cmux/pull/2000))
- Fix browser freeze after pane split ([#1852](https://github.com/manaflow-ai/cmux/pull/1852))
- Fix browser pane video fullscreen ([#1921](https://github.com/manaflow-ai/cmux/pull/1921))
- Fix browser image copy pasteboard data ([#1850](https://github.com/manaflow-ai/cmux/pull/1850))
- Fix browser pane file drops hanging on "Uploading" ([#1843](https://github.com/manaflow-ai/cmux/pull/1843))
- Fix browser back navigation history handoff ([#1897](https://github.com/manaflow-ai/cmux/pull/1897))
- Fix browser devtools X-close persistence ([#1627](https://github.com/manaflow-ai/cmux/pull/1627))
- Fix browser PR metadata deadlock and BrowserPanelView hot paths ([#1564](https://github.com/manaflow-ai/cmux/pull/1564))
- Fix Cloudflare/CAPTCHA verification failures in browser panel ([#1877](https://github.com/manaflow-ai/cmux/pull/1877))
- Fix Google sign-in infinite loading in browser pane ([#1493](https://github.com/manaflow-ai/cmux/pull/1493))
- Fix native value setter for React compatibility in browser panes ([#2059](https://github.com/manaflow-ai/cmux/pull/2059))
- Fix sidebar badges not refreshing on workspace state change ([#2046](https://github.com/manaflow-ai/cmux/pull/2046))
- Fix sidebar PR badge detection for workspace branches and restored workspaces ([#1896](https://github.com/manaflow-ai/cmux/pull/1896), [#1570](https://github.com/manaflow-ai/cmux/pull/1570), [#1636](https://github.com/manaflow-ai/cmux/pull/1636))
- Fix sidebar notification persisting after being read ([#1933](https://github.com/manaflow-ai/cmux/pull/1933))
- Fix premature workspace title truncation in sidebar ([#1859](https://github.com/manaflow-ai/cmux/pull/1859))
- Fix pinned workspace ordering — keep pinned workspaces above pin boundary ([#1503](https://github.com/manaflow-ai/cmux/pull/1503), [#1505](https://github.com/manaflow-ai/cmux/pull/1505))
- Fix command palette ordering for "check" query ([#1740](https://github.com/manaflow-ai/cmux/pull/1740))
- Fix command palette focus after terminal find ([#2089](https://github.com/manaflow-ai/cmux/pull/2089))
- Fix missing command palette open-in targets ([#1621](https://github.com/manaflow-ai/cmux/pull/1621))
- Fix all split panes appearing focused after layout restoration ([#2088](https://github.com/manaflow-ai/cmux/pull/2088))
- Fix panel resize stuttering when tiled with browser panels ([#1969](https://github.com/manaflow-ai/cmux/pull/1969))
- Fix splitter hitbox overlap and terminal scrollbar width resync ([#1950](https://github.com/manaflow-ai/cmux/pull/1950))
- Increase content side hit width to prevent accidental window resize ([#2018](https://github.com/manaflow-ai/cmux/pull/2018))
- Fix window position restore on relaunch ([#2129](https://github.com/manaflow-ai/cmux/pull/2129))
- Fix dock icon not auto-switching with system dark mode ([#1928](https://github.com/manaflow-ai/cmux/pull/1928), [#1510](https://github.com/manaflow-ai/cmux/pull/1510))
- Align titlebar icons with traffic-light buttons ([#1754](https://github.com/manaflow-ai/cmux/pull/1754))
- Fix focused notification sound playback ([#1855](https://github.com/manaflow-ai/cmux/pull/1855))
- Fix laggy terminal sync during sidebar drags ([#1598](https://github.com/manaflow-ai/cmux/pull/1598))
- Fix spinner hang after display resolution changes ([#1549](https://github.com/manaflow-ai/cmux/pull/1549))
- Fix workspace layout follow-up spin loop ([#1633](https://github.com/manaflow-ai/cmux/pull/1633))
- Fix Ghostty `resize_split` keybind support ([#1899](https://github.com/manaflow-ai/cmux/pull/1899))
- Fix update attempt refreshing pill without actually updating ([#2168](https://github.com/manaflow-ai/cmux/pull/2168), [#2142](https://github.com/manaflow-ai/cmux/pull/2142), [#2117](https://github.com/manaflow-ai/cmux/pull/2117))
- Fix SSH control master cleanup on remote teardown ([#2104](https://github.com/manaflow-ai/cmux/pull/2104))
- Fix SSH cleanup after moving the last remote surface ([#2123](https://github.com/manaflow-ai/cmux/pull/2123))
- Fix SSH image transfer cleanup and IPv6 followups ([#1907](https://github.com/manaflow-ai/cmux/pull/1907), [#1904](https://github.com/manaflow-ai/cmux/pull/1904))
- Fix SSH remote CLI wrapper and proxy follow-ups ([#1596](https://github.com/manaflow-ai/cmux/pull/1596))
- Fix nightly SSH remote daemon checksum mismatch ([#2225](https://github.com/manaflow-ai/cmux/pull/2225))
- Fix cmux ssh notify surface targeting ([#1799](https://github.com/manaflow-ai/cmux/pull/1799))
- Fix tmux compat store decoding, layout cleanup, and cross-workspace fallback ([#2207](https://github.com/manaflow-ai/cmux/pull/2207))
- Fix claude-teams pane anchoring with main-vertical layout ([#2119](https://github.com/manaflow-ai/cmux/pull/2119))
- Fix claude-hook stop teardown races ([#1954](https://github.com/manaflow-ai/cmux/pull/1954))
- Fix Claude Code hooks config to match actual schema ([#1388](https://github.com/manaflow-ai/cmux/pull/1388))
- Handle TabManager unavailable in SessionEnd/Start hooks ([#1735](https://github.com/manaflow-ai/cmux/pull/1735))
- Fix blocking sleep in preexec hook causing command lag ([#1444](https://github.com/manaflow-ai/cmux/pull/1444))
- Fix redundant focus events causing Powerlevel10k redraws ([#1579](https://github.com/manaflow-ai/cmux/pull/1579))
- Fix identical session autosave writes ([#1732](https://github.com/manaflow-ai/cmux/pull/1732))
- Fix locale page crashes under Google Translate ([#1956](https://github.com/manaflow-ai/cmux/pull/1956))
- Fix About Panel newline escaping ([#1298](https://github.com/manaflow-ai/cmux/pull/1298))
- Fix remote sidebar directory canonicalization to preserve live paths ([#1800](https://github.com/manaflow-ai/cmux/pull/1800))
- Fix AppleScript `count windows` returning 0 and `working directory` returning empty ([#1826](https://github.com/manaflow-ai/cmux/pull/1826))
- Fix PWD action routing to correct TabManager per tabId ([#2147](https://github.com/manaflow-ai/cmux/pull/2147))
- Fix socket returning wrong error when surface_id is provided but unresolvable ([#2150](https://github.com/manaflow-ai/cmux/pull/2150))
- Guard inherited terminal config against stale surfaces ([#2101](https://github.com/manaflow-ai/cmux/pull/2101))
- Suppress socat stdout in `_cmux_send` to prevent "OK" leak ([#1619](https://github.com/manaflow-ai/cmux/pull/1619))
- Add `-r` shorthand to skip session ID check in Claude wrapper ([#1992](https://github.com/manaflow-ai/cmux/pull/1992))
- Check git repo before running git commands to prevent TCC permission prompts ([#1677](https://github.com/manaflow-ai/cmux/pull/1677))
- Preserve explicit wheel scrollback against passive follow ([#1965](https://github.com/manaflow-ai/cmux/pull/1965))
- Fix terminal pane drag/drop handoff delay ([#1837](https://github.com/manaflow-ai/cmux/pull/1837))

### Removed
- Remove restricted web-browser entitlement ([#1727](https://github.com/manaflow-ai/cmux/pull/1727))

## [0.62.2] - 2026-03-14

### Added
- Configurable sidebar tint color with separate light/dark mode support via Settings and config file (`sidebar-background`, `sidebar-tint-opacity`) ([#1465](https://github.com/manaflow-ai/cmux/pull/1465))
- Cmd+P all-surfaces search option ([#1382](https://github.com/manaflow-ai/cmux/pull/1382))
- `cmux themes` command with bundled Ghostty themes ([#1334](https://github.com/manaflow-ai/cmux/pull/1334), [#1314](https://github.com/manaflow-ai/cmux/pull/1314))
- Sidebar can now shrink to smaller widths ([#1420](https://github.com/manaflow-ai/cmux/pull/1420))
- Menu bar visibility setting ([#1330](https://github.com/manaflow-ai/cmux/pull/1330))

### Changed
- CLI Sentry events are now tagged with the app release ([#1408](https://github.com/manaflow-ai/cmux/pull/1408))
- Stable socket listener now falls back to a user-scoped path, and repeated startup failures are throttled ([#1351](https://github.com/manaflow-ai/cmux/pull/1351), [#1415](https://github.com/manaflow-ai/cmux/pull/1415))

### Fixed
- Command palette command-mode shortcut, navigation, and omnibar backspace or arrow-key regressions ([#1417](https://github.com/manaflow-ai/cmux/pull/1417), [#1413](https://github.com/manaflow-ai/cmux/pull/1413))
- Stale Claude sidebar status from missing hooks, OSC suppression, and PID cleanup ([#1306](https://github.com/manaflow-ai/cmux/pull/1306))
- Split cwd inheritance when the shell cwd is stale ([#1403](https://github.com/manaflow-ai/cmux/pull/1403))
- Crashes when creating a new workspace and when inserting a workspace into an orphaned window context ([#1391](https://github.com/manaflow-ai/cmux/pull/1391), [#1380](https://github.com/manaflow-ai/cmux/pull/1380))
- Cmd+W close behavior and close-confirmation shell-state regressions ([#1395](https://github.com/manaflow-ai/cmux/pull/1395), [#1386](https://github.com/manaflow-ai/cmux/pull/1386))
- macOS dictation NSTextInputClient conformance and terminal image-paste fallbacks ([#1410](https://github.com/manaflow-ai/cmux/pull/1410), [#1305](https://github.com/manaflow-ai/cmux/pull/1305), [#1361](https://github.com/manaflow-ai/cmux/pull/1361), [#1358](https://github.com/manaflow-ai/cmux/pull/1358))
- VS Code command palette target resolution, Ghostty Pure prompt redraws, and internal drag regressions ([#1389](https://github.com/manaflow-ai/cmux/pull/1389), [#1363](https://github.com/manaflow-ai/cmux/pull/1363), [#1316](https://github.com/manaflow-ai/cmux/pull/1316), [#1379](https://github.com/manaflow-ai/cmux/pull/1379))

## [0.62.1] - 2026-03-13

### Added
- Cmd+T (New tab) shortcut on the welcome screen ([#1258](https://github.com/manaflow-ai/cmux/pull/1258))

### Fixed
- Cmd+backtick window cycling skipping windows
- Titlebar shortcut hint clipping ([#1259](https://github.com/manaflow-ai/cmux/pull/1259))
- Terminal portals desyncing after sidebar changes ([#1253](https://github.com/manaflow-ai/cmux/pull/1253))
- Background terminal focus retries reordering windows
- Pure-style multiline prompt redraws in Ghostty
- Return key not working on Cmd+Ctrl+W close confirmation ([#1279](https://github.com/manaflow-ai/cmux/pull/1279))
- Concurrent remote daemon RPC calls timing out ([#1281](https://github.com/manaflow-ai/cmux/pull/1281))

### Removed
- SSH remote port proxying (reverted, will return in a future release)

## [0.62.0] - 2026-03-12

### Added
- Markdown viewer panel with live file watching ([#883](https://github.com/manaflow-ai/cmux/pull/883))
- Find-in-page (Cmd+F) for browser panels ([#837](https://github.com/manaflow-ai/cmux/issues/837), [#875](https://github.com/manaflow-ai/cmux/pull/875))
- Keyboard copy mode for terminal scrollback with vi-style navigation ([#792](https://github.com/manaflow-ai/cmux/pull/792))
- Custom notification sounds with file picker support ([#839](https://github.com/manaflow-ai/cmux/pull/839), [#869](https://github.com/manaflow-ai/cmux/pull/869))
- Browser camera and microphone permission support ([#760](https://github.com/manaflow-ai/cmux/issues/760), [#913](https://github.com/manaflow-ai/cmux/pull/913))
- Language setting for per-app locale override ([#886](https://github.com/manaflow-ai/cmux/pull/886))
- Japanese localization ([#819](https://github.com/manaflow-ai/cmux/pull/819))
- 16 new languages added to localization ([#895](https://github.com/manaflow-ai/cmux/pull/895))
- Kagi as a search provider option ([#561](https://github.com/manaflow-ai/cmux/pull/561))
- Open Folder command (Cmd+O) ([#656](https://github.com/manaflow-ai/cmux/pull/656))
- Dark mode app icon for macOS Sequoia ([#702](https://github.com/manaflow-ai/cmux/pull/702))
- Close other pane tabs with confirmation ([#475](https://github.com/manaflow-ai/cmux/pull/475))
- Flash Focused Panel command palette action ([#638](https://github.com/manaflow-ai/cmux/pull/638))
- Zoom/maximize focused pane in splits ([#634](https://github.com/manaflow-ai/cmux/pull/634))
- `cmux tree` command for full CLI hierarchy view ([#592](https://github.com/manaflow-ai/cmux/pull/592))
- Install or uninstall the `cmux` CLI from the command palette ([#626](https://github.com/manaflow-ai/cmux/pull/626))
- Clipboard image paste in terminal with Cmd+V ([#562](https://github.com/manaflow-ai/cmux/pull/562), [#853](https://github.com/manaflow-ai/cmux/pull/853))
- Middle-click X11-style selection paste in terminal ([#369](https://github.com/manaflow-ai/cmux/pull/369))
- Honor Ghostty `background-opacity` across all cmux chrome ([#667](https://github.com/manaflow-ai/cmux/pull/667))
- Setting to hide Cmd-hold shortcut hints ([#765](https://github.com/manaflow-ai/cmux/pull/765))
- Focus-follows-mouse on terminal hover ([#519](https://github.com/manaflow-ai/cmux/pull/519))
- Sidebar help menu in the footer ([#958](https://github.com/manaflow-ai/cmux/pull/958))
- External URL bypass rules for the embedded browser ([#768](https://github.com/manaflow-ai/cmux/pull/768))
- Telemetry opt-out setting ([#610](https://github.com/manaflow-ai/cmux/pull/610))
- Browser automation docs page ([#622](https://github.com/manaflow-ai/cmux/pull/622))
- Vim mode indicator badge on terminal panes ([#1092](https://github.com/manaflow-ai/cmux/pull/1092))
- Sidebar workspace color in CLI sidebar_state output ([#1101](https://github.com/manaflow-ai/cmux/pull/1101))
- Prompt before closing window with Cmd+Ctrl+W ([#1219](https://github.com/manaflow-ai/cmux/pull/1219))
- Jump to Latest button in notifications popover ([#1167](https://github.com/manaflow-ai/cmux/pull/1167))
- Khmer localization ([#1198](https://github.com/manaflow-ai/cmux/pull/1198))
- cmux claude-teams launcher ([#1179](https://github.com/manaflow-ai/cmux/pull/1179))

### Changed
- Command palette search is now async and decoupled from typing for reduced lag
- Fuzzy matching improved with single-edit and omitted-character word matches
- Replaced keychain password storage with file-based storage ([#576](https://github.com/manaflow-ai/cmux/pull/576))
- Fullscreen shortcut changed to Cmd+Ctrl+F, and Cmd+Enter also toggles fullscreen ([#530](https://github.com/manaflow-ai/cmux/pull/530))
- Workspace rename shortcut Cmd+Shift+R now uses the command palette flow
- Renamed tab color to workspace color in user-facing strings ([#637](https://github.com/manaflow-ai/cmux/pull/637))
- Feedback recipient changed to `feedback@manaflow.com` ([#1007](https://github.com/manaflow-ai/cmux/pull/1007))
- Regenerated app icons from Icon Composer ([#1005](https://github.com/manaflow-ai/cmux/pull/1005))
- Moved update logs into the Debug menu ([#1008](https://github.com/manaflow-ai/cmux/pull/1008))
- Updated Ghostty to v1.3.0 ([#1142](https://github.com/manaflow-ai/cmux/pull/1142))
- Welcome screen colors adapted for light mode ([#1214](https://github.com/manaflow-ai/cmux/pull/1214))
- Notification sound picker width constrained ([#1168](https://github.com/manaflow-ai/cmux/pull/1168))

### Fixed
- Frozen blank launch from session restore race condition ([#399](https://github.com/manaflow-ai/cmux/issues/399), [#565](https://github.com/manaflow-ai/cmux/pull/565))
- Crash on launch from an exclusive access violation in drag-handle hit testing ([#490](https://github.com/manaflow-ai/cmux/issues/490))
- Use-after-free in `ghostty_surface_refresh` after sleep/wake ([#432](https://github.com/manaflow-ai/cmux/issues/432), [#619](https://github.com/manaflow-ai/cmux/pull/619))
- Startup SIGSEGV by pre-warming locale before `SentrySDK.start` ([#927](https://github.com/manaflow-ai/cmux/pull/927))
- IME issues: Shift+Space toggle inserting a space ([#641](https://github.com/manaflow-ai/cmux/issues/641), [#670](https://github.com/manaflow-ai/cmux/pull/670)), Ctrl fast path blocking IME events, browser address bar Japanese IME ([#789](https://github.com/manaflow-ai/cmux/issues/789), [#867](https://github.com/manaflow-ai/cmux/pull/867)), and Cmd shortcuts during IME composition
- CLI socket autodiscovery for tagged sockets ([#832](https://github.com/manaflow-ai/cmux/pull/832))
- Flaky CLI socket listener recovery ([#952](https://github.com/manaflow-ai/cmux/issues/952), [#954](https://github.com/manaflow-ai/cmux/pull/954))
- Side-docked dev tools resize ([#712](https://github.com/manaflow-ai/cmux/pull/712))
- Dvorak Cmd+C colliding with the notifications shortcut ([#762](https://github.com/manaflow-ai/cmux/pull/762))
- Terminal drag hover overlay flicker
- Titlebar controls clipped at the bottom edge ([#1016](https://github.com/manaflow-ai/cmux/pull/1016))
- Sidebar git branch recovery after sleep/wake and agent checkout ([#494](https://github.com/manaflow-ai/cmux/issues/494), [#671](https://github.com/manaflow-ai/cmux/pull/671), [#905](https://github.com/manaflow-ai/cmux/pull/905))
- Browser portal routing, uploads, and click focus regressions ([#908](https://github.com/manaflow-ai/cmux/pull/908), [#961](https://github.com/manaflow-ai/cmux/pull/961))
- Notification unread persistence on workspace focus
- Escape propagation when the command palette is visible ([#847](https://github.com/manaflow-ai/cmux/pull/847))
- Cmd+Shift+Enter pane zoom regression in browser focus ([#826](https://github.com/manaflow-ai/cmux/pull/826))
- Cross-window theme background after jump-to-unread ([#861](https://github.com/manaflow-ai/cmux/pull/861))
- `window.open()` and `target=_blank` not opening in a new tab ([#693](https://github.com/manaflow-ai/cmux/pull/693))
- Terminal wrap width for the overlay scrollbar ([#522](https://github.com/manaflow-ai/cmux/pull/522))
- Orphaned child processes when closing workspace tabs ([#889](https://github.com/manaflow-ai/cmux/pull/889))
- Cmd+F Escape passthrough into terminal ([#918](https://github.com/manaflow-ai/cmux/pull/918))
- Terminal link opens staying in the source workspace ([#912](https://github.com/manaflow-ai/cmux/pull/912))
- Ghost terminal surface rebind after close ([#808](https://github.com/manaflow-ai/cmux/pull/808))
- Cmd+plus zoom handling on non-US keyboard layouts ([#680](https://github.com/manaflow-ai/cmux/pull/680))
- Menubar icon invisible in light mode ([#741](https://github.com/manaflow-ai/cmux/pull/741))
- Various drag-handle crash fixes and reentrancy guards
- Background workspace git metadata refresh after external checkout
- Markdown panel text click focus ([#991](https://github.com/manaflow-ai/cmux/pull/991))
- Browser Cmd+F overlay clipping in portal mode ([#916](https://github.com/manaflow-ai/cmux/pull/916))
- Voice dictation text insertion ([#857](https://github.com/manaflow-ai/cmux/pull/857))
- Browser panel lifecycle after WebContent process termination ([#892](https://github.com/manaflow-ai/cmux/pull/892))
- Typing lag reduction by hiding invisible views from the accessibility tree ([#862](https://github.com/manaflow-ai/cmux/pull/862))
- CJK font fallback preventing decorative font rendering for CJK characters ([#1017](https://github.com/manaflow-ai/cmux/pull/1017))
- Inline VS Code serve-web token exposure via argv ([#1033](https://github.com/manaflow-ai/cmux/pull/1033))
- Browser pane portal anchor sizing ([#1094](https://github.com/manaflow-ai/cmux/pull/1094))
- Pinned workspace notification reordering ([#1116](https://github.com/manaflow-ai/cmux/pull/1116))
- cmux --version memory blowup ([#1121](https://github.com/manaflow-ai/cmux/pull/1121))
- Notification ring dismissal on direct terminal clicks ([#1126](https://github.com/manaflow-ai/cmux/pull/1126))
- Browser portal visibility when terminal tab is active ([#1130](https://github.com/manaflow-ai/cmux/pull/1130))
- Browser panes reloading when switching workspaces ([#1136](https://github.com/manaflow-ai/cmux/pull/1136))
- Sidebar PR badge detection ([#1139](https://github.com/manaflow-ai/cmux/pull/1139))
- Browser address bar disappearing during pane zoom ([#1145](https://github.com/manaflow-ai/cmux/pull/1145))
- Ghost terminal surface focus after split close ([#1148](https://github.com/manaflow-ai/cmux/pull/1148))
- Browser DevTools resize loop and layout stability ([#1170](https://github.com/manaflow-ai/cmux/pull/1170), [#1173](https://github.com/manaflow-ai/cmux/pull/1173), [#1189](https://github.com/manaflow-ai/cmux/pull/1189))
- Typing lag from sidebar re-evaluation and hitTest overhead ([#1204](https://github.com/manaflow-ai/cmux/issues/1204))
- Browser pane stale content after drag splits ([#1215](https://github.com/manaflow-ai/cmux/pull/1215))
- Terminal drop overlay misplacement during drag hover ([#1213](https://github.com/manaflow-ai/cmux/pull/1213))
- Hidden browser slot inspector focus crash ([#1211](https://github.com/manaflow-ai/cmux/pull/1211))
- Browser devtools hide fallback ([#1220](https://github.com/manaflow-ai/cmux/pull/1220))
- Browser portal refresh on geometry churn ([#1224](https://github.com/manaflow-ai/cmux/pull/1224))
- Browser tab switch triggering unnecessary reload ([#1228](https://github.com/manaflow-ai/cmux/pull/1228))
- Devtools side dock guard for attached devtools ([#1230](https://github.com/manaflow-ai/cmux/pull/1230))

### Thanks to 24 contributors!
- [@0xble](https://github.com/0xble)
- [@afxjzs](https://github.com/afxjzs)
- [@AI-per](https://github.com/AI-per)
- [@atani](https://github.com/atani)
- [@atmigtnca](https://github.com/atmigtnca)
- [@austinywang](https://github.com/austinywang)
- [@cheulyop](https://github.com/cheulyop)
- [@ConnorCallison](https://github.com/ConnorCallison)
- [@gonzaloserrano](https://github.com/gonzaloserrano)
- [@harukitosa](https://github.com/harukitosa)
- [@homanp](https://github.com/homanp)
- [@JLeeChan](https://github.com/JLeeChan)
- [@josemasri](https://github.com/josemasri)
- [@lawrencecchen](https://github.com/lawrencecchen)
- [@novarii](https://github.com/novarii)
- [@orkhanrz](https://github.com/orkhanrz)
- [@qianwan](https://github.com/qianwan)
- [@rjwittams](https://github.com/rjwittams)
- [@sminamot](https://github.com/sminamot)
- [@tmcarr](https://github.com/tmcarr)
- [@trydis](https://github.com/trydis)
- [@ukoasis](https://github.com/ukoasis)
- [@y-agatsuma](https://github.com/y-agatsuma)
- [@yasunogithub](https://github.com/yasunogithub)

## [0.61.0] - 2026-02-25

### Added
- Command palette (Cmd+Shift+P) with update actions and all-window switcher results ([#358](https://github.com/manaflow-ai/cmux/pull/358), [#361](https://github.com/manaflow-ai/cmux/pull/361))
- Split actions and shortcut hints in terminal context menus
- Cross-window tab and workspace move UI with improved destination focus behavior
- Sidebar pull request metadata rows and workspace PR open actions
- Workspace color schemes and left-rail workspace indicator settings ([#324](https://github.com/manaflow-ai/cmux/pull/324), [#329](https://github.com/manaflow-ai/cmux/pull/329), [#332](https://github.com/manaflow-ai/cmux/pull/332))
- URL open-wrapper routing into the embedded browser ([#332](https://github.com/manaflow-ai/cmux/pull/332))
- Cmd+Q quit warning with suppression toggle ([#295](https://github.com/manaflow-ai/cmux/pull/295))
- `cmux --version` output now includes commit metadata

### Changed
- Added light mode and unified theme refresh across app surfaces ([#258](https://github.com/manaflow-ai/cmux/pull/258)) — thanks @ijpatricio for the report!
- Browser link middle-click handling now uses native WebKit behavior ([#416](https://github.com/manaflow-ai/cmux/pull/416))
- Settings-window actions now route through a single command-palette/settings flow
- Sentry upgraded with tracing, breadcrumbs, and dSYM upload support ([#366](https://github.com/manaflow-ai/cmux/pull/366))
- Session restore scope clarification: cmux restores layout, working directory, scrollback, and browser history, but does not resume live terminal process state yet

### Fixed
- Startup split hang when pressing Cmd+D then Ctrl+D early after launch ([#364](https://github.com/manaflow-ai/cmux/pull/364))
- Browser focus handoff and click-to-focus regressions in mixed terminal/browser workspaces ([#381](https://github.com/manaflow-ai/cmux/pull/381), [#355](https://github.com/manaflow-ai/cmux/pull/355))
- Caps Lock handling in browser omnibar keyboard paths ([#382](https://github.com/manaflow-ai/cmux/pull/382))
- Embedded browser deeplink URL scheme handling ([#392](https://github.com/manaflow-ai/cmux/pull/392))
- Sidebar resize cap regression ([#393](https://github.com/manaflow-ai/cmux/pull/393))
- Terminal zoom inheritance for new splits, surfaces, and workspaces ([#384](https://github.com/manaflow-ai/cmux/pull/384))
- Terminal find overlay layering across split and portal-hosted layouts
- Titlebar drag and double-click zoom handling on browser-side panes
- Stale browser favicon and window-title updates after navigation

### Thanks to 7 contributors!
- [@austinywang](https://github.com/austinywang)
- [@avisser](https://github.com/avisser)
- [@gnguralnick](https://github.com/gnguralnick)
- [@ijpatricio](https://github.com/ijpatricio)
- [@jperkin](https://github.com/jperkin)
- [@jungcome7](https://github.com/jungcome7)
- [@lawrencecchen](https://github.com/lawrencecchen)

## [0.60.0] - 2026-02-21

### Added
- Tab context menu with rename, close, unread, and workspace actions ([#225](https://github.com/manaflow-ai/cmux/pull/225))
- Cmd+Shift+T reopens closed browser panels ([#253](https://github.com/manaflow-ai/cmux/pull/253))
- Vertical sidebar branch layout setting showing git branch and directory per pane
- JavaScript alert/confirm/prompt dialogs in browser panel ([#237](https://github.com/manaflow-ai/cmux/pull/237))
- File drag-and-drop and file input in browser panel ([#214](https://github.com/manaflow-ai/cmux/pull/214))
- tmux-compatible command set with matrix tests ([#221](https://github.com/manaflow-ai/cmux/pull/221))
- Pane resize divider control via CLI ([#223](https://github.com/manaflow-ai/cmux/pull/223))
- Production read-screen capture APIs ([#219](https://github.com/manaflow-ai/cmux/pull/219))
- Notification rings on terminal panes ([#132](https://github.com/manaflow-ai/cmux/pull/132))
- Claude Code integration enabled by default ([#247](https://github.com/manaflow-ai/cmux/pull/247))
- HTTP host allowlist for embedded browser with save and proceed flow ([#206](https://github.com/manaflow-ai/cmux/pull/206), [#203](https://github.com/manaflow-ai/cmux/pull/203))
- Setting to disable workspace auto-reorder on notification ([#215](https://github.com/manaflow-ai/cmux/issues/205))
- Browser panel mouse back/forward buttons and middle-click close ([#139](https://github.com/manaflow-ai/cmux/pull/139))
- Browser DevTools shortcut wiring and persistence ([#117](https://github.com/manaflow-ai/cmux/pull/117))
- CJK IME input support for Korean, Chinese, and Japanese ([#125](https://github.com/manaflow-ai/cmux/pull/125))
- `--help` flag on CLI subcommands ([#128](https://github.com/manaflow-ai/cmux/pull/128))
- `--command` flag for `new-workspace` CLI command ([#121](https://github.com/manaflow-ai/cmux/pull/121))
- `rename-tab` socket command ([#260](https://github.com/manaflow-ai/cmux/pull/260))
- Remap-aware bonsplit tooltips and browser split shortcuts ([#200](https://github.com/manaflow-ai/cmux/pull/200))

### Fixed
- IME preedit anchor sizing ([#266](https://github.com/manaflow-ai/cmux/pull/266))
- Cmd+Shift+T focus against deferred stale callbacks ([#267](https://github.com/manaflow-ai/cmux/pull/267))
- Unknown Bonsplit tab context actions causing crash ([#264](https://github.com/manaflow-ai/cmux/pull/264))
- Socket CLI commands stealing macOS app focus ([#260](https://github.com/manaflow-ai/cmux/pull/260))
- CLI unix socket lag from main-thread blocking ([#259](https://github.com/manaflow-ai/cmux/pull/259))
- Main-thread notification cascade causing hangs ([#232](https://github.com/manaflow-ai/cmux/pull/232))
- Favicon out-of-sync during back/forward navigation ([#233](https://github.com/manaflow-ai/cmux/pull/233))
- Stale sidebar git branch after closing a split
- Browser download UX and crash path ([#235](https://github.com/manaflow-ai/cmux/pull/235))
- Browser reopen focus across workspace switches ([#257](https://github.com/manaflow-ai/cmux/pull/257))
- Mark Tab as Unread no-op on focused tab ([#249](https://github.com/manaflow-ai/cmux/pull/249))
- Split dividers disappearing in tiny panes ([#250](https://github.com/manaflow-ai/cmux/pull/250))
- Flaky browser download activity accounting ([#246](https://github.com/manaflow-ai/cmux/pull/246))
- Drag overlay routing and terminal overlay regressions ([#218](https://github.com/manaflow-ai/cmux/pull/218))
- Initial bonsplit split animation flicker
- Window top inset on new window creation ([#224](https://github.com/manaflow-ai/cmux/pull/224))
- Cmd+Enter being routed as browser reload ([#213](https://github.com/manaflow-ai/cmux/pull/213))
- Child-exit close for last-terminal workspaces ([#254](https://github.com/manaflow-ai/cmux/pull/254))
- Sidebar resizer hitbox and cursor across portals ([#255](https://github.com/manaflow-ai/cmux/pull/255))
- Workspace-scoped tab action resolution
- IDN host allowlist normalization
- `setup.sh` cache rebuild and stale lock timeout ([#217](https://github.com/manaflow-ai/cmux/pull/217))
- Inconsistent Tab/Workspace terminology in settings and menus ([#187](https://github.com/manaflow-ai/cmux/pull/187))

### Changed
- CLI workspace commands now run off the main thread for better responsiveness ([#270](https://github.com/manaflow-ai/cmux/pull/270))
- Remove border below titlebar ([#242](https://github.com/manaflow-ai/cmux/pull/242))
- Slimmer browser omnibar with button hover/press states ([#271](https://github.com/manaflow-ai/cmux/pull/271))
- Browser under-page background refreshes on theme updates ([#272](https://github.com/manaflow-ai/cmux/pull/272))
- Command shortcut hints scoped to active window ([#226](https://github.com/manaflow-ai/cmux/pull/226))
- Nightly and release assets are now immutable (no accidental overwrite) ([#268](https://github.com/manaflow-ai/cmux/pull/268), [#269](https://github.com/manaflow-ai/cmux/pull/269))

## [0.59.0] - 2026-02-19

### Fixed
- Fix panel resize hitbox being too narrow and stale portal frame after panel resize

## [0.58.0] - 2026-02-19

### Fixed
- Fix split blackout race condition and focus handoff when creating or closing splits

## [0.57.0] - 2026-02-19

### Added
- Terminal panes now show an animated drop overlay when dragging tabs

### Fixed
- Fix blue hover not showing when dragging tabs onto terminal panes
- Fix stale drag overlay blocking clicks after tab drag ends

## [0.56.0] - 2026-02-19

_No user-facing changes._

## [0.55.0] - 2026-02-19

### Changed
- Move port scanning from shell to app-side with batching for faster startup

### Fixed
- Fix visual stretch when closing split panes
- Fix omnibar Cmd+L focus races

## [0.54.0] - 2026-02-18

### Fixed
- Fix browser omnibar Cmd+L causing 100% CPU from infinite focus loop

## [0.53.0] - 2026-02-18

### Changed
- CLI commands are now workspace-relative: commands use `CMUX_WORKSPACE_ID` environment variable so background agents target their own workspace instead of the user's focused workspace
- Remove all index-based CLI APIs in favor of short ID refs (`surface:1`, `pane:2`, `workspace:3`)
- CLI `send` and `send-key` support `--workspace` and `--surface` flags for explicit targeting
- CLI escape sequences (`\n`, `\r`, `\t`) in `send` payloads are now handled correctly
- `--id-format` flag is respected in text output for all list commands

### Fixed
- Fix background agents sending input to the wrong workspace
- Fix `close-surface` rejecting cross-workspace surface refs
- Fix malformed surface/pane/workspace/window handles passing through without error
- Fix `--window` flag being overridden by `CMUX_WORKSPACE_ID` environment variable

## [0.52.0] - 2026-02-18

### Changed
- Faster workspace switching with reduced rendering churn

### Fixed
- Fix Finder file drop not reaching portal-hosted terminals
- Fix unfocused pane dimming not showing for portal-hosted terminals
- Fix terminal hit-testing and visual glitches during workspace teardown

## [0.51.0] - 2026-02-18

### Fixed
- Fix menubar and right-click lag on M1 Macs in release builds
- Fix browser panel opening new tabs on link click

## [0.50.0] - 2026-02-18

### Fixed
- Fix crashes and fatal error when dropping files from Finder
- Fix zsh git branch display not refreshing after changing directories
- Fix menubar and right-click lag on M1 Macs

## [0.49.0] - 2026-02-18

### Fixed
- Fix crash (stack overflow) when clicking after a Finder file drag
- Fix titlebar folder icon briefly enlarging on workspace switch

## [0.48.0] - 2026-02-18

### Fixed
- Fix right-click context menu lag in notarized builds by adding missing hardened runtime entitlements
- Fix claude shim conflicting with `--resume`, `--continue`, and `--session-id` flags

## [0.47.0] - 2026-02-18

### Fixed
- Fix sidebar tab drag-and-drop reordering not working

## [0.46.0] - 2026-02-18

### Fixed
- Fix broken mouse click forwarding in terminal views

## [0.45.0] - 2026-02-18

### Changed
- Rebuild with Xcode 26.2 and macOS 26.2 SDK

## [0.44.0] - 2026-02-18

### Fixed
- Crash caused by infinite recursion when clicking in terminal (FileDropOverlayView mouse event forwarding)

## [0.38.1] - 2026-02-18

### Fixed
- Right-click and menubar lag in production builds (rebuilt with macOS 26.2 SDK)

## [0.38.0] - 2026-02-18

### Added
- Double-clicking the sidebar title-bar area now zooms/maximizes the window

### Fixed
- Browser omnibar `Cmd+L` now reliably refreshes/selects-all and supports immediate typing without stale inline text
- Omnibar inline completion no longer replaces typed prefixes with mismatched suggestion text

## [0.37.0] - 2026-02-17

### Added
- "+" button on the tab bar for quickly creating new terminal or browser tabs

## [0.36.0] - 2026-02-17

### Fixed
- App hang when omnibar safety timeout failed to fire (blocked main thread)
- Tab drag/drop not working when multiple workspaces exist
- Clicking in browser WebView not focusing the browser tab

## [0.35.0] - 2026-02-17

### Fixed
- App hang when clicking browser omnibar (NSTextView tracking loop spinning forever)
- White flash when creating new browser panels
- Tab drag/drop broken when dragging over WebView panes
- Stale drag timeout cancelling new drags of the same tab
- 88% idle CPU from infinite makeFirstResponder loop
- Terminal keys (arrows, Ctrl+N/P) swallowed after opening browser
- Cmd+N swallowed by browser omnibar navigation
- Split focus stolen by re-entrant becomeFirstResponder during reparenting

## [0.34.0] - 2026-02-16

### Fixed
- Browser not loading localhost URLs correctly

## [0.33.0] - 2026-02-16

### Fixed
- Menubar and general UI lag in production builds
- Sidebar tabs getting extra left padding when update pill is visible
- Memory leak when middle-clicking to close tabs

## [0.32.0] - 2026-02-16

### Added
- Sidebar metadata: git branch, listening ports, log entries, progress bars, and status pills

### Fixed
- localhost and 127.0.0.1 URLs not resolving correctly in the browser panel

### Changed
- `browser open` now targets the caller's workspace by default via CMUX_WORKSPACE_ID

## [0.31.0] - 2026-02-15

### Added
- Arrow key navigation in browser omnibar suggestions
- Browser zoom shortcuts (Cmd+/-, Cmd+0 to reset)
- "Install Update and Relaunch" menu item when an update is available

### Changed
- Open browser shortcut remapped from Cmd+Shift+B to Cmd+Shift+L
- Flash focused panel shortcut remapped from Cmd+Shift+L to Cmd+Shift+H
- Update pill now shows only in the sidebar footer

### Fixed
- Omnibar inline completion showing partial domain (e.g. "news." instead of "news.ycombinator.com")

## [0.30.0] - 2026-02-15

### Fixed
- Update pill not appearing when sidebar is visible in Release builds

## [0.29.0] - 2026-02-15

### Added
- Cmd+click on links in the browser opens them in a new tab
- Right-click context menu shows "Open Link in New Tab" instead of "Open in New Window"
- Third-party licenses bundled in app with Licenses button in About window
- Update availability pill now visible in Release builds

### Changed
- Cmd+[/] now triggers browser back/forward when a browser panel is focused (no-op on terminal)
- Reload configuration shortcut changed to Cmd+Shift+,
- Improved browser omnibar suggestions and focus behavior

## [0.28.2] - 2026-02-14

### Fixed
- Sparkle updates from `0.27.0` could fail to detect newer releases because release build numbers were behind the latest published appcast build number
- Release GitHub Action failed on repeat runs when `SUPublicEDKey` / `SUFeedURL` already existed in `Info.plist`

## [0.28.1] - 2026-02-14

### Fixed
- Release build failure caused by debug-only helper symbols referenced in non-debug code paths

## [0.28.0] - 2026-02-14

### Added
- Optional nightly update channel in Settings (`Receive Nightly Builds`)
- Automated nightly build and publish workflow for `main` when new commits are available

### Changed
- Settings and About windows now use the updated transparent titlebar styling and aligned controls
- Repository license changed to GNU AGPLv3

### Fixed
- Terminal panes freezing after repeated split churn
- Finder service directory resolution now normalizes paths consistently

## [0.27.0] - 2026-02-11

### Fixed
- Muted traffic lights and toolbar items on macOS 14 (Sonoma) caused by `clipsToBounds` default change
- Toolbar buttons (sidebar, notifications, new tab) disappearing after toggling sidebar with Cmd+B
- Update check pill not appearing in titlebar on macOS 14 (Sonoma)

## [0.26.0] - 2026-02-11

### Fixed
- Muted traffic lights and toolbar items in focused window caused by background blur in themeFrame
- Sidebar showing two different textures near the titlebar on older macOS versions

## [0.25.0] - 2026-02-11

### Fixed
- Blank terminal on macOS 26 (Tahoe) — two additional code paths were still clearing the window background, bypassing the initial fix
- Blank terminal on macOS 15 caused by background blur view covering terminal content

## [0.24.0] - 2026-02-09

### Changed
- Update bundle identifier to `com.cmuxterm.app` for consistency

## [0.23.0] - 2026-02-09

### Changed
- Rename app to cmux — new app name, socket paths, Homebrew tap, and CLI binary name (bundle ID remains `com.cmuxterm.app` for Sparkle update continuity)
- Sidebar now shows tab status as text instead of colored dots, with instant git HEAD change detection

### Fixed
- CLI `set-status` command not properly quoting values or routing `--tab` flag

## [0.22.0] - 2026-02-09

### Fixed
- Xcode and system environment variables (e.g. DYLD, LANGUAGE) leaking into terminal sessions

## [0.21.0] - 2026-02-09

### Fixed
- Zsh autosuggestions not working with shared history across terminal panes

## [0.17.3] - 2025-02-05

### Fixed
- Auto-update not working (Sparkle EdDSA signing was silently failing due to SUPublicEDKey missing from Info.plist)

## [0.17.1] - 2025-02-05

### Fixed
- Auto-update not working (Sparkle public key was missing from release builds)

## [0.17.0] - 2025-02-05

### Fixed
- Traffic lights (close/minimize/zoom) not showing on macOS 13-15
- Titlebar content overlapping traffic lights and toolbar buttons when sidebar is hidden

## [0.16.0] - 2025-02-04

### Added
- Sidebar blur effect with withinWindow blending for a polished look
- `--panel` flag for `new-split` command to control split pane placement

## [0.15.0] - 2025-01-30

### Fixed
- Typing lag caused by redundant render loop

## [0.14.0] - 2025-01-30

### Added
- Setup script for initializing submodules and building dependencies
- Contributing guide for new contributors

### Fixed
- Terminal focus when scrolling with mouse/trackpad

### Changed
- Reload scripts are more robust with better error handling

## [0.13.0] - 2025-01-29

### Added
- Customizable keyboard shortcuts via Settings

### Fixed
- Find panel focus and search alignment with Ghostty behavior

### Changed
- Sentry environment now distinguishes between production and dev builds

## [0.12.0] - 2025-01-29

### Fixed
- Handle display scale changes when moving between monitors

### Changed
- Fix SwiftPM cache handling for release builds

## [0.11.0] - 2025-01-29

### Added
- Notifications documentation for AI agent integrations

### Changed
- App and tooling updates

## [0.10.0] - 2025-01-29

### Added
- Sentry SDK for crash reporting
- Documentation site with Fumadocs
- Homebrew installation support (`brew install --cask cmux`)
- Auto-update Homebrew cask on release

### Fixed
- High CPU usage from notification system
- Release workflow SwiftPM cache issues

### Changed
- New tabs now insert after current tab and inherit working directory

## [0.9.0] - 2025-01-29

### Changed
- Normalized window controls appearance
- Added confirmation panel when closing windows with active processes

## [0.8.0] - 2025-01-29

### Fixed
- Socket key input handling
- OSC 777 notification sequence support

### Changed
- Customized About window
- Restricted titlebar accessories for cleaner appearance

## [0.7.0] - 2025-01-29

### Fixed
- Environment variable and terminfo packaging issues
- XDG defaults handling

## [0.6.0] - 2025-01-28

### Fixed
- Terminfo packaging for proper terminal compatibility

## [0.5.0] - 2025-01-28

### Added
- Sparkle updater cache handling
- Ghostty fork documentation

## [0.4.0] - 2025-01-28

### Added
- cmux CLI with socket control modes
- NSPopover-based notifications

### Fixed
- Notarization and codesigning for embedded CLI
- Release workflow reliability

### Changed
- Refined titlebar controls and variants
- Clear notifications on window close

## [0.3.0] - 2025-01-28

### Added
- Debug scrollback tab with smooth scroll wheel
- Mock update feed UI tests
- Dev build branding and reload scripts

### Fixed
- Notification focus handling and indicators
- Tab focus for key input
- Update UI error details and pill visibility

### Changed
- Renamed app to cmux
- Improved CI UI test stability

## [0.1.0] - 2025-01-28

### Added
- Sparkle auto-update flow
- Titlebar update UI indicator

## [0.0.x] - 2025-01-28

Initial releases with core terminal functionality:
- GPU-accelerated terminal rendering via Ghostty
- Tab management with native macOS UI
- Split pane support
- Keyboard shortcuts
- Socket API for automation
