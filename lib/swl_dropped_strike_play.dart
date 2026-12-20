import 'swl_compound_play.dart';
import 'swl_play_rules.dart';
import 'swl_special_play_preview.dart';

/// Only the consolidated LAB build may enable this after the exact 103–105
/// database chain is approved. Ordinary STRIKE remains unchanged.
const swlDroppedStrikeEnabled = swlCompoundPlayEnabled &&
    bool.fromEnvironment('SWL_V59_DROPPED_STRIKE_ENABLED');

bool swlCanDroppedStrike(SwlPlayState s) =>
    s.strikes == 2 && s.outs >= 0 && s.outs <= 2 &&
    (!s.first || s.outs == 2);

/// Exact PF105 subset: a K, zero or one actual out, no hit/error/RBI.
/// Server independently checks active defenders, identities and version.
SwlDroppedStrikePreview swlPreviewDroppedStrikePayload(SwlPlayState prior,
    Map data, {List credits = const []}) {
  final rawSafe = data['safe_destinations'];
  final rawOuts = data['retirements'];
  if (!swlCanDroppedStrike(prior) || rawSafe is! Map ||
      rawOuts is! List || rawOuts.length > 1 ||
      !const {'WILD_PITCH','PASSED_BALL','UNCATCHED'}.contains(data['advance_cause']) ||
      data.keys.any((key) => !const {
        'safe_destinations','retirements','advance_cause','runs_before_final_out',
        'swl_fielding_reviewed','swl_fielding_route','swl_fielding_credits',
      }.contains(key))) {
    throw StateError('Tercer strike no retenido incompatible con el estado.');
  }
  final safe = <int,int>{};
  for (final entry in rawSafe.entries) {
    final s = int.tryParse('${entry.key}');
    if (s == null || s < 0 || s > 3 || entry.key != '$s' || entry.value is! int) {
      throw StateError('Destino inválido.');
    }
    safe[s] = entry.value as int;
  }
  final outs = <SwlBattedRetirement>[];
  for (final r in rawOuts) {
    if (r is! Map || r.length != 3 || r['source'] is! int || r['at_base'] is! int) {
      throw StateError('Retiro inválido.');
    }
    final kind = switch (r['kind']) {
      'FORCE' => SwlBattedOutKind.force,
      'BEFORE_FIRST' => SwlBattedOutKind.batterBeforeFirst,
      'TAG' => SwlBattedOutKind.tag,
      _ => throw StateError('No corresponde atrapada de batazo.'),
    };
    outs.add(SwlBattedRetirement(r['source'] as int, r['at_base'] as int, kind));
  }
  Set<int>? before;
  if (data.containsKey('runs_before_final_out')) {
    final raw = data['runs_before_final_out'];
    if (raw is! List || raw.any((v) => v is! int || v < 0 || v > 3) ||
        raw.toSet().length != raw.length) throw StateError('Cronología inválida.');
    before = raw.cast<int>().toSet();
  }
  final seen = <String>{};
  var putouts = 0;
  for (final row in credits) {
    if (row is! Map || row['player_id'] is! String ||
        !seen.add(row['player_id'] as String) ||
        row['putouts'] is! int || !const {0,1}.contains(row['putouts']) ||
        row['errors'] != 0 || row['assist'] is! bool ||
        (outs.isEmpty && row['assist'] == true)) throw StateError('Crédito defensivo inválido.');
    putouts += row['putouts'] as int;
  }
  if (credits.length > 10 || putouts > outs.length) {
    throw StateError('Créditos superiores a los outs reales.');
  }
  return swlPreviewDroppedThirdStrike(prior, safeDestinations: safe,
    retirements: outs, runsBeforeFinalOut: before);
}
