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
3. Export that certificate and private key as a password-protected PKCS#12 (`.p12`) file.
4. Use a **team** App Store Connect API key that can access `notarytool`. Individual API keys do not
   support notarization.

Never commit the certificate, private key, API key, passwords, or their base64 forms.

## GitHub secrets

Configure these Actions secrets on `cpheinrich/MacLock`:

| Secret | Value |
|---|---|
| `MACOS_CERTIFICATE_P12` | Base64 of the exported Developer ID `.p12` |
| `MACOS_CERTIFICATE_PASSWORD` | Password used when exporting the `.p12` |
| `APPLE_API_KEY_P8` | Base64 of the team App Store Connect `.p8` key |
| `APPLE_API_KEY_ID` | App Store Connect API key ID |
| `APPLE_API_ISSUER_ID` | App Store Connect issuer ID |

On macOS, encode files without line wrapping:

```sh
base64 < DeveloperID.p12 | tr -d '\n'
base64 < AuthKey_KEYID.p8 | tr -d '\n'
```

## Publish a release

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` through a
   reviewed pull request.
2. Merge that pull request to `main` with all required checks passing.
3. Run the **Release** workflow from `main` and enter the exact semantic version without `v`.

The workflow runs Morpheus release preflight, checks out the exact reviewed `main` commit, verifies
the version, runs tests, imports the certificate into a temporary keychain, builds and notarizes the
DMG, validates its Gatekeeper acceptance, and creates `v<version>` with both the DMG and its SHA-256
checksum.

For a trusted local release test, store notarization credentials in a keychain profile and run:

```sh
MACLOCK_SIGNING_IDENTITY="Developer ID Application: …" \
MACLOCK_NOTARY_PROFILE="maclock-notary" \
make release-dmg
```
