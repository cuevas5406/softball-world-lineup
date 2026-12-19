import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_play_rules.dart';
import '../lib/swl_umpire_awards.dart';

const state=SwlPlayState(balls:2,strikes:1,outs:0,inning:1,homeRuns:0,
  awayRuns:0,isTop:true,first:true,second:true,third:false);
void main() {
  group('infield fly', () {
    test('cae la bola, un out y corredores conservan bases', () {
      final p=swlPreviewInfieldFly(state,confirmedFairInfieldFly:true,
        runnerDestinations:{1:1,2:2});
      expect([p.outs,p.first,p.second,p.third,p.strikes],[1,true,true,false,0]);
    });
    test('corredor por toque y tercer out: carrera anterior válida', () {
      final p=swlPreviewInfieldFly(state.copy(outs:1,third:true),confirmedFairInfieldFly:true,
        runnerDestinations:{1:1,3:4},
        subsequentRetirements:[const SwlBattedRetirement(2,3,SwlBattedOutKind.tag)],
        runsBeforeFinalOut:{3});
      expect(p.isTop,false); expect(p.awayRuns,1);
    });
    test('rechaza fuerza posterior a declaración', () {
      expect(()=>swlPreviewInfieldFly(state,confirmedFairInfieldFly:true,
        runnerDestinations:{2:2},subsequentRetirements:[
          const SwlBattedRetirement(1,2,SwlBattedOutKind.force)]),throwsStateError);
    });
    test('rechaza dos outs, bases insuficientes o falta de declaración', () {
      for(final s in [state.copy(outs:2),state.copy(second:false)]) {
        expect(()=>swlPreviewInfieldFly(s,confirmedFairInfieldFly:true,
          runnerDestinations:{1:1,2:2}),throwsStateError);
      }
      expect(()=>swlPreviewInfieldFly(state,confirmedFairInfieldFly:false,
        runnerDestinations:{1:1,2:2}),throwsStateError);
    });
  });
  group('obstrucción', () {
    test('catcher: bases llenas, una carrera, sin nuevo out', () {
      final p=swlPreviewCatcherObstructionAward(state.copy(third:true),
        umpireConfirmed:true,awardChosen:true,batterReachedAndAllAdvanced:false);
      expect([p.outs,p.awayRuns,p.first,p.second,p.third,p.balls],[0,1,true,true,true,0]);
    });
    test('catcher: corredor en tercera no forzado permanece en tercera', () {
      final p=swlPreviewCatcherObstructionAward(state.copy(first:false,second:false,third:true),
        umpireConfirmed:true,awardChosen:true,batterReachedAndAllAdvanced:false);
      expect([p.first,p.second,p.third,p.awayRuns],[true,false,true,0]);
    });
    test('no aplica concesión si se eligió el resultado o quedó cancelada', () {
      expect(()=>swlPreviewCatcherObstructionAward(state,
        umpireConfirmed:true,awardChosen:false,batterReachedAndAllAdvanced:false),throwsStateError);
      expect(()=>swlPreviewCatcherObstructionAward(state,
        umpireConfirmed:true,awardChosen:true,batterReachedAndAllAdvanced:true),throwsStateError);
    });
    test('corredor protegido avanza, no cambia turno ni conteo', () {
      final p=swlPreviewRunnerObstructionAward(state,protectedThrough:{2:3},
        finalDestinations:{1:2,2:3},umpireConfirmed:true);
      expect([p.first,p.second,p.third,p.balls,p.strikes,p.outs],[false,true,true,2,1,0]);
    });
    test('protección até home y carrera local sin reiniciar conteo', () {
      final p=swlPreviewRunnerObstructionAward(state.copy(isTop:false),
        protectedThrough:{2:4},finalDestinations:{1:2,2:4},umpireConfirmed:true);
      expect([p.homeRuns,p.awayRuns,p.balls],[1,0,2]);
    });
    test('rechaza destino corto, base duplicada o corredor ausente', () {
      expect(()=>swlPreviewRunnerObstructionAward(state,protectedThrough:{2:3},
        finalDestinations:{1:1,2:2},umpireConfirmed:true),throwsStateError);
      expect(()=>swlPreviewRunnerObstructionAward(state,protectedThrough:{2:3},
        finalDestinations:{1:3,2:3},umpireConfirmed:true),throwsStateError);
      expect(()=>swlPreviewRunnerObstructionAward(state,protectedThrough:{3:4},
        finalDestinations:{1:1,2:2},umpireConfirmed:true),throwsStateError);
    });
  });
  group('interferencia', () {
    test('bateador out, retorno a últimas bases legales', () {
      final p=swlPreviewBatterInterference(state,umpireConfirmed:true,lastLegalBases:{1:2,2:3});
      expect([p.outs,p.first,p.second,p.third,p.balls],[1,false,true,true,0]);
    });
    test('intencional en home: dos outs y resto vuelve a base al lanzamiento', () {
      final p=swlPreviewBatterInterference(state.copy(third:true),umpireConfirmed:true,
        lastLegalBases:{1:1,2:2},intentionalHomeRunner:3);
      expect([p.outs,p.first,p.second,p.third,p.awayRuns],[2,true,true,false,0]);
    });
    test('no excede tercer out en home', () {
      final p=swlPreviewBatterInterference(state.copy(outs:2,third:true),umpireConfirmed:true,
        lastLegalBases:{1:1,2:2},intentionalHomeRunner:3);
      expect([p.isTop,p.outs,p.first,p.second,p.third],[false,0,false,false,false]);
    });
    test('rechaza retorno incorrecto o inexistencia del corredor', () {
      expect(()=>swlPreviewBatterInterference(state,umpireConfirmed:true,
        lastLegalBases:{1:2},intentionalHomeRunner:2),throwsStateError);
      expect(()=>swlPreviewBatterInterference(state,umpireConfirmed:true,
        lastLegalBases:{1:1,2:2},intentionalHomeRunner:3),throwsStateError);
    });
    test('rolin impacta corredor de segunda, bateador y corredor de primera a salvo', () {
      final p=swlPreviewImmediateFairBallInterference(state.copy(third:true),
        umpireConfirmed:true,retiredRunner:2);
      expect([p.outs,p.first,p.second,p.third,p.awayRuns],[1,true,true,true,0]);
    });
    test('interferencia de corredor de primera elimina fuerza de los otros', () {
      final p=swlPreviewImmediateFairBallInterference(state,umpireConfirmed:true,retiredRunner:1);
      expect([p.outs,p.first,p.second,p.third],[1,true,true,false]);
    });
    test('interferencia con dos outs cambia media entrada, no acredita carrera', () {
      final p=swlPreviewImmediateFairBallInterference(state.copy(outs:2,isTop:false),
        umpireConfirmed:true,retiredRunner:1);
      expect([p.outs,p.isTop,p.inning,p.first,p.homeRuns],[0,true,2,false,0]);
    });
  });
}
