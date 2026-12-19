import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_compound_play.dart';
import '../lib/swl_game_box_data.dart';
import '../lib/swl_history_events.dart';
import '../lib/swl_play_rules.dart';
import '../lib/swl_errorless_half.dart';

SwlRow game({int runs = 0}) => {
  'home_team_id': 'home', 'away_team_id': 'away', 'inning': 1,
  'is_top': false, 'status': 'OFFICIAL', 'home_runs': 0, 'away_runs': runs,
  'home_errors': 0, 'away_errors': 0, 'away_hits': 0,
};
SwlRow event(int version, String type, SwlRow data) => {
  'version': version, 'event_type': type, 'batting_team_id': 'away',
  'inning': 1, 'is_top': true, 'event_data': data,
};
SwlRow pitch(int version, String owner, int outs, {int hits=0}) => {
  'version': version, 'pitcher_id': owner, 'outs': outs, 'hits': hits,
  'walks': 0, 'strikes_out': 0,
};
SwlRow compound(String kind, int outs, {int ab=1, int sf=0,
    Map<String,int> safe=const {'0':1}, List<String> retired=const ['r'],
    List<Map<String,dynamic>> credits=const [], List<String> scorers=const [],
    int rbi=0, List<Map<String,dynamic>> retirements=const [{'source':1,'at_base':2,'kind':'FORCE'}]}) =>
    {
      'play_kind': kind, 'outs_added': outs, 'plate_appearance_completed': true,
      'batter_id': 'b', 'pitcher_id': 'p', 'ab': ab, 'sf': sf,
      'rbi': rbi, 'runs': scorers.length, 'scoring_player_ids': scorers,
      'safe_destinations': safe, 'retirements': retirements,
      'out_runner_ids': retired, 'fielding_credits': credits,
      'compound_undo_available': true,
    };
const credits = [
  {'player_id':'1b','position':'1B','putouts':1,'assist':true,'errors':0},
  {'player_id':'2b','position':'2B','putouts':1,'assist':true,'errors':0},
];

void main() {
  test('FC: una PA y VB, sin hit, acredita IP y BF', () {
    final box = SwlGameBoxData(game(), [event(1,'COMPOUND_OUT',
      compound('FIELDER_CHOICE',1))], [pitch(1,'p',1)]);
    expect(box.batting['away']!['b']!.take(4), [1,1,0,0]);
    expect(box.pitching['home']!['p']![0],1);
    expect(box.pitching['home']!['p']![1],0);
    expect(box.knownBattersFaced('home','p'),1);
    expect(box.pitching['home']!['p']![9],1);
  });
  test('DP compuesto acredita PO/A/DP y se elimina completamente al deshacer', () {
    final dp=event(1,'COMPOUND_OUT',compound('DOUBLE_PLAY',2,credits:credits));
    final box=SwlGameBoxData(game(),[dp],[pitch(1,'p',2)]);
    expect(box.fielding['home']![('1b','1B')]!.putouts,1);
    expect(box.fielding['home']![('2b','2B')]!.assists,1);
    expect(box.fielding['home']![('2b','2B')]!.doublePlays,1);
    expect(box.unassignedDefensiveOuts['home']??0,0);
    final undo=event(2,'UNDO_OUT',{'reverts_version':1,'reverts_type':'COMPOUND_OUT'});
    final reverted=SwlGameBoxData(game(),[dp,undo],[pitch(1,'p',2)]);
    expect(reverted.fielding['home'],isNull);
    expect(reverted.batting['away'],isNull);
    expect(reverted.knownBattersFaced('home','p'),0);
    expect(reverted.pitching['home'],isNull);
  });
  test('Triple play no infla DP y conserva los tres PO', () {
    final tp=compound('TRIPLE_PLAY',3,credits:[
      ...credits, {'player_id':'3b','position':'3B','putouts':1,'assist':false,'errors':0},
    ]);
    final box=SwlGameBoxData(game(),[event(1,'COMPOUND_OUT',tp)],[pitch(1,'p',3)]);
    expect(box.fielding['home']!.values.fold(0,(n,l)=>n+l.putouts),3);
    expect(box.fielding['home']!.values.fold(0,(n,l)=>n+l.doublePlays),0);
    expect(box.pitching['home']!['p']![0],3);
  });
  test('SF compuesto no suma VB y mantiene RBI y carrera identificada', () {
    final data=compound('DOUBLE_PLAY',2,ab:0,sf:1,rbi:1,scorers:['r'],safe:{});
    final box=SwlGameBoxData(game(runs:1),[event(1,'COMPOUND_OUT',data)],[pitch(1,'p',2)]);
    final row=box.batting['away']!['b']!;
    expect([row[0],row[1],row[3],row[7],row[10]],[1,0,0,1,1]);
    expect(box.batting['away']!['r']![2],1);
  });
  test('FC con corredor del mismo lanzador permite identificar carrera posterior', () {
    final plays=[
      event(1,'HIT',{'batter_id':'r','batter_base':1,'runs':0}),
      event(2,'COMPOUND_OUT',compound('FIELDER_CHOICE',1)),
      event(3,'HIT',{'batter_id':'h','batter_base':4,'runs':2,'scoring_player_ids':['b','h']}),
    ];
    final box=SwlGameBoxData(game(runs:2),plays,[pitch(1,'p',0,hits:1),pitch(2,'p',1),pitch(3,'p',0,hits:1)]);
    expect(box.runCredit.runs('home','p'),2);
    expect(box.runCredit.cleanRuns('home','p'),2);
    expect(swlRealBasesBefore(plays)[3],{'b':1});
  });
  test('FC con corredor heredado evita imputar una carrera al lanzador equivocado', () {
    final plays=[
      event(1,'HIT',{'batter_id':'r','batter_base':1,'runs':0}),
      event(2,'COMPOUND_OUT',compound('FIELDER_CHOICE',1)),
      event(3,'HIT',{'batter_id':'h','batter_base':4,'runs':2,'scoring_player_ids':['b','h']}),
    ];
    final box=SwlGameBoxData(game(runs:2),plays,[pitch(1,'old',0,hits:1),pitch(2,'p',1),pitch(3,'p',0,hits:1)]);
    expect(box.runCredit.runs('home','p'),isNull);
    expect(box.runCredit.runs('home','old'),isNull);
  });
  test('Historial, participación y reversión exacta de la última versión', () {
    final fc=event(3,'COMPOUND_OUT',compound('FIELDER_CHOICE',1));
    expect(swlHistoryLabel('COMPOUND_OUT',fc['event_data']).$1,'FC');
    expect(swlCompoundRetirementDetail(fc['event_data']),contains('bateador a 1B'));
    expect(swlLastUndoEvent([fc],3),fc);
    expect(swlLastUndoEvent([fc],4),isNull);
    final undo=event(4,'UNDO_OUT',{'reverts_version':3,'reverts_type':'COMPOUND_OUT'});
    expect(swlVisibleHistory([fc,undo],4),isEmpty);
  });
  test('Contrato PF103 valida destinos, RBIs y tipo de retiro antes de la RPC', () {
    const state=SwlPlayState(balls:0,strikes:0,outs:0,inning:1,homeRuns:0,
        awayRuns:0,isTop:true,first:true,second:false,third:false);
    final payload={
      'safe_destinations':{'0':1},
      'retirements':[{'source':1,'at_base':2,'kind':'FORCE'}],
      'rbi':0,'sacrifice_fly':false,
    };
    final next=swlPreviewCompoundPayload(state,payload);
    expect([next.first,next.outs,next.awayRuns],[true,1,0]);
    expect(()=>swlPreviewCompoundPayload(state,{...payload,'rbi':1}),throwsStateError);
    expect(()=>swlPreviewCompoundPayload(state,{...payload,'retirements':[]}),throwsStateError);
  });
}
