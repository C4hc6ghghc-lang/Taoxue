#!/bin/bash
# Local device build. No credentials, repository access or cloud runner required.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]] || ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
  echo '请在安装了 Xcode 26 或更新版本和 iOS SDK 的 Mac 上运行。' >&2
  exit 1
fi
xcodebuild -version
command -v python3 >/dev/null
project=Taoxue.xcodeproj/project.pbxproj
version=$(sed -n 's/.*MARKETING_VERSION = \([0-9.]*\);.*/\1/p' "$project" | sort -u)
number=$(sed -n 's/.*CURRENT_PROJECT_VERSION = \([0-9]*\);.*/\1/p' "$project" | sort -u)
[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ && "$number" =~ ^[0-9]+$ ]] || { echo '请检查工程的版本号。'; exit 1; }
# Work on a temporary copy, so a previous archive can never be mistaken for this build.
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
mkdir "$temp/ci"
cp ci/ipa.sh "$temp/ci/"
cp -R Taoxue Taoxue.xcodeproj Tests "$temp/"
(
  cd "$temp"
  MODE=unsigned BUNDLE_ID=com.taoxue.study GITHUB_RUN_NUMBER="$number" bash ci/ipa.sh
)
mkdir -p build
dest=$(mktemp -d "$PWD/build/Taoxue-$version-XXXXXX")
target="$dest/TX${version//./}.ipa"
python3 ci/repack.py "$temp/build/Taoxue-unsigned.ipa" "$target"
python3 - "$target" "$version" "$number" <<'PY'
import sys, plistlib, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    info = plistlib.loads(z.read("Payload/Taoxue.app/Info.plist"))
    if (info['CFBundleIdentifier'], info['CFBundleShortVersionString'], info['CFBundleVersion']) != ('com.taoxue.study',sys.argv[2],sys.argv[3]):
        raise SystemExit("应用标识或版本与工程不一致，请勿安装。")
PY
echo "未签名安装包已生成 $target"
echo '请先备份，保留旧版，用原来的签名团队和实际应用标识覆盖安装。'
open -R "$target"
