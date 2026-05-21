. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $sidA = 'sess-A'
    $sidB = 'sess-B'
    $t0   = 1000000
    Invoke-Hook -Ctx $ctx -Event PromptSubmit -SessionId $sidA -Now $t0          | Out-Null
    Invoke-Hook -Ctx $ctx -Event PromptSubmit -SessionId $sidB -Now ($t0 + 1000) | Out-Null
    # A: long task -> should flash
    Invoke-Hook -Ctx $ctx -Event Stop -SessionId $sidA -Now ($t0 + 121000) -FlashSync | Out-Null
    # B: short task -> should NOT flash
    Invoke-Hook -Ctx $ctx -Event Stop -SessionId $sidB -Now ($t0 + 6000)   -FlashSync | Out-Null
    Assert-Equal 1 (Get-FlashCount $ctx) 'exactly one flash across two isolated sessions'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
