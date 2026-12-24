# Releasing Penrose

Penrose ships as a universal Mac ZIP through GitHub Releases. The optional [Sparkle updater](https://sparkle-project.org/documentation/) reads a signed feed from GitHub Pages. The scripts only prepare files locally. The [checks workflow](.github/workflows/checks.yml) needs no release credentials and publishes nothing.

## Test locally

Run these from the project root on macOS with Xcode or the Command Line Tools.

```sh
swift run PenroseChecks
swift run Penrose --check-ui
bash Scripts/release.sh --manual
bash Scripts/release.sh --rehearse
```

- `--manual` writes a universal ZIP and SHA-256 checksum in `dist/`. This is a standalone build for manual installation.
- `--rehearse` packages the updater using an ephemeral key and an inactive feed URL. It verifies the extracted app, signatures, build number and download URL, then changes the ZIP and feed to check that verification fails. Leave those test files in `.build/`.
- Update builds download [Sparkle 2.11.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1) on first use. [Scripts/sparkle.sh](Scripts/sparkle.sh) pins the SHA-256 from its [package manifest](https://github.com/sparkle-project/Sparkle/blob/2.11.1/Package.swift). When upgrading Sparkle, update both values and rerun the rehearsal.

## Signing and hosting

Penrose uses one repository, [justinkulp/Penrose](https://github.com/justinkulp/Penrose). The `main` branch contains source, and `gh-pages` serves the [download page](https://justinkulp.github.io/Penrose/) and [signed update feed](https://justinkulp.github.io/Penrose/appcast.xml). The public key in `Resources/Updates.plist` is already configured. Preserve it for future releases.

### One-time setup for a new distribution

1. Choose a GitHub project repository with publicly downloadable release assets and the standard project Pages URL. Review the source, history, screenshots and licensing before making it public. Decide who may publish releases.
2. On the trusted release Mac, substitute the exact GitHub owner and repository name in `bash Scripts/release.sh --configure OWNER/REPOSITORY`. This creates or reuses a Sparkle signing key in the login Keychain, under the Penrose bundle identifier. Review and commit `Resources/Updates.plist`. It holds only the repository name and **public** key.
3. Keep a secure backup of the [signing key](https://sparkle-project.org/documentation/#eddsa-ed25519-signatures) outside the project. Never upload the private key to GitHub. Losing it would require users to reinstall manually. Keep the bundle identifier, key and feed address stable.
4. Create a dedicated `gh-pages` branch for the feed. In **Settings → Pages**, select **Deploy from a branch**, then `gh-pages` and `/(root)`. Use the [GitHub Pages branch instructions](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site). The expected URL is `https://OWNER.github.io/REPOSITORY/appcast.xml`. Check it against the actual Pages URL before sharing the app.

The first update-enabled version needs a manual install, including for users of 0.6.1. The [first-open instructions](README.md#install) apply. Ad-hoc signing provides no Apple notarization. Sparkle authenticates subsequent updates using the key embedded in that first copy.

## Review release files

Run `bash Scripts/check-privacy.sh` after staging the release. Packaging repeats the check. It inspects the Git index for research boards, private file types, local home paths, common credential patterns and screenshot metadata. Review the staged diff and screenshots visually as well. Capture only the isolated test app. Use standard sRGB and omit display profiles, EXIF and text chunks.

## Prepare and publish each version

1. Increase both the three-part version and integer build number in [Info.plist](Resources/Info.plist). Sparkle compares the build number. Update [ReleaseNotes.txt](Resources/ReleaseNotes.txt), starting with `Penrose X.Y.Z`. Run the checks above and commit the reviewed source.
2. Run `bash Scripts/release.sh --package` from that commit. It checks the Keychain key, embeds the public key, signs the ZIP and feed, and prints the output folder. Keep these exact files together.
3. [Create a GitHub Release](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) tagged `vX.Y.Z` at that commit. Use the text from `assets/Penrose-X.Y.Z.txt`. Attach `assets/Penrose-X.Y.Z.zip` and its `.sha256` file without renaming them. Publish the release and confirm that its ZIP downloads and matches the checksum.
4. **Only after the ZIP is live**, put the contents of `pages/` at the root of the Pages branch, including the dotfiles. Commit and push that branch. The signed feed references one full ZIP. Older releases remain on GitHub. Keep the existing landing page and images. Update the version and download links in `index.html`. Editing the XML or changing line endings invalidates its signature.
5. After Pages deploys, download the feed and compare its bytes with your local `pages/appcast.xml`. Check the URL embedded in the app and make sure it points to the same feed. From the checkout for that tag, verify the downloaded files without Keychain access.

```sh
swift Scripts/VerifyUpdate.swift "$(plutil -extract publicKey raw -o - Resources/Updates.plist)" appcast.xml Penrose-X.Y.Z.zip
```

## Verify delivery

- On a clean Mac or test account, download the release in a browser and move it to Applications. Check the first-open flow, the version in Settings, release notes and a manual update check. Test both architectures when available.
- With the previous update-enabled release, save a sample workspace and change a preference. Check for updates, install, reopen and verify the version, boards, recent files and preferences. Test automatic checks and installation separately. Both default to off.
- If the wrong release goes live, correct the feed or publish a higher build. Keep published ZIPs immutable. Never disable [Sparkle signature validation](https://sparkle-project.org/documentation/customization/) to fix a failed check.
