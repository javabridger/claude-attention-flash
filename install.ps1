param([switch]$DryRun)

$ErrorActionPreference = 'Stop'

$repoRoot    = $PSScriptRoot
$flashSrc    = Join-Path $repoRoot 'scripts\claude-flash.ps1'
$hookSrc     = Join-Path $repoRoot 'scripts\claude-flash-hook.ps1'

if (-not (Test-Path $flashSrc)) { throw "Missing source: $flashSrc" }
if (-not (Test-Path $hookSrc))  { throw "Missing source: $hookSrc" }

$claudeDir   = Join-Path $env:USERPROFILE '.claude'
$destScripts = Join-Path $claudeDir 'scripts'
$destState   = Join-Path $claudeDir 'state\flash'
$settingsPath= Join-Path $claudeDir 'settings.json'
$destFlash   = Join-Path $destScripts 'claude-flash.ps1'
$destHook    = Join-Path $destScripts 'claude-flash-hook.ps1'

Write-Output "Repo:     $repoRoot"
Write-Output "Target:   $destScripts"
Write-Output "Settings: $settingsPath"
if ($DryRun) { Write-Output "MODE:     DRY RUN (no writes)" }
Write-Output ""

Write-Output "COPY: $flashSrc"
Write-Output "  ->  $destFlash"
Write-Output "COPY: $hookSrc"
Write-Output "  ->  $destHook"

if (Test-Path $settingsPath) {
    $rawSettings = Get-Content $settingsPath -Raw
    if ([string]::IsNullOrWhiteSpace($rawSettings)) {
        $settings = [PSCustomObject]@{}
    } else {
        try {
            $settings = $rawSettings | ConvertFrom-Json
        } catch {
            throw "Failed to parse ${settingsPath}: $_"
        }
    }
} else {
    $settings = [PSCustomObject]@{}
}

if (-not $settings.PSObject.Properties['hooks']) {
    $settings | Add-Member -NotePropertyName 'hooks' -NotePropertyValue ([PSCustomObject]@{})
}
$hooks = $settings.hooks

function New-HookEntry($hookPath, $eventArg) {
    # Forward slashes — Claude Code on Windows pipes the command through a shell
    # that treats backslashes as escapes, stripping them from the path.
    $hookPathFwd = $hookPath -replace '\\','/'
    [PSCustomObject]@{
        matcher = ''
        hooks = @(
            [PSCustomObject]@{
                type    = 'command'
                command = "powershell -NoProfile -ExecutionPolicy Bypass -File $hookPathFwd -Event $eventArg"
            }
        )
    }
}

$eventMap = @{
    'UserPromptSubmit' = 'PromptSubmit'
    'Stop'             = 'Stop'
    'Notification'     = 'Notification'
}

$marker = 'claude-flash-hook.ps1'
foreach ($evt in $eventMap.Keys) {
    if (-not $hooks.PSObject.Properties[$evt]) {
        $hooks | Add-Member -NotePropertyName $evt -NotePropertyValue @()
    }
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
    $filtered += (New-HookEntry $destHook $eventMap[$evt])
    $hooks.$evt = @($filtered)
    Write-Output "MERGE: $evt now has $($filtered.Count) entry(ies)"
}

$newJson = $settings | ConvertTo-Json -Depth 20

if ($DryRun) {
    Write-Output ""
    Write-Output "--- settings.json (would write) ---"
    Write-Output $newJson
    Write-Output "--- end ---"
    return
}

if (-not (Test-Path $destScripts)) { New-Item -ItemType Directory -Path $destScripts -Force | Out-Null }
if (-not (Test-Path $destState))   { New-Item -ItemType Directory -Path $destState   -Force | Out-Null }
Copy-Item $flashSrc $destFlash -Force
Copy-Item $hookSrc  $destHook  -Force

if (Test-Path $settingsPath) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = "$settingsPath.bak.$stamp"
    Copy-Item $settingsPath $backup
    Write-Output "BACKUP: $backup"
}

$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($settingsPath, $newJson, $utf8NoBom)
Write-Output "WROTE: $settingsPath"
Write-Output "Done."
