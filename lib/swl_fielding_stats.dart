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

/// The reviewed replacement is constrained to defenders already recorded on
/// the original play. This avoids guessing historical active positions.
/// Team outs and errors do not change; a separate scoring review is needed
/// for any change to the number of errors or retirements.
List<Map<String,dynamic>>? swlReviewFieldingCredits({
  required Object? original,
  required Object? replacement,
  required int outs,
  required int errors,
}) {
  if(original is! List || replacement is! List ||
      original.isEmpty || original.length>10 ||
      replacement.isEmpty || replacement.length>10 ||
      outs<1 || outs>3 || errors<0 || errors>1) return null;
  final eligible=<String,String>{};
  var originalOuts=0,originalErrors=0;
  for(final row in original){
    if(row is! Map || row['player_id'] is! String ||
        (row['player_id'] as String).trim().isEmpty ||
        row['position'] is! String ||
        !swlDefensivePositions.contains(row['position']) ||
        eligible.containsKey(row['player_id']) ||
        row['putouts'] is! int || row['putouts']<0 || row['putouts']>3 ||
        row['assist'] is! bool || row['errors'] is! int || row['errors']<0 || row['errors']>1) return null;
    originalOuts+=row['putouts'] as int;
    originalErrors+=row['errors'] as int;
    eligible[row['player_id'] as String]=row['position'] as String;
  }
  if(originalOuts>outs || originalErrors!=errors) return null;
  final canonical=<Map<String,dynamic>>[];
  final seen=<String>{};
  var totalOuts=0, totalErrors=0;
  for(final row in replacement){
    if(row is! Map) return null;
    final id=row['player_id'], position=row['position'],
      po=row['putouts'], assist=row['assist'], e=row['errors'];
    if(id is! String || !eligible.containsKey(id) || eligible[id]!=position ||
        !seen.add(id) || po is! int || po<0 || po>3 || assist is! bool ||
        e is! int || e<0 || e>1 || (po==0 && e>0 && assist) ||
        (po==0 && e==0 && !assist)) return null;
    totalOuts+=po;
    totalErrors+=e;
    canonical.add({'player_id':id,'position':position,'putouts':po,'assist':assist,'errors':e,
      'reviewed':true});
  }
  return totalOuts==outs && totalErrors==errors ? canonical : null;
}
