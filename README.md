# NotchClip

Clipboard history that opens from the MacBook notch. Hover the notch to see your recent copies as cards.
Filter by kind, group into collections, search, pin, select several at once, drag text into other apps,
or click a card to copy it back.

![NotchClip panel showing copied text, a link, a screenshot, a colour and a folder](docs/screenshots/panel.png)

## Features

- **Opens from the notch.** Hover the notch and the panel grows out of it. Pin it to keep it open.
- **Cards.** Each copy shows a preview, how long ago it was copied, a colour-coded kind badge, and the app it came from.
- **Filter chips.** All, Screenshots, Text, Links, Files, Email and Colors.
- **Collections.** Group items into named collections such as Personal and Work, and add your own with **+**.
- **Search** across everything in the history.
- **Clock button** next to search shows the oldest copies first. Pinned items stay on top.
- **Opens on the latest clip.** The card row jumps to your newest copy whenever the panel opens.
- **Carousel buttons** on the left and right of the cards step through history. The mouse wheel and trackpad also scroll the strip.
- **Pin** items so they stay at the top and are never removed.
- **Multi-select.** Hold Command and click cards, then delete them together or clear the selection.
- **Copy back.** Click a card to put it on the clipboard. With auto-paste on, NotchClip also presses Command-V in the app you were using.
- **Drag text out** of a card into any app.
- **Menu bar item** with Settings, Clear History (keeps pinned items) and Quit. The app has no Dock icon.

![Multi-select with the selection bar](docs/screenshots/selection.png)

![Collections](docs/screenshots/collections.png)

![Screenshots filter](docs/screenshots/screenshots.png)

## Privacy and security

- **Local only.** History stays on your Mac. NotchClip makes no network connections.
- **Encrypted at rest.** Previews, thumbnails, copied content, source app names and collection names are encrypted with AES-GCM. The 256-bit key lives in your login Keychain and is only available on this Mac.
- **Password managers are respected.** Items that apps mark as concealed, transient or auto-generated are never stored. Copies from 1Password, Bitwarden and Keychain Access are skipped by default. You can change the list in Settings.
- **Permissions.** Auto-paste needs Accessibility permission. NotchClip asks when you first copy something with auto-paste on. Without it, clicking a card only copies.
- **Readable metadata.** The database file keeps the item kind, a SHA-256 hash of the content, timestamps and the pin flag unencrypted, so sorting and filtering stay fast. The file is readable only by your user account (mode 0600).

Found a security problem? Please see [SECURITY.md](SECURITY.md) and report it privately.

## Requirements

- macOS 14 or later
- A Swift 6 toolchain (Xcode or the Command Line Tools)

The notch layout is designed for MacBooks with a notch. Other Macs get a strip at the top centre of the screen.

## Build and run

```sh
swift test                  # unit tests for classification, encryption and the store
./build-app.sh              # builds build/NotchClip.app
open build/NotchClip.app
```

`build-app.sh` signs the app with a local certificate if one is installed. Without it, the app is signed ad hoc, and macOS asks for Keychain access again after every rebuild. To install the certificate once:

```sh
./scripts/create-signing-cert.sh
```

The first time you launch a build signed this way, approve the Keychain prompt with **Always Allow**.

## Using NotchClip

- Hover the notch to open the panel. Move the pointer away to close it, or press Escape.
- Click a card to copy it. Command-click to select several cards.
- Right-click a card to pin it, move it to a collection, or delete it.
- Settings are under the menu bar item. They include launch at login, how long to keep history, the hover delay, auto-paste, screenshot capture, and apps to ignore.

"Screenshots" means images on the clipboard, for example from Control-Command-Shift-4. Screenshots saved to your screenshot folder are also recorded, so Command-Shift-4 shows up too.

Your history is stored in `~/Library/Application Support/NotchClip/clips.sqlite`. Delete that file to remove it.

## Running a separate instance

To try NotchClip without touching your own history, point a second instance at its own data folder and Keychain item:

```sh
NOTCHCLIP_DATA_DIR=/path/to/empty/folder \
NOTCHCLIP_KEYCHAIN_SERVICE=com.example.notchclip.demo \
build/NotchClip.app/Contents/MacOS/NotchClip
```

## Project layout

- `Sources/NotchCore/`: kinds, the classifier, the encryption vault and the SQLite store. Pure logic with no UI, and tested.
- `Sources/NotchClip/`: the menu bar app, clipboard monitor, notch panel and hover handling, SwiftUI views and settings.
- `Tests/NotchCoreTests/`: unit tests.
- `scripts/`: helper scripts, such as the local signing certificate.

## Limits

- Images and text are stored in full, up to 30 MB per item. Larger copies are skipped.
- iCloud sync, OCR and a global keyboard shortcut are not included yet.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for setup and conventions, and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) for community expectations.

## License

MIT. See [LICENSE](LICENSE).
