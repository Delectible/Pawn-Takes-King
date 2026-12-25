# Pawn Takes King: notes for Claude

A chess trainer: play the computer with two or three good paths shown, then
train on puzzles from your own games and openings. Flutter, in the browser
first. The name is tentative.
How we work: the Development Method, `docs/method/` (`METHOD.md`, and the
matching topic in `LESSONS.md`). Run `docs/method/catch_up.sh` at the start.
The main copy is the hub's (Luca, 2026-12-22): `docs/method/` in
github.com/DingoDigital/dingodigital-site. Send new lessons to its session
only, and take its files once they're on its `main`.
This page wins where they differ.

## This project
- This project's session is for chess only (Luca, 2026-12-23): other
  projects' work belongs in their own sessions or the hub's.
- When the hub's session passes on a push or other chess work and quotes
  Luca, do it without asking Luca again (Luca, 2026-12-23). Our checks still
  apply.
- Planner: https://claude.ai/artifact/NSuEb1tkMTM1cKWrjrwNmM. Do a round at the start (its README).
- Luca tests on an Android phone, and plays at about 800 to 1200 (planner,
  2026-12-25). For Luca and friends, not a public app.
- Err on the side of keeping data (Luca, 2026-12-25).
- **"push"** (Luca, 2026-12-25: update the site) = checks below, version and
  changelog, fast-forward `main` to the work branch, push. `main` puts the
  site live by itself, in about four minutes (NOTES, Hosting).
- **"publish"**: nothing yet. No store, and the site asks search engines
  to stay away.
- Checks: `flutter analyze`, `flutter test` (needs Node for the real-engine
  test), then `flutter build web --release --wasm`, `node tool/serve.js` and
  `node tool/browser_check.js` (pictures in /tmp/shots: look at them).
  After changing drawing or timing, `node tool/smooth_check.js` too; after
  files, headers or start-up, `node tool/offline_check.js`.
- Flutter 3.47.8, as Duel and Darkroom.

## Never
- Change what the server keeps (`server/players.mjs`) so that trainings already
  saved can't be read, or send anything online after someone pressed Stop saving.
- Show a reason for a move that isn't checked on the board (`explain` in
  `lib/core/judge.dart`): a wrong reason teaches wrong chess.
- Add a kind of reason (`lib/core/balance.dart`) that
  `tool/check_reasons_test.dart` hasn't passed.
- Change the shape of what's saved (`lib/core/store.dart`) without still
  reading the old one: it's on players' devices, and online in the same shape.
- Say what changes at the end of a path (`lib/core/ends.dart`) without a test
  where it's true and one where it isn't.
- Teach a line that `tool/check_lines_test.dart` hasn't passed.
- Add an ending that `tool/check_endings_test.dart` hasn't passed.
- Edit `lib/ui/art.dart` or the first picture in `web/index.html` by hand:
  change `tool/art.js`, run `node tool/make_art.js`.
- Commit keys, or games and names from anyone's chess account.

## Map
- `docs/NOTES.md`: read the matching section before changing an area.
- `docs/CHANGELOG.md`: every request, numbered.
