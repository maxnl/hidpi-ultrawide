#!/bin/bash
# hidpi-ultrawide.sh: add sharp HiDPI ("Retina-style") modes to a sub-4K external
# monitor on an Apple Silicon Mac. Uses only tools built into macOS; installs nothing.
#
#   bash hidpi-ultrawide.sh list        show connected external displays (changes nothing)
#   bash hidpi-ultrawide.sh             pick a display, preview the sizes, confirm, install
#   bash hidpi-ultrawide.sh uninstall   remove every override this script wrote
#
# After install or uninstall: unplug and re-plug the monitor (or reboot). Then open
# System Settings > Displays > the monitor > turn on "Show all resolutions" and pick
# one of the new sizes, the entry WITHOUT "(low resolution)".
#
# The built-in screen is never touched: Apple-made displays (vendor 1552) are skipped,
# and each override applies only to one monitor model's vendor/product ID.

set -eo pipefail

OVR_ROOT="/Library/Displays/Contents/Resources/Overrides"
WS_PREFS="/Library/Preferences/com.apple.windowserver"
APPLE_VENDOR=1552
# "Looks like" sizes to offer, as a share of the panel's native width (per mille).
PERMILLE="900 800 750 667 625"
# Largest 2x backing width macOS allows on Pro/Max/Ultra chips (8K). Base M1/M2 allow 6144,
# so some larger sizes may not appear there; macOS silently drops sizes past the limit.
MAX_BACKING_W=7680

uninstall_all() {
  local removed=0 f dir
  for f in "$OVR_ROOT"/DisplayVendorID-*/DisplayProductID-*; do
    [[ -f "$f" ]] || continue
    case "$f" in *.bak) continue ;; esac
    if grep -q '(HiDPI)</string>' "$f"; then
      sudo rm -f "$f"
      if [[ -f "$f.bak" ]]; then
        sudo mv "$f.bak" "$f"
        echo "Restored the previous override: $f"
      fi
      dir=$(dirname "$f")
      sudo rmdir "$dir" 2>/dev/null || true
      echo "Removed: $f"
      removed=1
    fi
  done
  if [[ $removed -eq 0 ]]; then
    echo "No overrides from this script were found. Nothing was changed."
    exit 0
  fi
  sudo defaults delete "$WS_PREFS" DisplayResolutionEnabled 2>/dev/null || true
  echo "Done. Unplug and re-plug the monitor (or reboot) to finish."
  exit 0
}

[[ "${1:-}" == "uninstall" ]] && uninstall_all

# Collect external displays (anything not made by Apple), one entry per model.
NAMES=() VIDS=() PIDS=() NWS=() NHS=()
seen=" "
while IFS= read -r line; do
  vid=$(sed -nE 's/.*"LegacyManufacturerID"=([0-9]+).*/\1/p' <<<"$line")
  pid=$(sed -nE 's/.*"ProductAttributes"=\{[^}]*"ProductID"=([0-9]+).*/\1/p' <<<"$line")
  [[ "$vid" =~ ^[0-9]+$ && "$pid" =~ ^[0-9]+$ ]] || continue
  [[ "$vid" == "$APPLE_VENDOR" ]] && continue
  case "$seen" in *" $vid:$pid "*) continue ;; esac
  seen="$seen$vid:$pid "
  name=$(sed -nE 's/.*"ProductAttributes"=\{[^}]*"ProductName"="([^"]*)".*/\1/p' <<<"$line")
  nw=$(sed -nE 's/.*"NativeFormatHorizontalPixels"=([0-9]+).*/\1/p' <<<"$line")
  nh=$(sed -nE 's/.*"NativeFormatVerticalPixels"=([0-9]+).*/\1/p' <<<"$line")
  NAMES+=("${name:-External display}") VIDS+=("$vid") PIDS+=("$pid") NWS+=("$nw") NHS+=("$nh")
done < <(ioreg -lw0 | grep '"DisplayAttributes"' || true)

count=${#VIDS[@]}
if [[ $count -eq 0 ]]; then
  echo "No external display found. Connect the monitor, wake it, and try again. Nothing was changed."
  exit 1
fi

echo "External displays:"
for ((i = 0; i < count; i++)); do
  res="${NWS[$i]}x${NHS[$i]}"
  [[ "$res" == "x" ]] && res="native resolution not reported"
  printf '  %d) %s  (vendor %d / 0x%x, product %d / 0x%x, %s)\n' \
    $((i + 1)) "${NAMES[$i]}" "${VIDS[$i]}" "${VIDS[$i]}" "${PIDS[$i]}" "${PIDS[$i]}" "$res"
done
[[ "${1:-}" == "list" ]] && exit 0

if [[ $count -eq 1 ]]; then
  n=0
else
  read -r -p "Which display? [1-$count] " pick
  [[ "$pick" =~ ^[0-9]+$ && $pick -ge 1 && $pick -le $count ]] || { echo "Cancelled."; exit 0; }
  n=$((pick - 1))
fi

name=${NAMES[$n]} vid=${VIDS[$n]} pid=${PIDS[$n]} nw=${NWS[$n]} nh=${NHS[$n]}

if [[ ! "$nw" =~ ^[0-9]+$ || ! "$nh" =~ ^[0-9]+$ ]]; then
  read -r -p "Couldn't read the native resolution. Type it (for example 3440x1440): " native
  nw=${native%x*}
  nh=${native#*x}
  [[ "$nw" =~ ^[0-9]+$ && "$nh" =~ ^[0-9]+$ ]] || { echo "Not a resolution. Nothing was changed."; exit 1; }
fi

if [[ $nh -ge 2160 ]]; then
  echo "Note: this is a ${nw}x${nh} panel. macOS usually offers HiDPI on 4K-class displays already."
fi

# Work out the sizes: same aspect ratio as the panel, even numbers, within the backing limit.
SIZES=()
for pm in $PERMILLE; do
  w=$((nw * pm / 1000 / 2 * 2))
  h=$(((w * nh + nw / 2) / nw))
  h=$(((h + 1) / 2 * 2))
  ((w * 2 > MAX_BACKING_W)) && continue
  SIZES+=("${w}x${h}")
done
if [[ ${#SIZES[@]} -eq 0 ]]; then
  echo "No sizes fit this Mac's limits for a ${nw}x${nh} panel. Nothing was changed."
  exit 1
fi

vhex=$(printf '%x' "$vid")
phex=$(printf '%x' "$pid")
dir="$OVR_ROOT/DisplayVendorID-$vhex"
file="$dir/DisplayProductID-$phex"

echo
echo "Display:  $name (${nw}x${nh})"
echo "Will write: $file"
echo "HiDPI sizes to add: ${SIZES[*]}"
read -r -p "Continue? [y/N] " ans
[[ "$ans" == [yY] ]] || { echo "Cancelled. Nothing was changed."; exit 0; }

# scale-resolutions entries (big-endian, base64). Per size, three entries:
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

safe_name=$(printf '%s' "$name" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')

tmp=$(mktemp)
cat > "$tmp" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>DisplayProductName</key>
  <string>${safe_name} (HiDPI)</string>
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
# Back up an override from somewhere else, but just replace one this script wrote earlier.
if [[ -f "$file" ]] && ! grep -q '(HiDPI)</string>' "$file"; then
  sudo cp "$file" "$file.bak"
  echo "Backed up an existing override to $file.bak"
fi
sudo cp "$tmp" "$file"
sudo chmod 644 "$file"
sudo defaults write "$WS_PREFS" DisplayResolutionEnabled -bool true
rm -f "$tmp"

echo
echo "Done. Unplug and re-plug the monitor (or reboot). Then System Settings > Displays >"
echo "select the monitor > turn on 'Show all resolutions' > pick a size WITHOUT '(low resolution)'."
