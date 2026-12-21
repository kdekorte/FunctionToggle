# FunctionToggle

FunctionToggle is a macOS menu-bar app that switches the default behavior of the top-row function keys between:

- **Standard function keys** — pressing F1–F12 sends F-key events; hold Fn/Globe for special-key actions.
- **Special keys** — pressing the top-row keys uses their printed special actions (for example, brightness, media, and volume); hold Fn/Globe for F1–F12.

It is designed for the active macOS session and works with the live function-key mode rather than relying only on a saved preference value.

## Menu-bar controls

The status item is a single keycap image:

| Label | Current live mode |
| --- | --- |
| **Fn** keycap | Standard F1–F12 keys |
| **Globe** keycap | Special/media keys |
| **?** keycap | Live state could not be read |

- **Right-click** opens a native macOS status-item menu. macOS controls its appearance, placement, keyboard navigation, and submenu behavior.
- The menu shows the current live mode and these configuration submenus:
  - **Default Mode** — the fallback used by every app without an explicit preference.
  - **Active App** — configure the app currently in front.
  - **Other Running Apps** — configure another foreground app before switching to it. Wine/CrossOver-style foreground processes are resolved to their enclosing macOS `.app` bundle. Sikarugir app bundles matching `com.sikarugir.*` are also listed when their host process is background-only.
  - **Saved App Preferences** — shows only apps with an explicit saved preference, including apps that are no longer running.
- In an app submenu, choose **Standard F1–F12 Keys** or **Special / Media Keys**. Select **Forget Preference** to remove an override and return that app to the default mode.
- **Left-click** toggles the active app’s saved mode when it has an override; otherwise it toggles the default mode. A left-click never creates a new per-app preference.

FunctionToggle applies the selected app’s mode when you switch apps and shows the live mode in the menu bar. It reads the live mode once per second to reflect changes made outside the app.

### Menu preview

![FunctionToggle menu showing the live mode, default mode, active app, other running apps, and saved app preferences](FunctionToggle.png)

FunctionToggle does not open System Settings and does not need Accessibility or Automation permission.

## Build

Requirements:

- macOS 13 or later
- Xcode Command Line Tools or Xcode, including `swiftc`, `iconutil`, and `codesign`

From `/Users/kdekorte/Projects/FunctionToggle`:

```sh
make                 # Build build/FunctionToggle.app
make run             # Build if needed, then open the app
make clean           # Remove build outputs
```

The application bundle is created at:

```text
build/FunctionToggle.app
```

The Makefile generates the application icon, compiles the Swift sources, creates the `.app` bundle, and applies an ad-hoc code signature. The bundle is not Developer ID signed or notarized.

After rebuilding while the app is running, quit the existing FunctionToggle process and open the rebuilt bundle. A running process does not reload its executable automatically.

## Installation

### Homebrew

FunctionToggle is distributed as a Homebrew cask from this repository. After a
release is published, install it with:

```sh
brew tap kdekorte/functiontoggle https://github.com/kdekorte/FunctionToggle
brew trust --cask kdekorte/functiontoggle/functiontoggle
brew install --cask kdekorte/functiontoggle/functiontoggle
```

Upgrade or uninstall it with:

```sh
brew update
brew upgrade --cask kdekorte/functiontoggle/functiontoggle
brew uninstall --cask kdekorte/functiontoggle/functiontoggle
brew untap kdekorte/functiontoggle
```

The cask downloads the release ZIP attached to the [GitHub releases](https://github.com/kdekorte/FunctionToggle/releases) page. Because the app is currently ad-hoc signed rather than Developer ID signed and notarized, macOS may require you to right-click **FunctionToggle.app** in Finder, choose **Open**, and confirm the first launch. If macOS reports that it is damaged and you trust the download, remove the quarantine attribute:

```sh
xattr -dr com.apple.quarantine /Applications/FunctionToggle.app
```

### Manual

Download `FunctionToggle-<version>.zip` from [GitHub releases](https://github.com/kdekorte/FunctionToggle/releases), unzip it, and drag `FunctionToggle.app` to `/Applications`.

## Releasing

`scripts/release.sh` follows the same GitHub release and Homebrew-cask workflow as Cinch. It reads the version from `Info.plist`; update `CFBundleShortVersionString` and `CFBundleVersion`, commit the version bump, then run:

```sh
scripts/release.sh status   # Show the version, tag, and GitHub release status
scripts/release.sh tag      # Create and push v<version>; requires a clean working tree
scripts/release.sh package  # Clean-build, test, and create ZIP artifacts in build/
scripts/release.sh release  # Publish the GitHub release with app and source ZIPs
scripts/release.sh cask     # Download the published ZIP and update its cask SHA-256
scripts/release.sh all      # Run tag, release, then cask
```

The release ZIP is `build/FunctionToggle-<version>.zip`. It is made with `ditto` so the app bundle and its signature metadata survive compression. GitHub generates the release notes from the tagged changes. The Homebrew cask lives at `Casks/functiontoggle.rb`; `scripts/release.sh cask` must be run after publishing, and its cask change must then be committed and pushed. Release creation requires the authenticated GitHub CLI (`gh auth login`).

## Diagnostics

### Compare saved and live mode

```sh
make test-hid-mode
```

This read-only command prints both values:

- **Saved `fnState`**: the `com.apple.keyboard.fnState` preference.
- **Live `HIDFKeyMode`**: the mode currently active in the macOS HID system.

The saved value is the default. The live value may differ when the active app has a preference.

### Test app preferences

Run `make test-preferences` to verify default fallback, persistence, and forgetting preferences without changing the system keyboard mode. To check live switching, use **Right-click → Active App** to set an app to the opposite of **Default Mode**, switch between it and an unconfigured app, and confirm the keycap changes. Then choose **Forget Preference** for that app and confirm it uses the default.

### Observe F-key events

```sh
make test-keys
```

The interactive test records only F1–F12 key-down events in a **Before toggle** and an **After toggle** phase. It does not change the mode, intercept events, or capture ordinary typed text.

macOS may ask you to allow **FunctionKeyTest** under **System Settings → Privacy & Security → Input Monitoring**. Grant permission, quit the utility, and run it again.

The test deliberately reports only F-key events. If a key is handled as a special/media action, it may not appear in its output. For volume behavior specifically, test F10 (mute), F11 (volume down), and F12 (volume up) on Apple keyboards.

## Implementation notes and limitations

FunctionToggle watches macOS app activation notifications and looks up an override by bundle identifier. It persists only explicit per-app overrides in its own preferences; apps without an override are not stored. For Wine-style processes that have no bundle identifier, it resolves the enclosing macOS `.app` bundle and uses that bundle’s identifier, so the preference applies while the Wine window is active. It reads the live `HIDFKeyMode` state from `IOHIDSystem`, writes the requested value with `IOHIDSetParameter` only if needed, and verifies the result. App-specific changes do not write the global `com.apple.keyboard.fnState` preference. Changing **Default Mode** saves that global preference and posts the Function Keys change notification. Quitting normally restores the default if an app override is in effect.

The live IOKit parameter API is deprecated, and `com.apple.keyboard.fnState` plus the notification are not documented as supported public integration interfaces. The app was verified against the current macOS environment for this project, but behavior may differ across future macOS releases, keyboard models, or managed-device policies. FunctionToggle does not run as administrator and does not request Input Monitoring; Input Monitoring is only required for the separate `FunctionKeyTest` diagnostic.