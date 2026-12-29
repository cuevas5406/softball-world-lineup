import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_live_pitching_ranking.dart';

void main() {
  test('Pitcheo acumulado usa CL certificadas, conserva empates y mínimos', () {
    final ranking=SwlLivePitchingAccumulator();
    for(final id in ['a','b','c','unknown','short']) {
      ranking.addPlayer(id,id);
      for(var i=0;i<(id=='short'?2:3);i++) {
        ranking.addCredit((gameId:'g$i',teamId:'team',playerId:id,
          status:'OFFICIAL',outs:9,hits:id=='c'?5:2,walks:1,
          strikeouts:id=='c'?1:5,
          earnedRuns:id=='unknown'?null:id=='c'?3:0));
      }
    }
    final result=ranking.result(limit:5);
    final rows=result['positions'] as List;
    expect(rows.map((r)=>r['playerId']),['a','b','c']);
    expect(rows.map((r)=>r['place']),[1,1,3]);
    expect(rows.first['stats']['era'],0);
    expect(rows.first['stats']['strikeouts'],15);
    expect(result['pendingPlayers'],1);
    expect(rows.first['score'],greaterThan(rows.last['score']));
  });
  test('Un nuevo partido oficial modifica el ranking sin publicación', () {
    final ranking=SwlLivePitchingAccumulator();
    ranking.addPlayer('a','A');
    for(var i=0;i<2;i++) {
      ranking.addCredit((gameId:'g$i',teamId:'t',playerId:'a',status:'OFFICIAL',
        outs:9,hits:1,walks:0,strikeouts:3,earnedRuns:0));
    }
    expect(ranking.result(limit:100)['positions'],isEmpty);
    final row=(gameId:'g2',teamId:'t',playerId:'a',status:'OFFICIAL',
        outs:9,hits:1,walks:0,strikeouts:3,earnedRuns:0);
    ranking.addCredit(row);
    expect((ranking.result(limit:100)['positions'] as List).single['score'],100);
    expect(()=>ranking.addCredit(row),throwsStateError);
  });
  test('No publica la identidad de lanzadores fuera del directorio autorizado', () {
    final ranking=SwlLivePitchingAccumulator();
    for(var i=0;i<3;i++) {
      ranking.addCredit((gameId:'g$i',teamId:'t',playerId:'private',status:'OFFICIAL',
        outs:9,hits:0,walks:0,strikeouts:9,earnedRuns:0));
    }
    expect(ranking.result(limit:100)['positions'],isEmpty);
  });
}
