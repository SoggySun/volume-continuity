#!/bin/zsh
# Builds Volume Continuity and installs it on this Mac and every reachable iPhone and iPad.
# Run it again within 7 days: a free Apple account's iOS signature lasts that long.
set -eu
cd "${0:h}"

xcodegen generate --quiet

build() {
  xcodebuild -project VolumeContinuity.xcodeproj -scheme VolumeContinuity -configuration Release \
    -destination "generic/platform=$1" -derivedDataPath DerivedData -allowProvisioningUpdates -quiet build
}

build macOS
osascript -e 'quit app id "app.tarfee.volumelink"' 2>/dev/null || true
for _ in {1..50}; do pgrep -qf "Applications/Volume Continuity.app/Contents/MacOS" || break; sleep 0.1; done
ditto "DerivedData/Build/Products/Release/Volume Continuity.app" "/Applications/Volume Continuity.app"
touch "/Applications/Volume Continuity.app"  # a new date makes Finder draw a changed icon
open "/Applications/Volume Continuity.app"
print "Installed on this Mac"

build iOS
xcrun devicectl list devices | grep physical | grep -oE '[0-9]{8}-[0-9A-F]{16}' | while read -r udid; do
  if xcrun devicectl device install app --device "$udid" "DerivedData/Build/Products/Release-iphoneos/Volume Continuity.app" >/dev/null; then
    print "Installed on $udid"
  else
    print "Could not install on $udid"
  fi
done
