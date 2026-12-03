import 'package:intl/intl.dart';

const _weekdays = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
];

String swlAgendaDate(DateTime instant, {bool withTime = true}) {
  final local = instant.toLocal();
  final date = DateFormat(withTime ? 'dd/MM/yyyy · HH:mm' : 'dd/MM/yyyy').format(local);
  return '${_weekdays[local.weekday - 1]}, $date';
}

int swlCompareScheduled(Map<String, dynamic> left, Map<String, dynamic> right) {
  final first = DateTime.tryParse('${left['scheduled_at']}');
  final second = DateTime.tryParse('${right['scheduled_at']}');
  if (first == null && second != null) return 1;
  if (first != null && second == null) return -1;
  final byDate = first == null ? 0 : first.compareTo(second!);
  return byDate != 0 ? byDate : '${left['id']}'.compareTo('${right['id']}');
}
