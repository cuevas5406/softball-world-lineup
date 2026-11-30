/// Presentation only. The recorded reason and game state stay unchanged.
String? swlFinishLabel(
  Object? reason, {
  required Object? status,
  required Object? inning,
  Object? regulationInnings,
}) {
  final label = reason?.toString().trim();
  final played = int.tryParse('$inning');
  final regulation = int.tryParse('$regulationInnings') ?? 6;
  if ((status == 'FINAL' || status == 'OFFICIAL') &&
      regulation > 0 && played != null && played > regulation &&
      (label == null || label.isEmpty || label == 'Final reglamentario')) {
    return 'Final en entradas extras';
  }
  return label == null || label.isEmpty ? null : label;
}

String? swlFinishLabelFromGame(Map<String, dynamic> game) => swlFinishLabel(
  game['swl_finish_reason'],
  status: game['status'],
  inning: game['inning'],
  regulationInnings: game['swl_regulation_innings'],
);
