# NotchClip

Clipboard history that opens from the MacBook notch. Hover the notch to see your recent copies as cards:
filter by kind, group into collections, search, pin, multi-select, drag text out, or click a card to copy it back.

- Native Swift and SwiftUI, no third-party packages.
- History is encrypted at rest (AES-GCM). The key lives in the Keychain on this Mac only.
- Passwords and other items marked concealed or transient by password managers are never stored.
- Nothing leaves this Mac.

## Build and run

```sh
swift test          # unit tests for classification, encryption and the store
./build-app.sh      # builds build/NotchClip.app (ad-hoc signed)
open build/NotchClip.app
```

The app lives in the menu bar (clipboard icon) and has no Dock icon. Settings are under the menu bar item.

## Security notes

- Previews, thumbnails, payloads, source app names and collection names are encrypted. Kind, a SHA-256 hash of the content, timestamps and the pin flag are readable in the database file. Snyk's scan flags the SQLite file itself as low-severity; the content is encrypted.
- The database file is owner-only (0600).

## Notes

- The notch needs a MacBook with a notch to look right. Other Macs get a top-centre strip.
- "Screenshots" are images on the clipboard (for example Control-Command-Shift-4). A normal Command-Shift-4 saves a file and does not touch the clipboard.
- Clicking a card copies it back; press Command-V in the app you are using.
- History lives in `~/Library/Application Support/NotchClip/clips.sqlite`.

## Layout

- `Sources/NotchCore/`: kinds, classifier, Keychain-backed vault, SQLite store. Pure logic, tested.
- `Sources/NotchClip/`: menu bar app, clipboard monitor, notch panel and hover, SwiftUI views, settings.
- `Tests/NotchCoreTests/`: unit tests.
