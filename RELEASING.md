# Releasing a new version

Fonta's Dynamic Notch updates itself with [Sparkle](https://sparkle-project.org).
The app reads `appcast.xml` from this repo (`main` branch); the zips live on GitHub Releases.

## How it fits together

| Piece | Where | Secret? |
|---|---|---|
| Update zips | GitHub Releases, tag `vX.Y` | no |
| `appcast.xml` (list of versions) | repo root, read via `raw.githubusercontent.com` | no |
| Sparkle **public** key | `SUPublicEDKey` in `project.yml` | no |
| Sparkle **private** key | login Keychain of the release Mac (item "https://sparkle-project.org", account `ed25519`) | **yes, never commit** |
| Apple signing certificate | login Keychain ("Apple Development", team FSB3QG2BP4) | **yes, never commit** |

Signing: free Personal Team "Apple Development" certificate, **not notarized**.
Sparkle trusts updates through its own EdDSA signature. Keep signing every release
with the same Apple certificate and the same Sparkle key; never change both at once.

## Steps

1. **Bump the version** in `project.yml`:
   - `MARKETING_VERSION` — what people see, e.g. `"0.6"`.
   - `CURRENT_PROJECT_VERSION` — a whole number, **higher than every earlier release**. Sparkle compares this one. (0.5 = 5, 0.6 = 6, …)
2. **Write the release notes** in `release-notes/X.Y.md` (sections ✨ What's new / 🐛 Bug fixes / 💻 Requirements / 📦 Install). They're shown in the update window and used on GitHub.
3. **Run the script:**
   ```bash
   scripts/release.sh
   ```
   It builds, checks the signature and build number, makes `FontaDynamicNotch-X.Y.zip`,
   signs the update with the Keychain key (macOS may ask to allow access: click *Always Allow*)
   and updates `appcast.xml`. It publishes nothing.
4. **Publish the GitHub release** (do this *before* step 5, so the download exists when apps look for it):
   on github.com → Releases → *Draft a new release* → tag `vX.Y` → title `vX.Y` →
   paste `release-notes/X.Y.md` → attach `FontaDynamicNotch-X.Y.zip` → **Publish release**.
5. **Commit and push** `project.yml`, `release-notes/X.Y.md` and `appcast.xml`.
   As soon as `appcast.xml` is on `main` (allow ~5 minutes for GitHub's cache), installed copies start finding the update.
6. **Check:** on a Mac with the previous version, menu-bar icon → *Check for Updates…*.

Don't upload a different zip after step 5: its signature is in `appcast.xml`, so a changed file is rejected. To fix a bad release, bump the build number and release again.

## Back up the keys (do this once, and after any key change)

If this Mac's Keychain is lost, **no installed copy can be updated again** — everyone would
have to download a new version by hand. Back up both:

- **Sparkle key:** export it to a file and store that file in a password manager or on an encrypted drive. **Never** put it in this folder, iCloud Drive or the repo.
  ```bash
  build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys -x ~/Desktop/sparkle-private-key.txt
  ```
  Move the file into your password manager, then delete it from the Desktop. To restore on a new Mac: `generate_keys -f <file>`.
- **Apple certificate:** Keychain Access → My Certificates → "Apple Development: …" → right-click → Export (.p12, with a password).

The Apple certificate expires on **10 Nov 2027**. Before then, check whether the renewed
certificate still lets installed copies accept updates (do a test release first).

## Testing an update without publishing

The 0.5 rehearsal (2026-12-17) did this: build a copy with `SUFeedURL` changed to
`http://127.0.0.1:8765/appcast.xml` (edit its Info.plist, then re-sign with
`codesign --force --sign "Apple Development" --options runtime --entitlements App/FontaDynamicNotch.entitlements`),
build a higher version, run `generate_appcast` on a folder with
`--download-url-prefix http://127.0.0.1:8765/`, serve it with `python3 -m http.server 8765`,
and launch the old copy. Back up `~/Library/Application Support/FontaDynamicNotch` and
`defaults export com.fonta.dynamicnotch` first, and restore them afterwards.

## If we ever pay for Developer ID (99 €/year)

Switch `CODE_SIGN_IDENTITY` to "Developer ID Application", add notarization to
`scripts/release.sh` (`xcrun notarytool submit … --wait`, then `xcrun stapler staple`).
Sparkle allows changing the Apple certificate *or* the Sparkle key in one update (never both),
so keeping the same Sparkle key should let installed copies move to Developer ID by themselves.
Not tested yet: rehearse it locally (section above) before publishing.
