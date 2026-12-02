# hidpi-ultrawide

Sharp, Retina-style text on a regular (sub-4K) external monitor connected to an Apple Silicon Mac. It's a single shell script that uses only tools built into macOS, so there's nothing to install.

It was written for ultrawides like 3440 × 1440, but it works with any external monitor below 4K.

## Why text looks soft

A 34" 3440 × 1440 monitor has about 110 pixels per inch. macOS only renders sharply at around twice that density, the way it does on a MacBook's Retina screen. Below that, macOS draws everything at 1x, and it stopped using subpixel text smoothing years ago. On top of that, Apple Silicon Macs don't offer HiDPI modes on most monitors below 4K.

This script adds those HiDPI modes. macOS then renders the desktop at 2x and scales it down to the panel, which gives much crisper text. In exchange, everything on screen is a little larger.

## Requirements

- A Mac with Apple Silicon (M1 or later)
- An external monitor below 4K (1440p, 1080p, or an ultrawide of either)
- An admin password

The Mac's built-in screen is never touched. Apple-made displays are skipped, and each override only applies to one monitor model.

## Install

Quick version: connect the monitor, then run these two lines in Terminal and follow the steps below from step 3.

```
curl -fsSL https://raw.githubusercontent.com/maxnl/hidpi-ultrawide/main/hidpi-ultrawide.sh -o ~/Downloads/hidpi-ultrawide.sh
bash ~/Downloads/hidpi-ultrawide.sh
```

Step by step:

1. Download `hidpi-ultrawide.sh` to your Downloads folder, either with the `curl` line above or from this page.
2. Connect the monitor, then run this in Terminal:

   ```
   bash ~/Downloads/hidpi-ultrawide.sh
   ```

3. Check that the display it lists is your monitor and not the MacBook screen. Then type `y` and enter your password.
4. Unplug and re-plug the monitor, or reboot.
5. Open **System Settings → Displays**, select the monitor, turn on **Show all resolutions**, and pick one of the new sizes. Choose the entry *without* "(low resolution)".

The script offers five sizes, at about 90%, 80%, 75%, 67% and 62.5% of the native width. Smaller sizes give larger text. These are the sizes for common panels:

| Panel | Sizes added |
| --- | --- |
| 3440 × 1440 | 3096 × 1296, 2752 × 1152, 2580 × 1080, 2294 × 960, 2150 × 900 |
| 2560 × 1440 | 2304 × 1296, 2048 × 1152, 1920 × 1080, 1706 × 960, 1600 × 900 |
| 2560 × 1080 | 2304 × 972, 2048 × 864, 1920 × 810, 1706 × 720, 1600 × 676 |
| 5120 × 1440 | 3840 × 1080, 3414 × 960, 3200 × 900 |

2752 × 1152 is a good place to start on a 3440 × 1440 ultrawide.

To see which monitors the script detects without changing anything:

```
bash ~/Downloads/hidpi-ultrawide.sh list
```

## Undo

```
bash ~/Downloads/hidpi-ultrawide.sh uninstall
```

Then unplug and re-plug the monitor, or reboot. This removes every override the script wrote, even if the monitor isn't connected.

If you no longer have the script, you can undo it by hand. Delete the monitor's folder under `/Library/Displays/Contents/Resources/Overrides/`, then run:

```
sudo defaults delete /Library/Preferences/com.apple.windowserver DisplayResolutionEnabled
```

The script never writes to the monitor itself. The worst case is that the external monitor shows no picture until you uninstall, and the built-in screen keeps working the whole time.

## Troubleshooting

- **Mission Control misbehaves on the monitor:** clicking a window passes through to the app, or hovering doesn't outline windows in blue. Press F3 (or swipe up with four fingers), click **+** to add a new Desktop on that monitor, then delete the old one with its **×**. The Spaces macOS had saved for that screen were out of date. Restarting the Dock or rebooting doesn't fix this.
- **The monitor drops back to its native resolution** after sleep or reconnecting: pick the HiDPI size again in Displays. The modes stay installed.
- **A size is missing from the list:** HiDPI renders at twice the size, and macOS caps how wide that can be. The limit is 7680 pixels on Pro, Max and Ultra chips and 6144 on base M1 and M2 chips. macOS silently drops sizes past the limit, so pick a smaller one.
- **No new sizes appear at all:** check that a file exists under `/Library/Displays/Contents/Resources/Overrides/`, then unplug and re-plug the monitor or reboot.
- **After a macOS update,** check that the sizes are still listed. If not, run the script again.

## How it works

macOS looks for a display override file named after each monitor's vendor and product ID:

```
/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<vendor hex>/DisplayProductID-<product hex>
```

The script writes that file with a `scale-resolutions` list. Each "looks like" size W × H gets three entries, each made of big-endian 32-bit values encoded in base64:

| Entry | Values |
| --- | --- |
| HiDPI mode | 2W, 2H, 0x9, 0x200000 |
| 2x backing size | 2W, 2H |
| 1x size | W, H |

It also turns on `DisplayResolutionEnabled` in `/Library/Preferences/com.apple.windowserver`. Both locations are under `/Library`, not `/System`, so System Integrity Protection stays on.

If the monitor already had an override file from another tool, the script backs it up to `.bak` and restores it on uninstall.

## More detail

- [`docs/NOTES.md`](docs/NOTES.md): where this was tested, what didn't work and why, other things ruled out, and open questions.
- [`tests/mock-test.sh`](tests/mock-test.sh): runs the script against faked macOS tools in a temp folder, so you can check changes without touching your system.

## Credits

The override format and limits come from [kirakirag/hidpi](https://github.com/kirakirag/hidpi). For a GUI with more options, including a resolution slider, see [BetterDisplay](https://github.com/waydabber/BetterDisplay).

## License

MIT. Use at your own risk.
