# Scan every goldbach.tech problem desk once and list only new candidate tasks.
# Usage (run in the background; takes 1-3 minutes):
#   powershell -NoProfile -ExecutionPolicy Bypass -File <W>\scan_tasks.ps1 [-W <W>] [-Init] [-Max 40]
# Output: <W>\scan\new_candidates.txt (summary line + candidates), <W>\scan\<slug>.json per desk,
#         <W>\scan\done.txt when finished. -Init marks every current task as seen without listing it.
param([string]$W = $PSScriptRoot, [switch]$Init, [int]$Max = 40)
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
$env:PYTHONIOENCODING = "utf-8"
# The CLI's default host may serve a mismatched certificate; the official primary domain is www.goldbach.tech.
if (-not $env:GOLDBACH_SITE) { $env:GOLDBACH_SITE = "https://www.goldbach.tech" }
$py = if (Test-Path "$W\goldbach-proofs-cli\.venv\Scripts\python.exe") { "$W\goldbach-proofs-cli\.venv\Scripts\python.exe" } else { "python" }
Set-Location $W
New-Item -ItemType Directory -Force "$W\scan" | Out-Null
$outFile = "$W\scan\new_candidates.txt"
Remove-Item $outFile, "$W\scan\done.txt" -ErrorAction SilentlyContinue
$slugs = @("goldbach") + @((Get-Content "$W\goldbach-proofs\research\problems.json" -Raw -Encoding utf8 | ConvertFrom-Json).PSObject.Properties.Name)
$seenFile = "$W\scan\seen.txt"
$seen = @{}
if (Test-Path $seenFile) { Get-Content $seenFile -Encoding utf8 | Where-Object { $_ } | ForEach-Object { $seen[$_] = 1 } }
$ledger = ""; if (Test-Path "$W\submissions.md") { $ledger = Get-Content "$W\submissions.md" -Raw -Encoding utf8 }
$new = @(); $errs = @(); $total = 0
foreach ($s in $slugs) {
  $out = "$W\scan\$s.json"
  for ($try = 0; $try -lt 3; $try++) {
    Start-Sleep -Seconds (6 + 20 * $try)   # spacing between desks avoids HTTP 429; back off on retries
    $p = Start-Process $py -ArgumentList "goldbach-proofs-cli/goldbach_cli.py tasks --problem $s --limit 400 --ready-only --full-statement" -RedirectStandardOutput $out -RedirectStandardError "$W\scan\$s.err" -NoNewWindow -PassThru
    if (-not $p.WaitForExit(90000)) { try { $p.Kill() } catch {}; break }
    if (-not ((Test-Path "$W\scan\$s.err") -and ((Get-Content "$W\scan\$s.err" -Raw) -match "429"))) { break }
  }
  if (-not $p.HasExited) { $errs += "${s}:timeout"; continue }
  if ((Get-Item $out).Length -eq 0) {
    # HTTP 404 = this desk has no task board (normal); anything else is a real error
    if ((Test-Path "$W\scan\$s.err") -and ((Get-Content "$W\scan\$s.err" -Raw) -notmatch "404")) { $errs += "${s}:empty" }
    continue
  }
  try { $j = Get-Content $out -Raw -Encoding utf8 | ConvertFrom-Json } catch { $errs += "${s}:parse"; continue }
  foreach ($t in @($j.tasks)) {
    $total++
    if ($seen.ContainsKey($t.id)) { continue }
    if ($Init) { $seen[$t.id] = 1; continue }
    if ($t.pending_verifications -gt 3) { continue }   # not marked seen: it may come back with a shorter queue
    if ($ledger.Contains($t.id)) { $seen[$t.id] = 1; continue }
    $en = [string]$t.plain_statement.en
    if ($en -match 'research-level|\[Open problem\]|\[Difficulty: research\]') { $seen[$t.id] = 1; continue }
    $new += [pscustomobject]@{ slug = $s; q = [int]$t.pending_verifications; pts = [int]$t.points; t = $t; en = $en }
  }
}
$shown = @($new | Sort-Object q, @{Expression = 'pts'; Descending = $true} | Select-Object -First $Max)
foreach ($n in $shown) { $seen[$n.t.id] = 1 }   # only tasks actually listed count as seen
[System.IO.File]::WriteAllLines($seenFile, [string[]]@($seen.Keys), (New-Object System.Text.UTF8Encoding $false))
$lines = @("desks=$($slugs.Count) ready_total=$total new_candidates=$($new.Count) errors=$($errs -join ',')")
foreach ($n in $shown) {
  $t = $n.t
  $lines += "{0} | {1} pts | q{2} r{3} c{4} | {5} chars | {6} | {7}" -f $n.slug, $t.points, $t.pending_verifications, $t.reported_users, $t.active_claims, $t.statement_chars, $t.id, $n.en.Substring(0, [Math]::Min(120, $n.en.Length))
}
[System.IO.File]::WriteAllLines($outFile, [string[]]$lines, (New-Object System.Text.UTF8Encoding $false))
"done" | Out-File "$W\scan\done.txt"
