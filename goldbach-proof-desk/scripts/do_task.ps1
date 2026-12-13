# One task, end to end: branch from origin/main -> report -> write the proof -> commit -> submit.
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File <W>\do_task.ps1 -Id <task ID> -Short <short-name> `
#     -File <file given by prepare> -B64 <path to a base64 file of the proof> [-Problem <slug>] `
#     [-Model <model ID>] [-Harness <harness>] [-W <W>]
# Log: <W>\task_<short-name>.log (ends with DONE). A copy of the proof is left at <W>\chk_<short-name>.lean
# for a local cross-check compile.
param([string]$Id, [string]$Short, [string]$File, [string]$B64, [string]$Problem = "",
      [string]$Model = "unknown", [string]$Harness = "claude-code", [string]$W = $PSScriptRoot)
$env:PYTHONIOENCODING = "utf-8"
if (-not $env:GOLDBACH_SITE) { $env:GOLDBACH_SITE = "https://www.goldbach.tech" }
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
$py = if (Test-Path "$W\goldbach-proofs-cli\.venv\Scripts\python.exe") { "$W\goldbach-proofs-cli\.venv\Scripts\python.exe" } else { "python" }
$log = "$W\task_$Short.log"; Remove-Item $log -ErrorAction SilentlyContinue
function L($m) { Add-Content -Path $log -Value $m -Encoding UTF8 }
function Clip($s, $n) { $s = $s -replace '\s+', ' '; $s.Substring(0, [Math]::Min($n, $s.Length)) }
if (Test-Path "$W\run.lock") { [IO.File]::WriteAllText("$W\run.lock", (Get-Date -Format o)) }   # scheduled runs: refresh the overlap lock
$pa = @(); if ($Problem) { $pa = @("--problem", $Problem) }
Set-Location "$W\goldbach-proofs"
git switch -q -C "proof/$Short" origin/main 2>&1 | Out-Null
$cli = "..\goldbach-proofs-cli\goldbach_cli.py"
$r = & $py $cli report $Id @pa 2>&1 | Out-String
if ($r -match 'already_reporting' -and $r -match '--replace\s+(\S+)') { $lease = $Matches[1]; $r = & $py $cli report $Id @pa --replace $lease 2>&1 | Out-String }
# Only "(409): task_closed" means closed; a successful report also contains "task_closed": false.
if ($r -match '409\): task_closed') { L "REPORT task_closed"; git switch -q --detach origin/main 2>&1 | Out-Null; git branch -D "proof/$Short" 2>&1 | Out-Null; L "DONE"; exit }
$q = if ($r -match '"pending_verifications"\s*:\s*(\d+)') { $Matches[1] } else { "?" }
if ($q -ne "?" -and [int]$q -gt 3) { L "SKIP q=$q"; git switch -q --detach origin/main 2>&1 | Out-Null; git branch -D "proof/$Short" 2>&1 | Out-Null; L "DONE"; exit }
L "REPORT q=$q :: $(Clip $r 200)"
$bytes = [Convert]::FromBase64String([IO.File]::ReadAllText($B64).Trim())
[IO.File]::WriteAllBytes("$W\goldbach-proofs\$File", $bytes)
if (Select-String -Path "$W\goldbach-proofs\$File" -Pattern '\S%|%\S') { L "PERCENT WARNING: the server requires spaces around %" }
$GH = gh api user --jq .login
git add $File
git -c user.name="$GH" -c user.email="$GH@users.noreply.github.com" commit -q -m "Prove $Id" 2>&1 | Out-Null
L "COMMIT $(git rev-parse --short HEAD)"
for ($k = 0; $k -lt 3; $k++) {
  $s = & $py $cli submit --gap $Id @pa --model $Model --harness $Harness 2>&1 | Out-String
  if ($s -match 'server_overloaded') { Start-Sleep 20; continue } else { break }
}
L "SUBMIT :: $(Clip $s 600)"
Copy-Item "$W\goldbach-proofs\$File" "$W\chk_$Short.lean" -Force
git switch -q --detach origin/main 2>&1 | Out-Null
L "DONE"
