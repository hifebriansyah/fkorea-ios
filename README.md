# fkorea for iOS

The native iPhone and iPad app of [fkorea](https://github.com/hifebriansyah/fkorea-web) (project `../fkorea-web`; the Android app is
`../fkorea-android`): browse Korean dramas, have the server download episodes, and watch them. Swift and SwiftUI, no WebView; iOS 17 and later.

## What it does

- **List, New and Popular**, like the web page, with how full the server's disk is. Search for dramas.
- **A drama**: its episodes and the state of each one. Tap one to download it on the server, or to play it, also while it is still downloading. Download all missing
  episodes or only the latest, turn the order around, add it to or remove it from My List.
- **Player**: turns to landscape. Tap for the controls, double-tap a side for 5 seconds back or forward, pinch to fill the screen. Previous and next
  episode, five speeds, and a countdown to the next episode. Subtitles: tap the language to change it or turn them off; the choice is kept.
  Picture in picture where the device has it (without subtitles).
  While the episode is downloading you can jump as far as the downloaded part goes.
- **Remote control** for the web page: tap the cast icon and scan the QR code the page shows, or type its six digits (the simulator has no
  camera). A downloaded episode then plays on the web page.
- **Downloads**: what is queued and running, and the history.
- **Settings**: the server's address, and the server's own settings (speed limit, automatic downloads). The latter count for everyone.

## Server address

It starts with `mf-asus.local:3007`. Change it in the settings. Without a port, 3007 is used. iOS asks once whether fkorea may use the local network;
without that it finds nothing (Settings › Privacy & Security › Local Network).

The server must listen on the network (`FKOREA_ADDR=0.0.0.0:3007`).

There is no login and the connection is plain HTTP, like the web page: use it on a trusted network only.

## Build

Needs Xcode 16 or later with an iOS simulator runtime. Open `Fkorea.xcodeproj` and press Run, or:

```bash
xcodebuild -project Fkorea.xcodeproj -scheme Fkorea -destination 'platform=iOS Simulator,name=iPhone 16' test
```

For a real iPhone, choose your team in Xcode under Signing & Capabilities. No other packages are needed. The folders are synchronized: a new file
in them is part of the app without a change to the project file.

Installed with a free Apple ID, the app stops opening after 7 days until you press Run again.

To try it without touching the real list and videos, run the server on this computer with another data folder
(`FKOREA_DATA=/tmp/fk cargo run -- serve` in `../fkorea-web`), and give the app in the simulator the address `127.0.0.1:3007`.

## Files

| File | What it is |
|---|---|
| `Fkorea/Drama.swift` | A drama, its episodes and downloads, as the server sends them |
| `Fkorea/Api.swift` | The server's API |
| `Fkorea/Playback.swift` | The player's state: next episode, subtitles, speeds |
| `Fkorea/Subtitles.swift` | Reads the subtitles (WebVTT) |
| `Fkorea/Remote.swift` | The connection to the web page this phone controls |
| `Fkorea/Server.swift` | The server's address |
| `Fkorea/Pictures.swift` | Loading and keeping covers |
| `Fkorea/UI/` | The lists, a drama, downloads, settings, the player, the remote control and its scanner, colours |
| `tools/make_icons.py` | Writes `Assets.xcassets`: the icons ([Lucide](https://lucide.dev), ISC License), the logo and the app icon (needs Pillow) |
