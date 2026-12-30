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
for label,prefix in [('iPad','iPad'),('iPhone-17','iPhone 17')]:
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
# Let first-boot migration overlap the two compiler invocations. The
# bootstatus barrier below still waits before installing either build.
device=$(awk '$2=="iPad" {print $1}' "$tmp/targets")
xcrun simctl boot "$device" || echo "Will retry with bootstatus before the upgrade check."
xcodebuild -quiet -project Taoxue.xcodeproj -scheme Taoxue -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$tmp/DD" \
  ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" build
app="$tmp/DD/Build/Products/Debug-iphonesimulator/Taoxue.app"
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
# Install a genuine 2.7 simulator build first. Only the DEBUG smoke harness
# seeds two PencilKit strokes and a page memo before the normal 2.7 save path runs.
legacy=62fd1373cd69a049316c9d1820fb3fbf6cc0210c
mkdir -p "$tmp/old"
git archive "$legacy" Taoxue Taoxue.xcodeproj | tar -xf - -C "$tmp/old"
sed -i '' 's/if wide { board.openPin(pin) }/UserDefaults.standard.set(3.25, forKey: "paper.speed"); UserDefaults.standard.synchronize(); board.replace(original); let legacyID = UUID(); store.saveMemoText("旧版随记", id: legacyID, at: PageAddress(book)); store.stageMemo(original, id: legacyID, at: PageAddress(book)); var joined = NoteJoin(leaf.paper.size, width: .whole, left: true); joined.folded = true; store.library.books[0].pages[0].memo?.join = joined; store.flush()/' "$tmp/old/Taoxue/SimulatorChecks.swift"
sed -i '' 's/PaperProbe.capture(in: board.window!, version: "new")/PaperProbe.capture(in: board.window!, version: "old")/' "$tmp/old/Taoxue/SimulatorChecks.swift"
xcodebuild -quiet -project "$tmp/old/Taoxue.xcodeproj" -scheme Taoxue -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$tmp/oldDD" \
  ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" CURRENT_PROJECT_VERSION=50 build
old="$tmp/oldDD/Build/Products/Debug-iphonesimulator/Taoxue.app"
test "$bundle" = "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$old/Info.plist")"
run_screen() {
  local marker=$1 output=$2 launch pid root
  shift 2
  if [[ "$marker" == "-" ]]; then
    marker=home-ready
    set -- "$@" -waitForHome
  fi
  echo "Starting $label $marker $*"
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  rm -f "$root/tmp/launch.log" "$root/tmp/upgrade-check" "$root/tmp/$marker"
  launch=$(xcrun simctl launch --stderr="$root/tmp/launch.log" "$device" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN "$@")
  pid=${launch##* }
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  if [[ "$marker" != "-" ]]; then
    local attempts=110
    if [[ "$marker" == share-verified ]]; then attempts=155; fi
    if [[ "$marker" == flow-verified ]]; then attempts=270; fi
    for ((i=0; i<attempts; i++)); do
      if ! kill -0 "$pid" 2>/dev/null; then
        echo "Stopped while waiting for $marker"
        tail -40 "$root/tmp/launch.log" || true
        cat "$root/tmp/upgrade-check" || true
        xcrun simctl spawn "$device" log show --last 30s --style compact --predicate 'process == "Taoxue" AND (messageType == error OR messageType == fault)' 2>/dev/null | tail -20 || true
        ls -t "$HOME"/Library/Logs/DiagnosticReports/Taoxue*.ips 2>/dev/null | head -1 | while read -r crash; do
          grep -E 'exception|faultingThread|Taoxue|triggered' "$crash" | head -15 | cut -c1-1600
        done || true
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
  if [[ "$marker" = home-ready ]]; then sleep 2; elif [[ "$output" != "-" ]]; then sleep 1; fi
  kill -0 "$pid"
  if [[ "$output" != "-" ]]; then
    xcrun simctl io "$device" screenshot "$out/$label$output.png"
  fi
  xcrun simctl terminate "$device" "$bundle"
}
# Run the optimized app with no DEBUG flags, on the same simulator and
# persistent library produced by the upgrade and large-document checks.
tablet=$(awk '$2=="iPad" { print $1 }' "$tmp/targets")
xcodebuild -quiet -project Taoxue.xcodeproj -scheme TaoxueOpening -configuration Release \
  -destination "platform=iOS Simulator,id=$tablet" -derivedDataPath "$tmp/Taps" \
  build-for-testing > "$tmp/build-taps.log" 2>&1 &
opening_build=$!
while read -r device label model; do
  echo "Launch test: $model ($device)"
  xcrun simctl bootstatus "$device" -b
  xcrun simctl install "$device" "$old"
  run_screen editor-verified - -checkEditor
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  cp "$root/tmp/clarity-old.png" "$out/$label-clarity-old.png"
  python3 - "$root" <<'CHECK'
import json, sys
from pathlib import Path
folder=Path(sys.argv[1])/'Library'/'Application Support'/'Taoxue'
data=json.loads((folder/'library.json').read_bytes())
book=data['books'][0]
page=book['pages'][0]
print('2.7 on disk:', len(data['books']),len(data['files']),bool(page.get('ink')),bool(page.get('memo',{}).get('ink')),page.get('memo',{}).get('join',{}).get('folded'))
assert book['id']==data['preferences']['recentBook'] and page['memo']['join']['folded']
assert all((folder/k['ink']).is_file() for k in [page,page['memo']])
CHECK
  echo "Previous app speed in device preferences:"
  /usr/libexec/PlistBuddy -c 'Print :paper.speed' "$root/Library/Preferences/$bundle.plist" || true
  xcrun simctl install "$device" "$app"
  run_screen editor-verified -editor -checkEditor -verifyUpgrade
  root=$(xcrun simctl get_app_container "$device" "$bundle" data)
  cp "$root/tmp/clarity-new.png" "$out/$label-clarity-new.png"
  cat "$root/tmp/upgrade-rate"
  echo "Upgrade OK: 2.7 to 2.8, PDF, pin, current book, PencilKit strokes and folded margin ($model)"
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
  echo "Toolbar OK: cross-pane undo, pen events, floating and immersive layout, restored canvas ($model)"
  for part in before-turn floating immersive ink return half left double zoom text study tint more note-full solo quiet detail textbook; do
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
  for panel in find ink pdf; do
    cp "$root/tmp/panel-$panel.png" "$out/$label-panel-$panel.png"
  done
  run_screen - -recent
  run_screen - -quick -quickSettings
  run_screen - -bottom -home.dock 底部
  run_screen backup-verified - -auditBackup
  echo "Local speed OK: 4.75 recovered after preference loss and cold launch ($model)"
  echo "Backup OK: progress, editable Inbox deduplication, full restore, 315 MB file and page note ($model)"
  echo "Switch OK: return location, saved pens, active canvas and independent handwriting after reopening ($model)"
  echo "Pinned note OK: old memo, three original sizes, stable zoom, offset and frames, blank sheet, independent history ($model)"
  echo "Note removal OK: stale id rejected, adjacent note and page objects retained on disk ($model)"
  echo "Paper OK: native ink zoom, bounded tiles, pan registration, restore split and full page note history ($model)"
  test -s "$out/$label-workspace-paired.png"
  test -s "$out/$label-workspace-commands.png"
  test -s "$out/$label-workspace-tools.png"
  test -s "$out/$label-workspace-clear.png"
  echo "Glass OK: two materials, retained ink, undo manager, page and canvas ($model)"
  test -s "$out/$label-workspace-page.png"
  test -s "$out/$label-actions.png"
  test -s "$out/$label-workspace-classic.png"
  echo "Rendering OK: 32 redundant updates skipped with canvas and undo identity preserved ($model)"
  echo "Interface OK: simple/inline commands, switch to classic and back, same page, scrolls, ink, undos and page memo ($model)"
  if [[ "$label" == "iPad" ]]; then
    test -s "$out/$label-workspace-triple.png"
    test -s "$out/$label-workspace-edge.png"
    test -s "$out/$label-workspace-near.png"
    echo "Divider OK: pinch below fit, manual pan, swap in both directions, restore zoom and canvas"
    echo "Wide iPad viewport OK: both linked drafts visible, independent undo+redo and PencilKit storage verified"
  fi
  echo "Draft and notes: old and newly linked drafts, zoom retention, separate typed and handwritten memo, narrow and wide layouts ($model)"
  echo "Continuous annotation: page 156 / 1216, page boundary, left/right split, ink on both sides, delete and reload OK ($model)"
  if [[ "$label" == "iPad" ]]; then
    wait "$opening_build" || { tail -60 "$tmp/build-taps.log"; exit 1; }
    echo "Testing taps on $model (optimized Release)"
    # Only inspect the disposable runner's explicitly named test images.
    # No display polling or screenshot code goes into the shipping app.
    copy_opening_images() {
      for image in "$HOME/Library/Developer/CoreSimulator/Devices/$device/data/Containers/Data/Application"/*/tmp/taoxue-{sidebar,display,commands,pin,failure}.png; do
        if [[ -f "$image" ]]; then cp "$image" "$out/iPad-$(basename "$image")"; fi
      done
    }
    capture_touch() (
      name=$1
      apps="$HOME/Library/Developer/CoreSimulator/Devices/$device/data/Containers/Data/Application"
      for _ in {1..960}; do
        for shot in "$apps"/*/tmp/taoxue-$name-before.png; do
          [[ -f "$shot" ]] || continue
          cp "$shot" "$out/iPad-$name-before.png"
          sleep "$2"
          xcrun simctl io "$device" screenshot "$out/iPad-$name-held.png"
          for _ in {1..80}; do
            if [[ -f "${shot%before.png}after.png" ]]; then
              cp "${shot%before.png}after.png" "$out/iPad-$name-after.png"
              break
            fi
            sleep 0.25
          done
          exit 0
        done
        sleep 0.25
      done
    )
    capture_touch touch 1.65 &
    evidence_pid=$!
    capture_touch dock 2.0 &
    dock_pid=$!
    capture_touch slide 2.25 &
    slide_pid=$!
    if ! xcodebuild -project Taoxue.xcodeproj -scheme TaoxueOpening -configuration Release \
      -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$tmp/Taps" \
      -parallel-testing-enabled NO -disableAutomaticPackageResolution test-without-building 2>&1 | tee "$tmp/taps.log" | grep -E "Opening path|error:|Test Case|TEST SUCCEEDED"; then
      grep -E "Opening path|error:|Test Case" "$tmp/taps.log" || true
      copy_opening_images
      tail -165 "$tmp/taps.log"
      xcrun simctl spawn "$device" log show --last 70s --style compact --predicate 'process == "Taoxue" AND (messageType == error OR messageType == fault)' 2>/dev/null | tail -16 || true
      ls -t "$HOME"/Library/Logs/DiagnosticReports/Taoxue-*.ips 2>/dev/null | head -1 | while read -r crash; do
        grep -E 'exception|faultingThread|triggered' "$crash" | head -7 | cut -c1-3600
      done || true
      xcrun simctl io "$device" screenshot "$out/iPad-opening-failed.png" || true
      exit 1
    fi
    kill "$evidence_pid" "$dock_pid" "$slide_pid" 2>/dev/null || true
    copy_opening_images
    grep -E 'Opening path|Test Case|TEST SUCCEEDED' "$tmp/taps.log" || true
    echo "Release UI OK: desk, pinned note, annotation notebook, organize, reader, resume and return"
  fi
  xcrun simctl shutdown "$device"
  device=""
done < "$tmp/targets"
test -s "$out/iPhone-17.png" && test -s "$out/iPad.png"
