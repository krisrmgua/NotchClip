# Security policy

## Reporting a vulnerability

Please don't open a public issue for security problems.

Use GitHub's private vulnerability reporting instead: open the repository's **Security** tab and choose **Report a vulnerability**. Include:

- what you found and where (file and line if you have them)
- steps to reproduce, or a proof of concept
- the macOS version and NotchClip commit you tested

You'll get an acknowledgement within a few days. Once a fix is ready, the report and fix are published together, and you're credited unless you'd rather not be.

## Scope

NotchClip keeps clipboard history on your Mac only. Relevant issues include:

- anything that stores or sends clipboard contents unencrypted or off the device
- ways to read history without the Keychain key
- copies of concealed or transient items (password managers) being stored
- privilege or permission problems, such as the Accessibility permission being used beyond auto-paste

Known and accepted: the SQLite file keeps kind, a SHA-256 hash of the content, timestamps and the pin flag readable. Previews, thumbnails, payloads, source app names and collection names are encrypted.
