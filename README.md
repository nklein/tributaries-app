# tributaries-app

One app for macOS, iPadOS, and iOS that serves every Swift Tributaries component and shows
each instance as a tab:

| Factory | From |
|---|---|
| `newton-fractal` | [tributaries-newton](https://github.com/nklein/tributaries-newton) |
| `metronome` | [tributaries-metronome-av](https://github.com/nklein/tributaries-metronome-av) |
| `ess` | [tributaries-ess](https://github.com/nklein/tributaries-ess) |
| `dots`, `plot`, `timeseries/single/1`, `pie/single/1`, and each with a `swift/` prefix | [tributaries-swift-base](https://github.com/nklein/tributaries-swift-base) |

## Running it

Open `Tributaries.xcodeproj` in Xcode 16 or later, choose your team under Signing &
Capabilities, pick "My Mac", an iPad, or an iPhone, and run. The bundle ID is
`com.nklein.tributaries`.

The app finds control planes on the local network by DNS-SD (`_tributaries._tcp`), and
registers with the first one it finds. The settings screen (⌘,) lists the ones it
found, and also takes a typed address, such as `192.168.1.20:5700`. It tells the
control plane to reach this device at its LAN address, which you can also change there.
The choice is saved. The first time, it asks for permission to use the local network:
allow it.

Then create instances from the control plane as usual. Each instance shows as a tab,
and closes when it exits; ⇧⌘] and ⇧⌘[ switch tabs.

`dots` is different: it lies over whichever tab is showing, so its dots can be lined up
with, say, Newton's roots. Its view pans, zooms, and rotates for that (see
tributaries-swift-base's README) without changing the positions it emits. The
toolbar's overlay button, or ⇧⌘O, cycles it through three states:

| State | Drawn | Clicks and touches |
|---|---|---|
| Interactive | fully | go to the overlay |
| Ghost | at half strength | pass through to the tab |
| Hidden | not at all | pass through to the tab |

It keeps emitting in every state.

On iPadOS and iOS, the app stops serving when it goes to the background, since it would be
suspended anyway: it unregisters, and its instances exit. It starts again when it comes
back. On the Mac, it serves until it quits.

## Layout

```
Tributaries.xcodeproj  the app target, kept by hand; its folders sync with the disk
Tributaries/           the app target's files: only the @main App, and Info.plist
AppCore/               a Swift package with everything else, so `swift test` tests it
```

`cd AppCore && swift test` runs the tests.
