# Change log

Every request, numbered. `[ ]` planned, `[~]` in progress, `[x]` done
(→ version, date), `[-]` dropped.

## 0.10.1 (found while checking 0.10.0 live, 2026-12-25)

- [x] **12.4 Never a copy of two versions mixed:** for about a minute after an
  update the site can answer with files of both. Each stored file is checked, and
  a start that fails tries again by itself. → 0.10.1 · 2026-12-25

## 0.10.0 (live 2026-12-25; requested 2026-12-25: "make it work without a connection… offer to add to home screen depending on the device")

- [x] **12.1 Works without a connection** after one visit: games, puzzles,
  openings, endings. With a connection it's always the newest version.
  → 0.10.0 · 2026-12-25
- [x] **12.2 On the home screen:** offered once on a later visit, then on Train
  and in Settings, with the right steps for each device. → 0.10.0 · 2026-12-25
- [x] **12.3 Automatic updates:** a push to `main` puts the site live, in about
  four minutes. → 2026-12-25

## 0.9.0 (requested 2026-12-25: "continue with the planner")

- [x] **11.1 Endings come back** after some days, like lines and puzzles, and
  tomorrow when one goes wrong. → 0.9.0 · 2026-12-25
- [x] **11.2 Each opening has its endings** to play out, on its own page.
  → 0.9.0 · 2026-12-25
- [x] **11.3 Better or worse?** Your last 20 games against the 20 before, said
  only when it's more than luck. → 0.9.0 · 2026-12-25
- [x] **11.4 Where you left your line**, in a look back, and what the line plays
  there. → 0.9.0 · 2026-12-25
- [x] **11.5 Twenty-two more lines**, 66 in all, for replies you meet often.
  → 0.9.0 · 2026-12-25

## 0.8.0 (requested 2026-12-25: "store it on the server and dish it back out based on their chess.com account"; "maximize convenience but allow breaking the association… easy and transparent about what's happening")

- [x] **10.1 Saved online under your Chess.com name:** type it on any device and
  your games, puzzles, ratings and progress are there. No password, and the app
  says so. What was on a device before is added. → 0.8.0 · 2026-12-25
- [x] **10.2 Several accounts:** Another account switches, each with its own
  training; Unlink takes a name off a training. → 0.8.0 · 2026-12-25
- [x] **10.3 Settings show what's going on:** when it was last saved, which
  devices have it open, and a way to stop and delete the copy. It starts by
  itself and says so. → 0.8.0 · 2026-12-25
- [x] **10.4 One address:** chess.dingodigital.app; chess.darkroomcamera.app is
  off. → 2026-12-25

## 0.7.0 (requested 2026-12-25: "go down the planner on features")

- [x] **9.1 Where each path ends up:** open a path for a small board of the
  position a few moves on, and up to two things that changed there.
  → 0.7.0 · 2026-12-25
- [x] **9.2 Your own puzzles go on** for up to three moves, while only one move
  will do. Old ones still open. → 0.7.0 · 2026-12-25
- [x] **9.3 Beginner, Casual and Improver err more like people:** they take
  back, and overlook long diagonals, quiet moves and knight jumps.
  → 0.7.0 · 2026-12-25
- [x] **9.4 The levels measured, and put in order:** Improver used to beat Club
  nearly every time; now each level is beaten by the next.
  → 0.7.0 · 2026-12-25

## 0.6.0 (requested 2026-12-25: "add the 120 frames a second trial from Duel"; "I want it to be very secure… simplify the buttons, text, and interactives… fewer taps away, and change the visual style for different things"; "add a basic settings screen")

- [x] **8.1 Faster frames, a trial from Duel:** off until you turn it on in
  Settings, for a page shown inside another. → 0.6.0 · 2026-12-25
- [x] **8.2 Settings**, one tap from Play, Train and Games: Chess.com, sounds,
  the board's colours, light or dark, what's kept about you, a file to keep.
  → 0.6.0 · 2026-12-25
- [x] **8.3 Safer:** the page may run only its own code and talk only to
  Chess.com and Google's file server; Disconnect forgets everything from
  Chess.com; Delete everything; the browser is asked to keep your games.
  → 0.6.0 · 2026-12-25
- [x] **8.4 Every kind of thing has its colour and piece**, on its card and
  along the top of its screens. → 0.6.0 · 2026-12-25
- [x] **8.5 Fewer taps, plainer buttons:** Today's training in one tap (your
  mistakes, opening lines, then puzzles), each kind started from its card, "Show
  paths" shows them, choices carry a tick and buttons don't.
  → 0.6.0 · 2026-12-25
- [x] **8.6 Sounds** for a move, a capture, check and the end.
  → 0.6.0 · 2026-12-25
- [x] **8.7 Three boards:** Coral, Sand, Sea. → 0.6.0 · 2026-12-25
- [x] **8.8 Play by keyboard** (arrows and Enter, or type Nf3) **and by screen
  reader.** → 0.6.0 · 2026-12-25

## 0.5.1 (requested 2026-12-25: "getting some light stuttering, the red swipe animation kinda cuts midway… I also mean low framerate stuttering, like constantly", live 2026-12-25)

- [x] **7.1 The red swipe doesn't skip.** Red covers the page, the pages swap
  behind it, and it waits there until the new one is painted. Heavy work starts
  after it. (Advice from Duel and the hub.) → 0.5.1 · 2026-12-25
- [x] **7.2 The board draws in about 15 graphics calls a frame, not 65**, and a
  dragged piece moves without the board being built again.
  → 0.5.1 · 2026-12-25
- [x] **7.3 Shorter pauses after a move:** positions are read directly, not the
  chess package's long way round. → 0.5.1 · 2026-12-25
- [x] **7.4 Got ready beforehand:** the pieces, every kind of drawing, the
  opening names and the puzzles. → 0.5.1 · 2026-12-25
- [x] **7.5 Looking through your games rests half the time**, so the phone
  stays cool; it takes about twice as long. → 0.5.1 · 2026-12-25
- [x] **7.6 A piece you pick up hovers** ("slowly show a hover animation,
  slight shadow below, gentle raising and lowering"). → 0.5.1 · 2026-12-25
- [x] **7.7 A check of what's drawn**, `tool/smooth_check.js`.
  → 0.5.1 · 2026-12-25
- [x] **7.8 Ready for a drawing thread inside the Dingo Digital app** (one more
  header; asked for by the hub, agreed with Luca there). → 0.5.1 · 2026-12-25

## 0.5.0 (requested 2026-12-24, from a user: "Id love to the bar that most platforms use… an explanation of why we are at a certain percentage… where I should attack or defend", live 2026-12-25)

- [x] **6.1 The bar beside the board** in a look back, with the percentage, on
  every move. → 0.5.0 · 2026-12-25
- [x] **6.2 Why it's that number:** what each side has, in plain sentences; tap
  one to see it on the board. → 0.5.0 · 2026-12-25
- [x] **6.3 Where to attack and defend**, drawn on the board.
  → 0.5.0 · 2026-12-25
- [x] **6.4 New Chess.com games sooner** ("seems like it takes a while"): never
  the browser's old copy, and games published late aren't missed.
  → 0.5.0 · 2026-12-25

## 0.4.0 (requested 2026-12-24: "grab ELO and other info from the chess.com account… make a elo tracker… make a curriculum that's focused on their elo range", live 2026-12-24)

- [x] **5.1 Your climb:** your Chess.com rating over time, rapid or blitz, with
  the next range as the line to reach, your best and your record. Asks again
  by itself, and fetches only new games. → 0.4.0 · 2026-12-24
- [x] **5.2 A plan for your range**, nine ranges from under 600 to 2000 and up:
  puzzles by kind, your own mistakes, openings, endings, clean games.
  → 0.4.0 · 2026-12-24
- [x] **5.3 What your games show:** pieces left to be taken, mates and pieces
  missed, losses on time, your hardest opening. It picks the next step and
  says why. → 0.4.0 · 2026-12-24
- [x] **5.4 Ten endings to play out** against best defence. → 0.4.0 · 2026-12-24
- [x] **5.5 Without Chess.com**, say how strong you are and get the same plan.
  → 0.4.0 · 2026-12-24

## 0.3.0 (requested 2026-12-24 with "go with the planner", live 2026-12-24)

- [x] **4.1 Bring in the games you've already played**, from a file any chess
  site exports, pasted, or by Chess.com username. → 0.3.0 · 2026-12-24
- [x] **4.2 Your openings from those games**, with how often you play and win
  them. → 0.3.0 · 2026-12-24
- [x] **4.3 Your old mistakes become puzzles**: the engine goes through the
  games by itself, waits while you play, and goes on where it stopped.
  → 0.3.0 · 2026-12-24
- [x] **4.4 Guess first**: make your move, then see if it was a good one. New
  players start with it; your own choice is kept. → 0.3.0 · 2026-12-24
- [x] **4.5 Play on from here**, after a puzzle, at the end of a line and
  anywhere in a past game. → 0.3.0 · 2026-12-24
- [x] **4.6 Three ways in** on a first visit: play, bring my games, pick
  openings. → 0.3.0 · 2026-12-24

## 0.2.0 (requested 2026-12-24, live 2026-12-24)

- [x] **3.1 A whole new look: the small one wins.** Our own cut-paper pieces,
  big poster type, day and night, and home as a scene where the pawn topples
  the king. → 0.2.0 · 2026-12-24
- [x] **3.2 Motion:** pieces lift, slide and land; a taken piece is knocked
  over; paths draw themselves; mate topples the king; pages wipe on the
  diagonal. Off when your device asks for less. → 0.2.0 · 2026-12-24
- [x] **3.3 The pawn guides you** and marches a square with every puzzle, six
  to a crown; openings have their own march. → 0.2.0 · 2026-12-24
- [x] **3.4 One tap to a board**, opponents as pieces, and your crowns beside
  the ones you've beaten. → 0.2.0 · 2026-12-24
- [x] **3.5 Show me why** a move was bad, played out on the board.
  → 0.2.0 · 2026-12-24
- [x] **3.6 What do they want?** → 0.2.0 · 2026-12-24
- [x] **3.7 One of these is a trap**, a way to play. → 0.2.0 · 2026-12-24
- [x] **3.8 Save everything to a file** and load it anywhere.
  → 0.2.0 · 2026-12-24
- [x] **3.9 A mistake you take back still becomes a puzzle.**
  → 0.2.0 · 2026-12-24
- [x] **3.10 Play again keeps the opening** you're practising.
  → 0.2.0 · 2026-12-24
- [x] **3.11 A first picture** that dingodigital.app can open into.
  → 0.2.0 · 2026-12-24

## 0.1.1 (requested 2026-12-23)

- [x] **2.1 Closing the app right after a move keeps the move**, and a game won
  with that move. → 0.1.1 · 2026-12-23
- [x] **2.2 A path says "Attacks" only when the piece could really be taken**:
  not when the attacker is pinned to its king. → 0.1.1 · 2026-12-23

## 0.1.0 (requested 2026-12-22)

- [x] **1.1 Set up** with the Development Method, taken from Darkroom.
  → 0.1.0 · 2026-12-22
- [x] **1.2 Play the computer**, seven levels, with a different opening most
  games. → 0.1.0 · 2026-12-22
- [x] **1.3 Paths:** two or three good ways forward on each move, with why,
  the next moves on the board, and a way to watch or hide them.
  → 0.1.0 · 2026-12-22
- [x] **1.4 Puzzles from your own games**, coming back until they stick.
  → 0.1.0 · 2026-12-22
- [x] **1.5 Openings, middlegames and endings** for the openings you use:
  16 openings, 44 lines, 4,386 puzzles. → 0.1.0 · 2026-12-22
- [x] **1.6 Hosted on the Darkroom domain** as a test: a Worker at
  https://chess.darkroomcamera.app, the way Tonight does it
  (`tool/deploy.js`). Deploys by CI, as Duel's, wait on two repo secrets.
  → 2026-12-22
- [x] **1.8 Moved to dingodigital.app**: https://chess.dingodigital.app is the
  main address; the old one still works. → 2026-12-22
- [x] **1.7 Planner** filled with issues, questions and ideas (link in
  CLAUDE.md). → 2026-12-22
