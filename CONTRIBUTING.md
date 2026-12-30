# Contributing to PreGrant

Start with [Discussions](https://github.com/alimbaydoun/PreGrant/discussions) for questions, new app guides and early ideas. Use [Issues](https://github.com/alimbaydoun/PreGrant/issues/new/choose) for reproducible bugs and specific feature requests. Remove names, home folders, meeting details and credentials from examples.

## Run a local copy

Use a Mac with Xcode, Swift 6 and Git. Fork the repository, clone your fork and create a short branch from main.

```sh
make test
make app
open dist/PreGrant.app
```

## Improve a guide

1. Name the feature that requested access and the exact app and macOS versions you tried. Include the developer's instructions.
2. Update [Guides.swift](Sources/PreGrantCore/Guides.swift). Match the publisher, bundle ID and tested version range. Keep optional features optional.
3. Describe the shortest way to try the feature and how the user knows it worked. Opening Settings alone never establishes that permission was granted.
4. Add tests under [Tests](Tests/PreGrantCoreTests) for the expected match, a different publisher and an unfamiliar version.

## Submit a change

Keep each pull request focused. Run `make test` and `make app`. Include the macOS and app versions you checked, any checks you skipped and a cropped screenshot for interface changes. Test reset and removal only with disposable apps and data. Keep the scanner local and leave permission decisions to the user.
