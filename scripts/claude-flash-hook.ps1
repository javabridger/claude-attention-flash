param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('PromptSubmit','Stop')]
    [string]$Event,
    [string]$StateDir,
    [string]$FlashCommand,
    [long]$Now = 0,
    [string]$SessionId,
    [switch]$FlashSync
)

$LongTaskThresholdMs = 120000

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

$promptStartFile = Join-Path $StateDir "prompt-start.$SessionId"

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

switch ($Event) {
    'PromptSubmit' {
        Set-Content -Path $promptStartFile -Value $Now -NoNewline -Encoding ascii
    }

    'Stop' {
        $start = Read-Timestamp $promptStartFile
        if ($null -ne $start) {
            $elapsed = $Now - $start
            if ($elapsed -ge $LongTaskThresholdMs) { Invoke-Flash }
            Remove-Item $promptStartFile -Force -ErrorAction SilentlyContinue
        }
    }
}
