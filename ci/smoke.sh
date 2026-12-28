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
# Install a genuine 2.0 simulator build first. Only the DEBUG smoke harness
# seeds two PencilKit strokes and a page memo before the normal 2.0 save path runs.
legacy=7f602f1a195f78571fc400538357e1a8789c764f
mkdir -p "$tmp/old"
git archive "$legacy" Taoxue Taoxue.xcodeproj | tar -xf - -C "$tmp/old"
sed -i '' 's/if wide { board.openPin(pin) }/UserDefaults.standard.set(3.25, forKey: "paper.speed"); board.replace(original); let legacyID = UUID(); store.saveMemoText("旧版随记", id: legacyID, at: PageAddress(book)); store.stageMemo(original, id: legacyID, at: PageAddress(book)); var joined = NoteJoin(leaf.paper.size, width: .whole, left: true); joined.folded = true; book.pages[0].memo?.join = joined; store.flush()/' "$tmp/old/Taoxue/SimulatorChecks.swift"
sed -i '' 's/PaperProbe.capture(in: board.window!, version: "new")/PaperProbe.capture(in: board.window!, version: "old")/' "$tmp/old/Taoxue/SimulatorChecks.swift"
xcodebuild -quiet -project "$tmp/old/Taoxue.xcodeproj" -scheme Taoxue -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$tmp/oldDD" \
  ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" CURRENT_PROJECT_VERSION=23 build
old="$tmp/oldDD/Build/Products/Debug-iphonesimulator/Taoxue.app"
test "$bundle" = "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$old/Info.plist")"
run_screen() {
  local marker=$1 output=$2 launch pid root
  shift 2
  launch=$(xcrun simctl launch --stderr="$tmp/launch.log" "$device" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN "$@")
  pid=${launch##* }
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  if [[ "$marker" != "-" ]]; then
    for i in {1..110}; do
      if ! kill -0 "$pid" 2>/dev/null; then
        tail -60 "$tmp/launch.log" || true
        for sample in "$root"/tmp/practice-*.pdf; do
          if [[ -f "$sample" ]]; then cp "$sample" "$out/"; fi
        done
        for image in "$root"/tmp/workspace-*.png; do
          if [[ -f "$image" ]]; then cp "$image" "$out/$label-$(basename "$image")"; fi
        done
        return 1
      fi
      if [[ -f "$root/tmp/$marker" ]]; then break; fi
      sleep 1
    done
    test -f "$root/tmp/$marker"
    rm -f "$root/tmp/$marker"
  fi
  if [[ "$marker" = "-" ]]; then sleep 3; elif [[ "$output" != "-" ]]; then sleep 1; fi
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
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  cp "$root/tmp/clarity-old.png" "$out/$label-clarity-old.png"
  xcrun simctl install "$device" "$app"
  run_screen editor-verified -editor -checkEditor -verifyUpgrade
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  cp "$root/tmp/clarity-new.png" "$out/$label-clarity-new.png"
  echo "Upgrade OK: 2.0 to 2.1, PDF, pin, current book, PencilKit strokes, 3.25x paper speed and folded margin ($model)"
  run_screen - ""
  run_screen - -layout -showLayout
  run_screen intake-verified -library -checkLibrary
  run_screen - -actions -showActions
  echo "Intake OK: failure isolation, originals, PDF annotation, output, A4, provider-backed PDF, large sheet ($model)"
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  if [[ "$label" = "iPad" ]]; then
    cp "$root"/tmp/practice-*.pdf "$out/"
  fi
  python3 ci/fixture.py "$root/Documents/Inbox/高中数学 · 导入测试.pdf"
  run_screen share-verified -receipt -checkShare
  echo "Shared document handler OK: 315.2 MB PDF, Inbox discovery, repeat collection and disk read ($model)"
  run_screen - -exam -cardMaker
  if [[ "$label" = "iPad" ]]; then
    run_screen picker-verified -picker -checkPicker
    echo "UIKit picker presented on iPad"
  fi
  run_screen flow-verified - -flowTest
  for image in "$root"/tmp/workspace-*.png; do
    if [[ -f "$image" ]]; then
      cp "$image" "$out/$label-$(basename "$image")"
    fi
  done
  test -s "$out/$label-workspace-note.png"
  for part in ink return half left double zoom text study tint more note-tall note-full solo quiet detail textbook; do
    test -s "$out/$label-workspace-$part.png"
  done
  if [[ "$label" == "iPad" ]]; then
    for kind in source spread wide clean; do
      cp "$root/tmp/practice-$kind.pdf" "$out/"
    done
  fi
  echo "Print output OK: selected span, optional folded ink, left/right attachments, long typed text, unchanged source ($model)"
  echo "Search OK: Chinese PDF selection after reordering, direct lookup and 608 matching workbook pages ($model)"
  run_screen switch-verified -switch -switchTest
  for panel in find ink pdf speed; do
    cp "$root/tmp/panel-$panel.png" "$out/$label-panel-$panel.png"
  done
  run_screen - -recent
  run_screen - -sea -deskSea
  run_screen - -pine -deskPine
  run_screen - -iris -deskIris
  run_screen backup-verified - -auditBackup
  echo "Backup OK: progress, editable Inbox deduplication, full restore, 315 MB file and page note ($model)"
  echo "Switch OK: return location, saved pens, active canvas and independent handwriting after reopening ($model)"
  echo "Joined note OK: old memo, half right, whole left, double, pinch scale, independent history, fold, restore, desk, tint ($model)"
  echo "Paper OK: native ink zoom, bounded tiles, pan registration, restore split and full page note history ($model)"
  test -s "$out/$label-workspace-paired.png"
  test -s "$out/$label-workspace-commands.png"
  test -s "$out/$label-workspace-tools.png"
  test -s "$out/$label-workspace-page.png"
  test -s "$out/$label-actions.png"
  test -s "$out/$label-workspace-classic.png"
  echo "Interface OK: simple/inline commands, switch to classic and back, same page, scrolls, ink, undos and page memo ($model)"
  if [[ "$label" == "iPad" ]]; then
    test -s "$out/$label-workspace-triple.png"
    echo "Wide iPad viewport OK: both linked drafts visible, independent undo+redo and PencilKit storage verified"
  fi
  echo "Draft and notes: old and newly linked drafts, zoom retention, separate typed and handwritten memo, narrow and wide layouts ($model)"
  echo "Continuous annotation: page 156 / 1216, page boundary, left/right split, ink on both sides, delete and reload OK ($model)"
  xcrun simctl shutdown "$device"
  device=""
done < "$tmp/targets"
test -s "$out/iPhone-17.png" && test -s "$out/iPad.png"
