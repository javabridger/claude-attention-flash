param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('PromptSubmit','Stop','Notification','NotificationWaiter','NotificationCheck')]
    [string]$Event,
    [string]$StateDir,
    [string]$FlashCommand,
    [long]$Now = 0,
    [string]$SessionId,
    [long]$ExpectedTimestamp = 0,
    [int]$WaiterDelayMs = 0,
    [switch]$FlashSync,
    [switch]$NoSpawn
)

$LongTaskThresholdMs = 120000
$IdleNotifDelayMs    = 60000

if (-not $StateDir) { $StateDir = $env:CLAUDE_FLASH_STATE_DIR }
if (-not $StateDir) { $StateDir = Join-Path $env:USERPROFILE '.claude\state\flash' }
if (-not (Test-Path $StateDir)) { New-Item -ItemType Directory -Path $StateDir -Force | Out-Null }

if (-not $FlashCommand) { $FlashCommand = Join-Path $env:USERPROFILE '.claude\scripts\claude-flash.ps1' }

if ($Now -eq 0) { $Now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }

if (-not $SessionId) {
    try {
        $stdin = [Console]::In.ReadToEnd()
        if ($stdin) {
            $payload = $stdin | ConvertFrom-Json
            if ($payload.session_id) { $SessionId = [string]$payload.session_id }
        }
    } catch {
        # ignore JSON parse errors
    }
}
if (-not $SessionId) { $SessionId = 'unknown' }

$promptStartFile  = Join-Path $StateDir "prompt-start.$SessionId"
$notifPendingFile = Join-Path $StateDir "notif-pending.$SessionId"

function Invoke-Flash {
    if ($FlashSync) {
        & powershell -NoProfile -ExecutionPolicy Bypass -File $FlashCommand
    } else {
        Start-Process -WindowStyle Hidden -FilePath 'powershell' -ArgumentList @(
            '-NoProfile','-ExecutionPolicy','Bypass','-STA','-File',$FlashCommand
        )
    }
}

function Read-Timestamp($file) {
    if (-not (Test-Path $file)) { return $null }
    $raw = (Get-Content $file -Raw).Trim()
    if ([string]::IsNullOrEmpty($raw)) { return $null }
    return [long]$raw
}

function Test-NotificationStillPending {
    param([string]$File, [long]$ExpectedTs)
    $current = Read-Timestamp $File
    if ($null -eq $current) { return $false }
    return ($current -eq $ExpectedTs)
}

switch ($Event) {
    'PromptSubmit' {
        Set-Content -Path $promptStartFile -Value $Now -NoNewline -Encoding ascii
        if (Test-Path $notifPendingFile) { Remove-Item $notifPendingFile -Force }
    }

    'Stop' {
        $start = Read-Timestamp $promptStartFile
        if ($null -ne $start) {
            $elapsed = $Now - $start
            if ($elapsed -ge $LongTaskThresholdMs) { Invoke-Flash }
            Remove-Item $promptStartFile -Force -ErrorAction SilentlyContinue
        }
    }

    'Notification' {
        Set-Content -Path $notifPendingFile -Value $Now -NoNewline -Encoding ascii
        if (-not $NoSpawn) {
            $self = $MyInvocation.MyCommand.Path
            Start-Process -WindowStyle Hidden -FilePath 'powershell' -ArgumentList @(
                '-NoProfile','-ExecutionPolicy','Bypass','-File',$self,
                '-Event','NotificationWaiter',
                '-StateDir',$StateDir,
                '-FlashCommand',$FlashCommand,
                '-SessionId',$SessionId,
                '-ExpectedTimestamp',$Now,
                '-WaiterDelayMs',$IdleNotifDelayMs
            )
        }
    }

    'NotificationWaiter' {
        if ($WaiterDelayMs -gt 0) { Start-Sleep -Milliseconds $WaiterDelayMs }
        if (Test-NotificationStillPending -File $notifPendingFile -ExpectedTs $ExpectedTimestamp) {
            Invoke-Flash
            Remove-Item $notifPendingFile -Force -ErrorAction SilentlyContinue
        }
    }

    'NotificationCheck' {
        if (Test-NotificationStillPending -File $notifPendingFile -ExpectedTs $ExpectedTimestamp) {
            Invoke-Flash
            Remove-Item $notifPendingFile -Force -ErrorAction SilentlyContinue
        }
    }
}
