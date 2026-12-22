# Penrose progress

Keep all source, commits and generated app local. The running copy may contain the user's current work. Do not quit it automatically. Use the isolated UI check in AGENTS.md.

- Local 0.6.0 includes all five families, optional Boards folder tree (⌘B), Recents, preferences, scroll cycling, inflation, P2/P3 conversion, forced moves, hole search, P3 decapods and PDF/SVG export.
- Older two-board JSON files open. Opening is undoable in the current session. Keep the existing app running until the user chooses to reopen.
- The extra families use undecorated vertex-star rules. The 12-fold boards color edge directions. See README for the limits of projection inflation.
- Checkpoint ready for user feedback. No remote or background jobs are required.

To resume, inspect `git status` and the recent history, preserve work in progress, then run the checks in [AGENTS.md](AGENTS.md). Rebuild Penrose.app at each playable milestone. Keep settings separate from saved patches.
