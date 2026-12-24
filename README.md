<p align="center"><img src="web/share.png" alt="Pawn Takes King" width="640"></p>

# Pawn Takes King

A chess trainer. Play the computer and see two or three good paths on every
move, with why they're good and where they lead. Bring in the games you've
played elsewhere. Your mistakes become puzzles, and the openings you use get their own lines, middlegames and
endings to train. A prototype; the name is tentative.

```bash
flutter pub get
flutter analyze && flutter test
flutter build web --release --wasm
node tool/serve.js   # http://localhost:8123
```

Needs Flutter 3.47.8, and Node for the engine test. How it works:
[docs/NOTES.md](docs/NOTES.md). What changed: [docs/CHANGELOG.md](docs/CHANGELOG.md).

## Made with
[Stockfish](https://stockfishchess.org) 19 through
[stockfish.js](https://github.com/nmrugg/stockfish.js) (GPL-3.0, `web/engine`) ·
puzzles and opening names from [Lichess](https://database.lichess.org) (CC0) ·
[Gabarito](https://fonts.google.com/specimen/Gabarito) and
[Londrina Solid](https://fonts.google.com/specimen/Londrina+Solid) (OFL) · Flutter
