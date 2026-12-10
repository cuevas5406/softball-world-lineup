import 'package:intl/intl.dart';

const _weekdays = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
];

String swlAgendaDate(DateTime instant, {bool withTime = true}) =>
    _formatAgendaDate(instant.toLocal(), withTime);

String _formatAgendaDate(DateTime local, bool withTime) {
  final date = DateFormat(withTime ? 'dd/MM/yyyy · HH:mm' : 'dd/MM/yyyy').format(local);
  return '${_weekdays[local.weekday - 1]}, $date';
}

int swlCompareScheduled(Map<String, dynamic> left, Map<String, dynamic> right) {
  final first = swlParseGameInstant(left['scheduled_at']);
  final second = swlParseGameInstant(right['scheduled_at']);
  if (first == null && second != null) return 1;
  if (first != null && second == null) return -1;
  final byDate = first == null ? 0 : first.compareTo(second!);
  return byDate != 0 ? byDate : '${left['id']}'.compareTo('${right['id']}');
}

/// Calendario de los encuentros dominicanos de SWL. Se conserva el instante
/// UTC en el servidor y se presenta la hora del estadio, aunque el lector viaje.
const _swlVenueOffset = Duration(hours: -4);

DateTime swlVenueClock(DateTime instant) => instant.toUtc().add(_swlVenueOffset);

DateTime swlVenueInstant(DateTime day, {required int hour, required int minute}) =>
    DateTime.utc(day.year, day.month, day.day, hour, minute).subtract(_swlVenueOffset);

String swlVenueDate(DateTime instant, {bool withTime = true}) =>
    _formatAgendaDate(swlVenueClock(instant), withTime);

DateTime? swlParseGameInstant(Object? value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null || parsed.isUtc) return parsed;
  // Los registros sin zona expresan la hora local del estadio.
  return DateTime.utc(parsed.year, parsed.month, parsed.day, parsed.hour,
    parsed.minute, parsed.second, parsed.millisecond, parsed.microsecond)
    .subtract(_swlVenueOffset);
}

DateTime? swlGameDate(Map<String, dynamic> game) =>
    swlParseGameInstant(game['scheduled_at']) ?? swlParseGameInstant(game['created_at']);

/// A creation timestamp is not evidence of when a game was played.
String swlGameDateLabel(Map<String, dynamic> game) {
  final scheduled = swlParseGameInstant(game['scheduled_at']);
  if (scheduled != null) return swlVenueDate(scheduled);
  final created = swlParseGameInstant(game['created_at']);
  return created == null ? 'Fecha del partido no registrada'
      : 'Registro: ${swlVenueDate(created)}';
}

int swlCompareRecentGames(Map<String, dynamic> left, Map<String, dynamic> right) {
  final first = swlGameDate(left);
  final second = swlGameDate(right);
  if (first == null && second != null) return 1;
  if (first != null && second == null) return -1;
  final byDate = first == null ? 0 : second!.compareTo(first);
  return byDate != 0 ? byDate : '${left['id']}'.compareTo('${right['id']}');
}

enum SwlExternalSchedule { upcoming, elapsed, unknown }

SwlExternalSchedule swlExternalSchedule(Map<String, dynamic> row, DateTime now) {
  final scheduled = swlParseGameInstant(row['scheduled_at']);
  if (scheduled == null) return SwlExternalSchedule.unknown;
  return scheduled.isAfter(now) ? SwlExternalSchedule.upcoming : SwlExternalSchedule.elapsed;
}
