#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${MODE:-unsigned}
id=${BUNDLE_ID:-com.taoxue.study}
[[ "$mode" == signed || "$mode" == unsigned ]] || exit 2
[[ "$id" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || exit 2
mkdir -p build
tmp=$(mktemp -d)
keychain="$tmp/build.keychain-db"
profile_path=""
cleanup() {
  if [[ -f "$keychain" ]]; then security delete-keychain "$keychain" || true; fi
  if [[ -n "$profile_path" ]]; then rm -f "$profile_path"; fi
  rm -rf "$tmp"
}
trap cleanup EXIT
sign=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=)
if [[ "$mode" == signed ]]; then
  : "${P12_BASE64:?Missing P12_BASE64}" "${P12_PASSWORD:?Missing P12_PASSWORD}" "${PROFILE_BASE64:?Missing PROFILE_BASE64}"
  printf %s "$P12_BASE64" | base64 -D > "$tmp/key.p12"
  printf %s "$PROFILE_BASE64" | base64 -D > "$tmp/profile.mobileprovision"
  security cms -D -i "$tmp/profile.mobileprovision" > "$tmp/profile.plist"
  keypass=$(openssl rand -hex 32)
  security create-keychain -p "$keypass" "$keychain"
  security set-keychain-settings -lut 1800 "$keychain"
  security unlock-keychain -p "$keypass" "$keychain"
  security import "$tmp/key.p12" -P "$P12_PASSWORD" -T /usr/bin/codesign -k "$keychain" >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keypass" "$keychain" >/dev/null
  security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"
  security find-identity -v -p codesigning "$keychain" > "$tmp/identities"
  python3 - "$tmp" "$id" <<'PY'
import sys,pathlib,plistlib,hashlib,datetime,uuid
root=pathlib.Path(sys.argv[1])
doc=plistlib.loads((root/'profile.plist').read_bytes())
ent=doc['Entitlements']
if not doc.get('ProvisionedDevices'): sys.exit('A development or Ad Hoc profile with registered devices is required')
if doc['ExpirationDate'] <= datetime.datetime.utcnow(): sys.exit('Profile expired')
if ent['application-identifier'].split('.',1)[1] != sys.argv[2]: sys.exit('Set BUNDLE_ID to match the explicit App ID')
ids=(root/'identities').read_text()
identity=next((h for h in [hashlib.sha1(c).hexdigest().upper() for c in doc['DeveloperCertificates']] if h in ids),None)
if not identity: sys.exit('Profile does not include an available valid identity')
(root/'team').write_text(doc['TeamIdentifier'][0])
(root/'uuid').write_text(str(uuid.UUID(doc['UUID'])).upper())
(root/'identity').write_text(identity)
PY
  uuid=$(cat "$tmp/uuid")
  profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  mkdir -p "$profiles"
  profile_path="$profiles/$uuid.mobileprovision"
  cp "$tmp/profile.mobileprovision" "$profile_path"
  sign=(CODE_SIGN_STYLE=Manual "DEVELOPMENT_TEAM=$(cat "$tmp/team")" "CODE_SIGN_IDENTITY=$(cat "$tmp/identity")" "PROVISIONING_PROFILE=$uuid")
fi
unset P12_BASE64 P12_PASSWORD PROFILE_BASE64
xcodebuild -project Taoxue.xcodeproj -scheme Taoxue -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$tmp/Taoxue.xcarchive" \
  -derivedDataPath "$tmp/DerivedData" "PRODUCT_BUNDLE_IDENTIFIER=$id" \
  "CURRENT_PROJECT_VERSION=${GITHUB_RUN_NUMBER:-1}" "${sign[@]}" archive
mkdir "$tmp/Payload"
app="$tmp/Payload/Taoxue.app"
ditto "$tmp/Taoxue.xcarchive/Products/Applications/Taoxue.app" "$app"
test -x "$app/Taoxue"
test -f "$app/Assets.car"
xcrun lipo "$app/Taoxue" -verify_arch arm64
if [[ "$mode" == signed ]]; then
  test -f "$app/embedded.mobileprovision"
  codesign --verify --deep --strict "$app"
fi
output="$PWD/build/Taoxue-$mode.ipa"
(cd "$tmp"; ditto -c -k --keepParent --norsrc Payload "$output")
unzip -tq "$output"
