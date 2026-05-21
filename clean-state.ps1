# Wipes leftover flash state without uninstalling.
# Use when state files get stuck (e.g. a Stop hook missed, leaving a stale prompt-start.*).
# Removes: prompt-start.*, notif-pending.*, diag.log (if present).
# Leaves: the state directory itself, scripts, settings.json.

param([switch]$Quiet)

$stateDir = Join-Path $env:USERPROFILE '.claude\state\flash'

if (-not (Test-Path $stateDir)) {
    if (-not $Quiet) { Write-Output "State dir does not exist: $stateDir (nothing to clean)" }
    return
}

$removed = 0
Get-ChildItem -Path $stateDir -File | ForEach-Object {
    $name = $_.Name
    if ($name -like 'prompt-start.*' -or $name -like 'notif-pending.*' -or $name -eq 'diag.log') {
        Remove-Item $_.FullName -Force
        if (-not $Quiet) { Write-Output "REMOVED: $name" }
        $removed++
    }
}

if (-not $Quiet) {
    if ($removed -eq 0) {
        Write-Output "State dir already clean: $stateDir"
    } else {
        Write-Output "Cleaned $removed file(s) from $stateDir"
    }
}
