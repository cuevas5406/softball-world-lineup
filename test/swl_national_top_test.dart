import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_award_standings.dart';

void main() {
  test('el Top 100 conserva puestos publicados y admite tarjetas antiguas', () {
    Map<String, dynamic> row(int place, {String? playerId}) => {
      'place': place,
      'name': 'Pelotero $place',
      'score': 50,
      'stats': <String, dynamic>{},
      if (playerId != null) 'playerId': playerId,
    };

    final award = SwlPublishedAward.fromJson({
      'state': 'PROVISIONAL',
      'revision': 2,
      'positions': [
        row(1, playerId: 'leader'),
        row(100, playerId: 'boundary'),
        row(100),
        row(101, playerId: 'outside'),
      ],
    });

    expect(award.nationalTop.map((row) => row.place), [1, 100, 100]);
    expect(award.nationalTop.map((row) => row.playerId), ['leader', 'boundary', null]);
    expect(award.official, isFalse);
    expect(swlNationalTopPosition(award, 'leader')?.place, 1);
    expect(swlNationalTopPosition(award, 'boundary')?.place, 100);
    expect(swlNationalTopPosition(award, 'outside'), isNull);
    expect(swlNationalTopPosition(award, 'Pelotero 1'), isNull);
    expect(swlNationalTopPosition(award, ''), isNull);
    expect(swlNationalTopPosition(null, 'leader'), isNull);
    final ambiguous = SwlPublishedAward.fromJson({
      'state': 'LIVE', 'revision': 1,
      'positions': [row(1, playerId: 'leader'), row(2, playerId: 'leader')],
    });
    expect(swlNationalTopPosition(ambiguous, 'leader'), isNull);
  });
}
