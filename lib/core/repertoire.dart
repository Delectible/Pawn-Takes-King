import 'rules.dart';

/// One line to learn, from the start position.
class Drill {
  const Drill(this.name, this.san, this.idea);
  final String name, san, idea;
  List<String> get moves => uciLine(san);
}

/// An opening you can train: lines, the middlegame it leads to, its endings.
class Opening {
  const Opening(
    this.id,
    this.name, {
    required this.white,
    required this.group,
    required this.families,
    required this.drills,
    required this.plan,
    required this.ending,
    this.endThemes = const ['rookEndgame', 'pawnEndgame'],
  });
  final String id, name, group, plan, ending;

  /// The side you play it from.
  final bool white;

  /// Names it goes by in the openings list; puzzles use them with `_`.
  final List<String> families;
  final List<Drill> drills;
  final List<String> endThemes;

  bool covers(String openingName) => families.any(openingName.startsWith);
}

const groups = ['With White', 'Black against 1. e4', 'Black against 1. d4'];

/// Every trained side's move is checked with Stockfish
/// (tool/check_lines_test.dart).
const openings = [
  Opening(
    'italian', 'Italian Game', white: true, group: 'With White', families: ['Italian Game'],
    drills: [
      Drill('Quiet Italian', 'e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d3 d6 O-O O-O Re1 a6 Bb3 Ba7 h3',
          'c3 and d3 build slowly. Castle, tuck the bishop on b3, and only then push d4.'),
      Drill('Two Knights', 'e4 e5 Nf3 Nc6 Bc4 Nf6 d3 Be7 O-O O-O Re1 d6 c3',
          'd3 guards e4, so you can castle without worrying about ...Nxe4.'),
      Drill('Early centre', 'e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 cxd4 Bb4+ Bd2 Bxd2+ Nbxd2 d5 exd5 Nxd5 Qb3',
          'You get open lines and quick development; Black gets a pawn of yours to aim at on d4.'),
      Drill('Against ...Be7', 'e4 e5 Nf3 Nc6 Bc4 Be7 d4 d6 O-O Nf6 Nc3 O-O h3',
          'Black develops quietly, so take the centre with d4 at once. h3 keeps the bishop off g4.'),
    ],
    plan: 'Aim for d4 at the right moment. The bishop on b3 looks at f7, a knight often goes d2, f1, g3, and the rook on e1 backs up the centre.',
    ending: 'Centre pawns often come off, leaving rooks on the open d- and e-files with even pawns: active rooks matter most.',
  ),
  Opening(
    'ruy', 'Ruy Lopez', white: true, group: 'With White', families: ['Ruy Lopez'],
    drills: [
      Drill('Closed', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O h3',
          'h3 stops ...Bg4 before you play d4.'),
      Drill('Berlin, the calm way', 'e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Nxe4 Re1 Nd6 Nxe5 Be7 Bf1 Nxe5 Rxe5 O-O d4',
          'You win the pawn back at once and keep a simple, slightly easier game.'),
      Drill('Steinitz', 'e4 e5 Nf3 Nc6 Bb5 d6 d4 Bd7 Nc3 Nf6 O-O',
          'Black is solid but cramped. Take the centre and develop.'),
      Drill('Classical', 'e4 e5 Nf3 Nc6 Bb5 Bc5 c3 Nf6 d4 exd4 e5 Nd5 O-O O-O cxd4 Bb6',
          'c3 and d4 hit the bishop, and e5 chases the knight: you get the whole centre.'),
    ],
    plan: 'Keep the tension in the centre. Play d4, then bring the b1-knight round to g3 for play against the king.',
    ending: 'When Black’s queenside pawns are doubled, trading pieces helps you: your extra kingside pawn can become a passed pawn.',
    endThemes: ['pawnEndgame', 'rookEndgame'],
  ),
  Opening(
    'scotch', 'Scotch Game', white: true, group: 'With White', families: ['Scotch Game'],
    drills: [
      Drill('Classical', 'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Bc5 Be3 Qf6 c3 Nge7 Bc4',
          'c3 holds d4, and the bishop on c4 looks at f7.'),
      Drill('Mieses', 'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 Nxc6 bxc6 e5 Qe7 Qe2 Nd5 c4',
          'You chase the knight and take space. Know the queen moves: both sides need them.'),
      Drill('Early ...Qh4', 'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Qh4 Nc3 Bb4 Be2 Qxe4 Nb5',
          'Let the e-pawn go. Nb5 hits c7 while Black’s king is still in the middle.'),
    ],
    plan: 'The centre opens early, so speed counts. Develop with threats and use the half-open d-file.',
    ending: 'Black often has split queenside pawns after bxc6. In a rook ending those are your targets.',
  ),
  Opening(
    'vienna', 'Vienna Game', white: true, group: 'With White', families: ['Vienna Game'],
    drills: [
      Drill('Vienna Gambit', 'e4 e5 Nc3 Nf6 f4 d5 fxe5 Nxe4 Nf3 Be7 d4 O-O Bd3',
          '...d5 is Black’s best answer. Develop calmly and challenge the knight on e4.'),
      Drill('Gambit accepted', 'e4 e5 Nc3 Nf6 f4 exf4 e5 Ng8 Nf3 d6 d4',
          'Taking on f4 lets you kick the knight all the way home.'),
      Drill('Against ...Nc6', 'e4 e5 Nc3 Nc6 Bc4 Nf6 d3 Na5 Nge2 Nxc4 dxc4',
          'Black spends three moves to take the bishop. You have easy development and a firm grip on d5.'),
    ],
    plan: 'The open f-file points at f7. Castle short, put a bishop on d3 and look for play against the king.',
    ending: 'Your e5-pawn often survives. In endings it cramps Black, but it needs guarding.',
  ),
  Opening(
    'qg', 'Queen’s Gambit', white: true, group: 'With White',
    families: ['Queen\'s Gambit', 'Slav Defense', 'Semi-Slav Defense'],
    drills: [
      Drill('Declined', 'd4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 h6 Bh4',
          'The pin adds pressure on d5. Keep the bishop: it stays annoying on h4.'),
      Drill('Exchange', 'd4 d5 c4 e6 Nc3 Nf6 cxd5 exd5 Bg5 Be7 e3 c6 Bd3',
          'Now you have a clear plan: push b4-b5 and leave Black with a weak c-pawn.'),
      Drill('Accepted', 'd4 d5 c4 dxc4 e3 Nf6 Bxc4 e6 Nf3 c5 O-O a6',
          'No hurry to win the pawn back: e3 and Bxc4 does it with development.'),
      Drill('Against the Slav', 'd4 d5 c4 c6 Nf3 Nf6 Nc3 dxc4 a4 Bf5 e3 e6 Bxc4',
          'a4 stops ...b5, so the pawn on c4 falls.'),
      Drill('Against ...e5 (Albin)', 'd4 d5 c4 e5 dxe5 d4 Nf3 Nc6 g3 Bg4 Bg2 Qd7 O-O',
          'Keep the extra pawn, but don’t play e3 early: the pawn on d4 is stronger than it looks.'),
    ],
    plan: 'Pressure on d5 and the c-file. In the Exchange, push the b-pawn (the minority attack); otherwise prepare e4.',
    ending: 'The minority attack leaves Black a weak pawn on c6. Rook endings against one weak pawn are the skill to train.',
    endThemes: ['rookEndgame'],
  ),
  Opening(
    'london', 'London System', white: true, group: 'With White',
    families: [
      'London System', 'Indian Defense: London System', 'Indian Defense: Accelerated London System',
      'Queen\'s Pawn Game: Accelerated London System', 'Queen\'s Pawn Game: London System',
    ],
    drills: [
      Drill('Main set-up', 'd4 d5 Bf4 Nf6 e3 c5 c3 Nc6 Nd2 e6 Ngf3 Bd6 Bg3 O-O Bd3',
          'Bg3 keeps the tension: if Black trades, your h-file opens.'),
      Drill('Early ...Qb6', 'd4 d5 Bf4 Nf6 e3 c5 c3 Nc6 Nd2 Qb6 Qb3 c4 Qc2',
          'Meet ...Qb6 with Qb3. After ...c4 step back and prepare e4.'),
      Drill('Against ...g6', 'd4 Nf6 Bf4 g6 Nf3 Bg7 e3 O-O Be2 d6 h3',
          'h3 gives the bishop a home on h2 when Black plays ...Nh5.'),
      Drill('Against ...Bf5', 'd4 d5 Bf4 Bf5 e3 e6 c4 Nf6 Nc3 c6 Qb3',
          'With the bishop gone from c8, b7 is loose: c4 and Qb3 aim at it.'),
    ],
    plan: 'A knight on e5, the bishop on d3, and pieces swing to the kingside. If that’s stopped, break with e4.',
    ending: 'Solid pawns and few weaknesses. Endings are often even: king activity and pawn races decide them.',
    endThemes: ['pawnEndgame', 'rookEndgame'],
  ),
  Opening(
    'english', 'English Opening', white: true, group: 'With White', families: ['English Opening'],
    drills: [
      Drill('Reversed Sicilian', 'c4 e5 Nc3 Nf6 Nf3 Nc6 g3 d5 cxd5 Nxd5 Bg2 Nb6 O-O Be7 d3',
          'A Sicilian with an extra move for you. The g2-bishop rules the long diagonal.'),
      Drill('Symmetrical', 'c4 c5 Nf3 Nf6 Nc3 Nc6 g3 g6 Bg2 Bg7 O-O',
          'Develop first; choose between d4 and a queenside push later.'),
      Drill('Against ...e6', 'c4 Nf6 Nc3 e6 e4 d5 e5 d4 exf6 dxc3 bxc3 Qxf6 d4',
          'Both sides take a knight. In the end you have the bigger centre.'),
    ],
    plan: 'Play on the queenside with b4 and the c-file while the g2-bishop helps from afar.',
    ending: 'The c-file often leads to rook trades and a queenside pawn majority to push.',
  ),
  Opening(
    'open', 'Open Game (1...e5)', white: false, group: 'Black against 1. e4',
    families: ['Italian Game', 'Ruy Lopez', 'Scotch Game', 'Vienna Game', 'Four Knights Game', 'King\'s Gambit', 'King\'s Pawn Game', 'King\'s Knight Opening', 'Bishop\'s Opening', 'Ponziani Opening', 'Center Game', 'Petrov\'s Defense', 'Philidor Defense'],
    drills: [
      Drill('Against the Italian', 'e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d3 d6 O-O a6',
          '...a6 gives the bishop a safe square on a7.'),
      Drill('Against Ng5', 'e4 e5 Nf3 Nc6 Bc4 Nf6 Ng5 d5 exd5 Na5 Bb5+ c6 dxc6 bxc6 Be2 h6 Nf3 e4',
          'Never take on d5 with the knight here. ...Na5 gives a pawn for fast, active play.'),
      Drill('Against the Ruy Lopez', 'e4 e5 Nf3 Nc6 Bb5 a6 Ba4 Nf6 O-O Be7 Re1 b5 Bb3 d6 c3 O-O',
          'Once Re1 guards e4, ...b5 and ...d6 protect your own e5.'),
      Drill('Against the Scotch', 'e4 e5 Nf3 Nc6 d4 exd4 Nxd4 Nf6 Nxc6 bxc6 e5 Qe7 Qe2 Nd5',
          '...Qe7 pins the e5-pawn, so the knight gets to d5.'),
      Drill('Against the early queen', 'e4 e5 Qh5 Nc6 Bc4 g6 Qf3 Nf6 Ne2 Bg7',
          'Guard e5 first, then ...g6 stops the mate on f7 and gains time on the queen.'),
      Drill('Against the King’s Gambit', 'e4 e5 f4 exf4 Nf3 d5 exd5 Nf6 Bc4 Nxd5 O-O Be7',
          'Take the pawn, then give it back with ...d5 to get your pieces out and castle.'),
      Drill('Against the Vienna', 'e4 e5 Nc3 Nf6 f4 d5 fxe5 Nxe4 Nf3 Be7 d4 O-O',
          'Meet f4 with ...d5 in the centre, not by taking on f4.'),
      Drill('Against the Four Knights', 'e4 e5 Nf3 Nc6 Nc3 Nf6 Bb5 Bb4 O-O O-O d3 d6',
          'Copying is fine here: same pin, same castling, solid centre.'),
    ],
    plan: 'Hold e5, finish development, then free yourself with ...d5 when it works.',
    ending: 'Open e- and d-files trade the rooks early. Even pawn endings come up a lot: count tempi.',
    endThemes: ['pawnEndgame', 'rookEndgame'],
  ),
  Opening(
    'sicilian', 'Sicilian Defence', white: false, group: 'Black against 1. e4', families: ['Sicilian Defense'],
    drills: [
      Drill('Najdorf', 'e4 c5 Nf3 d6 d4 cxd4 Nxd4 Nf6 Nc3 a6 Be3 e5 Nb3 Be6 f3 Be7',
          '...a6 keeps pieces off b5, then ...e5 claims the centre.'),
      Drill('Against c3 (Alapin)', 'e4 c5 c3 d5 exd5 Qxd5 d4 Nf6 Nf3 e6 Bd3 Nc6',
          'With c3 taken, White’s knight can’t chase your queen from there.'),
      Drill('Against the Closed', 'e4 c5 Nc3 Nc6 g3 g6 Bg2 Bg7 d3 d6',
          'Mirror the bishop and prepare ...b5 on the queenside.'),
      Drill('Against the Smith-Morra', 'e4 c5 d4 cxd4 c3 dxc3 Nxc3 Nc6 Nf3 d6 Bc4 e6',
          'You’re a pawn up: ...d6 and ...e6 blunt the c4-bishop while you catch up.'),
      Drill('Against Bb5+', 'e4 c5 Nf3 d6 Bb5+ Bd7 Bxd7+ Qxd7 O-O Nf6 Re1 Nc6',
          'Trade the bishops and develop quickly. Your centre pawns are the long-term plus.'),
      Drill('Against an early Bc4', 'e4 c5 Bc4 e6 Nf3 d5 exd5 exd5 Bb5+ Nc6 O-O Nf6',
          '...e6 and ...d5 hit the bishop and win you time in the centre.'),
    ],
    plan: 'The c-file is yours. Put a rook on it, push ...b5, and watch your king if White castles long.',
    ending: 'You usually have two centre pawns to White’s one. If the attack is survived, that helps in the ending.',
    endThemes: ['rookEndgame'],
  ),
  Opening(
    'french', 'French Defence', white: false, group: 'Black against 1. e4', families: ['French Defense'],
    drills: [
      Drill('Advance', 'e4 e6 d4 d5 e5 c5 c3 Nc6 Nf3 Qb6 a3 Nh6 b4 cxd4 cxd4 Nf5',
          'Everything aims at d4: c-pawn, knight, queen, then the knight on f5.'),
      Drill('Classical', 'e4 e6 d4 d5 Nc3 Nf6 Bg5 Be7 e5 Nfd7 Bxe7 Qxe7 f4 O-O Nf3 c5',
          'Trade the dark-squared bishop and hit the centre with ...c5.'),
      Drill('Tarrasch', 'e4 e6 d4 d5 Nd2 Nf6 e5 Nfd7 Bd3 c5 c3 Nc6 Ne2 cxd4 cxd4 f6',
          'Chip at the chain from both ends: ...c5 at the base, ...f6 at the head.'),
      Drill('Exchange', 'e4 e6 d4 d5 exd5 exd5 Nf3 Nf6 Bd3 Bd6 O-O O-O',
          'Your problem bishop is free now. Develop naturally.'),
      Drill('Against d3', 'e4 e6 d3 d5 Nd2 Nf6 Ngf3 c5 g3 Nc6 Bg2 Be7 O-O O-O',
          'White castles and prepares e5. Take space on the queenside with ...b5 next.'),
    ],
    plan: 'Break the centre with ...c5 and ...f6, and find work or a trade for the c8-bishop.',
    ending: 'The bishop behind your pawns on light squares can be bad: trade it, or keep knights instead.',
    endThemes: ['bishopEndgame', 'knightEndgame', 'pawnEndgame'],
  ),
  Opening(
    'caro', 'Caro-Kann Defence', white: false, group: 'Black against 1. e4', families: ['Caro-Kann Defense'],
    drills: [
      Drill('Advance', 'e4 c6 d4 d5 e5 Bf5 Nf3 e6 Be2 c5 Be3 cxd4 Nxd4 Ne7',
          'Bishop out first, then ...e6 and ...c5.'),
      Drill('Classical', 'e4 c6 d4 d5 Nc3 dxe4 Nxe4 Bf5 Ng3 Bg6 h4 h6 Nf3 Nd7 h5 Bh7 Bd3 Bxd3 Qxd3 e6',
          '...h6 makes a home for the bishop. You end up solid with nothing to attack.'),
      Drill('Exchange', 'e4 c6 d4 d5 exd5 cxd5 Bd3 Nc6 c3 Nf6 Bf4 Bg4 Qb3 Qd7',
          '...Bg4 gets the bishop out, and ...Qd7 covers b7.'),
      Drill('Two Knights', 'e4 c6 Nc3 d5 Nf3 Bg4 h3 Bxf3 Qxf3 e6 d4 Nf6',
          'Give the bishop for the knight. Your pawns stay solid and have no weak spots.'),
      Drill('Against c4 (Panov)', 'e4 c6 d4 d5 exd5 cxd5 c4 Nf6 Nc3 e6 Nf3 Bb4',
          'White often ends up with a lone pawn on d4: something to aim at.'),
    ],
    plan: 'Solid first. Develop, castle, then play ...c5 to hit the centre.',
    ending: 'Few weaknesses and a healthy pawn structure make endings welcome. White’s h-pawn can become a target.',
    endThemes: ['pawnEndgame', 'rookEndgame'],
  ),
  Opening(
    'scandi', 'Scandinavian Defence', white: false, group: 'Black against 1. e4', families: ['Scandinavian Defense'],
    drills: [
      Drill('Main line', 'e4 d5 exd5 Qxd5 Nc3 Qa5 d4 Nf6 Nf3 c6 Bc4 Bf5 Bd2 e6',
          '...c6 gives the queen a way back, and the bishop gets out before ...e6.'),
      Drill('Without Nc3', 'e4 d5 exd5 Qxd5 Nf3 Bg4 Be2 Nc6 d4 O-O-O',
          'Nobody chases the queen, so she stays in the middle and you castle long, against d4.'),
      Drill('When they push e5', 'e4 d5 e5 Bf5 d4 e6 Nf3 c5 c3 Nc6',
          'A French with your problem bishop already outside the pawns.'),
    ],
    plan: 'A Caro-Kann shape: solid pawns on c6 and e6, pieces out, castle, then ...c5.',
    ending: 'Your pawns have no holes. Trade pieces when White’s d-pawn is left alone.',
  ),
  Opening(
    'qgd', 'Queen’s Gambit Declined', white: false, group: 'Black against 1. d4',
    families: ['Queen\'s Gambit Declined', 'Queen\'s Pawn Game'],
    drills: [
      Drill('Main line', 'd4 d5 c4 e6 Nc3 Nf6 Bg5 Be7 e3 O-O Nf3 h6 Bh4 b6',
          '...b6 lets the c8-bishop out on b7.'),
      Drill('Exchange', 'd4 d5 c4 e6 Nc3 Nf6 cxd5 exd5 Bg5 Be7 e3 O-O Bd3 Nbd7',
          'Castle and develop; ...Re8 and ...Nf8 come next.'),
      Drill('Against the London', 'd4 d5 Bf4 Nf6 e3 c5 c3 Nc6 Nd2 e6 Ngf3 Bd6',
          'Offer to trade White’s best bishop.'),
      Drill('Against g3 (Catalan)', 'd4 d5 c4 e6 Nf3 Nf6 g3 Be7 Bg2 O-O O-O dxc4 Qc2 a6',
          'Take on c4 once you’ve castled. ...a6 gets ready for ...b5.'),
    ],
    plan: 'Free yourself with ...c5 or by trading knights on e4. Kingside play is fair when White pushes on the queenside.',
    ending: 'You may have to guard a weak c-pawn. Active rooks beat passive guarding.',
    endThemes: ['rookEndgame'],
  ),
  Opening(
    'slav', 'Slav Defence', white: false, group: 'Black against 1. d4', families: ['Slav Defense', 'Semi-Slav Defense'],
    drills: [
      Drill('Main line', 'd4 d5 c4 c6 Nf3 Nf6 Nc3 dxc4 a4 Bf5 e3 e6 Bxc4 Bb4',
          'Take on c4 at the right moment and get the bishop outside the pawns.'),
      Drill('Exchange', 'd4 d5 c4 c6 cxd5 cxd5 Nc3 Nf6 Nf3 Nc6 Bf4 Bf5',
          'Copying White is fine for a while.'),
      Drill('Quiet with e3', 'd4 d5 c4 c6 Nf3 Nf6 e3 Bf5 Nc3 e6 Nh4 Bg6 Nxg6 hxg6',
          'Bishop out before ...e6. If they trade it, you get the open h-file.'),
    ],
    plan: 'Your light bishop is outside the chain, unlike in the Queen’s Gambit Declined. Break with ...c5 or ...e5.',
    ending: 'The a-pawn White pushed leaves b4 weak: a knight or bishop there is a lasting plus.',
  ),
  Opening(
    'kid', 'King’s Indian Defence', white: false, group: 'Black against 1. d4', families: ['King\'s Indian Defense', 'London System'],
    drills: [
      Drill('Classical', 'd4 Nf6 c4 g6 Nc3 Bg7 e4 d6 Nf3 O-O Be2 e5 O-O Nc6 d5 Ne7',
          'The centre is shut: White plays on the queenside, you play ...f5 against the king.'),
      Drill('Against the London', 'd4 Nf6 Bf4 g6 e3 Bg7 Nf3 O-O Be2 d6',
          'Set up as usual, then hit back with ...c5 or prepare ...e5.'),
      Drill('Against g3', 'd4 Nf6 c4 g6 Nf3 Bg7 g3 O-O Bg2 d6 O-O Nc6 Nc3 a6',
          'Against the quiet set-up, look to the queenside: ...Rb8 and ...b5 come next.'),
    ],
    plan: 'With the centre locked, push ...f5, then ...f4 and ...g5 towards White’s king.',
    ending: 'The g7-bishop can get stuck behind your own pawns. Free it before trading down.',
    endThemes: ['bishopEndgame', 'rookEndgame'],
  ),
  Opening(
    'nimzo', 'Nimzo-Indian Defence', white: false, group: 'Black against 1. d4', families: ['Nimzo-Indian Defense'],
    drills: [
      Drill('With e3', 'd4 Nf6 c4 e6 Nc3 Bb4 e3 O-O Bd3 d5 Nf3 c5 O-O Nc6',
          'Pin the knight, castle, then strike with ...d5 and ...c5.'),
      Drill('With Qc2', 'd4 Nf6 c4 e6 Nc3 Bb4 Qc2 O-O a3 Bxc3+ Qxc3 d5',
          'You gave a bishop for a lead in development. Use it at once with ...d5.'),
      Drill('With a3', 'd4 Nf6 c4 e6 Nc3 Bb4 a3 Bxc3+ bxc3 c5 e3 O-O Bd3 Nc6',
          'White gets two bishops and doubled pawns. The pawn on c4 is your target.'),
    ],
    plan: 'If White’s c-pawns are doubled, block them and attack c4 with ...b6, ...Ba6 and ...Na5.',
    ending: 'Doubled c-pawns are weak in endings. Knights do well when the position stays closed.',
    endThemes: ['knightEndgame', 'rookEndgame'],
  ),
];

Opening? openingById(String id) {
  for (final o in openings) {
    if (o.id == id) return o;
  }
  return null;
}

/// Where a game left one of [yours], when it was you who left it: the line,
/// how many moves had been played, and the line's move there. After two moves
/// each at least, and never when another line of yours goes that way.
({Opening opening, Drill drill, int at, String move})? leftLine(List<String> moves, bool white, Iterable<Opening> yours) {
  ({Opening opening, Drill drill, int at, String move})? out;
  var far = 3;
  for (final o in yours.where((o) => o.white == white)) {
    for (final d in o.drills) {
      final line = d.moves;
      var k = 0;
      while (k < line.length && k < moves.length && line[k] == moves[k]) {
        k++;
      }
      if (k <= far) continue;
      far = k;
      out = k < line.length && k < moves.length && k.isEven == white ? (opening: o, drill: d, at: k, move: line[k]) : null;
    }
  }
  return out;
}
