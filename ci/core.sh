#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
swiftc -parse Taoxue/*.swift
sources=(Taoxue/{ShelfIndex,PageOutput,QuartzText,TextMatch,Journal,Preferences,Word,Storage,Models,Archive,Mesh,PetMotion,Handwriting,Interaction,Workspace,Interface,Stationery,LocalFiles}.swift)
if [[ "${1:-}" == "--replay" ]]; then
  swiftc -O -D CORE_TEST "${sources[@]}" Tests/ShelfReplay/main.swift -o "$dir/replay"
  "$dir/replay"
  exit 0
fi
if [[ "${1:-}" == "--perf" ]]; then
  swiftc -O -D CORE_TEST "${sources[@]}" Tests/ShelfPerformance/main.swift -o "$dir/perf"
  "$dir/perf"
  exit 0
fi
if [[ "${1:-}" == "--calendar" ]]; then
  swiftc -D CORE_TEST "${sources[@]}" Tests/StudyCalendar/main.swift -o "$dir/calendar"
  "$dir/calendar"
  exit 0
fi
if [[ "${1:-}" == "--stress" ]]; then
  swiftc -D CORE_TEST "${sources[@]}" Tests/WorkspaceStress/main.swift -o "$dir/stress"
  "$dir/stress"
  exit 0
fi
swiftc -D CORE_TEST "${sources[@]}" Tests/main.swift -o "$dir/core"
"$dir/core" Taoxue/Assets.xcassets/fd.imageset/fd.jpg "$dir/notes.docx"
python3 - "$dir/notes.docx" <<'PY'
from zipfile import ZipFile
import sys,xml.etree.ElementTree as ET
with ZipFile(sys.argv[1]) as z:
    assert not z.testzip()
    for name in z.namelist():
        if not name.endswith('.jpg'): ET.fromstring(z.read(name))
    assert len(z.namelist()) == 6
    print('✓ Word 双页 ZIP、CRC 与 XML')
PY
