import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_play_rules.dart';
import '../lib/swl_mixed_batted_preview.dart';
import '../lib/swl_errorless_half.dart';

const s=SwlPlayState(balls:1,strikes:1,outs:0,inning:1,homeRuns:0,
  awayRuns:0,isTop:true,first:true,second:false,third:false);
const fielders={'ss','1b','2b','rf'};
SwlMixedBattedPreview play(SwlPlayState prior,{
  required int hit,required Map<int,int> safe,
  List<SwlBattedRetirement> outs=const [],
  List<SwlMixedOutCredit> credits=const [],
  Map<String,int> errors=const {},
  Set<int> rbi=const {},Set<int> errorRuns=const {},
  bool forceWithoutError=false,Set<int>? before,
})=>swlPreviewMixedBattedPlay(prior,hitBases:hit,safeDestinations:safe,
  retirements:outs,activeFielders:fielders,outCredits:credits,errors:errors,
  rbiSources:rbi,errorOnlyRunSources:errorRuns,
  wouldForceOutWithoutError:forceWithoutError,runsBeforeFinalOut:before);
void main(){
  test('sencillo y error: bateador segunda, sin doble, carrera por error sin CE',(){
    final p=play(s,hit:1,safe:{0:2,1:4},errors:{'rf':1},errorRuns:{1});
    expect([p.hits,p.doubles,p.state.second,p.rbi,p.state.awayRuns],[1,0,true,0,1]);
    expect(p.errors,{'rf':1});
  });
  test('doble y error: alcanza tercera pero conserva doble y CE válida',(){
    final p=play(s,hit:2,safe:{0:3,1:4},errors:{'rf':1},rbi:{1});
    expect([p.doubles,p.triples,p.rbi,p.state.third],[1,0,1,true]);
  });
  test('sencillo con out de corredor tras avanzar: conserva H y PO/A',(){
    final p=play(s,hit:1,safe:{0:1},
      outs:[const SwlBattedRetirement(1,3,SwlBattedOutKind.tag)],
      credits:[SwlMixedOutCredit(putout:'ss',assists:{'rf'})]);
    expect([p.hits,p.state.outs,p.state.first],[1,1,true]);
    expect(p.putouts,{'ss':1});expect(p.assists,{'rf':1});
  });
  test('batter tagged after hit: still H, no extra PA',(){
    final p=play(s,hit:1,safe:{1:3},
      outs:[const SwlBattedRetirement(0,2,SwlBattedOutKind.tag)],
      credits:[SwlMixedOutCredit(putout:'2b',assists:{'rf'})]);
    expect([p.plateAppearances,p.atBats,p.hits,p.state.outs],[1,1,1,1]);
  });
  test('no hit, error, two outs, same defender credited separately',(){
    final prior=s.copy(second:true);
    final p=play(prior,hit:0,safe:{0:1},errors:{'rf':1},
      outs:[const SwlBattedRetirement(2,3,SwlBattedOutKind.tag),
        const SwlBattedRetirement(1,2,SwlBattedOutKind.tag)],
      credits:[SwlMixedOutCredit(putout:'ss',assists:{'rf'}),
        SwlMixedOutCredit(putout:'2b',assists:{'rf'})]);
    expect([p.hits,p.state.outs,p.assists['rf']],[0,2,2]);
  });
  test('reject hit when actual or hypothetical force prevents it',(){
    expect(()=>play(s,hit:1,safe:{0:1},
      outs:[const SwlBattedRetirement(1,2,SwlBattedOutKind.force)],
      credits:[SwlMixedOutCredit()]),throwsStateError);
    expect(()=>play(s,hit:1,safe:{0:1,1:2},errors:{'ss':1},
      forceWithoutError:true),throwsStateError);
  });
  test('third-out time play admits only explicitly valid scorer',(){
    final p=play(s.copy(outs:2,third:true),hit:1,safe:{0:1,3:4},
      outs:[const SwlBattedRetirement(1,3,SwlBattedOutKind.tag)],
      credits:[SwlMixedOutCredit(putout:'ss')],before:{3},rbi:{3});
    expect([p.state.isTop,p.state.awayRuns,p.rbi],[false,1,1]);
  });
  test('reject RBI for error-only run and credits from inactive player',(){
    expect(()=>play(s,hit:1,safe:{0:2,1:4},errors:{'rf':1},rbi:{1},errorRuns:{1}),throwsStateError);
    expect(()=>play(s,hit:1,safe:{0:2,1:4},errors:{'unknown':1}),throwsStateError);
    expect(()=>play(s,hit:1,safe:{0:1},
      outs:[const SwlBattedRetirement(1,3,SwlBattedOutKind.tag)],
      credits:[SwlMixedOutCredit(putout:'unknown')]),throwsStateError);
  });
  test('errorless reconstruction rejects scoring behind an occupied base',(){
    final h=SwlErrorlessHalf(outs:0,runners:{'trail':1,'lead':3});
    h.apply({'trail':4,'lead':3});
    expect(h.result('trail'),SwlErrorlessRun.unknown);
    expect(h.knownBases,isNull);
  });
  test('errorless reconstruction rejects score behind third-out runner',(){
    final h=SwlErrorlessHalf(outs:2,runners:{'trail':1,'lead':3});
    h.apply({'trail':4,'lead':0},order:['trail','lead'],forceThirdOut:false);
    expect(h.result('trail'),SwlErrorlessRun.unknown);
    expect(h.result('lead'),SwlErrorlessRun.unknown);
  });
}
