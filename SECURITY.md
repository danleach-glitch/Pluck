# Security policy

Pluck sees the text you select, so security reports are taken seriously.

## Reporting a problem

Please don't open a public issue for a security problem. Use GitHub's private reporting instead: go to the **Security** tab of this repository and choose **Report a vulnerability**.

Include what you found, how to reproduce it, and the Pluck and macOS versions you were using. You'll get a reply within 7 days.

## Scope

Examples of what counts:
- Copied text being written to disk unencrypted, or the encryption being bypassed
- Text from password fields, excluded apps or concealed copies being copied or saved
- The ⌘C fallback reaching an app other than the one you selected text in
- Any network traffic from Pluck other than the opt-in update check, or an update check that sends copied text
- A way to install an update that isn't signed with Pluck's release key

Out of scope: other apps reading the macOS clipboard, and Universal Clipboard sharing copies with your other devices. These are macOS behaviours, and the README covers them.

## Supported versions

Only the latest release receives fixes.
