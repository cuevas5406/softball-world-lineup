import 'package:intl/intl.dart';

const _weekdays = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
];

String swlAgendaDate(DateTime instant, {bool withTime = true}) {
  final local = instant.toLocal();
  final date = DateFormat(withTime ? 'dd/MM/yyyy · HH:mm' : 'dd/MM/yyyy').format(local);
  return '${_weekdays[local.weekday - 1]}, $date';
}
