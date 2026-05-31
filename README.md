# Command Kana

[日本語](README-ja.md)

Command Kana is a lightweight macOS menu bar app that maps a single tap of the left and right `Command` keys to Japanese input switching:

- Left `Command` tap: `Eisu`
- Right `Command` tap: `Kana`

It is built for US-layout Mac keyboards where users want the JIS keyboard-style `英数` / `かな` behavior without running a general-purpose key remapper. Normal shortcuts such as `Command + C`, `Command + V`, `Command + Tab`, and `Command + Space` are passed through unchanged.

## Project Status

Implemented:

- Objective-C / AppKit macOS app
- Menu bar status item
- Accessibility permission check and System Settings shortcut
- `CGEventTap` keyboard event monitor
- Left/right `Command` single-tap state machine
- Cancellation for shortcuts, other modifiers, repeated command events, and simultaneous left/right `Command`
- Synthetic JIS `Eisu` / `Kana` key event backend
- Direct input source switching backend using Text Input Source Services
- Input source fallback IDs for Apple and Google Japanese input
- Launch at login toggle using `SMAppService`
- Debug logging with latency measurements
- Unit tests for the command state machine

Not yet packaged:

- Developer ID signing and notarization
- End-user settings UI for changing all defaults
- Benchmark export/reporting
- Release distribution workflow

## Requirements

- macOS
- Xcode and Xcode Command Line Tools
- A keyboard where left and right `Command` can be distinguished
- Accessibility permission for the app

The checked-in project is currently built with the macOS SDK from Xcode 26.x and has `MACOSX_DEPLOYMENT_TARGET = 26.2`. If you use an older Xcode/macOS SDK, adjust the deployment target in Xcode before building.

## Build

From the repository root:

```sh
make debug
```

Other targets:

```sh
make release     # Build the Release app
make build       # Alias for make debug
make test        # Run unit and UI tests
make run         # Build and open the Debug app
make clean       # Remove build artifacts
make open-xcode  # Open the Xcode project
```

The Debug app is created at:

```text
.build/DerivedData/Build/Products/Debug/CommandKana.app
```

You can also open `CommandKana/CommandKana.xcodeproj` in Xcode and build the `CommandKana` scheme.

## Run

Start the app:

```sh
make run
```

On first launch, Command Kana checks Accessibility permission. If permission is missing, use the menu item or the macOS prompt to open:

```text
System Settings > Privacy & Security > Accessibility
```

Enable `CommandKana`, then relaunch the app or choose `Check Permission Again` from the menu bar item.

When running, the app appears as a `⌘` item in the menu bar. Its menu includes:

- Current status
- Open Accessibility Settings
- Check Permission Again
- Launch at Login
- Quit

## Usage

After the app is running with Accessibility permission:

| Action | Result |
|---|---|
| Tap left `Command` | Sends `Eisu` |
| Tap right `Command` | Sends `Kana` |
| Hold `Command` and press another key | Does not switch input |
| Press another modifier while holding `Command` | Does not switch input by default |
| Press left and right `Command` together | Does not switch input |

The app intentionally fires on `Command` release, not press. This preserves normal `Command` shortcut behavior because the app can only know a press was a single tap after no other key was used before release.

## Configuration

Settings are stored in `NSUserDefaults` under the app bundle identifier:

```text
yfin.CommandKana
```

Defaults:

| Key | Default | Meaning |
|---|---|---|
| `leftCommandAction` | `eisu` | Action for left `Command` tap |
| `rightCommandAction` | `kana` | Action for right `Command` tap |
| `switchingBackend` | `syntheticJISKey` | Input switching backend |
| `eisuInputSourceId` | `com.apple.keylayout.US` | Input source ID for Eisu when using `inputSource` |
| `kanaInputSourceId` | `com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese` | Input source ID for Kana when using `inputSource` |
| `cancelOnOtherModifier` | `true` | Cancel a tap candidate when another modifier is pressed |
| `cancelOnMouseDown` | `false` | Include mouse down events as cancellation input |
| `maxTapDurationMs` | `0` | Maximum tap duration; `0` means no limit |
| `launchAtLogin` | `false` | Stored launch-at-login state; normally managed from the menu |

Example: use direct input source switching instead of synthetic JIS key events:

```sh
defaults write yfin.CommandKana switchingBackend -string inputSource
```

Example: return to synthetic JIS key events:

```sh
defaults write yfin.CommandKana switchingBackend -string syntheticJISKey
```

Example: disable the right `Command` action:

```sh
defaults write yfin.CommandKana rightCommandAction -string none
```

Restart Command Kana after changing defaults. The current implementation reads settings at launch.

## Logging

Logs use the subsystem:

```text
dev.local.CommandKana
```

Show recent logs:

```sh
/usr/bin/log show --last 3m --info --style compact --predicate 'subsystem == "dev.local.CommandKana"'
```

Stream logs while testing:

```sh
/usr/bin/log stream --style compact --predicate 'subsystem == "dev.local.CommandKana"'
```

Debug builds include latency-oriented messages such as:

- `command_down_to_up_ms`
- `command_up_to_action_request_us`
- `action_request_to_select_return_ms`
- `tap_disabled_count`

Release builds should keep logging minimal and must not store typed key contents.

## Testing

Run:

```sh
make test
```

The command state unit tests cover:

- Left `Command` tap returns `Eisu`
- Right `Command` tap returns `Kana`
- `Command + C` does not switch input
- `Command + Shift` does not switch input
- Simultaneous left/right `Command` does not switch input
- `Command` release without a matching press does nothing
- Repeated command events do not produce extra actions

UI tests launch the macOS app and may require UI testing authorization on the local machine. If `make test` fails with an error like `Not authorized for performing UI testing actions`, grant permission for Xcode or the test runner in System Settings, or run the tests from Xcode.

## Manual Verification

After granting Accessibility permission, verify these behaviors in a normal text field:

| Operation | Expected result |
|---|---|
| Left `Command` tap | Input switches to `Eisu` / alphanumeric |
| Right `Command` tap | Input switches to `Kana` / Japanese |
| `Command + C` | Copy works normally |
| `Command + V` | Paste works normally |
| `Command + Tab` | App switching works normally |
| `Command + Space` | System shortcut works normally |
| `Command + Shift + 4` | Screenshot shortcut works normally |
| Left and right `Command` overlap | No input switching misfire |

## Architecture

```text
CommandKana
+-- AppDelegate
|   +-- menu bar UI
|   +-- Accessibility permission flow
|   +-- launch at login toggle
+-- EventTap
|   +-- CGEventTap lifecycle and event callback
+-- CommandState
|   +-- pure C state machine for single-tap detection
+-- InputSource
|   +-- synthetic JIS Eisu/Kana key events
|   +-- direct TIS input source selection
+-- Settings
|   +-- NSUserDefaults-backed configuration
+-- Logging
    +-- os_log and mach time helpers
```

The event tap callback returns the original event so normal macOS input delivery continues. Input switching is requested only after the state machine confirms a valid single tap.

## Privacy

Command Kana monitors keyboard events only to distinguish a single `Command` tap from normal shortcuts. It does not persist typed key contents. Debug logs record state transitions, actions, and timing metrics, not text input.

## Related Documentation

- [Requirements](docs/requirements.md)
- [Design](docs/design.md)
- [Implementation Procedure](docs/implementation-procedure.md)
