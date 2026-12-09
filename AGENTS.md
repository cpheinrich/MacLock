# MacLock

MacLock is a SwiftUI app and Swift package for macOS 14 and later. Use `make test`
for the unit tests, `make app` to build the app bundle, and
`./scripts/test-release-tools.sh` for release tooling changes.

Follow the [Morpheus workflow](https://github.com/cpheinrich/morpheus/blob/main/AGENTS.md)
for roadmap claims, independent reviews, and merges. Keep device names, usernames,
configuration, and private notes outside tracked files. Use synthetic hosts in tests.

Tor blocking defaults to off. Preserve the explicit local opt-in for personal builds
and keep that flag disabled for shared release artifacts.
