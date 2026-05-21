. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $sid = 'test-notif-superseded'
    $t0  = 1000000
    Invoke-Hook -Ctx $ctx -Event Notification -SessionId $sid -Now $t0 -NoSpawn | Out-Null
    Invoke-Hook -Ctx $ctx -Event Notification -SessionId $sid -Now ($t0 + 30000) -NoSpawn | Out-Null
    # Old waiter checks for the original timestamp; should NOT flash because file now has newer ts
    Invoke-Hook -Ctx $ctx -Event NotificationCheck -SessionId $sid -Now ($t0 + 61000) -ExpectedTimestamp $t0 -FlashSync | Out-Null
    Assert-Equal 0 (Get-FlashCount $ctx) 'stale waiter must not flash after notification superseded'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
