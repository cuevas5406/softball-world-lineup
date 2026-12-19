import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_play_rules.dart';
import '../lib/swl_special_play_preview.dart';

const open = true;
const base = SwlPlayState(balls: 1, strikes: 2, outs: 0, inning: 1,
    homeRuns: 0, awayRuns: 0, isTop: true, first: false, second: false, third: false);
void main() {
  group('apelaciones WBSC', () {
    test('tercer out forzado anula todas las carreras', () {
      final p = swlPreviewBaseAppeals(outsInHalf: 2,
        survivingDestinations: {0:1,1:2,2:4,3:4}, creditedRuns:{2,3},
        appeals:[const SwlBaseAppeal(1,2,SwlBaseAppealKind.missedBase,force:true)],
        caughtFly:false,appealWindowOpen:open);
      expect(p.outsInHalf,3);
      expect(p.scoringSources,isEmpty);
      expect(p.removedRuns,{2,3});
      expect(p.remainingDestinations,isEmpty);
    });
    test('retoco prematuro tras fly elimina corredor que precede', () {
      final p = swlPreviewBaseAppeals(outsInHalf:2,
        survivingDestinations:{1:2,2:4,3:4},creditedRuns:{2,3},
        appeals:[const SwlBaseAppeal(2,2,SwlBaseAppealKind.earlyRetouch)],
        caughtFly:true,appealWindowOpen:open);
      expect(p.scoringSources,{3});
      expect(p.removedRuns,{2});
    });
    test('cuarto out por omitir home elimina carrera sin sumar IP', () {
      final p = swlPreviewBaseAppeals(outsInHalf:3,
        survivingDestinations:{2:4,3:4},creditedRuns:{2,3},
        appeals:[const SwlBaseAppeal(3,4,SwlBaseAppealKind.missedBase)],
        caughtFly:false,appealWindowOpen:open);
      expect(p.outsInHalf,3);
      expect(p.removedRuns,{2,3});
    });
    test('apelacion no terminal solo elimina al corredor apelado', () {
      final p = swlPreviewBaseAppeals(outsInHalf:1,
        survivingDestinations:{1:3,2:4,3:4},creditedRuns:{2,3},
        appeals:[const SwlBaseAppeal(2,4,SwlBaseAppealKind.missedBase)],
        caughtFly:false,appealWindowOpen:open);
      expect(p.outsInHalf,2);
      expect(p.scoringSources,{3});
      expect(p.remainingDestinations,{1:3,3:4});
    });
    test('bateador omite primera: anula carreras en tercer out', () {
      final p = swlPreviewBaseAppeals(outsInHalf:2,
        survivingDestinations:{0:4,3:4},creditedRuns:{0,3},
        appeals:[const SwlBaseAppeal(0,1,SwlBaseAppealKind.missedBase)],
        caughtFly:false,appealWindowOpen:open);
      expect(p.removedRuns,{0,3});
    });
    test('rechaza apelación caducada, repetida, retoco sin fly y cuarto out sin efecto', () {
      SwlAppealPreview run(List<SwlBaseAppeal> calls,{bool window=true,int outs=0}) =>
        swlPreviewBaseAppeals(outsInHalf:outs,survivingDestinations:{1:2},
          creditedRuns:{},appeals:calls,caughtFly:false,appealWindowOpen:window);
      const call=SwlBaseAppeal(1,2,SwlBaseAppealKind.missedBase);
      expect(()=>run([call],window:false),throwsStateError);
      expect(()=>run([call,call]),throwsStateError);
      expect(()=>run([const SwlBaseAppeal(1,1,SwlBaseAppealKind.earlyRetouch)]),throwsStateError);
      expect(()=>run([call],outs:3),throwsStateError);
    });
  });
  group('tercer strike no retenido WBSC', () {
    test('bateador llega a primera: PA VB K, sin H ni out', () {
      final p=swlPreviewDroppedThirdStrike(base,safeDestinations:{0:1},retirements:[]);
      expect([p.plateAppearances,p.atBats,p.strikeouts,p.hits],[1,1,1,0]);
      expect(p.state.first,true);
      expect(p.state.outs,0);
      expect(p.state.strikes,0);
    });
    test('primera ocupada y dos outs: avance forzado con carrera', () {
      final p=swlPreviewDroppedThirdStrike(base.copy(outs:2,first:true,second:true,third:true),
        safeDestinations:{0:1,1:2,2:3,3:4},retirements:[]);
      expect(p.state.outs,2);
      expect(p.state.awayRuns,1);
      expect(p.state.first && p.state.second && p.state.third,true);
    });
    test('tiro a primera completa tercer out sin carrera', () {
      final p=swlPreviewDroppedThirdStrike(base.copy(outs:2,third:true),
        safeDestinations:{3:4},retirements:[
          const SwlBattedRetirement(0,1,SwlBattedOutKind.batterBeforeFirst)]);
      expect(p.state.isTop,false);
      expect(p.state.awayRuns,0);
      expect(p.strikeouts,1);
    });
    test('fuerza en segunda con dos outs no admite carrera', () {
      final p=swlPreviewDroppedThirdStrike(base.copy(outs:2,first:true,third:true),
        safeDestinations:{0:1,3:4},
        retirements:[const SwlBattedRetirement(1,2,SwlBattedOutKind.force)]);
      expect(p.state.isTop,false);
      expect(p.state.awayRuns,0);
    });
    test('rechaza primera ocupada con menos de dos outs y conteo inválido', () {
      for(final prior in [base.copy(first:true),base.copy(strikes:1)]) {
        expect(()=>swlPreviewDroppedThirdStrike(prior,safeDestinations:{0:1},retirements:[]),throwsStateError);
      }
    });
    test('rechaza colisión, participante omitido, atrapada y cronología inexistente', () {
      expect(()=>swlPreviewDroppedThirdStrike(base.copy(second:true),safeDestinations:{0:2,2:2},retirements:[]),throwsStateError);
      expect(()=>swlPreviewDroppedThirdStrike(base.copy(second:true),safeDestinations:{0:1},retirements:[]),throwsStateError);
      expect(()=>swlPreviewDroppedThirdStrike(base,safeDestinations:{},retirements:[const SwlBattedRetirement(0,0,SwlBattedOutKind.catchBall)]),throwsStateError);
      expect(()=>swlPreviewDroppedThirdStrike(base,safeDestinations:{0:1},retirements:[],runsBeforeFinalOut:{}),throwsStateError);
    });
  });
}
