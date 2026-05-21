$ErrorActionPreference = 'Continue'
$tests = Get-ChildItem -Path $PSScriptRoot -Filter 'test-*.ps1' |
    Where-Object { $_.Name -ne 'test-flash-visual.ps1' } |
    Sort-Object Name

$results = @()
foreach ($t in $tests) {
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $t.FullName 2>&1
    $lines = $output | ForEach-Object { $_.ToString() }
    $verdict = $lines | Where-Object { $_ -match '^(PASS|FAIL)' } | Select-Object -Last 1
    if (-not $verdict) { $verdict = "FAIL: no verdict (output: $($lines -join ' | '))" }
    $status = if ($verdict -eq 'PASS') { 'PASS' } else { 'FAIL' }
    $results += [PSCustomObject]@{ Test = $t.Name; Status = $status; Detail = $verdict }
    Write-Output ("{0,-40} {1}" -f $t.Name, $status)
    if ($status -eq 'FAIL') { Write-Output "    $verdict" }
}

$passed = ($results | Where-Object Status -eq 'PASS').Count
$total  = $results.Count
Write-Output ''
Write-Output "Passed: $passed / $total"
if ($passed -ne $total) { exit 1 }
