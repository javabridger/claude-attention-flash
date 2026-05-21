# Plan: Flash monitor green on long tasks & idle attention

## Context

You sometimes step away from the desk while Claude runs a long task (~10 min jobs). You can see your monitor from the next room but won't notice subtle UI changes. You want a strong visual cue — a ~2-second fullscreen lime-green flash — when:

1. A Claude turn finishes after taking a long time (long-running task completed), **and**
2. Claude is waiting on you for input and you haven't responded for ≥1 minute (idle attention).

Both should fire only when worth your attention — no flash on short replies, no flash if you respond promptly to a permission prompt.

This will be implemented via Claude Code's hook system (`UserPromptSubmit`, `Stop`, `Notification`) configured globally in `~/.claude/settings.json`, with PowerShell helper scripts.

**Build-first approach:** everything is authored, tested, and verified inside [e:/Projects/notificationSkill/](e:/Projects/notificationSkill/) first. Only after the local test pass does `install.ps1` copy the scripts into `~/.claude/scripts/` and merge the hooks block into `~/.claude/settings.json`. `uninstall.ps1` reverses it.

## Project layout

```
e:\Projects\notificationSkill\
├── is-it-possible-to-synchronous-gray.md   (this plan)
├── scripts\
│   ├── claude-flash.ps1                    flash window(s)
│   └── claude-flash-hook.ps1               hook dispatcher
├── install.ps1                             copy scripts → ~/.claude/scripts; merge hooks → settings.json
├── uninstall.ps1                           remove scripts; strip hooks block; optional state cleanup
└── tests\
    ├── _helpers.ps1                        common test utilities (temp state dir, stub flash, stdin builder)
    ├── test-flash-visual.ps1               manual visual smoke test of the flash itself
    ├── test-hook-stop-long.ps1             Stop after ≥threshold → flash invoked
    ├── test-hook-stop-short.ps1            Stop under threshold → no flash, state cleared
    ├── test-hook-stop-no-start.ps1         Stop with no prompt-start file → no flash, no error
    ├── test-hook-notif-idle.ps1            Notification waited out → flash invoked
    ├── test-hook-notif-responded.ps1       Notification then PromptSubmit → no flash
    ├── test-hook-notif-superseded.ps1      Notification then second Notification → only newest fires
    ├── test-hook-session-isolation.ps1     two session_ids don't interfere
    ├── test-install-dry-run.ps1            install.ps1 -DryRun shows correct merge without writing
    └── run-all.ps1                         runs every non-visual test, prints pass/fail summary
```

## Design

### `scripts\claude-flash.ps1`

- Requires `-STA` (WinForms needs single-threaded apartment).
- Enumerates `[System.Windows.Forms.Screen]::AllScreens`, creates one borderless, topmost, `ShowInTaskbar=$false` form per monitor positioned to each screen's `Bounds`, `BackColor = LimeGreen`, `Opacity = 0.9`.
- `.Show()` each (not `.ShowDialog()` — won't block input), `Start-Sleep -Milliseconds 2000`, dispose.
- Parameters: `-DurationMs` (default 2000), `-Color` (default `LimeGreen`), `-Opacity` (default 0.9). Lets tests run a 200 ms flash.

### `scripts\claude-flash-hook.ps1`

Dispatcher. Reads JSON payload from stdin (Claude Code hook contract), extracts `session_id`, dispatches on `-Event PromptSubmit|Stop|Notification`.

**Testability hooks (the critical addition):**

- `-StateDir <path>` — override state directory. Default: `$env:USERPROFILE\.claude\state\flash`. Env var `CLAUDE_FLASH_STATE_DIR` also honored. Tests point this at a temp dir.
- `-FlashCommand <path>` — override the flash invocation. Default: the real `claude-flash.ps1`. Tests point this at a stub that just appends a line to a log file, so we can assert "flash was invoked / was not invoked" without lighting up the screens.
- `-Now <epochMs>` — override "current time". Lets tests simulate ≥threshold elapsed without sleeping. Default: real clock.
- `-SessionId <id>` — override session_id (else read from stdin JSON). Lets tests skip JSON construction when convenient.

These parameters never appear in the installed hook command line; they're only used by the test harness.

**State files** (under state dir):

- `prompt-start.<session_id>` — epoch-ms written on PromptSubmit; removed on Stop.
- `notif-pending.<session_id>` — epoch-ms written on Notification; removed on PromptSubmit. Presence + same timestamp after delay = still idle.

**Event logic:**

| Event | Action |
|---|---|
| `PromptSubmit` | Write `Now` → `prompt-start.<sid>`. Delete `notif-pending.<sid>` if present. |
| `Stop` | Read `prompt-start.<sid>`. If `Now - start ≥ LongTaskThresholdMs` → invoke `FlashCommand`. Delete `prompt-start.<sid>`. Missing file = no-op (no error). |
| `Notification` | Write `Now` → `notif-pending.<sid>`. Spawn detached `Start-Process -WindowStyle Hidden powershell ...` that sleeps `IdleNotifDelayMs`, re-reads file, and only flashes if it still exists *and* still contains the same timestamp (timestamp check defeats stale watchers from superseded notifications). |

**Tunables** (top of file):

```powershell
$LongTaskThresholdMs = 120000   # 2 min
$IdleNotifDelayMs    = 60000    # 1 min
```

### `install.ps1`

Idempotent. Steps:

1. Verify `scripts\claude-flash.ps1` and `scripts\claude-flash-hook.ps1` exist in this repo.
2. Create `$env:USERPROFILE\.claude\scripts\` if missing.
3. Copy both `.ps1` files there (overwrite). Print source → dest for each.
4. Create `$env:USERPROFILE\.claude\state\flash\` if missing.
5. Read `$env:USERPROFILE\.claude\settings.json` (create `{}` if missing). Parse JSON.
6. Merge a `hooks` block (see below). For each of `UserPromptSubmit`/`Stop`/`Notification`:
   - If no entry references `claude-flash-hook.ps1`, append ours.
   - If one exists, replace it (so re-running picks up command-line changes).
   - Preserve any unrelated hook entries the user already had.
7. Write settings.json back (pretty-printed, UTF-8, no BOM — Claude Code reads it as UTF-8).
8. Print a diff-style summary of what changed.
9. `-DryRun` switch: do everything except writing files; print the would-be changes.

Hooks block injected:

```json
"hooks": {
  "UserPromptSubmit": [{ "matcher": "", "hooks": [{ "type": "command",
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File C:\\Users\\dpotkalesky\\.claude\\scripts\\claude-flash-hook.ps1 -Event PromptSubmit" }] }],
  "Stop":             [{ "matcher": "", "hooks": [{ "type": "command",
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File C:\\Users\\dpotkalesky\\.claude\\scripts\\claude-flash-hook.ps1 -Event Stop" }] }],
  "Notification":     [{ "matcher": "", "hooks": [{ "type": "command",
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File C:\\Users\\dpotkalesky\\.claude\\scripts\\claude-flash-hook.ps1 -Event Notification" }] }]
}
```

Before writing, install.ps1 takes a timestamped backup: `settings.json.bak.<yyyyMMdd-HHmmss>`.

### `uninstall.ps1`

Idempotent reverse. Steps:

1. Read `~/.claude/settings.json`. For each of the three hook arrays, remove entries whose command references `claude-flash-hook.ps1`. If an array becomes empty, remove the key. If `hooks` becomes empty, remove it. Write back (also with a `.bak.<timestamp>`).
2. Delete `~/.claude/scripts/claude-flash.ps1` and `claude-flash-hook.ps1` if present.
3. `-PurgeState` switch (default off): also delete `~/.claude/state/flash/`. Default leaves it — cheap, harmless, and useful if you reinstall.
4. Print a summary of what was removed.

## Tests (run before deciding to install)

All tests live in `tests\` and run from this repo root. They use `tests\_helpers.ps1` to:

- Create a temp state dir per test (`$env:TEMP\flash-test-<guid>`).
- Provide a `Invoke-Hook` wrapper that builds the stdin JSON, invokes `claude-flash-hook.ps1` with `-StateDir`, `-FlashCommand <stub>`, and `-Now <epochMs>`.
- Provide a stub flash script that appends one line per invocation to a log file; tests assert on line count.
- Clean up temp dirs on exit.

### Test matrix

| Test | What it verifies | Why it matters |
|---|---|---|
| `test-hook-stop-long` | PromptSubmit at t=0, Stop at t=`LongTaskThresholdMs+1` → stub log has 1 line, `prompt-start` file removed | Long-task flash fires |
| `test-hook-stop-short` | PromptSubmit at t=0, Stop at t=5000 → stub log empty, `prompt-start` removed | Short-task suppression |
| `test-hook-stop-no-start` | Stop with no prior PromptSubmit → no flash, exit code 0 | Resumed sessions don't error |
| `test-hook-notif-idle` | Notification at t=0, manually invoke waiter check at t=`IdleNotifDelayMs+1` with file unchanged → flash | Idle attention fires (waiter logic tested directly — see note below) |
| `test-hook-notif-responded` | Notification at t=0, PromptSubmit at t=10000, waiter check at t=`IdleNotifDelayMs+1` → no flash (file gone) | Prompt response cancels pending flash |
| `test-hook-notif-superseded` | Notification at t=0, second Notification at t=30000, waiter check for first at t=`IdleNotifDelayMs+1` → no flash (timestamp mismatch) | Stale watcher defeated by timestamp check |
| `test-hook-session-isolation` | Two distinct session_ids run interleaved PromptSubmit/Stop → each behaves independently | Concurrent sessions don't cross-talk |
| `test-install-dry-run` | `install.ps1 -DryRun` against a fixture `settings.json` with pre-existing hooks → preserves them, adds ours, writes nothing | Install merge is non-destructive |
| `test-flash-visual` | Manual: runs `claude-flash.ps1 -DurationMs 400` once | Sanity-check the visual; not in `run-all.ps1` |

**Note on the Notification waiter test:** the production code spawns a detached `Start-Process` that sleeps 60s. Tests don't sleep 60s. Instead, the waiter is factored into a separate function `Test-NotificationStillPending -StateDir -SessionId -ExpectedTimestamp -FlashCommand` that the detached process calls and tests can call directly with synthetic state. This is a real testability constraint that shapes the script's structure — call it out now so we don't paint ourselves into a `Start-Sleep 60` corner.

### `run-all.ps1`

Runs every test except `test-flash-visual`. Each test returns `$true`/`$false`. Prints `PASS`/`FAIL` per test, exits non-zero if any failed. No installation, no state outside `$env:TEMP`, safe to run repeatedly.

## Phased execution

1. **Author** `scripts\claude-flash.ps1` and `scripts\claude-flash-hook.ps1` with the testability parameters above.
2. **Author** `tests\_helpers.ps1` and every test file.
3. **Run** `tests\run-all.ps1` — expect all green.
4. **Run** `tests\test-flash-visual.ps1` — eyeball the flash on all monitors.
5. **Run** `install.ps1 -DryRun` — review the would-be settings.json change.
6. **Decide whether to install.** Only at this point do we touch `~/.claude/`.
7. **Run** `install.ps1`.
8. **Post-install smoke test** in a real Claude Code session: long task, short task, permission prompt left idle, permission prompt answered quickly.

## Critical files

- [scripts/claude-flash.ps1](scripts/claude-flash.ps1) — new
- [scripts/claude-flash-hook.ps1](scripts/claude-flash-hook.ps1) — new
- [install.ps1](install.ps1) — new
- [uninstall.ps1](uninstall.ps1) — new
- [tests/](tests/) — new, ~10 files
- `C:\Users\dpotkalesky\.claude\settings.json` — only touched by install.ps1, with backup

## Edge cases handled

- **Stale background watchers**: timestamp comparison defeats superseded Notifications.
- **Missing `prompt-start` on Stop**: silent no-op.
- **Multiple monitors**: `AllScreens` iteration.
- **State dir missing**: hook creates on first run; install also pre-creates.
- **Concurrent sessions**: per-session-id state files.
- **Hook latency**: Notification spawns detached waiter.
- **Settings.json has prior hooks**: install merges without clobbering; uninstall removes only our entries.
- **Settings.json malformed/missing**: install errors clearly with the parse error; doesn't silently overwrite.
- **Re-install**: idempotent; replaces our entries in place.

## Out of scope

- No sound.
- No edge-only border style — fullscreen flash.
- No per-project scoping — global only.
- Threshold values (2 min / 1 min) are not interactive — edit constants at the top of `claude-flash-hook.ps1`.
- Tests do not cover real Claude Code hook firing — that's the post-install smoke step.
