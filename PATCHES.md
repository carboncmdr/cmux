# 补丁清单（carboncmdr 自建分叉）

本仓库的规则是：**基线 = 上游 release tag 的原始代码，我们的改动全部是叠加在基线之上的小补丁**，一个语义一个提交，便于跟着上游新 tag rebase。

当前基线 tag：`v0.65.2.2`（上游 commit `12023d89feb5425c766ba05e8d8e4cfc176e3991`）

> **本地历史形态（2026-11-02 起）**：本仓库为脱离 fork network 重建，`main` 的根提交是本地的**压平基线** `ef4b8cf4538a645164e6fed7d3e149c597215ba4`——它的树 = 上游 `v0.65.2.2` 的树**去掉 web / docs / ios（除 6 个依赖包）/ cmux-tui / webviews / daemon 等非 macOS 构建内容**后的结果。上游原本那 20,328 个提交的历史不在本地仓库里，需要时按 `SYNC.md` 浅拉上游 tag。补丁清单本身不受影响：下面每条补丁都仍然以「相对上游代码的改动」来描述。

---

## P1 — 关闭工作区/标签页/窗口时，不再因为「有进程在跑」弹确认

**状态**：已实现（自建版 `0.65.2.2-xhqing.1`）

### 要解决的问题

用户每次关掉一个跑着 pi 的工作区，都会弹 "Close workspace?"，勾了 "Don't ask again" 也照样弹。

### 根因（读 v0.65.2.2 代码确认，不是推测）

1. `Sources/TabManager.swift` 的 `closeWorkspaceIfRunningProcess()`：

   ```swift
   let showsCloseConfirmation = requiresConfirmation
       && (needsCloseConfirmation || shouldConfirmWorkspaceClose(...))
   ```

   只要 `needsCloseConfirmation`（有进程在跑）为真，就**无条件弹框**，用户设置被完全绕过。

2. `Packages/macOS/CmuxSettings/.../CloseTabWarningReading.swift` 里 `.safety` 这一档被定义为「An active foreground process requires a warning regardless of settings」（源码注释原文），并且：

   - `shouldConfirmCloseIncludingSafety()` 里 `(!isAgentSession && requiresConfirmation) || ...` —— 进程这一档不读任何设置键；
   - `TabManager.swift` 的 `CloseDontAskAgainCheckbox.apply()` 用 `kinds.subtracting(.safety)` 把 `.safety` 从可勾选集合里摘掉——**勾选框只能关掉 `warnBeforeClosingWorkspace`，关不掉 `.safety`**，所以勾了继续弹。

3. 旁证：用户机器上 `defaults read com.cmuxterm.app` 里 `warnBeforeClosingWorkspace` 早就是 `0`，但仍在弹。

上游的处理方向是「保留进程保护、只修勾选框骗人」（PR #20517 / #20520），不满足我们的诉求，所以自建分叉里改语义。

### 改法（最小收敛点）

新增设置键 `app.confirmCloseRunningProcess`（**默认 false**），把「有进程在跑」从不可抑制的硬保护改成**可配置、默认关闭**的一档。

| 文件 | 改动 |
| --- | --- |
| `Sources/Workspace.swift` | 新增 `confirmsRunningProcessOnClose` 计算属性（读新设置键）；`panelNeedsConfirmClose(panelId:fallbackNeedsConfirmClose:)` 开头 `guard confirmsRunningProcessOnClose else { return false }`；`panelNeedsConfirmClose(panelId:)` 的 remote-tmux mirror 分支也乘上这个开关。**非终端面板仍然返回 `panel.isDirty`（未保存内容照常保护，不受开关影响）** |
| `Packages/macOS/CmuxSettings/.../CloseTabWarningReading.swift` | 协议新增 `warnsBeforeClosingRunningProcess`，协议扩展里给默认实现 `true`（让测试替身保持旧行为，不破坏既有单测） |
| `Packages/macOS/CmuxSettings/.../CloseTabWarningStore.swift` | 用新键实现上面的属性；`disableWarnings(_:)` 里遇到 `.safety` 时把新键置 `false`（**让 "Don't ask again" 真正生效**） |
| `Packages/macOS/CmuxSettings/.../AppCatalogSection.swift` | 新增目录键 `confirmCloseRunningProcess`（`defaultValue: false`，带 `userFacing` 描述符，进设置页与命令面板） |
| `Packages/macOS/CmuxSettingsUI/.../Sections/AppSection.swift` | 设置页 App 区新增一行开关「Confirm Before Closing Running Processes」，含开/关两种副标题文案 |
| `Sources/SettingsSearchIndex.swift` | 注册搜索项（`confirmation` / `running process` 等关键词） |
| `Sources/CmuxSettingsJSONPathSupport.swift` | 注册 JSON 配置键映射 |
| `Sources/CmuxSettingsFileStore+SupportedPaths.swift` | 注册支持的配置路径 |
| `Resources/Info.plist` | Sparkle：`SUEnableAutomaticChecks` → `false`、`SUFeedURL` → 本仓库地址（见 DEVELOPMENT.md 第四节） |

### 为什么改在 `Workspace.panelNeedsConfirmClose` 这一处

`rg panelNeedsConfirmClose` 过了一遍调用点，四条关闭路径全部汇到这个函数：

- 工作区关闭：`TabManager.closeWorkspaceIfRunningProcess` → `workspaceNeedsConfirmClose` → `Workspace.needsConfirmClose()` → `panelNeedsConfirmClose(panelId:)`
- 标签页关闭（Cmd+W）：`TabManager.closePanelWithConfirmation` / `Workspace.closeCurrentPanelWithConfirmation`
- 运行时 surface 关闭（Ghostty 发起）：`TabManager.closeRuntimeSurfaceWithConfirmation` → `panelNeedsConfirmClose(panelId:fallbackNeedsConfirmClose:)`
- 批量关闭 / 窗口关闭：`WorkspaceCloseTabsBatching`、`TabManager.shouldConfirmWindowClose`

另有两个 CLI/控制面入口（`TerminalController+ControlSurfaceContext2/3`）同样走这个函数，`force: true` 的场景本来就不弹。

### 保留的保护（没被削弱）

- **未保存内容**：非终端面板走 `panel.isDirty`，无条件弹；
- **pinned 工作区**：`confirmPinnedWorkspaceClose` 独立路径，不受影响；
- **agent 会话进行中（mid-turn）**：`warnBeforeClosingAgentSession` 独立开关，默认仍为 `true`；
- **X 按钮警告**：`warnBeforeClosingTabXButton` 独立开关，不受影响；
- **批量关闭提示**：`warnBeforeClosingWorkspace` / `warnBeforeClosingWindow` 仍在工作；
- 想恢复上游那种「有进程就拦」的行为：设置页把「Confirm Before Closing Running Processes」打开，或 `defaults write com.cmuxterm.app confirmCloseRunningProcess -bool true`。

### 已知未覆盖 / 已知风险

- **Dock（侧边 Dock 里的标签）**：`DockSplitStore.dockPanelNeedsConfirmClose(_:)` 是另一条独立判断，本次没接开关（那块面板里几乎不跑长期进程，优先级低）。如果实际用起来还会弹，再补一个同样的门控。
- **「Don't ask again」的语义边界**：勾选会关掉 `confirmCloseRunningProcess` 与对应对话框的警告键。因为该键默认已经关闭，只有用户主动打开保护后这两个才可能同时存在。
- **上游 rebase 冲突点**：`Workspace.swift` 的 `panelNeedsConfirmClose` 系列、`CloseTabWarningReading/Store`、`AppCatalogSection`、`AppSection`。上游若合并 PR #20215（同样在动这块），rebase 时要人工过一眼，别把两套语义叠在一起。

---

## P2 — 关闭最后一个标签页 / 工作区后保留空窗口，而不是退出应用

**状态**：已实现（Issue #2）

### 要解决的问题

窗口里只剩一个 workspace、其中只有一个标签页时，点标签页的 X（或按 Cmd+W、中键关闭这个标签页），会弹确认；确认后整个 cmux 窗口关闭、应用退出。期望：关闭最后一个标签页后 workspace 一并移除，但窗口保留、进入空状态（没有任何 workspace、没有任何标签页）；启动时若没有可恢复的会话，同样是空窗口；只有窗口级动作（红点 / Close Window / Cmd+Q）才退出应用。

### 根因（读代码确认）

1. `TabManager.closeWorkspace` 开头 `guard tabs.count > 1 else { return }`——最后一个 workspace 不允许被移除。
2. 关闭最后一个 workspace 的三条路径都走「关窗口」：
   - `closeWorkspaceIfRunningProcess`：`tabs.count <= 1` → `closeWindowForLastWorkspace`；
   - `closeWorkspacesWithConfirmation`：批量关全部 → `closeWindowForLastWorkspace`；
   - `closePanelAfterChildExited`：最后一个 panel 子进程退出且 `tabs.count <= 1` → `AppDelegate.closeMainWindowContainingTabId`。
3. 窗口关闭后，`handleMainTerminalWindowShouldClose` 认定这是最后一个主窗口 → `requestApplicationTermination()`，于是应用退出。
4. `restoreSessionSnapshot` 在 `newTabs.isEmpty` 时无条件造一个 `Terminal 1` fallback——空快照无法恢复成空窗口。
5. `ContentView` 的启动恢复（#399）在 onAppear 0.5s 后调 `recoverEmptyWorkspaceAfterStartupIfNeeded()`，会把空窗口补满。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/TabManager.swift` | `closeWorkspace` 允许关闭最后一个 workspace；关闭后若 `tabs` 为空置 `hasEmptiedAllWorkspaces`，并把 `selectedTabId` 置 nil（`selectionTargetAfterClose` 返回 nil）。 |
| 同上 | 删除 `closeWindowForLastWorkspace`；`closeWorkspaceIfRunningProcess` 对最后一个 workspace 改为直接 `closeWorkspace`（`acceptCmdD` 改 false，仍保留窗口 Dock 的进程确认）。 |
| 同上 | `closeWorkspacesWithConfirmation`：批量关全部不再走窗口关闭；文案统一为「Close workspaces?」，警告改用 workspace 策略（`dontAskAgain = .workspace`）。 |
| 同上 | `closePanelAfterChildExited`：最后一个 workspace 的最后一个 panel 退出 → `closeWorkspace`（不再调 `closeMainWindowContainingTabId`）。 |
| 同上 | 新增 `closeWorkspaceAfterLastTabClose(_:source:)`：供标签页 X / Cmd+W / 中键关闭最后一个标签页时调用——不弹 workspace 级（`warnBeforeClosingWorkspace`）确认，但完整跑一遍标签页级警告策略（未保存内容、agent mid-turn、X 按钮警告、`confirmCloseRunningProcess` 设置、workspace 与窗口 Dock 的进程保护），并保留 pinned 确认。 |
| 同上 | `recoverEmptyWorkspaceAfterStartupIfNeeded` 增加 `!hasEmptiedAllWorkspaces` 守卫：用户主动清空的窗口不会在启动恢复时被补满；`workspaceTabsWillChange` 在 tabs 非空时清除该标志。 |
| 同上 | `restoreSessionSnapshot`：`newTabs.isEmpty` 时只有「快照本来有 workspace 但全部恢复失败」才造 fallback；快照明确为空则保持空窗口。恢复时清除 `hasEmptiedAllWorkspaces`。 |
| `Sources/Workspace.swift` | `BonsplitDelegate` 的「关闭最后一个 surface → 关闭 workspace」分支改为调用 `closeWorkspaceAfterLastTabClose`（标签页 X / Cmd+W / 中键统一走它）。 |
| `Sources/AppDelegate.swift` | 创建主窗口时 `createInitialWorkspace` 只在「无会话快照**且**显式带了工作目录 / 终端输入 / 标题」时为 true：普通启动与 New Window 默认是空窗口（Issue #2），`cmux <目录>` 这类显式用法照常创建 workspace。 |

### 保留的保护（没被削弱）

- 侧栏 workspace 的 X / Close Workspace：仍走原有 workspace 关闭确认（`warnBeforeClosingWorkspace`），只是关闭后窗口不退出；
- 标签页 X / Cmd+W / 中键关最后一个标签页：保留完整的标签页级保护——未保存内容（`panel.isDirty`）、agent mid-turn（`warnBeforeClosingAgentSession`）、X 按钮警告（`warnBeforeClosingTabXButton`）、`confirmCloseRunningProcess` 开启时的进程确认、pinned 确认、workspace / 窗口 Dock 的进程确认；
- pinned workspace 关闭确认、agent mid-turn 确认、未保存内容确认、X 按钮警告：不变；
- 「Keep Workspace Open」开启（`closeWorkspaceOnLastSurfaceShortcut` = false）：关闭最后一个标签页时保留 workspace 并补一个替代终端，行为不变；
- 窗口 Dock 里跑着进程时关闭最后一个 workspace：仍弹进程确认；
- 窗口级关闭（红点 / Close Window / Cmd+Q）：仍按退出策略退出应用。

### 已知未覆盖 / 风险

- 空窗口里没有额外的空白提示 UI（侧栏 + 号、命令面板 `New Workspace`、Cmd+T 均可新建）——先按最小改动实现，实机验收后再决定是否需要空状态引导。
- 空窗口的会话快照保存依赖 `isEligibleForSessionPersistence` 对空 workspaces 返回 true（已核实）；以后上游若改这条判定，要回头检查。
- 上游若合并「关闭最后一个 workspace 就关窗口」相关改动，rebase 时注意 `closeWorkspace` / `closeWorkspaceIfRunningProcess` / `closeWorkspacesWithConfirmation` / `closePanelAfterChildExited` / `BonsplitDelegate` 的冲突。

---

## P3 — 本地后台 Git 探测改走 cheap 读取，不再和打字争 CPU

**状态**：已实现（功能分支 `feat/local-input-latency`）

### 要解决的问题

用户只在本地使用 cmux，打字时仍感觉延迟。上游 #4705 的现场采样把根因之一指向工作区 Git 元数据探测：cmux 约 138% CPU，`gitIndexSnapshot` 热点会读 `.git/index`、对每个被跟踪文件 `lstat`。基线 `v0.65.2.2` 已经有「打字静默期推迟探测」（`SidebarGitMetadataService+Probe.swift`）与进程级限流（`WorkspaceGitMetadataProbeLimiter`），但探测一旦被放行，本身仍然是全量扫描；多工作区 / 大仓库时，这批后台工作会和输入路径抢 CPU。上游 PR #5665 提出 cheap 模式，至今未合并。

### 改法（按本仓库结构重写，不是 cherry-pick）

上游 PR 的路径是 `Packages/CmuxGit/`，本仓库已重构成 `Packages/macOS/CmuxGit/`，且读取链已下沉到 `CmuxSidebarGit` 包，所以按现有结构实现同一语义：

| 文件 | 改动 |
| --- | --- |
| `Packages/macOS/CmuxGit/.../Model/GitMetadataReadOptions.swift` | 新增：`.full`（精确）/ `.sidebar`（只读分支与 HEAD）两种读取预算 |
| `.../GitMetadataService.swift` | `workspaceMetadata(for:trackedPathEventGeneration:options:)`：cheap 时跳过 `gitTrackedChangesSnapshot` 与 HEAD 二次校验，直接返回干净快照；旧 API 默认 `.full` 转发，行为不变 |
| `Packages/macOS/CmuxSidebarGit/.../Hosting/WorkspaceGitMetadataReading.swift` | 协议加带 `options` 的方法，默认实现转发到旧方法（测试替身无需改动） |
| `.../Model/InitialWorkspaceGitMetadataSnapshot.swift` | 探测时把 `readOptions` 传给 reader |
| `.../Model/WorkspaceGitSnapshotTaskContext.swift` | 快照任务按目录携带读取预算，预算不同的请求照旧触发 rerun |
| `.../Service/SidebarGitMetadataService+Probe.swift` | `readOptions(forProbeReason:)`：文件系统事件 / 分支变化 / 目录变化用 `.full`，其余常规探测（启动、新建、打字静默期重试、周期刷新）用 `.sidebar` |

### 保留的行为（没被削弱）

- 需要精确 dirty / index 签名的调用方全部保持 `.full`：文件一变、分支一变、目录一变，侧栏仍会拿到精确的脏状态；
- 默认参数 `.full` 让所有既有调用（含 `GitMetadataService.workspaceMetadata(for:)`）语义不变；
- 打字静默期推迟、进程级并发限流、无分配十六进制编码等基线守卫原样保留（由 `scripts/check-latency-guardrails.py` 盯着）。

### 已知取舍

- `.sidebar` 探测**刻意不报告 dirty**（`isDirty: false`、签名为 nil），这是上游 PR #5665 明写的取舍：常规探测优先响应速度，精确状态交给下一次 watcher 驱动的 `.full` 刷新。如果某个工作区从不产生文件系统事件，侧栏的脏指示会保持上一次的值，直到下一次 `.full` 刷新。
- 减少 watch 监听路径（`includeWorkTreeRootWatchPath` 等）是上游 PR 的另一半，本次未做：它会改变「什么时候刷新」，需要单独评估，别和读取预算混在一起。

### 验证

- 新增 `Packages/macOS/CmuxGit/Tests/CmuxGitTests/GitMetadataReadOptionsTests.swift`：用计数替身证明 `.full` 确实 stat 了被跟踪文件、而 `.sidebar` 对 `fileStatusReader` 调用次数为 0，同时断言分支 / HEAD 仍精确；
- `swift build --package-path Packages/macOS/CmuxGit` 与 `.../CmuxSidebarGit` 本机通过（类型检查）；`swift test` 由带完整 Xcode 的 CI runner 执行，本机 CommandLineTools 无 `Testing` 模块。

---

## 与上游 PR / issue 的对应关系

| 上游 | 状态 | 我们的处理 |
| --- | --- | --- |
| #20517（勾选框误导）、#20520（隐藏误导的勾选框） | open | P1 从根上解决：开关关掉时根本不弹，勾选也真的能关掉进程保护 |
| #20215（新增 `app.closeRunningTabsWithoutConfirmation`） | open、停滞 | 我们用自己的键名 `app.confirmCloseRunningProcess`，语义相反、默认不提示 |
| #9865（空闲 coding agent 不算 running process） | open | **暂未实现**，见 TODO.md：P1 默认关闭进程保护后这条不紧急 |
| `eba70e732`（#6050 / #19777，纯文本预览 Cmd+F） | 已合并进上游 main；基线 `v0.65.2.2` 早于该修复 | P20 原样移植，实现逐行一致；同步到含该 commit 的上游 tag 后删除 P20 |
| #1519 / #2195 / #4705 / #17136 / #20778 / #25089、PR #5665 / #20529（上游输入延迟一组） | 上游仍 OPEN，或 PR 未合并 | 本仓库 Issue #10 ~ #18 的逐条核实与处置见 [LATENCY.md](LATENCY.md)：大部分根因已由基线 `v0.65.2.2` 以别的 PR 修复，Cloud 服务端代码已剥离，剩余精确实现登记 TODO T11 |

---

## P4 — Markdown 面板：预览态就地编辑（锁 / 笔滑钮，VS Code 式）

**状态**：已实现（自建版 `0.65.2.2-xhqing.5` 起）

### 要解决的问题

cmux 的 Markdown 面板只有两种形态：只读渲染（`preview`）和整篇源码的 NSTextView（`text`）。想在渲染结果里改一句话，得整体切到源码模式，再在几千行里找那一段。想要的体验是 Typora / VS Code 新版 Markdown Editor 那样：**看着渲染结果直接改内容**。

### 为什么不是「搬 VS Code 的实现」

VS Code 的 Markdown Editor 由一个 npm 包 `@vscode/markdown-editor`（MIT，0.0.2-175）驱动。本机实测（离屏 WKWebView 加载真实包）：

- 包本身能在 WebKit 里解析、CSS 正常，但 `EditorView` 构造时无条件执行 `new EditContext({...})`，而 `EditContext` 是 Chromium 专有 API（配合 `element.editContext` 做文本输入）。WebKit 至今没有实现，于是启动即 `ReferenceError: Can't find variable: EditContext`。
- 它的面板适配层还依赖 VS Code 的 webview RPC（`@vscode/hubrpc`）、页面宿主和语言特性服务，搬进 cmux 等于顺带搬半个产品。

另外两条也不走：上游 PR #12479 是「整篇 contenteditable + 自己写 DOM→Markdown 序列化」，它自己的 Limits 里写着保存会归一化整个文档（表格分隔行、行内代码、手工换行都会被改写），而且该 PR 至今 OPEN + CONFLICTING；Milkdown（上游 NEXT 分支用的引擎）能在 WebKit 里跑，但 `getMarkdown()` 的往返同样会改写未编辑的块——实测把 `| --- | --- |` 写成 `| -- | -- |`、把 `$$ 块公式 $$` 变成行内 `$…$`。

### 改法（按本仓库结构实现）

**核心：每个块记录它在源文件里的字节区间，编辑只回写这一段。**

| 文件 | 改动 |
| --- | --- |
| `Resources/markdown-viewer/markdown-editor.js` | 新增。渲染后把 `marked` 的顶层 token 与渲染出的 DOM 子节点并行走一遍，给每个块打上 `data-cmux-block-start/end`；点块时用这段区间取出原文放进浮层 textarea，提交时把 textarea 的字节替换回该区间。锁/笔滑钮、闪光泽提示也在这里。 |
| `Resources/markdown-viewer/shell.html` | 渲染函数末尾加一行 `CmuxMarkdownEditor.markRendered(md)` 钩子；新增 `{{markdownEditorJS}}` 占位与滑钮 / 浮层的样式。只读渲染路径本身没动。 |
| `Sources/Panels/MarkdownPanel.swift` | `MarkdownPanelDisplayMode` 增加 `.editor`；`editorDidCommitText` 复用现有的 `textContent` / `isDirty` 通道；`commitEditorAndSave` 先 `flush()` 页面里未提交的块再保存；锁状态用 `markdown.editor.locked` 记住（和 VS Code 一样，下一个文档沿用）。 |
| `Sources/Panels/MarkdownWebRenderer.swift` | 新增 `cmuxMarkdownEditor` 消息桥（`change` / `readonly`），安装 / 卸载页面编辑层，`didFinish` 后重装（崩溃恢复重载也能编辑）。 |
| `Sources/Panels/MarkdownWebSupport.swift` | `MarkdownWebView.performKeyEquivalent` 现在也能把 `saveFilePreview` 快捷键交给面板（就地编辑模式没有 NSTextView 拥有它）。 |
| `Sources/Panels/MarkdownPanelView.swift` | 第三模式的分支与头部按钮（铅笔进入、眼睛回只读、`doc.plaintext` 回整篇源码）。 |
| `Sources/Panels/MarkdownViewerAssets.swift` | 注入 `markdown-editor.js`（和 viewer-navigation / sanitizer 一样的加载路径，构建期自动 deflate）。 |

**滑钮配色对齐 VS Code（后续修订）**：滑钮挂在 `document.body` 下、不在 `#content` 子树里，而 `applyTheme` 只把主题变量注入 `#content`，于是它一个变量都取不到、全部落回浅色主题的兜底——深色文档上就是个白底胶囊。现在 `applyTheme` 把同一批变量同时写入 `document.documentElement`（`--bgColor-default` 除外：它的值是 `transparent`，注入根节点会让浮动的块编辑浮层变透明）；这份镜像注入现在主要给浮层用（`--cmux-panel-surface` / `--borderColor-default`），滑钮已改用 VS Code 自己的常量（见下条）。

**滑钮按 VS Code `editor.css` 1:1 复刻（后续修订，2026-11-19）**：原来是 22×22 / 5px 圆角方形的激活垫、13px 自画图标，与用户日常看的 VS Code Markdown Editor 不一致。现在按 `@vscode/markdown-editor` 的 `.md-readonly-toggle` / `-indicator` / `-icon` 原样抄：容器 58×32、`border-radius: 999px`、内边距 3、两列 24px 网格（gap 2），一块 **24px 正圆指示垫**在 `is-locked` 之间滑动 26px；锁与笔换成 VS Code 自己的 **16px SVG 路径**（`viewBox="0 0 16 16"`）；空闲填充 **透明**（VS Code Dark Modern 的 `button.secondaryBackground` 就是 `#00000000`，不再吃 `--bgColor-muted`）、描边 `#ffffff1a`、未激活图标 `#cccccc` 62%（深色文档上呈 `#8a8a8a`）、激活图标纯白、蓝色 `#0078d4`（浅色主题 `#005fb8` / 图标 `#3b3b3b` / 描边 `#0000001a`）；悬停、焦点环、阴影与 2s 镜面扫光都是 VS Code 的值。`aria-pressed` 去掉，状态改由与 VS Code 相同的 `aria-label` / `title` 承担；扫光由 `animationend` 清 class，不再用 `setTimeout`。

**就地编辑浮层改用文档底色（后续修订）**：浮层同样在 `#content` 外面，原来 `background: var(--bgColor-default, #ffffff)` 与 `border: var(--borderColor-accent, …)` 全部落在浅色兜底，深色文档上就是个白底、浅蓝描边的输入框。`MarkdownWebTheme` 新增 `surface`（面板不透明底色）并以 `--cmux-panel-surface` 注入根节点（`--bgColor-default` 是 `transparent`，遮不住正文），浮层背景改用它、描边改用与滑钮同一套 `--borderColor-default`；正文 / 提示颜色由新增的 `inheritContentPalette()` 从 `#content` 抄 `--fgColor-default` / `--fgColor-muted`，不再落到浅色兜底。

**行内公式块可编辑（后续修订，2026-12-07，Issue #162）**：KaTeX 渲染时 `el.innerHTML = …` 把隐藏的 `.cmux-source` 覆盖掉，`canEditBlock` 又把 `.cmux-math` 整类拒绝，于是数学笔记几乎整篇块点不开（实测一篇 125 块的文档只有 42 块可编辑）。现在 `renderKaTeXBlocks` 渲染后把 `.cmux-source` 挂回；编辑器把行内公式当 `contenteditable=false` 原子岛——块里的普通文字照常编辑，公式本身不进光标，提交时按 `.cmux-source` 的原始 TeX 写回；独立 `$$` 公式块、表格、Mermaid / Vega、图片、frontmatter 仍只读；Backspace / Delete 与 `beforeinput` 会阻止删除公式岛；宿主回声与页面当前 source 相同时跳过整篇重渲染，保住刚点开的下一块。

### 保留的行为（没被削弱）

- **只读渲染路径完全没动**：`preview` 仍然走原来的整篇 `marked.parse` + sanitizer，Mermaid / Vega / KaTeX 照旧；就地编辑层只在 `.editor` 模式安装，切回去就卸载。
- **不归一化未编辑的内容**：提交只替换被编辑块的那段字节，其它块（包含 frontmatter、表格、代码块、手工换行）逐字节不动。
- **脏 / 保存语义沿用面板**：脏标记、Cmd+S、Revert、外部文件变更合并、会话恢复都还是 `MarkdownPanel` 说了算，编辑层只上报文本。
- **安全边界不变**：编辑面只是 textarea 覆盖层，渲染仍走原有 allowlist sanitizer；本地图片仍走 `cmux-local-image://` 而不能读 `file://`。

### 已知边界

- 一次只能编辑一个块；提交后整篇重渲染（滚动位置由现有逻辑保持）。块内的**结构**要手写 Markdown（表格仍是表格语法），不是 Typora 那种表格网格。
- 编辑浮层按打开时的位置定位，编辑期间滚动窗口不会跟随（v1 取舍）。
- 就地编辑模式下没有查找条（Cmd+F 仍只在 `preview` 里工作），需要查找时切回预览或整篇源码模式。
- 大文件（如 431 KB 的 `CHANGELOG.md`）打开就地编辑会偏慢：每次渲染都要算一遍块区间；预览模式不受影响。

### 验证

- 离屏 WKWebView 冒烟（本机 `swiftc` + WebKit，不抢焦点）：块区间覆盖校验——`README.md` 24 块 / 4804 字节、`CHANGELOG.md` 前 120 行 42 块 / 14362 字节，**非空白字节全部落在某个块的区间内、无重叠**；点击开块、textarea 取到该块原文、提交后消息里的文档结构完整；锁定时点击只触发滑钮光泽、不开编辑层。
- `swiftc -parse` 通过（6 个改动文件 + 2 个新增测试）；完整编译与运行时行为交由 CI / Release 构建验证（本机只有 CommandLineTools）。

---

## P5 — About 面板显示我们自己的发布版本号

**状态**：已实现

### 要解决的问题

About 窗口的「Version」一行显示 `0.65.2.2`，而 GitHub Release / tag 上的版本是 `0.65.2.2-xhqing.12`——两处对不上，看不出装的是哪一次自建发布。旁边的「Commit」链接还指向上游仓库（`https://github.com/manaflow-ai/cmux/commit/<hash>`），可 hash 是我们自己仓库的，点开是 404。

### 根因（读基线代码确认）

1. `Sources/App/About/AboutPanelView.swift` 的 `version` 直接读 `CFBundleShortVersionString`。
2. 这个键由 `MARKETING_VERSION` 注入，而 Apple 的规范要求它是 1~3 段纯数字，带 `-rN` 后缀会被工具链拒掉，所以 `build.yml` 只注入 `VERSION` 去掉后缀的前缀（见 DEVELOPMENT.md），修订后缀天然进不了 Info.plist。
3. `AboutPanelView` 里 `githubURL` 与 commit 链接都写死上游仓库地址。

### 改法（最小收敛点）

| 文件 | 改动 |
| --- | --- |
| `scripts/build-app-bundled-resources.sh` | 新增 `update_version()`：读仓库根 `VERSION`（去掉首尾空白）写进 Info.plist 的 `CMUXVersion` 键，在原来调用 `update_commit` 的两处（缓存命中早退分支 / 正常结束分支）一并调用。 |
| `Sources/App/About/AboutPanelView.swift` | `version` 优先读 `CMUXVersion`，其次环境变量 `CMUX_VERSION`（本地开发用），最后才回退旧的 `CFBundleShortVersionString`；仓库地址收敛成一个 `repository` 常量，GitHub 按钮与 commit 链接都指向本仓库。 |
| `.github/workflows/build.yml` | 校验 step 增加 `CMUXVersion` 与 `VERSION` 原值的比对，不一致直接红。 |
| `DEVELOPMENT.md` | 版本号注入一节补记 `CMUXVersion` 的来源与校验。 |

### 为什么不用「直接把后缀写进 `CFBundleShortVersionString`」

那条路更短，但会绕开 Apple 对 bundle version 的格式约束（1~3 段纯数字），`ValidateEmbeddedBinary`、公证、Launch Services 的版本比较都可能因此报警或行为异常；而 `CMUXVersion` 是纯展示用的自有键，加它不影响任何系统行为。

### 验证

- `swiftc -parse` 通过（改动的 Swift 文件）。
- 完整构建与 About 面板实际显示交由 CI Release 构建验证：校验 step 会打印 `release : <VERSION>` 与 About 面板的取值，两者不一致直接失败。

---

## P6 — Markdown 预览默认加载安全远程图片（`markdown.loadRemoteImages`，默认开启）

**状态**：已实现

### 要解决的问题

用 cmux 内置 markdown 查看器打开 README 这类文档时，shields.io 徽章等远程图片全部渲染成「Remote image blocked」占位块，必须一张张点「Load this image」才显示。上游的保守默认可以理解（预览一个陌生文件时不替读者访问外部服务器），但日常读自己项目 README 时这个体验和 GitHub / VS Code 差得太远，用户明确要求「徽章要能正常显示」。

### 改法（最小收敛点）

保留上游整套安全机制与人工确认流程，只把「要不要每张图手动点一次」变成一个设置项：

| 文件 | 改动 |
| --- | --- |
| `Resources/markdown-viewer/shell.html` | 新增 `remoteImagesAutoLoad` 标志与 `window.__cmuxSetRemoteImageAutoLoad(enabled)`；`ensureRemoteImagePlaceholder()` 末尾在 `canOfferLoad && remoteImagesAutoLoad` 时直接走 `loadApprovedRemoteImage(info.href)`（仍然经过 `remoteImageCanOfferLoad` 与宿主 approve，不绕过）；自动加载时先折叠占位块（`display:none`），失败时由 `setRemoteImageLoadingState(img, false)` 恢复显示；同一 URL 只向宿主请求一次；打开设置时补齐页面上已渲染的图片（覆盖「先开设置再渲染」与「渲染后再开设置」两种顺序）。 |
| `Sources/Panels/MarkdownRemoteImageSettings.swift`（新增） | 设置键 `markdown.loadRemoteImages`，`resolvedDefault` / `setDefault` / `resetDefault`，内置默认 `true`。 |
| `Sources/Panels/MarkdownWebRenderer.swift` | 新增 `loadRemoteImages` 参数；Coordinator 改用 `MarkdownRemoteImageAutoLoadSync`（见下方 r15 修复）记录该值，并在 `didFinish` 强制重新注入，shell 重载后页面状态不会丢。 |
| `Packages/Shared/CmuxAgentChat/.../MarkdownRemoteImageAutoLoadSync.swift`（新增） | 纯值类型：记录请求值 / shell 是否就绪 / 已推送值。shell 未就绪时 `pendingPush()` 不记账；`didFinish` 调 `shellLoadFinished()` 无条件拿到要推送的值。 |
| `Packages/Shared/CmuxAgentChat/Tests/.../MarkdownRemoteImageAutoLoadSyncTests.swift`（新增） | 覆盖 r15 抢跑时序、重载必须重推、加载后变更只推一次、加载前多次变更由 `didFinish` 送最后值；PR 门禁会实际跑该包的 `swift test`。 |
| `Sources/Panels/MarkdownPanel.swift` | 新增 `@Published loadRemoteImages`，init 读 `resolvedDefault()`；UserDefaults 观察回调里同步新值，设置或 `cmux.json` 变更立即生效。 |
| `Sources/Panels/MarkdownPanelView.swift` | 把值传给渲染器。 |
| `Packages/macOS/CmuxSettings/.../MarkdownCatalogSection.swift` | 新增目录键（boolean、默认 `true`、带 `userFacing` toggle 描述符）。 |
| `Packages/macOS/CmuxSettingsUI/.../Sections/AppSection.swift` | 设置页 App 区 Markdown 字体 / 宽度旁边新增开关行，含开 / 关两种副标题。 |
| `Packages/macOS/CmuxSettingsUI/.../Navigation/CuratedSettingEntry+Default.swift` | 收录进 curated 设置导航。 |
| `Sources/SettingsSearchIndex.swift` / `Sources/SettingsSearchAliases.swift` / `Sources/CommandPalette/CommandPaletteSettingsToggle.swift` | 设置搜索项、搜索别名、命令面板开关。 |
| `Sources/CmuxSettingsJSONPathSupport.swift` / `Sources/CmuxSettingsFileStore+SupportedPaths.swift` / `Sources/KeyboardShortcutSettingsFileStore+SectionParsers.swift` / `Sources/KeyboardShortcutSettingsFileStore+Template.swift` | `cmux.json` 的路径注册、markdown 节布尔解析与模板默认值。 |
| `schemas/config/cmux.schema.json` + `Packages/macOS/CmuxFoundation/.../CmuxConfigSchema.generated.swift` | schema 新增 `markdown.loadRemoteImages`（描述写清默认自动加载安全 HTTPS 远程图片、关掉恢复逐图确认），并用 `scripts/generate-cmux-config-schema.py` 重新生成。 |
| `cmuxTests/MarkdownPanelTests.swift` | 新增 `testMarkdownRenderAutoLoadsRemoteImagesWhenEnabled`（渲染前开 / 渲染后开两种顺序、失败回退、HTTP 图片仍拦）。 |
| `Packages/macOS/CmuxSettingsUI/Tests/.../SettingsRowAnchorResolutionTests.swift` | 行锚点契约清单登记 `markdown.loadRemoteImages`；同时补上 P1 漏登记的 `app.confirmCloseRunningProcess`（该包 `swift test` 一直因此报「搜索项没有可滚动的行」，直到本 PR 才第一次在 CI 里跑到这个包测试）。 |
| `Packages/Shared/CmuxAgentChat/.../MarkdownRemoteImageApprovals.swift` | 只改文档注释：批准记录现在也可能由页面在设置开启时代为发起（消息形式不变），不再只来自读者点击。安全逻辑没有任何改动。 |
| `cmux.xcodeproj/project.pbxproj` | 注册新源文件；顺带跑了一次 `scripts/normalize-pbxproj.py`（该文件在 main 上已处于未归一化状态，`check-pbxproj.sh` 本来就是红的，归一化把两条无关条目也排了序）。 |

### 为什么默认开启

- **用户诉求就是「预览要能正常显示徽章」**：VSCode 的 markdown 预览和 GitHub 的 README 页面都默认加载远程图片，读者的默认预期已经是「图片就在那里」。cmux 自建版面向的是本机日常使用（读自己项目的 README），不是打开陌生文件。
- **安全边界没有动**：仍只允许 HTTPS、不带凭据、端口只能是 443、拒绝 localhost / `.local` / 内网 IP；宿主仍然按 URL 逐个记录批准，`cmux-remote-image://` scheme handler 只 fetch 批准过的 URL；加载失败不静默——占位块连同三个回退按钮（重载 / 复制 URL / 外部打开）会显示回来。
- **关掉即恢复上游行为**：设置页开关（或 `cmux.json` 里 `markdown.loadRemoteImages: false`）一关，就是上游原样的逐图确认流程，连 shell 的默认值都保持手动。
- 担心的场景（预览不可信文档时不想让 cmux 替你发请求）由这个开关覆盖，而且与上游不冲突——上游日后若做同样的设置，rebase 时可对齐语义。

### r15 回归与修复（2026-11-09）

**现象**：装的是 r15（`CMUXVersion=0.65.2.2-r15`，bundle 内 `Resources/markdown-viewer/shell.html` 与 tag 的 sha256 一致，UserDefaults 里没有 `markdown.loadRemoteImages`，即默认开启），但内置查看器打开 README 时 shields.io 徽章仍全部显示「Remote image blocked」，必须逐张点「Load this image」。

**根因**：Coordinator 用 `appliedLoadRemoteImages` 记录「当前文档已经收到该值」，但这个记录在页面还没准备好时就被写入了：

1. `makeNSView` 先调 `setLoadRemoteImages(true)`——此时 WebView 还是 `about:blank`，`evaluateJavaScript` 无效，但 `applied` 已被置为 `true`；
2. `loadShell()` 把 `applied` 重置为 `nil` 并开始 `loadHTMLString`；
3. SwiftUI 紧接着调用 `updateNSView`，再次 `setLoadRemoteImages(true)`——shell 仍在加载、`window.__cmuxSetRemoteImageAutoLoad` 还不存在，JS 静默失败，但 `applied` 又被置为 `true`；
4. `didFinish` 调 `applyLoadRemoteImages()`，`applied == last` 直接 return，页面永远停在 shell 默认的 `remoteImagesAutoLoad = false`。

**修复**：

- 新增 `Packages/Shared/CmuxAgentChat/.../MarkdownViewer/MarkdownRemoteImageAutoLoadSync.swift`：把「请求值 / 当前文档是否已加载 / 已推送值」抽成纯值类型。`pendingPush()` 在 shell 未加载完成时一律返回 `nil` 且不写 `applied`；`shellLoadFinished()` 无条件返回要推送的值（并记为已推送），保证 `didFinish` 一定注入。
- `MarkdownWebRenderer.swift` 的 Coordinator 改用该类型：`setLoadRemoteImages` → `request` + `pendingPush`；`loadShell` / `close` → `shellLoadStarted()`；`didFinish` → `shellLoadFinished()` + 强制推送。行为不变——设置关闭仍推 `false` 恢复逐图确认，重载 / 崩溃恢复会重新注入，自动加载失败仍回退三个按钮，HTTP / 内网 URL 仍被拦（这些逻辑都在 `shell.html`，本次未改）。
- 测试：`Packages/Shared/CmuxAgentChat/Tests/.../MarkdownRemoteImageAutoLoadSyncTests.swift` 覆盖 r15 的抢跑时序、重载必须重推、加载后变更只推一次、加载前多次变更由 `didFinish` 送最后值。该包在 PR 门禁的 `check-swift-packages.py` 里会实际跑 `swift build` + `swift test`。

### 已知边界

- 设置关掉时，**已经**自动加载出来的图片不会撤回（宿主已记录批准、图片已显示）；关掉只影响之后渲染的图片。
- 自动加载失败后不会自动重试，需要读者点「Load this image」（和上游手动流程一致）。
- 本地图片（相对路径）走的 `cmux-local-image://` 路径本来就不需要确认，本补丁没有改动。
- 上游 rebase 冲突点：`shell.html` 的远程图片段、`MarkdownWebRenderer.swift`、`MarkdownPanel.swift`、`MarkdownCatalogSection.swift`、`AppSection.swift`。

### 验证

- 改动过的 Swift 文件逐个 `swiftc -parse -enable-bare-slash-regex` 通过；`swift build --package-path Packages/Shared/CmuxAgentChat` 通过。本机是 CommandLineTools（没有 `Testing` 模块），`swift test` 无法执行，如实记录；CI 的 `scripts/check-swift-packages.py` 会对该包实际跑 `swift test`。
- 另外用 `swiftc` 把同一份状态机源码与断言脚本编译成本地可执行文件，逐条跑过 r15 时序（抢跑不记账、`didFinish` 必推、重载重推、关闭推送、重复不推），全部通过。
- `cmuxTests` 不在 PR 门禁里跑、本机也没有完整 Xcode；P6 原有的 WebView 测试保留不动，本轮的时序修复由上面的 `CmuxAgentChat` 单测覆盖（CI 可执行）。
- 本次不涉及 schema / pbxproj 改动；`git diff --check` 与 `scripts/lint-pbxproj-test-wiring.sh` 照常跑过。

---

## P7 — Markdown 面板显示本地 SVG 图片（README 项目 LOGO 不再破图）

**状态**：已实现

### 要解决的问题

在 cmux 内置 markdown 查看器里打开一份带本地 LOGO 的 README（例如某个项目根目录的 README，顶部用 `<img src="assets/logo.svg">` 或 `![](assets/logo.svg)` 引用仓库里的 SVG）：LOGO 是破图——只剩 alt 文字加一个问号图标；同一页的 shields.io 徽章（远程 SVG）显示正常。用户为此改了十几轮 README 写法都没用，因为问题不在 README。

### 根因（读代码确认，不是推测）

1. `Resources/markdown-viewer/shell.html` 的 `rewriteLocalImageSources()` 对 `contentEl.querySelectorAll('img[src]')` 逐个处理，`cmuxLocalImageURL()` 只判断「是不是相对路径 + 解析后是不是 `file:`」、**不看扩展名**——所以 HTML 写 `<img>` 和 markdown 写 `![]()` 完全一样，都会被重写成 `cmux-local-image://image?url=<file URL>`。
2. `Sources/Panels/MarkdownWebRenderer.swift` 的 `localImageMimeType(for:)` 白名单原本只有 png / jpg / jpeg / gif / webp / avif，**没有 svg**。
3. 同文件 `localImageFileURL(from:)` 末尾的 guard 是 `standardizedURL.path.hasPrefix(markdownRoot) && Self.localImageMimeType(for: standardizedURL.pathExtension) != nil`，所以 `.svg` 直接 `return nil`；`imageLoadTask` 随即回退成 `ImageLoadResult(data: Data(), mimeType: "image/png")` → 空数据 → 破图。
4. 远程图片是另一条链路：`Packages/Shared/CmuxAgentChat/.../MarkdownRemoteImageLoader.swift` 的 MIME 归一化明确列了 `image/svg+xml`，所以徽章能显示。这正好解释「只有徽章渲染出来、本地 LOGO 破图」。

### 改法（最小收敛点）

| 文件 | 改动 |
| --- | --- |
| `Sources/Panels/MarkdownWebRenderer.swift` | `localImageMimeType(for:)` 增加 `case "svg": return "image/svg+xml"`（带注释说明 image 上下文的安全语义与 `.svgz` 为何不加）。这是整个修复唯一的逻辑改动。 |
| `cmuxTests/MarkdownPanelTests.swift` | 新增 `testMarkdownRenderHandlesLocalSVGImageSources` 与 `tinySVG` fixture（8×4、显式 width/height 的矩形 SVG）。 |

`.svgz` 没有加：它要求响应体是 gzip 压缩流、由 HTTP `Content-Encoding` 解压；`cmux-local-image://` 是本地文件读取、不经过 HTTP 内容编码协商，WebKit 拿到 gzip 字节只会当成坏图，加了反而给人「支持了」的错觉。

### 为什么放开 svg 不引入脚本执行面

SVG 能带 `<script>` / `onload` / 外部引用，看起来像「放开一个可执行格式」，但这里加载它是经过 `<img src=...>`，属于 **image 上下文**：

- 规范层面 SVG 在 image 上下文按 **secure static mode** 渲染：脚本不执行（`<script>` 与事件处理属性一律无效）、动画不启动、不加载外部资源（不会去 fetch `xlink:href` 指向的远程文件或 CSS `@import`）。
- 所以挡脚本的门是 **image 上下文**，不是 MIME 白名单——白名单只决定「这个文件的字节要不要交付给 WebKit」。同一份 SVG 换成 `<iframe>` / 直接导航打开才需要考虑脚本，而这条预览管线只把本地文件喂给 `<img>`，没有 iframe / 导航入口。
- 目视可控：图片能拿到的信息就是「markdown 文件同目录及其子目录里的文件」，与 png 同级——这个信任边界早在 P1 之前的上游行为里就存在，本次没有扩大。

如果将来有人把本地图片改成 `iframe` / `<object>` 渲染，这个结论立刻失效，那时必须重新评估（届时 MIME 白名单要再做一次收紧）。

### 保留的保护（没被削弱）

- `localImageFileURL(from:)` 的目录限制原样保留：scheme 必须是 `cmux-local-image:`、`url` 参数必须是 `file:` URL、markdown 目录 `standardizedFileURL.resolvingSymlinksInPath()`、`path != "/"` 拒绝、目标文件同样先 standardized + resolvingSymlinksInPath 再 `hasPrefix(markdownRoot)`——越界、软链逃逸、根目录场景全部照旧拒绝。
- shell 侧仍然只重写**相对路径**（`isRelativeLocalImagePath`）：绝对路径与绝对 `file:` URL 不会被塞进 `cmux-local-image://`。
- 远程图片链路（`cmux-remote-image://` + `MarkdownRemoteImageLoader`）本次未改。

### 已知边界

- `.svgz` 不支持（见上）。
- 本地图片仍然没有文件大小上限：一张几百 MB 的 SVG 会和同尺寸 PNG 一样吃内存。这是既有行为，本次不扩大也不修复。
- 同目录下的 SVG 在 image 上下文里无法执行脚本、无法外连，但它仍能把画面渲染成任意内容（例如伪造成 UI 截图）——这是「显示本地图片」的固有属性，与是否会话安全无关。
- 上游 rebase 冲突点：`MarkdownWebRenderer.swift` 的 `localImageMimeType(for:)`（一处 switch）。

### 验证

- `swiftc -parse` 对改动的两个 Swift 文件通过（`Sources/Panels/MarkdownWebRenderer.swift`、`cmuxTests/MarkdownPanelTests.swift`）。
- `cmuxTests` 不在 PR 门禁里跑，本机也没有完整 Xcode（项目规矩：本机不跑完整构建，两小时量级），因此新增的 WebView 用例在本机**未实际执行**，如实记录；由 CI 的 `build-macos` 编译兜底，行为验证交给发版后安装 + 用户实测。
- 新增用例覆盖三条断言：本地同目录 `logo.svg` 渲染成功（`complete == true`、`naturalWidth` / `naturalHeight > 0`、`currentSrc` 以 `cmux-local-image://` 开头）、目录外 SVG 被拒（`naturalWidth == 0`）、显式 `file:` URL 不进本地图片通道（`src` 为空）。原有 PNG 用例未改动，其中的「越界路径被拒」「绝对路径 / 绝对 file: 被拒」断言继续覆盖同样的保护面。

---

## P8 — 修好「Check for Updates…」：从 `carboncmdr/cmux` 的 Release 检测并安装最新版

**状态**：已实现

### 要解决的问题

菜单里的「Check for Updates…」一直报错 / 什么也检查不到。P1 时代关掉了 Sparkle 的**自动安装**、把 feed 指回本仓库（`Info.plist` 里还写了 `SUEnableAutomaticChecks=false`，但 `CmuxUpdater` 的 `UpdateSettings` 会注册上游默认的 `true`，实际把自动检查覆盖成开启——这一点也是本次顺手核实的），可本仓库从来没有发布过 appcast：菜单项实际去拉 `https://github.com/carboncmdr/cmux/releases/latest/download/appcast.xml`，拿回来的是 404。用户想要的是：**能从本仓库的 Release 里检测出最新版，并在应用内直接更新过去**。

### 根因（读代码 + 实测确认）

1. `Resources/Info.plist` 的 `SUFeedURL` 已经指向本仓库，但 `SUPublicEDKey` 仍是**上游**的公钥 `avjcgKibf1FTvhIjLBxhd+0HSpsXU4D0IGlVk8cgqRc=`（`project.pbxproj` 两处 `SPARKLE_PUBLIC_KEY` 的默认值）。上游私钥不在我们手里，所以即使有 appcast 也签不了名。
2. `.github/workflows/build.yml` 只产 zip，**从不生成 `appcast.xml`**；`attach-release-asset.yml` 也只挂 zip 与 sha256。因此 `releases/latest/download/appcast.xml` 实测为 404。
3. 就算把 appcast 补上，`generate_appcast` 默认把 `CFBundleShortVersionString`（纯数字 `0.65.2.2`）写进 `sparkle:shortVersionString`，更新提示会把 `-r18` 显示成「0.65.2.2」，用户看不出这是哪个修订。
4. 更新弹窗里的「View Release Notes」由 `UpdateState.ReleaseNotes` 从显示版本号反推 GitHub 地址，而反推目标写死为 `github.com/manaflow-ai/cmux`——在本分叉里点进去会跳到上游的发布页。

### 改法

| 文件 | 改动 |
| --- | --- |
| `cmux.xcodeproj/project.pbxproj` | 两处 `SPARKLE_PUBLIC_KEY` 换成我们自己的 EdDSA 公钥 `rfbvt6jmbne/wfXun8IedZrnp4hR/iRFi9oCPtKsN4Q=`（Info.plist 的 `SUPublicEDKey` 从这里注入）。 |
| `.github/workflows/build.yml` | 校验 step 增加「公钥必须是本仓库的、feed 必须精确指向本仓库」；新增 tag 构建的「生成并签名 appcast」step（secret `SPARKLE_PRIVATE_KEY` → `scripts/sparkle_generate_appcast.sh` → `scripts/ci/set-appcast-version.py`）；产物加上 `appcast.xml`。 |
| `.github/workflows/attach-release-asset.yml` | 把 `appcast.xml` 与 zip / sha256 一起挂到 Release；挂之前校验 appcast 的下载地址确实指向本 tag 的 zip，不一致拒绝发布。 |
| `scripts/ci/set-appcast-version.py` | 把 appcast 的 `<item><title>` 与 `sparkle:shortVersionString` 改成 `VERSION` 原值（`0.65.2.2-r18`）。Sparkle 版本比较用的是 `sparkle:version`（`CFBundleVersion`），显示字段不参与排序。 |
| `Packages/macOS/CmuxUpdater/Sources/CmuxUpdater/UpdateState.swift` | `ReleaseNotes` 优先取 appcast 自己的 `sparkle:fullReleaseNotesLink` / `sparkle:releaseNotesLink`，没有时才回退到原来的「显示版本号反推」逻辑。 |
| `Packages/macOS/CmuxUpdater/Tests/CmuxUpdaterTests/ReleaseNotesTests.swift` | 新增两条单测：appcast 链接优先、无链接时保持旧行为。 |
| `scripts/sparkle_generate_appcast.sh` | 未改动（上游脚本原本就支持任意归档格式与自定义下载前缀，直接复用）。 |

私钥只进两个地方：GitHub Actions secret `SPARKLE_PRIVATE_KEY`（CI 签名用）与开发机 macOS 钥匙串（服务名 `cmux-sparkle-eddsa`）；不写进仓库任何文件。

### 为什么生成 appcast，而不是自己写更新器

Sparkle 已经完整地实现了「拉 feed → 比较版本 → 提示 → 下载 → EdDSA 校验 → 解压 → 替换 app → 重启」，本分叉也已经有整套自定义更新 UI（`CmuxUpdater` / `CmuxUpdaterUI`）在跑。缺的只是**喂给它一个本仓库的、签好名的 appcast**。自己再写一个「查 GitHub API + 替换 `/Applications` 下的 app」的更新器，要重新处理替换时文件锁、原子替换、回滚、重启、签名等边界，风险远大于补上 appcast。

### 一次性迁移（必须知道）

Sparkle 校验更新包时用的是**当前安装版本**的 `SUPublicEDKey`：r17 及更早装的是上游公钥，而我们没有上游私钥；ad-hoc 签名的 designated requirement 又是 cdhash，也让「Apple 签名一致」这条兜底不可能成立。所以 **r17 / 更早的安装无法自动更新到带本仓库公钥的版本**，必须手动用 `scripts/install-release.sh` 重装一次。装上新版之后，后续所有更新都能在应用内完成。

### 验证

- 用 Sparkle 2.8.1 的 `generate_appcast` 在本机对一份改过公钥的 app 试跑了整条链路：appcast 生成成功、`sparkle:edSignature` 存在、`set-appcast-version.py` 后 `<item><title>` 与 `shortVersionString` 为 `0.65.2.2-r18`、channel 标题 `cmux` 未被误改。
- 签名依赖的私钥公钥配对已实测：`scripts/derive_sparkle_public_key.swift` 从私钥导出的公钥与写进 `project.pbxproj` 的公钥一致。
- `.github/workflows/` 的两个 YAML 用 Ruby 的 YAML 解析器做了语法校验。
- `UpdateState.swift` 与整个 `CmuxUpdater` 包源码一起编成本地探针跑过真实行为：带 `sparkle:fullReleaseNotesLink` 的 item 得到本仓库的 release 地址，不带链接的 item 保持旧行为（反推到上游 `v0.65.2`）。本机是 CommandLineTools、没有 Swift Testing 的 `Testing` 模块，所以 `ReleaseNotesTests` 只能做 `swiftc -parse` 语法检查，真正执行交给 PR 门禁的 `scripts/check-swift-packages.py`（`macos-26` runner 有完整 Xcode）。
- 发布侧已验到「签名 appcast + zip 全部正确」；应用内的「检测到新版本 → 下载 → 安装 → 重启」要等下一次 tag（r19）发布后实测——本次没有比 r18 更新的版本可测。
- r18 的 tag 构建（run 42824769839）成功，artifact 里已包含 `appcast.xml`；首次资产挂载因 attach workflow 通知消息里的 `bad substitution` 中断，修复后（PR #74）用 `workflow_dispatch` 重跑同一个 run 的挂载，Release 资产补齐。
- 发布后的实测：`https://github.com/carboncmdr/cmux/releases/latest/download/appcast.xml` 返回 200；`sparkle:version` = `20261110024`、显示版本 `0.65.2.2-r18`、下载地址指向本 tag 的 zip。把 zip 下载回来复算：sha256 与 Release 里的 `.sha256` 一致，EdDSA 签名用 app 内公钥（CryptoKit `Curve25519.Signing.PublicKey`）验证通过；zip 内 app 的 `CFBundleIdentifier` / `CMUXVersion` / `SUPublicEDKey` / `SUFeedURL` / `CFBundleVersion` 全部与预期一致，`codesign --verify --deep --strict` 通过（ad-hoc，符合预期）。

---

## P9 — 构建产物不再把构建机的 home 烧进 `LSEnvironment`（#46）

**状态**：已实现

### 要解决的问题

CI 构建出来的 `cmux.app`，`Info.plist` 的 `LSEnvironment` 里写死了 CI runner 的 home：

```
CMUX_SOCKET_PATH = /Users/runner/Library/Application Support/cmux/cmux-xhqing.sock
CMUXD_UNIX_PATH  = /Users/runner/Library/Application Support/cmux/cmuxd-xhqing.sock
```

装到任何用户机器上，这两个路径都不存在（`/Users/runner` 根本不属于该用户），socket 只能落到 fallback 路径或直接失败。

### 根因

`scripts/reloads.sh` 在「改身份」那一段用 `$HOME/Library/Application Support/cmux` 算出 socket 路径，再用 `PlistBuddy` 写进 `LSEnvironment`。`LSEnvironment` 是**构建期**写进产物、**运行期**由 LaunchServices 注入的，值一旦写死就跟着产物走：本地构建时它恰好等于构建者自己的 home（所以本机看不出来），CI 上 `$HOME=/Users/runner`，于是每个用户都拿到一个别人机器上的路径。

顺带记一笔：这条路还绕回了 `~/Library/Application Support`——上游从 0.64.20 起特意把控制 socket 迁到 `~/.local/state/cmux`，就是为了避开「别的签名的二进制读写另一个 app 的 Application Support 会触发 TCC 弹窗」（上游 issue #5146）。我们的注入把它又推了回去。

### 改法

按 issue 里的方向①（构建期不注入绝对路径，app 启动时按自己的 home 算默认路径）实施，身份键照旧保留：

| 文件 | 改动 |
| --- | --- |
| `scripts/reloads.sh` | `LSEnvironment` 只注入 `CMUX_BUNDLE_ID` 与 `CMUX_ALLOW_SOCKET_OVERRIDE`；`CMUX_SOCKET_PATH` / `CMUXD_UNIX_PATH` 不再写进产物（还会显式 `Delete` 掉旧值，防止复用的 DerivedData 里增量构建没重写 plist 保留上一版烤进去的路径）。身份专属路径改由已有的启动环境传递（`env … CMUX_SOCKET_PATH=… open -g`），`--tag` 并行构建照样各用各的 socket。 |
| `scripts/check-bundle-home-paths.sh`（新增） | 检查产物 `Info.plist` 里有没有任何 `/Users/` 绝对路径：有就打印命中行并退出 1。`reloads.sh` 改完 plist 立刻调它，构建期就把规则守住。 |
| `.github/workflows/build.yml` | 构建完、打包前再加一步对最终产物跑同一个检查（CI 日志里同时打印 `LSEnvironment` 的键值，作为发布证据）。 |
| `scripts/install-release.sh` | 不参与改写（见下），只加一条提示：装到本机的包如果 `Info.plist` 里带 `/Users/...`，说明是 #46 修复之前的旧 Release，打印警告提醒（不阻断安装）。 |
| `DEVELOPMENT.md` / `README.md` / `README_cn.md` / `PATCHES.md` | 同步「socket 位置不在构建期写死、改用 app 默认路径」的口径与代价。 |

### 为什么选方向①，不选「CI 不注入」或「安装脚本改写」

- **方向②（只让 CI 不注入）**同样可行，但两条构建路径会分叉：本机构建的产物仍然带着构建者的 home，一旦这个产物被装到别的机器（或另一个账号）上，同一个 bug 照样复现。#46 的病灶是「构建期把机器相关的值烤进产物」，不是「CI 特有问题」，所以按病灶本身修——所有入口统一不注入。
- **方向③（安装脚本改写 plist）**不可靠：`Info.plist` 在 ad-hoc 签名的封签范围内，改写就得重新签名；而且走 Sparkle 的应用内更新**不经过**安装脚本，用户装到的又是未改写的产物——同一个 app 会因升级路径不同而有两种 socket 行为。`install-release.sh` 还支持「只下载这一个脚本、不 clone 仓库」的用法，不适合再给它加改写职责。
- **不改 Swift**：默认路径逻辑（`SocketControlSettings` / `SocketPathMarkerFiles` / `CmuxStateDirectory`）本来就是对的——它按 `FileManager.homeDirectoryForCurrentUser` 解析、根本不受 `$HOME` 影响。需要改的只是「我们把一个构建期常量塞给它」这件事，所以一行 Swift 都不用动，也就不会碰到 #43 正在改的 socket 启动流程与访问策略。

### 默认路径在所有身份下都可靠（issue 列的待确认项）

读代码确认（`Packages/macOS/CmuxSettings/Sources/CmuxSettings/SocketControl/`）：

1. `SocketPathMarkerFiles.variant()` 只把上游那几个身份（`com.cmuxterm.app` / `.nightly` / `.rc` / `.staging` / `.debug`）映射到各自通道；`com.xhqing.cmux` 与 `com.xhqing.cmux.<tag>` 都落进 `.stable`。
2. `.stable` 的默认路径是 `resolvedStableDefaultSocketPath()` → `CmuxStateDirectory`（`<home>/.local/state/cmux/cmux.sock`），home 由 `FileManager.homeDirectoryForCurrentUser`（getpwuid）给出，**不读 `$HOME`**；主路径被别人占用 / 不可访问时回退到同目录的 `cmux-<uid>.sock`，所以多账号机器也不会互相踩。
3. CLI 侧（`CLI/CLISocketPathResolver.swift`）第一顺位候选就是同一个 `~/.local/state/cmux/cmux.sock`，其次才是 marker 文件与 `/tmp` 别名——app 用默认路径时，CLI 不需要任何额外配置就能找到它。
4. 这条路在 TCC 上也是安全的：`CmuxStateDirectory` 的注释解释了为什么必须离开 `Application Support`。

### 代价（诚实记录）

分叉版与官方版因此共用同一个默认 socket 路径。本机只装本分叉，日常没有影响；万一两者并存，只有一个能占住它——需要并存时用 `CMUX_SOCKET_PATH` 给其中一个换路径（`CMUX_ALLOW_SOCKET_OVERRIDE=1` 仍在产物里，override 依然生效）。想换成「分叉专属且可移植」的固定路径（如 `/tmp/cmux-xhqing.sock`）是另一条路，但会牺牲多账号安全与 app 自己的路径策略，本次不取。

### 验证

- 用假 `xcodebuild`（只负责把产物放到 `-derivedDataPath` 下）实跑了 `scripts/reloads.sh` 的三条路径：
  - 默认身份：产物 `LSEnvironment` 只剩 `CMUX_BUNDLE_ID = com.xhqing.cmux` 与 `CMUX_ALLOW_SOCKET_OVERRIDE = 1`，脚本内置的检查通过；假 app 记录的启动环境仍是 `CMUX_SOCKET_PATH=/Users/<构建者>/Library/Application Support/cmux/cmux-xhqing.sock`（本机行为不变）。
  - `--tag feature-xyz`：产物 `LSEnvironment` 同样干净，启动环境为 `cmux-feature-xyz.sock`（并行构建仍互不干扰）。
  - 「增量构建没重写 plist」场景（预先把上一版烤进去的 `/Users/runner/...` 放回产物，用 `SHIM_KEEP_PLIST=1` 模拟）：检查脚本先报错（退出 1），`reloads.sh` 跑完后两个键被删掉、检查通过（退出 0）。
- 手工对照：同一份旧式 plist（`/Users/runner/...`）直接喂给检查脚本 → 退出 1 并打印命中行；干净 plist（XML 与 binary 两种格式都试）→ 退出 0。
- `bash -n` 过了 `reloads.sh` / `install-release.sh` / 新脚本；`build.yml` 用 Ruby YAML 解析器校验通过。
- CI 侧的实际断言在 `build-macos` 里（`校验产物不含构建机 home 路径` 步骤）；PR 门禁 `checks` 没有改动（job 名与步骤都不变）。真正的 Release 产物验证要等下一次 tag 构建——本机是 Intel macOS 12 + CommandLineTools，跑不了完整构建。

---

## P10 — 后台忙碌时的按键尖峰：检查点导出不再在主线程格式化整段 scrollback

**状态**：已实现

### 要解决的问题

Issue #45：`.12` 版本采到 584 个按键，其中 4 例 ≥ 50 ms、2 例 ≥ 100 ms。开头的 66.30 / 115.71 ms 是冷启动首键（Issue #44），中间稳定期 p50 6~8 ms，**结尾后台忙碌时另有 53.70 ms / 101.41 ms 两例**。预期是后台工作（Git 探测、自动保存、标题刷新、大量 shell 输出）不该让按键处理延迟超过 ~30 ms。

### 根因（读代码确认）

滚动回写检查点（`Sources/SessionScrollbackCheckpoint.swift`）会把有输出的终端回写成 crash-safe 文件，其中「主线程那一半」是 `TerminalScrollbackCheckpointExport.begin` —— 它调用 Ghostty 的 `write_screen_file:copy,vt`，**格式化该终端的整段历史**；4000 行 / 40 万字符的上限是在导出之后、由非主线程读临时文件时才截断的，主线程已经付掉了整段格式化的时间。三点让它专打输入路径：

1. 只有 `hasPendingOutput` 的终端才排 capture，所以它天然只在用户跑构建、日志在流的时候触发；
2. `typingQuietPeriod = 5` 是「导出开始前」的一次性检查，挡不住「导出跑到一半用户重新开始敲键」；
3. `mainThreadCaptureBudget = 50 ms` + 超预算退避 `slowCaptureBackoff = 600 s`，正好解释「整场只有两例、且相隔很久」。

对照：quit / 快照路径的 `readTerminalTextFromVTExportForSnapshot`（`Sources/TerminalController.swift`）早就改用 Ghostty 的有界格式化，注释写明「不要格式化了整段再丢掉」。只有检查点这条路径没跟上。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/AppDelegate+SessionScrollbackCheckpoint.swift` | `TerminalScrollbackCheckpointExport.begin` 先走 `readBoundedScreenTailVT(maxRows: lineLimit, maxBytes: 400_000 * 4)`；运行时不支持时才回退原来的 `write_screen_file:copy,vt` 临时文件路径 |
| `Sources/GhosttyTitleUpdateIngress.swift` | `KeyLatencyProbe` 新增 `recordActivity(_:startedAt:detail:)`（同一个日志写 span 行）与 `KeyLatencyMainTurnMonitor`（探针开启时才安装的 runloop 观察者，主线程单回合 ≥ 20 ms 记一行 `mainTurn`） |
| `Sources/SessionScrollbackCheckpoint.swift` | 每次导出记一行 `scrollbackExport`（超 50 ms 预算时带 `overBudget=1`） |
| `Sources/SessionAutosaveCoordinator.swift` | 每个 autosave tick 记一行 `sessionAutosave` |
| `Sources/AppDelegate.swift` | `didFinishLaunching` 安装主线程回合监视器（探针未开启时立即返回） |
| `scripts/analyze-key-latency.py` | 新增：把尖峰与重叠 span 对起来，并对没有 span 覆盖的尖峰给出「去抓 sample / spindump」的提示 |
| `scripts/check-latency-guardrails.py` | 新增一组守卫：检查点导出必须走有界格式化 |

### 保留的行为（没被削弱）

- 每次检查点仍最多 3 个导出、一次 main-queue turn 只做一个、超预算退避 600 s、要求 5 s 打字静默；
- 导出内容仍是「最新 ~4000 行 VT 文本」，与 quit 快照同口径（行数语义由 Ghostty 的 bounded formatter 保证）；
- 运行时不支持 bounded 请求时行为与改动前完全一致（走原来的临时文件路径）；
- 探针关闭时全部新增代码只剩一次静态 bool 判断。

### 已知取舍

- `maxRows` 是「物理行」上限，与原先「导出后按逻辑行截断」在折行文本上可能差几行；与 quit 快照路径的差异一致，属于既有口径。
- 本机（Intel macOS 12 + 仅 CommandLineTools）跑不了 GUI 与完整编译，性能结论要等用户装新版后用探针实测；代码正确性由 PR 门禁与 `build-macos` 兜底。
- 检查点导出的主线程成本现在有界，但「导出撞上刚按下的键」这个窗口本身还在（5 s 静默期是开始前的检查）；要等实机日志证明 20 ms 以内就不再构成尖峰。

### 验证

- `swiftc -parse` 跑过改动的 4 个 Swift 文件与 `AppDelegate.swift`（后者需把 3 处 `nonisolated(unsafe)` 临时降级才能被 Swift 5.7 解析，属本机工具链限制，不是改动引入）；
- `python3 scripts/check-latency-guardrails.py` 15 组全 PASS（含新增的一组）；
- `python3 scripts/analyze-key-latency.py --self-test` 通过；用合成日志跑过「有 span 覆盖 / 无 span 覆盖」两条分支的输出；
- 实机验收口径（指标 + 阈值）见 LATENCY.md 的「Issue #45」一节。

---

## P11 — 首个按键不再为键盘布局 / 输入源的冷加载付费（Issue #44）

**状态**：已实现（功能分支 `fix/first-keystroke-latency`）

### 要解决的问题

`KeyLatencyProbe` 在 `.12` 上实测（584 键 / 235.8 秒）：终端刚拿到焦点后的第 1 个可打印键 66.30 ms、第 2 个 115.71 ms、第 3 个起 11.42 ms，稳定态 p50 6~8 ms——第一个键比稳定态慢一个数量级，而这正是用户最容易注意到的时刻。

### 根因（读代码 + 冷启动实测，不是推测）

1. **探针口径**：`KeyLatencyProbe.record(event:phase:"keyDown")` 只在 `keyDown` 入口打点，`delayMs` 是「系统事件时间戳 → 进入 `keyDown`」。所以一个键的处理器慢，表现出来是**下一个键**的 `delayMs` 变大（主线程被占着）。
2. **按键路径上的进程级一次性开销**：`Sources/KeyboardLayout.swift` 的 `id` / `character(forKeyCode:)` / `isDeadKey` 每次都先 `TISCopyCurrentKeyboardInputSource()`，再用 `UCKeyTranslate(..., UInt32(LMGetKbdType()), ...)`。这两步在进程内第一次调用时贵：macmini（Intel / macOS 12.4）冷启动实测 `TISCopyCurrentKeyboardInputSource()` 30 ~ 45 ms、`LMGetKbdType()` 19.3 ms，之后都是 0.00 ms；AppKit 自己的 `NSEvent.characters(byApplyingModifiers:)` 与它们共用同一份缓存（冷 30.9 ms，先预热 TIS 之后 0.00 ms）。
3. **默认安装不会在启动时碰到它们**：`systemWideHotkey.enabled` 默认 `false`，`KeyboardShortcutSettings.refreshRegistration()` 在热键未启用时直接 `unregisterHotKey()` 返回；菜单快捷键用存下来的字符串（`StoredShortcut.menuItemKeyEquivalent`），不查布局。所以这份「冷」一直留到第一个按键——`keyDown` 里紧接着探针点的 `KeyboardLayout.id` 就是第一个付费点。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/KeyboardLayout.swift` | 新增 `warmCaches()`：把 `TISCopyCurrentKeyboardInputSource()` / `TISCopyCurrentASCIICapableKeyboardInputSource()` / `LMGetKbdType()` / 几个 `UCKeyTranslate` 路径各跑一次；新增 `scheduleCacheWarmup(delay:)`：每进程最多调度一次，延后执行。 |
| `Sources/GhosttyTerminalView.swift` | `runtimeSurfaceDidBecomeReady()` 里调用 `KeyboardLayout.scheduleCacheWarmup()`（surface 就绪 = 面板马上能接键盘，但用户还要几百毫秒才会敲）；`keyDown` 增加 release 侧分段计时（`layoutIdMs` / `interpretMs` / 总时长），默认关闭。 |
| `Sources/GhosttyTitleUpdateIngress.swift` | `KeyLatencyProbe` 增加 `recordPhases` / `recordCost` 与共享的 `enqueue`，日志格式保持 `<unixTime> <phase> <delayMs> <keyCode> <isRepeat> [k=v...]`。 |
| `Sources/AppDelegate.swift` | `cmux_performKeyEquivalent(with:)` 入口记一条 `keyEquivalent` 阶段，用来区分「进入我们的代码之前就排队了」与「key-equivalent 路由慢」。 |
| `scripts/analyze-key-latency.py` | 认识新加的三种探针行：`keyEquivalent` / `keyDown.end` / `warmKeyboardLayout` 列成 `routing:` / `handler:` / `warm-up:` 三段，不计入 `keys:` 统计、也不再被误当成后台 span；`--self-test` 覆盖这三种行。 |

### 保留的行为（没被削弱）

- **预热是纯读的**：只调 `TIS*` / `LMGetKbdType` / `UCKeyTranslate`，**不构造、不解释任何 `NSEvent`**。刻意不预热文本输入上下文 / 输入法：那只能靠合成事件走 `interpretKeyEvents`，而它会走 `insertText`——在终端里等于真的把字符打进 shell，还可能让输入法进入组合状态。
- 预热只跑一次（`didScheduleCacheWarmup` 守卫），已热时再跑也是 0.00 ms；延后 0.25 s 是为了不叠在 surface 创建与第一帧上。
- 输入延迟守卫（打字静默期、Git 探测限流、标题合并、预测回显等）原样保留，`scripts/check-latency-guardrails.py` 照旧全绿。

### 已知取舍 / 边界

- **不承诺「首键 < 20 ms」**：这次只搬走「TIS + LMGetKbdType」这一块（实测 30 ~ 50 ms）。剩余部分由新加的探针口径归因：`interpretMs` 大 = 首次 `interpretKeyEvents` 激活输入法（CJK 输入法可能远高于本机测到的 7~10 ms）；`total` 小但 `delayMs` 仍大 = 启动期主线程忙碌（属 #45 / 启动耗时，不在按键路径上）。
- 本机数字来自 macmini（Intel / macOS 12.4），用户机器是 Apple Silicon / 新系统，绝对值会不同；「第一次贵、之后接近 0」来自系统缓存设计，不随机器变化。

### 验证

- `swiftc -parse -enable-bare-slash-regex Sources/KeyboardLayout.swift Sources/GhosttyTitleUpdateIngress.swift` 通过；`keyDown` 里新加的分段计时用等价结构的临时文件做过 `swiftc -typecheck`（本机 Swift 5.7 无法整文件解析 `nonisolated(unsafe)` 的既有语法）；完整编译由 `build-macos` 兜底。
- `python3 scripts/check-latency-guardrails.py`、`python3 scripts/generate-cmux-config-schema.py --check`、`./scripts/lint-pbxproj-test-wiring.sh` 三项门禁本机全绿。
- **行为验证由用户在本机装新版后跑探针完成**：`defaults write com.xhqing.cmux cmuxKeyLatencyProbe -bool true` → 冷启动 → 连敲 10 个以上可打印键 → 看 `~/.local/state/cmux/key-latency.log`。验收看「第 1、2 键合计」（应从约 182 ms 降到 130 ~ 150 ms 量级）、`keyDown.end` 的 `layoutIdMs` 应变成亚毫秒、`warmKeyboardLayout` 应只有一行。详见 [LATENCY.md](LATENCY.md) 的 Issue #44 一节。


---

## P12 — 控制 socket 启动链路在 Release 下可诊断（Issue #43 的后半段）

**状态**：已实现

### 要解决的问题

Issue #43 的现象是「装在 `/Applications` 的 `com.xhqing.cmux` 永远不会创建控制 socket」。根因（发布包的 `Info.plist` 里烤进了构建机的 home）已经由 **P9 / #46** 修掉，但这次排查的代价说明另一半问题同样要修：

- `SocketControlServer.start()` 的失败路径只有两处：`print(...)` 到 stderr（LaunchServices 启动的 app 没人看得到）和经 `SocketControlServerEvents.failure` 发往 Sentry 的 breadcrumb；本自建版没有 DSN，`SentrySDK.isEnabled == false` 时 `sentryBreadcrumb` / `sentryCaptureError` 全是空操作。
- 文件启动日志 `StartupBreadcrumbLog` 只对 nightly / rc / debug 身份开启，`com.xhqing.cmux` 与 `com.cmuxterm.app` 都关着。
- 结果：监听器在 bind 之前就失败（stage `create_lock_directory`、errno `EACCES`），用户机器上**一点痕迹都不留**；当时只能把发布 zip 的 `Info.plist` 抠出来才看到真实原因。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/App/StartupBreadcrumbLog.swift` | ① `isEnabled` 抽成可测纯函数 `isEnabled(bundleIdentifier:environment:)`，`com.xhqing.cmux`（含带 tag 变体）也开启文件日志（`~/Library/Logs/cmux/startup-com.xhqing.cmux.log`），`CMUX_DISABLE_STARTUP_BREADCRUMBS=1` / `CMUX_STARTUP_BREADCRUMBS=1` 覆盖规则不变；② 新增 `SocketStartupLog`：把监听器生命周期写进启动日志，失败另走 `os.Logger`（subsystem `com.cmuxterm.app`、category `ControlSocket`）打 error，附 stage / errno 文本 / hint；③ `socketDirectoryStatus(path:)` 给出 socket 目录状态（`missing` / `writable` / `read_only` / `not_a_directory` / `not_absolute`），目录不存在时 hint 直接点明「`CMUX_SOCKET_PATH` 可能在别的机器上烘焙过」。 |
| `Sources/TerminalController+SocketServerEvents.swift` | `breadcrumb`（只转 `socket.listener.*`，避免每个连接的客户端级 breadcrumb 淹没启动日志）、`failure`、`listenerDidStart` 三个 seam 同时写 `SocketStartupLog`；Sentry 行为完全不变（有 DSN 时照旧上报）。 |
| `Sources/AppDelegate+SocketConfiguration.swift` | 两条启动路径（`startSocketListenerIfEnabled` / `ensureSocketListenerIfEnabled`）各记一条 start attempt（mode / path / source / socket 目录状态；不健康时带 `health.failureSignals`）；访问模式为 `off` 时记 `socket.listener.disabled`（带用户配置的模式值）。 |
| `cmuxTests/SocketConfigurationLifecycleTests.swift` | 新增四个用例：本仓库身份开启启动日志、上游 stable 保持关闭、显式环境开关生效、socket 目录状态识别（`writable` / `missing` / `not_absolute`）。 |
| `DEVELOPMENT.md` / `CHANGELOG.md` | 写清「socket 起不来时怎么查」：启动日志里找 `socket.listener.didStart` / `startAttempt` / `failed`，统一日志用 `log show --predicate 'subsystem == "com.cmuxterm.app" AND category == "ControlSocket"'`。 |

### 边界（刻意不做的部分）

- **不改监听器的路径/回退策略**：P9 已经把「构建期写死路径」这个病灶从源头去掉；再给「路径不可用」加一层静默 fallback，会把「配置错了」伪装成「看起来能用」，并且自定义路径失去身份隔离后会和官方 app 抢同一个 socket。诊断信息足够让人一眼看出问题即可。
- **不给客户端级 breadcrumb 加文件写入**：那类事件按连接重复，写盘会和真实流量成正比；只留 `socket.listener.*`。
- **不动 Sentry 接线**：`sentryBreadcrumb` / `sentryCaptureError` 的调用与去重闸门（`SocketListenerFailureCaptureGate`）原样保留，新链路只是并列的本地出口。

### 验证

- `swiftc -parse` 通过（`Sources/App/StartupBreadcrumbLog.swift`、`Sources/AppDelegate+SocketConfiguration.swift`、`Sources/TerminalController+SocketServerEvents.swift`；`cmuxTests` 那个文件含 Swift Testing 宏，本机 Swift 5.7 解析不了既有内容，未作为判据）。
- `./scripts/lint-pbxproj-test-wiring.sh`、`python3 scripts/generate-cmux-config-schema.py --check`、`python3 scripts/check-latency-guardrails.py` 本机全绿；完整编译与测试执行由 PR 门禁 `checks`（macos-26）与 `build-macos` 兜底。
- 真机验收（装下一版后）：`~/Library/Logs/cmux/startup-com.xhqing.cmux.log` 里应出现 `socket.listener.startAttempt` 与 `socket.listener.didStart`（路径 `~/.local/state/cmux/cmux.sock`）；若监听器再失败，同一条日志链路会留下 `socket.listener.failed` 的 stage / errno / hint，不用再靠拆发布包取证。

---

## P13 — 内置 GitHub Dark Default 默认外观 + 打包完整主题库（Issue #71）

**状态**：已实现

### 要解决的问题

- #70 把 cmux 配置与 Ghostty 彻底解耦后，默认外观仍靠 `cmuxDefaultFallbackConfigContents()` 里硬编码的「Apple System Colors」风格调色板（亮 / 暗各一套），而 bundle 里没有主题库——`theme = <name>` 能否解析完全取决于机器上有没有装 Ghostty。换设备 / 干净环境下 cmux 开箱没有确定的外观，也不带任何主题。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Packages/macOS/CmuxTerminalCore/Sources/CmuxTerminalCore/Config/GhosttyConfig.swift` | ① `cmuxDefaultLightThemeName` / `cmuxDefaultDarkThemeName` 都改为 `"GitHub Dark Default"`，让「bundle 里有主题文件」与「无主题文件」两条路径得到同一结果；② `cmuxDefaultFallbackConfigContents()` 不再分亮 / 暗，固定返回 GitHub Dark Default 全套配色（palette 0–15、background `#0d1117`、foreground `#e6edf3`、cursor `#2f81f7` / `#6fc1ff`、selection `#e6edf3` / `#0d1117`，与 bundle 里的 `GitHub Dark Default` 主题文件逐字一致）；③ `shouldApplyManagedDefaultAppearance` 不再受 `adaptiveDefaultTheme` 开关门控——默认外观在用户没有写 theme / 终端颜色时**始终**应用，`adaptiveDefaultThemeEnabled` 参数保留但只作源码兼容、不再参与决策；④ `themeSearchPaths` 的搜索顺序改成「用户目录 `~/.config/cmux/themes/<name>` → bundle 内主题库 → 硬编码兜底」，同名主题以用户文件为准。 |
| `Sources/GhosttyTerminalView.swift` | `loadRealUserGhosttyConfig` 与 `GhosttyApp.shouldApplyManagedDefaultAppearance` 同步解耦：注入 managed 默认外观只取决于「用户配置里有没有 theme / 终端颜色」，不再读 `TerminalAdaptiveDefaultThemeSettings.isEnabled`。 |
| `Sources/TerminalAdaptiveDefaultThemeSettings.swift` | 「Adapt Default Theme to Appearance」设置项保留（UI 与通知原样），但 `loadForCmux` 不再把它传给 `GhosttyConfig.load`；注释写明该设置自 #71 起不再影响行为。 |
| `Packages/macOS/CmuxSettings/Sources/CmuxSettings/Keys/TerminalCatalogSection.swift` | `terminal.adaptiveDefaultTheme` 默认值 `true` → `false`，注释注明「默认主题不再区分亮 / 暗、该设置已无效果」。 |
| `schemas/config/cmux.schema.json` + `CmuxConfigSchema.generated.swift` | 同步 `default: false` 与描述（「Kept for compatibility…no longer differs between light and dark appearance」）。 |
| `Resources/Localizable.xcstrings` / `ThemesSection.swift` / `CuratedSettingEntry+Default.swift` | 设置行副标题（9 种语言）改为「默认主题在浅色与深色外观下相同，此设置不再生效」。 |
| `Packages/macOS/CmuxFoundation/Sources/CmuxFoundation/TerminalThemes/GhosttyThemeDirectories.swift` | `urls` 顺序改为用户目录在前、bundle 主题库在后（与 `themeSearchPaths` 同一套顺序）；`GhosttyThemeCatalog` 的「先出现者胜」去重因此让用户同名主题覆盖内置。 |
| `Packages/macOS/CmuxTerminalCore/Sources/CmuxTerminalCore/Config/GhosttyConfig.swift`（续） | 新增 `isConditionalThemeValue(_:)` 与 `userThemeFileURL(forThemeName:environment:)`：后者在用户主题目录里按 `themeNameCandidates` 找可读文件，供引擎侧解析桥接用。 |
| `Packages/macOS/CmuxTerminalCore/Sources/CmuxTerminalCore/ConfigDiscovery/GhosttyConfigDiscovery.swift` | **引擎侧主题解析桥接**（验收第 5 条的关键）：vendored ghostty 引擎只搜 `~/.config/ghostty/themes` + `GHOSTTY_RESOURCES_DIR` 下的主题库，**不认识** `~/.config/cmux/themes`。`conditionalThemeOverrideConfigContents` 现在对「最后的 theme 指令」解析出的主题名（普通名与 light:/dark: 语法都覆盖）：用户主题目录命中 → 注入 `theme = <绝对路径>`（引擎直接读文件，用户文件覆盖内置同名主题）；绝对路径原值 → 不注入；未命中 → 条件语法照旧注入名字（#3459 修复），普通名不注入（引擎经 `GHOSTTY_RESOURCES_DIR` 能直接找到 bundle 库）。新增 `environment` 参数供测试固定 home。 |
| `Sources/GhosttyTerminalView.swift`（续） | `GhosttyApp.conditionalThemeOverrideConfigContents` 转发新加的 `environment` 参数；引擎加载链不变（注入发生在 `ghostty_config_load_recursive_files` 之后、`loadCmuxDefaultAppearanceConfig` 的兜底断言之前）。 |
| `cmux.xcodeproj/project.pbxproj` | 加 **folder reference** `ghostty-themes`（蓝色文件夹，`path = ghostty/themes`）挂进 Resources 组与主 app 的 Copy Bundle Resources——一次引用整个目录，不在工程里逐个列 463 个文件；Xcode 每次构建自动把 `Resources/ghostty/themes` 原样拷进 `cmux.app/Contents/Resources/ghostty/themes`。 |
| `.github/workflows/build.yml` | 打包前新增校验 step「校验 bundle 主题库完整」：bundle 内主题文件数量必须等于仓库 `Resources/ghostty/themes`，且逐文件 diff 一致；防止上游同步或工程改动让 bundle 主题库悄悄漂移。 |
| `Resources/ghostty/README.md` | 主题库来源说明（上游 cmux tag + 463 个文件 + 重新导入策略），放在 `ghostty/` 下而不是 `themes/` 内——`themes/` 里的任何普通文件都会被 `cmux themes` 当成主题列出来。 |
| `THIRD_PARTY_LICENSES.md` | 补一条「Ghostty Theme Library」：来源为上游 cmux v0.65.2.2 的 `Resources/ghostty/themes`（上游 PR #1314 引入），Ghostty 主题包为 MIT，与 GPL-3.0-or-later 兼容。 |

### 主题库来源（实测记录）

- 主题文件**不是这次新拉的**：基线 `ef4b8cf`（上游 release tag `v0.65.2.2`，commit `12023d89`）自带 `Resources/ghostty/themes` 共 **463 个文件**，由上游 commit `01a4797a`（「Bundle Ghostty themes in cmux」，PR #1314，2026-03-13）引入；本次已抽样 diff 验证与上游 v0.65.2.2 逐字节一致。缺的只是「打包进 bundle」这一步（上游工程里有，本仓库的工程引用随基线裁剪丢失，由本次 folder reference 补回）。
- 任务单里「ghostty 子模块 cb1ef70 的 themes 目录」这个出处不成立：实测该 commit 的树里没有 `themes/` 目录（ghostty-org/ghostty 的 main / v1.0.0 / v1.2.0 / v1.3.0 树也都没有）。主题包的源头是 ghostty 官方主题集（MIT，其数据源自 MIT 的 `mbadolato/iTerm2-Color-Schemes`）。文档按实测写成「上游 cmux v0.65.2.2」。

### 边界（刻意不做的部分）

- **CLI diff viewer 的默认外观不动**（`CLI/cmux_open.swift` 的 `diffViewerDefaultThemeConfigContents` 仍是亮 / 暗两套硬编码）：Issue #71 的验收范围是终端配色，diff 面板不在其中。
- **`terminal.adaptiveDefaultTheme` 的设置项与 UI 保留**，只是不再影响行为；这是 issue 的明确要求（「保留代码与设置项，默认值改为 false」），不是半途而废。
- **PR 门禁 `checks` 不改**：folder reference 的打包正确性由 `build-macos` 的新校验 step 兜底，不让轻量门禁去跑 bundle 打包。

### 验证

- `./scripts/lint-pbxproj-test-wiring.sh`、`python3 scripts/generate-cmux-config-schema.py --check`、`python3 scripts/check-latency-guardrails.py` 本机全绿。
- 本机（Intel macOS 12 / Swift 5.7）`swiftc -parse` 对本次改动的全部源码文件通过；`GhosttyConfig.swift` 与 `GhosttyTerminalView.swift` 因**既存**的 Swift 6 `nonisolated(unsafe)` 语法被 Swift 5.7 误报（改动前后都存在），Swift 6 语法正确性由 PR 门禁 `checks`（macos-26）与 `build-macos` 兜底。
- 测试更新：`GhosttyConfigManagedDefaultAppearanceTests`（开关不再门控注入、两外观同色、新增 fallback == bundle 主题文件逐字对比与 fallback 即 GitHub Dark Default 两个防漂移用例）、`GhosttyConfigAdaptiveAppearanceRegressionTests`（亮 / 暗同色断言）、`GhosttyConfigThemeParityTests`（noConfig / nonAppearanceSetting fixture 改为 GitHub Dark Default 单套快照、changesWithAppearance 改 false）、`GhosttyConfigDiscoveryThemeOverrideTests`（新增用户目录命中注入绝对路径两个用例）、`GhosttyThemeColorsTests.ordersDirectories`（用户目录在前）、`SettingCatalogTests`（adaptiveDefaultTheme 默认值断言翻转为 false）、`cmuxTests/GhosttyConfigTests`（无效 UTF-8 候选跳过、用户目录覆盖注入绝对路径、fresh-install 预览断言改为 `#0D1117`；conditional override 系列固定 home 防 flake）。
- 真机验收（装下一版后，见 `DEVELOPMENT.md` 第三节与 Issue #71 的 7 条清单）。

---

## P14 — Markdown 面板跟随磁盘更新：dirty 时给可见提示，不再吞掉 watcher 事件（Issue #94）

**状态**：已实现

### 要解决的问题

Markdown 面板（预览 / 就地编辑 / TextEdit）里打开的文件被外部替换后（`git checkout` 的 `unlink + create`、编辑器的原子保存），内容停在旧版本：自动刷新不动、工具栏 Refresh 点了没反应，只有关掉标签重开才正常。

根因不在 `FileWatcher`（`CmuxFoundation`，kqueue + 祖先目录重挂）：用独立 `swiftc` 探针直接驱动它，`unlink + create`、`rename`、原地写入各产生一次事件，多轮替换后仍正常重挂。问题在 `MarkdownPanel` 的重载决策层，两处缺陷叠加：

1. **dirty 时静默拦截**：`applyLoadedResult` 的 `if !replacingDirtyContent && isDirty` 分支只更新 `originalTextContent` / `isDirty`，既不更新 `content`，也没有任何可见反馈——自动刷新与手动 Refresh 都表现为「什么都没发生」。
2. **观察指纹被提前推进**：`lastObservedFileState = postReadFileState` 写在 dirty 判断**之前**、无条件执行。一次被拦下的 reload 已经把指纹推到最新磁盘状态，此后 `FileContentChangeObservingPanel.handleObservedFileChange()` 里的 `guard state != lastObservedFileState` 再也过不去，watcher 事件全被吞掉，面板被钉死在旧内容。

另外自动刷新只有 watcher 一条链路：面板长时间不可见、或系统睡眠唤醒后事件丢失，就没有任何兜底。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/Panels/MarkdownPanel.swift` | ① 新增 `@Published private(set) var hasPendingExternalChange`；② 新增 `acceptPendingExternalContent()`（显式 `loadFileContent(replacingDirtyContent: true)`）；③ `applyLoadedResult` 重排为「只有真正采纳磁盘状态的结果才推进 `lastObservedFileState`」——dirty 分支保留旧指纹并置 `hasPendingExternalChange = (textContent != newContent)`，成功应用与 `.unavailable` 分支推进指纹并清 pending（只读失败且仍 dirty 的分支同样不推进）；④ 新增 `reconcileExternalFileState()` 作兜底；⑤ `updateTextContent` 在 `!isDirty` 时清 pending（本地内容已回到磁盘版本）。 |
| `Sources/Panels/MarkdownPanelView.swift` | markdown 内容顶部加一条提示条（说明文案 +「载入磁盘版本」按钮 → `acceptPendingExternalContent()`）；`isVisibleInUI` 由 false 变 true 时调一次 `reconcileExternalFileState()`。 |
| `Resources/Localizable.xcstrings` | 新增 `markdown.externalChange.message` / `markdown.externalChange.loadDiskVersion` 两条（10 种语言，`extractionState: manual`）。 |

### 逻辑边界（刻意这么做）

- **兜底不推进指纹**：`reconcileExternalFileState()` 自己只比较，不写 `lastObservedFileState`。dirty 时直接置 pending 返回——如果它先推进指纹，等于把 #94 的缺陷原样复制到兜底入口（指纹 == 磁盘状态 → 后续 watcher 事件全被吞）。pending 的比较不在这里做（那要再读一次磁盘），「状态与面板基准不同」已经足够触发提示。
- **`acceptPendingExternalContent()` 不在入口清 pending**：清了之后若这次 load 被 superseded（`loadGeneration` 不匹配）而后续没有新的 load 重算，提示就凭空消失。pending 由 `applyLoadedResult` 在真正采纳磁盘版本时清。
- **不引入轮询**：兜底只挂在「面板重新可见」这个已有生命周期事件上。
- **不改 dirty 语义**：未保存编辑仍然不会被静默丢弃，只是把「被挡住」变成可见、可操作。

### 上游 rebase 冲突点

`MarkdownPanel.applyLoadedResult` 的指纹推进位置（上游随时可能重写这块决策逻辑）、`MarkdownPanelView.markdownBody` 的结构（本仓库改成了 `VStack { banner; ZStack { … } }`）。rebase 后必须重新保证两条：被 dirty 拦下的 reload **不推进** `lastObservedFileState`，并且有可见反馈。

### 验证

- `swiftc -parse -enable-bare-slash-regex` 对两个改动文件通过；`./scripts/lint-pbxproj-test-wiring.sh`、`python3 scripts/generate-cmux-config-schema.py --check`、`python3 scripts/check-latency-guardrails.py`、`python3 scripts/lint-xcstrings.py`、`python3 scripts/localization_defaults.py` 本机全绿（`localization_catalog.py check` 仍是既有的 6 条 `markdown.web.mathRenderFailed` 缺 locale，与本次无关）。
- 回归网：`Packages/macOS/CmuxFoundation/Tests/CmuxFoundationTests/FileWatch/FileWatcherTests.swift` 的两个新用例（git 风格替换、多轮替换）覆盖 watcher 本身；`cmuxTests/MarkdownPanelTests.swift` 的三条用例（dirty 时 pending、载入磁盘版本后内容与状态、被拦下的 reload 不推进指纹）锁死本次修复的语义。**app target 测试不在 PR 门禁里跑**，只能在 `build-macos` 的 `xcodebuild test` 或 Xcode 里验证。
- 真机验收：开一个 Markdown 面板 → 外部改文件 → 预览跟随更新；在 TextEdit 里改字不保存 → 外部再改 → 出现提示条 → 点「载入磁盘版本」→ 显示磁盘内容且 `isDirty` 归位。

---

## P15 — 浏览器第四档主题「Force Dark」：内置 Dark Reader 4.9.135（Issue #109）

**状态**：已实现

### 要解决的问题

现有「Browser Theme」（`browser.theme` / 工具栏月亮按钮）只把 `WKWebView.appearance` 设成 `darkAqua`，网页收到 `prefers-color-scheme: dark` 后是否变暗完全由站点自己的 CSS 决定。站点自身不支持深色时，选 Dark 不会有任何视觉变化（实测 `business.facebook.com/business/loginpage/`：`matchMedia` 已经是 dark，但 `<body>` 背景固定 `rgb(233, 235, 238)`、根节点没有 `.__fb-dark-mode`）。用户日常在 Chrome 用 Dark Reader 解决这类站点，希望 cmux 内置同等能力。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Packages/macOS/CmuxBrowser/Sources/CmuxBrowser/Resources/ForceDark/darkreader.js`、`LICENSE` | 原样 vendor npm `darkreader` 4.9.135 的独立 API 构建（MIT，见 `THIRD_PARTY_LICENSES.md`），与 `BrowserDesignModeRuntime.js` 同一种资源打包方式。 |
| `Packages/macOS/CmuxBrowser/.../ForceDark/BrowserForceDarkPolicy.swift` | 新增策略值类型：`isEnabled` + `excludedHosts`；`shouldApply(to:)` 只放行 `http` / `https` 且有 host 的页面；`normalizeHost(_:)` 归一化大小写 / scheme / userinfo / 端口 / 路径 / 末尾点；`isExcluded(host:in:)` 精确匹配或子域匹配（`host == entry \|\| host.hasSuffix(".\(entry)")`）。 |
| `.../ForceDark/BrowserForceDarkSettings.swift` | 例外列表存 `UserDefaults` 的 `browserForceDarkExcludedHosts`（`[String]`，写入前归一化去重），读写入口 `excludedHosts` / `setExcludedHosts` / `isHostExcluded` / `setHostExcluded`；列表变化时发 `browserForceDarkExcludedHostsDidChange` 通知。 |
| `.../ForceDark/BrowserForceDarkRuntime.swift` | 读取 vendored 引擎（资源缺失时 `librarySource` 为 nil），拼出 `bootstrapSource(policy:url:)`：先按当前 URL 判策略，再在 JS 里按 `location` 复核 scheme / host / 例外（防止脚本跨导航残留），用 CommonJS 影子模块加载 UMD 引擎（避免页面上的 AMD `define` 把引擎吞掉），`DarkReader.enable({brightness:100,contrast:100,sepia:0})`、`__cmuxForceDarkApplied` 防重复、异常走 `console.warn`；`makeUserScript` 固定 `.atDocumentStart` + 主框架；另有 `enableScript` / `disableScript` 用于已加载文档的即时切换。 |
| `Packages/macOS/CmuxSettings/.../Values/BrowserThemeMode.swift`、`Sources/Panels/BrowserPanel.swift` | 两处 `BrowserThemeMode` 都加 `.forceDark`（raw value `forceDark`），app 端 displayName 为 `Force Dark`、图标 `moon.stars`；`BrowserThemeSettings.apply` 里 `.forceDark` 与 `.dark` 一样设 `darkAqua`。 |
| `schemas/config/cmux.schema.json`（+ 重新生成的 `CmuxConfigSchema.generated.swift`） | `browser.theme` 枚举加 `forceDark`，描述补一句。 |
| `Sources/Panels/BrowserForceDark.swift`（新文件，已 wire 进 `project.pbxproj`） | 脚本装配器：按控制器追踪本进程创建的 Force Dark user script（WebKit 只能整体 `removeAllUserScripts`，删除时按原顺序回加其它脚本，不动 automation / 表单状态那些注入）；面板与 popup 的 policy 计算、已加载文档的 enable / disable、当前站点例外读写、例外列表变更通知的观察与清理。 |
| `Sources/Panels/BrowserPanel.swift` | `applyBrowserThemeModeIfNeeded()` 里同步脚本装配（覆盖初始化、profile 切换、webview 丢弃替换、workspace reattach、WebContent 崩溃重建）；`didStartProvisionalNavigation` 时按目标 URL 重新装配；`setBrowserThemeMode` 变更时对已加载文档即时切换；`popupControllers` 从 `private` 放开到模块内，供例外变更时同步 popup。 |
| `Sources/Panels/BrowserPopupWindowController.swift` | popup 记录自己的主题档位；`setBrowserThemeMode` 与 popup 的 `didStartProvisionalNavigation` 装配同一套脚本；嵌套 popup 经 `webViewsIncludingChildPopups` 一起处理。 |
| `Sources/Panels/BrowserPanelView.swift` | 「⋮」溢出菜单新增 **Force Dark on This Site** 复选项：勾选 = 当前 host 进例外列表（页面立即恢复原样），再点取消恢复强制深色。 |
| `Packages/macOS/CmuxSettingsUI/.../ThemesSection.swift`、`Sources/SettingsSearchIndex.swift`、`Sources/SettingsSearchAliases.swift`、`CuratedSettingEntry+Default.swift`、`Resources/Localizable.xcstrings` | 设置页第四档显示名、副标题说明（9 种语言）、搜索别名补 force dark / night mode / dark reader，新增 `theme.forceDark` / `browser.forceDark.siteToggle` / `browser.forceDark.siteToggle.help` 三条文案。 |

### 逻辑边界（刻意这么做）

- **注入只在第四档**：`.forceDark` 的 native 部分与 `.dark` 完全一致，引擎只在选中它且页面通过策略时注入；其它三档行为一字未改。
- **两层 host 检查**：Swift 侧按导航 URL 决定要不要注册脚本，JS 侧再按文档自己的 `location` 复核一次——`WKUserScript` 一旦注册就作用于该 webview 的后续所有文档，只靠 Swift 侧会让「从允许站点跳到例外站点」仍然被注入。
- **不进 automation 的清理范围**：Force Dark 脚本由自己的装配器管理，引用登记在 `BrowserForceDarkUserScript` 的弱集合里；`clearBrowserAutomationUserScripts()` 只清 `browser.addscript` / `addstyle` 那批，互不影响。
- **popup 用独立路径**：popup 的 web view 在创建时还没有 URL，所以脚本在它的 `didStartProvisionalNavigation` 里按实际 URL 装配，而不是借用 opener 的 URL（从例外站点打开的 OAuth popup 仍应被强制深色）。
- **例外列表即时生效**：勾选当前站点例外后由通知驱动本面板与其它已开面板重新装配，不必等刷新。
- **不做**：亮度 / 对比度 / 棕褐色调节 UI，跨设备同步，自动检测站点是否已有深色主题，跨域 iframe 注入。

### 上游 rebase 冲突点

`Sources/Panels/BrowserPanel.swift` 的 `BrowserThemeMode` / `BrowserThemeSettings` 与 `configureNavigationDelegateCallbacks`、`applyBrowserThemeModeIfNeeded`；`BrowserPopupWindowController.swift` 的 `setBrowserThemeMode` 与 `PopupNavigationDelegate`；`BrowserPanelView.swift` 的 `browserOverflowMenu`；`CmuxBrowser` 包的 `Package.swift`（资源声明未改，但 `Resources/` 目录内容会被上游同步覆盖时需确认 `ForceDark/` 仍在）。rebase 后必须重新保证三条：① `.forceDark` 在两个 `BrowserThemeMode` 都存在；② 每次 `applyBrowserThemeModeIfNeeded()` 都会装配脚本；③ 例外站点不出脚本。

### 验证

- `swiftc -parse -enable-bare-slash-regex`：全部改动的 Swift 文件通过。
- `python3 scripts/check-swift-packages.py --package Packages/macOS/CmuxBrowser --package Packages/macOS/CmuxSettings --build-only`：两个包本机编译通过（本机是 CommandLineTools，没有 `Testing` 模块，`swift test` 只能由 CI 跑）。
- `python3 scripts/generate-cmux-config-schema.py --check`、`./scripts/lint-pbxproj-test-wiring.sh`、`python3 scripts/lint-xcstrings.py`、`python3 scripts/localization_defaults.py`：本机全绿（`localization_catalog.py check` 仍是既有的 6 条 `markdown.web.mathRenderFailed` 缺 locale，与本次无关）。
- CI：`checks` 的 `scripts/check-swift-packages.py` 对两个包跑 `swift build` + `swift test`，覆盖 `Packages/macOS/CmuxBrowser/Tests/CmuxBrowserTests/ForceDark/` 与 `Packages/macOS/CmuxSettings/Tests/CmuxSettingsTests/BrowserThemeModeTests.swift`；app target 的编译与 UI 验收由 `build-macos` 兜底。
- 真机验收（需装新版后逐条走）：选中 Force Dark 后打开 `business.facebook.com/business/loginpage/` 应变深色；GitHub 选 Force Dark 仍可读；勾选站点例外后当前站点恢复原样、其它站点仍深色且重启后保持；切回其它三档后页面恢复原样且刷新不再注入；新标签页 / popup / WebContent 崩溃重建后行为一致。

## P16 — 构建产物可用固定证书签名，重建不再打断 TCC 授权（Issue #121）

**状态**：已实现

### 要解决的问题

屏幕录制、辅助功能、输入监控等 TCC 授权，每次重新构建 / 重新安装 cmux 后都要重给一次；「系统设置 → 隐私与安全性 → 屏幕录制」里会堆积同一个 App 的多条旧记录。日常开发要频繁重建，等于每次重建都要重新授权一遍。

### 根因

两个构建入口都用 `codesign --sign -`（ad-hoc 签名）。ad-hoc 没有证书，macOS 记下的 **designated requirement** 只能退化成产物哈希 `cdhash H"…"`；每次构建 cdhash 都不同，系统就把它当成**另一个 App**，原有授权全部作废。换成固定证书后 requirement 变成 `identifier "com.xhqing.cmux" and certificate leaf = H"…"`，证书不变 → 重建后授权继续有效。

### 改法

| 文件 | 改动 |
| --- | --- |
| `scripts/resolve-sign-identity.sh`（新增，可执行） | 唯一的身份解析入口：读 `CMUX_DEV_SIGN_IDENTITY`，未设 / 空 / 全空白 → 输出 `-` 并提示 ad-hoc 的代价；显式 `-` → 输出 `-`；其它值 → 在 `security find-identity -v -p codesigning` 里按名字或 SHA-1 前缀匹配，命中则输出身份名，**找不到非零退出、stdout 为空**、stderr 指出变量名与可用身份。 |
| `scripts/reload.sh`（开发构建） | 构建前解析 `SIGN_IDENTITY`（解析 stderr 进 reload 日志，成功路径不多打行）；`codesign --sign "$SIGN_IDENTITY"`，其余 flags 与 `CMUX_ALLOW_UNSIGNED_DEV_APP` 容错语义不变。 |
| `scripts/reloads.sh`（Release / CI） | 同上，在 `xcodebuild` 之前解析（身份配错时立刻失败，不等几十分钟构建完）；codesign 的容错按身份区分：ad-hoc（`-`）保留原来的 `|| true`，用证书签名时失败即让构建失败（否则产物会静默停在 xcodebuild 的 ad-hoc 签名上）。**2026-11-22 补**：末尾签名改走 `sign_with_watchdog`——`CMUX_DEV_SIGN_KEYCHAIN` 存在时先显式解锁钥匙串（解不开即失败），再给 `codesign` 套 `CMUX_CODESIGN_TIMEOUT`（默认 600 秒）的 alarm 看门狗，卡住时几分钟内失败而不是耗到作业上限。 |
| `.github/workflows/build.yml` | job env 读三个可选 secret；新增「导入签名证书（可选）」step（仅在配了 `CMUX_DEV_SIGNING_CERT_P12_BASE64` 时执行：临时钥匙串（**`set-keychain-settings -l`，不设空闲锁定**）+ `security import -T /usr/bin/codesign` + `set-key-partition-list`（失败即构红） + `add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain`，然后把 `CMUX_DEV_SIGN_IDENTITY` / `CMUX_DEV_SIGN_KEYCHAIN` / `_PASSWORD` 写进 `$GITHUB_ENV`；**导入失败即构建失败，不静默回退 ad-hoc**）；构建步骤 `timeout-minutes: 270`；新增「校验产物的签名身份」step（`codesign -d --requirements -`，配了身份时必须出现 `certificate leaf`、出现 `cdhash` 就 fail；没配时只打 warning；同时打 `security show-keychain-info`）。 |
| `.github/workflows/pr-checks.yml` | `checks` job 新增一个 step 跑 `python3 scripts/tests/test_resolve_sign_identity.py -v`（实测 <2 秒）；job 名与其它 step 未改。 |
| `scripts/create-dev-signing-cert.sh`（新增，可执行） | 开发机自用证书工具：openssl 生成自签名证书（RSA 2048 / 3650 天 / `CA:FALSE` + `digitalSignature` + `codeSigning`），导入登录钥匙串（`-T /usr/bin/codesign -T /usr/bin/security`），导出 LibreSSL 兼容的 `.p12`（`-keypbe/-certpbe PBE-SHA1-3DES -macalg sha1`，失败回退 `-legacy`），备份到 `~/.dev/private/cmux/signing/`；支持 `--name` / `--out` / `--import <p12>`；同名证书已存在时拒绝覆盖；「始终信任」只打印步骤、不代做。 |
| `scripts/build-sign-upload.sh`（上游遗留） | 给 `SIGN_HASH` 加注释说明它是上游 Developer ID 指纹、本仓库没有这张证书、不在发版链路上；pre-flight 增加身份可用性检查，缺证书时明确失败。 |
| `DEVELOPMENT.md` | 新增第十节（症状 / requirement 对照 / 两个入口用法 / 建证书两条路 / 始终信任 / 第一次切换的 `tccutil reset` / 备份与换机 / Sparkle 一次性重装 / CI secret 配置 / 边界）；§二与 §9.2 的表述同步。 |
| `README.md` / `README_cn.md`、`.pi/APPEND_SYSTEM.md` | 把「ad-hoc 签名」改成准确表述：默认仍 ad-hoc，可用 `CMUX_DEV_SIGN_IDENTITY` 固定证书身份；仍然没有公证、去隔离照旧。 |
| `CHANGELOG.md` | 新增 `[未发布]` 条目。 |

### 逻辑边界（刻意这么做）

- **默认行为零变化**：未设 `CMUX_DEV_SIGN_IDENTITY`、CI 未配证书 → 仍然 `-`（ad-hoc），日志多一行说明。
- **临时钥匙串不设空闲锁定（2026-11-22）**：`build.yml` 用 `set-keychain-settings -l`（`security show-keychain-info` 显示 `no-timeout`）。旧的 `-lut 3600` 会让 1.5~2 小时的构建在签名前把钥匙串锁上，末尾那次 `codesign --sign <证书>` 于是去等 SecurityAgent 解锁，runner 上无人应答 → 作业挂到 6 小时上限（run 44762116495 / 44820370848）。
- **日志不是卡点**：GitHub 的 step 日志按体积截断（构建步骤约 6.3 MiB）；成功那次（run 44561499331）的日志也停在同类编译行。判断卡在哪要看取消时收尾的 `Terminate orphan process` 列表（只剩 `codesign`、没有 `xcodebuild` = 构建已跑完，卡在最终签名）。
- **不静默回退**：指定的身份不可用时一律失败。静默回退等于把 Issue #121 的 bug 带回来，而且只会在下一次授权失效时才被发现。
- **证书只解决自用**：自签名证书让本机重建不打断自己的 TCC 授权；对外分发仍需 Developer ID + 公证（未变）。
- **不改 job 名**：`checks` 仍是分支保护认的那个名字；新增 step 只加检查、不改已有项。
- **密钥不进仓库**：证书私钥只在 CI secret 与本机 `~/.dev/private/` 备份里；仓库只放生成脚本。

### 上游 rebase 冲突点

`scripts/reload.sh` 的 codesign 块、`scripts/reloads.sh` 的 identity 重签块、`.github/workflows/build.yml` 的 job env 与 build step 前后、`.github/workflows/pr-checks.yml` 的 step 顺序。rebase 后必须保留：① 两个入口仍调用 `resolve-sign-identity.sh` 且没有字面 `--sign -`；② CI 未配证书时 `CMUX_DEV_SIGN_IDENTITY` 仍是未设置状态（否则解析器会失败）。

### 验证

- `python3 scripts/tests/test_resolve_sign_identity.py -v`：8 项（1 项因本机没有证书而 skip）全过。
- `bash -n scripts/reload.sh`、`bash -n scripts/reloads.sh`、`bash -n scripts/resolve-sign-identity.sh`、`bash -n scripts/create-dev-signing-cert.sh`、`bash -n scripts/build-sign-upload.sh` 全通过。
- `ruby -ryaml -e 'YAML.load_file(...)'` 解析 `build.yml` 与 `pr-checks.yml` 通过。
- 未做：本机完整构建（一轮几小时，按仓库规矩不在本机跑）；真实证书签名后的 TCC 保持需要用户按第十节建证书后实测。

## P17 — 标题栏铃铛的未读角标可单独关闭（`notifications.titlebarBadge`）

**状态**：已实现

### 要解决的问题

标题栏左侧铃铛右上角一直挂着蓝色未读数字角标（来源是 pi agent 的 turn-complete 通知）。用户想把这个角标关掉，但不希望丢掉其它任何通知能力——侧边栏未读徽标、通知历史 / 通知面板、桌面弹窗、声音、sidebar 重排都要照旧。

### 根因

标题栏角标是「有未读就画」的硬编码：`TitlebarNotificationBadge` 直接读 `unreadModel.totalUnreadCount`，`> 0` 就渲染 `Text("\(min(count, 99))")`，整条链路上没有任何开关；Dock 角标有 `notifications.dockBadge`，标题栏却没有对应键。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Packages/macOS/CmuxNotifications/Sources/CmuxNotifications/TitlebarBadgePresentation.swift`（新增） | 纯函数 `label(unreadCount:isEnabled:) -> String?`：`isEnabled == false` → `nil`；`count <= 0` → `nil`；否则 `String(min(count, 99))`。只决定「画不画、画什么」，不改上限格式。 |
| `Sources/Update/UpdateTitlebarAccessory.swift` | `TitlebarNotificationBadge` 改用 `@LiveSetting(\.notifications.titlebarBadge)` + 上面的纯函数；设置页一改，已开着的窗口立刻生效（`@LiveSetting` 由 store 的 `values(for:)` 流转发进 `@State`，NSHostingView 宿主也能重绘）。文件行数与改动前持平（长度预算）。 |
| `Packages/macOS/CmuxSettings/.../Keys/NotificationsCatalogSection.swift` | 新增 `titlebarBadge`：`DefaultsKey<Bool>(id: "notifications.titlebarBadge", defaultValue: true, userDefaultsKey: "notificationTitlebarBadgeEnabled")`。 |
| `Sources/TerminalNotificationStoreSettings.swift` | `NotificationBadgeSettings` 增加 `titlebarBadgeEnabledKey` / `defaultTitlebarBadgeEnabled` / `isTitlebarBadgeEnabled(defaults:)`（缺键返回 true，与 Dock 角标同一套语义）。 |
| `Sources/CmuxSettingsFileStore+SupportedPaths.swift` | 支持路径加 `notifications.titlebarBadge`。 |
| `Sources/CmuxSettingsJSONPathSupport.swift` | `titlebarBadge` → `notificationTitlebarBadgeEnabled` 映射（照 `dockBadge`）。 |
| `Sources/KeyboardShortcutSettingsFileStore+Template.swift` | notifications 模板块加 `"titlebarBadge": defaultTitlebarBadgeEnabled`（照 `dockBadge`）。 |
| `schemas/config/cmux.schema.json` + 内嵌生成文件 | `notifications.titlebarBadge`：`type: boolean`、`default: true`、说明「Show the unread count on the titlebar bell.」。 |
| `Packages/macOS/CmuxSettingsUI/.../Sections/AppSection.swift` | Dock Badge 下面新增一行 Toggle，`configurationReview: .json("notifications.titlebarBadge")`。 |
| `Packages/macOS/CmuxSettingsUI/.../CuratedSettingEntry+Default.swift`、`Sources/SettingsSearchIndex.swift`、`Sources/SettingsSearchAliases.swift` | 搜索条目 `titlebar-badge`、路径锚点、`app:titlebar-badge` 别名（关键词含 titlebar / bell / badge / unread / 通知 / 角标）。 |
| `Sources/CommandPalette/CommandPaletteSettingsToggle.swift` | 命令面板开关 `titlebarBadge`。 |
| `Resources/Localizable.xcstrings` | `settings.app.titlebarBadge` / `.subtitle` / `settings.search.alias.setting.app.titlebar-badge`（只补 `en`，其它语言回落默认值）。 |
| `Packages/macOS/CmuxSettingsUI/Tests/.../SettingsRowAnchorResolutionTests.swift` | 手维护的 `rowConfigPaths` 加一行 `"notifications.titlebarBadge"`（新增 settings 行的固定动作，否则该搜索结果被判 unreachable）。 |

### 逻辑边界（刻意这么做）

- **只控制这一个角标**：`unreadModel` 的计数、侧边栏未读徽标、通知历史 / 面板、桌面弹窗、声音、sidebar reorder、Dock 角标全部不动——它们读的还是各自的键。
- **默认 true**：缺键 / 老用户升级后行为与改动前完全一致；只有显式设 false 才隐藏。
- **不改上限格式**：标题栏继续 `min(count, 99)`（`99+` 是 Dock 角标的格式），开关只负责「显不显示」。
- **不新增停止通知的语义**：关掉只是不画角标，通知照收照记。

### 上游 rebase 冲突点

`UpdateTitlebarAccessory.swift` 的 `TitlebarNotificationBadge`（上游若改角标样式 / 上限）、`AppSection.swift` 的 Dock Badge 行附近、`NotificationsCatalogSection.swift` 的 `dockBadge` 附近、schema 的 `notifications.properties`。rebase 后必须保留：① 角标文案来自 `TitlebarBadgePresentation.label`；② 开关用 `@LiveSetting`（不能退回 init 时读一次）；③ 默认值仍是 true。

### 验证

- `TitlebarBadgePresentationTests`（4 项：关闭恒 nil、0 恒 nil、1/42 原样、99/150 仍是 `99`）与 `TitlebarBadgeSettingTests`（catalog id / 默认 true、存 false 读回 false、reset 回 true）。
- `python3 scripts/generate-cmux-config-schema.py --check`、`swiftc -parse -enable-bare-slash-regex`（改动文件逐个）、`./scripts/lint-pbxproj-test-wiring.sh`、`python3 scripts/lint-xcstrings.py`、`python3 scripts/localization_defaults.py` 全绿。
- CI：`checks` 的 `scripts/check-swift-packages.py` 对 `CmuxNotifications` / `CmuxSettings` / `CmuxSettingsUI` 跑 `swift build` + `swift test`，覆盖两个新测试文件与搜索锚点契约；app target 的编译由 `build-macos` 兜底。
- 真机验收（装新版后走）：设置 → App → Dock Badge 下面把 Titlebar Badge 关掉，角标立刻消失；侧边栏未读徽标、通知面板、桌面弹窗不受影响；再打开立刻恢复；重启后保持。

## P18 — 内置文件编辑器自动保存 + 外部改动冲突保护（`fileEditor.autoSave*`，Issue #136）

**状态**：已实现

### 要解决的问题

内置文件预览编辑器只有 ⌘S 一条写盘路径。真实事故：面板里改着内容、另一个进程（`git checkout` / 合并）重写了同一个文件——面板从未落盘，另一侧的写入也没被察觉，两边都以为自己在改唯一的那份。需要两件事：停手一会儿自动存；文件被别人动过时绝不静默覆盖。

### 根因

- `FilePreviewPanel.saveTextContent()` 是唯一写入口，编辑本身只更新缓冲区与 dirty 标记。
- 外部改动到达时 `applyTextLoadResult(replacingDirtyContent: false)` 会把 `originalTextContent` 换成磁盘内容、同时保留缓冲区（`:1625` 附近）。任何「按 `originalTextContent` 判脏 / 当基线」的自动保存都会把外部改动当成新基线再覆盖回去。
- 面板自己的写入若绕过 `FileContentChangeCoordinator`，会被自己的 watcher 当成外部改动，每次自动保存都弹一次冲突。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Packages/macOS/CmuxFilePreviewCore/Sources/CmuxFilePreviewCore/FileEditorAutoSavePolicy.swift`（新增） | `FileEditorAutoSaveDecision`（save / disabled / composing / fileTooLarge / diskChanged）与 `FileEditorAutoSavePolicy.maximumFileBytes = 5 MiB`。判定顺序：disabled → composing → fileTooLarge（`> maximum` 才拒绝，恰等于放行）→ diskChanged → save。 |
| `.../FileEditorDiskState.swift`（新增） | 磁盘指纹：exists / device / inode / size / mtime（秒 + 纳秒），对外只暴露 `byteCount`（缺文件为 0）。与 app 的 `FilePreviewFileState` 同思路但独立实现，不在 app 与包之间搬类型——app 那个仍归 watcher。 |
| `.../FileEditorAutoSave.swift`（新增） | `FileEditorAutoSaveSettings` / `FileEditorAutoSaveOutcome` / `@MainActor FileEditorAutoSaveController`：`rebaseToCurrentDiskState()` 重设基线并取消在途任务；`noteEdit` 每次先取消上一个任务，`settings()` 实时读开关与延迟，`decision != .save` 时既不排任务也不发 outcome；到点后**再取一次**指纹与字节数复核，仍 `.save` 才调 `writer`，成功推进基线并报 `.saved`，失败报 `.failed`，复核为 `.diskChanged` 只报 `.conflict`（不写盘）。`hasPendingAutoSave` 在任务结束 / 取消后为 false。`public import Foundation`（public API 用 `URL` / `String.Encoding`）。 |
| `Packages/macOS/CmuxSettings/.../Keys/FileEditorCatalogSection.swift` | `supportedAutoSaveDelayRange = 200...5000`、`autoSaveDelayRange`、`autoSave`（默认 true）、`autoSaveDelay`（默认 600）。 |
| `schemas/config/cmux.schema.json` + `CmuxConfigSchema.generated.swift` | `fileEditor.autoSave`（boolean / true / `schemaDescriptions.fileEditor.autoSave`）与 `fileEditor.autoSaveDelay`（integer / 600 / 200~5000 / `schemaDescriptions.fileEditor.autoSaveDelay`），均带 `x-cmux-scopes: ["global"]`；重跑 `scripts/generate-cmux-config-schema.py`。 |
| `Sources/CmuxSettingsJSONPathSupport.swift`、`Sources/CmuxSettingsFileStore+SupportedPaths.swift` | 两个新路径登记。 |
| `Sources/KeyboardShortcutSettingsFileStore+SectionParsers.swift` | `parseFileEditorSection` 解析 `autoSave`（bool）与 `autoSaveDelay`（整数且必须落在目录范围内，越界 `logInvalid`），否则 `cmux.json` 里写了也被静默忽略。 |
| `Sources/SettingsSearchIndex.swift`、`Sources/SettingsSearchAliases.swift` | 两条搜索条目 + 两条 `settingID` 映射 + 两条别名。 |
| `Packages/macOS/CmuxSettingsUI/.../Sections/AppSection.swift` | 两个 `@State`、初始化、观察列表、两行 `SettingsCardRow`（Toggle 与 200~5000 的 Stepper，步长 50，自动保存关闭时禁用）。 |
| `Packages/macOS/CmuxSettingsUI/.../CuratedSettingEntry+Default.swift` | 两条 curated entry（路径即两个键）。 |
| `Resources/Localizable.xcstrings` | 设置页标题 + subtitle、两条搜索 / 别名、两条 `schemaDescriptions.*`、冲突横幅文案与两个按钮（`filePreview.externalChange.*`）。 |
| `skills/cmux-settings/references/all-keys.md` | 两条键行。 |
| `Sources/Panels/FilePreviewEditorSettings.swift` | `isAutoSaveEnabled` / `autoSaveDelayMilliseconds`（按 `autoSaveDelayRange` 夹取）/ `autoSaveSettings`。 |
| `Sources/Panels/FilePreviewPanel.swift` | 新增 `@Published private(set) var hasPendingExternalChange` 与 `let autoSaveController`（`init` 加可选注入参数；配置闭包每次读 `FilePreviewEditorSettings(defaults: .standard)`，设置改了立即生效）。`writer` 走 `fileContentChangeCoordinator.saveTextContent(_:to:encoding:using:excluding:)` 拿 `.saved` → true——**这是关键**：绕过 coordinator 的话自己的自动保存会被 watcher 当成外部改动。`onOutcome`：`.saved` 把 `originalTextContent` 推进到刚写成功的内容（buffer 之后又改过仍是脏，不 reload）、`.conflict` 置横幅、`.failed` 走 `isFileUnavailable`。`updateTextContent` 在更新 buffer / dirty 后 `noteEdit`；`noteTextEditing(isComposing:)` 置位并在组合中取消在途任务。`applyTextLoadResult`：内容被替换时 `rebaseToCurrentDiskState()` + 清横幅；脏内容被保留时置横幅且**不** rebase（`lastObservedFileState` 仍归 watcher）。手工 ⌘S 开始前取消在途任务，成功后重设基线并清横幅（若保存在途期间又打字，按新基线重新排任务）。新增 `acceptPendingExternalContent()` / `overwritePendingExternalContent()`；`close()` 取消在途任务。 |
| `Sources/Panels/FilePreviewPanel.swift`（视图） | header 下方在 `hasPendingExternalChange` 时插横幅（照 `MarkdownPanelView` 外观）：文案 + 载入磁盘版本 / 覆盖磁盘两个按钮，`accessibilityIdentifier("filePreview-external-change-banner")`。 |
| `Sources/Panels/FilePreviewTextEditor.swift` | 协议加 `noteTextEditing(isComposing:)`（扩展里默认空实现，`MarkdownPanel` 不用改）；`Coordinator.textDidChange` 先报组合状态再 `updateTextContent`。 |

### 逻辑边界（刻意这么做）

- **基线只由三件事推进**：控制器自己的成功写入、`rebaseToCurrentDiskState()`（载入磁盘版本、手工 ⌘S 成功、内容被整段替换）。watcher 事件一律不推进——这正是 Issue 评论点名的陷阱。
- **冲突只报不写**：到点复核发现漂移就只发 `.conflict`，磁盘一个字节都不动，由用户选「载入磁盘版本」或「覆盖磁盘」。
- **关闭 / 取消不写**：关闭面板、进入输入法组合、手工保存前都取消在途任务；关闭带未保存内容的确认提示保持原样。
- **超大文件不自动存**：按当前磁盘字节数判 `> 5 MiB`（恰等于 5 MiB 仍放行），避免把大文件整段写回。
- **自动保存关闭时行为与改动前一致**：不排任务、不发 outcome。

### 已知风险

- 自动保存把「脏」窗口压到延迟（默认 600 毫秒）以内；在这个窗口里直接关掉面板，且关闭确认被设置关掉时，这一小段编辑会丢。这是自动保存的固有取舍（VS Code / 浏览器同理）。
- 指纹依赖 inode 与 mtime 纳秒精度；极端情况下（同尺寸、同时间戳、非原子改写，例如某些网络文件系统）可能漏判。watcher 与「到点复核」两层仍可能同时漏掉这类改写。
- 「到点复核 → 写入」之间有毫秒级窗口：若另一个进程恰好在这个窗口内写完，本次写入仍会覆盖它（检查与写入不是原子操作）。这不是基线逻辑的漏洞（复核已经挡住绝大多数情况），要彻底消除需要文件锁或写后再比对，代价大于收益。
- 非 UTF-8 文件：控制器 `init` 固定 `.utf8`，app 侧 writer 以面板的 `textEncoding` 为准，避免用错编码写盘；包层默认 writer 只按传入编码写。

### 上游 rebase 冲突点

`FilePreviewPanel.swift` 的 `init` / `close` / `updateTextContent` / `applyTextLoadResult` / `saveTextContent`、`FilePreviewTextEditor.swift` 的协议与 `textDidChange`、`FileEditorCatalogSection.swift`、schema 的 `fileEditor` 段、`AppSection.swift` 的 fileEditor 行尾、`CuratedSettingEntry+Default.swift`、`SettingsSearchIndex.swift` / `SettingsSearchAliases.swift`、`KeyboardShortcutSettingsFileStore+SectionParsers.swift` 的 `parseFileEditorSection`、`Resources/Localizable.xcstrings`。rebase 后必须保留：① 自动保存写入走 `FileContentChangeCoordinator`（带 `excluding`）；② watcher 不推进自动保存基线、`applyTextLoadResult` 脏保留分支不 rebase；③ 关闭 / 组合中 / 手工保存前取消在途任务。

### 验证

- `CmuxFilePreviewCore`：`FileEditorAutoSaveTests`（策略五档 + 5 MiB 边界、连发只写最后一次、外部改动转冲突且不写盘、重设基线后可再写、关闭 / 取消不写、组合中延后到上屏、超限跳过）。
- `CmuxSettings`：`FileEditorAutoSaveSettingTests`（id / userDefaultsKey / 默认值 / 范围，`SettingCatalog()` 能取到两个键）。
- 门禁：`scripts/tests/test_file_editor_autosave_schema.py`（schema 与目录默认值 / 范围一致）、`scripts/generate-cmux-config-schema.py --check`、`swiftc -parse -enable-bare-slash-regex` 逐个改动文件。
- 本机（CommandLineTools，无 Testing 模块）用等价 harness（临时文件 + 可控时钟 + 真实 `stat`）把上述包层断言逐条跑过；权威验证是 CI 的 `swift build` + `swift test`，app target 由 `build-macos` 兜底。

---

## P19 — 移除 Phone 功能与 Devices 设备联动（Issue #160 / #101 第一组）

**状态**：已实现（待 `build-macos` 验证）

### 要解决的问题

Phone（iPhone/iPad 配对、APNs 推送、模拟器/浏览器串流、手机端 Agent Chat 数据通道）与 Devices（同账号其它 Mac 的发现、配对、终端镜像、My Devices 入口）已不再使用，却持续占用编译时间与测试面积，并与 Cloud / Auth 装配点深度耦合。

### 改法

1. 整目录删除：`Sources/Mobile`、`Sources/Devices`、`Sources/TerminalController+Mobile*.swift`、`Packages/macOS/CmuxMobileHost`、`Packages/macOS/CmuxPhonePush`。
2. Cloud 侧删除 13 个 Phone/Presence 文件，以及 `CmuxCloud` 包里只服务手机推送的 `PhonePush/` 目录；`CmuxCloud` 对两个已删包的依赖一并移除。
3. 移除全部装配点：`TerminalController` 的 mobile host v2 RPC / 视图上报、`AppDelegate` 的配对与推送装配、Host Settings 的 Mobile/Iroh 实现、通知页「转发到 iPhone」、浏览器面板的 Mobile 串流与配对面板、Cloud 树的 My Devices 数据源、Workspace/Surface 的 Device 终端与布局宿主、`MacAuthComposition` 的登出清理、pbxproj 的 469 处引用。
4. 保留功能迁移：桌面侧 Agent Chat 的会话注册表/转写服务迁到 `Sources/AgentChat/`；CLI 浏览器对话框仲裁迁移 `MobileBrowserDialogBroker` 到 `Sources/BrowserDialogBroker.swift`；诊断环改名 `AppDiagnostics`。

### 必须保留（本补丁不得波及）

- Remote（SSH/tmux）：`Sources/RemoteTmux*`、`Packages/macOS/CmuxRemoteSession` / `CmuxRemoteWorkspace` / `CmuxRemoteDaemon` 及其测试，一行不动。
- `CMUXMobileCore`、`CmuxAgentChat`、`CmuxFoundation`、`CmuxTerminalSharing` 等被保留功能使用的共享包。

### 上游 rebase 冲突点

删除面集中在 `AppDelegate.swift`、`TerminalController.swift`、`Sources/Cloud/*`、`Sources/Panels/BrowserPanel*.swift`、`Sources/Surfaces/*` 与 `cmux.xcodeproj/project.pbxproj`。跟随上游新 tag 时：① 不恢复 Mobile/Devices 目录与两个包；② `AppDelegate.configure` 不再接受 `devicesRegistry` / `computersService`；③ `TerminalController` 不再有 `mobileHostHandleRPC` 与 `v2Mobile*` 家族；④ pbxproj 重新生成时按「删除清单」再跑一次清理脚本（一次性脚本不入库）。

### 验证

- `python3 scripts/tests/test_phone_devices_removed.py` 6 项全绿。
- `grep -rn "MobileHostService\|MobileStateSync\|MobilePairingPanel\|DeviceLinkRuntime\|DevicePresenceSubscriber" Sources` 无输出。
- `swiftc -parse -enable-bare-slash-regex` 过全部改动 Swift 文件；`./scripts/lint-pbxproj-test-wiring.sh` 过；`plutil -convert json` 校验 pbxproj。
- 编译由分支上的 `build-macos` 验证。

---

## P20 — 纯文本文件预览面板支持 Cmd+F 查找（移植上游 `eba70e732`）

**状态**：已实现（v0.65.2.2-r36）

### 要解决的问题

在 FilePreviewPanel 的 text 模式下打开一个纯文本文件（如 `.py` / `.md`），按 Cmd+F 没有任何反应：`TabManager.startSearch()` 只把查找分派给 terminal / browser / markdown 三类面板，落到 file preview 就返回 false，菜单项把快捷键吃掉后什么都不做。`findNext` / `findPrevious` / `hideFind` / `canUseSelectionForFind` 同样没有 file preview 分支，Find 菜单的可用状态也不跟文本预览的真实查找栏状态走。

### 根因

- `FilePreviewTextEditor.makeFilePreviewTextView()` 只设了 `usesFindPanel = true`，没有 `usesFindBar = true`，文本视图没有可用的内联查找栏。
- `FilePreviewPanel` 没有暴露任何 NSTextFinder 操作（开始查找 / 下一个 / 上一个 / 用选中内容作为查找串 / 隐藏）。
- `TabManager` 的查找路由没有 `focusedTextFilePreviewPanel` 分支，窗口级 `isFindVisible` 与 `canUseSelectionForFind` 也没有计入文本预览。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/Panels/FilePreviewTextEditor.swift` | `makeFilePreviewTextView()` 增加 `textView.usesFindBar = true`；文件末尾新增 `extension FilePreviewPanel`：`isTextFindBarVisible`（从 `enclosingScrollView.isFindBarVisible` 读实时状态）、`canUseSelectionForFind`、`startFind`（预填选中内容并显示查找栏）、`findNext` / `findPrevious`、`useSelectionForFind`、`hideFind`（隐藏后若焦点在查找栏则还给文档）、私有 `performTextFindAction`（把 NSTextFinder.Action 作为 sender tag 走 `performFindPanelAction`） |
| `Sources/TabManager.swift` | `isFindVisible` / `canUseSelectionForFind` 各加文本预览项；`startSearch` / `searchSelection` / `findNext` / `findPrevious` / `hideFind` 按 MarkdownPanel 的写法补 `focusedTextFilePreviewPanel` 分支；非 text 预览模式返回 false，继续穿透 |

终端 / 浏览器 / Markdown 的查找路径与原逻辑等价（Markdown 分支从 guard 改为 if + return，行为不变）。

### 与上游的关系

上游 commit `eba70e732`（2026-10-18，`fix: route Cmd+F to the plain-text file preview panel (#6050) (#19777)`）的移植，实现部分逐行一致；测试部分 `cmuxTests/PaneFocusFindResponderTests.swift` 的 `FilePreviewTextFindRoutingTests` / `FilePreviewTextFindBarTests` 两个 suite 原样搬入。

**rebase 注意**：基线 `v0.65.2.2` 早于该修复，所以现在需要这条补丁；将来同步到包含该 commit 的上游 tag 后，整条 P20 直接删除，`TabManager.swift` 与 `FilePreviewTextEditor.swift` 以上游版本为准。

### 验证

- `cmuxTests/PaneFocusFindResponderTests.swift`：`FilePreviewTextFindRoutingTests` 覆盖文本模式 Cmd+F 路由 / 查找栏可见性 / 隐藏后焦点回文档 / Cmd+E 可用性 / 非文本预览穿透；`FilePreviewTextFindBarTests` 覆盖查找栏显示与焦点、下一个 / 上一个、用选中内容作查找串。
- `swiftc -parse` 过两个改动源文件与测试文件（与 PR `checks` 同口径）；单元测试与完整编译由 CI 的 `unit-tests` / `build-macos` 执行。

---

## P21 — App 内置「锁屏」动作（`shortcuts.bindings.lockScreen`）

**状态**：已实现（未发版）

### 要解决的问题

用户把系统锁屏快捷键设成 ⌘L（`NSGlobalDomain` 的 `NSUserKeyEquivalents`：`"Lock Screen" = "@l"`），在 Ghostty 等 App 里可以锁屏，在 cmux 终端里不行。依赖 App 层菜单等效键的全局快捷键，落在终端里必然失效。

### 根因（读基线代码确认）

1. 终端聚焦时，`AppDelegate.cmux_performKeyEquivalent` 把所有带 Cmd 的键直接交给 `NSApp.mainMenu.performKeyEquivalent`（`shouldRouteCommandEquivalentDirectlyToMainMenu` 对任何 Cmd 事件返回 true）；
2. 主菜单未命中后，调用 `firstResponderGhosttyView.performKeyEquivalentAfterMenuMiss(event)`；
3. `Sources/GhosttyTerminalView.swift` 的该方法在「无 Ghostty 绑定」分支里 `keyDown(with:)` 之后 `return true`——**未绑定的 Cmd 组合被吞掉**，事件回不到 AppKit 的菜单等效键路径，系统级 `NSUserKeyEquivalents` 再也收不到。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/KeyboardShortcutSettings.swift` | `Action` 新增 `case lockScreen`（默认 `.unbound`）；补 `label` / `defaultShortcut` 两处 switch |
| `Sources/AppDelegate.swift` | `handleCustomShortcut` 在 App 级分派里匹配 `.lockScreen`，调用新增的 `lockScreenNow()`；实现为 `Task { await SleepyModeController.shared.powerControls.lockMacNow() }`（复用 `SleepyPowerControls.lockMacNow()`，锁屏机制见 P22） |
| `Sources/AppDelegate+DockShortcutRouting.swift` | `dockShortcutRoutingDisposition` 把 `.lockScreen` 归入 `.mainContainer` |
| `Sources/cmuxApp.swift` | App 菜单（`.appSettings` 组）新增「Lock Screen」项，走 `splitCommandButton` + `menuShortcut(for: .lockScreen)`，显示用户配置的快捷键 |
| `Sources/ContentView.swift`、`Sources/ContentView+RightSidebarCommandPalette.swift` | 命令面板新增 `palette.lockScreen` 贡献与 handler，并映射到 `.lockScreen`（快捷键提示随用户绑定动态显示） |
| `Packages/macOS/CmuxSettings/.../ShortcutAction*.swift` | 共享枚举新增 `lockScreen`：`ShortcutAction.swift`（case）、`+DisplayName`（"Lock Screen"）、`+Group`（App 组）、`+Defaults`（`nil`，默认无快捷键） |
| `schemas/config/cmux.schema.json`、`Packages/macOS/CmuxFoundation/.../CmuxConfigSchema.generated.swift` | `shortcuts.bindings.propertyNames.enum` 加 `lockScreen`，`scripts/generate-cmux-config-schema.py` 重新生成内嵌 schema |
| `Resources/Localizable.xcstrings` | 新增 `menu.app.lockScreen` / `shortcut.lockScreen.label` / `command.lockScreen.title` / `command.lockScreen.subtitle`（en / ja / zh-Hans） |
| `skills/cmux-settings/references/shortcut-actions.md` | App 组 action id 列表补 `lockScreen` |

### 与上游的关系

上游没有这个动作，属自建能力。将来若上游引入同名 / 等价动作，以上游实现为准并删除本补丁。

### 验证

- `swiftc -parse -enable-bare-slash-regex` 过全部改动 Swift 文件（与 PR `checks` 同口径）；`python3 scripts/generate-cmux-config-schema.py --check` 通过；`Resources/Localizable.xcstrings` 解析无重复键。
- `cmuxTests/SystemWideHotkeyShortcutPolicyTests.swift` 的 `sharedShortcutCatalogCoversEveryAppActionAndPreservesDefaults` 强制 `KeyboardShortcutSettings.Action` 与 `CmuxSettings.ShortcutAction` 的 rawValue 集合一致——只加一边会红。
- 功能验证待装新版进行：cmux.json 绑定 `lockScreen: cmd+l` 后，在终端（含 pi / vim 等 TUI 前台）按 ⌘L 应立刻进入登录锁屏；菜单与命令面板同名项同样生效。

---

## P22 — 锁屏机制改为三级回退：macOS 26 删掉了 `CGSession`（Sleepy Mode「Lock Mac」与 `lockScreen` 动作）

**状态**：已实现（未发版）

### 要解决的问题

P21 的 `lockScreen` 动作与 Sleepy Mode 的「Lock Mac」在 macOS 26 上**完全没反应**（不锁屏、也不报错）。

### 根因（本机 macOS 26.5.2 / 25F84 实测）

1. `Sources/SleepyPowerControls.swift` 的 `lockMacNow()` 调的是 `/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession -suspend`；
2. macOS 26 把这个二进制**彻底删除**了，`ls` 与 `find /System/Library /usr/bin -maxdepth 5 -name CGSession` 都没结果（不是换了位置）；
3. `SystemCommandRunner.run` 用 `try? process.run()` 启动子进程，对「文件不存在」静默——于是表现就是「按了没反应」。

上游同一份代码在 macOS 26 上同样是死的（旧系统不受影响）。

### 改法

| 文件 | 改动 |
| --- | --- |
| `Sources/SleepyPowerControls.swift` | 新增 `SystemLoginLock`（`dlopen` `login.framework` + `dlsym("SACLockScreenImmediate")`，`@convention(c) () -> Int32` 同步调用）；`lockMacNow()` 改为三级回退：`SACLockScreenImmediate` → 旧系统 `CGSession -suspend`（先 `isExecutableFile` 探测）→ `/usr/bin/pmset displaysleepnow` |
| `Sources/SleepyPowerControlling.swift` | 新增 `SleepyLoginLocking` 协议（`lockThroughLoginFramework()` / `hasLegacySessionHelper()`）作注入接缝 |
| `Sources/SleepyPowerControls.swift` | `init` 多一个 `loginLock: SleepyLoginLocking = SystemLoginLock()` 参数，不传时行为不变 |
| `Sources/SleepyCommandRunning.swift`、`Sources/AppDelegate.swift`、`Packages/macOS/CmuxSettings/.../ShortcutAction.swift` | 过时注释里的「`CGSession -suspend` 是唯一路径」改成三级回退口径（无行为改动） |

### 与上游的关系

`SleepyPowerControls.lockMacNow()` 是上游代码，本补丁直接改上游文件。上游若在后续 tag 自行修复（或系统又换机制），以上游实现为准并删除本补丁。同步时注意 `Sources/SleepyPowerControls.swift` 与 `Sources/SleepyPowerControlling.swift` 两个文件的冲突。

### 验证

- `swiftc -typecheck` 过 `SystemLoginLock` 独立片段；`swiftc -parse -enable-bare-slash-regex` 过全部改动 Swift 文件（与 PR `checks` 同口径）。
- 本机 macOS 26.5.2：`login.framework` 导出 `SACLockScreenImmediate`（`ctypes.CDLL` 取符为真），`CGSession` 路径不存在。
- 功能验证待装 r38：⌘L、菜单「cmux → Lock Screen」、命令面板同名项都应立刻进登录锁屏；Sleepy Mode 的「Lock Mac」同样恢复。真编译与单测由 CI 的 `build-macos` / `unit-tests` 负责。
