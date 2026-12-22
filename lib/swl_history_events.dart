import 'swl_fielding_stats.dart';

bool swlIsAppealMarker(Object? type) =>
    type == 'BASE_APPEAL' || type == 'UNDO_APPEAL';

/// Resolve the restricted PF106-B/D append-only scoring overlay. Manager rows
/// carry score_overlay; spectator rows already carry the effective payload.
/// Neither appeal marker is a PA, pitch, run, or defensive out.
({List<Map<String, dynamic>> events, Set<String> unresolvedTeams})
swlEffectiveAppealEvents(
  Iterable<Map<String, dynamic>> input, int throughVersion,
) {
  final rows = input.where((row) {
    final version = swlHistoryVersion(row['version']);
    return version == null || version <= throughVersion;
  }).toList();
  final ordinary = rows.where((e) => !swlIsAppealMarker(e['event_type'])).toList();
  final byVersion = <int, Map<String, dynamic>>{};
  final duplicates = <int>{};
  for (final row in rows) {
    if (swlHistoryVersion(row['version']) case final int version) {
      if (byVersion.containsKey(version)) duplicates.add(version);
      byVersion[version] = row;
    }
  }
  final changes = <int, Map<String, dynamic>>{};
  final unresolved = <String>{};
  final badVersions = <int>{};
  void bad(Map<String, dynamic> marker, int? original) {
    if (marker['batting_team_id'] case final String team) unresolved.add(team);
    if (original != null) {
      badVersions.add(original);
      if (byVersion[original]?['batting_team_id'] case final String team) {
        unresolved.add(team);
      }
    }
  }
  final markers = rows.where((e) => swlIsAppealMarker(e['event_type'])).toList()
    ..sort((a,b) => (swlHistoryVersion(a['version']) ?? -1)
        .compareTo(swlHistoryVersion(b['version']) ?? -1));
  for (final marker in markers) {
    final data = marker['event_data'];
    final version = swlHistoryVersion(marker['version']);
    final original = data is Map ? swlHistoryVersion(data['appeal_original_version']) : null;
    final play = byVersion[original];
    if (data is! Map || original == null || version == null ||
        original < 1 || original >= version || duplicates.contains(version) ||
        duplicates.contains(original) || play == null ||
        play['event_type'] != 'COMPOUND_OUT' ||
        play['batting_team_id'] != marker['batting_team_id'] ||
        play['inning'] != marker['inning'] || play['is_top'] != marker['is_top'] ||
        (play['game_id'] != null && marker['game_id'] != null &&
          play['game_id'] != marker['game_id']) ||
        const {'EARLY_RETOUCH','MISSED_BASE'}.contains(data['appeal_kind']) == false ||
        data['appeal_removed_runs'] is! int ||
        (data['appeal_removed_runs'] as int) < 1 ||
        (data['appeal_removed_runs'] as int) > 4) {
      bad(marker, original);
      continue;
    }
    final prior = changes[original];
    if (marker['event_type'] == 'BASE_APPEAL') {
      if (prior != null || version != original + 1) {
        bad(marker,original);
      } else {
        changes[original] = marker;
      }
    } else {
      final applied = prior == null ? null : swlHistoryVersion(prior['version']);
      final priorData = prior?['event_data'];
      if (applied == null || prior?['event_type'] != 'BASE_APPEAL' ||
          version != applied + 1 ||
          swlHistoryVersion(data['appeal_applied_version']) != applied ||
          priorData is! Map || priorData['appeal_removed_runs'] != data['appeal_removed_runs'] ||
          priorData['appeal_kind'] != data['appeal_kind'] ||
          ((priorData['appeal_classification']=='HIT_TO_FC' || data['appeal_classification']=='HIT_TO_FC') &&
            priorData['appeal_classification'] != data['appeal_classification'])) {
        bad(marker,original);
      } else {
        changes[original] = marker;
      }
    }
  }
  bool scoresValid(Map d) {
    final runs = d['runs'], rbi = d['rbi'], scorers = d['scoring_player_ids'];
    return runs is int && runs >= 0 && runs <= 4 && rbi is int &&
      rbi >= 0 && rbi <= runs && scorers is List &&
      scorers.length == runs && scorers.every((v) => v is String && v.isNotEmpty) &&
      scorers.toSet().length == runs;
  }
  final effective = <Map<String, dynamic>>[];
  for (final play in ordinary) {
    final version = swlHistoryVersion(play['version']);
    final data = play['event_data'];
    final marker = changes[version];
    if (badVersions.contains(version) || data is! Map) {
      effective.add(play);
      continue;
    }
    if (marker == null) {
      if (data.containsKey('appeal_applied_version')) bad(play,version);
      effective.add(play);
      continue;
    }
    if (marker['event_type'] == 'UNDO_APPEAL') {
      // A projected stream after Undo must contain the restored original.
      if (data.containsKey('appeal_applied_version')) bad(play,version);
      effective.add({
        ...play, 'event_data': {...data,'compound_undo_available':false},
      });
      continue;
    }
    final m = marker['event_data'] as Map;
    final applied = swlHistoryVersion(marker['version']);
    final overlay = m['score_overlay'];
    if (data.containsKey('appeal_applied_version')) {
      // Already projected by the database; never subtract the second time.
      final classification = m['appeal_classification'];
      if (overlay != null || swlHistoryVersion(data['appeal_applied_version']) != applied ||
          !scoresValid(data) ||
          (data['sf'] == 1 && (data['runs'] == 0 || data['rbi'] == 0)) ||
          (classification != null && (
            const {'SF_TO_AB','HIT_TO_FC'}.contains(classification)==false ||
            data['ab'] != 1 || data['sf'] != 0 || data['runs'] != 0 || data['rbi'] != 0 ||
            (classification == 'HIT_TO_FC' &&
              (data['play_kind'] != 'FIELDER_CHOICE' || data['batter_base'] != 0))))) {
        bad(play,version);
      }
      effective.add({
        ...play, 'event_data': {...data,
          if(m['appeal_cl_scope']=='RETAINED_CLEAN_HALF') 'appeal_cl_scope':m['appeal_cl_scope'],
          if(m['appeal_cl_scope']=='RETAINED_CLEAN_HALF') 'appeal_cl_review':m['appeal_cl_review']},
      });
      continue;
    }
    final reclass = m['appeal_classification'];
    final isSfToAb = reclass == 'SF_TO_AB';
    final retired = data['retirements'];
    final confirmedSf = isSfToAb && overlay is Map &&
        m['appeal_review_other_unchanged'] == true &&
        data['sf'] == 1 && data['ab'] == 0 &&
        data['plate_appearance_completed'] == true &&
        retired is List && retired.isNotEmpty && retired.first is Map &&
        retired.first['source'] == 0 && retired.first['kind'] == 'CATCH' &&
        overlay['sf'] == 0 && overlay['ab'] == 1 &&
        overlay['runs'] == 0 && overlay['rbi'] == 0;
    final isHitToFc = reclass == 'HIT_TO_FC';
    final beforePitch = m['pitch_before'], afterPitch = m['pitch_after'];
    final confirmedHit = isHitToFc && overlay is Map &&
        m['appeal_force_confirmed'] == true &&
        m['appeal_review_other_unchanged'] == true &&
        m['appeal_kind'] == 'MISSED_BASE' &&
        data['play_kind'] == 'MIXED_BATTED' &&
        const [1,2,3].contains(data['batter_base']) &&
        data['ab'] == 1 && data['sf'] == 0 &&
        data['errors_added'] == 0 && data['outs_added'] == 1 &&
        data['plate_appearance_completed'] == true &&
        retired is List && retired.length == 1 && retired.first is Map &&
        retired.first['kind'] == 'TAG' &&
        overlay['play_kind'] == 'FIELDER_CHOICE' && overlay['batter_base'] == 0 &&
        overlay['runs'] == 0 && overlay['rbi'] == 0 &&
        beforePitch is Map && afterPitch is Map &&
        beforePitch['hits'] == 1 && afterPitch['hits'] == 0 &&
        beforePitch['version'] == version && afterPitch['version'] == version &&
        beforePitch['pitcher_id'] == data['pitcher_id'] &&
        beforePitch['outs'] == 1 && beforePitch['walks'] == 0 &&
        beforePitch['strikes_out'] == 0 &&
        beforePitch.length == afterPitch.length &&
        beforePitch.keys.every((key) => afterPitch.containsKey(key) &&
          (key == 'hits' || beforePitch[key] == afterPitch[key]));
    final forceScope = m['appeal_force_scope'];
    final confirmedForce = forceScope == 'FC_UNCHANGED' && overlay is Map &&
        m['appeal_force_confirmed'] == true &&
        m['appeal_review_other_unchanged'] == true &&
        m['appeal_kind'] == 'MISSED_BASE' &&
        data['play_kind'] == 'FIELDER_CHOICE' &&
        data['ab'] == 1 && data['sf'] == 0 &&
        (data['batter_base'] == null || data['batter_base'] == 0) &&
        (data['errors_added'] == null || data['errors_added'] == 0) &&
        overlay['runs'] == 0 && overlay['rbi'] == 0;
    final defenseAudit=m['appeal_defense_review'];
    final expectedErrors=data['errors_added'] ?? (data['play_kind']=='MIXED_BATTED'?null:0);
    final reviewedDefense=defenseAudit is Map && data['outs_added'] is int &&
        expectedErrors is int && defenseAudit['confirmed']==true &&
        swlReviewFieldingCredits(original:defenseAudit['before'], replacement:defenseAudit['after'],
          outs:data['outs_added'] as int, errors:expectedErrors)!=null;
    if(defenseAudit!=null && !reviewedDefense){
      bad(play,version);
      effective.add({...play,'event_data':{...data,'fielding_credits':[], 'swl_fielding_route':null}});
      continue;
    }
    const fields = {'runs','rbi','scoring_player_ids','runs_before_final_out',
      'rbi_sources','error_only_run_sources'};
    if (overlay is! Map || !scoresValid(data) || !scoresValid(overlay) ||
        (reclass != null && !confirmedSf && !confirmedHit) ||
        ((forceScope != null || m['appeal_force_confirmed'] != null) && !confirmedForce && !confirmedHit) ||
        overlay.keys.any((key) => !fields.contains(key) &&
          !(confirmedSf && (key == 'ab' || key == 'sf')) &&
          !(confirmedHit && (key == 'play_kind' || key == 'batter_base')) &&
          !(reviewedDefense && key=='swl_fielding_route' && overlay[key]==null)) ||
        (data['runs'] as int) - (overlay['runs'] as int) != m['appeal_removed_runs'] ||
        (overlay['rbi'] as int) > (data['rbi'] as int) ||
        (overlay['scoring_player_ids'] as List).any((v) =>
          !(data['scoring_player_ids'] as List).contains(v)) ||
        (data['sf'] == 1 && (overlay['runs'] == 0 || overlay['rbi'] == 0) && !confirmedSf)) {
      bad(play,version);
      effective.add(play);
      continue;
    }
    var validSources = true;
    for (final name in ['runs_before_final_out','rbi_sources','error_only_run_sources']) {
      final original = data[name], revised = overlay[name];
      if (original == null && revised == null) continue;
      if (original is! List || revised is! List ||
          revised.any((v) => v is! int || v < 0 || v > 3 || !original.contains(v)) ||
          revised.toSet().length != revised.length ||
          (name == 'runs_before_final_out' && revised.length != overlay['runs']) ||
          (name == 'rbi_sources' && revised.length != overlay['rbi'])) {
        validSources = false;
      }
    }
    if (!validSources) {
      bad(play,version);
      effective.add(play);
      continue;
    }
    effective.add({
      ...play, 'event_data': {...data,...overlay,
        'appeal_applied_version':applied,'compound_undo_available':false,
        if(m['appeal_cl_scope']=='RETAINED_CLEAN_HALF') 'appeal_cl_scope':m['appeal_cl_scope'],
        if(m['appeal_cl_scope']=='RETAINED_CLEAN_HALF') 'appeal_cl_review':m['appeal_cl_review']},
    });
  }
  return (events: effective, unresolvedTeams: unresolved);
}

String _appealRuns(Map data, {required bool undo}) {
  if (data['appeal_unreconciled'] == true) return 'Apelación pendiente de conciliación';
  final runs = data['appeal_removed_runs'];
  if (runs is! int || runs < 1 || runs > 4) {
    return undo ? 'Apelación deshecha' : 'Apelación defensiva';
  }
  return undo ? 'Apelación deshecha · $runs ${runs == 1 ? 'carrera restituida' : 'carreras restituidas'}'
      : 'Apelación defensiva · $runs ${runs == 1 ? 'carrera anulada' : 'carreras anuladas'}';
}

/// The server stores an uncaught third strike as a compound event:
/// one K, with zero or one actual out.
bool swlIsDroppedStrike(Object? type, Map data) =>
    type == 'COMPOUND_OUT' && data['play_kind'] == 'DROPPED_THIRD_STRIKE';

/// Versions of visible PF105 events used to reconcile per-pitch totals.
Set<int> swlDroppedStrikeVersions(Iterable<Map<String, dynamic>> events) {
  final reverted = <int>{
    for (final event in events)
      if (event['event_type'] == 'UNDO_OUT' && event['event_data'] is Map)
        if (swlHistoryVersion(event['event_data']['reverts_version']) case final int v) v,
  };
  return {
    for (final event in events)
      if (event['event_data'] case final Map data)
        if (swlIsDroppedStrike(event['event_type'], data))
          if (swlHistoryVersion(event['version']) case final int v when !reverted.contains(v)) v,
  };
}

/// A mixed batted ball stores the credited hit separately from final bases.
bool swlIsMixedBatted(Map data) => data['play_kind'] == 'MIXED_BATTED';

int swlMixedHitBases(Map data) {
  final bases = data['batter_base'];
  return swlIsMixedBatted(data) && bases is int && bases >= 1 && bases <= 3
      ? bases : 0;
}

(String, String) swlMixedHistoryLabel(Map data) {
  final bases = swlMixedHitBases(data);
  final error = data['errors_added'] == 1;
  final (notation, name) = switch (bases) {
    1 => ('H1', 'Sencillo'),
    2 => ('H2', 'Doble'),
    3 => ('H3', 'Triple'),
    _ => ('E', 'Error defensivo'),
  };
  return (error && bases > 0 ? '$notation+E' : notation,
      error && bases > 0 ? '$name + error defensivo' : name);
}

/// Compound outs use the same defensive double-play participation rule,
/// but a triple play must not be mislabeled as a double.
bool swlIsDoublePlayEvent(Object? type, Map data) =>
    type == 'DOUBLE_PLAY' || (type == 'COMPOUND_OUT' &&
      data['play_kind'] == 'DOUBLE_PLAY' && data['outs_added'] == 2);

bool swlCompoundBatterReached(Map data) {
  final safe = data['safe_destinations'];
  if (safe is! Map) return false;
  final destination = safe['0'];
  return destination is int && destination >= 1 && destination <= 4;
}

bool swlCompoundAtBat(Map data) =>
    data['plate_appearance_completed'] == true && data['ab'] == 1 && data['sf'] == 0;

bool swlCompoundSacrifice(Map data) =>
    data['plate_appearance_completed'] == true && data['ab'] == 0 && data['sf'] == 1;

String swlCompoundRetirementDetail(Map data) {
  final retirements = data['retirements'];
  if (retirements is! List) return '';
  final details = <String>[];
  for (final retirement in retirements) {
    if (retirement is! Map) return '';
    final source = switch (retirement['source']) {
      0 => 'bateador', 1 => 'corredor de 1B', 2 => 'corredor de 2B',
      3 => 'corredor de 3B', _ => null,
    };
    final destination = switch (retirement['at_base']) {
      0 => 'atrapada', 1 => 'primera', 2 => 'segunda',
      3 => 'tercera', 4 => 'home', _ => null,
    };
    if (source == null || destination == null) return '';
    details.add('$source: out en $destination');
  }
  final safe = data['safe_destinations'];
  if (swlCompoundBatterReached(data) && safe is Map) {
    details.add(safe['0'] == 4 ? 'bateador anota' : 'bateador a ${safe['0']}B');
  }
  return details.join(' · ');
}

/// A pitch is shown only if the stored event completed the plate appearance.
/// All other event types, including actions by runners, keep their entries.
bool swlIsHistoryPlay(Map<String, dynamic> event) {
  final type = event['event_type']?.toString().trim().toUpperCase();
  if (type == 'FOUL') return false;
  if (type != 'BALL' && type != 'STRIKE') return true;
  final data = event['event_data'];
  return data is Map && data['plate_appearance_completed'] == true;
}

int? swlHistoryVersion(Object? value) => int.tryParse('$value');

String? _historyType(Object? value) => value?.toString().trim().toUpperCase();

(String, String) swlHistoryLabel(
  Object? action,
  Map<dynamic, dynamic> data,
) => switch (_historyType(action)) {
  'HIT' => switch (int.tryParse('${data['batter_base']}')) {
    1 => ('H1', 'Sencillo'),
    2 => ('H2', 'Doble'),
    3 => ('H3', 'Triple'),
    4 => ('HR', 'Jonrón'),
    _ => ('H', 'Hit'),
  },
  'BALL' => ('BB', 'Base por bolas'),
  'STRIKE' => ('K', 'Ponche'),
  'OUT' => ('O', 'Out'),
  'SUBSTITUTION' => ('SUST', 'Sustitución'),
  'GHOST_RUNNER' => ('CF', 'Corredor fantasma en segunda'),
  'RUNNER_MOVE' => ('AV', 'Movimiento de corredor'),
  'RUNNER_OUT' => ('O', int.tryParse('${data['destination']}') == 0
      ? 'Out en Home' : 'Out del corredor'),
  'DOUBLE_PLAY' => ('DP', 'Doble play'),
  'COMPOUND_OUT' => switch (data['play_kind']) {
    'MIXED_BATTED' => swlMixedHistoryLabel(data),
    'DROPPED_THIRD_STRIKE' => switch (data['advance_cause']) {
      'WILD_PITCH' => ('K+WP', 'Tercer strike no retenido · WP'),
      'PASSED_BALL' => ('K+PB', 'Tercer strike no retenido · PB'),
      _ => ('K', 'Tercer strike no retenido'),
    },
    'FIELDER_CHOICE' => ('FC', 'Selección del fildeador'),
    'DOUBLE_PLAY' => ('DP', 'Doble play'),
    'TRIPLE_PLAY' => ('TP', 'Triple play'),
    'BATTED_OUT' when swlCompoundSacrifice(data) => ('SF', 'Fly de sacrificio'),
    'BATTED_OUT' => ('O', 'Out'),
    _ => ('O', 'Jugada compuesta'),
  },
  'SACRIFICE_FLY' => ('SF', 'Fly de sacrificio'),
  'BASE_APPEAL' => ('AP', _appealRuns(data, undo:false)),
  'UNDO_APPEAL' => ('AP↶', _appealRuns(data, undo:true)),
  'RUN' => ('CARRERA', 'Carrera registrada'),
  'ERROR' => ('E', 'Error registrado'),
  _ => ('JUGADA', 'Evento del partido'),
};

String swlHistoryUndoLabel(
  Map<dynamic, dynamic> data,
  Map<String, dynamic>? original,
) {
  final type = _historyType(original?['event_type'] ?? data['reverts_type']);
  final originalData = original?['event_data'];
  final (notation, label) = swlHistoryLabel(
    type, originalData is Map ? originalData : const {},
  );
  if (notation == 'JUGADA') return 'Jugada anulada';
  if (type == 'BALL') return '$label anulada';
  if (type == 'SUBSTITUTION') return '$label anulada';
  if (type == 'RUN') return 'Carrera anulada';
  if (originalData is Map && swlIsDroppedStrike(type, originalData)) return 'Ponche no retenido anulado';
  if (type == 'COMPOUND_OUT' && originalData is Map && swlIsMixedBatted(originalData)) return 'Jugada mixta anulada';
  if (type == 'COMPOUND_OUT' && notation == 'FC') return '$label anulada';
  return '$label anulado';
}

/// Ordinary hit reversal is advertised only when the server captured the prior state.
bool swlIsCapturedHitUndo(Map<String, dynamic>? event) {
  final data = event?['event_data'];
  return _historyType(event?['event_type']) == 'HIT' &&
      data is Map && data['hit_undo_available'] == true;
}

bool swlIsCapturedCompoundUndo(Map<String, dynamic>? event) {
  final data = event?['event_data'];
  return _historyType(event?['event_type']) == 'COMPOUND_OUT' &&
      data is Map && data['compound_undo_available'] == true;
}

/// Administrative cancellation decisions never identify the play to reverse.
/// The server validates any intervening versions before reversing a double play.
Map<String, dynamic>? swlLastUndoEvent(
  Iterable<Map<String, dynamic>> events,
  int gameVersion,
) {
  Map<String, dynamic>? last;
  var lastVersion = -1;
  for (final event in events) {
    final type = _historyType(event['event_type']);
    if (type == 'CANCEL_REQUEST' || type == 'CANCEL_REJECT') continue;
    final version = swlHistoryVersion(event['version']);
    if (version == null || version > gameVersion || version < lastVersion) {
      continue;
    }
    last = event;
    lastVersion = version;
  }
  if (last == null) return null;
  final type = _historyType(last['event_type']);
  final data = last['event_data'];
  if (((swlIsCapturedHitUndo(last) || swlIsCapturedCompoundUndo(last)) && lastVersion == gameVersion) ||
      type == 'DOUBLE_PLAY' ||
      (const {'HIT', 'ERROR', 'RUNNER_OUT', 'SACRIFICE_FLY', 'STRIKE'}.contains(type) &&
          data is Map && data['third_out_undo_available'] == true) ||
      (type == 'OUT' && data is Map && data['scope'] == 'basic_counters')) {
    return last;
  }
  return null;
}


/// Remove reverted versions from presentation while keeping the audit events
/// available to callers that reconcile official statistics or Undo.
List<Map<String, dynamic>> swlVisibleHistory(
  Iterable<Map<String, dynamic>> events,
  int officialVersion,
) {
  final rows = events.where((event) {
    final version = swlHistoryVersion(event['version']);
    return version == null || version <= officialVersion;
  }).toList();
  final reverted = <int>{
    for (final event in rows)
      if (_historyType(event['event_type']) == 'UNDO_OUT')
        if (event['event_data'] case final Map data)
          if (swlHistoryVersion(data['reverts_version']) case final int version)
            version,
  };
  final effective = swlEffectiveAppealEvents(rows, officialVersion);
  final corrected = {
    for (final row in effective.events)
      if (row['event_type'] == 'COMPOUND_OUT' && swlHistoryVersion(row['version']) != null)
        swlHistoryVersion(row['version']):row,
  };
  return [
    for (final event in rows)
      if (_historyType(event['event_type']) != 'UNDO_OUT' &&
          !reverted.contains(swlHistoryVersion(event['version'])) &&
          swlIsHistoryPlay(event))
        swlIsAppealMarker(event['event_type']) &&
            effective.unresolvedTeams.contains(event['batting_team_id']) ?
          {...event,'event_data':{
            if(event['event_data'] case final Map data) ...data,
            'appeal_unreconciled':true,
          }} : event['event_type'] == 'COMPOUND_OUT' ?
            corrected[swlHistoryVersion(event['version'])] ?? event : event,
  ];
}


String? swlHistoryFieldingRoute(Object? value) {
  const positions = {
    'P': 1, 'C': 2, '1B': 3, '2B': 4, '3B': 5, 'SS': 6,
    'LF': 7, 'CF': 8, 'RF': 9, 'SF': 10,
  };
  if (value is! List || value.isEmpty || value.length > positions.length ||
      value.any((position) => !positions.containsKey(position))) return null;
  return value.map((position) => positions[position]).join('-');
}
