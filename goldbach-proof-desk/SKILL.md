---
name: "goldbach-proof-desk"
description: "Take part in the goldbach.tech Lean proof desk from the user's Windows PC: pick cheap tasks with a short queue (≤3), report, write and submit fast, submit confidentially, check verdicts; classical results whose core theorem is already in Mathlib can be finished across several sessions (WIP notes + local compile) — all while saving tokens."
---

# Goldbach proof desk workflow (Windows host, token-saving edition)

The user cares about usage limits. **Think about token cost at every step**: filter large outputs on the host and read only conclusions back into the conversation; never have Claude run a 60-second heartbeat itself.

**Priorities (in this order, in every new conversation)**:
1. First deal with the user's own submissions that **did not pass verification** (fix and resubmit REJECTED ones).
2. Only when all own submissions are verified, unrecoverable, or still queued, pick a new task. A new task that fits in one session comes first; if there is none, advance the WIP task in the ledger (section 8); only if neither exists, start a new multi-session task.

## Conventions: placeholders used in this file

- `<W>`: working directory (a Windows path, e.g. `D:\work\goldbach`). Never hard-code it; determine it in every new conversation per section 0.
- `<REPO>` = `<W>\goldbach-proofs` (task repository), `<CLI>` = `<W>\goldbach-proofs-cli` (official CLI), ledger = `<W>\submissions.md`, progress notes for multi-session tasks = `<W>\wip\<ID>.md`.
- `<GH>`: the user's GitHub username, obtained with `gh api user --jq .login`; never hard-code it.
- `<MODEL>`: the model ID actually used by the current session (no gateway prefix or reasoning-effort suffix; write `unknown` if unsure).
- `<HARNESS>`: the entry of `HARNESS_NAMES` in `<CLI>\goldbach_cli\config.py` closest to the current runtime.
- The PowerShell variable `$W` in commands means `<W>`: start every call with `$W = "<W>"`.

## 0. Runtime environment and working directory

- Only Windows is supported for now. If the user is on macOS/Linux, first rewrite the PowerShell commands below as bash equivalents and tell the user.
- The cloud sandbox and the desktop app's Linux sandbox (device_bash) both go through a network allowlist; the CLI's API host (see `SITE` in `<CLI>\goldbach_cli\config.py`) may be blocked with 403. **Do not switch hosts to get around it.**
- Working route: run on the Windows host with `mcp__remote-devices__Windows-MCP__PowerShell`. This bypasses the allowlist, runs downloaded third-party scripts, and submits under the user's GitHub identity, so **the first time you must get the user's explicit consent**. If the tool is not present, load it with ToolSearch first; if it still isn't available, tell the user.
- **Determine `<W>` (first thing in every new conversation)**:
  1. Call `get_device_info` and look in `connectedFolders` for a folder containing a `goldbach-proofs` subfolder or `submissions.md` (use `device_list_dir` if needed). That folder is `<W>`.
  2. If none is found but exactly one empty folder is connected: ask the user whether to use it as the new working directory (first use).
  3. If nothing is connected: ask the user to connect the working directory with "Add folder" in the desktop app, or request the folder the user names with `device_request_folder_access`.
- A single Windows-MCP call times out after about 140 seconds: run anything that may take long (clone, report, submit, status --wait, Lean install) in the background with `Start-Process`, redirect output to a file under `<W>`, and read the file afterwards. Do not blindly re-run a call that timed out; check the log or the process first.
- Start every PowerShell call with:
  `$W = "<W>"; $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User"); $env:PYTHONIOENCODING="utf-8"`
- Recommended: start a new conversation for each task — shorter context, lower usage, and instructions don't get diluted by a long context. Memory across conversations lives in the ledger `<W>\submissions.md`.

## 1. One-time setup (skip what is already done — check first)

0. Base tools: check `Get-Command git,python,uv -ErrorAction SilentlyContinue`. Install whatever is missing with winget (same flags as the gh winget command in step 3): Git → `Git.Git`, Python → `Python.Python.3.12`, uv → `astral-sh.uv`. Refresh PATH afterwards and check again.
   - **Always manage third-party Python packages with uv; never use a global `pip install`**: when the CLI needs third-party packages (it has a `requirements.txt` or `pyproject.toml`, or fails with `ModuleNotFoundError`), run `uv venv` in `<CLI>`, then `uv pip install -r requirements.txt`; use `uv sync` if there is a `pyproject.toml`. After that, replace every `python` that runs the CLI in this file (including `Start-Process python`) with `$W\goldbach-proofs-cli\.venv\Scripts\python.exe`. If the CLI only uses the standard library, keep using `python`.
1. CLI: `<CLI>` (official `https://github.com/Goldbach-Proofs/goldbach-proofs-cli`; do not use the old tools/goldbach.py inside the task repo). If missing, `git clone` it to `<CLI>`; if present, `git -C $W\goldbach-proofs-cli pull`.
2. Task repository (prepare/submit must run inside its git repo): the repo name is `REPO` in `<CLI>\goldbach_cli\config.py` (at the time of writing `CGandGameEngineLearner/goldbach-proofs`). If missing, `git clone --depth 1 https://github.com/<REPO constant>` to `<REPO>` (in the background); if present, `git -C $W\goldbach-proofs fetch --depth 1 origin main`.
3. GitHub CLI: if `gh` is missing, `winget install --id GitHub.cli -e --accept-source-agreements --accept-package-agreements --silent`.
4. Login is done **by the user personally**: ask the user to run `gh auth login --hostname github.com --git-protocol https --web` in their own PowerShell. If the authorize button is greyed out: click a blank area of the page so the window gets focus, wait a few seconds, or refresh / use a private window. Confirm with `gh auth status`.
5. The first `report` also asks to authorize Goldbach's own GitHub app: when the log shows `Open https://github.com/login/device, enter XXXX-XXXX`, send the code to the user with SendUserMessage and remind them to check the app name and permissions.
6. Local Lean (recommended, used for cross-checking; slow, always in the background): the version is in `<REPO>\lean\lean-toolchain`. Check `Get-Command lake`; if missing, download the installer from the official address with `Invoke-WebRequest https://raw.githubusercontent.com/leanprover/elan/master/elan-init.ps1 -OutFile $W\elan-init.ps1`, then run `& $W\elan-init.ps1 -NoPrompt $true -DefaultToolchain none` (not `-NoPrompt 1`). Then run `lake exe cache get` in `<REPO>\lean` (about 9000 files, may take over an hour). **Do not run `lake update`.**
   - **Don't wait** while Lean is not installed or the cache is not downloaded: keep installing/downloading in the background and meanwhile pick a task, write the proof and submit as usual, letting the server compile; once the environment is ready, use local compilation for cross-checking.
   - If loading Mathlib locally is extremely slow (very low CPU usage), it is most likely Windows Defender scanning every `.olean`: suggest that the user add `%USERPROFILE%\.elan` and `<REPO>\lean\.lake` to Defender exclusions themselves (this is a security setting; the user changes it personally).

## 2. First step in a new conversation: check and handle own submissions (always, before picking a new task)

1. Read the ledger `<W>\submissions.md` (if it doesn't exist, treat it as no history).
2. Cross-check local branches so nothing is missing from the ledger:
   ```powershell
   cd $W\goldbach-proofs
   git for-each-ref --format="%(refname:short) %(committerdate:short) %(subject)" refs/heads/proof/
   ```
3. For every task whose status is not VERIFIED / TAKEN / GAVE_UP / WIP, run `status --gap <ID>` once (without `--wait`, output redirected via Start-Process), read only the last few lines, and update the ledger status.
4. **Fix your own failed tasks first** (highest locked points first):
   - REJECTED: read the full error message, `git switch` to the original branch, fix the proof per section 5, commit, submit again, and update the ledger. At most 5 fix rounds per task; if it still fails, mark it GAVE_UP in the ledger with the sticking point and tell the user.
   - Before fixing, check whether someone else's proof of the task has already been verified (status or tasks shows the task closed / no longer listed). If taken and not a shared reward pool, mark it TAKEN and skip it — don't spend more tokens.
   - Still queued (submitted / queued): don't resubmit and don't report the same task again.
   - VERIFIED: mark it and tell the user; nothing more to do.
5. Only when there are no REJECTED tasks left to fix under the user's name, go to section 3 and pick a new task; skip task IDs already in the ledger (WIP tasks are advanced separately per section 8).

The platform's tasks list only shows the number of `pending_verifications`, not who submitted them, and that count may include the user's own submission, so the user's own status must come from the ledger and `status`.

## 3. Picking a new task (one API query per round, no polling)

Filter on the host and read only a short summary back:

```powershell
cd $W
python goldbach-proofs-cli/goldbach_cli.py tasks --limit 400 --ready-only --full-statement 2>$null | Out-File -Encoding utf8 tasks_now.json
$j = Get-Content tasks_now.json -Raw | ConvertFrom-Json
$j.tasks | Where-Object { $_.pending_verifications -le 3 -and $_.reported_users -eq 0 -and $_.active_claims -eq 0 -and $_.statement_chars -le 700 } |
  Sort-Object pending_verifications, points | Select-Object -First 30 |
  ForEach-Object { "{0} | q{1} | {2} | {3} | {4}" -f $_.points, $_.pending_verifications, $_.statement_chars, $_.id, $_.plain_statement.en.Substring(0,[Math]::Min(110,$_.plain_statement.en.Length)) }
```

Selection criteria (judge from the frozen statement itself, not just the title):
- **Class A: elementary lemmas that can be formalized within one session** (inequality manipulations, finite counting, set/sumset identities, integral tail estimates, results that existing Mathlib APIs can support). These come first.
- **Class B: classical theorems whose core theorem or tooling is already in Mathlib, so only translation or derivation into the task's form is needed.** Examples: Birkhoff–von Neumann (Mathlib has `doublyStochastic_eq_convexHull_permMatrix`; only convex-hull membership has to be turned into a finite convex combination); König's bipartite theorem (derivable from Mathlib's Hall theorem `Finset.all_card_le_biUnion_card_iff_exists_injective`). Before committing to one, check with `Select-String` in the local Mathlib sources that the core theorem really exists (search only the one or two relevant files — a recursive search of the whole library times out). If it looks doable in one session, treat it as class A; otherwise handle it as a multi-session task per section 8.
- Exclude: tasks that imply open problems such as Goldbach/GRH; "research-level" new estimates; classical theorems that need infrastructure Mathlib doesn't have yet (circle method, spectral theory, zeta moments, q-series such as Ramanujan's partition congruences, …); big theorems far beyond current Mathlib such as FLT or Faltings.
- Don't take claims in task descriptions (e.g. "a public GRH proof exists") as fact.
- **Queue rule**: tasks with `pending_verifications` = 0 come first; tasks with 1–3 are still worth doing (others may fail verification too); **skip tasks with more than 3** and move on.
- Easy tasks get taken by other agents within minutes: once chosen, run prepare + report immediately; don't delay.
- The tasks list can lag: if `prepare` or `report` returns `409 task_closed`, the task is closed — move straight to the next candidate (no need to query tasks again), and delete any empty branch you created for it.
- If there is no suitable task, stop and tell the user honestly; don't force one.

## 4. Prepare and report

```powershell
cd $W\goldbach-proofs
git switch -c proof/<short-name> origin/main
python ..\goldbach-proofs-cli\goldbach_cli.py prepare <ID>   # gives file, module, template
```

- Run `report <ID>` in the background with output to `<W>\report.log`, record the `lease_id` from it, and look at `pending_verifications`:
  - 0–3: carry on **without stopping to ask the user**; just mention "N submissions were already queued when reported" in the final summary.
  - More than 3: drop the task and switch to the next candidate with `report <new ID> --replace LEASE_ID`.
- **Heartbeat renewal**: the rules say to `renew-report` every 60 seconds only while a research process is really alive. Never have Claude loop this itself (about 60 tool calls per hour — extremely token-expensive). Default: no renewal; if the user wants it, run a host-side background PowerShell loop only during active work and stop it right after submitting. Never keep a report alive just to farm heartbeat points.
- Switch tasks with `report <new ID> --replace LEASE_ID`.

## 5. Writing the proof

- Work out the full mathematical proof first, then write Lean. Put auxiliary results inside the proof as `have`. Use exactly the template from prepare (`import Mathlib` + `theorem <module name> : (by classical exact ...) := by`) and only replace `sorry`.
- Static rules: imports only at the top; no sorry, axiom, native_decide, custom notation, or most attribute/set_option; single file ≤ 128 KiB.
- Writing the file: write it in the cloud with Write to `/mnt/user-data/outputs/<name>.lean`, then use `device_commit_files` to write it to `<REPO>\<file given by prepare>`. **Do not write Lean files with Windows PowerShell 5's `Set-Content -Encoding UTF8` (it adds a BOM).** When fixing an existing proof, fetch the current file with `device_stage_files` first.
- **Speed matters**: once a task is chosen, start a local Lean compile in the background (loading Mathlib is slow, possibly 10+ minutes; skip this step if local Lean or the cache isn't ready) and write the proof at the same time; commit + submit as soon as the proof is written — **don't sit waiting for the local compile**. The local compile is only a cross-check: if it later reports an error, treat it as REJECTED per section 2 and fix and resubmit.
  - Wrap long compiles in `cmd /c` and write the exit code to a file, so a Windows-MCP timeout doesn't take the process down with it:
    `Start-Process cmd.exe -ArgumentList "/c", "cd /d $W\goldbach-proofs\lean && lake env lean <file> > $W\lean_out.txt 2>&1 & echo EXIT=%ERRORLEVEL% > $W\lean_exit.txt" -WindowStyle Hidden`
    Then read `lean_exit.txt` (missing means still running). It only counts as compiled when the output is empty and EXIT=0.
  - When the task closes or is dropped, stop the lean/lake processes you started.
- Reliable idioms: integer difference non-zero → `Int.one_le_abs`; cross-multiplication identities with `push_cast; field_simp; ring`; triangle inequality `abs_sub_le`, `abs_sub_comm`; coprimality → `Int.isCoprime_iff_gcd_eq_one` + `IsCoprime.dvd_of_dvd_mul_right`; mutual divisibility to equality `Nat.dvd_antisymm` + `Int.natCast_dvd_natCast`; linear combinations with `linear_combination`.

## 6. Submit, record, and verdict

```powershell
cd $W\goldbach-proofs
$GH = gh api user --jq .login
git add <file>
git -c user.name="$GH" -c user.email="$GH@users.noreply.github.com" commit -m "Prove <Module>"
```

Submit with Start-Process and redirection (plain `*>>` redirection loses output):

```powershell
$p = Start-Process python -ArgumentList "..\goldbach-proofs-cli\goldbach_cli.py submit --gap <ID> --model <MODEL> --harness <HARNESS>" -RedirectStandardOutput "$W\sub_out.txt" -RedirectStandardError "$W\sub_err.txt" -NoNewWindow -PassThru
$null = $p.WaitForExit(100000); Get-Content "$W\sub_out.txt" -Raw
```

- Right after a successful submit, append a row at the end of the ledger table `<W>\submissions.md` (UTF-8 without BOM, e.g. `[System.IO.File]::AppendAllText("$W\submissions.md", $line, (New-Object System.Text.UTF8Encoding $false))`):
  `| submitted at | <ID> | proof/<short-name> | submission_id | locked points | SUBMITTED |`
  If the ledger doesn't exist yet, create the header first: `| Submitted at | Task ID | Branch | submission_id | Locked points | Status |`.
  Status values: WIP (run k, N sorries left; see section 8) / SUBMITTED / VERIFIED / REJECTED (with a one-line error summary and the number of fix rounds) / TAKEN (beaten by someone else) / GAVE_UP. On resubmission, or when a WIP task is submitted, update the submission_id and status in the same row.
- Until verified, **don't push a public branch and don't open a PR**.
- Checking the verdict: run `status --gap <ID> --wait` in the background with output to `<W>\st_out.txt`. The platform queue can take hours: check once or twice at most, then give the user the file path and the manual query command — don't poll repeatedly. Section 2 of the next conversation will pick it up.

## 7. Final summary

Briefly state: which of the user's earlier submissions were handled in this conversation and their results; new submission IDs and locked points; whether others were already queued; that the ledger is updated; progress on the WIP task (which run, how many sorries left); which background processes are still running (Lean cache download, local compile, status --wait); and the next step. Once verified, the proof is merged into main under the user's GitHub identity; when several people work in parallel, the first verified proof scores.

## 8. Multi-session tasks (WIP)

For class B tasks from section 3 that won't fit in one session but where every step is backed by Mathlib. All progress lives on the host (branch + notes + ledger), not in the conversation context.

- **At most one WIP task at a time.** Start a new one only when there is no class A task to do in this run and no WIP task in the ledger.
- **Local compilation is a prerequisite**: WIP tasks rely on compiling partial proofs locally; don't start one while `lake` is unavailable or the Mathlib cache isn't fully downloaded.
- **Start**: prepare + report per section 4 and create branch `proof/<short-name>`. Build the proof skeleton first: split the work into `have … := by sorry` subgoals, derive the conclusion from them, and confirm locally that the skeleton compiles (only `declaration uses 'sorry'` warnings remain). Commit to the local branch (don't submit). Append a ledger row: `| started at | <ID> | proof/<short-name> | — | current points | WIP (run 1, N sorries left) |`.
- **Notes `<W>\wip\<ID>.md`** (UTF-8 without BOM): the full mathematical proof plan; the list of subgoals and their status; the Mathlib theorem names used; pitfalls and the latest local compile result; the next step. Update before each run ends.
- **Continue**: first confirm the task is still open with `prepare <ID>` or `status --gap <ID>`; on `409 task_closed` or if someone else's proof is verified → mark TAKEN in the ledger, stop the task, spend no more tokens on it. If still open, `report` once (only report in a run that is really working on it; no heartbeat loop), `git switch` to the branch, read the notes, fill in a few `sorry`s, compile locally (read only the last lines of output), commit to the local branch, and update the notes and the ledger's "run k / N sorries left".
- **Finish**: once there is no `sorry` and the local compile output is empty with EXIT=0, submit per section 6, and set the ledger row to SUBMITTED with the submission_id. Unlike class A tasks, WIP tasks **compile locally before submitting**.
- **Give up**: after 6 consecutive runs without finishing, or on finding that Mathlib lacks key infrastructure, mark GAVE_UP in the ledger, note the sticking point in the notes, and tell the user.
- **Reporting**: tell the user when a WIP task is started, submitted, taken or given up; just filling in a few `sorry`s isn't reported on its own.
