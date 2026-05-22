# claude-attention-flash

When I run [Claude Code](https://docs.claude.com/en/docs/claude-code) I often wander off to do other things while it's thinking — make coffee, switch to another monitor, walk into the next room. The problem is that I'd miss the moment it finished and a long-running task would sit there done while I was elsewhere. This is what fixes that: when a long Claude turn ends, every monitor flashes lime-green three times so you notice from across the room.

By default: a turn that ran for ≥2 minutes triggers three full-screen lime-green flashes (2 seconds on, 2 seconds off, repeat). All thresholds and flash parameters are tunable — see [Tuning](#tuning).

**Windows only.** Uses PowerShell + WinForms. No macOS/Linux support.

## How it works

Two PowerShell hooks plug into your global `~/.claude/settings.json`:

- `UserPromptSubmit` — records the turn start time, per Claude Code session.
- `Stop` — when the turn ends, if elapsed ≥ 2 minutes, fires the lime-green flash sequence (3× 2-second flashes with 2-second gaps) across every connected monitor.

State is one tiny file per session under `~/.claude/state/flash/`, cleaned up on each `Stop`.

## Install

```powershell
git clone https://github.com/javabridger/claude-attention-flash.git
cd claude-attention-flash

# Preview what would change in ~/.claude/settings.json
.\install.ps1 -DryRun

# Apply
.\install.ps1
```

The installer:
- Copies `scripts\claude-flash.ps1` and `scripts\claude-flash-hook.ps1` to `~/.claude/scripts/`.
- Creates `~/.claude/state/flash/`.
- Merges the two hook entries into `~/.claude/settings.json` (preserving anything else you have there).
- Backs up the existing `settings.json` to `settings.json.bak.<timestamp>` before writing.

Re-running `install.ps1` is idempotent — it replaces its own entries in place and leaves unrelated hooks alone.

## Uninstall

```powershell
.\uninstall.ps1

# Also remove the per-session state directory
.\uninstall.ps1 -PurgeState
```

Removes the two hook entries, deletes the scripts, and (optionally) the state dir. Also writes a backup of `settings.json` before editing.

## Tuning

Edit constants at the top of [scripts/claude-flash-hook.ps1](scripts/claude-flash-hook.ps1):

```powershell
$LongTaskThresholdMs = 120000   # 2 min
```

Flash appearance lives in [scripts/claude-flash.ps1](scripts/claude-flash.ps1):

```powershell
param(
    [int]$DurationMs = 2000,
    [int]$GapMs = 2000,
    [int]$FlashCount = 3,
    [string]$Color = 'LimeGreen',
    [double]$Opacity = 0.9
)
```

After changing the hook script, re-run `install.ps1` to copy it into `~/.claude/scripts/`.

## Tests

```powershell
# All headless tests (no actual flashes)
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-all.ps1

# Manual visual smoke test (will flash your screens)
powershell -NoProfile -ExecutionPolicy Bypass -File tests\test-flash-visual.ps1
```

Tests use a stub flash command and synthetic timestamps — they don't sleep and don't touch your real `~/.claude/` directory.

## Troubleshooting

**Stale state file after a crashed session.** Run [clean-state.ps1](clean-state.ps1) — it deletes leftover `prompt-start.*` files from the state dir without touching scripts or settings.

**No flash on a long turn.** Confirm the hook entries landed: open `~/.claude/settings.json` and look for two entries under `hooks.UserPromptSubmit` and `hooks.Stop` referencing `claude-flash-hook.ps1`. Re-run `install.ps1` if either is missing.

**Flash fires when I don't expect it.** The threshold is wall-clock time between `UserPromptSubmit` and `Stop` — a 3-minute task counts even if it was mostly waiting on you. Adjust `$LongTaskThresholdMs`.

## Design

See [docs/DESIGN.md](docs/DESIGN.md) for the original design notes, state model, and history (including a previously-attempted idle-attention feature that was removed).

## License

[MIT](LICENSE).
