# Pluck

A macOS menu bar app that copies any text you select to the clipboard, and keeps a history of recent copies.

## Use

- Select text anywhere (drag, double-click a word, triple-click a line, or shift-click). It's on the clipboard.
- Click the menu bar icon for the history panel: type to search, ↑↓ and Return to copy, ⌘1–9 for the first nine, Esc to close. Hover a copy to pin or delete it. Each copy shows the app it came from and when.
- The panel's switch turns Pluck off (nothing copied or saved, icon dims). "Disable in <app>" excludes the app you were just using.
- Normal ⌘C copies are recorded too. Items marked concealed (password managers) are skipped.

Settings (gear in the panel, or ⌘,) has two tabs. General: copy on select, ⌘C fallback for apps that hide their selection, history size, Clear History (pinned copies are kept), Open at Login. Excluded Apps: a searchable list, with Add App to pick from open or installed apps. Password managers are excluded by default.

## Build

```sh
./build-app.sh            # creates dist/Pluck.app
swift test                # runs the history tests
swift tools/make-icon.swift   # regenerates Resources/AppIcon.icns
```

Move `dist/Pluck.app` to `/Applications` and open it. On first launch, allow it under **System Settings → Privacy & Security → Accessibility**. The build is ad-hoc signed, so after rebuilding you may need to remove and re-add it there.

## How it works

- `SelectionWatcher` listens for mouse-up after a drag or multi-click, then reads the focused element's selected text over the Accessibility API. If the app doesn't support that, it sends ⌘C (optional).
- `PasteboardMonitor` polls the clipboard and adds new text to the history.
- History is stored as JSON in `UserDefaults` (`entries`); the size limit applies to unpinned copies.

## Privacy and security

- History is saved encrypted (AES-GCM) in `~/Library/Application Support/Pluck/history.sealed`, readable only by you (0600) and excluded from backups. The key is in your login Keychain and never leaves this Mac.
- Settings → Delete copies can remove unpinned copies after 1 hour, 1 day, 7 or 30 days.
- Never copied or saved: password fields, copies apps mark as concealed (password managers), and anything from an excluded app (copy on select or ⌘C).
- The ⌘C fallback is only sent if the app you selected text in is still in front.
