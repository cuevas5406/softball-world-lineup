import 'swl_accumulated_stats.dart';
import 'swl_game_box_data.dart';

/// Calcula la clasificación usando los mismos créditos comprobados que el Box Score.
/// No publica premios ni sustituye un dato desconocido por cero.
class SwlLivePitchingAccumulator {
  final _games = <String>{};
  final _credits = <(String, String, String)>{};
  final _players = <String, String>{};
  final _totals = <String, _PitchTotals>{};
  final _pendingTeamGames = <(String, String)>{};

  void addPlayer(String id, String name) {
    if (id.isEmpty || name.trim().isEmpty) throw const FormatException('Identidad deportiva inválida');
    final previous = _players[id];
    if (previous != null && previous != name) throw StateError('Identidad deportiva cambió');
    _players[id] = name;
  }

  void addCredit(SwlAwardPitchingCredit row) {
    if (row.status != 'OFFICIAL') return;
    if (!_credits.add((row.gameId,row.teamId,row.playerId))) {
      throw StateError('Crédito de pitcheo duplicado');
    }
    _totals.putIfAbsent(row.playerId, _PitchTotals.new).add(row);
  }

  void addGame(Map<String,dynamic> source, Set<String> scope) {
    final game = SwlOfficialStatsGame.fromJson(source);
    if (game.game['status'] != 'OFFICIAL' ||
        !_games.add(game.id) || scope.isEmpty ||
        !game.teams.toSet().containsAll(scope)) {
      throw StateError('Partido fuera del ranking o duplicado');
    }
    final box = game.box;
    for (final team in scope) {
      final offense = team == game.game['home_team_id'] ? 'away' : 'home';
      final opponentRecordedOffense = swlStat(game.game['${offense}_runs']) > 0 ||
          swlStat(game.game['${offense}_hits']) > 0;
      if (box.hasUnattributedAwardPitching(team) ||
          ((box.pitching[team]?.isEmpty ?? true) && opponentRecordedOffense)) {
        _pendingTeamGames.add((game.id,team));
      }
    }
    for (final row in box.awardPitchingCredits) {
      if (!scope.contains(row.teamId)) continue;
      // Unassigned plays may belong to any pitcher on this team. Do not
      // award a favorable incomplete line to a candidate.
      if (_pendingTeamGames.contains((game.id,row.teamId))) {
        addCredit((gameId:row.gameId, teamId:row.teamId, playerId:row.playerId,
          status:row.status, outs:null, hits:null, walks:null,
          strikeouts:null, earnedRuns:null));
      } else {
        addCredit(row);
      }
    }
  }

  Map<String,dynamic> result({required int limit}) {
    if (![5,10,20,50,100].contains(limit)) throw ArgumentError('Límite inválido');
    final complete = <_PitchCandidate>[];
    int pending = 0;
    for (final entry in _totals.entries) {
      if (!_players.containsKey(entry.key)) continue;
      final total = entry.value;
      if (total.outs == null) {
        pending++;
        continue;
      }
      if (total.games.length < 3 || total.outs! < 27) continue;
      if (total.hits == null || total.walks == null ||
          total.strikeouts == null || total.earnedRuns == null) {
        pending++;
        continue;
      }
      complete.add(_PitchCandidate(entry.key, _players[entry.key]!, total));
    }
    // Equivalente a puntaje.mjs: percentil medio de empates, ponderaciones
    // EFE 35, WHIP 30, K/IP 20, outs 15. La CL se usa para calcular EFE.
    // Ordenar cada categoría evita las comparaciones O(n²).
    for (final (metric, weight, ascending) in [
      (0,35,true),(1,30,true),(2,20,false),(3,15,false),
    ]) {
      final ranked = [...complete]..sort((a,b) {
        final cmp = a.metric(metric).compareTo(b.metric(metric));
        return ascending ? cmp : -cmp;
      });
      var start = 0;
      while (start < ranked.length) {
        var end = start+1;
        while (end < ranked.length &&
            ranked[start].metric(metric).compareTo(ranked[end].metric(metric)) == 0) {
          end++;
        }
        final units = ranked.length == 1 ? 2 : 2*(ranked.length-end)+(end-start-1);
        for (var i=start;i<end;i++) {
          ranked[i].units += weight*units;
        }
        start=end;
      }
    }
    int compare(_PitchCandidate a,_PitchCandidate b) {
      var cmp = b.units.compareTo(a.units);
      if (cmp != 0) return cmp;
      cmp = a.metric(0).compareTo(b.metric(0));
      if (cmp != 0) return cmp;
      cmp = a.metric(1).compareTo(b.metric(1));
      if (cmp != 0) return cmp;
      return b.total.outs!.compareTo(a.total.outs!);
    }
    complete.sort((a,b) {
      final cmp=compare(a,b);
      return cmp == 0 ? a.id.compareTo(b.id) : cmp;
    });
    var place=0;
    final denominator=2*(complete.length>1?complete.length-1:1);
    final rows=<Map<String,dynamic>>[];
    for (var i=0;i<complete.length;i++) {
      final row=complete[i];
      if (i==0 || compare(complete[i-1],row)!=0) place=i+1;
      if (place>limit) break;
      rows.add({
        'place':place,'playerId':row.id,'name':row.name,
        'score':row.units/denominator,'stats':row.total.stats,
      });
    }
    return {
      'state':'LIVE','revision':0,'positions':rows,
      'pendingPlayers':pending,'pendingTeamGames':_pendingTeamGames.length,
    };
  }
}

class _PitchTotals {
  final games=<String>{};
  int? outs=0,hits=0,walks=0,strikeouts=0,earnedRuns=0;
  int? _sum(int? total,int? value) =>
      total == null || value == null || value<0 ? null : total+value;
  void add(SwlAwardPitchingCredit r) {
    games.add(r.gameId);
    outs=_sum(outs,r.outs);
    hits=_sum(hits,r.hits);
    walks=_sum(walks,r.walks);
    strikeouts=_sum(strikeouts,r.strikeouts);
    earnedRuns=_sum(earnedRuns,r.earnedRuns);
  }
  Map<String,dynamic> get stats => {
    'games':games.length,'outs':outs,'hitsAllowed':hits,'walks':walks,
    'strikeouts':strikeouts,'earnedRuns':earnedRuns,
    'era':earnedRuns!*3*SwlGameBoxData.pitchingEraInnings/outs!,
    'whip':(hits!+walks!)*3/outs!,
  };
}

class _PitchCandidate {
  _PitchCandidate(this.id,this.name,this.total);
  final String id,name;
  final _PitchTotals total;
  int units=0;
  _Ratio metric(int index) => switch(index) {
    0 => _Ratio(total.earnedRuns!*3*SwlGameBoxData.pitchingEraInnings,total.outs!),
    1 => _Ratio((total.hits!+total.walks!)*3,total.outs!),
    2 => _Ratio(total.strikeouts!*3,total.outs!),
    _ => _Ratio(total.outs!,1),
  };
}

class _Ratio {
  const _Ratio(this.numerator,this.denominator);
  final int numerator,denominator;
  int compareTo(_Ratio other) =>
    (BigInt.from(numerator)*BigInt.from(other.denominator)).compareTo(
      BigInt.from(other.numerator)*BigInt.from(denominator));
}
