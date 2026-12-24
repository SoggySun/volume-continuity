<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Volume Continuity app icon">
</p>

<h1 align="center">Volume Continuity</h1>

<p align="center">
  <b>Every device's volume, from whichever one is in your hand.</b><br>
  Turn your Mac down from your iPhone, your iPad up from your Mac, or all of them at once.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS%20%C2%B7%20iPadOS%20%C2%B7%20macOS-27%2B-444?logo=apple" alt="iOS, iPadOS and macOS 27 or later">
  <img src="https://img.shields.io/badge/Swift%206-SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift 6 and SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-444" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#install">Install</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#limitations">Limitations</a>
</p>

![Volume Continuity on an iPad, a Mac and an iPhone, showing the volume of six devices](docs/hero.png)

The film is playing on the Mac across the room. Your phone is in your hand. That's the whole idea.

There's no account and no server. Your devices find each other over your own Wi-Fi and talk directly, encrypted.

## Features

- **Each device is drawn as itself.** The screen fills up as the volume rises. Drag up or down on it to change the volume.
- **All Devices** moves everything together and keeps the balance between them, even after going to silence and back.
- **On the Mac,** a glass panel in the menu bar. Point at a device and slide two fingers on the trackpad to change its volume.
- **The Dock icon** on the Mac fills up with the Mac's volume. Close the window and it goes away, while the app stays in the menu bar.
- **Widgets** in three sizes for the Home Screen and desktop, with buttons that work without opening the app.
- **Control Center** has a Mute control for one device or all of them.
- **Shortcuts and Siri** can set the volume, mute and unmute.
- **Keyboard:** ⌘↑ and ⌘↓ change the volume, ⌥⌘↓ mutes, ⌘0 picks all devices and ⌘1 to ⌘9 pick one.
- **Devices that are away** keep their place, dimmed, and light up when they return.
- Light and dark, large text and VoiceOver labels.

<p align="center">
  <img src="docs/widgets.png" width="420" alt="The medium and large Volume Continuity widgets">
</p>

## Install

### Mac only: download

1. Get [Volume Continuity.dmg](https://github.com/SoggySun/volume-continuity/releases/latest), open it and drag Volume Continuity onto the Applications folder.
2. Open Volume Continuity from Applications. macOS stops it, because the app isn't checked by Apple: that takes a paid developer account.
3. Go to System Settings › Privacy & Security, scroll down and click Open Anyway. You only do this once for each version.

The download has no widgets on the Mac. Everything else is the same as in a build of your own.

### iPhone, iPad and Mac: build it

Apple only lets you put an app on an iPhone or iPad from outside the App Store if you sign it yourself. It takes a few minutes, and a free Apple account is enough.

You need a Mac with macOS 27, [Xcode 27](https://developer.apple.com/xcode/) signed in to your Apple account, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

1. Get the code:
   ```bash
   git clone https://github.com/SoggySun/volume-continuity.git && cd volume-continuity
   ```
2. Put in your own team ID and a name of your own, in place of `YOURTEAMID` and `com.yourname`. Your team ID is in Xcode › Settings › Accounts, or in the certificate named "Apple Development" in Keychain Access (Organizational Unit).
   ```bash
   sed -i '' -e 's/2HK6D32628/YOURTEAMID/g' -e 's/app\.tarfee/com.yourname/g' project.yml install.sh Shared/*.swift Entitlements/*
   ```
3. Connect your iPhone and iPad (with [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) on) and run:
   ```bash
   ./install.sh
   ```
4. Open Volume Continuity on each device and allow it to use the local network. On iPhone and iPad, its icon is called Continuity.

With a free Apple account, the iPhone and iPad copies stop opening after 7 days. Run `./install.sh` again to renew them. They stay paired.

### Pair your devices

1. Choose **Pair a Device** on two devices on the same Wi-Fi. On a device that's already paired, it's the **+** button, or the **…** menu on the Mac.
2. Enter the code from one of them on the other.

For a third device, pair it with either of the first two. To take a device out of the group, choose **Pair a Device** on it, then **Unpair**. If you no longer have the device, unpair the others and pair them again, which gives them a new key.

## How it works

- **Finding each other:** Bonjour, on your local network only.
- **Talking:** a WebSocket inside TLS with a pre-shared key. A device without your key can neither connect nor read anything.
- **Pairing:** the code is stretched with PBKDF2 into the key of a one-time TLS connection with a fresh key exchange. The real key, 256 random bits, is sent over that.
- **Mac volume:** Core Audio, following whichever output is in use.
- **iPhone and iPad volume:** iOS has no call for setting the volume, so the app moves the slider inside Apple's own `MPVolumeView`.
- **Staying reachable:** on iPhone and iPad the app plays silence in the background, mixed with whatever else is playing. Without that, iOS would suspend it.

The code is about 2,500 lines of Swift with no third-party packages. Start with [`Sources/Model.swift`](Sources/Model.swift), and [`Sources/Link.swift`](Sources/Link.swift) for the network part.

## Privacy

Nothing leaves your network, and nothing is collected. The app sends each device's name, type and volume to your other devices, and that's all.

The key your devices share is made on one of them when you first pair. It is kept in a file that only your user account can read, left out of backups, and never part of the app itself.

## Limitations

- All devices must be on the same Wi-Fi, with Volume Continuity running. If you swipe it away in the App Switcher, that device goes quiet until you open the app again.
- Some outputs, such as many HDMI displays, have no volume control. They show as "Fixed".
- It isn't on the App Store. Playing silence to stay awake is unlikely to pass Apple's review.
- Siri, Shortcuts and the Mac widgets are new and have had little testing. [Reports](https://github.com/SoggySun/volume-continuity/issues) are welcome.

## Contributing

Bug reports, ideas and pull requests are welcome. Run the tests with:

```bash
xcodebuild test -project VolumeContinuity.xcodeproj -scheme VolumeContinuity -destination 'platform=macOS'
```

`./dmg.sh` packs the Mac app as `dist/Volume Continuity.dmg`.

If Volume Continuity saves you a walk across the room, a star helps other people find it.

## License

[MIT](LICENSE). iPhone, iPad and Mac are trademarks of Apple Inc. This project isn't affiliated with Apple.
