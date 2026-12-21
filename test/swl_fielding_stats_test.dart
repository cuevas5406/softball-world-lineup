import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_accumulated_stats.dart';
import 'package:softball_world_lineup/swl_fielding_stats.dart';

Map<String, dynamic> credit(String id, String position, {
  int putouts = 0, bool assist = false, int errors = 0,
}) => {
  'player_id': id, 'position': position,
  'putouts': putouts, 'assist': assist, 'errors': errors,
};

Map<String, dynamic> play(int version, String type, Map<String, dynamic> data) => {
  'version': version, 'batting_team_id': 'away', 'event_type': type,
  'event_data': data,
};

void main() {
  test('reviewed defense moves PO/A/E only among recorded players',(){
    final old=[
      {'player_id':'f','position':'1B','putouts':1,'assist':false,'errors':0},
      {'player_id':'g','position':'2B','putouts':0,'assist':false,'errors':1},
    ];
    final revised=[
      {'player_id':'f','position':'1B','putouts':0,'assist':false,'errors':1},
      {'player_id':'g','position':'2B','putouts':1,'assist':true,'errors':0},
    ];
    final canonical=swlReviewFieldingCredits(original:old,replacement:revised,outs:1,errors:1);
    expect(canonical,isNotNull);
    expect(canonical!.every((r)=>r['reviewed']==true),true);
    expect(swlFieldingCredits(canonical,doublePlay:false)[('g','2B')]!.putouts,1);
    expect(swlFieldingCredits(canonical,doublePlay:false)[('f','1B')]!.errors,1);
    for(final bad in [
      [{...revised[0],'player_id':'unproven'},revised[1]],
      [{...revised[0],'position':'SS'},revised[1]],
      [revised[0],{...revised[1],'putouts':2}],
      [{...revised[0],'errors':0},revised[1]],
      [revised[0],{...revised[1],'assist':false,'putouts':0}],
    ]){
      expect(swlReviewFieldingCredits(original:old,replacement:bad,outs:1,errors:1),isNull);
    }
  });

  test('Rechaza créditos históricos incompatibles con el contrato del evento', () {
    expect(swlFieldingCredits([
      credit('a', 'SF', errors: 1),
      credit('b', 'SS', errors: 1),
    ], doublePlay: false), isEmpty);
    expect(swlFieldingCredits([
      credit('a', 'SF', errors: 1, assist: true),
    ], doublePlay: false), isEmpty);
    expect(swlFieldingCredits([
      credit('a', 'SF', errors: 1, assist: true, putouts: 1),
    ], doublePlay: false)[('a', 'SF')]?.assists, 1);
  });

  test('El jardinero corto conserva su crédito y DH no es una posición defensiva', () {
    final credits = swlFieldingCredits([
      credit('short-field', 'SF', putouts: 1),
    ], doublePlay: false);
    expect(credits[('short-field', 'SF')]?.putouts, 1);
    expect(swlFieldingCredits([
      credit('designated', 'DH', putouts: 1),
    ], doublePlay: false), isEmpty);
  });

  test('Un doble play acredita a cada defensor una vez y separa posiciones', () {
    final records = swlFieldingCredits([
      credit('shortstop', 'SS', assist: true),
      credit('second', '2B', putouts: 1, assist: true),
      credit('first', '1B', putouts: 1),
    ], doublePlay: true);
    final second = records[('second', '2B')]!;
    expect((second.putouts, second.assists, second.doublePlays), (1, 1, 1));
    expect(records[('shortstop', 'SS')]!.doublePlays, 1);
    expect(swlFieldingCredits([
      credit('first', '1B', putouts: 1),
      credit('first', '1B', putouts: 1),
    ], doublePlay: true), isEmpty);
  });

  test('El error individual no suma hit y un doble play anulado no suma créditos', () {
    final game = SwlOfficialStatsGame.fromJson({
      'game': {
        'id': 'game', 'home_team_id': 'home', 'away_team_id': 'away',
        'status': 'OFFICIAL', 'home_errors': 2, 'away_hits': 0,
      },
      'events': [
        play(1, 'ERROR', {'batter_id': 'batter', 'fielding_credits': [
          credit('defender', 'SS', errors: 1),
        ]}),
        play(2, 'ERROR', {'batter_id': 'batter'}),
        play(3, 'DOUBLE_PLAY', {'fielding_credits': [
          credit('defender', '2B', putouts: 2),
        ]}),
        play(4, 'UNDO_OUT', {'reverts_version': 3}),
      ],
    });
    final value = SwlAccumulatedStats([game], playerId: 'defender',
        filter: (from: null, until: null, teamId: 'home'));
    expect(game.box.batting['away']!['batter']![3], 0);
    expect(value.fieldingByPosition.keys, ['SS']);
    expect(SwlFieldingLine.minimumLabel(value.fielding.errors), '≥1');
    expect(SwlFieldingLine.minimumLabel(value.fielding.putouts), '—');
    expect(value.fielding.doublePlays, 0);

    final team = SwlAccumulatedStats([game], teamId: 'home',
        filter: (from: null, until: null, teamId: null));
    expect(team.teamErrors, '2');
  });
}
