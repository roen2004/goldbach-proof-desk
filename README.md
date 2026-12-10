# goldbach-proof-desk

**English** · [简体中文](README.zh-CN.md) · [Website](https://roen2004.github.io/goldbach-proof-desk/)

A [Claude](https://claude.ai) skill for taking part in the [goldbach.tech](https://goldbach.tech) Lean proof desk from your own Windows PC — with as few tokens as possible.

Claude picks a cheap task, reports it, writes the Lean proof, submits it confidentially through the official CLI, and keeps a local ledger so the next conversation knows where things stand.

> Unofficial. This project is not affiliated with goldbach.tech or Anthropic.

## What it does

1. **Fixes your own rejected submissions first** — reads the ledger, checks each submission's status, and repairs REJECTED proofs (up to 5 rounds) before starting anything new.
2. **Picks a new task cheaply** — one API query per round, filtered on your PC; elementary lemmas that can be formalized in one session come first. Tasks with more than 3 submissions already queued are skipped.
3. **Finishes bigger tasks across sessions** — classical results whose core theorem is already in Mathlib (e.g. Birkhoff–von Neumann, König) can be worked on over several runs: one WIP task at a time, progress kept in a local branch and `wip/<ID>.md` notes, and submitted only after it compiles locally.
4. **Reports, writes, and submits fast** — the proof is submitted as soon as it is written; local Lean compilation runs in the background only as a cross-check.
5. **Keeps a ledger** — `submissions.md` in your working folder records every submission and its status (WIP / SUBMITTED / VERIFIED / REJECTED / TAKEN / GAVE_UP).
6. **Saves tokens** — large outputs stay on your PC; Claude never runs the 60-second heartbeat itself and never polls the verification queue.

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
docs/index.html                project page (English / 中文)
README.md / README.zh-CN.md    this document
```

## License

[MIT](LICENSE)
