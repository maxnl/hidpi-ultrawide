#!/bin/bash
# mock-test.sh: run hidpi-ultrawide.sh end to end WITHOUT touching the real system.
#
# Fakes the macOS tools the script calls (ioreg, sudo, plutil, defaults, and xxd
# if it is missing) and points the override folder at a temporary directory.
# Works on macOS or Linux. Nothing is written outside the temp folder.
#
#   bash tests/mock-test.sh
#
# The fake ioreg output imitates a MacBook built-in screen (vendor 1552, must be
# skipped), an LG 34" 3440x1440 listed twice (must be de-duplicated), and a
# Samsung 5120x1440 whose name contains "&" (must be XML-escaped).

set -eo pipefail

here=$(cd "$(dirname "$0")" && pwd)
script="$here/../hidpi-ultrawide.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/overrides"

cat > "$work/bin/ioreg" <<'EOF'
#!/bin/bash
cat <<'X'
    | |   "DisplayAttributes" = {"ProductAttributes"={"ManufacturerID"="APP","ProductID"=53000704963649,"LegacyManufacturerID"=1552,"ProductName"=""},"NativeFormatHorizontalPixels"=3456,"NativeFormatVerticalPixels"=2234}
    | |   "DisplayAttributes" = {"ProductAttributes"={"ManufacturerID"="GSM","ProductID"=30815,"LegacyManufacturerID"=7789,"ProductName"="LG ULTRAWIDE"},"NativeFormatHorizontalPixels"=3440,"NativeFormatVerticalPixels"=1440}
    | |   "DisplayAttributes" = {"ProductAttributes"={"ManufacturerID"="GSM","ProductID"=30815,"LegacyManufacturerID"=7789,"ProductName"="LG ULTRAWIDE"},"NativeFormatHorizontalPixels"=3440,"NativeFormatVerticalPixels"=1440}
    | |   "DisplayAttributes" = {"ProductAttributes"={"ManufacturerID"="SAM","ProductID"=29000,"LegacyManufacturerID"=19501,"ProductName"="Odyssey G9 & co"},"NativeFormatHorizontalPixels"=5120,"NativeFormatVerticalPixels"=1440}
X
EOF
printf '#!/bin/bash\n"$@"\n' > "$work/bin/sudo"
printf '#!/bin/bash\nexit 0\n' > "$work/bin/plutil"
printf '#!/bin/bash\necho "[defaults $*]"\n' > "$work/bin/defaults"
if ! command -v xxd >/dev/null 2>&1; then
  printf '#!/bin/bash\npython3 -c "import sys; sys.stdout.buffer.write(bytes.fromhex(sys.stdin.read().strip()))"\n' > "$work/bin/xxd"
fi
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH"

sed "s#/Library/Displays/Contents/Resources/Overrides#$work/overrides#" "$script" > "$work/test.sh"

fail=0
check() { if eval "$2"; then echo "ok   - $1"; else echo "FAIL - $1"; fail=1; fi; }
hexof() { printf '%s' "$1" | base64 -d 2>/dev/null | od -An -tx1 | tr -d ' \n'; }

out=$(bash "$work/test.sh" list)
check "list skips the Apple built-in display" '! grep -q "vendor 1552" <<<"$out"'
check "list shows the LG once" '[[ $(grep -c "LG ULTRAWIDE" <<<"$out") -eq 1 ]]'
check "list reads the LG native resolution" 'grep -q "3440x1440" <<<"$out"'

out=$(printf '1\ny\n' | bash "$work/test.sh")
lg="$work/overrides/DisplayVendorID-1e6d/DisplayProductID-785f"
check "LG override written at the hex vendor/product path" '[[ -f "$lg" ]]'
check "LG sizes are the expected five" 'grep -q "3096x1296 2752x1152 2580x1080 2294x960 2150x900" <<<"$out"'
first=$(grep -o '<data>[^<]*</data>' "$lg" | head -3 | sed 's/<[^>]*>//g')
e1=$(sed -n 1p <<<"$first"); e2=$(sed -n 2p <<<"$first"); e3=$(sed -n 3p <<<"$first")
check "entry 1 = HiDPI mode 6192x2592 flags 0x9 0x200000" '[[ $(hexof "$e1") == 0000183000000a200000000900200000 ]]'
check "entry 2 = 2x backing 6192x2592" '[[ $(hexof "$e2") == 0000183000000a20 ]]'
check "entry 3 = 1x size 3096x1296" '[[ $(hexof "$e3") == 00000c1800000510 ]]'
check "15 entries for 5 sizes" '[[ $(grep -c "<data>" "$lg") -eq 15 ]]'
check "product name carries the (HiDPI) marker" 'grep -q "<string>LG ULTRAWIDE (HiDPI)</string>" "$lg"'
check "WindowServer flag set" 'grep -q "DisplayResolutionEnabled -bool true" <<<"$out"'

out=$(printf '2\ny\n' | bash "$work/test.sh")
sam="$work/overrides/DisplayVendorID-4c2d/DisplayProductID-7148"
check "super-ultrawide sizes stay within the 7680 backing limit" 'grep -q "HiDPI sizes to add: 3840x1080 3414x960 3200x900" <<<"$out"'
check "& in a display name is XML-escaped" 'grep -q "Odyssey G9 &amp; co (HiDPI)" "$sam"'

out=$(printf '1\nn\n' | bash "$work/test.sh")
check "answering n changes nothing" 'grep -q "Cancelled" <<<"$out"'

echo '<plist><dict><key>DisplayProductName</key><string>Other tool</string></dict></plist>' > "$work/other"
cp "$work/other" "$lg"
printf '1\ny\n' | bash "$work/test.sh" >/dev/null
check "a foreign override is backed up to .bak" '[[ -f "$lg.bak" ]] && grep -q "Other tool" "$lg.bak"'

out=$(bash "$work/test.sh" uninstall)
check "uninstall restores the foreign override" 'grep -q "Other tool" "$lg" && [[ ! -f "$lg.bak" ]]'
check "uninstall removes the script's own override" '[[ ! -e "$sam" ]]'
check "uninstall clears the WindowServer flag" 'grep -q "defaults delete" <<<"$out"'

echo
if [[ $fail -eq 0 ]]; then echo "All checks passed."; else echo "Some checks failed."; exit 1; fi
