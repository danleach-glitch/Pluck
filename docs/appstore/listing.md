# App Store listing

**Name:** Pluck: Copy on Select
**Subtitle (30):** Select text. It's copied.
**Category:** Productivity (secondary: Utilities)
**Price:** Free
**Support URL:** https://github.com/danleach-glitch/Pluck/discussions
**Marketing URL:** https://github.com/danleach-glitch/Pluck
**Privacy policy URL:** https://github.com/danleach-glitch/Pluck/blob/main/PRIVACY.md
**Keywords (100):** clipboard,copy,paste,history,manager,select,text,menu bar,snippets,productivity,pasteboard
**App Privacy:** Data Not Collected

## Promotional text (170)
Select text anywhere and it's already on your clipboard. Every copy waits in the menu bar, searchable and encrypted on your Mac.

## Description
Pluck copies the text you select. Drag across a sentence, double-click a word or triple-click a line, and it's on your clipboard. No ⌘C.

EVERY COPY, ONE CLICK AWAY
Click Pluck in the menu bar to see your recent copies, newest first, with the app each one came from. Type to search, press Return to copy, or use ⌘1 to ⌘9 for the first nine. Pin the copies you reuse; pinned copies stay at the top.

PRIVATE BY DESIGN
• Your history is encrypted on your Mac with AES-256, and the key stays in your Keychain.
• Password fields are never read.
• Copies from password managers are never saved.
• Pluck collects nothing and makes no network connections.
• Optionally delete older copies after an hour, a day, 7 days or 30 days.

YOU'RE IN CONTROL
• Turn Pluck off with one switch, or disable it in the app you're using with one click.
• Exclude any app. Password managers are excluded from the start.
• Keep 10, 25, 50 or 100 copies.
• Open at login.

SETUP
Pluck needs Accessibility access to read the text you select. On first launch it walks you through adding it in System Settings; it takes about 30 seconds.

Pluck is free and open source: github.com/danleach-glitch/Pluck

## Review notes
Pluck's core feature, copy on select, uses the Accessibility API (AXUIElement kAXSelectedTextAttribute) to read the selected text in the frontmost app when the user finishes a selection. Optionally, for apps that don't expose their selection, it posts a single ⌘C keystroke to that app. Accessibility is used for nothing else. Because the app is sandboxed, macOS doesn't list it in Accessibility settings automatically, so on first launch Pluck shows a guide to adding it (System Settings → Privacy & Security → Accessibility → +).

To test: grant Accessibility as the guide shows, open TextEdit or Notes, select some text, then click the Pluck icon in the menu bar. The selection is at the top of the list.
