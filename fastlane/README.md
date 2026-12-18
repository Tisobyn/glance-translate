fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## Mac

### mac build

```sh
[bundle exec] fastlane mac build
```

Make the signed App Store .pkg

### mac screenshots

```sh
[bundle exec] fastlane mac screenshots
```

Send only the screenshots

### mac metadata

```sh
[bundle exec] fastlane mac metadata
```

Send listing text, screenshots and review info

### mac upload

```sh
[bundle exec] fastlane mac upload
```

Archive with Xcode's automatic signing and upload to App Store Connect (TestFlight)

### mac release

```sh
[bundle exec] fastlane mac release
```

Listing and build in one go

### mac info

```sh
[bundle exec] fastlane mac info
```

List the lanes

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
