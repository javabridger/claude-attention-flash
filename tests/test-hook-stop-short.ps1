. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $sid = 'test-stop-short'
    $t0  = 1000000
    Invoke-Hook -Ctx $ctx -Event PromptSubmit -SessionId $sid -Now $t0 | Out-Null
    Invoke-Hook -Ctx $ctx -Event Stop -SessionId $sid -Now ($t0 + 5000) -FlashSync | Out-Null
    Assert-Equal 0 (Get-FlashCount $ctx) 'flash should NOT fire for short task'
    $promptFile = Join-Path $ctx.StateDir "prompt-start.$sid"
    Assert-True (-not (Test-Path $promptFile)) 'prompt-start file should be removed after Stop'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
