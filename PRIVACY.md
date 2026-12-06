# Privacy policy

*Last updated 6 December 2026*

Pluck is a Mac app that copies the text you select and keeps a history of your copies, with an optional iPhone and iPad app. It's built so that what you copy stays on your devices.

## What Pluck collects

Nothing. Pluck has no accounts, no analytics, no crash reporting and no advertising. The developer never receives anything you copy, select or type.

## What stays on your Mac

- **Your copy history**, including copied images. Saved encrypted (AES-256-GCM) in Pluck's own folder on your Mac. The encryption key is kept in your Keychain and never leaves your Mac. You can clear the history, or have older copies deleted automatically, in Settings.
- **Your settings**, such as excluded apps, saved in Pluck's preferences on your Mac.

## iCloud sync (optional, off by default)

If you turn on iCloud sync, Pluck keeps the same history on your Mac, iPhone and iPad through your own iCloud account:

- Each copy is encrypted on your device (AES-256-GCM) before it's uploaded, with a key that's kept in iCloud Keychain and only your devices have. Apple stores the encrypted copies in your iCloud and can't read them. The developer has no access to them at all.
- Synced copies count against your iCloud storage.
- **Delete from iCloud** in Settings deletes the synced copies and the sync key. Copies on each device stay until you delete them there.

## The Pluck keyboard (iPhone and iPad)

If you add the Pluck keyboard and allow Full Access, it reads your Pluck history (kept encrypted on your device) so it can type a copy for you, and reads the clipboard only when you tap **Save Clipboard**. It doesn't record what you type, and it makes no network connections.

## What Pluck never reads or saves

- Text in password fields.
- Copies that apps mark as concealed, such as those from password managers.
- Anything in an app you've excluded.

## Network

Apart from iCloud sync, if you turn it on, the Mac App Store version of Pluck makes no network connections. The version downloaded from GitHub can check for updates, only if you allow it: it downloads a list of versions from GitHub and sends nothing you've copied.

## Access to your files

When you copy files, Pluck saves where they are (not the files themselves) so it can put them back on the clipboard later. macOS only lets an app hand back files it can reach, so the first time you copy files from a protected folder, such as Downloads, Desktop or Documents, macOS asks whether Pluck may access that folder. Pluck uses that access only to put files back on the clipboard. It never reads, changes or uploads them. You can turn it off in System Settings → Privacy & Security → Files & Folders, or stop Pluck saving copied files at all with **Save copied files** in Pluck's Settings.

## Accessibility access

Pluck asks for Accessibility access so it can read the text you select and, if you turn it on, press ⌘C for you in apps that don't share their selection. It uses that access for nothing else.

## The macOS clipboard

Like any copy, text Pluck copies is on the macOS clipboard, which other apps can read. If Universal Clipboard is on, macOS may share it with your other Apple devices. This is how macOS works, not something Pluck controls.

## Contact

Questions about privacy: open an issue at https://github.com/danleach-glitch/Pluck/issues, or report a security problem privately at https://github.com/danleach-glitch/Pluck/security/advisories/new.
