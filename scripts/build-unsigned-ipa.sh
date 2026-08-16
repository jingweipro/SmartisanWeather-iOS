#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h:h}
OUT=${1:-"$ROOT/dist"}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
VERSION=$(xcodebuild -project "$ROOT/SmartisanWeatheriOS.xcodeproj" -scheme SmartisanWeatheriOS -configuration Release -destination 'generic/platform=iOS' -showBuildSettings 2>/dev/null | awk '/MARKETING_VERSION/ {print $3; exit}')
IPA="$OUT/SmartisanWeather-iOS-v${VERSION}-unsigned.ipa"
CHECKSUM="$IPA.sha256"
[[ -e "$IPA" || -e "$CHECKSUM" ]] && { print -u2 "Refusing to overwrite $IPA"; exit 1; }

TMP=$(mktemp -d /tmp/SmartisanWeatherUnsigned.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
xcodebuild -project "$ROOT/SmartisanWeatheriOS.xcodeproj" -scheme SmartisanWeatheriOS -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$TMP/DerivedData" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO clean build
APP="$TMP/DerivedData/Build/Products/Release-iphoneos/SmartisanWeatheriOS.app"
[[ -d "$APP" ]] || { print -u2 "Release app bundle was not produced"; exit 1; }
[[ ! -d "$APP/_CodeSignature" && ! -f "$APP/embedded.mobileprovision" ]] || { print -u2 "Unexpected signing material"; exit 1; }
mkdir -p "$TMP/Payload"
ditto "$APP" "$TMP/Payload/SmartisanWeatheriOS.app"
(cd "$TMP" && COPYFILE_DISABLE=1 zip -qry "$IPA" Payload)
shasum -a 256 "$IPA" > "$CHECKSUM"
print "Created: $IPA"
print "Checksum: $CHECKSUM"
