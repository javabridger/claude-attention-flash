# Plan: Flash monitor green on long tasks

## Context

You sometimes step away from the desk while Claude runs a long task (~10 min jobs). You can see your monitor from the next room but won't notice subtle UI changes. You want a strong visual cue — a ~2-second fullscreen lime-green flash — when a Claude turn finishes after taking a long time.

The flash should fire only when worth your attention — no flash on short replies.

This is implemented via Claude Code's hook system (`UserPromptSubmit`, `Stop`) configured globally in `~/.claude/settings.json`, with PowerShell helper scripts.

**Build-first approach:** everything is authored, tested, and verified inside this repo first. Only after the local test pass does `install.ps1` copy the scripts into `~/.claude/scripts/` and merge the hooks block into `~/.claude/settings.json`. `uninstall.ps1` reverses it.

> **History note:** an earlier iteration also flashed on `Notification` events when Claude was idle-waiting on input for ≥1 min, via a detached background waiter. That feature didn't pan out in practice and was removed. The uninstaller still cleans `Notification` out of `settings.json` so machines that ran the old installer get cleaned up.

## Project layout

```
claude-attention-flash\
├── README.md
├── LICENSE
├── docs\
│   └── DESIGN.md                           (this document)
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

Dispatcher. Reads JSON payload from stdin (Claude Code hook contract), extracts `session_id`, dispatches on `-Event PromptSubmit|Stop`.

**Testability hooks:**

- `-StateDir <path>` — override state directory. Default: `$env:USERPROFILE\.claude\state\flash`. Env var `CLAUDE_FLASH_STATE_DIR` also honored. Tests point this at a temp dir.
- `-FlashCommand <path>` — override the flash invocation. Default: the real `claude-flash.ps1`. Tests point this at a stub that just appends a line to a log file, so we can assert "flash was invoked / was not invoked" without lighting up the screens.
- `-Now <epochMs>` — override "current time". Lets tests simulate ≥threshold elapsed without sleeping. Default: real clock.
- `-SessionId <id>` — override session_id (else read from stdin JSON). Lets tests skip JSON construction when convenient.

These parameters never appear in the installed hook command line; they're only used by the test harness.

**State files** (under state dir):

- `prompt-start.<session_id>` — epoch-ms written on PromptSubmit; removed on Stop.

**Event logic:**

| Event | Action |
|---|---|
| `PromptSubmit` | Write `Now` → `prompt-start.<sid>`. |
| `Stop` | Read `prompt-start.<sid>`. If `Now - start ≥ LongTaskThresholdMs` → invoke `FlashCommand`. Delete `prompt-start.<sid>`. Missing file = no-op (no error). |

**Tunable** (top of file):

```powershell
$LongTaskThresholdMs = 120000   # 2 min
```

### `install.ps1`

Idempotent. Steps:

1. Verify `scripts\claude-flash.ps1` and `scripts\claude-flash-hook.ps1` exist in this repo.
2. Create `$env:USERPROFILE\.claude\scripts\` if missing.
3. Copy both `.ps1` files there (overwrite). Print source → dest for each.
4. Create `$env:USERPROFILE\.claude\state\flash\` if missing.
5. Read `$env:USERPROFILE\.claude\settings.json` (create `{}` if missing). Parse JSON.
6. Merge a `hooks` block. For each of `UserPromptSubmit`/`Stop`:
   - If no entry references `claude-flash-hook.ps1`, append ours.
   - If one exists, replace it (so re-running picks up command-line changes).
   - Preserve any unrelated hook entries the user already had.
7. Write settings.json back (pretty-printed, UTF-8, no BOM — Claude Code reads it as UTF-8).
8. Print a summary of what changed.
9. `-DryRun` switch: do everything except writing files; print the would-be changes.

Before writing, install.ps1 takes a timestamped backup: `settings.json.bak.<yyyyMMdd-HHmmss>`.

### `uninstall.ps1`

Idempotent reverse. Steps:

1. Read `~/.claude/settings.json`. For each of `UserPromptSubmit`, `Stop`, `Notification`, remove entries whose command references `claude-flash-hook.ps1`. (`Notification` is still scanned to clean out installs from the earlier idle-attention version.) If an array becomes empty, remove the key. If `hooks` becomes empty, remove it. Write back (also with a `.bak.<timestamp>`).
2. Delete `~/.claude/scripts/claude-flash.ps1` and `claude-flash-hook.ps1` if present.
3. `-PurgeState` switch (default off): also delete `~/.claude/state/flash/`. Default leaves it — cheap, harmless, and useful if you reinstall.
4. Print a summary of what was removed.

## Tests (run before deciding to install)

All tests live in `tests\` and run from this repo root. They use `tests\_helpers.ps1` to:

- Create a temp state dir per test (`$env:TEMP\flash-test-<guid>`).
- Provide an `Invoke-Hook` wrapper that invokes `claude-flash-hook.ps1` with `-StateDir`, `-FlashCommand <stub>`, `-Now <epochMs>`, and `-SessionId`.
- Provide a stub flash script that appends one line per invocation to a log file; tests assert on line count.
- Clean up temp dirs on exit.

### Test matrix

| Test | What it verifies | Why it matters |
|---|---|---|
| `test-hook-stop-long` | PromptSubmit at t=0, Stop at t=`LongTaskThresholdMs+1` → stub log has 1 line, `prompt-start` file removed | Long-task flash fires |
| `test-hook-stop-short` | PromptSubmit at t=0, Stop at t=5000 → stub log empty, `prompt-start` removed | Short-task suppression |
| `test-hook-stop-no-start` | Stop with no prior PromptSubmit → no flash, exit code 0 | Resumed sessions don't error |
| `test-hook-session-isolation` | Two distinct session_ids run interleaved PromptSubmit/Stop → each behaves independently | Concurrent sessions don't cross-talk |
| `test-install-dry-run` | `install.ps1 -DryRun` against a fixture `settings.json` with pre-existing hooks → preserves them, adds ours, writes nothing | Install merge is non-destructive |
| `test-flash-visual` | Manual: runs `claude-flash.ps1 -DurationMs 400` once | Sanity-check the visual; not in `run-all.ps1` |

### `run-all.ps1`

Runs every test except `test-flash-visual`. Each test returns `$true`/`$false`. Prints `PASS`/`FAIL` per test, exits non-zero if any failed. No installation, no state outside `$env:TEMP`, safe to run repeatedly.

## Edge cases handled

- **Missing `prompt-start` on Stop**: silent no-op.
- **Multiple monitors**: `AllScreens` iteration.
- **State dir missing**: hook creates on first run; install also pre-creates.
- **Concurrent sessions**: per-session-id state files.
- **Settings.json has prior hooks**: install merges without clobbering; uninstall removes only our entries.
- **Settings.json malformed/missing**: install errors clearly with the parse error; doesn't silently overwrite.
- **Re-install**: idempotent; replaces our entries in place.
- **Legacy `Notification` hook from earlier version**: uninstall.ps1 removes it.

## Out of scope

- No sound.
- No edge-only border style — fullscreen flash.
- No per-project scoping — global only.
- Threshold value is not interactive — edit the constant at the top of `claude-flash-hook.ps1`.
- Tests do not cover real Claude Code hook firing — that's the post-install smoke step.
