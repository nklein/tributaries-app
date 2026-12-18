# tributaries-app

The shared SwiftUI app for macOS, iPadOS, and iOS (iPhone). It serves every Swift component's
factories from one `ComponentHost`, and shows each instance's surface as a tab, with
overlays (dots) drawn over the selected tab. See `README.md` for running it.

This isn't a component itself, so the protocol template isn't copied here: the rules
for components are in each component repo's `CLAUDE.md`, and the kit's.

## Layout

```
Tributaries.xcodeproj/   kept by hand, not generated: one multiplatform app target
  project.xcworkspace/xcshareddata/swiftpm/configuration/registries.json
                         the Buf registry, for Xcode's package resolution
  xcshareddata/xcschemes/Tributaries.xcscheme
Tributaries/             synchronized with the target: TributariesApp.swift, Info.plist,
                         and Assets.xcassets (AppIcon: one 1024 image for iOS, and the
                         rounded-square Mac sizes)
AppCore/                 the local package with all the logic
  Package.swift          depends on the kit and the four component repos, at develop
  .swiftpm/configuration/registries.json   the Buf registry, for `swift build`
  Sources/AppCore/
    TabSurfaceHost.swift      SurfaceHost: content surfaces as tabs, overlays apart
    OverlayMode.swift         interactive, ghost, hidden
    AppSettings.swift         the saved choices, and checking a typed endpoint
    ControlPlaneBrowser.swift NWBrowser for _tributaries._tcp; resolving to host:port
    HostController.swift      runs the ComponentHost, restarting it when wishes change
    AppModel.swift            ties them together; lifecycle
    Specs.swift               every factory the app serves
    RootView.swift            tab strip, the selected tab, overlays, toolbar
    SettingsView.swift        choosing the control plane and the advertised host
  Tests/AppCoreTests/
```

## Rules

### Logic in AppCore, not the app target

The app target has only the `@main` App and, on the Mac, the delegate that stops the
host on quit. Everything else goes in `AppCore`, so `swift test` covers it. Test with
`cd AppCore && swift test`, and build the app for both platforms:

```sh
xcodebuild -project Tributaries.xcodeproj -scheme Tributaries -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Tributaries.xcodeproj -scheme Tributaries -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

### Never commit a `.package(path:)`

`AppCore` depends on the component repos at `branch: "develop"`. To try a local
change, edit the dependency in your working copy only, or use Xcode's package
override by dragging the repo in, and don't commit it.

### Editing the Xcode project by hand

The target's files come from the `Tributaries/` folder, which Xcode keeps in step with
the disk (`PBXFileSystemSynchronizedRootGroup`): add or remove files there without
touching the project. `Info.plist` is excluded from the target's files (the
exception set), since it's merged into the generated one through `INFOPLIST_FILE`.
Info.plist keys that are strings are build settings (`INFOPLIST_KEY_*`); arrays, such
as `NSBonjourServices`, go in `Tributaries/Info.plist`.

Signing is left for whoever builds it to choose the team; there's no
`DEVELOPMENT_TEAM` in the project. The Mac app is sandboxed, with incoming and
outgoing network connections allowed (`ENABLE_*_NETWORK_CONNECTIONS`): it serves gRPC.

### One host, many surfaces

All factories share one `ComponentHost` and one `TabSurfaceHost`. Only the selected
tab's view is in the hierarchy; the others' instances keep running, so their state
(and a metronome's sound) must live in the instance, not the view. On the Mac the
app has one window (`Window`, not `WindowGroup`): a surface's view can be shown in
only one place.

### Restarting the host

`HostController.want(_:)` says which registry and advertised host to serve with, or
none; the controller restarts the host to match, one change at a time. Factories
register only when the host starts, and nothing re-registers when a control plane
restarts, so `AppModel` restarts the host when the chosen control plane reappears on
the network.

### Things learned the hard way

- **Synthetic clicks need the window active first.** The first click on an inactive
  window only activates it. Scripts that click into the app click its title bar first.
- **A permission prompt takes the keyboard.** Scripts that send keystrokes fail
  silently while one is up.
