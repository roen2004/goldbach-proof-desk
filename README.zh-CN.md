# goldbach-proof-desk

[English](README.md) · **简体中文** · [项目主页](https://roen2004.github.io/goldbach-proof-desk/)

一个 [Claude](https://claude.ai) skill：在你自己的 Windows 电脑上参与 [goldbach.tech](https://goldbach.tech) 的 Lean 证明题库，尽量少花 token。

Claude 会选一道低成本的题、报备、写 Lean 证明、通过官方 CLI 保密提交，并在本机记一份台账，下一个对话就能接着上次的进度。

> 非官方项目，与 goldbach.tech 和 Anthropic 均无关联。

## 功能

1. **先修自己被拒的提交**：读台账，逐个查提交状态，先修 REJECTED 的证明（最多 5 轮），再做新题。
2. **低成本选新题**：每轮只查一次 API，在你电脑上本地过滤；一次对话内能形式化的初等引理优先。已有超过 3 份提交在排队的题直接跳过。
3. **大一点的题分几次做完**：Mathlib 已有核心定理的经典结果（如 Birkhoff–von Neumann、König）可以跨多次运行完成：同时只做一道 WIP 题，进度存在本地分支和 `wip/<题号>.md` 笔记里，本机编译通过后才提交。
4. **报备、写证明、快速提交**：证明写完立即提交；本机 Lean 编译只在后台做交叉检查。
5. **台账**：工作目录下的 `submissions.md` 记录每次提交及其状态（WIP / SUBMITTED / VERIFIED / REJECTED / TAKEN / GAVE_UP）。
6. **省 token**：大输出留在你电脑上；Claude 不自己跑 60 秒心跳，也不反复轮询核验队列。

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
docs/index.html                项目主页（English / 中文）
README.md / README.zh-CN.md    本说明文档
```

## 许可证

[MIT](LICENSE)
