import 'swl_player_positions.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Lectura de fichajes activos. No concede permisos ni altera el roster.
class SwlRosterPlayer {
  final String playerId;
  final String universalId;
  final String name;
  final String number;
  final String position;
  final String secondaryPosition;
  String get positionLabel => swlPositionLabel(position, secondaryPosition);
  final bool isRefuerzo;

  const SwlRosterPlayer({
    required this.playerId,
    required this.universalId,
    required this.name,
    required this.number,
    required this.position,
    required this.isRefuerzo,
    this.secondaryPosition = '',
  });

  factory SwlRosterPlayer.fromRows(
    Map<String, dynamic> roster,
    Map<String, dynamic> player,
  ) {
    final id = player['id']?.toString() ?? '';
    if (id.isEmpty || roster['player_id']?.toString() != id) {
      throw StateError('ROSTER_PLAYER_MISMATCH');
    }
    final name = [player['first_name'], player['last_name']]
        .map((part) => part?.toString().trim() ?? '')
        .where((part) => part.isNotEmpty)
        .join(' ');
    return SwlRosterPlayer(
      playerId: id,
      universalId: player['universal_id']?.toString() ?? '',
      name: name.isEmpty ? 'Sin nombre' : name,
      number: player['jersey_number']?.toString() ?? '',
      position: player['primary_position']?.toString() ?? '',
      secondaryPosition: player['secondary_position']?.toString() ?? '',
      isRefuerzo: roster['is_refuerzo'] == true,
    );
  }
}

class SwlRosterRepository {
  final SupabaseClient client;
  const SwlRosterRepository(this.client);

  Future<List<Map<String, dynamic>>> officialRows(String teamId) async {
    if (teamId.isEmpty) throw ArgumentError('TEAM_ID_REQUIRED');
    try {
      final rows = await client.rpc('swl_v59_official_roster', params: {
        'p_team_id': teamId,
      }).timeout(const Duration(seconds: 8));
      final official = List<Map<String, dynamic>>.from(rows as List);
      if (official.isNotEmpty) return official;
      final canManage = await client.rpc('swl_can_manage_roster',
        params: {'p_team_id': teamId}).timeout(const Duration(seconds: 8));
      if (canManage != true) return official;
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202' && error.code != '42883') rethrow;
    }
    final rows = List<Map<String, dynamic>>.from(await client.rpc(
      'swl_get_team_roster', params: {'p_team_id': teamId},
    ).timeout(const Duration(seconds: 8)) as List);
    if (rows.isEmpty && await client.rpc('swl_can_manage_roster',
        params: {'p_team_id': teamId}).timeout(const Duration(seconds: 8)) == true) {
      return _activeRosterRows(teamId);
    }
    final positions = await verifiedPositions(teamId: teamId);
    final legacy = positions == null ? await secondaryPositions(
      rows.map((row) => (row['player_id'] ?? row['id_player'])?.toString()).whereType<String>(),
    ) : const <String, String?>{};
    return [
      for (final row in rows)
        {
          ...row,
          'player_id': row['player_id'] ?? row['id_player'],
          ...?positions?[(row['player_id'] ?? row['id_player'])?.toString()],
          if (legacy.containsKey((row['player_id'] ?? row['id_player'])?.toString()))
            'secondary_position': legacy[(row['player_id'] ?? row['id_player'])?.toString()],
        },
    ];
  }

  Future<List<SwlRosterPlayer>> officialPlayers(String teamId) async => [
    for (final row in await officialRows(teamId))
      SwlRosterPlayer.fromRows(row, {...row, 'id': row['player_id']}),
  ];

  /// Consulta por roster autorizado o, sin equipo, por la identidad propia.
  Future<Map<String, Map<String, dynamic>>?> verifiedPositions({String? teamId}) async {
    try {
      final rows = await client.rpc('swl_v59_player_positions', params: {
        if (teamId != null) 'p_team': teamId,
      }).timeout(const Duration(seconds: 8));
      return {
        for (final row in rows as List)
          if (row is Map && row['player_id'] is String)
            row['player_id'] as String: Map<String, dynamic>.from(row),
      };
    } on PostgrestException catch (e) {
      if (const {'PGRST202', '42883', '42501'}.contains(e.code)) return null;
      rethrow;
    }
  }

  Future<Map<String, String?>> secondaryPositions(Iterable<String> ids) async {
    final playerIds = ids.toSet().toList();
    if (playerIds.isEmpty) return {};
    try {
      final rows = await client
          .from('players')
          .select('id,secondary_position')
          .inFilter('id', playerIds)
          .timeout(const Duration(seconds: 8));
      return {
        for (final row in rows)
          row['id'].toString(): row['secondary_position']?.toString(),
      };
    } on PostgrestException catch (e) {
      if (e.code == '42501' ||
          (e.code == '42703' && e.message.contains('secondary_position'))) {
        return {};
      }
      rethrow;
    }
  }

  /// Consulta separada para evitar depender de relaciones PostgREST inferidas.
  /// Solo rosters no retirados; conserva UUID para futuras alineaciones.
  Future<List<SwlRosterPlayer>> activePlayers(String teamId) async => [
    for (final row in await _activeRosterRows(teamId))
      SwlRosterPlayer.fromRows(row, {...row, 'id': row['player_id']}),
  ];

  Future<List<Map<String, dynamic>>> _activeRosterRows(String teamId) async {
    if (teamId.isEmpty) throw ArgumentError('TEAM_ID_REQUIRED');
    final rosterRows = List<Map<String, dynamic>>.from(
      await client
          .from('rosters')
          .select('player_id,is_refuerzo')
          .eq('team_id', teamId)
          .isFilter('removed_at', null),
    );
    final ids = rosterRows
        .map((r) => r['player_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (ids.isEmpty) return [];
    const fields =
        'id,universal_id,first_name,last_name,jersey_number,primary_position';
    List<Map<String, dynamic>> players;
    try {
      players = await client
          .from('players')
          .select('$fields,secondary_position')
          .inFilter('id', ids);
    } on PostgrestException catch (e) {
      if (e.code != '42501' &&
          (e.code != '42703' || !e.message.contains('secondary_position'))) {
        rethrow;
      }
      players = await client.from('players').select(fields).inFilter('id', ids);
    }
    final positions = await verifiedPositions(teamId: teamId);
    final byId = {
      for (final row in players) row['id']?.toString(): row,
    };
    final seen = <String>{};
    final result = [
      for (final roster in rosterRows)
        if (roster['player_id'] case final String id)
          if (byId[id] case final player?)
            if (seen.add(id))
              {...player, ...?positions?[id], ...roster},
    ];
    return result..sort((a, b) => '${a['first_name']} ${a['last_name']}'
        .compareTo('${b['first_name']} ${b['last_name']}'));
  }
}
