import 'swl_play_rules.dart';

/// Enable only in the consolidated LAB build after proposal 103 and all
/// dependent UI/scoring checks have been approved. No legacy RPC fallback.
const swlCompoundPlayEnabled = bool.fromEnvironment(
  'SWL_V59_COMPOUND_ENABLED', defaultValue: false,
);

/// Validate the exact PF103 request shape before sending. Defensive review
/// fields are handled by the existing fielding capture. The server remains
/// the authority for identity, version, scorekeeping and authorization.
SwlPlayState swlPreviewCompoundPayload(SwlPlayState state, Map data) {
  final rawSafe = data['safe_destinations'];
  final rawOuts = data['retirements'];
  final rawBefore = data['runs_before_final_out'];
  final rbi = data['rbi'];
  final sf = data['sacrifice_fly'];
  if (rawSafe is! Map || rawOuts is! List || rbi is! int ||
      rbi < 0 || rbi > 4 || sf is! bool ||
      (data.containsKey('runs_before_final_out') && rawBefore is! List)) {
    throw StateError('Faltan los destinos, retiros o créditos del batazo.');
  }
  final safe = <int, int>{};
  for (final entry in rawSafe.entries) {
    final source = int.tryParse('${entry.key}');
    if (source == null || entry.key != '$source' || entry.value is! int ||
        safe.containsKey(source)) throw StateError('Destino inválido.');
    safe[source] = entry.value as int;
  }
  final outs = <SwlBattedRetirement>[];
  for (final item in rawOuts) {
    if (item is! Map || item.length != 3 || item['source'] is! int ||
        item['at_base'] is! int) throw StateError('Retiro inválido.');
    final kind = switch (item['kind']) {
      'FORCE' => SwlBattedOutKind.force,
      'BEFORE_FIRST' => SwlBattedOutKind.batterBeforeFirst,
      'TAG' => SwlBattedOutKind.tag,
      'CATCH' => SwlBattedOutKind.catchBall,
      _ => throw StateError('Tipo de retiro inválido.'),
    };
    outs.add(SwlBattedRetirement(item['source'] as int, item['at_base'] as int, kind));
  }
  Set<int>? before;
  if (rawBefore is List) {
    if (rawBefore.any((source) => source is! int) ||
        rawBefore.toSet().length != rawBefore.length) throw StateError('Cronología inválida.');
    before = rawBefore.cast<int>().toSet();
  }
  final next = state.previewNoHitBattedBall(
    safeDestinations: safe, retirements: outs, runsBeforeFinalOut: before,
  );
  final runs = next.homeRuns + next.awayRuns - state.homeRuns - state.awayRuns;
  final caught = outs.first.kind == SwlBattedOutKind.catchBall;
  if (rbi > runs || (outs.length >= 2 && outs.any((out) => out.kind == SwlBattedOutKind.force) && rbi != 0) ||
      (sf && (!caught || runs == 0 || state.outs == 2 || rbi == 0)) ||
      (!sf && caught && runs > 0)) {
    throw StateError('Impulsadas o sacrificio incompatibles con el resultado.');
  }
  return next;
}
