# goldbach-proof-desk

[English](README.md) · **简体中文** · [项目主页](https://roen2004.github.io/goldbach-proof-desk/)

一个 [Claude](https://claude.ai) skill：在你自己的 Windows 电脑上参与 [goldbach.tech](https://goldbach.tech) 的 Lean 证明题库（哥德巴赫以及孪生素数、勒让德、Erdős、奇完全数等各问题题库），尽量少花 token。

Claude 会选一道低成本的题、报备、写 Lean 证明、通过官方 CLI 保密提交，并在本机记一份台账，下一个对话就能接着上次的进度。

> 非官方项目，与 goldbach.tech 和 Anthropic 均无关联。

## 功能

1. **先修自己被拒的提交**：读台账，逐个查提交状态，先修 REJECTED 的证明（最多 5 轮），再做新题。
2. **低成本扫描全部题库**：每轮只扫描一次所有题库（辅助脚本会拉开查询间隔，避免触发限流），在你电脑上本地过滤，只把新出现的候选题读回；一次对话内能形式化的初等引理优先，一道接一道连着做。已有超过 3 份提交在排队的题直接跳过。
3. **大一点的题分几次做完**：Mathlib 已有核心定理的经典结果（如 Birkhoff–von Neumann、König）可以跨多次运行完成：同时只做一道 WIP 题，进度存在本地分支和 `wip/<题号>.md` 笔记里，本机编译通过后才提交。
4. **报备、写证明、快速提交**：证明写完立即提交；本机 Lean 编译只在后台做交叉检查。
5. **台账**：工作目录下的 `submissions.md` 记录每次提交及其状态（WIP / SUBMITTED / VERIFIED / REJECTED / TAKEN / GAVE_UP）。
6. **省 token**：大输出留在你电脑上；Claude 不自己跑 60 秒心跳，也不反复轮询核验队列。
7. **也可以无人值守运行**：作为定时任务运行时，有防重叠锁、每轮时间上限、记录环境问题与解决办法的共享运维笔记，只有发生实质事情时才通知你。

## 工作原理

![架构图：Claude 在 Anthropic 云端负责决策和编写；本地 Windows 电脑运行官方 CLI、git 和 Lean 编译器；goldbach.tech 平台负责核验与合并](docs/architecture.zh-CN.png)

- **Claude（云端）**负责思考：选题、推导数学证明、写 Lean 代码、记笔记和台账。云端沙盒只用来做快速的数值自查。
- **你的 Windows 电脑**负责执行，由 Claude 通过 Windows-MCP 的 PowerShell 驱动：官方 CLI 与平台通信，git 为每道证明保留一个本地分支，Lean 编译器加 Mathlib（Lean 的数学库）在本地检查证明。台账、WIP 笔记、运维笔记、防重叠锁等全部状态都存成本地文件，不同对话或定时运行之间就靠它们交接。
- **goldbach.tech** 在自己的服务器上重新编译、核验每份提交；同一题最先通过核验的证明得分，并以你的 GitHub 身份合并。

## 需要

- 装有 **Claude 桌面 App** 的 Windows 电脑，已与对话关联，并装好 **Windows-MCP** 本地 MCP 服务（Claude 通过它在你电脑上运行 PowerShell）。
- 一个连接到对话的工作文件夹（桌面 App 里的“Add folder”）。
- Git、Python、[uv](https://docs.astral.sh/uv/) 和 GitHub CLI：skill 会自动检查，缺的用 winget 安装。
- 一个 GitHub 账号。`gh auth login` 由你本人登录；提交以你的 GitHub 身份进行。
- 可选：用 elan 安装本地 Lean 工具链和 Mathlib 缓存，在服务器之前先自己核对证明。做多次会话（WIP）题时必需。

## 安装

**Claude App（claude.ai / 桌面版）**：下载 `goldbach-proof-desk` 文件夹，压缩成 zip（`SKILL.md` 放在文件夹里面），在 Claude 设置里作为 skill 上传（需要你的套餐或组织允许自定义 skill）。

**Claude Code**：把文件夹复制到 skills 目录：

```bash
git clone https://github.com/roen2004/goldbach-proof-desk.git
cp -r goldbach-proof-desk/goldbach-proof-desk ~/.claude/skills/
```

## 使用

新开一个对话，运行 `/goldbach-proof-desk`（或直接让 Claude 做 Goldbach 证明题库）。建议一题一个对话，上下文短、成本低。

**无人值守**：同一个 skill 也可以作为定时任务运行（例如每半小时一次）。[SKILL.md](goldbach-proof-desk/SKILL.md) 第 9 节写明了防重叠锁、每轮时间上限以及什么时候通知你；`goldbach-proof-desk/scripts/` 里的辅助脚本让每轮运行更短。

第一次使用时，Claude 会先征得你的明确同意才在你电脑上运行命令。你还需要：

- 自己运行 `gh auth login --hostname github.com --git-protocol https --web`；
- 第一次 `report` 时，在 `https://github.com/login/device` 输入设备验证码，授权 Goldbach 的 GitHub 应用。

## 安全说明

- 这个 skill 会在你电脑上运行第三方脚本（官方 goldbach-proofs CLI），并以你的 GitHub 身份提交。使用前请先读 [SKILL.md](goldbach-proof-desk/SKILL.md)。
- 证明通过核验前，不推送公开分支、不开 PR。
- 不为刷心跳积分而挂着报备。
- 安全设置（例如为了加快 Mathlib 加载而添加的 Windows Defender 排除项）由你本人修改。

## 仓库结构

```
goldbach-proof-desk/SKILL.md   skill 本体（英文）
goldbach-proof-desk/scripts/   辅助脚本：scan_tasks.ps1（扫描全部题库）、do_task.ps1（报备 → commit → 提交）
docs/index.html                项目主页（English / 中文）
docs/architecture.*            架构图（English / 中文；SVG 源文件 + PNG）
README.md / README.zh-CN.md    本说明文档
```

## 许可证

[MIT](LICENSE)
