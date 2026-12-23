# Penrose progress

Keep all source, commits and generated app local. The running copy may contain the user's current work. Do not quit it automatically. Use the isolated UI check in AGENTS.md.

- Local 0.6.1 includes all five boards, the optional folder tree (⌘B), preferences, scroll cycling, inflation, P2/P3 conversion, forced moves, hole search, P3 decapods and PDF/SVG export.
- A toggles lines. The Ammann–Beenker and Socolar boards now default to the refined Boyle–Steinhardt A1 decoration. Their Markings menus retain the earlier overlays. The Stampfli square–triangle board retains edge colors.
- A1 phases are fitted per connected component. The overlay can change with context and has no effect on the local vertex-star checks.
- Backward-compatible JSON. Leave the running version open for the user to save and reopen.

## Roadmap before 1.0

- [ ] Prepare the GitHub repository with source, screenshots and installation instructions.
- [ ] Package a universal Mac app for Apple silicon and Intel with the existing ad-hoc signature. Distribute exclusively through GitHub Releases without paid Apple enrollment or notarization. Document the macOS first-open warning.
- [ ] Publish versioned ZIPs and release notes on GitHub Releases. Host the Sparkle update feed on GitHub Pages and sign update archives with Sparkle’s release key.
- [ ] Add **Check for Updates…** and an **Updates** settings tab with the current version, release notes, automatic checks and a separate opt-in for automatic installation.
- [ ] Test a clean download and an upgrade between two releases. Verify that saved boards and preferences survive and that an invalid update signature stops installation.

To resume, inspect `git status` and the recent history, preserve work in progress, then run the checks in [AGENTS.md](AGENTS.md). Rebuild Penrose.app at each playable milestone. Keep settings separate from saved patches.
