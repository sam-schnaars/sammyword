#!/bin/bash
# Check, archive and upload Sammy Word to App Store Connect in one go.
#
#   ios/Scripts/ship.sh            # compile check, then App Store build → upload
#   ios/Scripts/ship.sh check      # compile check only (extension + preview)
#
# The upload lands in TestFlight (internal testers get it once it's processed)
# and can then be picked for an App Store version in App Store Connect.
# Uses the Apple ID signed into Xcode (Settings → Accounts). The build number
# is the current time (YYYYMMDDHHMM), so it's always higher than the last.
# Logs go to ios/build-logs/.
set -uo pipefail

cd "$(dirname "$0")/.."
mkdir -p build-logs
log() { echo "▸ $*"; }

command -v xcodegen >/dev/null || { log "installing xcodegen"; brew install xcodegen; }
log "xcodegen generate"
xcodegen generate >/dev/null || exit 1

check() {
  local scheme="$1"
  log "building $scheme for the simulator"
  if xcodebuild -project SammyWord.xcodeproj -scheme "$scheme" -sdk iphonesimulator \
       -configuration Debug CODE_SIGNING_ALLOWED=NO build > "build-logs/$scheme.log" 2>&1; then
    log "$scheme ✅"
  else
    log "$scheme ❌ — errors:"
    grep -E "error:" "build-logs/$scheme.log" | sort -u | head -40
    return 1
  fi
}

check SammyWordMessages || exit 1
check SammyWordPreview || exit 1
check SammyWord || exit 1
[[ "${1:-}" == "check" ]] && exit 0

build="$(date +%Y%m%d%H%M)"
archive="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)/SammyWord $build (appstore).xcarchive"
log "archiving build $build"
if ! xcodebuild -project SammyWord.xcodeproj -scheme SammyWord -configuration Release \
     -destination 'generic/platform=iOS' -archivePath "$archive" \
     CURRENT_PROJECT_VERSION="$build" -allowProvisioningUpdates archive > build-logs/archive.log 2>&1; then
  log "archive ❌"; grep -E "error:" build-logs/archive.log | sort -u | head -40; exit 1
fi
log "archive ✅ $archive"

cat > build-logs/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>N5UFSQDWQC</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
log "uploading to App Store Connect"
if xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist build-logs/ExportOptions.plist \
     -exportPath build-logs/export -allowProvisioningUpdates > build-logs/upload.log 2>&1; then
  log "upload ✅ build $build: it shows up in TestFlight after Apple processes it (usually 5–30 min)"
else
  log "upload ❌"; grep -iE "error" build-logs/upload.log | sort -u | head -40; exit 1
fi
