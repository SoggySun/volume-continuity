#!/bin/zsh
# Builds Volume Link and installs it on this Mac and every reachable iPhone and iPad.
# Run it again within 7 days: a free Apple account's iOS signature lasts that long.
set -eu
cd "${0:h}"

# shortcut: every copy built here shares one key, so only these builds can talk to each other.
# Add a pairing screen before giving the app to anyone else.
if [[ ! -f Sources/PairingKey.swift ]]; then
  print "import Foundation\n\nlet pairingKey = Data(base64Encoded: \"$(openssl rand -base64 32)\")!" > Sources/PairingKey.swift
fi
xcodegen generate --quiet

build() {
  xcodebuild -project VolumeLink.xcodeproj -scheme VolumeLink -configuration Release \
    -destination "generic/platform=$1" -derivedDataPath DerivedData -allowProvisioningUpdates -quiet build
}

build macOS
osascript -e 'quit app id "app.tarfee.volumelink"' 2>/dev/null || true
for _ in {1..50}; do pgrep -xq "Volume Link" || break; sleep 0.1; done
ditto "DerivedData/Build/Products/Release/Volume Link.app" "/Applications/Volume Link.app"
touch "/Applications/Volume Link.app"  # a new date makes Finder draw a changed icon
open "/Applications/Volume Link.app"
print "Installed on this Mac"

build iOS
xcrun devicectl list devices | grep physical | grep -oE '[0-9]{8}-[0-9A-F]{16}' | while read -r udid; do
  if xcrun devicectl device install app --device "$udid" "DerivedData/Build/Products/Release-iphoneos/Volume Link.app" >/dev/null; then
    print "Installed on $udid"
  else
    print "Could not install on $udid"
  fi
done
