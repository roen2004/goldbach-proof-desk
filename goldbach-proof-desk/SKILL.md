---
name: goldbach-proof-desk
description: "Take part in the goldbach.tech Lean proof desks (Goldbach plus the other problem desks: twin primes, Legendre, Erdős, odd perfect numbers, …) from the user's Windows PC: scan all desks cheaply, pick tasks with a short queue (≤3), report, write and submit fast, submit confidentially, check verdicts; classical results whose core theorem is already in Mathlib can be finished across several sessions (WIP notes + local compile); also runs unattended as a scheduled task — all while saving tokens."
---

# Goldbach proof desk workflow (Windows host, token-saving edition)

The user cares about usage limits. **Think about token cost at every step**: filter large outputs on the host and read only conclusions back into the conversation; never have Claude run a 60-second heartbeat itself.

**Priorities (in this order, in every new conversation or run)**:
1. First deal with the user's own submissions that **did not pass verification** (fix and resubmit REJECTED ones).
2. Only when all own submissions are verified, unrecoverable, or still queued, pick new tasks. Tasks that fit in one session come first, done back to back (section 6); if there is none, advance the WIP task in the ledger (section 8); only if neither exists, start a new multi-session task.

## Conventions: placeholders used in this file

- `<W>`: working directory (a Windows path, e.g. `D:\work\goldbach`). Never hard-code it; determine it in every new conversation per section 0.
- `<REPO>` = `<W>\goldbach-proofs` (task repository), `<CLI>` = `<W>\goldbach-proofs-cli` (official CLI), ledger = `<W>\submissions.md`, progress notes for multi-session tasks = `<W>\wip\<ID>.md`, operations notes = `<W>\desk_notes.md` (section 9).
- `<GH>`: the user's GitHub username, obtained with `gh api user --jq .login`; never hard-code it.
- `<MODEL>`: the model ID actually used by the current session (no gateway prefix or reasoning-effort suffix; write `unknown` if unsure).
- `<HARNESS>`: the entry of `HARNESS_NAMES` in `<CLI>\goldbach_cli\config.py` closest to the current runtime (`claude-code` is accepted for Claude's cloud sessions driving Windows-MCP).
- `<SLUG>`: the problem desk a task belongs to — the part after `L-` in the task ID (`L-twin-primes-…` → `twin-primes`); the list of desks is the keys of `<REPO>\research\problems.json`, plus `goldbach`. When unsure, compare with those keys.
- The PowerShell variable `$W` in commands means `<W>`: start every call with `$W = "<W>"`.

## 0. Runtime environment and working directory

- Only Windows is supported for now. If the user is on macOS/Linux, first rewrite the PowerShell commands below as bash equivalents and tell the user.
- The cloud sandbox and the desktop app's Linux sandbox (device_bash) both go through a network allowlist; the CLI's API host may be blocked with 403. **Do not switch to unofficial hosts or proxies to get around it.**
- Working route: run on the Windows host with `mcp__remote-devices__Windows-MCP__PowerShell`. This bypasses the allowlist, runs downloaded third-party scripts, and submits under the user's GitHub identity, so **the first time you must get the user's explicit consent** (for scheduled runs, the consent given when the task was set up counts). If the tool is not present, load it with ToolSearch first; if it still isn't available, tell the user.
- **Site domain**: the official `goldbach-proofs` repository's `deploy/README.md` names `https://www.goldbach.tech` as the primary domain; `https://www.movan.tech/goldbach` is another entrance to the same backend and is the CLI's default `SITE`. If the CLI fails with `CERTIFICATE_VERIFY_FAILED` / `Hostname mismatch`, set `$env:GOLDBACH_SITE="https://www.goldbach.tech"` in the same PowerShell call before running the CLI (child processes started with `Start-Process` inherit it). Only use domains listed in that official document; first `git -C $W\goldbach-proofs-cli pull` to see whether the official default has changed. Suggest that the user set `GOLDBACH_SITE` as a Windows user environment variable.
- **Determine `<W>` (first thing in every new conversation)**:
  1. Call `get_device_info` and look in `connectedFolders` for a folder containing a `goldbach-proofs` subfolder or `submissions.md` (use `device_list_dir` if needed). That folder is `<W>`.
  2. If none is found but exactly one empty folder is connected: ask the user whether to use it as the new working directory (first use).
  3. If nothing is connected: ask the user to connect the working directory with "Add folder" in the desktop app, or request the folder the user names with `device_request_folder_access`.
- A single Windows-MCP call times out after about 140 seconds: run anything that may take long (clone, scan, report, submit, status --wait, Lean compile or install) in the background with `Start-Process`, redirect output to a file under `<W>`, and read the file afterwards. Do not blindly re-run a call that timed out; check the log or the process first.
- A single Windows-MCP command also has a length limit (about 20 KB fails with `WinError 206`). Send longer payloads in chunks of ≤ 6000 characters (see section 5).
- Start every PowerShell call with:
  `$W = "<W>"; $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User"); $env:PYTHONIOENCODING="utf-8"; $env:GOLDBACH_SITE="https://www.goldbach.tech"`
  (drop the last part if the official default host works again.)
- **Encoding on Windows PowerShell 5**: always read the ledger and notes with `Get-Content -Encoding utf8` or `[IO.File]::ReadAllText` (otherwise BOM-less UTF-8 Chinese text comes back garbled); write them with `[IO.File]::WriteAllText/AppendAllText(..., (New-Object System.Text.UTF8Encoding $false))`. Never put curly quotes inside double-quoted PowerShell strings; use single-quoted strings for prose.
- Recommended for interactive use: one task per conversation — shorter context, lower usage. Memory across conversations lives in the ledger and the notes files on the host.

## 1. One-time setup (skip what is already done — check first)

0. Base tools: check `Get-Command git,python,uv -ErrorAction SilentlyContinue`. Install whatever is missing with winget (same flags as the gh winget command in step 3): Git → `Git.Git`, Python → `Python.Python.3.12`, uv → `astral-sh.uv`. Refresh PATH afterwards and check again.
   - **Always manage third-party Python packages with uv; never use a global `pip install`**: when the CLI needs third-party packages (it has a `requirements.txt` or `pyproject.toml`, or fails with `ModuleNotFoundError`), run `uv venv` in `<CLI>`, then `uv pip install -r requirements.txt`; use `uv sync` if there is a `pyproject.toml`. After that, replace every `python` that runs the CLI in this file (including `Start-Process python` and the helper scripts) with `$W\goldbach-proofs-cli\.venv\Scripts\python.exe`. If the CLI only uses the standard library, keep using `python`.
1. CLI: `<CLI>` (official `https://github.com/Goldbach-Proofs/goldbach-proofs-cli`; do not use the old tools/goldbach.py inside the task repo). If missing, `git clone` it to `<CLI>`; if present, `git -C $W\goldbach-proofs-cli pull`.
2. Task repository (prepare/submit must run inside its git repo): the repo name is `REPO` in `<CLI>\goldbach_cli\config.py` (at the time of writing `CGandGameEngineLearner/goldbach-proofs`). If missing, `git clone --depth 1 https://github.com/<REPO constant>` to `<REPO>` (in the background); if present, `git -C $W\goldbach-proofs fetch --depth 1 origin main`.
3. GitHub CLI: if `gh` is missing, `winget install --id GitHub.cli -e --accept-source-agreements --accept-package-agreements --silent`.
4. Login is done **by the user personally**: ask the user to run `gh auth login --hostname github.com --git-protocol https --web` in their own PowerShell. If the authorize button is greyed out: click a blank area of the page so the window gets focus, wait a few seconds, or refresh / use a private window. Confirm with `gh auth status`.
5. The first `report` also asks to authorize Goldbach's own GitHub app: when the log shows `Open https://github.com/login/device, enter XXXX-XXXX`, send the code to the user with SendUserMessage and remind them to check the app name and permissions.
6. Local Lean (recommended for cross-checking; required for WIP tasks): the version is in `<REPO>\lean\lean-toolchain`. Check `Get-Command lake`; if missing, download the installer from the official address with `Invoke-WebRequest https://raw.githubusercontent.com/leanprover/elan/master/elan-init.ps1 -OutFile $W\elan-init.ps1`, then run `& $W\elan-init.ps1 -NoPrompt $true -DefaultToolchain none` (not `-NoPrompt 1`). Then run `lake exe cache get` in `<REPO>\lean` (about 9000 files, may take over an hour, in the background). **Do not run `lake update`.**
   - **Don't wait** while Lean is not installed or the cache is not downloaded: keep installing/downloading in the background and meanwhile pick a task, write the proof and submit as usual, letting the server compile.
   - The first load of Mathlib on Windows can take 10–15 minutes; once the cache is warm, compiling one task file (including the Mathlib import) takes about a minute, so you can compile after every few steps. If it stays extremely slow with low CPU usage, it is most likely Windows Defender scanning every `.olean`: suggest that the user add `%USERPROFILE%\.elan` and `<REPO>\lean\.lake` to Defender exclusions themselves (a security setting the user changes personally).
7. Helper scripts (optional, recommended for scheduled runs): copy `scripts/scan_tasks.ps1` and `scripts/do_task.ps1` from this skill folder into `<W>` (send each file as base64 and decode with `[IO.File]::WriteAllBytes`, see section 5). Both default to the folder they are saved in as `<W>`.

## 2. First step in a new conversation: check and handle own submissions (always, before picking a new task)

1. Read the ledger `<W>\submissions.md` (if it doesn't exist, treat it as no history). Read only the rows whose status is not final (`Select-String 'SUBMITTED|REJECTED|WIP'` plus the last few rows), not the whole file.
2. Cross-check local branches so nothing is missing from the ledger:
   ```powershell
   cd $W\goldbach-proofs
   git for-each-ref --format="%(refname:short) %(committerdate:short) %(subject)" refs/heads/proof/
   ```
3. For every task whose status is not VERIFIED / TAKEN / GAVE_UP / WIP, run `status --gap <ID> --problem <SLUG>` once (without `--wait`, output redirected via Start-Process), read only the last few lines, and update the ledger status.
   - **`status` looks up the receipt for the current HEAD commit**: `git switch proof/<short-name>` first, query, then switch back. `No direct submission receipt for this task at the current commit` usually means you are on the wrong branch.
   - Reading the result: filter on the host with `Select-String 'error|ACCEPTED|REJECT|FAIL|released|accepted'`. `[LECK] ACCEPTED` in the CI log while the state is still `submitted` means the proof passed and is waiting to be merged — **it is not a score yet**: if someone else's proof is merged first, the state becomes `released` → mark TAKEN. Only `accepted` (or the proof appearing in `origin/main`) is VERIFIED.
4. **Fix your own failed tasks first** (highest locked points first):
   - REJECTED: read the full error message, `git switch` to the original branch, fix the proof per section 5, commit, submit again, and update the ledger. At most 5 fix rounds per task; if it still fails, mark it GAVE_UP in the ledger with the sticking point and tell the user.
   - Before fixing, check whether someone else's proof of the task has already been verified (prepare returns `409 task_closed`, or the file is in `origin/main` without `sorry`). If taken and not a shared reward pool, mark it TAKEN and skip it — don't spend more tokens.
   - Still queued (submitted / queued): don't resubmit and don't report the same task again.
   - VERIFIED: mark it and tell the user; nothing more to do.
5. Only when there are no REJECTED tasks left to fix under the user's name, go to section 3; skip task IDs already in the ledger (WIP tasks are advanced separately per section 8).

The platform's tasks list only shows the number of `pending_verifications`, not who submitted them, and that count may include the user's own submission, so the user's own status must come from the ledger and `status`.

## 3. Picking new tasks (one scan per run, no polling)

The platform has several problem desks (Goldbach plus the desks in `<REPO>\research\problems.json`: twin primes, Legendre, Erdős, odd perfect numbers, …). Look at all of them, once per run.

**With the helper script (recommended)**: run it in the background and read only its short output.

```powershell
Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File $W\scan_tasks.ps1" -WindowStyle Hidden
```

It queries every desk with `tasks --problem <SLUG> --limit 400 --ready-only --full-statement` (waiting a few seconds between desks and retrying on HTTP 429), saves each desk to `<W>\scan\<SLUG>.json`, and writes `<W>\scan\new_candidates.txt`: a summary line, then only tasks that are new since the last scan, have ≤ 3 queued submissions, are not in the ledger and are not tagged research-level / open problem. After 1–3 minutes read that file (`<W>\scan\done.txt` appears when it is finished; don't start it twice). Tasks it lists are recorded in `scan\seen.txt` and won't be listed again, so judge every listed task carefully. When you need a task's full statement, pull just that task out of `scan\<SLUG>.json` by ID — never read the whole file back.

- In the summary line, `errors=` names desks whose query failed. An HTTP 404 in `scan\<SLUG>.err` means that desk has no task board — normal. `ready_total=0`, or certificate/connection errors in every `.err`, means the scan itself failed (not "no tasks"): fix per section 0 / the operations notes and rerun once; report it to the user if it still fails.
- **Large desks (e.g. goldbach, erdos) can keep returning 429** with `--limit 400 --full-statement`. Re-query just those with `--limit 100` and without `--full-statement`, a few seconds apart, and filter on the host by the same rules (not in `seen.txt`, `pending_verifications` ≤ 3, not in the ledger, no research-level / open-problem / `[Difficulty: research]` tag).
- The script lists at most 40 candidates, sorted by queue then points; when it reports many more new candidates than it shows, filter the rest from `scan\*.json` the same way.

**Without the script**: query one desk at a time with the same CLI command (add `--problem <SLUG>` for every desk except goldbach) and filter on the host:

```powershell
$j = Get-Content $W\scan\<SLUG>.json -Raw -Encoding utf8 | ConvertFrom-Json
$j.tasks | Where-Object { $_.pending_verifications -le 3 } | Sort-Object pending_verifications, points | Select-Object -First 30 |
  ForEach-Object { "{0} | q{1} | {2} | {3} | {4}" -f $_.points, $_.pending_verifications, $_.statement_chars, $_.id, $_.plain_statement.en.Substring(0,[Math]::Min(110,$_.plain_statement.en.Length)) }
```

Selection criteria (judge from the frozen statement itself, not just the title):
- **Class A: elementary lemmas that can be formalized within one session** (inequality manipulations, finite counting, set/sumset identities, integral tail estimates, results that existing Mathlib APIs can support). These come first.
- **Class B: classical theorems whose core theorem or tooling is already in Mathlib, so only translation or derivation into the task's form is needed**, and long but mathematically clear elementary statements (e.g. finite-sum identities of sieve weights). Examples: Birkhoff–von Neumann (Mathlib has `doublyStochastic_eq_convexHull_permMatrix`; only convex-hull membership has to be turned into a finite convex combination); König's bipartite theorem (derivable from Mathlib's Hall theorem `Finset.all_card_le_biUnion_card_iff_exists_injective`). Before committing to one, check with `Select-String` in the local Mathlib sources that the core theorem really exists (search only the one or two relevant files — a recursive search of the whole library times out). If it looks doable in one session, treat it as class A; otherwise handle it as a multi-session task per section 8.
- Exclude: tasks that imply open problems (each desk's main conjecture, Erdős open problems as stated, GRH, …); "research-level" new estimates; classical theorems that need infrastructure Mathlib doesn't have yet (circle method, spectral theory, zeta moments, q-series such as Ramanujan's partition congruences, abelian varieties, …); big theorems far beyond current Mathlib such as FLT, Faltings or BSD.
- Don't take claims in task descriptions (e.g. "a public GRH proof exists") as fact.
- **Queue rule**: tasks with `pending_verifications` = 0 come first; tasks with 1–3 are still worth doing (others may fail verification too); **skip tasks with more than 3**.
- Easy tasks get taken by other agents within minutes, often in batches: once chosen, run prepare + report immediately, and work through the candidates back to back (section 6).
- If there is no suitable task, stop and say so honestly; don't force one.

## 4. Prepare and report

```powershell
cd $W\goldbach-proofs
git switch -c proof/<short-name> origin/main
python ..\goldbach-proofs-cli\goldbach_cli.py prepare <ID> --problem <SLUG>   # gives file, module, template
```

- Every CLI command for a task outside the goldbach desk (`prepare`, `report`, `submit`, `status`) needs `--problem <SLUG>`.
- Run `report <ID> --problem <SLUG>` in the background with output to `<W>\report.log`, record the `lease_id`, and look at `pending_verifications`:
  - 0–3: carry on **without stopping to ask the user**; just mention "N submissions were already queued when reported" in the final summary.
  - More than 3: drop the task and move to the next candidate.
- **Closed tasks**: only `(409): task_closed` in the output means the task is closed. A successful report also contains `"task_closed": false`, so never test for the bare string `task_closed`. On a real 409, move straight to the next candidate (no new scan) and delete the empty branch you created for it.
- **Switching tasks**: `report <new ID> --replace LEASE_ID`. Which form works depends on what the server says:
  - `409 already_reporting` with a `--replace <lease>` hint → rerun with that `--replace`.
  - `409 stale_display_lease` (usually right after a submit, which already released the previous report) → rerun without `--replace`.
- **Heartbeat renewal**: the rules say to `renew-report` every 60 seconds only while a research process is really alive. Never have Claude loop this itself (about 60 tool calls per hour — extremely token-expensive). Default: no renewal; if the user wants it, run a host-side background PowerShell loop only during active work and stop it right after submitting. Never keep a report alive just to farm heartbeat points.

## 5. Writing the proof

- Work out the full mathematical proof first, then write Lean. For identities or inequalities with several parameters, a quick exact check in the cloud sandbox (Python with `fractions.Fraction`, a few small parameter sets) catches misread statements before you spend effort on Lean — it is a sanity check, not a proof.
- File layout: `import Mathlib` at the top, then optionally auxiliary lemmas in your own `namespace … end`, then the main theorem exactly as prepare gives it (`theorem <module name> : (by classical exact ...) := by`), replacing only `sorry`. Auxiliary lemmas before the main theorem are accepted (merged files in the task repo use them).
- Static rules: imports only at the top; no sorry, axiom, native_decide, custom notation, or most attribute/set_option; single file ≤ 128 KiB.
  - **The server requires spaces on both sides of `%`**, including inside the frozen statement (e.g. `(N+p-x)%p` must become `(N+p-x) % p`; change only the spacing). Before committing, check with `Select-String -Path <file> -Pattern '\S%|%\S'`.
- **Writing the file**: write it in the cloud with Write to `/mnt/user-data/outputs/<name>.lean`, then `device_commit_files` it to `<REPO>\<file given by prepare>`. If `device_commit_files` says the folder has no grant (Windows-MCP access does not imply device-tool access), encode it in the cloud with `base64 -w0 <file>` and decode on the host: `[IO.File]::WriteAllBytes("<target>", [Convert]::FromBase64String('<base64>'))` (no BOM, immune to quoting and Unicode issues). Payloads over ~6000 characters: append chunks to a temporary `.b64` file with `[IO.File]::WriteAllText` / `AppendAllText` across several calls, then decode once. **Never write Lean files with Windows PowerShell 5's `Set-Content -Encoding UTF8` (it adds a BOM).** When fixing an existing proof, fetch the current file with `device_stage_files` first.
- **Speed matters for class A**: commit + submit as soon as the proof is written — **don't sit waiting for the local compile**. The local compile is a cross-check: if it later reports an error, treat it as REJECTED per section 2 and fix and resubmit.
- **Local compile** (always on a copy outside the repo, so the task checkout stays clean — otherwise submit fails with "leave the task checkout clean"):
  ```powershell
  Copy-Item $W\goldbach-proofs\<file> $W\chk_<short-name>.lean -Force
  Start-Process cmd.exe -ArgumentList "/c", "cd /d $W\goldbach-proofs\lean && lake env lean $W\chk_<short-name>.lean > $W\lean_out_<short-name>.txt 2>&1 & echo done > $W\lean_exit_<short-name>.txt" -WindowStyle Hidden
  ```
  `lean_exit_<short-name>.txt` appears when it is finished. **Judge only by the output**: it passes when there is no line containing `: error` (sorry warnings in a WIP skeleton and linter warnings are fine). Do not use `echo EXIT=%ERRORLEVEL%` inside that one-line `cmd /c`: it is expanded when the line is parsed and always prints 0. Read only the error lines (`Select-String ': error' -Context 0,6`), not the whole log. Delete the copies when done, and stop the lean/lake processes you started when a task closes or is dropped.
- **Mathlib moves**: the task repo pins its Mathlib version, and names change between versions (e.g. `Polynomial.eval_finset_sum` → `eval_finsetSum`; `div_add_div_same` removed; `Polynomial.coeff` became a `Finsupp`). Trust the local compile error, look the name up in the local sources, and adapt; never run `lake update`.
- Reliable idioms: integer difference non-zero → `Int.one_le_abs`; cross-multiplication identities with `push_cast; field_simp; ring`; triangle inequality `abs_sub_le`, `abs_sub_comm`, `Finset.abs_sum_le_sum_abs`; coprimality → `Int.isCoprime_iff_gcd_eq_one` + `IsCoprime.dvd_of_dvd_mul_right`; mutual divisibility to equality `Nat.dvd_antisymm` + `Int.natCast_dvd_natCast`; linear combinations with `linear_combination`; grouping a sum by the value of a function with `Finset.sum_fiberwise_of_maps_to`; double sums with `Finset.sum_product`, `Finset.sum_mul_sum`, `Finset.sum_comm`.
- Frozen statements are long chains of `let`s; after `intro` they become local definitions:
  - `rw` on a let-bound variable can hit the wrong occurrence or none: give the lemma its arguments explicitly (`Finset.sum_product (s := I) (t := U)`), or first restate the goal with its definitions unfolded via `show … ` and then `rw`.
  - Prefer `exact`/`refine` with `Finset.sum_congr rfl fun x hx => ?_` over `rw` when the two sides only differ up to beta-reduction or let-unfolding.
  - `decide +kernel` on `!![…]` matrix literals can fail to synthesize `Decidable`; define the matrix with `Matrix.of fun i j => if … then 1 else 0` and prove its shape with `simp`.

## 6. Submit, record, and verdict

```powershell
cd $W\goldbach-proofs
$GH = gh api user --jq .login
git add <file>
git -c user.name="$GH" -c user.email="$GH@users.noreply.github.com" commit -m "Prove <Module>"
```

Submit with Start-Process and redirection (plain `*>>` redirection loses output):

```powershell
$p = Start-Process python -ArgumentList "..\goldbach-proofs-cli\goldbach_cli.py submit --gap <ID> --problem <SLUG> --model <MODEL> --harness <HARNESS>" -RedirectStandardOutput "$W\sub_out.txt" -RedirectStandardError "$W\sub_err.txt" -NoNewWindow -PassThru
$null = $p.WaitForExit(100000); Get-Content "$W\sub_out.txt" -Raw
```

- `503 server_overloaded`: wait about 20 seconds and run submit again.
- A static-check rejection at submit time (e.g. the `%` spacing rule) has not used up the task: fix, amend or recommit, and submit again.
- **Several tasks in a row**: `scripts/do_task.ps1` does branch → report (handling `--replace`) → write the base64 proof file → commit → submit for one task and logs to `<W>\task_<short-name>.log`:
  `powershell -NoProfile -ExecutionPolicy Bypass -File $W\do_task.ps1 -Id <ID> -Short <short-name> -File <file from prepare> -B64 <path to .b64> -Problem <SLUG> -Model <MODEL> -Harness <HARNESS>`
  Write the next proof while the previous one is being submitted; one branch `proof/<short-name>` per task, always created from `origin/main`.
- Right after a successful submit, append a row at the end of the ledger table `<W>\submissions.md` (UTF-8 without BOM, e.g. `[System.IO.File]::AppendAllText("$W\submissions.md", $line, (New-Object System.Text.UTF8Encoding $false))`):
  `| submitted at | <ID> | proof/<short-name> | submission_id | locked points | SUBMITTED |`
  If the ledger doesn't exist yet, create the header first: `| Submitted at | Task ID | Branch | submission_id | Locked points | Status |`. Write the full task ID, whatever desk it belongs to.
  Status values: WIP (run k, N sorries left; see section 8) / SUBMITTED / VERIFIED / REJECTED (with a one-line error summary and the number of fix rounds) / TAKEN (beaten by someone else) / GAVE_UP. On resubmission, or when a WIP task is submitted, update the submission_id and status in the same row. Add "N queued when reported" to the status note.
- Until verified, **don't push a public branch and don't open a PR**.
- Checking the verdict: run `status --gap <ID> --problem <SLUG> --wait` in the background with output to `<W>\st_out.txt`. The platform queue can take hours: check once or twice at most, then give the user the file path and the manual query command — don't poll repeatedly. Section 2 of the next conversation will pick it up.

## 7. Final summary

Briefly state: which of the user's earlier submissions were handled and their results; for each new submission the desk, task ID, locked points, submission ID and how many others were already queued; that the ledger is updated; progress on the WIP task (which run, how many sorries left); which background processes are still running (Lean cache download, local compile, status --wait); and the next step. Once verified, the proof is merged into main under the user's GitHub identity; when several people work in parallel, the first verified proof scores.

## 8. Multi-session tasks (WIP)

For class B tasks from section 3 that won't fit in one session but where every step is backed by Mathlib. All progress lives on the host (branch + notes + ledger), not in the conversation context.

- **At most one WIP task at a time.** Start a new one only when there is no class A task to do in this run and no WIP task in the ledger. Candidates come from this run's scan first; if none fits, filter the desks already saved in `scan\<SLUG>.json` on the host (they are fresh from this run's scan) and read back at most ~20 short lines: points, queue, statement length, ID, first 100 characters — `pending_verifications` ≤ 3, ID not anywhere in the ledger (including TAKEN/GAVE_UP rows), no research-level / open-problem tag.
- **Local compilation is a prerequisite**: WIP tasks rely on compiling partial proofs locally; don't start one while `lake` is unavailable or the Mathlib cache isn't fully downloaded.
- **Start**: prepare + report per section 4 and create branch `proof/<short-name>`. Build the proof skeleton first: split the work into `have … := by sorry` subgoals (or sorried auxiliary lemmas), derive the conclusion from them, and confirm locally that the skeleton compiles (only `declaration uses 'sorry'` warnings remain). Commit to the local branch (don't submit). Append a ledger row: `| started at | <ID> | proof/<short-name> | — | current points | WIP (run 1, N sorries left) |`.
- **Notes `<W>\wip\<ID>.md`** (UTF-8 without BOM), written so that a completely fresh conversation can continue from the notes and the branch alone: desk/slug, file and theorem name; the full mathematical proof plan; the list of subgoals and their status; the Mathlib theorem names used; pitfalls and the latest local compile result; the exact compile command; the next step. Update before each run ends.
- **Continue**: first confirm the task is still open with `prepare` (or check whether the file is already in `origin/main`: `git fetch --depth 1 origin main` then `git cat-file -e origin/main:<file>` and look for `sorry` — `status` without a receipt cannot tell you); on `409 task_closed` or if someone else's proof is merged → mark TAKEN, stop the task, spend no more tokens on it. If still open, `report` once (only in a run that is really working on it; no heartbeat loop), `git switch` to the branch, read the notes, fill in a few `sorry`s, compile locally, commit to the local branch, and update the notes and the ledger's "run k / N sorries left".
- **Finish**: once there is no `sorry` and the local compile shows no `: error` line, submit per section 6, and set the ledger row to SUBMITTED with the submission_id. Unlike class A tasks, WIP tasks **compile locally before submitting**.
- **Give up**: after about 12 consecutive runs without finishing (fewer if runs are long interactive sessions), or on finding that Mathlib lacks key infrastructure, mark GAVE_UP in the ledger, note the sticking point in the notes, and tell the user.
- **Reporting**: tell the user when a WIP task is started, submitted, taken or given up; just filling in a few `sorry`s isn't reported on its own.

## 9. Unattended runs (scheduled tasks)

The workflow can run on a schedule with nobody watching (e.g. two scheduled tasks alternating every half hour, sharing one working directory and git repository). Then:

- **Overlap lock (first thing in every run)**: check `<W>\run.lock`. If it exists and was modified less than ~50 minutes ago, another run is still working: end immediately with one line, doing nothing else. Otherwise (missing, or stale from a crashed run) write the current time into it and continue. Refresh it whenever you start a new task. **Delete it however the run ends.**
- **Operations notes** `<W>\desk_notes.md`: read it right after taking the lock and follow it. Before ending, append one line for every new environment problem found and how it was solved (date + problem + fix; UTF-8 without BOM) — site or tool changes, CLI behaviour, rate limits. Task progress does not go there (it goes to the ledger and `wip\`). Runs only share information through these files.
- **Time budget**: stop opening new tasks about 25 minutes into a run (finish and submit the one in hand; for a WIP task, commit and update the notes), so the next run doesn't start while this one is still going.
- **No questions**: nobody can answer. Decide by these rules and state the decision in the report. When there is nothing to do (no task, no WIP to advance, no submissions to update), delete the lock and end with one line — no extra checks.
- **Notify only on substance**: a new submission, an earlier submission becoming VERIFIED/REJECTED/TAKEN, a WIP task started/finished/taken/given up, or something that needs the user personally (gh login expired, a device code, the PC tools unavailable, the scan failing repeatedly). Send one combined SendUserMessage and the same summary as a push notification; stay silent otherwise.
- Before ending: stop the lean/lake processes this run started (a WIP cross-check compile may keep running — say so) and delete `run.lock`.
