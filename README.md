# Pluck

A macOS menu bar app that copies any text you select to the clipboard, and keeps a history of recent copies.

## Use

- Select text anywhere (drag, double-click a word, triple-click a line, or shift-click). It's on the clipboard.
- Click the clipboard icon in the menu bar to see recent copies. Click one (or press 1–9 with the menu open) to put it back on the clipboard.
- Normal ⌘C copies are recorded too. Items marked concealed (password managers) are skipped.
- Menu → Disable Pluck → Everywhere turns Pluck off (nothing copied or recorded, icon dims); → In [app] excludes the app you were using.

Settings (menu → Settings…, ⌘,): Copy on Select, apps to never copy in (password managers by default, on their own Excluded Apps tab), ⌘C fallback for apps that hide their selection, history size, Open at Login, Accessibility status. About Pluck shows the version.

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
- History (last 25, de-duplicated) is stored in `UserDefaults`.
