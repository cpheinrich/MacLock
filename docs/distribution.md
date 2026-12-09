# Distribution

MacLock is distributed outside the Mac App Store as a notarized disk image attached to a GitHub
Release. Do not commit DMG files to the repository: GitHub Releases preserve the binary beside its
tag without permanently inflating Git history.

## Trust model

Release builds use a **Developer ID Application** certificate, hardened runtime, a secure timestamp,
Apple notarization, and a stapled notarization ticket. The application is a universal binary for
both Apple Silicon and Intel Macs. The bundle identifier remains
`com.cpheinrich.MacLock`, so upgrades signed by the same Developer ID retain a stable identity for
macOS privacy grants such as Accessibility.

Local `make install` selects a Developer ID Application identity when one exists, otherwise an Apple
Development identity. It refuses to install an ad-hoc-signed build because replacing an ad-hoc
binary changes its designated requirement and invalidates the previous Accessibility grant. The
first transition from an ad-hoc build to the stable identity still requires removing and re-adding
MacLock once under **System Settings → Privacy & Security → Accessibility**.

## One-time Apple setup

1. In Apple Developer Certificates, Identifiers & Profiles, create a **Developer ID Application**
   certificate from a CSR generated on a trusted Mac.
2. Install the returned certificate into the login keychain, preserving its private key.
3. Use `xcrun notarytool store-credentials` to store a **team** App Store Connect API key in a
   local Keychain profile. Use an existing validated profile if one is already set up.

Keep signing and notarization credentials on the release Mac. GitHub Actions verifies the
reviewed source, and GitHub Releases receives the DMG and checksum.

## Release runbook

1. Bump `CFBundleShortVersionString` and increment `CFBundleVersion` in `Resources/Info.plist`.
   Run `make test`, `./scripts/test-release-tools.sh`, and
   `./scripts/verify-release-version.sh <version>`. Open a MacLock PR and merge after independent
   review and required checks pass.
2. Dispatch release preflight from the merged `main` and wait for it to pass.

   ```sh
   gh workflow run release.yml --repo cpheinrich/MacLock --ref main
   ```

   Use the returned run ID with `gh run watch --repo cpheinrich/MacLock RUN_ID --exit-status`.
   In a clean checkout of that run's `headSha`, confirm it matches the reviewed merge and current
   remote `main`. On the release Mac, use the installed Developer ID Application identity
   and local notary profile:

   ```sh
   MACLOCK_SIGNING_IDENTITY="Developer ID Application: …" \
   MACLOCK_NOTARY_PROFILE="maclock-notary" \
   make release-dmg
   ```

3. Set `maclock_version` to the version from the merged Info.plist, without the `v` prefix, and
   `maclock_commit` to the verified preflight SHA. Confirm that the tag is unused or already
   points to that commit. Publish the DMG and checksum:

   ```sh
   gh release create "v$maclock_version" \
     "dist/MacLock-$maclock_version.dmg" "dist/MacLock-$maclock_version.dmg.sha256" \
     --repo cpheinrich/MacLock --target "$maclock_commit" --title "MacLock $maclock_version"
   ```

   Download the DMG and checksum from that release without GitHub authentication. Run
   `shasum -a 256 -c MacLock-<version>.dmg.sha256`, then
   `xcrun stapler validate MacLock-<version>.dmg` and
   `spctl --assess --type open --context context:primary-signature --verbose=2 MacLock-<version>.dmg`.
   Verify the tag points at the reviewed merge. Keep the existing website download live if any
   check fails.
4. In `cpheinrich/morpheus-enterprises`, update the pinned `version` in
   `apps/web/app/apps/maclock/page.tsx` and the DMG and checksum expectations in its
   `page.test.tsx`. Run
   `pnpm --dir apps/web exec vitest run app/apps/maclock/page.test.tsx`. Merge the reviewed
   website PR after checks pass, then verify the **Download** and **SHA-256 checksum** links
   on [mor.llc/apps/maclock](https://mor.llc/apps/maclock) resolve to the new release.
