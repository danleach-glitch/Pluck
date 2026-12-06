# iCloud sync and the iOS app: setup

Pluck syncs history between the Mac app and the iOS app through each user's own
iCloud (CloudKit private database). There's no Pluck server and no login. This
page is the one-time Apple Developer setup, and how it works.

## One-time setup (Apple Developer account, team KZRA8PTJ5Z)

In [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list):

1. **iCloud container:** add `iCloud.com.danleach.Pluck`. Containers can't be deleted, so check the name.
2. **App group:** add `group.com.danleach.Pluck`.
3. **App ID `com.danleach.Pluck`:** turn on iCloud (CloudKit, with the container above), Push Notifications and App Groups (with the group above).
4. **App IDs `com.danleach.Pluck.Share`** (share extension) **and `com.danleach.Pluck.Keyboard`** (keyboard): turn on App Groups for each.
5. **Profiles:**
   - Regenerate the Mac App Store profile and save it as `~/.pluck-release/appstore/Pluck_Mac_App_Store.provisionprofile`. `scripts/build-appstore.sh` refuses a profile without iCloud.
   - Make a **Developer ID** profile for `com.danleach.Pluck` and save it as `~/.pluck-release/Pluck_Developer_ID.provisionprofile`. `build-app.sh` embeds it and signs with `Resources/Pluck-DeveloperID.entitlements`. Without it, the build has no iCloud tab.
   - The iOS app uses automatic signing in Xcode.
6. **CloudKit schema:** the record types are in `docs/cloudkit-schema.ckdb`. Import them into the Development environment, then deploy them to Production in the [CloudKit Console](https://icloud.developer.apple.com) (**Deploy Schema Changes**). With a CloudKit management token from the Console:
   ```sh
   xcrun cktool save-token --type management
   xcrun cktool import-schema --team-id KZRA8PTJ5Z --container-id iCloud.com.danleach.Pluck \
     --environment development --file docs/cloudkit-schema.ckdb
   ```
   Release builds (App Store, Developer ID, TestFlight) use Production, and Production can't create record types itself, so sync fails until this is deployed.

## Building the iOS app

```sh
brew install xcodegen
cd iOS && xcodegen        # makes PluckiOS.xcodeproj (not checked in)
open PluckiOS.xcodeproj   # scheme PluckiOS
```

Debug-build launch arguments, for screenshots:
- `-PluckDemo` fills the history with sample copies.
- `-PluckShowSettings` opens Settings.
- `-PluckKeyboardPreview` shows the keyboard extension's view at the bottom of the app.

## The keyboard

The Pluck keyboard (`iOS/Keyboard`) lists the history; tap a copy to type it, or an image to put it on the clipboard. It needs **Allow Full Access** to read the history from the app group (iOS gives keyboards no shared storage without it), and uses it for nothing else: no network, and copies it saves with **Save Clipboard** go to the app's encrypted inbox.

The iOS app has the same bundle ID as the Mac app, so both can be one App Store listing (universal purchase).

## How sync works

- **Off by default** on both devices. Settings → iCloud on the Mac, Settings on iOS.
- **One record per copy** in a `History` zone. The record name is an HMAC of the copy's content, so the same text copied on two devices becomes one record and nothing about the text shows.
- **Sealed before upload:** the copy (text, date, source app, pin) is AES-GCM sealed and bound to its record name; images are sealed files (CKAsset). Apple stores only ciphertext.
- **The sync key** is a random 256-bit key in iCloud Keychain (`kSecAttrSynchronizable`, access group `KZRA8PTJ5Z.com.danleach.Pluck.shared`), separate from each device's local history key, which never leaves the device. A `meta` record holds a short fingerprint of the key so devices can tell whether they hold the same one. The first device to turn sync on makes the key; the others wait for iCloud Keychain to bring it.
- **What leaves one device's history leaves all:** deleted, cleared, expired or pushed out by the limit. If devices keep different numbers of copies, the smaller number applies. When two devices change the same copy, the later change wins.
- **Delete from iCloud** deletes the zone and the sync key. Other devices see the zone go, keep their local history and start over when sync is turned on again.
- `CKSyncEngine` handles fetching, pushes, retries and batching. The logic that doesn't need CloudKit (naming, sealing, the ledger of what was sent, merging) is in `PluckCore/SyncModel.swift` and has tests.

## Forks and self-builds

A CloudKit container belongs to one team, and free Apple accounts can't use iCloud. A build without the iCloud entitlement (a plain `./build-app.sh` on a machine without the profile) has no iCloud tab and never touches CloudKit. A fork with its own paid team can change the container and keychain group in `Resources/Info.plist`, the entitlements files and `iOS/project.yml`.

## Files from the Finder

File copies (the `file-support` branch) sync the same way once that branch lands. iCloud gets the entry as it is, so the iPhone shows the file names. It never gets the files themselves. When it lands, add the file paths to `ClipEntry.syncContentKey` in `SyncModel.swift`, so two different files with the same name don't merge.
