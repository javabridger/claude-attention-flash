# Manual visual smoke test. Not included in run-all.ps1.
# Run from a terminal to confirm the flash actually paints all monitors green.
$flash = Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts\claude-flash.ps1'
& powershell -NoProfile -ExecutionPolicy Bypass -STA -File $flash -DurationMs 600
Write-Output 'visual smoke test complete'
