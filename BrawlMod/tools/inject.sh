#!/usr/bin/env bash
# inject.sh — inject BrawlMod.dylib into a DECRYPTED Brawl Stars IPA and re-sign.
# Manual alternative to Sideloadly's "inject + sign" (which is easier for non-JB).
#
# Requirements on macOS:
#   - insert_dylib   (https://github.com/Tyilo/insert_dylib) on PATH
#   - codesign + a valid signing identity (free Apple ID dev cert works)
#   - a .mobileprovision matching that identity (for on-device install)
#
# Usage:
#   ./inject.sh <clean-decrypted.ipa> <BrawlMod.dylib> <"Signing Identity"> <embedded.mobileprovision>
set -euo pipefail

IPA="$1"; DYLIB="$2"; IDENTITY="$3"; PROFILE="${4:-}"
WORK="$(mktemp -d)"
OUT="BrawlStars-modded.ipa"

echo "[*] unpacking $IPA"
unzip -q "$IPA" -d "$WORK"
APP="$(ls -d "$WORK"/Payload/*.app)"
BIN="$APP/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")"
echo "[*] app binary: $BIN"

echo "[*] copying dylib into bundle"
cp "$DYLIB" "$APP/BrawlMod.dylib"

echo "[*] adding load command (LC_LOAD_DYLIB)"
# --inplace edits the Mach-O; --all-yes auto-confirms; strip code sig first.
insert_dylib --inplace --all-yes \
  "@executable_path/BrawlMod.dylib" "$BIN"

echo "[*] embedding provisioning profile"
if [[ -n "$PROFILE" ]]; then
  cp "$PROFILE" "$APP/embedded.mobileprovision"
fi

# Extract entitlements from the provisioning profile for signing.
ENT="$WORK/ent.plist"
if [[ -n "$PROFILE" ]]; then
  security cms -D -i "$PROFILE" > "$WORK/prov.plist"
  /usr/libexec/PlistBuddy -x -c 'Print :Entitlements' "$WORK/prov.plist" > "$ENT"
fi

echo "[*] signing dylib + any frameworks"
codesign --force --sign "$IDENTITY" "$APP/BrawlMod.dylib"
if [[ -d "$APP/Frameworks" ]]; then
  find "$APP/Frameworks" -name "*.dylib" -o -name "*.framework" | while read -r f; do
    codesign --force --sign "$IDENTITY" "$f" || true
  done
fi

echo "[*] signing app bundle"
if [[ -n "$PROFILE" ]]; then
  codesign --force --sign "$IDENTITY" --entitlements "$ENT" "$APP"
else
  codesign --force --sign "$IDENTITY" "$APP"
fi

echo "[*] repacking -> $OUT"
( cd "$WORK" && zip -qr "$OLDPWD/$OUT" Payload )
rm -rf "$WORK"
echo "[+] done: $OUT  (install via AltStore/Sideloadly/ideviceinstaller)"
