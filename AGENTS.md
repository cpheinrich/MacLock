# MacLock

MacLock is a SwiftUI app and Swift package for macOS 14 and later. Use `make test`
for the unit tests, `make app` to build the app bundle, and
`./scripts/test-release-tools.sh` for release tooling changes.

Use Morpheus for roadmap claims, independent reviews, and protected merges. Claim
work with `morpheus pm claim` and record independent review before merging. Public
contributors can build and test with the commands above without the private CLI.
Use [Morpheus Workflows](https://github.com/morpheus-enterprises/morpheus-workflows)
for shared project checks and release preflight. Keep signing and notarization local.

Keep device names, usernames,
configuration, and private notes outside tracked files. Use synthetic hosts in tests.

Tor blocking defaults to off. Preserve the explicit local opt-in for personal builds
and keep that flag disabled for shared release artifacts.
