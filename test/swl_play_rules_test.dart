import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_play_rules.dart';
void main() {
  SwlPlayState state({int balls=3, int strikes=2, int outs=0,
    bool top=true, bool first=false, bool second=false, bool third=false}) =>
    SwlPlayState(balls: balls, strikes: strikes, outs: outs, inning: 1,
      homeRuns: 0, awayRuns: 0, isTop: top, first: first,
      second: second, third: third);
  test('Boleto con bases vacías ocupa primera', () {
    final s=state().walk();
    expect(s.first, true); expect(s.second, false);
    expect(s.awayRuns, 0); expect(s.balls, 0);
  });
  test('Boleto con corredor en segunda no lo fuerza', () {
    final s=state(second:true).walk();
    expect(s.first, true); expect(s.second, true);
    expect(s.third, false);
  });
  test('Boleto con primera y segunda fuerza tercera', () {
    final s=state(first:true,second:true).walk();
    expect(s.third, true); expect(s.awayRuns, 0);
  });
  test('Boleto con bases llenas anota carrera visitante', () {
    final s=state(first:true,second:true,third:true).walk();
    expect(s.awayRuns, 1); expect(s.homeRuns, 0);
  });
  test('Boleto con bases llenas anota carrera local', () {
    final s=state(top:false,first:true,second:true,third:true).walk();
    expect(s.homeRuns, 1);
  });
  test('Ponche con dos outs cambia de alta a baja', () {
    final s=state(outs:2,first:true).strikeout();
    expect(s.isTop, false); expect(s.inning, 1);
    expect(s.outs, 0); expect(s.first, false);
  });
  test('Ponche en baja con dos outs avanza entrada', () {
    final s=state(top:false,outs:2).strikeout();
    expect(s.isTop, true); expect(s.inning, 2);
  });
  test('No se permite boleto prematuro', () {
    expect(() => state(balls:2).walk(), throwsStateError);
  });
  test('Sencillo con bases vacías deja bateador en primera', () {
    final s=state(balls:1,strikes:1).hit(batterBase:1);
    expect(s.first, true); expect(s.awayRuns, 0);
    expect(s.balls, 0); expect(s.strikes, 0);
  });
  test('Doble con corredor en primera que anota', () {
    final s=state(first:true).hit(batterBase:2,firstTo:0);
    expect(s.second, true); expect(s.first, false);
    expect(s.awayRuns, 1);
  });
  test('Jonrón con bases llenas suma cuatro carreras', () {
    final s=state(first:true,second:true,third:true).hit(
      batterBase:4,firstTo:0,secondTo:0,thirdTo:0);
    expect(s.awayRuns, 4); expect(s.first, false);
    expect(s.second, false); expect(s.third, false);
  });
  test('Rechaza dos corredores en la misma base', () {
    expect(() => state(first:true).hit(batterBase:2,firstTo:2),
      throwsStateError);
  });
  test('Un doble no puede dejar atrás al corredor que estaba en segunda', () {
    expect(() => state(second:true).hit(batterBase:2, secondTo:2),
        throwsStateError);
    expect(() => state(second:true).hit(batterBase:3, secondTo:2),
        throwsStateError);
  });

  test('El corredor que venía de primera no puede rebasar al de segunda', () {
    expect(() => state(first:true, second:true).hit(
      batterBase:1, firstTo:0, secondTo:3), throwsStateError);
  });

  test('Rechaza hit sin destino de corredor existente', () {
    expect(() => state(first:true).hit(batterBase:1), throwsStateError);
  });
  test('Rechaza corredor que permanece en primera', () {
    expect(() => state(first:true).hit(batterBase:2,firstTo:1),
      throwsStateError);
  });

  test('Robo de segunda conserva conteo de bateador', () {
    final s=state(balls:2,strikes:1,first:true)
        .advanceRunners(firstTo:2);
    expect(s.first, false); expect(s.second, true);
    expect(s.balls, 2); expect(s.strikes, 1);
  });
  test('Avance desde tercera anota sin cambiar conteo', () {
    final s=state(third:true).advanceRunners(thirdTo:0);
    expect(s.awayRuns, 1); expect(s.third, false);
  });
  test('Rechaza dos corredores en segunda', () {
    expect(() => state(first:true,second:true)
        .advanceRunners(firstTo:2,secondTo:2), throwsStateError);
  });
  test('Rechaza avance sin declarar todos los corredores', () {
    expect(() => state(first:true,second:true)
        .advanceRunners(firstTo:2), throwsStateError);
  });
  test('Avance no permite rebasar al corredor adelantado', () {
    expect(() => state(first:true, second:true)
        .advanceRunners(firstTo:0, secondTo:2), throwsStateError);
  });
  test('Avance permite que dos corredores anoten', () {
    final s = state(first:true, second:true)
        .advanceRunners(firstTo:0, secondTo:0);
    expect(s.awayRuns, 2);
    expect(s.first, false);
    expect(s.second, false);
  });
  test('Rechaza retroceso de tercera a segunda', () {
    expect(() => state(third:true)
        .advanceRunners(thirdTo:2), throwsStateError);
  });

  test('Sacrificio no permite que corredor de primera rebase al de segunda', () {
    expect(() => state(first:true, second:true, third:true)
      .sacrificeFly(firstTo:0, secondTo:2, thirdTo:0), throwsStateError);
  });
  test('Sacrificio permite anotar a dos corredores sin rebasarse', () {
    final s = state(first:true, second:true, third:true)
      .sacrificeFly(firstTo:2, secondTo:0, thirdTo:0);
    expect(s.awayRuns, 2);
    expect(s.second, true);
  });

  test('Elevado de sacrificio anota corredor de tercera', () {
    final s=state(third:true,balls:1,strikes:1)
        .sacrificeFly(thirdTo:0);
    expect(s.awayRuns, 1); expect(s.outs, 1);
    expect(s.balls, 0); expect(s.strikes, 0);
  });
  test('Elevado de sacrificio conserva corredor que no avanza', () {
    final s=state(first:true,third:true)
        .sacrificeFly(firstTo:1,thirdTo:0);
    expect(s.first, true); expect(s.third, false);
    expect(s.awayRuns, 1);
  });
  test('Elevado con dos outs no es sacrificio válido', () {
    expect(() => state(outs:2,third:true).sacrificeFly(thirdTo:3),
      throwsStateError);
  });
  test('No acredita carrera en tercer out del bateador', () {
    expect(() => state(outs:2,third:true)
        .sacrificeFly(thirdTo:0), throwsStateError);
  });
  test('Rechaza ocupación duplicada tras elevado', () {
    expect(() => state(first:true,second:true)
        .sacrificeFly(firstTo:2,secondTo:2), throwsStateError);
  });

  test('Cogido robando primera: elimina corredor y conserva conteo', () {
    final s=state(balls:2,strikes:1,first:true).runnerOut(base:1);
    expect(s.first,false);expect(s.outs,1);
    expect(s.balls,2);expect(s.strikes,1);
  });
  test('Corredor retirado en segunda conserva corredores restantes', () {
    final s=state(first:true,second:true).runnerOut(base:2);
    expect(s.first,true);expect(s.second,false);expect(s.outs,1);
  });
  test('Tercer out en alta limpia bases y cambia a baja', () {
    final s=state(outs:2,first:true,third:true).runnerOut(base:3);
    expect(s.isTop,false);expect(s.inning,1);expect(s.outs,0);
    expect(s.first,false);expect(s.third,false);
  });
  test('Tercer out en baja avanza entrada', () {
    final s=state(top:false,outs:2,second:true).runnerOut(base:2);
    expect(s.isTop,true);expect(s.inning,2);
  });
  test('No se puede retirar corredor inexistente', () {
    expect(() => state().runnerOut(base:1),throwsStateError);
  });
  test('Rechaza base fuera de rango', () {
    expect(() => state(first:true).runnerOut(base:4),throwsArgumentError);
  });

  test('Doble play con cero outs registra dos outs', () {
    final s = state(first:true, balls:2, strikes:1)
        .batterRunnerDoublePlay(runnerBase:1);
    expect(s.outs, 2); expect(s.first, false);
    expect(s.balls, 0); expect(s.strikes, 0);
  });
  test('Doble play con un out termina media entrada', () {
    final s = state(outs:1, first:true, third:true)
        .batterRunnerDoublePlay(runnerBase:1);
    expect(s.outs, 0); expect(s.isTop, false);
    expect(s.first, false); expect(s.third, false);
  });
  test('Doble play exige corredor real', () {
    expect(() => state().batterRunnerDoublePlay(runnerBase:1), throwsStateError);
  });
  test('Doble play rechaza dos outs previos', () {
    expect(() => state(outs:2, first:true)
        .batterRunnerDoublePlay(runnerBase:1), throwsStateError);
  });
  test('Doble play no elimina otros corredores con cero outs', () {
    final s = state(first:true, third:true)
        .batterRunnerDoublePlay(runnerBase:1);
    expect(s.third, true); expect(s.awayRuns, 0);
  });

  test('Hit rechaza corredor que usa 4 en vez de 0 para anotar', () {
    expect(() => state(first:true).hit(batterBase:1,firstTo:4),
      throwsArgumentError);
  });
  test('Hit permite jonrón de bateador con corredor que anota con 0', () {
    final s=state(first:true).hit(batterBase:4,firstTo:0);
    expect(s.awayRuns, 2);
    expect(s.first, false);
  });
  test('Avance de corredores rechaza conteo de outs inválido', () {
    expect(() => state(outs:3,first:true).advanceRunners(firstTo:2),
      throwsStateError);
  });

  test('Out en home no suma carrera y conserva bateador en primera', () {
    final s = state(third:true).hit(batterBase:1, thirdTo:-4);
    expect(s.awayRuns, 0);
    expect(s.outs, 1);
    expect(s.first, true);
    expect(s.third, false);
  });
  test('Tercer out en home limpia bases y no acredita carrera', () {
    final s = state(outs:2,third:true).hit(batterBase:1, thirdTo:-4);
    expect(s.awayRuns, 0);
    expect(s.outs, 0);
    expect(s.isTop, false);
    expect(s.first, false);
  });
  test('Tercer out de tiempo sin confirmación no suma carrera', () {
    final s = state(outs:2,first:true,third:true).hit(
      batterBase:1, firstTo:-4, thirdTo:0);
    expect(s.awayRuns, 0);
  });
  test('Tercer out de tiempo confirmado permite carrera adelantada', () {
    final s = state(outs:2,first:true,third:true).hit(
      batterBase:1, firstTo:-4, thirdTo:0,
      countRunsOnThirdOut:true);
    expect(s.awayRuns, 1);
    expect(s.isTop, false);
  });
  test('Jonrón solitario suma una carrera sin ocupar bases', () {
    final result = state().hit(batterBase: 4);
    expect(result.awayRuns, 1);
    expect(result.first || result.second || result.third, false);
    expect(result.outs, 0);
  });

  test('Jonrón con corredores en primera y tercera suma tres carreras', () {
    final result = state(first: true, third: true)
        .hit(batterBase: 4, firstTo: 0, thirdTo: 0);
    expect(result.awayRuns, 3);
    expect(result.first || result.second || result.third, false);
  });

  test('Jonrón no permite retirar a un corredor', () {
    expect(() => state(first: true).hit(batterBase: 4, firstTo: -4),
        throwsStateError);
  });

  test('Jonrón con corredor en primera exige que anote', () {
    expect(() => state(first:true).hit(batterBase:4,firstTo:2),
      throwsStateError);
  });
  test('Jonrón con bases llenas no deja corredores en base', () {
    final s = state(first:true,second:true,third:true)
      .hit(batterBase:4,firstTo:0,secondTo:0,thirdTo:0);
    expect(s.awayRuns, 4);
    expect(s.first || s.second || s.third, false);
  });

  test('Boleto rechaza outs inválidos', () {
    expect(() => state(outs:3).walk(), throwsStateError);
  });
  test('Hit rechaza strikes inválidos', () {
    expect(() => state(strikes:3).hit(batterBase:1), throwsStateError);
  });
  test('Ponche rechaza inning inválido', () {
    final s = SwlPlayState(balls:0,strikes:2,outs:0,inning:0,
      homeRuns:0,awayRuns:0,isTop:true,first:false,second:false,third:false);
    expect(() => s.strikeout(), throwsStateError);
  });
  test('Doble play rechaza marcador negativo', () {
    final s = SwlPlayState(balls:0,strikes:0,outs:0,inning:1,
      homeRuns:-1,awayRuns:0,isTop:true,first:true,second:false,third:false);
    expect(() => s.batterRunnerDoublePlay(runnerBase:1), throwsStateError);
  });

  test('Sencillo permite corredor en segunda quedarse si no forzado', () {
    final next = state(second: true).hit(batterBase: 1, secondTo: 2);
    expect(next.first, true); expect(next.second, true);
  });
  test('Sencillo obliga corredor de primera a avanzar', () {
    expect(() => state(first: true).hit(batterBase: 1, firstTo: 1), throwsStateError);
  });
  test('Bases llenas fuerzan corredor de tercera a anotar', () {
    expect(() => state(first: true, second: true, third: true)
      .hit(batterBase: 1, firstTo: 2, secondTo: 3, thirdTo: 3), throwsStateError);
  });
  test('Sencillo permite corredor de tercera quedarse', () {
    final next = state(third: true).hit(batterBase: 1, thirdTo: 3);
    expect(next.first, true); expect(next.third, true);
  });


  test('doble con out en home acredita el doble sin carrera y conserva el turno de la media', () {
    final next = state(third: true).hit(batterBase: 2, thirdTo: -4);
    expect(next.outs, 1);
    expect(next.awayRuns, 0);
    expect(next.second, true);
    expect(next.third, false);
  });
  test('tercer out anula carreras salvo que el anotador acredite la jugada de tiempo', () {
    final play = state(outs: 2, first: true, third: true);
    final thirdOut = play.hit(batterBase: 1, firstTo: -2, thirdTo: 0);
    expect(thirdOut.awayRuns, 0);
    expect(thirdOut.isTop, false);
    expect(thirdOut.first, false);
    expect(thirdOut.outs, 0);
    final timed = play.hit(batterBase: 1, firstTo: -4, thirdTo: 0, countRunsOnThirdOut: true);
    expect(timed.awayRuns, 1);
    final precedingOut = play.hit(batterBase: 1, firstTo: 0, thirdTo: -4, countRunsOnThirdOut: true);
    expect(precedingOut.awayRuns, 0);
  });
  test('tercer out de tiempo: solo cuentan corredores delante del retirado', () {
    final play = state(outs: 2, first: true, second: true, third: true);
    final confirmed = play.hit(
      batterBase: 1, firstTo: 0, secondTo: -4, thirdTo: 0,
      countRunsOnThirdOut: true,
    );
    expect(confirmed.awayRuns, 1); // Tercera anotó; primera iba detrás.
    expect(confirmed.outs, 0);
    expect(confirmed.isTop, false);

    final notConfirmed = play.hit(
      batterBase: 1, firstTo: 0, secondTo: -4, thirdTo: 0,
    );
    expect(notConfirmed.awayRuns, 0);
  });
  test('tercer out forzado: no anota aunque se confirme el tiempo', () {
    final play = state(outs: 2, first: true, second: true, third: true);
    final forced = play.hit(
      batterBase: 1, firstTo: 0, secondTo: -3, thirdTo: 0,
      countRunsOnThirdOut: true,
    );
    expect(forced.awayRuns, 0);
  });
  test('no acepta un out en una base anterior ni cuatro outs', () {
    expect(() => state(third: true).hit(batterBase: 1, thirdTo: -3), throwsStateError);
    expect(() => state(outs: 2, first: true, third: true)
      .hit(batterBase: 1, firstTo: -2, thirdTo: -4), throwsStateError);
  });

  group('Candidato sin hit: selección y retiros múltiples', () {
    const force1 = SwlBattedRetirement(1, 2, SwlBattedOutKind.force);
    const force2 = SwlBattedRetirement(2, 3, SwlBattedOutKind.force);
    const force3 = SwlBattedRetirement(3, 4, SwlBattedOutKind.force);
    const batter = SwlBattedRetirement(0, 1, SwlBattedOutKind.batterBeforeFirst);
    const catchBall = SwlBattedRetirement(0, 0, SwlBattedOutKind.catchBall);
    const tag1 = SwlBattedRetirement(1, 2, SwlBattedOutKind.tag);

    test('FC conserva bateador en primera, consume turno y suma un out', () {
      final s = state(first: true).previewNoHitBattedBall(
        safeDestinations: {0: 1}, retirements: [force1]);
      expect([s.first, s.second, s.outs, s.balls, s.strikes, s.awayRuns],
        [true, false, 1, 0, 0, 0]);
    });
    test('DP retira dos corredores y deja bateador a salvo', () {
      final s = state(first: true, second: true).previewNoHitBattedBall(
        safeDestinations: {0: 1}, retirements: [force2, force1]);
      expect([s.first, s.second, s.third, s.outs], [true, false, false, 2]);
    });
    test('Triple play de tres corredores con bateador a salvo termina alta', () {
      final s = state(first: true, second: true, third: true)
        .previewNoHitBattedBall(safeDestinations: {0: 1},
          retirements: [force3, force2, force1]);
      expect([s.isTop, s.outs, s.first, s.second, s.third],
        [false, 0, false, false, false]);
    });
    test('Triple play con bateador retirado también termina baja', () {
      final s = state(top: false, first: true, second: true)
        .previewNoHitBattedBall(safeDestinations: {},
          retirements: [force2, force1, batter]);
      expect([s.isTop, s.inning, s.outs], [true, 2, 0]);
    });
    test('Tercer out forzado anula carrera incluso si llegó a home', () {
      final s = state(outs: 2, first: true, third: true)
        .previewNoHitBattedBall(safeDestinations: {0: 1, 3: 4},
          retirements: [force1]);
      expect([s.awayRuns, s.outs, s.isTop], [0, 0, false]);
    });
    test('Tercer out por toque tras atrapada permite carrera confirmada', () {
      final s = state(outs: 1, first: true, third: true)
        .previewNoHitBattedBall(safeDestinations: {3: 4},
          retirements: [catchBall, tag1], runsBeforeFinalOut: {3});
      expect([s.awayRuns, s.outs, s.isTop], [1, 0, false]);
    });
    test('Tercer out del bateador antes de primera anula carrera', () {
      final s = state(outs: 2, third: true).previewNoHitBattedBall(
        safeDestinations: {3: 4}, retirements: [batter]);
      expect(s.awayRuns, 0);
    });
    test('Rechaza fuerza eliminada por retiro de corredor posterior', () {
      expect(() => state(first: true, second: true).previewNoHitBattedBall(
        safeDestinations: {0: 1}, retirements: [force1, force2]), throwsStateError);
    });
    test('Rechaza fuerza después de fly atrapado', () {
      expect(() => state(first: true).previewNoHitBattedBall(
        safeDestinations: {}, retirements: [catchBall, force1]), throwsStateError);
    });
    test('Rechaza retiro duplicado o exceso de outs', () {
      expect(() => state(first: true).previewNoHitBattedBall(
        safeDestinations: {0: 1}, retirements: [force1, force1]), throwsStateError);
      expect(() => state(outs: 2, first: true).previewNoHitBattedBall(
        safeDestinations: {}, retirements: [force1, batter]), throwsStateError);
    });
    test('Rechaza destino ausente y colisión de bases', () {
      expect(() => state(first: true, second: true).previewNoHitBattedBall(
        safeDestinations: {0: 1}, retirements: [force2]), throwsStateError);
      expect(() => state(first: true, second: true).previewNoHitBattedBall(
        safeDestinations: {0: 1, 2: 1}, retirements: [force1]), throwsStateError);
    });
    test('Jugadas de tiempo exigen cronología confirmada', () {
      expect(() => state(outs: 1, first: true, third: true)
        .previewNoHitBattedBall(safeDestinations: {3: 4},
          retirements: [catchBall, tag1]), throwsStateError);
      final s = state(outs: 1, first: true, third: true)
        .previewNoHitBattedBall(safeDestinations: {3: 4},
          retirements: [catchBall, tag1], runsBeforeFinalOut: {});
      expect(s.awayRuns, 0);
    });
    test('No admite que anote un corredor posterior al retirado final', () {
      const tag3 = SwlBattedRetirement(3, 4, SwlBattedOutKind.tag);
      expect(() => state(outs: 2, second: true, third: true)
        .previewNoHitBattedBall(safeDestinations: {0: 1, 2: 4},
          retirements: [tag3], runsBeforeFinalOut: {2}), throwsStateError);
    });
  });
}
