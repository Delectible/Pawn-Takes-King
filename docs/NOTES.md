# How it works, and why

## Where things are
| | |
|---|---|
| `lib/core/rules.dart` | `Pos`: one position, never changes. Wraps the `chess` package. |
| `lib/core/engine*.dart` | UCI over a `Transport`: a Worker in the browser, Node in tests. |
| `lib/core/judge.dart` | Winning chances, verdicts, choosing paths and saying why. |
| `lib/core/repertoire.dart` | The 16 openings taught: lines, ideas, plans, endings. |
| `lib/core/book.dart`, `puzzles.dart` | Opening names and replies; the puzzle pack. |
| `lib/core/store.dart` | Everything saved, and when things come back. |
| `lib/core/online.dart`, `wire*.dart`, `server/players.mjs` | The copy online, under your Chess.com name. |
| `lib/core/pgn.dart`, `bring.dart`, `net*.dart` | Games from elsewhere: reading, keeping, fetching. |
| `lib/core/files*.dart` | Saving a file and choosing one, in the browser. |
| `lib/features/play` | Home, setting up and playing (`Game` holds the logic, no widgets); `WhyPage`. |
| `lib/features/train` | Train tab, an opening's page, solving (`ExercisePage`). |
| `lib/features/games` | Past games, looking back at one, bringing them in (`BringPage`) and going over them (`LookThrough`). |
| `lib/core/climb.dart`, `endings.dart`, `lib/features/climb` | Your rating, the ranges and their plans, what your games show, endings to play out. |
| `lib/core/balance.dart`, `lib/ui/chance_bar.dart` | Why a position is good or bad, and the bar beside the board. |
| `lib/ui` | `look` colours, type, button; `paper` pieces, the pawn, the march, cut corners, the wipe; `scene` home's picture; `board`; `art` is generated. |
| `tool/art.js` | Every drawing. After a change: `node tool/make_art.js`. |

## The look: the small one wins
Cut paper: flat shapes, one hard shadow, corners cut on the diagonal a pawn
takes on. Red = act, and the pawn's steps; ink = text and the king; gold only
for crowns, wins and promotion. Night has its own colours, not day's darkened.
- **Drawings** live once, in `tool/art.js`. `tool/make_art.js` writes
  `lib/ui/art.dart`, the icons, `share.png`, and the first picture and
  theme-colors in `web/index.html`. Don't edit those by hand.
- **The first picture** sits between `<!-- FIRST-FRAME -->` marks (style in
  the head, `#ff` in the body), behind the app. dingodigital.app copies it for
  its way in, so keep the marks, `ff-pawn` and `ff-king`. Its sums mirror
  `HomeShape` in `scene.dart`: change both, or home jumps when the app starts.
- **Paths** differ by colour and by shape (circle, diamond, triangle). The
  colours were chosen by calculation to stay apart for colour-blind players.
- **The march** is the one picture of progress: solved puzzles move the pawn a
  square, six make a crown (`marchOf`); an opening's lines count in full once
  they've come back right three times (`rankOfOpening`).
- **Motion** never holds up a move, and is off when the device asks for less.
- Start-up, 2026-12-24, a slowed browser here, five runs each: the app's first
  frame after 1.42 s (0.1.1: 1.51 s), the first picture after 0.1 s.

## Which screen is which

`lib/ui/areas.dart`: each kind of thing (`Area`) has one colour and one piece,
on its card (`AreaCard`) and along the top of its screens (`areaBar`). Rules:
colour says the kind; a button never carries a tick, a choice does; an arrow at
the right means more behind it. The first picture (index.html) follows the
device's light or dark, not the choice in Settings: it's there before the app.

The board takes keys (arrows, Enter, Escape, a typed move) and names its squares
to screen readers (`_Spoken` in `board.dart`). Sounds are made in the browser
(`sound_web.dart`), no files; a browser allows them after the first tap.

## Faster frames (a trial, from Duel)

`web/frames.js`, off by default, in Settings (`FasterFrames`). Some browsers draw
a page inside another page at 60 frames a second on a 120 screen. Only a real
phone can tell if it helps. Checks: `tool/frames/{sim,nested,check}.js`.

## Smoothness
Measure with `tool/smooth_check.js` before and after changing how things are
drawn or when work runs. Read the counts first (draws a frame, frames at rest,
programs built late): they're the same on every device, the milliseconds
aren't. It turns the screen-reader layer on, which adds work a phone hasn't.
- **At rest nothing draws.** A test holds that. A held piece is the only thing
  that moves for as long as you like, and it has a layer of its own.
- **Pieces come from one picture** (`PieceSheet`), made once for each size.
  The browser works every path and clip out again on every frame.
- **`SwipeRoute`** draws one page at a time. Heavy work on a new page first
  waits for `SwipeRoute.done`.
- **`DrawAhead`** asks for each kind of drawing in the first frames. A new kind
  (a blur, a gradient, a clip) belongs in its list.
- **`readFen`** replaces the chess package's reader, which wrote the board out
  about 130 times for one position. Anything odd still goes to the package.
- **Inside the Dingo Digital app** drawing shares the main thread until that
  page is isolated: `--framed` measures that. Our page sends
  `Cross-Origin-Resource-Policy: same-site` so it can be (0.5.1; the hub's
  side comes once every app has it).
- **Chrome on Android** holds pages to 60 frames a second. Duel has a trial
  that gets 120 (its `web/frames.js`, off by default): not taken over yet.
- Not measured on a phone yet.

## Paths
On your turn Stockfish gives its six best lines in 0.9 s. `pickPaths` keeps
the best and up to two more that cost at most 9 points of winning chance,
favouring another piece or another aim, so you see different ideas and not
three versions of one. Fewer are shown when fewer are good.
`explain` writes the reason from facts on the board (what's captured,
attacked, guarded) and only says "winning" when the score backs it up.
An attack is named only when taking would be legal if it were your turn again
(`Pos.otherSide`): a pinned piece attacks nothing.
Opening a path numbers your next moves on the board; Watch it plays it out.
**Where it ends** (`lib/core/ends.dart`): a small board, and up to two facts from
comparing now and then. Only a calm position counts (nothing just taken, no
check, nothing taken next), within eight half moves. Every kind of fact has a
test where it's true and one where it isn't: add both with a new one. Names such
as "attack the king" stay out: they can't be checked. Hidden while a trap is
among the paths. Paths that end differently are favoured a little.

**Guess first** (`Help.guess`, `Game.tryMove`): the paths stay hidden until
you've moved. A path, or a move within 6 points of the best, is played at
once and counted as found. Anything else waits: the paths appear beside your
move, and you keep it or take one. Looking first (`reveal`) doesn't count.
New players start with it. Someone from before 0.3.0 who never chose keeps
Good paths.
**Play on from here** (`playOn`): a game with its own start (`from`, saved as
`f`). It names no opening, so it doesn't count as one you use, and a win
gives no crown beside the opponent.
**One of these is a trap** (`Help.trap`): two good paths and one natural move,
capture, check or attack that costs 12 to 60 points. Giving a piece straight
away doesn't count: it fools nobody. The wide look over every move is quick,
so its candidate is checked again by itself before it's shown. Scores and
plans are hidden then; the reason is still true. With no believable trap it
says so. Measured 2026-12-24: one in 38 of 66 positions from quick computer
games, and all 38 still cost 12 or more after a longer look.
**What do they want?** is their best move if you passed, shown only when it
mates or gains (`threatIn`). In check there is no passing, so it says that.
**Show me why** plays their answer to your mistake (`punishment`), kept in the
note as `r`. Notes from before 0.2.0 have none, and show no button.

## Verdicts and your puzzles
Winning chance uses Lichess's published curve. What a move cost: under 2
best, 6 good, 12 slip, 22 mistake, more a blunder. A game's moves that cost
12 or more become puzzles, unless you were lost anyway (under 20%) or more
than three moves were as good. Any move within 4 points of the best solves
it. Mistakes you take back count too (`Game.takenBack`), each once.
**They go on** (`MyPuzzle.on`, saved as `m`): in the background, `LookThrough`
follows a puzzle that's due within two days: their best answer, then yours if it
is 12 points better than any other, up to three of your moves. Null means not
looked at yet: it's a one-move puzzle until then.
They come back after 1, 3, 7, 16, 35, 90 days; a miss starts over.
Measured 2026-12-23 on 104 moves from quick computer games, against a look of
4 seconds: the verdict differed 21 times, and 17 times after a hurried move;
which moves become puzzles changed twice in either case. A depth 12 look at
one position took about 0.04 s in Node here, not in a phone's browser.

## Games from elsewhere
`readPgn` (`lib/core/pgn.dart`) reads what sites export: comments, clocks and
side lines are skipped. `bringIn` leaves out other variants, unfinished games,
those under ten half moves, and any with a move that can't be played. The other
player's name isn't kept, only the rating. A game's id comes from its time and
moves, so bringing it in twice adds nothing.
Chess.com: public pages, one month after another, never several at once.
The real site refuses this cloud session (403), so tests use made-up answers;
Luca's real import worked in the browser (2026-12-24). Lichess goes by file.
`LookThrough` goes over them, newest first: depth 12 on every position, then a
slower look only at what seems a mistake. `PlayPage` holds it while a game is
open (one engine, and stopping a search must only stop your own); a search cut
short is done again. Each finished game is saved, so closing loses one at most.
Measured 2026-12-24 in Node: 6 seconds a game, so 100 in about 10 minutes; a
phone is slower, how much isn't known. All 12 puzzles tried held up in a look
of 1.8 seconds. Ten of these puzzles come up a day.
With many games in, an opening shows under Yours from one game in 25.

New games: forum posts say minutes as a rule, sometimes over an hour, and a
moderator quotes the docs as promising no more than every 12 hours. `getText`
asks past the browser's own copy (`no-cache`), and `sync` overlaps by a day,
because games can be published out of order.

## Why this percentage
`ReviewPage` looks at the position shown (0.4 s, then 0.25 s for the other side
as if it could move), then at the next one. Where a note has a number, the bar
uses it: bar and words must agree. `lib/core/balance.dart` finds the words:
- `factsOf`: counted on the board. **Only kinds that go with better chances**
  in positions from real games: `flutter test tool/check_reasons_test.dart`
  (a minute). Measured 2026-12-24 with equal pieces, the side it speaks for was
  better in: slower development 70%, more room 66%, king stuck in the middle
  64%, lone pawn 63%, pieces around the king 62%, open file 57%; more material
  72%. **Left out because they didn't:** few pawns before the king 54%, both
  bishops 57% (mean 51.8), a passed pawn 56% (mean 51.7), a loose piece 43%.
- So the page says what each side has, not "because". With nothing to name it
  says so; when the next move mates or wins something, that comes first.
- `Insight.attack` and `defend` come from the engine's lines, never from a rule
  of thumb. "Threaten" only for a mate, a win or an attack. A wing is named
  when two of the next moves go there.

## Your climb
`sync` (`bring.dart`) fetches new games, then `/stats`. Games from before 0.4.0
don't know your rating: then all are asked for once more. The fields of `/stats`
are read from memory of the public docs and from forum examples, each one
optional: **not yet seen with a real account**. If it fails, the games' own
ratings draw the line. The page asks by itself when 3 hours have passed.
- One rating a day is kept (`Store.elo`), 500 at most. Ratings from a file are
  never mixed with Chess.com's.
- You move up on reaching a range, and down only 50 under it.
- **Which skill matters in which range is a rule of thumb**, not measured, and
  the app promises no speed. What your own games show goes first (`nextStep`),
  from 10 games looked through.
- `marksOf` says only what the board shows: phase, a mate missed, a piece left
  to be taken or not taken (net of the recapture).
- Endings: no paths, half a second a move at full strength. Asking for paths or
  taking back means it doesn't count. A draw counts after 20 moves held.
  A new one must pass `flutter test tool/check_endings_test.dart`.

## The computer
Beginner, Casual and Improver look at twelve moves shallowly and pick by chance
(`lib/core/human.dart`): better ones more often, how much more is `looseness`.
What a move costs counts less when the answer is hard to see (a knight jump, a
long diagonal, a quiet move, a move back), and their own hard moves are missed
more. They take back when taken from. Club and up use Stockfish's own `UCI_Elo`.
The first ten plies come from the openings list, common replies more often, so
games vary; practising an opening makes it play that opening's lines while it
can.
**Measured** (`tool/calibrate_test.dart`, quick games, engine against engine: it
shows the steps, not strength against people):
2026-12-25: up to 0.6 Improver beat Club 94% of the time in 53 games (6 of 6
with Club's full thinking time), so the list wasn't in order. Now Casual beats
Beginner 97% (169 games), Improver beats Casual 66% (25), Club beats Improver
about 65 to 70% with hurried moves and 5 of 5 with its full time, Strong club
beats Club 80% (43, hurried). Beginner and Casual are as strong as before.
Still uneven: Beginner to Casual is a very big step.

## Openings, middlegames, endings
"Your openings" = picked by you plus any you've played, most played first.
Puzzles carry their opening from Lichess's tags and are solved from the side
you play. Few endings carry one, so they're filled up with the types an
opening tends to give (`endThemes`): that link is a rule of thumb.
The ideas, plans and endings are written by Claude; the moves are checked
by Stockfish (none costs over 6 points), the words by nobody yet.

- **Endings** return on the days lines do (`endingIsDue`, under `end/<id>` in
  the same lists). Winning one early counts once.
- **Openings to endings** (`endingsFor`): by `endThemes`, a rule of thumb.
- **`leftLine`:** only yours to have left, after two moves each, and never when
  another line you're learning goes that way. The wording doesn't call your
  move bad: that's the engine's to say.
- **The trend** (`Weak.trendOf`): 20 games against 20, said only at two standard
  deviations of a count; most pairs of 20 say nothing, on purpose.
- **Lines check:** a move that seems to cost over 6% gets a second look at depth
  20; the first look alone flagged a sound main line (French, Tarrasch).

## Data (all bundled; only games you ask for are fetched)
- Puzzles: Lichess database, CC0. `tool/build_puzzles.py` (4,386 out of the
  first 900,000; popularity 88+, 500+ plays, rated 400 to 2300).
- Openings: lichess-org/chess-openings, CC0. `tool/build_book_test.dart`.
- Pieces: our own. Fonts: Gabarito, and Londrina Solid cut down and renamed
  Poster, as its licence asks (both OFL).
- Engine: Stockfish 19 lite, **GPL-3.0**, unmodified, in its own worker
  (`web/engine`). Read the planner's licence item before a store release.

## Saving
`shared_preferences` (the browser's local storage): `games`, `mine`
(puzzles), `current` (the game being played), `you`, and `brought` (up to 300 games
from elsewhere, with room of their own for 300 puzzles, ids starting `b`). Clearing
the site's data loses what's on the device. A list that can't be
read is kept as `<name>.bad` and the rest loads. Your move is saved the moment
it's on the board, before its verdict; a finished game stays in `current` until
it's recorded, so carrying on records it. A move closed before its verdict is
kept without one.
**One file** (Games, Keep your games): `Store.backup` and `restore`. Restoring
adds, never replaces; the same file twice changes nothing; a file that isn't
ours, or holds a move that can't be played, changes nothing.

## What's kept about someone, and who sees it

Everything is in the browser's localStorage, not locked: whoever uses that
browser can open it, and so can whoever has a saved file. With Saved online on,
a copy is on our server too (below). Leaves the device: the username, to api.chess.com, without cookies
or referrer. Google's CDN sends the drawing engine and a fallback font, so it
sees the visitor's address; Cloudflare hosts. `tool/headers.js` holds the rules
the browser enforces (Content-Security-Policy: a new outside host must be added
there or it's blocked). `forgetSite` and `eraseAll` in `store.dart`; a search
still running can't put back what was forgotten. Rivals' names aren't kept.

## Saved online
Luca, 2026-12-25: friends and family only for now, so convenience over locks:
typing a Chess.com name opens its training, with no proof. The app says so
where the name is typed. Before it's for everyone, prove the name (idea: a code
in the profile's Location, read from the public profile) or link by code, as Duel.
- **Server:** `server/players.mjs`, one Durable Object (`TRAININGS`, SQLite) in
  the site's Worker, at `/api/`; `tool/serve.js` runs the same code in memory.
  Kept: a hash of each device's key, the kind of device, when last seen, the
  name, and `Store.backup` packed with gzip. 6 MB a training, 2,000 trainings,
  20 devices each, 240 calls a minute from one address (kept in memory only).
- **App:** `lib/core/online.dart`. A device has a random key; the key opens a
  training, the name points to one. Saved 5 s after a change, 25 s apart at
  least, and when the page is hidden or shown. Each save names the version it
  started from: if there's a newer one, the two are joined with `restore`.
  Nothing changed here: the newer copy replaces it (`Store.take`), because
  joining would bring back what was deleted elsewhere.
- **Not shared:** the game going on, and how the board looks and sounds.
- **Another account:** this one is saved, then goes from the device. **Unlink:**
  the name, its ratings, games and their puzzles go, on every device; the
  training goes on without a name. **Stop:** the copy goes, devices keep theirs.
- Starts by itself as soon as there's a name, also one from before 0.8.0
  (Luca, 2026-12-25: people wouldn't find a button); that's said once, on home.
  Never after Stop saving online.
- The checks delete what they save, also on the live site.

## Without a connection, and on the home screen
`web/sw.js` keeps one whole version on the device; `tool/offline.js` fills in
its version (a hash of all files and headers) and list, run by `serve.js` and
`deploy.js`. Duel chose against this because a kept copy can be an old one. So:
- Each time the app opens, the site is asked for `build.json`. The same version:
  everything comes from the device (quicker, too). Newer: that page comes whole
  from the site, and the new version is stored behind it. No answer in 2.5 s:
  from the device. Never files of two versions in one page.
- A new version takes over only once the app is up (`web/offline.js`), and only
  if the site didn't change while it was being stored.
- The app's code and Google's drawing engine differ by browser: what the page
  really used is what's kept. Until then it isn't called ready.
- Every stored file is checked against its SHA-256 (`SUMS`), because right after
  an update the site can mix two versions.
- `/api` and Chess.com are never kept. Saving online catches up when the
  connection returns.
- To take it away for everyone: ship an `sw.js` that deletes the `ptk-` caches
  and unregisters. Just leaving it out would keep old copies alive.
- Checks: `node tool/offline_check.js` (half a minute). Seen in Chromium only;
  Safari and a real phone not yet.

**Home screen** (`ptk.way()`): Chrome, Edge and Samsung ask by themselves, so one
press; iPhone, iPad, Safari on a Mac and Firefox on Android get steps in words.
Nothing inside another app, inside dingodigital.app, or once it's added. The
words follow the browsers' menus as known in 2026-12, not tried on each device.
Apple gives the added app storage of its own: it starts empty, and typing the
Chess.com name brings the training. The steps say so.

## Hosting
**Live now** at https://chess.dingodigital.app, Luca's domain for new projects
(one subdomain each; also
pawn-takes-king.darkroomphotoapp.workers.dev). The first address,
chess.darkroomcamera.app, was taken off on 2026-12-25 (Luca). What a browser
saved there stays in that browser, out of reach until the address is put back. A new address drops a few
connections in its first hour (seen from cloud sessions only). It's a Cloudflare Worker, as
Tonight's, since 2026-12-22. Update it from any session with
`node tool/deploy.js` after a wasm build. The build's files are packed inside
the Worker, because a session can't upload them separately (the proxy replaces
the one-time upload token: 401, or 8000013 on Pages). A Worker holds 3 MB, so
since 0.6.0 the chess engine has its own, `pawn-takes-king-engine`, which has no
address: the site's Worker asks it. 1.9 and 1.1 MB used. The Worker's custom
domain makes its own DNS record. Headers are in `tool/headers.js`, not
`_headers`. Try both Workers here: `wrangler dev -c` with the two files in
`build/worker/`.

**Automatic updates** (since 2026-12-25): a push to `main` that changes more than
docs runs `.github/workflows/build.yml`: tests, build, `tool/deploy.js`. About
four minutes. The repo has the secrets `CLOUDFLARE_API_TOKEN` and
`CLOUDFLARE_ACCOUNT_ID`. Tests run there before any build: nothing in them may
need `build/web`. For about a minute afterwards the site answers with files of
both versions (seen 2026-12-25), so check it live after two minutes. The
old Pages project `pawn-takes-king` is unused.

A copy to try before the site is up: https://claude.ai/artifact/PB7AEv5WgyadMtrXVtkcvx
(built with `--no-web-resources-cdn`, the `<base>` tag taken out, the
symbols and unused renderers removed).
