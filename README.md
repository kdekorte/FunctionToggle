# FunctionToggle

FunctionToggle is a macOS menu-bar app that switches the default behavior of the top-row function keys between:

- **Standard function keys** — pressing F1–F12 sends F-key events; hold Fn/Globe for special-key actions.
- **Special keys** — pressing the top-row keys uses their printed special actions (for example, brightness, media, and volume); hold Fn/Globe for F1–F12.

It is designed for the active macOS session and works with the live function-key mode rather than relying only on a saved preference value.

## Menu-bar controls

The status item is a single keycap image:

| Label | Current default | Left-click action |
| --- | --- | --- |
| **Fn** keycap | Standard F1–F12 keys | Switch to special keys by default |
| **Globe** keycap | Special/media keys | Switch to standard F1–F12 keys by default |
| **?** keycap | Live state could not be read | Retry reading the live mode before toggling |

- **Left-click** the status item to toggle the current mode.
- **Right-click** it to see the checked state or quit FunctionToggle.
- The app reads the live mode **once per second**, so the label and checked menu item update if System Settings or another tool changes the mode.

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

## Diagnostics

### Compare saved and live mode

```sh
make test-hid-mode
```

This read-only command prints both values:

- **Saved `fnState`**: the `com.apple.keyboard.fnState` preference.
- **Live `HIDFKeyMode`**: the mode currently active in the macOS HID system.

Normally they should match. This is the best quick check that a click updated the active session, not just the persisted preference.

### Observe F-key events

```sh
make test-keys
```

The interactive test records only F1–F12 key-down events in a **Before toggle** and an **After toggle** phase. It does not change the mode, intercept events, or capture ordinary typed text.

macOS may ask you to allow **FunctionKeyTest** under **System Settings → Privacy & Security → Input Monitoring**. Grant permission, quit the utility, and run it again.

The test deliberately reports only F-key events. If a key is handled as a special/media action, it may not appear in its output. For volume behavior specifically, test F10 (mute), F11 (volume down), and F12 (volume up) on Apple keyboards.

## Implementation notes and limitations

On each toggle, FunctionToggle:

1. Reads the live `HIDFKeyMode` state from `IOHIDSystem`.
2. Writes the opposite live value with `IOHIDSetParameter`.
3. Reads the live value back and fails the toggle if it did not change.
4. Saves the corresponding global `com.apple.keyboard.fnState` preference.
5. Posts the Function Keys change notification used by macOS keyboard settings.

The live IOKit parameter API is deprecated, and `com.apple.keyboard.fnState` plus the notification are not documented as supported public integration interfaces. The app was verified against the current macOS environment for this project, but behavior may differ across future macOS releases, keyboard models, or managed-device policies. FunctionToggle does not run as administrator and does not request Input Monitoring; Input Monitoring is only required for the separate `FunctionKeyTest` diagnostic.