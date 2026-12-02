#!/bin/bash
# HISTORICAL: the first, LG-only version that was actually installed on the 34U62TB.
# Superseded by ../hidpi-ultrawide.sh, which handles any monitor. Kept for reference.
#
# lg-hidpi.sh: add HiDPI ("Retina-style") modes for the external LG ultrawide only.
# The built-in display is not touched: the override is keyed to the LG's own
# vendor/product ID, and Apple's built-in panel is explicitly skipped.
#
# Install:    bash lg-hidpi.sh
# Uninstall:  bash lg-hidpi.sh uninstall
# Reboot after either one.

set -euo pipefail

# "Looks like" sizes to add. Each is rendered at 2x and scaled down to the 3440x1440 panel.
SIZES=("2752x1152" "2580x1080" "2150x900")

OVR_ROOT="/Library/Displays/Contents/Resources/Overrides"
WS_PREFS="/Library/Preferences/com.apple.windowserver"

# Find the LG display specifically (LG's vendor ID is 7789 / 0x1e6d).
LG_VENDOR=7789
line=$(ioreg -lw0 | grep '"DisplayAttributes"' | grep -E "\"LegacyManufacturerID\"=${LG_VENDOR}([^0-9]|\$)" | head -n 1 || true)
if [[ -z "$line" ]]; then
  echo "No LG display found. Nothing was changed. Displays macOS reports:"
  ioreg -lw0 | grep -o '"ProductAttributes"={[^}]*}' || echo "(none listed)"
  exit 1
fi

vid=$(sed -nE 's/.*"LegacyManufacturerID"=([0-9]+).*/\1/p' <<<"$line")
pid=$(sed -nE 's/.*"ProductAttributes"=\{[^}]*"ProductID"=([0-9]+).*/\1/p' <<<"$line")
name=$(sed -nE 's/.*"ProductAttributes"=\{[^}]*"ProductName"="([^"]*)".*/\1/p' <<<"$line")

if [[ ! "$vid" =~ ^[0-9]+$ || ! "$pid" =~ ^[0-9]+$ ]]; then
  echo "Couldn't read the display's IDs. Nothing was changed. Raw ioreg line:"
  echo "$line"
  exit 1
fi

# Hard safety stop: never write an override for an Apple-made (built-in) display.
if [[ "$vid" == "1552" ]]; then
  echo "That's an Apple display (vendor 0x610). Refusing to continue. Nothing was changed."
  exit 1
fi

vhex=$(printf '%x' "$vid")
phex=$(printf '%x' "$pid")
dir="$OVR_ROOT/DisplayVendorID-$vhex"
file="$dir/DisplayProductID-$phex"

if [[ "${1:-}" == "uninstall" ]]; then
  sudo rm -f "$file"
  if [[ -f "$file.bak" ]]; then
    sudo mv "$file.bak" "$file"
    echo "Restored the previous override."
  fi
  sudo rmdir "$dir" 2>/dev/null || true
  sudo defaults delete "$WS_PREFS" DisplayResolutionEnabled 2>/dev/null || true
  echo "Removed. Reboot to finish."
  exit 0
fi

echo "Found: ${name:-unknown} (vendor $vid / 0x$vhex, product $pid / 0x$phex)"
echo "Will write: $file"
echo "Adding HiDPI sizes: ${SIZES[*]}"
read -r -p "Continue? [y/N] " ans
[[ "$ans" == [yY] ]] || { echo "Cancelled."; exit 0; }

# scale-resolutions entries (big-endian). Per size, three entries:
#   1. the HiDPI mode:   2w, 2h, flags 0x9, 0x200000
#   2. its 2x backing:   2w, 2h
#   3. the 1x size:      w, h
hidpi_mode() { printf '%08x%08x0000000900200000' "$1" "$2" | xxd -r -p | base64; }
plain()      { printf '%08x%08x' "$1" "$2" | xxd -r -p | base64; }

entries=""
for s in "${SIZES[@]}"; do
  w=${s%x*}
  h=${s#*x}
  entries+="    <data>$(hidpi_mode $((w * 2)) $((h * 2)))</data>"$'\n'
  entries+="    <data>$(plain $((w * 2)) $((h * 2)))</data>"$'\n'
  entries+="    <data>$(plain "$w" "$h")</data>"$'\n'
done

tmp=$(mktemp)
cat > "$tmp" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>DisplayProductName</key>
  <string>${name:-External} (HiDPI)</string>
  <key>DisplayVendorID</key>
  <integer>$vid</integer>
  <key>DisplayProductID</key>
  <integer>$pid</integer>
  <key>scale-resolutions</key>
  <array>
$entries  </array>
</dict>
</plist>
EOF

plutil -lint "$tmp" >/dev/null

sudo mkdir -p "$dir"
# Back up someone else's override, but just replace one this script wrote earlier.
if [[ -f "$file" ]] && ! grep -q '(HiDPI)</string>' "$file"; then
  sudo cp "$file" "$file.bak"
  echo "Backed up an existing override to $file.bak"
fi
sudo cp "$tmp" "$file"
sudo chmod 644 "$file"
sudo defaults write "$WS_PREFS" DisplayResolutionEnabled -bool true
rm -f "$tmp"

echo
echo "Done. Reboot, then go to System Settings > Displays > select the LG >"
echo "turn on 'Show all resolutions' and pick 2752 x 1152."
