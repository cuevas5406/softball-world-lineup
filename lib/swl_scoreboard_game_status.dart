import 'swl_agenda_date.dart';

enum SwlScoreboardGameStatus {
  active('En juego', 'En juego'),
  scheduled('Programado', 'Partidos programados'),
  finalGame('Finalizado', 'Finalizados'),
  official('Resultado oficial', 'Resultados oficiales'),
  cancelled('Cancelado por ambos mánagers', 'Cancelados'),
  other('Estado pendiente', 'Otros partidos registrados');

  const SwlScoreboardGameStatus(this.label, this.section);

  final String label;
  final String section;

  int compareGames(Map<String, dynamic> left, Map<String, dynamic> right) =>
      this == scheduled ? swlCompareScheduled(left, right)
          : swlCompareRecentGames(left, right);

  static SwlScoreboardGameStatus fromValue(Object? value) =>
      switch (value?.toString().trim().toUpperCase()) {
        'IN_PROGRESS' => active,
        'SCHEDULED' => scheduled,
        'FINAL' => finalGame,
        'OFFICIAL' => official,
        'CANCELLED' || 'CANCELED' => cancelled,
        _ => other,
      };
}
