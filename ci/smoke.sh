#!/bin/bash
# Build one simulator binary, then launch it on a phone and tablet in sequence.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/screens
out="$PWD/build/screens"
tmp=$(mktemp -d)
device=""
cleanup() {
  if [[ -n "$device" ]]; then xcrun simctl shutdown "$device" || true; fi
  rm -rf "$tmp"
}
trap cleanup EXIT
xcrun simctl list devices available -j > "$tmp/devices.json"
python3 - "$tmp/devices.json" > "$tmp/targets" <<'PY'
import json,sys
groups=json.load(open(sys.argv[1]))['devices']
versions=sorted((k for k in groups if '.iOS-' in k),key=lambda k:tuple(map(int,k.split('.iOS-')[1].split('-'))),reverse=True)
devices=[d for version in versions for d in groups[version] if d['isAvailable']]
for label,prefix in [('iPhone-17','iPhone 17'),('iPad','iPad')]:
    choices=[d for d in devices if d['name']==prefix or d['name'].startswith(prefix+' ')]
    if label=='iPad':
        choices.sort(key=lambda d: ('iPad Air' not in d['name'], 'M3' not in d['name'], '11-inch' not in d['name']))
    else:
        choices.sort(key=lambda d: d['name']!=prefix)
    match=next(iter(choices), None)
    if not match:
        sys.exit('No available simulator for '+label)
    print(match['udid'],label,match['name'])
PY
xcodebuild -quiet -project Taoxue.xcodeproj -scheme Taoxue -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$tmp/DD" \
  ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" build
app="$tmp/DD/Build/Products/Debug-iphonesimulator/Taoxue.app"
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
# Install a genuine 1.2 simulator build first. Only the DEBUG smoke harness
# seeds two PencilKit strokes before the normal 1.2 save path runs.
legacy=9c7b785908d5c917afc82ebeb7679ec19728d575
mkdir -p "$tmp/old"
git archive "$legacy" Taoxue Taoxue.xcodeproj | tar -xf - -C "$tmp/old"
sed -i '' 's/if wide { board.openPin(pin) }/board.replace(original); store.flush()/' "$tmp/old/Taoxue/SimulatorChecks.swift"
xcodebuild -quiet -project "$tmp/old/Taoxue.xcodeproj" -scheme Taoxue -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$tmp/oldDD" \
  ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" CURRENT_PROJECT_VERSION=7 build
old="$tmp/oldDD/Build/Products/Debug-iphonesimulator/Taoxue.app"
test "$bundle" = "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$old/Info.plist")"
run_screen() {
  local marker=$1 output=$2 launch pid root
  shift 2
  launch=$(xcrun simctl launch "$device" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN "$@")
  pid=${launch##* }
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  if [[ "$marker" != "-" ]]; then
    for i in {1..32}; do
      kill -0 "$pid"
      if [[ -f "$root/tmp/$marker" ]]; then break; fi
      sleep 1
    done
    test -f "$root/tmp/$marker"
    rm -f "$root/tmp/$marker"
  fi
  sleep 4
  kill -0 "$pid"
  if [[ "$output" != "-" ]]; then
    xcrun simctl io "$device" screenshot "$out/$label$output.png"
  fi
  xcrun simctl terminate "$device" "$bundle"
}
while read -r device label model; do
  echo "Launch test: $model ($device)"
  xcrun simctl bootstatus "$device" -b
  xcrun simctl install "$device" "$old"
  run_screen editor-verified - -checkEditor
  xcrun simctl install "$device" "$app"
  run_screen editor-verified -editor -checkEditor -verifyUpgrade
  echo "Upgrade OK: 1.2 to 1.3, PDF, pin, current book, PencilKit strokes ($model)"
  run_screen - ""
  run_screen intake-verified -library -checkLibrary
  echo "Intake OK: failure isolation, originals, PDF annotation, output, A4, large sheet ($model)"
  run_screen - -exam -cardMaker
  xcrun simctl shutdown "$device"
  device=""
done < "$tmp/targets"
test -s "$out/iPhone-17.png" && test -s "$out/iPad.png"
