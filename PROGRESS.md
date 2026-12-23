# Penrose progress

Keep all source, commits and generated app local. The running copy may contain the user's current work. Do not quit it automatically. Use the isolated UI check in AGENTS.md.

- Local 0.6.1 includes all five boards, the optional folder tree (⌘B), preferences, scroll cycling, inflation, P2/P3 conversion, forced moves, hole search, P3 decapods and PDF/SVG export.
- A toggles lines. The Ammann–Beenker and Socolar boards now default to the refined Boyle–Steinhardt A1 decoration. Their Markings menus retain the earlier overlays. The Stampfli square–triangle board retains edge colors.
- A1 phases are fitted per connected component. The overlay can change with context and has no effect on the local vertex-star checks.
- Backward-compatible JSON. Leave the running version open for the user to save and reopen.

To resume, inspect `git status` and the recent history, preserve work in progress, then run the checks in [AGENTS.md](AGENTS.md). Rebuild Penrose.app at each playable milestone. Keep settings separate from saved patches.
