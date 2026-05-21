. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $sid = 'test-stop-nostart'
    Invoke-Hook -Ctx $ctx -Event Stop -SessionId $sid -Now 999999 -FlashSync | Out-Null
    Assert-Equal 0 (Get-FlashCount $ctx) 'no flash without prior prompt-start'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
