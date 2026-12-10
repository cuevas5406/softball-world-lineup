import 'swl_lineup_draft.dart';

class SwlFieldingLine {
  const SwlFieldingLine({
    this.putouts = 0,
    this.assists = 0,
    this.errors = 0,
    this.doublePlays = 0,
  });

  final int putouts, assists, errors, doublePlays;

  SwlFieldingLine operator +(SwlFieldingLine other) => SwlFieldingLine(
    putouts: putouts + other.putouts,
    assists: assists + other.assists,
    errors: errors + other.errors,
    doublePlays: doublePlays + other.doublePlays,
  );

  // Per-event credits prove a minimum. A missing credit is not a recorded zero.
  static String minimumLabel(int value) => value == 0 ? '—' : '≥$value';
}

Map<(String, String), SwlFieldingLine> swlFieldingCredits(
  Object? data, {required bool doublePlay}
) {
  if (data is! List) return const {};
  final result = <(String, String), SwlFieldingLine>{};
  final players = <String>{};
  var errorsRecorded = 0;
  for (final row in data) {
    if (row is! Map) return const {};
    final id = row['player_id'];
    final position = row['position'];
    final putouts = row['putouts'];
    final assist = row['assist'];
    final errors = row['errors'];
    if (id is! String || id.trim().isEmpty || !players.add(id) ||
        position is! String || !swlDefensivePositions.contains(position) ||
        putouts is! int || putouts < 0 || putouts > 3 ||
        assist is! bool || errors is! int || errors < 0 || errors > 1 ||
        (errors > 0 && assist && putouts == 0) ||
        (doublePlay && errors != 0)) {
      return const {};
    }
    errorsRecorded += errors;
    if (errorsRecorded > 1) return const {};
    if (putouts == 0 && !assist && errors == 0) continue;
    result[(id, position)] = SwlFieldingLine(
      putouts: putouts,
      assists: assist ? 1 : 0,
      errors: errors,
      doublePlays: doublePlay && (putouts > 0 || assist) ? 1 : 0,
    );
  }
  final outs = result.values.fold(0, (total, line) => total + line.putouts);
  if (outs > 3 || (doublePlay && outs > 2)) return const {};
  return result;
}
