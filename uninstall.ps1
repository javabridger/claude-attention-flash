param([switch]$PurgeState)

$ErrorActionPreference = 'Stop'

$claudeDir   = Join-Path $env:USERPROFILE '.claude'
$destScripts = Join-Path $claudeDir 'scripts'
$destState   = Join-Path $claudeDir 'state\flash'
$settingsPath= Join-Path $claudeDir 'settings.json'
$destFlash   = Join-Path $destScripts 'claude-flash.ps1'
$destHook    = Join-Path $destScripts 'claude-flash-hook.ps1'

if (Test-Path $settingsPath) {
    $rawSettings = Get-Content $settingsPath -Raw
    if (-not [string]::IsNullOrWhiteSpace($rawSettings)) {
        try {
            $settings = $rawSettings | ConvertFrom-Json
        } catch {
            throw "Failed to parse ${settingsPath}: $_"
        }
        if ($settings.PSObject.Properties['hooks']) {
            $hooks = $settings.hooks
            $marker = 'claude-flash-hook.ps1'
            $changed = $false
            # 'Notification' kept here so old installs (pre-removal of the idle-attention feature)
            # still get cleaned out of settings.json on uninstall.
            foreach ($evt in 'UserPromptSubmit','Stop','Notification') {
                if ($hooks.PSObject.Properties[$evt]) {
                    $existing = @($hooks.$evt)
                    $filtered = @()
                    foreach ($entry in $existing) {
                        $keep = $true
                        foreach ($h in @($entry.hooks)) {
                            if ($h.command -and $h.command -match [regex]::Escape($marker)) {
                                $keep = $false; break
                            }
                        }
                        if ($keep) { $filtered += $entry }
                    }
                    if ($filtered.Count -ne $existing.Count) { $changed = $true }
                    if ($filtered.Count -eq 0) {
                        $hooks.PSObject.Properties.Remove($evt)
                    } else {
                        $hooks.$evt = @($filtered)
                    }
                }
            }
            if (-not $hooks.PSObject.Properties.Name) {
                $settings.PSObject.Properties.Remove('hooks')
                $changed = $true
            }
            if ($changed) {
                $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
                $backup = "$settingsPath.bak.$stamp"
                Copy-Item $settingsPath $backup
                Write-Output "BACKUP: $backup"
                $newJson = $settings | ConvertTo-Json -Depth 20
                $utf8NoBom = New-Object System.Text.UTF8Encoding $false
                [System.IO.File]::WriteAllText($settingsPath, $newJson, $utf8NoBom)
                Write-Output "WROTE: $settingsPath (hook entries removed)"
            } else {
                Write-Output "settings.json: no hook entries to remove"
            }
        } else {
            Write-Output "settings.json: no 'hooks' block present"
        }
    }
} else {
    Write-Output "settings.json: not present, nothing to clean"
}

foreach ($f in @($destFlash, $destHook)) {
    if (Test-Path $f) {
        Remove-Item $f -Force
        Write-Output "REMOVED: $f"
    } else {
        Write-Output "(not present) $f"
    }
}

if ($PurgeState) {
    if (Test-Path $destState) {
        Remove-Item $destState -Recurse -Force
        Write-Output "PURGED: $destState"
    }
} else {
    Write-Output "(state dir $destState left intact; use -PurgeState to remove)"
}

Write-Output "Done."
