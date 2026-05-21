. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $sid = 'test-notif-idle'
    $t0  = 1000000
    Invoke-Hook -Ctx $ctx -Event Notification -SessionId $sid -Now $t0 -NoSpawn | Out-Null
    Invoke-Hook -Ctx $ctx -Event NotificationCheck -SessionId $sid -Now ($t0 + 61000) -ExpectedTimestamp $t0 -FlashSync | Out-Null
    Assert-Equal 1 (Get-FlashCount $ctx) 'flash should fire when notification still pending'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
