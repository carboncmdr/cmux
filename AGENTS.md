# cmux

> dev-agent（Atlas）名下的子项目 · 本项目规则本体

[manaflow-ai/cmux](https://github.com/manaflow-ai/cmux) 的个人自建版：基线固定在上游 release tag，只叠加少量自有补丁（清单见 `PATCHES.md`，同步上游见 `SYNC.md`）。已脱离 fork network，只保留 macOS app 的构建闭包。

## 归谁负责

本项目由 **Atlas**（dev-agent）负责维护。改动范围跨出本项目时，先向 Atlas 说明，不自行扩张改动面。

## 你的角色

角色由「当前是否停在 main」决定：

- **本项目主工作区、停在 main = projLeader**（2026-12-18 用户重命名为 projLeader，旧名 subLeader）：管本项目自己的事——local main 只做 `fetch` + `merge --ff-only`、从自身 main 建 / 删任务 worktree、派 projWorker、按全局工作流合并本项目 PR、发本项目版本、回收 projWorker；对 dev-agent 项目与 sibling 子项目**只读**。
- **非 main 分支的 worktree = projWorker**（Atlas 派来的）：只做当前 worktree 里的这一件事，干完向派它的 Leader 汇报——改了什么、验证结果、PR 号、遗留问题。**projWorker 不碰 local main、不建删 worktree、不合并 PR、不发版**；建删 worktree 与 ff 同步 local main 是 projLeader（本项目主工作区 main 会话）的活，agentLeader 可代管。
- 上下文不够时向 Atlas 问，不要凭猜测改代码。
- 本项目的硬约束与验证要求写在 `.pi/APPEND_SYSTEM.md`（会话启动时自动加载），动代码前先看一遍。

## 项目规则在哪

| 内容 | 位置 |
|---|---|
| 本项目硬约束、验证要求、易踩的坑 | `.pi/APPEND_SYSTEM.md`（自动加载） |
| 开发 / 构建 / 发版全流程 | `DEVELOPMENT.md`、`README.md` / `README_cn.md` |
| 待办 | `TODO.md`（已处理进 `TODO-archive.md`） |
| 改动记录 | `CHANGELOG.md` |
| 团队通用规则（git 流程、敏感信息、agentLeader / projLeader / agentWorker / projWorker 分工等） | 全局 `~/.pi/agent/AGENTS.md` |
