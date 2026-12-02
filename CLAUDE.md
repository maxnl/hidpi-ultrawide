# CLAUDE.md

Instructions for Claude (or anyone) working on this repo.

## What this is

`hidpi-ultrawide.sh` adds HiDPI ("Retina-style") display modes to a sub-4K external monitor on an Apple Silicon Mac. It writes a display override plist under `/Library/Displays/Contents/Resources/Overrides/` and sets `DisplayResolutionEnabled` in `/Library/Preferences/com.apple.windowserver`. User docs are in `README.md`. Background, what failed and why, and open questions are in `docs/NOTES.md`; read it before changing the script.

## Hard rules

- **Never write an override for an Apple display.** Skip `LegacyManufacturerID` 1552. An earlier version wrote one for the MacBook's built-in screen by mistake (see `docs/NOTES.md`).
- **Always show what will be written and ask before writing.** Keep the "Continue? [y/N]" prompt.
- **macOS built-ins only.** No Homebrew, Python or other installs. The script may use `ioreg`, `plutil`, `defaults`, `xxd`, `base64`, `sed`, `grep`, `sudo`.
- **Bash 3.2.** macOS ships bash 3.2: no associative arrays, `mapfile`, `${var,,}`, or `set -u` with empty arrays.
- **Keep the entry format** (three entries per size: HiDPI mode with flags 0x9 and 0x200000, 2x backing size, 1x size). The two-entry format is known not to work.
- **Keep the `(HiDPI)` suffix** in `DisplayProductName`. `uninstall` uses it to find the script's own files and leave other tools' overrides alone.

## Testing

This can't be run for real off a Mac, and running it for real changes system files. Use the mock suite, which fakes `ioreg`, `sudo`, `plutil` and `defaults` and writes to a temp folder:

```
bash tests/mock-test.sh
```

All checks must pass before committing. When you change behavior, add a check. On a real Mac, `bash hidpi-ultrawide.sh list` is read-only and safe for verifying detection.

## Layout

| Path | What it is |
| --- | --- |
| `hidpi-ultrawide.sh` | The script |
| `tests/mock-test.sh` | Mock test suite |
| `docs/NOTES.md` | Background, history, findings, open questions |
| `docs/images/` | System Settings screenshots: a working install, and the failed two-entry format |
| `history/lg-hidpi.sh` | The original LG-only script, superseded, kept for reference |

## Commits

Commit as the repo owner's GitHub no-reply address (`maxnl@users.noreply.github.com`), not a personal or work email. This repo is public.
