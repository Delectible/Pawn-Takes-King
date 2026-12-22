import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/rules.dart';

/// Known answers for some positions; elsewhere the first legal moves, level.
class FakeEngine implements Engine {
  FakeEngine(this.known);
  final Map<String, List<Line>> known;
  bool broken = false;

  @override
  Future<List<Line>> analyse(String fen, {int ms = 800, int? depth, int lines = 1}) async {
    if (broken) throw const EngineLost();
    return known[fen] ??
        [for (final (i, m) in Pos(fen).legal.take(lines).indexed) Line(cp: 10 - i, pv: [m.uci], depth: 8)];
  }

  @override
  Future<String?> moveAs(String fen, {required int elo, int ms = 500}) async => Pos(fen).legal.firstOrNull?.uci;

  @override
  void stop() {}
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));
