# Changelog

All notable changes to Pluck are listed here, newest first.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and Pluck uses [semantic versioning](https://semver.org).

## [Unreleased]

## [1.1] - 2026-12-07

### Added
- iCloud sync, and Pluck for iPhone and iPad. Turn it on in Settings → iCloud on the Mac and in the iOS app to keep the same history on all your devices. Each copy is encrypted on your device with a key only your devices have (kept in iCloud Keychain) before it reaches iCloud; there's no Pluck server and no login. Off by default.
- The Pluck keyboard for iPhone and iPad: your history in any app's keyboard. Tap a copy to type it.
- Sync status in the menu bar panel while sync is on; click it for the iCloud Sync settings.

### Changed
- A new, plainer look on the Mac: white by day and a soft near-black at night, with fine lines between copies instead of boxes. The selected copy is solid yellow by day and lifted grey at night; the copy on the clipboard is marked "On clipboard" in yellow, and pinned copies have a yellow pin. Filter the panel by All, Text, Links, Images or Files. Links show by their site, ⌘1–9 show while you hold ⌘, ⌘P pins and ⌘⌫ deletes the selected copy.
- The panel has a Settings button at the top and a Pluck on/off switch at the bottom. Settings, About, Quit and "Don't Save from" the current app are in its ⋯ menu.
- Settings and About are simpler: settings as plain lines with yellow switches, and words instead of segmented controls and pop-up buttons. The Settings window fits its General tab, and the on/off switch moved to the panel.
- iPhone and iPad: a compact header, two lines per copy with links shown by their site, the copy on the clipboard tinted yellow, and View in a copy's menu to read all of it. On iPad the history keeps to one readable column, with ⌘F to search and ⌘1–9 to copy. Settings shows whether the Pluck keyboard is set up, with the steps if not. The keyboard has All / Pinned / Links / Images filters once there are a few copies.
- Images on the clipboard are saved too, such as screenshots, Copy Image in a browser or a selection in Preview. They show as thumbnails in the history; click one to put it back on the clipboard. Each image is encrypted in its own file and deleted when it leaves the history. Images over 40 MB aren't saved.
- Copied files. Copy files in Finder (or any app that copies files) and they're saved in history with their icon and name. Choose one to put the files back on the clipboard, ready to paste in Finder. Search matches file names and folders. Pluck saves the files' locations, not their contents. The first time you copy files from a protected folder such as Downloads, macOS asks whether Pluck may access it; without that, macOS won't let Pluck paste them back, and the file's row links to the setting to allow it. Turn off **Save copied files** in Settings to skip file copies entirely.

### Fixed
- Copy on select no longer fires in Finder. Clicking or dragging over icons made Pluck copy a file's name, replacing files you'd just copied. ⌘C in Finder is still saved.

## [1.0.1] - 2026-12-06

### Added
- Update checks with [Sparkle](https://sparkle-project.org). Pluck asks before the first check, and Settings → General has a switch and **Check Now**. Updates must be signed with Pluck's release key and Apple's Developer ID before they install.

### Fixed
- The **Clear History** confirmation was hard to read in dark mode. It's now a Pluck card with a solid red button.

## [1.0] - 2026-12-06

First public release.

### Added
- Copy on select: drag, double-click, triple-click or shift-click, and the text is on the clipboard. Optional ⌘C fallback for apps that don't share their selection.
- History panel in the menu bar: search, keyboard navigation, ⌘1–⌘9, pinning, and the source app and time for each copy.
- One switch to turn Pluck off, and one click to disable it in the current app.
- Excluded apps, with password managers excluded by default.
- History encrypted with AES-256-GCM, with the key in the login Keychain.
- Optional auto-delete after 1 hour, 1 day, 7 days or 30 days.
- Password fields and concealed clipboard items are never copied or saved.
- Settings and About windows, Open at Login.

[Unreleased]: https://github.com/danleach-glitch/Pluck/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/danleach-glitch/Pluck/compare/v1.0...v1.0.1
[1.0]: https://github.com/danleach-glitch/Pluck/releases/tag/v1.0
