import 'swl_compound_play.dart';
import 'swl_mixed_batted_preview.dart';
import 'swl_play_rules.dart';

/// Disabled until proposals 103 and 104 are installed and the consolidated
/// LAB client is approved. Ordinary hit and error paths remain unchanged.
const swlMixedBattedEnabled = swlCompoundPlayEnabled &&
    bool.fromEnvironment('SWL_V59_MIXED_BATTED_ENABLED');
const swlExpectedMixedErrorKey = 'swl_expected_mixed_error';

/// Local validation of the exact 104 subset, never accepting server-derived
/// mixed/errors_added fields. Credits here are not proof of roster authority;
/// the transaction independently verifies every active defender.
SwlMixedBattedPreview swlPreviewMixedPayload(SwlPlayState prior, Map data,
    {required bool expectedError, required List credits}) {
  final rawSafe = data['safe_destinations'];
  final rawOuts = data['retirements'];
  final hit = data['hit_bases'];
  final force = data['would_force_out_without_error'];
  Set<int> sources(Object? raw) {
    if (raw is! List || raw.any((s) => s is! int || s < 0 || s > 3) ||
        raw.toSet().length != raw.length) throw StateError('Fuentes inválidas.');
    return raw.cast<int>().toSet();
  }
  if (rawSafe is! Map || rawOuts is! List || rawOuts.length > 1 ||
      hit is! int || hit < 0 || hit > 3 || force is! bool ||
      data['sacrifice_fly'] != false || data['rbi'] is! int ||
      data.keys.any((key) => !const {
        'safe_destinations','retirements','hit_bases','rbi',
        'rbi_sources','error_only_run_sources','would_force_out_without_error',
        'sacrifice_fly','runs_before_final_out','swl_fielding_route',
        'swl_fielding_reviewed','swl_fielding_credits',
      }.contains(key))) throw StateError('Jugada mixta inválida.');
  final safe = <int,int>{};
  for (final e in rawSafe.entries) {
    final s = int.tryParse('${e.key}');
    if (s == null || s < 0 || s > 3 || e.key != '$s' || e.value is! int) {
      throw StateError('Destino inválido.');
    }
    safe[s] = e.value as int;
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
      _ => throw StateError('Tipo de retiro inválido.'),
    };
    outs.add(SwlBattedRetirement(r['source'] as int, r['at_base'] as int, kind));
  }
  final active = <String>{};
  final errors = <String,int>{};
  final assists = <String>{};
  String? po;
  for (final row in credits) {
    if (row is! Map || row['player_id'] is! String ||
        !active.add(row['player_id'] as String) ||
        row['putouts'] is! int || !const {0,1}.contains(row['putouts']) ||
        row['errors'] is! int || !const {0,1}.contains(row['errors']) ||
        row['assist'] is! bool) throw StateError('Crédito inválido.');
    final id = row['player_id'] as String;
    if (row['putouts'] == 1) {
      if (po != null || outs.isEmpty) throw StateError('Putouts incompatibles.');
      po = id;
    }
    if (row['assist'] == true) assists.add(id);
    if (row['errors'] == 1) errors[id] = 1;
  }
  if (credits.length > 10 || errors.length != (expectedError ? 1 : 0) ||
      (outs.isEmpty && assists.isNotEmpty)) throw StateError('Créditos de defensa incompatibles.');
  final rbi = sources(data['rbi_sources']);
  if (data['rbi'] != rbi.length) throw StateError('Impulsadas incompatibles.');
  return swlPreviewMixedBattedPlay(prior, hitBases: hit,
    safeDestinations: safe, retirements: outs, activeFielders: active,
    outCredits: [if (outs.isNotEmpty) SwlMixedOutCredit(putout: po, assists: assists)],
    errors: errors, rbiSources: rbi, errorOnlyRunSources: sources(data['error_only_run_sources']),
    wouldForceOutWithoutError: force,
    runsBeforeFinalOut: data.containsKey('runs_before_final_out')
        ? sources(data['runs_before_final_out']) : null);
}
