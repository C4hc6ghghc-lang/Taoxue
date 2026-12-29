#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
swiftc -parse Taoxue/*.swift
sources=(Taoxue/{ShelfIndex,PageOutput,QuartzText,TextMatch,Journal,Preferences,Word,Storage,Models,Archive,Mesh,PetMotion,Handwriting,Interaction,Workspace,Interface,Stationery,LocalFiles}.swift)
if [[ "${1:-}" == "--upgrade23" ]]; then
  legacy=d7742049cdadf8eaf769931cccfa41cd6ca6a99d
  mkdir "$dir/v23"
  git archive "$legacy" -- 'Taoxue/*.swift' | tar -xf - -C "$dir/v23"
  old=()
  for source in "${sources[@]}"; do old+=("$dir/v23/$source"); done
  swiftc -D CORE_TEST -D LEGACY "${old[@]}" Tests/LocalUpgrade/main.swift -o "$dir/legacy"
  "$dir/legacy" "$dir/library"
  swiftc -D CORE_TEST "${sources[@]}" Tests/LocalUpgrade/main.swift -o "$dir/current"
  "$dir/current" "$dir/library"
  exit 0
fi
if [[ "${1:-}" == "--upgrade" ]]; then
  # Isolated old and new readers, same large file. Requires the 1.9 commit.
  legacy=a992ca2f5212cd5814013e42eac153d393d29fb0
  mkdir "$dir/v19"
  git archive "$legacy" -- 'Taoxue/*.swift' | tar -xf - -C "$dir/v19"
  old=("$dir/v19"/Taoxue/{Journal,Preferences,Word,Storage,Models,Archive,Mesh,PetMotion,Handwriting,Interaction,Workspace,Interface,Stationery,LocalFiles}.swift)
  swiftc -O -whole-module-optimization -D CORE_TEST -D LEGACY "${old[@]}" Tests/TransferUpgrade/main.swift -o "$dir/legacy"
  swiftc -O -whole-module-optimization -D CORE_TEST "${sources[@]}" Tests/TransferUpgrade/main.swift -o "$dir/current"
  python3 ci/fixture.py "$dir/data.pdf"
  "$dir/legacy" "$dir" write
  "$dir/current" "$dir"
  "$dir/legacy" "$dir" read
  python3 - "$dir" <<'CRC'
from pathlib import Path
import sys, zlib
for name in ('source.taobackup', 'result.taobackup'):
    path = Path(sys.argv[1]) / name
    crc = 0
    with path.open("rb") as file:
        remaining = path.stat().st_size - 24
        file.read(16)
        while remaining > 0:
            chunk = file.read(min(remaining, 1 << 20))
            assert chunk
            crc = zlib.crc32(chunk, crc)
            remaining -= len(chunk)
        assert crc == int(file.read(8), 16)
    print("✓", name, path.stat().st_size, "CRC OK")
CRC
  exit 0
fi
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
