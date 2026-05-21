$script:RepoRoot   = Split-Path $PSScriptRoot -Parent
$script:HookScript = Join-Path $script:RepoRoot 'scripts\claude-flash-hook.ps1'
$script:FlashScript= Join-Path $script:RepoRoot 'scripts\claude-flash.ps1'

function New-TestContext {
    $guid = [guid]::NewGuid().ToString('N').Substring(0,8)
    $dir  = Join-Path $env:TEMP "flash-test-$guid"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $stateDir   = Join-Path $dir 'state'
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
    $logFile    = Join-Path $dir 'flash.log'
    $stubScript = Join-Path $dir 'stub-flash.ps1'
    $stubBody = "Add-Content -Path '$logFile' -Value ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())"
    Set-Content -Path $stubScript -Value $stubBody -Encoding ascii
    [PSCustomObject]@{
        Dir        = $dir
        StateDir   = $stateDir
        LogFile    = $logFile
        StubScript = $stubScript
    }
}

function Remove-TestContext($ctx) {
    if ($ctx -and (Test-Path $ctx.Dir)) {
        Remove-Item $ctx.Dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-Hook {
    param(
        $Ctx,
        [string]$Event,
        [string]$SessionId,
        [long]$Now,
        [long]$ExpectedTimestamp = 0,
        [int]$WaiterDelayMs = 0,
        [switch]$FlashSync,
        [switch]$NoSpawn
    )
    $argList = @(
        '-NoProfile','-ExecutionPolicy','Bypass','-File', $script:HookScript,
        '-Event', $Event,
        '-StateDir', $Ctx.StateDir,
        '-FlashCommand', $Ctx.StubScript,
        '-SessionId', $SessionId,
        '-Now', $Now
    )
    if ($ExpectedTimestamp -gt 0) { $argList += @('-ExpectedTimestamp', $ExpectedTimestamp) }
    if ($WaiterDelayMs -gt 0)     { $argList += @('-WaiterDelayMs', $WaiterDelayMs) }
    if ($FlashSync)               { $argList += '-FlashSync' }
    if ($NoSpawn)                 { $argList += '-NoSpawn' }
    & powershell @argList
}

function Get-FlashCount($ctx) {
    if (-not (Test-Path $ctx.LogFile)) { return 0 }
    return @(Get-Content $ctx.LogFile).Count
}

function Assert-True($cond, $msg) {
    if (-not $cond) { throw "ASSERT FAILED: $msg" }
}

function Assert-Equal($expected, $actual, $msg) {
    if ($expected -ne $actual) {
        throw "ASSERT FAILED: $msg (expected=$expected actual=$actual)"
    }
}
