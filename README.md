<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Pluck app icon">
</p>

<h1 align="center">Pluck.</h1>

<p align="center">
  <strong>Select. It's copied.</strong><br>
  Clipboard history for Mac, iPhone and iPad. Free.
</p>

<p align="center">
  <img src="docs/pluck-demo-paper.gif" width="880" alt="Selecting a phrase in Notes copies it; then it's at the top of Pluck's history in the menu bar, marked On clipboard">
</p>

Pluck is a small, open-source menu bar app for macOS, with a companion app for iPhone and iPad. It copies any text you select, with no ⌘C needed, and keeps a searchable history of what you've copied. Your history is encrypted on disk, and nothing leaves your devices unless you turn on end-to-end encrypted iCloud sync.

Website: [pluckapp.io](https://pluckapp.io)

## Features

**Copy on select**
- Drag across text, double-click a word, triple-click a line or shift-click to extend a selection. It's on the clipboard.
- Works in apps that share their selection with macOS (most do). For apps that don't, Pluck can press ⌘C for you. You can turn this off.

**History panel**
- Click the menu bar icon to see recent copies, newest first. White by day, a soft near-black at night, with fine lines between copies.
- Each copy shows the app it came from and when. Links show by their site.
- Type to search, or filter by All, Text, Links, Images or Files. Press ↑ ↓ and Return to copy, hold ⌘ to see ⌘1–⌘9 for the first nine, and Esc to close.
- Pin copies you reuse (⌘P). Pinned copies have a yellow pin, stay at the top and are never cleared or deleted automatically.
- The copy that's on the clipboard now is marked **On clipboard** in yellow.
- Settings is at the top of the panel and a Pluck on/off switch at the bottom. About, Quit and "Don't Save from" the current app are in the ⋯ menu.
- Your normal ⌘C copies are saved too.
- Images are saved too: screenshots copied to the clipboard, Copy Image in a browser, a selection in Preview. They show as thumbnails; type "image" to list only images.
- Copied files are saved too. Copy files in Finder, then pick them from Pluck later to paste them anywhere. Pluck saves where the files are, not the files themselves. The first time you copy from Downloads, Desktop or Documents, macOS asks if Pluck may access that folder, so it can hand the files back. You can turn file saving off in Settings.

**iPhone and iPad (optional)**

<img src="docs/pluck-iphone.png" width="220" align="right" alt="Pluck on iPhone: the same history, with a yellow + button to add the clipboard">

- Turn on iCloud sync and the same history is in the Pluck app on your iPhone or iPad. Tap a copy to put it on the clipboard there.
- Save from the iPhone too: the yellow + button, the share sheet (Save to Pluck) or a Shortcut.
- The Pluck keyboard types any copy into any app.
- Off until you turn it on. Copies are encrypted on your device with a key only your devices have before they reach iCloud.

<br clear="right">

**Control**
- Turn Pluck off everywhere with one switch, or disable it in the app you're using with one click.
- Exclude any apps: search your open and installed apps and click to exclude them. Password managers are excluded from the start.
- Keep 10, 25, 50 or 100 copies, and delete older copies after an hour, a day, 7 days or 30 days.
- Open at login.
- Optional update checks, signed and verified with [Sparkle](https://sparkle-project.org).

## Privacy and security

Pluck sees everything you select, so it's built to keep that to itself.

| | |
|---|---|
| **Nothing leaves your Mac** | Unless you turn on iCloud sync, the only network request Pluck ever makes is an update check, and only if you allow it. It downloads a small list of versions from GitHub and sends nothing you've copied. |
| **Sync is end-to-end encrypted** | With iCloud sync on, each copy is sealed with AES-256-GCM before it leaves your device, with a key kept in iCloud Keychain. Apple stores only the sealed copies and can't read them. There's no Pluck server. |
| **Encrypted at rest** | History is saved with AES-256-GCM in `~/Library/Application Support/Pluck/history.sealed`, and each copied image in its own encrypted file in `images/` beside it. Images are deleted when their copy leaves the history. The key is random, stored in your login Keychain, and never leaves your Mac. If the file is changed, Pluck refuses to read it. |
| **Locked-down file** | The history file is readable only by you (permissions 0600, folder 0700) and is excluded from backups, which couldn't decrypt it anyway. |
| **Never stored on failure** | If the Keychain can't be read, history stays in memory and nothing is written to disk. |
| **Password fields skipped** | Pluck never reads, or presses ⌘C in, a password field. |
| **Concealed copies skipped** | Copies that apps mark as concealed or transient, such as those from password managers, are never saved. |
| **Excluded means excluded** | In an excluded app, Pluck neither copies on select nor saves your ⌘C copies. |
| **Safe ⌘C fallback** | The ⌘C keystroke is sent only if the app you selected text in is still in front, so it can't land in another app. |
| **Auto-delete** | Optionally delete unpinned copies after 1 hour, 1 day, 7 days or 30 days. |
| **Signed updates** | Updates are verified twice before they install: an Ed25519 signature from the release key, and Apple's Developer ID code signature. |
| **Hardened runtime** | Release builds are signed with a Developer ID, use the hardened runtime and are notarized by Apple. |

**Permissions.** Pluck needs **Accessibility** access to read the text you select and, for the ⌘C fallback, to send that one keystroke. It uses that access for nothing else. You can check the code: [`SelectionWatcher.swift`](Sources/Pluck/SelectionWatcher.swift) holds all of it.

**Worth knowing.** Copy on select puts every selection on the macOS clipboard. Other apps can read the clipboard, and if Universal Clipboard (Handoff) is on, macOS may share it with your other Apple devices. Exclude apps or turn Pluck off when you're working with sensitive text.

Read the full [privacy policy](PRIVACY.md). To report a security problem, see [SECURITY.md](SECURITY.md).

## Install

**Requirements:** macOS 15 or later.

### Homebrew
```sh
brew install --cask danleach-glitch/tap/pluck
```

### Download
Get the latest `Pluck-<version>.zip` from [Releases](https://github.com/danleach-glitch/Pluck/releases/latest), unzip it, and move **Pluck** to your Applications folder. Releases are signed with a Developer ID and notarized by Apple.

### Build from source
You need Xcode 16 or later (Swift 6).

```sh
git clone https://github.com/danleach-glitch/Pluck.git
cd Pluck
./build-app.sh        # builds dist/Pluck.app
swift test            # runs the test suite
```

`build-app.sh` signs with your Developer ID certificate if it finds one, and otherwise signs ad hoc. With an ad hoc signature, macOS treats each rebuild as a new app, so you'll need to grant Accessibility again after rebuilding.

### First launch
1. Open Pluck. Its icon appears in the menu bar.
2. When macOS asks, open **System Settings → Privacy & Security → Accessibility** and turn on **Pluck**.
3. Select some text anywhere, then click the Pluck icon.

## Keyboard shortcuts

In the history panel:

| Key | Action |
|---|---|
| Type | Search copies |
| ↑ ↓ | Move the selection |
| Return | Copy the selected item and close |
| ⌘1 – ⌘9 | Copy one of the first nine items (hold ⌘ to see the numbers) |
| ⌘P | Pin or unpin the selected item |
| ⌘⌫ | Delete the selected item |
| ⌘, | Open Settings |
| Esc or ⌘W | Close |

## How it works

| File | What it does |
|---|---|
| `SelectionWatcher` | Watches for mouse-ups that usually mean a selection (a drag, double-click, triple-click or shift-click), then reads the focused element's selected text through the Accessibility API. |
| `PasteboardMonitor` | Checks the clipboard for new text and skips concealed or transient copies. |
| `PluckStore` | Holds history, settings and exclusions, and saves history through `HistoryStorage`. |
| `HistoryStorage` and `HistoryVault` | Encrypt history with CryptoKit and keep the key in the Keychain. |
| `PluckCore` | The testable logic: history, exclusions, password-field detection, encryption, and the sync model (`SyncModel.swift`). |
| `PluckSync` | iCloud sync with CloudKit's `CKSyncEngine`, shared by the Mac and iOS apps. See [docs/ios-sync-setup.md](docs/ios-sync-setup.md). |
| `iOS/` | The iPhone and iPad app, its share extension and keyboard. `cd iOS && xcodegen` makes the Xcode project. |

The UI is SwiftUI, hosted in AppKit windows. The only third-party dependency is [Sparkle](https://sparkle-project.org), for updates.

```sh
swift tools/make-icon.swift   # redraws Resources/AppIcon.icns
```

## Changes

See [CHANGELOG.md](CHANGELOG.md).

## Contributing

Issues and pull requests are welcome. Please run `swift test` before opening a pull request, add a test for any change to `PluckCore`, and note user-facing changes under **Unreleased** in the changelog.

## License

[MIT](LICENSE)
