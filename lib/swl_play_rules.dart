/// Tipo de retiro adjudicado por el anotador; no se deduce del recorrido.
enum SwlBattedOutKind { force, batterBeforeFirst, tag, catchBall }

/// Origen 0 = bateador; 1/2/3 = corredor que ocupaba esa base.
class SwlBattedRetirement {
  final int source;
  final int atBase; // 1/2/3/4 (home); 0 solo para elevado atrapado.
  final SwlBattedOutKind kind;
  const SwlBattedRetirement(this.source, this.atBase, this.kind);
}

/// Motor puro para previsualizar jugadas antes de enviarlas a LAB.
/// No modifica Supabase y NO reemplaza la validación transaccional del servidor.
class SwlPlayState {
  final int balls, strikes, outs, inning, homeRuns, awayRuns;
  final bool isTop, first, second, third;
  const SwlPlayState({required this.balls, required this.strikes,
    required this.outs, required this.inning, required this.homeRuns,
    required this.awayRuns, required this.isTop, required this.first,
    required this.second, required this.third});

  SwlPlayState copy({int? balls, int? strikes, int? outs, int? inning,
    int? homeRuns, int? awayRuns, bool? isTop, bool? first,
    bool? second, bool? third}) => SwlPlayState(
      balls: balls ?? this.balls, strikes: strikes ?? this.strikes,
      outs: outs ?? this.outs, inning: inning ?? this.inning,
      homeRuns: homeRuns ?? this.homeRuns, awayRuns: awayRuns ?? this.awayRuns,
      isTop: isTop ?? this.isTop, first: first ?? this.first,
      second: second ?? this.second, third: third ?? this.third);

  /// Verifica invariantes antes de simular una jugada local.
  /// El servidor sigue siendo la autoridad para registrar el resultado.
  void _validateGameState() {
    if (balls < 0 || balls > 3 || strikes < 0 || strikes > 2 ||
        outs < 0 || outs > 2 || inning < 1 ||
        homeRuns < 0 || awayRuns < 0) {
      throw StateError('Estado de partido inválido');
    }
  }

  /// Cuarta bola: solo avanzan los corredores forzados.
  SwlPlayState walk() {
    _validateGameState();
    if (balls != 3) throw StateError('El boleto requiere tres bolas previas');
    final scores = first && second && third ? 1 : 0;
    return copy(balls: 0, strikes: 0, first: true,
      second: first || second, third: (first && second) || third,
      homeRuns: homeRuns + (!isTop ? scores : 0),
      awayRuns: awayRuns + (isTop ? scores : 0));
  }

  /// Hit con destinos explícitos para los corredores presentes.
  /// 0 = anota, 1/2/3 = base y -2/-3/-4 = out en segunda, tercera o home.
  /// Solo se adjudican carreras en un tercer out de tiempo confirmado.
  /// Esta previsualización no sustituye la operación atómica del servidor.
  SwlPlayState hit({required int batterBase, int? firstTo,
    int? secondTo, int? thirdTo, bool countRunsOnThirdOut = false}) {
    _validateGameState();
    if (batterBase < 1 || batterBase > 4) {
      throw ArgumentError.value(batterBase, 'batterBase', 'Base del bateador inválida.');
    }
    final moves = [firstTo, secondTo, thirdTo];
    final bases = [first, second, third];
    final outCount = moves.whereType<int>().where((d) => d < 0).length;
    if (outs + outCount > 3) throw StateError('La jugada supera los tres outs.');
    if (batterBase == 4 && moves.whereType<int>().any((d) => d != 0)) {
      throw StateError('En un jonrón todos los corredores anotan.');
    }
    final occupied = <int>{if (batterBase < 4) batterBase};
    var previous = batterBase;
    var runs = batterBase == 4 ? 1 : 0;
    for (var i = 0; i < moves.length; i++) {
      final dest = moves[i];
      if (bases[i] != (dest != null)) throw StateError('Indica cada avance.');
      if (dest == null) continue;
      if (dest > 3) throw ArgumentError.value(dest, 'dest', 'Destino inválido.');
      if (dest < 0) {
        if (-dest <= i + 1 || -dest > 4) throw StateError('Base del out inválida.');
        continue;
      }
      if (dest == 0) {
        previous = 4;
        runs++;
      } else {
        final minimum = i + 1 + ((i == 0 || (first && (i == 1 || second))) ? 1 : 0);
        if (dest < minimum || dest > 3 || dest < previous || !occupied.add(dest)) {
          throw StateError('Avance, orden o base de destino inválidos.');
        }
        previous = dest;
      }
    }
    final terminal = outs + outCount == 3;
    if (terminal) {
      final retired = moves.indexWhere((dest) => dest != null && dest < 0);
      final forced = moves[retired] == -(retired + 2) &&
          (retired == 0 || (first && (retired == 1 || second)));
      runs = countRunsOnThirdOut && outCount == 1 && !forced
          ? moves.skip(retired + 1).where((dest) => dest == 0).length : 0;
    }
    return copy(balls: 0, strikes: 0, outs: terminal ? 0 : outs + outCount,
      inning: terminal && !isTop ? inning + 1 : inning,
      isTop: terminal ? !isTop : isTop,
      first: !terminal && occupied.contains(1),
      second: !terminal && occupied.contains(2),
      third: !terminal && occupied.contains(3),
      homeRuns: homeRuns + (isTop ? 0 : runs),
      awayRuns: awayRuns + (isTop ? runs : 0));
  }

  /// Avance de corredores sin bateador (robo, wild pitch, passed ball).
  /// 0 = anota; 1/2/3 = nueva base. Los corredores que no avanzan
  /// pueden conservar su base. El tipo oficial de jugada lo determina
  /// el anotador y deberá validarse en el servidor.
  SwlPlayState advanceRunners({int? firstTo, int? secondTo, int? thirdTo}) {
    _validateGameState();
    if (outs < 0 || outs > 2 || balls < 0 || balls > 3 ||
        strikes < 0 || strikes > 2) {
      throw StateError('Conteo de partido inválido');
    }
    if (first != (firstTo != null) || second != (secondTo != null) ||
        third != (thirdTo != null)) {
      throw StateError('Debe indicarse destino para cada corredor presente');
    }
    final moves = <int, int>{
      if (firstTo != null) 1: firstTo,
      if (secondTo != null) 2: secondTo,
      if (thirdTo != null) 3: thirdTo,
    };
    for (final entry in moves.entries) {
      if (entry.value != 0 &&
          (entry.value < entry.key || entry.value > 3)) {
        throw StateError('Destino de corredor inválido');
      }
    }
    // Un corredor no puede rebasar al corredor que va delante.
    var previousDestination = 4;
    for (final base in [3, 2, 1]) {
      final destination = moves[base];
      if (destination == null) continue;
      final effectiveDestination = destination == 0 ? 4 : destination;
      if (effectiveDestination > previousDestination ||
          (effectiveDestination == previousDestination && effectiveDestination != 4)) {
        throw StateError('Los corredores no pueden rebasarse ni ocupar la misma base');
      }
      previousDestination = effectiveDestination;
    }
    final occupied = moves.values.where((v) => v != 0).toList();
    if (occupied.toSet().length != occupied.length) {
      throw StateError('Dos corredores no pueden ocupar la misma base');
    }
    final runs = moves.values.where((v) => v == 0).length;
    return copy(first: occupied.contains(1),
      second: occupied.contains(2), third: occupied.contains(3),
      homeRuns: homeRuns + (isTop ? 0 : runs),
      awayRuns: awayRuns + (isTop ? runs : 0));
  }

  /// Elevado de sacrificio: el bateador es out y los corredores pueden
  /// avanzar o anotar. Si es el tercer out, no se contabilizan carreras
  /// en esta previsualización (no modela apelaciones ni jugadas de tiempo).
  /// Destino 0 = anota; 1,2,3 = base; se debe informar cada corredor.
  SwlPlayState sacrificeFly({int? firstTo, int? secondTo, int? thirdTo}) {
    _validateGameState();
    if (outs < 0 || outs > 2) throw StateError('Outs inválidos');
    // Mismo contrato que swl_v56_special_play: sacrificio con corredor
    // anotando desde tercera y menos de dos outs.
    if (outs >= 2 || !third || thirdTo != 0) {
      throw StateError('El sacrificio requiere corredor en tercera, carrera y menos de dos outs');
    }
    if (first != (firstTo != null) || second != (secondTo != null) ||
        third != (thirdTo != null)) {
      throw StateError('Debe indicarse destino para cada corredor presente');
    }
    final moves = <int, int>{
      if (firstTo != null) 1: firstTo,
      if (secondTo != null) 2: secondTo,
      if (thirdTo != null) 3: thirdTo,
    };
    for (final e in moves.entries) {
      if (e.value != 0 && (e.value < e.key || e.value > 3)) {
        throw StateError('Destino inválido');
      }
    }
    // Comprobar también el orden físico de los corredores, como hace el RPC.
    // Dos corredores pueden anotar, pero uno de atrás no puede adelantar
    // a otro que permanece en base (p. ej., 1B -> home y 2B -> 2B).
    var previousDestination = 4;
    for (final base in [3, 2, 1]) {
      final destination = moves[base];
      if (destination == null) continue;
      final effectiveDestination = destination == 0 ? 4 : destination;
      if (effectiveDestination > previousDestination ||
          (effectiveDestination == previousDestination && effectiveDestination != 4)) {
        throw StateError('Los corredores no pueden rebasarse ni ocupar la misma base');
      }
      previousDestination = effectiveDestination;
    }
    final occupied = moves.values.where((d) => d != 0).toList();
    if (occupied.toSet().length != occupied.length) {
      throw StateError('Dos corredores en una base');
    }
    final runs = moves.values.where((d) => d == 0).length;
    return copy(balls: 0, strikes: 0, outs: outs + 1,
      first: occupied.contains(1), second: occupied.contains(2),
      third: occupied.contains(3),
      homeRuns: homeRuns + (isTop ? 0 : runs),
      awayRuns: awayRuns + (isTop ? runs : 0));
  }

  /// Corredor retirado intentando avanzar (caught stealing/pickoff).
  /// [base] indica la base que ocupaba: 1, 2 o 3.
  /// El turno del bateador continúa con el mismo conteo, salvo que sea
  /// el tercer out, en cuyo caso se cambia de mitad de entrada.
  /// No permite sumar carreras simultáneas: esas jugadas requieren un
  /// evento compuesto y adjudicación específica del anotador.
  SwlPlayState runnerOut({required int base}) {
    _validateGameState();
    if (base < 1 || base > 3) {
      throw ArgumentError.value(base, 'base', 'Base inválida');
    }
    if (outs < 0 || outs > 2) throw StateError('Outs inválidos');
    final occupied = base == 1 ? first : base == 2 ? second : third;
    if (!occupied) throw StateError('No hay corredor en esa base');
    if (outs == 2) {
      return copy(balls: 0, strikes: 0, outs: 0,
        inning: isTop ? inning : inning + 1, isTop: !isTop,
        first: false, second: false, third: false);
    }
    return copy(outs: outs + 1,
      first: base == 1 ? false : first,
      second: base == 2 ? false : second,
      third: base == 3 ? false : third);
  }

  /// Candidato de previsualización para batazos sin hit ni error:
  /// selección del fildeador y retiros múltiples, con o sin bateador a salvo.
  /// No es un RPC ni habilita estas acciones en la pizarra LAB.
  /// [safeDestinations] usa origen 0= bateador, 1/2/3= base inicial;
  /// destino 1/2/3= base final, 4=home. Los retirados no figuran allí.
  /// [retirements] está ordenado cronológicamente. En una jugada de
  /// tiempo terminal se exige identificar quién pisó home antes del out.
  /// No cubre apelaciones, interferencias ni carreras anuladas posteriores.
  SwlPlayState previewNoHitBattedBall({
    required Map<int, int> safeDestinations,
    required List<SwlBattedRetirement> retirements,
    Set<int>? runsBeforeFinalOut,
  }) {
    _validateGameState();
    final participants = <int>{0, if (first) 1, if (second) 2, if (third) 3};
    if (retirements.isEmpty || outs + retirements.length > 3) {
      throw StateError('Cantidad de outs inválida');
    }
    final retired = <int>{};
    for (final out in retirements) {
      if (!participants.contains(out.source) || retired.contains(out.source)) {
        throw StateError('Retiro de participante inválido o duplicado');
      }
      switch (out.kind) {
        case SwlBattedOutKind.catchBall:
          if (out.source != 0 || out.atBase != 0 || retired.isNotEmpty) {
            throw StateError('La atrapada debe retirar primero al bateador');
          }
          break;
        case SwlBattedOutKind.batterBeforeFirst:
          if (out.source != 0 || out.atBase != 1) {
            throw StateError('Out del bateador antes de primera inválido');
          }
          break;
        case SwlBattedOutKind.force:
          if (out.source == 0 || out.atBase != out.source + 1) {
            throw StateError('Base del out forzado inválida');
          }
          for (var trailing = 0; trailing < out.source; trailing++) {
            if (!participants.contains(trailing) || retired.contains(trailing)) {
              throw StateError('La fuerza no existe o fue eliminada');
            }
          }
          break;
        case SwlBattedOutKind.tag:
          if (out.atBase < 1 || out.atBase > 4 ||
              out.atBase < out.source) {
            throw StateError('Out por toque inválido');
          }
          break;
      }
      retired.add(out.source);
    }
    final remaining = participants.difference(retired);
    if (safeDestinations.length != remaining.length ||
        !remaining.containsAll(safeDestinations.keys)) {
      throw StateError('Indique el destino de cada participante no retirado');
    }
    final occupied = <int>{};
    final scoring = <int>{};
    var previous = 0;
    for (var source = 0; source <= 3; source++) {
      final dest = safeDestinations[source];
      if (dest == null) continue;
      if (dest < 1 || dest < source || dest > 4 || dest < previous ||
          (dest != 4 && !occupied.add(dest))) {
        throw StateError('Destino inválido, base duplicada o corredor rebasado');
      }
      previous = dest;
      if (dest == 4) scoring.add(source);
    }
    final terminal = outs + retirements.length == 3;
    var runs = scoring.length;
    if (terminal) {
      final last = retirements.last;
      if (last.kind == SwlBattedOutKind.force ||
          last.kind == SwlBattedOutKind.batterBeforeFirst ||
          last.kind == SwlBattedOutKind.catchBall) {
        if (runsBeforeFinalOut != null && runsBeforeFinalOut.isNotEmpty) {
          throw StateError('El tercer out impide contabilizar carreras');
        }
        runs = 0;
      } else {
        if (runsBeforeFinalOut == null ||
            !scoring.containsAll(runsBeforeFinalOut) ||
            runsBeforeFinalOut.any((source) => source <= last.source)) {
          throw StateError('Confirme las carreras válidas anteriores al tercer out');
        }
        if (runsBeforeFinalOut.any((source) => scoring.any((ahead) =>
            ahead > source && !runsBeforeFinalOut.contains(ahead)))) {
          throw StateError('Las carreras deben respetar el orden de corredores');
        }
        runs = runsBeforeFinalOut.length;
      }
    } else if (runsBeforeFinalOut != null) {
      throw StateError('La confirmación de tiempo requiere tercer out');
    }
    return copy(
      balls: 0, strikes: 0, outs: terminal ? 0 : outs + retirements.length,
      inning: terminal && !isTop ? inning + 1 : inning,
      isTop: terminal ? !isTop : isTop,
      first: !terminal && occupied.contains(1),
      second: !terminal && occupied.contains(2),
      third: !terminal && occupied.contains(3),
      homeRuns: homeRuns + (isTop ? 0 : runs),
      awayRuns: awayRuns + (isTop ? runs : 0),
    );
  }

  /// Doble play sencillo: bateador y UN corredor existente son retirados.
  /// No incluye avances ni carreras, ni pretende modelar todas las variantes
  /// de doble matanza (por ejemplo, dos corredores retirados).
  SwlPlayState batterRunnerDoublePlay({required int runnerBase}) {
    _validateGameState();
    if (runnerBase < 1 || runnerBase > 3) {
      throw ArgumentError.value(runnerBase, 'runnerBase', 'Base inválida');
    }
    if (outs < 0 || outs > 2) throw StateError('Outs inválidos');
    if (outs == 2) throw StateError('Con dos outs no pueden registrarse dos outs nuevos');
    final occupied = runnerBase == 1 ? first : runnerBase == 2 ? second : third;
    if (!occupied) throw StateError('No hay corredor en la base indicada');
    if (outs == 1) {
      return copy(balls: 0, strikes: 0, outs: 0,
        inning: isTop ? inning : inning + 1, isTop: !isTop,
        first: false, second: false, third: false);
    }
    return copy(balls: 0, strikes: 0, outs: 2,
      first: runnerBase == 1 ? false : first,
      second: runnerBase == 2 ? false : second,
      third: runnerBase == 3 ? false : third);
  }

  /// Tercer strike: ponche, con cambio de mitad en el tercer out.
  /// No contempla tercer strike no retenido; requiere evento separado.
  SwlPlayState strikeout() {
    _validateGameState();
    if (strikes != 2) throw StateError('El ponche requiere dos strikes previos');
    return _batterOut();
  }

  /// Retira al bateador y limpia las bases si termina la media entrada.
  SwlPlayState batterOut() {
    _validateGameState();
    return _batterOut();
  }

  SwlPlayState _batterOut() {
    if (outs < 2) return copy(balls: 0, strikes: 0, outs: outs + 1);
    return copy(balls: 0, strikes: 0, outs: 0,
      inning: isTop ? inning : inning + 1, isTop: !isTop,
      first: false, second: false, third: false);
  }
}
