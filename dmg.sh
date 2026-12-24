#!/bin/zsh
# Builds the Mac app and packs it as dist/Volume Link.dmg, with a window that shows where to drag it.
# The app in it contains your pairing key: give it only to people who may control your devices.
# Usage: ./dmg.sh, or ./dmg.sh <app> to pack an app that is already built.
set -eu
cd "${0:h}"

app=${1:-}
if [[ -z $app ]]; then
  [[ -f Sources/PairingKey.swift ]] || { print "Run ./install.sh first: it makes your pairing key."; exit 1 }
  xcodegen generate --quiet
  xcodebuild -project VolumeLink.xcodeproj -scheme VolumeLink -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath DerivedData -allowProvisioningUpdates -quiet build
  app="DerivedData/Build/Products/Release/Volume Link.app"
fi
name=${${app:t}%.app}
volume="/Volumes/$name"
[[ ! -e $volume ]] || { print "Eject \"$name\" first."; exit 1 }

work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
mkdir -p "$work/disk/.background" dist
ditto "$app" "$work/disk/$name.app"
ln -s /Applications "$work/disk/Applications"
sips -s format png Installer/background.svg --out "$work/1.png" >/dev/null
sed 's/width="640" height="400"/width="1280" height="800"/' Installer/background.svg > "$work/2.svg"
sips -s format png "$work/2.svg" --out "$work/2.png" >/dev/null
tiffutil -cathidpicheck "$work/1.png" "$work/2.png" -out "$work/disk/.background/background.tiff" 2>/dev/null

hdiutil create -quiet -srcfolder "$work/disk" -volname "$name" -fs HFS+ -format UDRW "$work/draft.dmg"
hdiutil attach -quiet -noautoopen "$work/draft.dmg"
osascript - "$name" <<'SCRIPT'
on run {theName}
  set thePicture to POSIX file ("/Volumes/" & theName & "/.background/background.tiff") as alias
  tell application "Finder" to tell disk theName
    open
    tell container window
      set current view to icon view
      set toolbar visible to false
      set statusbar visible to false
      set bounds to {200, 200, 840, 632}
    end tell
    tell icon view options of container window
      set arrangement to not arranged
      set icon size to 128
      set text size to 13
      set background picture to thePicture
    end tell
    set position of item (theName & ".app") to {160, 168}
    set position of item "Applications" to {480, 168}
    set extension hidden of item (theName & ".app") to true
    update without registering applications
    delay 1
    close
  end tell
end run
SCRIPT
# Last, because Finder removes it while laying out the window.
cp "$app/Contents/Resources/AppIcon.icns" "$volume/.VolumeIcon.icns"
xcrun SetFile -a C "$volume"
sync
hdiutil detach -quiet "$volume"
hdiutil convert -quiet "$work/draft.dmg" -format ULFO -ov -o "dist/$name.dmg"
print "dist/$name.dmg"
