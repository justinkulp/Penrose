# Penrose progress

Develop locally. The GitHub repository is public. Push milestones and publish signed updates only with consent. The running copy may contain the user's current work. Do not quit it automatically. Use the isolated UI check in AGENTS.md.

- Local source 0.7.0 (build 10) includes all five boards, the optional folder tree (⌘B), preferences, scroll cycling, inflation, P2/P3 conversion, forced moves, hole search, P3 decapods and PDF/SVG export.
- A toggles lines. The Ammann–Beenker and Socolar boards now default to the refined Boyle–Steinhardt A1 decoration. Their Markings menus retain the earlier overlays. The Stampfli square–triangle board retains edge colors.
- A1 phases are fitted per connected component. The overlay can change with context and has no effect on the local vertex-star checks.
- Backward-compatible JSON. Leave the running version open for the user to save and reopen.

## Roadmap before 1.0

- [x] Prepare the local Git repository with screenshots, installation instructions, release notes and read-only GitHub Actions checks.
- [x] Build ad-hoc signed universal Mac ZIPs and verify both architectures. GitHub-only distribution, no paid Apple enrollment or notarization.
- [x] Add the Updates settings tab. Sparkle builds include Check for Updates and separate opt-ins for checks and installation. Ordinary local builds stay offline.
- [x] Rehearse signing and verification locally. Sparkle rejected the modified ZIP and feed. In an isolated test, 0.7.0 restored all five boards, Recents and preferences written by 0.6.1.
- [x] Configure one public repository for source, GitHub Releases and GitHub Pages. The permanent Sparkle signing key stays in Keychain. See [RELEASING.md](RELEASING.md).
- [x] Build the first update-enabled release and verify the ZIP and feed signatures with the embedded public key.
- [ ] Check first launch from a browser download on clean Apple silicon and Intel Macs.
- [ ] Test a live upgrade between two signed releases. Confirm boards and preferences survive installation and relaunch.

Share the [GitHub release](https://github.com/justinkulp/Penrose/releases/latest). Local builds and ZIPs in `dist/` require manual updates. Existing users need to install the first update-enabled release manually.

To resume, inspect `git status` and the recent history, preserve work in progress, then run the checks in [AGENTS.md](AGENTS.md). Rebuild Penrose.app at each playable milestone. Keep settings separate from saved patches.
