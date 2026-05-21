. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $sid = 'test-notif-responded'
    $t0  = 1000000
    Invoke-Hook -Ctx $ctx -Event Notification -SessionId $sid -Now $t0 -NoSpawn | Out-Null
    Invoke-Hook -Ctx $ctx -Event PromptSubmit  -SessionId $sid -Now ($t0 + 10000) | Out-Null
    Invoke-Hook -Ctx $ctx -Event NotificationCheck -SessionId $sid -Now ($t0 + 61000) -ExpectedTimestamp $t0 -FlashSync | Out-Null
    Assert-Equal 0 (Get-FlashCount $ctx) 'no flash if user responded before idle delay'
    $notifFile = Join-Path $ctx.StateDir "notif-pending.$sid"
    Assert-True (-not (Test-Path $notifFile)) 'notif-pending cleared by PromptSubmit'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
