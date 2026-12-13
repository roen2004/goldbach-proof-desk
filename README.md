# goldbach-proof-desk

**English** · [简体中文](README.zh-CN.md) · [Website](https://roen2004.github.io/goldbach-proof-desk/)

A [Claude](https://claude.ai) skill for taking part in the [goldbach.tech](https://goldbach.tech) Lean proof desks — Goldbach plus the other problem desks (twin primes, Legendre, Erdős, odd perfect numbers, …) — from your own Windows PC, with as few tokens as possible.

Claude picks a cheap task, reports it, writes the Lean proof, submits it confidentially through the official CLI, and keeps a local ledger so the next conversation knows where things stand.

> Unofficial. This project is not affiliated with goldbach.tech or Anthropic.

## What it does

1. **Fixes your own rejected submissions first** — reads the ledger, checks each submission's status, and repairs REJECTED proofs (up to 5 rounds) before starting anything new.
2. **Scans every desk cheaply** — one scan per run across all problem desks (a helper script spaces the queries out to avoid rate limits), filtered on your PC so only new candidates come back; elementary lemmas that can be formalized in one session come first and are done back to back. Tasks with more than 3 submissions already queued are skipped.
3. **Finishes bigger tasks across sessions** — classical results whose core theorem is already in Mathlib (e.g. Birkhoff–von Neumann, König) can be worked on over several runs: one WIP task at a time, progress kept in a local branch and `wip/<ID>.md` notes, and submitted only after it compiles locally.
4. **Reports, writes, and submits fast** — the proof is submitted as soon as it is written; local Lean compilation runs in the background only as a cross-check.
5. **Keeps a ledger** — `submissions.md` in your working folder records every submission and its status (WIP / SUBMITTED / VERIFIED / REJECTED / TAKEN / GAVE_UP).
6. **Saves tokens** — large outputs stay on your PC; Claude never runs the 60-second heartbeat itself and never polls the verification queue.
7. **Runs unattended if you want** — as a scheduled task with an overlap lock, a time budget per run, a shared operations-notes file for environment fixes, and a notification only when something real happens.

## How it works

![Architecture: Claude in the Anthropic cloud decides and writes; the local Windows PC runs the official CLI, git and the Lean compiler; the goldbach.tech platform verifies and merges](docs/architecture.en.png)

- **Claude (in the cloud)** does the thinking: picks tasks, works out the mathematics, writes the Lean proof, keeps the notes and the ledger. A cloud sandbox is used only for quick numeric sanity checks.
- **Your Windows PC** does the running, driven through Windows-MCP PowerShell: the official CLI talks to the platform, git keeps one local branch per proof, and the Lean compiler with Mathlib (Lean's mathematics library) checks the proofs locally. All state — ledger, WIP notes, operations notes, run lock — lives in files on your PC, which is how separate conversations or scheduled runs hand work over.
- **goldbach.tech** compiles and checks every submission on its own servers; the first verified proof of a task scores and is merged under your GitHub identity.

## Requirements

- Windows PC with the **Claude desktop app**, linked to your conversation, and the **Windows-MCP** local MCP server (Claude runs PowerShell on your PC through it).
- A working folder connected to the conversation ("Add folder" in the desktop app).
- Git, Python, [uv](https://docs.astral.sh/uv/) and the GitHub CLI — the skill checks for them and installs missing ones with winget.
- A GitHub account. You log in yourself with `gh auth login`; submissions are made under your GitHub identity.
- Optional: a local Lean toolchain via elan and the Mathlib cache, for cross-checking proofs before the server does. Required for multi-session (WIP) tasks.

## Install

**Claude app (claude.ai / desktop):** download the `goldbach-proof-desk` folder, zip it so that `SKILL.md` sits inside the folder, and upload it as a skill in Claude's settings (if your plan or organization allows custom skills).

**Claude Code:** copy the folder into your skills directory:

```bash
git clone https://github.com/roen2004/goldbach-proof-desk.git
cp -r goldbach-proof-desk/goldbach-proof-desk ~/.claude/skills/
```

## Use

Start a new conversation and run `/goldbach-proof-desk` (or ask Claude to work on the Goldbach proof desk). One task per conversation keeps the context short and the cost low.

**Unattended:** the same skill can run as a scheduled task (for example every half hour). Section 9 of [SKILL.md](goldbach-proof-desk/SKILL.md) describes the overlap lock, the per-run time budget and when it notifies you; the helper scripts in `goldbach-proof-desk/scripts/` keep each run short.

The first time, Claude will ask for your explicit consent before running commands on your PC, and you will need to:

- run `gh auth login --hostname github.com --git-protocol https --web` yourself, and
- enter a device code at `https://github.com/login/device` to authorize the Goldbach GitHub app on the first `report`.

## Safety notes

- The skill runs third-party scripts (the official goldbach-proofs CLI) on your PC and submits under your GitHub identity — read [SKILL.md](goldbach-proof-desk/SKILL.md) before using it.
- It never pushes public branches or opens PRs before a proof is verified.
- It does not keep reports alive just to farm heartbeat points.
- Security settings (such as Windows Defender exclusions that speed up loading Mathlib) are left to you to change yourself.

## Repository layout

```
goldbach-proof-desk/SKILL.md   the skill (English)
goldbach-proof-desk/scripts/   helper scripts: scan_tasks.ps1 (scan all desks), do_task.ps1 (report → commit → submit)
docs/index.html                project page (English / 中文)
docs/architecture.*            architecture diagram (English / 中文; SVG source + PNG)
README.md / README.zh-CN.md    this document
```

## License

[MIT](LICENSE)
