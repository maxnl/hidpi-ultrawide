# Project notes

Background, decisions and findings from building this script, for whoever picks it up next. The README covers how to use it. This file covers why it is the way it is.

## Where it was proven

| Item | Value |
| --- | --- |
| Mac | 16" MacBook Pro, M3 Max |
| macOS | 27.2.1 |
| Monitor | LG 34U62TB, 34" 3440 × 1440, 120 Hz, VA panel |
| Connection | USB-C to DisplayPort adapter, DP 1.4 cable |
| Monitor IDs | vendor 7789 (0x1e6d, "GSM"), product 30815 (0x785f), name "LG ULTRAWIDE" |
| Result | 2752 × 1152 HiDPI in daily use since November 2026; built-in display unaffected |

That install used the LG-only script in [`history/lg-hidpi.sh`](../history/lg-hidpi.sh). The generic [`hidpi-ultrawide.sh`](../hidpi-ultrawide.sh) writes the same entry format. Its detection was checked on the same Mac on 2026-12-01: `list` found only the LG, skipped the built-in screen, and read 3440x1440. Its install and uninstall paths are covered by [`tests/mock-test.sh`](../tests/mock-test.sh).

## Why text looks soft on these monitors

- A 34" 3440 × 1440 panel is about 110 PPI. macOS renders sharply at about 220 PPI and draws everything at 1x below that.
- macOS removed subpixel (color-fringe) font smoothing in Mojave, which used to help on low-density screens.
- Apple Silicon Macs don't offer HiDPI modes on most sub-4K monitors.
- VA panels show text slightly softer than IPS panels.

The fix renders at 2x and scales down to the panel, which is what macOS does on Retina screens. The cost is a smaller desktop.

## The entry format, and the version that failed

`scale-resolutions` entries are base64 `<data>` blobs of big-endian 32-bit values.

**Working format (three entries per size):**

| Entry | Values |
| --- | --- |
| HiDPI mode | 2W, 2H, 0x00000009, 0x00200000 |
| 2x backing size | 2W, 2H |
| 1x size | W, H |

**Failed format (two entries per size):** 2W, 2H, 0x1, 0x200000 and W, H, 0x1, 0x200000. macOS loaded the file (the monitor's name changed to "LG ULTRAWIDE (HiDPI)") but ignored every size. See [`docs/images/displays-failed-two-entry-format.png`](images/displays-failed-two-entry-format.png) for that state, and [`docs/images/displays-after-install.png`](images/displays-after-install.png) for a working install, where each new size also has a "(low resolution)" twin.

The working format follows [kirakirag/hidpi](https://github.com/kirakirag/hidpi).

## Other lessons

- **The built-in display can match a naive filter.** The first script excluded displays whose `ManufacturerID` was `"APP"`. The MacBook's built-in panel didn't match that text, so the script picked the built-in screen and wrote an override for vendor 0x610, product 0x303430313441. It was caught before a reboot and deleted. The script now skips `LegacyManufacturerID` 1552 (Apple) and always shows the "Found" line before asking to continue.
- **No reboot is needed.** Unplugging and re-plugging the monitor made macOS read the new override.
- **Mission Control broke on the monitor afterward.** Clicks on windows passed through to the app, and hover didn't outline windows. It also happened at native resolution, and restarting the Dock, quitting BetterTouchTool and rebooting didn't fix it. The fix was to add a new Desktop on that monitor in Mission Control and delete the old one. The Spaces saved for that display were stale after its modes changed.
- **Backing width limits.** 2W can't exceed 7680 on Pro, Max and Ultra chips, or 6144 on base M1 and M2 chips. macOS silently drops sizes past the limit. M4 and M5 may have different limits ([smcleod.net](https://smcleod.net/2026/03/new-apple-silicon-m4-m5-hidpi-limitation-on-4k-external-displays/)). The script filters at 7680.
- **A HiDPI size equal to native is ignored,** so the largest offered size is 90% of native width.

## Things checked that were not the problem

| Item | Finding |
| --- | --- |
| RGB vs YCbCr signal | Not the cause. The RTINGS chroma 4:4:4 test image looked crisp. Apple Silicon `ioreg` lists the available color modes but not the active one; only `betterdisplaycli` reports it. |
| Font smoothing (`defaults -currentHost write -g AppleFontSmoothing`) | Not used, because it is global and changes the built-in screen too. |
| LG Super Resolution+ | Turned off. It's a sharpening filter that adds halos to text. |
| LG Sharpness 50, Response Time Fast, Black Stabilizer 50 | Left at defaults, which are neutral. |
| LG Deep Sleep Mode | Irrelevant on the 34U62TB, which has no USB ports. |
| BetterDisplay | Does the same with a GUI; free tier is for non-business use. Not used, to avoid installing an app. |

## Open questions

- **Native resolution detection** reads `NativeFormatHorizontalPixels` and `NativeFormatVerticalPixels` from `ioreg`'s `DisplayAttributes`. Confirmed on an M3 Max with macOS 27.2.1. Other chips or macOS versions may not report them; in that case the script asks the user to type the resolution.
- **Two monitors of the same model** share one override file, which is fine. Two different models from the same brand are listed separately.
- **Intel Macs** are untested and out of scope.
