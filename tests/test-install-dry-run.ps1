. (Join-Path $PSScriptRoot '_helpers.ps1')

$ctx = New-TestContext
try {
    $fakeProfile = $ctx.Dir
    $fakeClaude  = Join-Path $fakeProfile '.claude'
    New-Item -ItemType Directory -Path $fakeClaude -Force | Out-Null
    $fakeSettings = Join-Path $fakeClaude 'settings.json'
    $fixture = @'
{
  "model": "claude-opus-4-7",
  "hooks": {
    "Stop": [
      { "matcher": "", "hooks": [ { "type": "command", "command": "echo existing-stop-hook" } ] }
    ]
  }
}
'@
    Set-Content -Path $fakeSettings -Value $fixture -Encoding ascii

    $installScript = Join-Path $script:RepoRoot 'install.ps1'
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -Command "`$env:USERPROFILE = '$fakeProfile'; & '$installScript' -DryRun" 2>&1
    $text = ($output | ForEach-Object { $_.ToString() }) -join "`n"

    Assert-True ($text -match 'DRY RUN')            'output should announce DRY RUN'
    Assert-True ($text -match 'claude-flash-hook')  'output should reference hook script'
    Assert-True ($text -match 'echo existing-stop-hook') 'pre-existing hook must be preserved in merged JSON'
    Assert-True ($text -match 'Stop now has 2')     'Stop should have 2 entries after merge (existing + ours)'
    Assert-True ($text -match 'UserPromptSubmit now has 1') 'UserPromptSubmit should have 1 entry'

    $after = Get-Content $fakeSettings -Raw
    Assert-True ($after -notmatch 'claude-flash-hook') 'settings.json must not be modified in dry run'
    'PASS'
} catch {
    "FAIL: $_"
} finally {
    Remove-TestContext $ctx
}
