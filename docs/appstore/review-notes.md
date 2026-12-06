# App Review notes

Paste the matching block into **App Review Information → Notes** for each platform. No sign-in is needed, so leave the demo account empty.

## iOS and iPadOS

Pluck keeps a history of what you copy. No account, no sign-in, no server: everything stays on the device unless the user turns on iCloud sync.

A one-minute video walk-through is attached (pluck-app-review.mp4).

How to test without a Mac:
1. Copy some text in Safari or Notes.
2. Open Pluck and tap the yellow + button in the bottom right. iOS may ask "Allow Paste"; tap Allow. The copy is saved to the history. Tap a copy to put it back on the clipboard.
3. Share sheet: share text, a link or an image from any app and choose "Save to Pluck".
4. Keyboard: Settings → General → Keyboard → Keyboards → Add New Keyboard → Pluck, then turn on Allow Full Access. In any text field, switch to the Pluck keyboard and tap a copy to type it.

Why the keyboard asks for Full Access: the keyboard reads Pluck's own history, which is stored encrypted in the app group shared with the app, and offers a Save clipboard button that reads the clipboard. Without Full Access iOS blocks both. The keyboard makes no network requests, sends nothing anywhere and doesn't record what is typed. It is a picker for saved copies, not a general typing keyboard.

iCloud sync (optional, off by default): Settings → Sync with iCloud. It syncs the history with Pluck on the user's Mac and other devices through the user's own CloudKit private database. Every copy is encrypted on the device with AES-GCM before upload, using a key kept in iCloud Keychain, so Apple and the developer can't read it. Sync needs a second device signed in to the same Apple Account with Pluck installed (the Mac app or another iPhone/iPad) to see copies arrive; with one device you can still turn it on and see "Synced" in the header.

Pluck is free, has no in-app purchases, no ads and collects no data.

## macOS

Pluck lives in the menu bar (no Dock icon). Click the menu bar icon to open the history panel.

How to test:
1. Copy text with ⌘C in any app; it appears in the panel. Click a copy (or use ↑↓ and Return) to put it back on the clipboard.
2. Copy on select: select text in any app and Pluck copies it without ⌘C. This needs Accessibility access, which Pluck asks for on first launch (System Settings → Privacy & Security → Accessibility). Accessibility is used only to read the selected text when a selection ends, and in apps that don't expose it, to send ⌘C once. Pluck doesn't read keystrokes or record the screen.
3. The switch at the bottom of the panel turns Pluck on or off. The gear opens Settings. The ⋯ menu has Don't Save from the current app, Settings, About and Quit.

iCloud sync (optional, off by default): Settings → iCloud Sync. Same end-to-end encrypted CloudKit sync as the iOS app; copied files are never synced. Testing it end to end needs Pluck on an iPhone or iPad signed in to the same Apple Account.

Pluck is free, open source (github.com/danleach-glitch/Pluck), has no in-app purchases, no ads and collects no data.
