# Ch1ld Launcher for iOS

Independent GPL-3.0 launcher changes for [Amethyst](https://github.com/zodiuss/Amethyst/tree/d9d478d5e99e307da86abe890ad78dceca71e5d5). Unofficial project. No game client, accounts, pairing files or signing materials are included.

## Build
Run bash prepare.sh from a clean checkout on macOS with Git and Node installed. This loads the pinned upstream, applies the modified sources from overlay and generates the artwork. See .github/workflows/ios.yml for the full Xcode, Java and dependency setup.

The manual iOS workflow uses standard macOS runners. JIT and Zero build and validate the launcher. Native is an experimental full-client AOT link test, not a playable release. It retrieves public dependencies for the build and does not publish game binaries. The workflow does not use personal signing credentials.

## License
Launcher changes dated 2026-12-14 are licensed under GPL-3.0. See LICENSE. Upstream attribution and third-party notices remain in their respective files and the pinned upstream tree.

Build outputs are encrypted with the maintainer public key. No private key belongs in the repository. For your own fork use package_crypto.py keygen with a private file outside the checkout and recipient.pub as output. Use the open command with that private file, sealed file and destination path. Native packages are for linkage tests only. The launcher entry remains Zero until the native startup bridge is implemented.
