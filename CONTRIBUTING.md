# Contributing to NotchClip

Thanks for wanting to help. NotchClip is small, so a short issue first is the easiest way to check an idea before you write code.

## Getting set up

You need macOS 14 or later and a Swift 6 toolchain (Xcode or the Command Line Tools).

```sh
swift build
swift test
./build-app.sh
```

See the README for the optional signing certificate that stops the Keychain asking for access on every rebuild.

## Layout

- `Sources/NotchCore/`: pure logic (classification, encryption, store). Keep it free of AppKit so it stays easy to test.
- `Sources/NotchClip/`: the menu bar app, notch panel, SwiftUI views and settings.
- `Tests/NotchCoreTests/`: unit tests. Add a test for any change to classification, storage or encryption.

## Pull requests

- Keep each PR to one change, with a clear description of what and why.
- Run `swift test` and make sure it passes.
- For UI changes, include a screenshot or short recording.
- Don't add dependencies without discussing them first. The app has none, and that is deliberate.
- Don't log or store clipboard contents in debug output.

## Reporting bugs

Use the bug report template. Include your macOS version, whether your Mac has a notch, and what you expected to happen. For security problems, see [SECURITY.md](SECURITY.md) and don't open a public issue.

## Code of conduct

Everyone taking part is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

By contributing, you agree that your contribution is licensed under the MIT License in [LICENSE](LICENSE).
