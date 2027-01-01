import 'package:flutter/foundation.dart' show mapEquals;
import 'swl_notification_center.dart';
import 'swl_tab_pages.dart';
import 'swl_ad_banner.dart';
import 'swl_favorite_button.dart';
import 'swl_fan_source.dart';
import 'swl_player_invitation.dart';
import 'swl_roster_repository.dart';
import 'swl_share_message.dart';
import 'swl_agenda_date.dart';
import 'swl_quick_player_card.dart';
import 'swl_collapsible_section.dart';
import 'swl_player_ranking.dart';
import 'swl_code_input.dart';
import 'swl_stats_profiles.dart';
import 'swl_game_detail_page.dart';
import 'swl_player_hub.dart';
import 'swl_sports_photo.dart';
import 'swl_finish_label.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_official_box_score.dart';
import 'swl_advanced_scoreboard.dart';
import 'swl_live_scoreboard_snapshot.dart';
import 'swl_team_lookup.dart';

bool _missingRpc(Object error) =>
    error is PostgrestException &&
    (error.code == 'PGRST202' || error.code == '42883');

Future<List<Map<String, dynamic>>> _confirmedSchedulePage(
  SupabaseClient client, int offset, int size, Iterable<String>? teams,
) async {
  try {
    var query = client.rpc('swl_v58_confirmed_schedule');
    if (teams != null) {
      final scope = teams.join(',');
      query = query.or('home_team_id.in.($scope),away_team_id.in.($scope)');
    }
    final rows = await query
        .select('challenge_id,game_id,home_team_id,away_team_id,scheduled_at,stadium')
        .order('scheduled_at').order('challenge_id')
        .range(offset, offset + size - 1)
        .timeout(const Duration(seconds: 12));
    return [for (final row in rows)
      {...row, 'id': row['challenge_id'], 'status': 'SCHEDULED'}];
  } on PostgrestException catch (error) {
    if (_missingRpc(error)) throw const SwlConfirmedScheduleUnavailable();
    rethrow;
  }
}

class SwlPlayerScreen extends StatefulWidget {
  const SwlPlayerScreen({super.key});

  @override
  State<SwlPlayerScreen> createState() => _SwlPlayerScreenState();
}

class _SwlPlayerScreenState extends State<SwlPlayerScreen> {
  final _client = Supabase.instance.client;
  final _filterPrefs = SharedPreferencesAsync();
  late final _filterKey = 'swl.player.stats.${_client.auth.currentUser?.id}';
  Future<void> _filterWrite = Future<void>.value();

  void _saveFilter(String period, String? team, DateTime? date) {
    _filterWrite = _filterWrite.then((_) async {
      try {
        await _filterPrefs.setStringList(_filterKey, [period, team ?? '', date?.toIso8601String() ?? '']);
      } catch (_) {
        // El filtro sigue activo en esta sesión si falla la preferencia local.
      }
    });
  }

  static const _bucket = 'swl-player-photos';
  ({String account, String path, String url, DateTime expires})? _signedPhoto;
  late Future<Map<String, dynamic>?> _profile;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _profile = _read();
  }

  Future<Map<String, dynamic>?> _read() async {
    final row = await _client
        .rpc('swl_v57_my_player')
        .timeout(const Duration(seconds: 12));
    if (row == null) return null;
    final profile = Map<String, dynamic>.from(row as Map);
    await Future.wait<void>([
      () async {
        try {
          final positions = await SwlRosterRepository(_client).verifiedPositions();
          if (positions != null && positions.length == 1) {
            final own = positions.values.single;
            profile['position'] = own['primary_position'];
            profile['secondary_position'] = own['secondary_position'];
          }
        } catch (_) {
          // El perfil anterior sigue siendo consultable si falla el servicio de posiciones.
        }
      }(),
      () async {
        try {
          final saved = await _filterPrefs.getStringList(_filterKey);
          if (saved != null && saved.length == 3) {
            profile['stats_filter'] = (period: saved[0], team: saved[1].isEmpty ? null : saved[1],
              date: DateTime.tryParse(saved[2]));
          }
        } catch (_) {
          // El perfil usa el período predeterminado si no hay preferencia local.
        }
      }(),
      () async {
        try {
          profile['public_visibility'] = await _client.rpc('swl_v59_fan_my_visibility')
              .timeout(const Duration(seconds: 5));
        } catch (_) {
          // El perfil sigue disponible mientras se actualiza esta RPC.
        }
      }(),
      () async {
        final path = profile['photo_path'];
        final account = _client.auth.currentUser?.id;
        if (path is String && account != null) {
          try {
            final now = DateTime.now();
            final cached = _signedPhoto;
            if (cached != null && cached.account == account && cached.path == path &&
                now.isBefore(cached.expires)) {
              profile['photo'] = cached.url;
            } else {
              final url = await _client.storage.from(_bucket).createSignedUrl(path, 900)
                  .timeout(const Duration(seconds: 8));
              if (_client.auth.currentUser?.id == account) {
                _signedPhoto = (account: account, path: path, url: url,
                  expires: now.add(const Duration(minutes: 5)));
                profile['photo'] = url;
              }
            }
          } catch (_) {
            // Un problema con la foto no bloquea el perfil.
          }
        } else {
          _signedPhoto = null;
        }
      }(),
    ]);
    return profile;
  }

  void _reload() => setState(() {
    _profile = _read();
  });

  Future<void> _mutate(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PostgrestException
                  ? error.message
                  : 'No se pudo confirmar el cambio. Actualiza el perfil.',
            ),
          ),
        );
    } finally {
      if (mounted)
        setState(() {
          _profile = _read();
          _busy = false;
        });
    }
  }

  Future<String?> _prompt(
    String title,
    String label, {
    String initial = '',
    required int limit,
    bool secret = false,
  }) async {
    var value = initial;
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          obscureText: secret,
          maxLength: limit,
          onChanged: (text) => value = text,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, value.trim()),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
  }

  Future<void> _claim() async {
    var digits = '';
    final code = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Vincular mi ficha'),
          content: TextField(
            keyboardType: TextInputType.number,
            inputFormatters: const [SwlCodeInputFormatter()],
            decoration: const InputDecoration(
              labelText: 'Código deportivo',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixText: swlCodePrefix,
              hintText: '0019',
            ),
            onChanged: (value) => update(() => digits = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: digits.length < 4
                  ? null
                  : () => Navigator.pop(dialog, swlCode(digits)),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || code == null) return;
    await _mutate(
      () async => await _client
          .rpc('swl_v58_claim_player_code', params: {'p_code': code})
          .timeout(const Duration(seconds: 12)),
    );
  }

  Future<void> _changeBio(Map<String, dynamic> profile) async {
    final bio = await _prompt(
      'Editar perfil',
      'Sobre mí',
      initial: profile['bio']?.toString() ?? '',
      limit: 300,
    );
    if (!mounted || bio == null) return;
    await _mutate(
      () async => await _client
          .rpc(
            'swl_v57_update_my_player',
            params: {'p_bio': bio, 'p_photo_path': null},
          )
          .timeout(const Duration(seconds: 12)),
    );
  }

  Future<void> _changePhoto(Map<String, dynamic> profile) async {
    await _mutate(() async {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) return;
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (!mounted || image == null || _client.auth.currentUser?.id != uid)
        return;
      if (await image.length() > 2 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Selecciona una foto JPEG de hasta 2 MB.'),
            ),
          );
        }
        return;
      }
      final bytes = await image.readAsBytes();
      if (bytes.length < 3 ||
          bytes[0] != 255 ||
          bytes[1] != 216 ||
          bytes[2] != 255) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Selecciona una foto JPEG de hasta 2 MB.'),
            ),
          );
        return;
      }
      final path = '$uid/${DateTime.now().microsecondsSinceEpoch}.jpg';
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          )
          .timeout(const Duration(seconds: 25));
      if (_client.auth.currentUser?.id != uid) {
        // La sesión cambió durante la subida: nunca vincular la foto a otra cuenta.
        return;
      }
      final previous = profile['photo_path'];
      try {
        await _client.rpc('swl_pf_replace_my_player_photo', params: {
          'p_expected': previous,
          'p_photo_path': path,
        }).timeout(const Duration(seconds: 12));
      } on PostgrestException catch (error) {
        if (!_missingRpc(error) || _client.auth.currentUser?.id != uid) rethrow;
        await _client.rpc('swl_v57_update_my_player', params: {
          'p_bio': profile['bio'],
          'p_photo_path': path,
        }).timeout(const Duration(seconds: 12));
        return;
      }

    });
  }

  String _stats(Iterable<Map<String, dynamic>> rows, {bool pitching = false}) {
    int total(String field) =>
        rows.fold(0, (sum, row) => sum + ((row[field] as num?)?.toInt() ?? 0));
    if (pitching) {
      final outs = total('outs');
      return '${outs ~/ 3}.${outs % 3} IP · ${total('h')} H · ${total('bb')} BB · ${total('k')} K';
    }
    String availableTotal(String field) =>
        rows.every((row) => row[field] is num) ? total(field).toString() : '—';
    final atBats = total('ab');
    final average = atBats == 0
        ? '—'
        : (total('h') / atBats).toStringAsFixed(3);
    return '$average AVG · $atBats AB · ${availableTotal('r')} R · '
        '${total('h')} H · ${availableTotal('doubles')} 2B · ${availableTotal('triples')} 3B · '
        '${total('hr')} HR · ${availableTotal('rbi')} RBI · ${total('bb')} BB · ${total('k')} K';
  }

  Widget _legacyStats(Map<String, dynamic> profile) {
    final games = swlRows(profile['games']);
    final pitching = swlRows(profile['pitching']);
    String team(Map<String, dynamic> row) =>
        row['team_name']?.toString() ?? 'Equipo sin atribución confirmada';
    final teams = {
      for (final row in [...games, ...pitching]) row['team_id']: team(row),
    };
    return Column(children: [
      const ListTile(title: Text('Estadísticas oficiales acumuladas')),
      if (games.isEmpty && pitching.isEmpty)
        const ListTile(
          title: Text('Aún no hay estadísticas oficiales acreditadas.'),
        ),
      if (games.isNotEmpty)
        ListTile(title: const Text('Bateo'), subtitle: Text(_stats(games))),
      if (pitching.isNotEmpty)
        ListTile(
          title: const Text('Pitcheo'),
          subtitle: Text(_stats(pitching, pitching: true)),
        ),
      for (final entry in teams.entries)
        ListTile(
          title: Text(entry.value),
          subtitle: Text(
            [
              if (games.any((row) => row['team_id'] == entry.key))
                _stats(games.where((row) => row['team_id'] == entry.key)),
              if (pitching.any((row) => row['team_id'] == entry.key))
                _stats(
                  pitching.where((row) => row['team_id'] == entry.key),
                  pitching: true,
                ),
            ].join('\n'),
          ),
        ),
      const ListTile(title: Text('Historial de partidos oficiales')),
      for (final match in {
        ...games.map((row) => row['code']),
        ...pitching.map((row) => row['code']),
      })
        ListTile(
          title: Text(match?.toString() ?? 'Partido'),
          subtitle: Text(
            [
              for (final row in games.where((row) => row['code'] == match))
                '${team(row)} · ${_stats([row])}',
              for (final row in pitching.where(
                (row) => row['code'] == match,
              ))
                '${team(row)} · ${_stats([row], pitching: true)}',
            ].join('\n'),
          ),
        ),
    ]);
  }

  Future<List<Map<String, dynamic>>> _readTeams(Map<String, dynamic> profile) async {
    final roster = swlRows(profile['teams']);
    final names = roster.map((row) => row['name']).whereType<String>().toSet();
    if (names.isEmpty) return roster;
    final teams = await swlQueryTeams((columns) async => await _client.from('teams')
        .select(columns).inFilter('name', names.toList())
        .timeout(const Duration(seconds: 10)));
    return [
      for (final membership in roster)
        {
          // La RPC de identidad anterior solo devuelve el nombre y la afiliación.
          // Con nombres duplicados se conserva la ficha sin atribuir un UUID.
          if (teams.where((team) => team['name'] == membership['name']).toList()
              case [final team]) ...team,
          ...membership,
        },
    ];
  }

  Future<SwlPlayerSchedule> _readSchedule(List<Map<String, dynamic>> memberships, {bool confirmedOnly = false}) async {
    final teams = {
      for (final team in memberships)
        if (team['id'] case final String id) id: team,
    };
    if (teams.isEmpty) return (games: <Map<String, dynamic>>[], teams: teams);
    final scope = teams.keys.join(',');
    final games = <Map<String, dynamic>>[];
    const pageSize = 60;
    for (var offset = 0; !confirmedOnly; offset += pageSize) {
      final page = await _client.from('swl_live_games')
          .select('id,game_pin,status,home_team_id,away_team_id,home_runs,away_runs,created_at')
          .or('home_team_id.in.($scope),away_team_id.in.($scope)')
          .eq('status', 'IN_PROGRESS')
          .order('created_at', ascending: false).order('id')
          .range(offset, offset + pageSize - 1)
          .timeout(const Duration(seconds: 10));
      games.addAll(page);
      if (page.length < pageSize) break;
    }
    final confirmed = <Map<String, dynamic>>[];
    for (var offset = 0; confirmedOnly; offset += pageSize) {
      final rows = await _confirmedSchedulePage(_client, offset, pageSize, teams.keys);
      confirmed.addAll(rows);
      if (rows.length < pageSize) break;
    }
    final visible = [...games.where((game) => game['status'] == 'IN_PROGRESS'), ...confirmed];
    final rivals = {
      for (final row in visible)
        for (final side in const ['home_team_id', 'away_team_id'])
          if (row[side] case final String id when !teams.containsKey(id)) id,
    }.toList();
    for (var offset = 0; offset < rivals.length; offset += pageSize) {
      final found = await swlQueryTeams((columns) async => await _client.from('teams')
          .select(columns).inFilter('id', rivals.skip(offset).take(pageSize).toList())
          .timeout(const Duration(seconds: 10)));
      for (final row in found) {
        teams[row['id'] as String] = row;
      }
    }
    return (games: visible, teams: teams);
  }


  Future<void> _changeUnifiedPhoto(Map<String, dynamic> profile) async {
    if (_busy || !swlUnifiedPhotoEnabled) return;
    await _mutate(() async {
      final account = _client.auth.currentUser?.id;
      if (account == null) return;
      final state = await swlMySportsPhoto(_client);
      if (!mounted || _client.auth.currentUser?.id != account) return;
      if (state == null) throw StateError('No se pudo verificar la ficha');
      final previous = profile['photo_path'] as String?;
      final choice = await showDialog<String>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Cambiar foto'),
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('Una sola fotografía para tu perfil. Si autorizas su publicación, también aparecerá en las fichas, premios y tarjetas deportivas. Puedes retirarla de futuras publicaciones, no de imágenes ya compartidas.'),
            ),
            if (state.eligible)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, 'publish'),
                child: const Text('Elegir foto y publicar'),
              ),
            if (state.eligible && previous != null)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, 'current'),
                child: const Text('Usar y publicar mi foto de perfil actual'),
              ),
            if (state.eligible && state.path != null)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, 'sports'),
                child: const Text('Usar mi foto deportiva actual también en el perfil'),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, 'private'),
              child: const Text('Elegir foto solo para el perfil'),
            ),
            if (state.path != null)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, 'remove'),
                child: const Text('Retirar foto de publicaciones'),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );
      if (!mounted || choice == null ||
          _client.auth.currentUser?.id != account) return;
      Uint8List? bytes;
      final publish = choice == 'publish' || choice == 'current' || choice == 'sports';
      if (choice == 'current' || choice == 'sports') {
        final source = choice == 'current' ? previous : state.path;
        if (source == null) throw StateError('Foto no disponible');
        bytes = await _client.storage.from(_bucket).download(source)
            .timeout(const Duration(seconds: 15));
      } else if (choice != 'remove') {
        final image = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024,
          imageQuality: 85, requestFullMetadata: false,
        );
        if (!mounted || image == null ||
            _client.auth.currentUser?.id != account) return;
        if (await image.length() > 2 * 1024 * 1024) {
          throw StateError('Fotografía demasiado grande');
        }
        bytes = await image.readAsBytes();
      }
      if (!mounted || _client.auth.currentUser?.id != account) return;
      if (bytes != null && !swlValidSportsJpeg(bytes)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Selecciona una foto JPEG de hasta 2 MB.'),
        ));
        return;
      }
      await swlSetMyUnifiedPhoto(_client, state, previous, bytes,
          publish: publish, account: account);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(publish ? 'Foto de perfil y deportiva actualizada.' :
            choice == 'remove' ? 'Foto retirada de publicaciones.' : 'Foto de perfil actualizada.'),
      ));
    });
  }

  Future<void> _changeSportsPhoto() async {
    if (_busy || !swlSportsPhotoEnabled) return;
    await _mutate(() async {
      final state = await swlMySportsPhoto(_client);
      if (!mounted) return;
      if (state == null || (!state.eligible && state.path == null)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:
          Text('La publicación deportiva requiere verificar la elegibilidad y autorización de la ficha.')));
        return;
      }
      final choice = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
        title: const Text('Foto deportiva pública'),
        content: const Text('La foto que selecciones aparecerá junto a tu nombre y estadísticas en SWL, premios y tarjetas para redes. Elige una imagen deportiva propia que puedes autorizar para ese uso. Tu foto privada no se copiará automáticamente. Puedes retirar la foto de futuras consultas; no se eliminan tarjetas ya compartidas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
          if (state.path != null)
            OutlinedButton(onPressed: () => Navigator.pop(dialog, 'remove'), child: const Text('Retirar foto')),
          if (state.eligible)
            FilledButton(onPressed: () => Navigator.pop(dialog, 'select'), child: const Text('Seleccionar y autorizar')),
        ],
      ));
      if (!mounted || choice == null) return;
      if (choice == 'remove') {
        await swlSetMySportsPhoto(_client, state, null);
        return;
      }
      final account = _client.auth.currentUser?.id;
      final image = await ImagePicker().pickImage(source: ImageSource.gallery,
        maxWidth: 1024, maxHeight: 1024, imageQuality: 85, requestFullMetadata: false);
      if (!mounted || image == null || account == null || _client.auth.currentUser?.id != account) return;
      final bytes = await image.readAsBytes();
      if (!swlValidSportsJpeg(bytes)) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:
          Text('Selecciona una foto JPEG de hasta 2 MB.')));
        return;
      }
      await swlSetMySportsPhoto(_client, state, bytes);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:
        Text('Foto deportiva autorizada.')));
    });
  }

  Future<void> _changeVisibility() async {
    if (_busy) return;
    final listed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Visibilidad deportiva'),
      content: const Text('Si publicas tu ficha, otras cuentas de SWL podrán encontrar '
        'tu nombre deportivo, código, dorsal y posiciones, si cumples los requisitos de publicación. '
        'Puedes retirarla del buscador cuando quieras.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Volver')),
        OutlinedButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Ocultar ficha')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Publicar ficha')),
      ],
    ));
    if (!mounted || listed == null || _busy) return;
    await _mutate(() async {
      await _client.rpc('swl_v59_set_public_player', params: {'p_listed': listed})
          .timeout(const Duration(seconds: 12));
      final status = await _client.rpc('swl_v59_fan_my_visibility')
          .timeout(const Duration(seconds: 8));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(switch (status) {
          'public' => 'Ficha deportiva publicada.',
          'hidden' => 'Ficha retirada del buscador.',
          _ => 'Publicación pendiente de verificar edad y autorización.',
        })),
      );
    });
  }

  Widget _showProfile(Map<String, dynamic> profile) => SwlPlayerHub(
    key: ValueKey(profile['code']),
    profile: profile,
    savedFilter: profile['stats_filter'] as ({String period, String? team, DateTime? date})?,
    saveFilter: _saveFilter,
    loadStats: () => SwlStatsRepository(_client).load(),
    loadTeams: () => _readTeams(profile),
    loadSchedule: _readSchedule,
    loadConfirmed: (memberships) => _readSchedule(memberships, confirmedOnly: true),
    refreshProfile: () async {
      _reload();
      await _profile;
    },
    changePhoto: _busy ? null : () => swlUnifiedPhotoEnabled
        ? _changeUnifiedPhoto(profile) : _changePhoto(profile),
    changeSportsPhoto: !_busy && swlSportsPhotoEnabled && !swlUnifiedPhotoEnabled
        ? _changeSportsPhoto : null,
    changeBio: _busy ? null : () => _changeBio(profile),
    changeVisibility: !_busy
        ? _changeVisibility : null,
    legacyStats: _legacyStats(profile),
    ranking: const SwlPlayerRanking(),
    openGame: (id, teams, {required boxScore}) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => boxScore
        ? SwlGameDetailPage(
            gameId: id, boxScore: true, spectator: true,
            teamName: (id) => teams[id]?['name']?.toString() ?? 'Equipo',
            teamLogo: (id) => swlTeamLogo(teams[id]),
          )
        : _SwlFanGame(gameId: id, favorites: const {}, knownTeams: teams,
            toggleFavorite: null),
      ));
    },
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: _profile,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData)
        return const Center(child: Text('Consultando perfil…'));
      if (snapshot.hasError)
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _missingRpc(snapshot.error!)
                    ? 'La vinculación de peloteros requiere habilitación en Oficial.'
                    : 'No se pudo consultar el perfil.',
              ),
              TextButton(onPressed: _reload, child: const Text('Reintentar')),
            ],
          ),
        );
      final profile = snapshot.data;
      if (profile != null) return _showProfile(profile);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Usa la invitación de WhatsApp de tu mánager o vincula tu ficha con el código deportivo si ya autorizó tu correo.',
              ),
              FilledButton(
                onPressed: _busy ? null : _claim,
                child: const Text('Vincular mi ficha'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () async {
                  await showDialog<void>(
                    context: context,
                    builder: (_) => SwlWhatsAppInvitationDialog(
                      recipient: true,
                      run: (action, secret) => swlWhatsAppInvitation(_client, action, secret),
                    ),
                  );
                  if (mounted) _reload();
                },
                child: const Text('Usar invitación de WhatsApp'),
              ),
              TextButton(onPressed: _busy ? null : _reload,
                child: const Text('Actualizar perfil')),
            ],
          ),
        ),
      );
    },
  );
}

class SwlFanScreen extends StatefulWidget {
  const SwlFanScreen({super.key});

  @override
  State<SwlFanScreen> createState() => _SwlFanScreenState();
}

class _SwlFanScreenState extends State<SwlFanScreen> {
  final _client = Supabase.instance.client;
  final _preferences = SharedPreferencesAsync();
  final _favorites = <String, String>{};
  final _savingFavorites = <String>{};
  List<Map<String, dynamic>>? _games;
  Map<String, Map<String, dynamic>> _teams = {};
  late final RealtimeChannel _channel;
  Timer? _timer;
  bool _loading = false;
  bool _queued = false;
  bool _error = false;
  bool _confirmedUnavailable = false;
  bool _favoritesReady = false;
  bool _more = true;
  int _offset = 0;
  bool _onlyFavorites = false;
  String? _teamScope;
  static const _destinations = [
    ('IN_PROGRESS', Icons.sports_baseball, 'En vivo'),
    ('SCHEDULED', Icons.event_outlined, 'Próximos'),
    ('OFFICIAL', Icons.scoreboard_outlined, 'Resultados'),
    ('favorite', Icons.star_outline, 'Favoritos'),
    ('search', Icons.search, 'Buscar'),
  ];
  bool _showDirectory = false;
  var _sections = PageStorageBucket();
  final _sectionCache = <(String, String?, bool), (List<Map<String, dynamic>>, int, bool)>{};
  String _section = 'IN_PROGRESS';
  int _revision = 0;
  late final String _key;
  late final String? _favoriteAccount;
  bool get _favoriteAccountCurrent => mounted && _favoriteAccount != null &&
      _client.auth.currentUser?.id == _favoriteAccount;

  @override
  void initState() {
    super.initState();
    _favoriteAccount = _client.auth.currentUser?.id;
    _key = 'swl.favorites.$_favoriteAccount';
    _loadFavorites();
    _channel = _client
        .channel('swl-fan-games-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'swl_live_games',
          callback: (_) {
            if (_section != 'favorite') unawaited(_refresh());
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public', table: 'swl_v59_fan_game_updates',
          callback: (_) {
            _sectionCache.clear();
            if (_section != 'favorite') unawaited(_refresh());
          },
        )
        .subscribe();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_section == 'IN_PROGRESS' || _section == 'OFFICIAL') unawaited(_refresh());
    });
    _refresh();
  }

  Future<void> _loadFavorites() async {
    if (!_favoriteAccountCurrent) return;
    try {
      final saved = await _preferences.getStringList(_key) ?? [];
      if (!_favoriteAccountCurrent) return;
      setState(() {
        for (var i = 0; i + 1 < saved.length; i += 2) {
          _favorites[saved[i]] = saved[i + 1];
        }
        _favoritesReady = true;
      });
      unawaited(_refresh());
      unawaited(_importNoticeFavorites());
    } catch (_) {
      if (_favoriteAccountCurrent)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudieron recuperar los favoritos de este dispositivo.',
            ),
          ),
        );
    }
  }

  Future<void> _importNoticeFavorites() async {
    if (!_favoriteAccountCurrent || _favorites.isEmpty) return;
    final marker = '$_key.noticeImported';
    try {
      if (await _preferences.getBool(marker) == true || !_favoriteAccountCurrent) return;
      for (final key in _favorites.keys.toList()) {
        if (!_favoriteAccountCurrent) return;
        await _syncNoticeFavorite(key, true, propagate: true);
      }
      if (_favoriteAccountCurrent) await _preferences.setBool(marker, true);
    } catch (_) {
      // Conservar los favoritos locales y volver a intentar al reabrir.
    }
  }

  Future<void> _syncNoticeFavorite(String favorite, bool enabled, {bool propagate = false}) async {
    final parts = favorite.split(':');
    if (!_favoriteAccountCurrent || parts.length != 2) return;
    try {
      await swlNoticeRpc('favorite', {'kind': parts.first, 'target': parts.last, 'enabled': enabled});
    } catch (_) {
      if (propagate) rethrow;
      // El favorito local sigue disponible mientras el backend está pendiente.
    }
  }

  Future<void> _toggleFavorite(String key, String label) async {
    if (!_favoriteAccountCurrent || !_favoritesReady || _savingFavorites.isNotEmpty) return;
    final next = {..._favorites};
    if (next.remove(key) == null) next[key] = key.startsWith('player:') ? 'Pelotero' : label;
    setState(() => _savingFavorites.add(key));
    try {
      await _preferences.setStringList(_key, [
        for (final item in next.entries) ...[item.key, item.value],
      ]);
      if (_favoriteAccountCurrent)
        setState(() {
          _favorites.clear();
          _favorites.addAll(next);
          _sectionCache.clear();
          _revision++;
        });
      if (_favoriteAccountCurrent) {
        unawaited(_refresh());
        unawaited(_syncNoticeFavorite(key, next.containsKey(key)));
      }
    } catch (_) {
      if (_favoriteAccountCurrent)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar el favorito.')),
        );
    } finally {
      if (_favoriteAccountCurrent) setState(() => _savingFavorites.remove(key));
    }
  }

  List<String> get _favoriteTeams => [
    for (final key in _favorites.keys)
      if (key.startsWith('team:')) key.substring(5),
  ];

  bool _favored(Map<String, dynamic> row) =>
      _favorites.containsKey('team:${row['home_team_id']}') ||
      _favorites.containsKey('team:${row['away_team_id']}');

  Future<void> _refresh({bool append = false}) async {
    if (_loading) {
      _queued = true;
      return;
    }
    _loading = true;
    final revision = _revision;
    final section = _section;
    final favoriteIds = _favoriteTeams;
    final scope = _teamScope;
    final restricted = scope != null || _onlyFavorites;
    final filters = scope == null ? favoriteIds : [scope];
    final offset = append ? _offset : 0;
    try {
      Future<List<Map<String, dynamic>>> fetch(
        int from,
        List<String>? ids,
      ) async {
        if (ids != null && ids.isEmpty) return [];
        if (section == 'SCHEDULED') {
          return _confirmedSchedulePage(_client, from, 30, ids);
        }
        var query = _client
            .from('swl_live_games')
            .select(
              'id,game_pin,created_at,home_team_id,away_team_id,home_runs,away_runs,inning,is_top,status,swl_regulation_innings,swl_finish_reason',
            )
            .eq('status', section);
        if (ids != null) {
          final teams = ids.join(',');
          query = query.or('home_team_id.in.($teams),away_team_id.in.($teams)');
        }
        return query
            .order('created_at', ascending: false)
            .order('id')
            .range(from, from + 29)
            .timeout(const Duration(seconds: 12));
      }

      List<Map<String, dynamic>> page = [];
      List<Map<String, dynamic>> priority = [];
      if (section != 'favorite') {
        final pages = await Future.wait([
          fetch(offset, restricted ? filters : null),
          if (!restricted && !append && favoriteIds.isNotEmpty)
            fetch(0, favoriteIds),
        ]);
        page = pages.first;
        if (pages.length > 1) priority = pages[1];
      }
      final ids =
          <String>{
                ...favoriteIds,
                for (final game in [...page, ...priority])
                  for (final side in ['home', 'away'])
                    if (game['${side}_team_id'] case final String id) id,
              }
              .where((id) => !_teams.containsKey(id) || section == 'favorite')
              .toList();
      final teams = <Map<String, dynamic>>[];
      for (var i = 0; i < ids.length; i += 40) {
        final batch = ids.skip(i).take(40).toList();
        teams.addAll(
          await swlQueryTeams(
            (columns) async => await _client
                .from('teams')
                .select(columns)
                .inFilter('id', batch)
                .timeout(const Duration(seconds: 12)),
          ),
        );
      }
      if (!mounted || revision != _revision) return;
      final merged = {
          for (final row in [if (append) ...?_games, ...priority, ...page])
            row['id']: row,
        }.values;
        final compareDates = section == 'SCHEDULED'
            ? swlCompareScheduled : swlCompareRecentGames;
      final nextGames = [
        ...(merged.where(_favored).toList()..sort(compareDates)),
        ...(merged.where((row) => !_favored(row)).toList()..sort(compareDates)),
      ];
      final current = _games;
      if (section != 'favorite' && !append && teams.isEmpty && !_error &&
          !_confirmedUnavailable && _offset == page.length && _more == (page.length == 30) &&
          current != null && current.length == nextGames.length &&
          nextGames.indexed.every((entry) => mapEquals(entry.$2, current[entry.$1]))) return;
      setState(() {
        _games = nextGames;
        _teams.addEntries(
          teams.map((team) => MapEntry(team['id'].toString(), team)),
        );
        _offset = offset + page.length;
        _more = page.length == 30;
        _error = false;
        _confirmedUnavailable = false;
        _sectionCache[(section, scope, restricted && scope == null)] = (_games!, _offset, _more);
      });
    } catch (error) {
      if (mounted && revision == _revision) setState(() {
        _error = true;
        _confirmedUnavailable = error is SwlConfirmedScheduleUnavailable;
      });
    } finally {
      _loading = false;
      if (_queued && mounted) {
        _queued = false;
        unawaited(_refresh());
      }
    }
  }

  void _switchSection(String value, {String? team, bool keepTeam = false, bool reuse = false}) {
    if (_showDirectory) setState(() {
      _showDirectory = false;
      _sections = PageStorageBucket();
    });
    if (reuse && value == _section) return;
    var restored = false;
    setState(() {
      if (_section != value) _sections = PageStorageBucket();
      _section = value;
      if (!keepTeam || value == 'favorite') _teamScope = team;
      _revision++;
      final cached = reuse ? _sectionCache[(value, _teamScope, _teamScope == null && _onlyFavorites)] : null;
      restored = cached != null;
      _games = cached?.$1;
      _offset = cached?.$2 ?? 0;
      _more = cached?.$3 ?? true;
      _error = false;
      _confirmedUnavailable = false;
    });
    if (!restored) unawaited(_refresh());
  }

  Future<void> _openTeamProfile(String id, {Map<String, dynamic>? team}) async {
    final profile = team ?? _teams[id];
    final name = profile?['name']?.toString() ?? _favorites['team:$id'] ?? 'Equipo';
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (page) => Scaffold(
        appBar: AppBar(
          title: const Text('Perfil deportivo del equipo'),
          actions: [
            SwlFavoriteButton(selected: () => _favorites.containsKey('team:$id'),
              toggle: () => _toggleFavorite('team:$id', name)),
            IconButton(
              tooltip: 'Compartir equipo',
              icon: const Icon(Icons.share_outlined),
              onPressed: () => swlShareMessage(
                page,
                subject: 'Equipo de Softball World Lineup',
                message: [
                  name,
                  if (profile?['team_code'] case final String code) code,
                  'Softball World Lineup',
                ].join(' · '),
              ),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          ListTile(
            leading: SwlTeamBadge(url: swlTeamLogo(profile), size: 48),
            title: Text(name),
            subtitle: Text([
              if (profile?['province'] case final String province) province,
              if (profile?['team_code'] case final String code) code,
            ].join(' · ')),
          ),
          ListTile(
            title: const Text('Roster público'),
            trailing: const Icon(Icons.groups_outlined),
            onTap: () => Navigator.of(page).push(MaterialPageRoute<void>(
              builder: (_) => _SwlFanRoster(client: _client, teamId: id,
                openPlayer: _openFavoritePlayer, isFavorite: _favorites.containsKey,
                toggleFavorite: _toggleFavorite),
            )),
          ),
          ListTile(
            title: const Text('Estadísticas e historial oficial'),
            trailing: const Icon(Icons.insights_outlined),
            onTap: () => Navigator.of(page).push(MaterialPageRoute<void>(
              builder: (_) => SwlTeamStatsScreen(
                team: {...?profile, 'id': id, 'name': name},
                publicView: true,
              ),
            )),
          ),
          SwlCollapsibleSection(title: 'Agenda del equipo', children: [
            for (final (section, label) in const [
              ('SCHEDULED', 'Próximos confirmados'),
              ('IN_PROGRESS', 'En vivo'),
              ('OFFICIAL', 'Resultados oficiales'),
            ])
              ListTile(
                title: Text(label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(page);
                  _switchSection(section, team: id);
                },
              ),
          ]),
        ]),
      ),
    ));
  }

  Future<void> _openFavoritePlayer(String id, String name) {
    final account = _client.auth.currentUser?.id;
    Future<Map<String, dynamic>?> loadIdentity() async {
      if (!mounted || _client.auth.currentUser?.id != account) return null;
      final rows = await _publicFanPlayers(_client, playerId: id);
      if (!mounted || _client.auth.currentUser?.id != account) return null;
      return rows.firstOrNull;
    }
    return swlShowQuickPlayerCard(
      context,
      name: 'Ficha del pelotero',
      loadIdentity: loadIdentity,
      revalidatePublic: true,
      isFavorite: () => _favorites.containsKey('player:$id'),
      toggleFavorite: () => _toggleFavorite('player:$id', name),
      load: () async {
        if (await loadIdentity() == null) throw StateError('La ficha no está publicada.');
        return SwlStatsRepository(_client)
            .load(publicPlayerId: id, filter: swlStatsCurrentYear(), requirePublicListing: true);
      },
    );
  }

  Future<void> _openDirectoryResult(bool isPlayer, Map<String, dynamic> row) async {
    final id = row['id'];
    if (id is! String) return;
    if (isPlayer) {
      await _openFavoritePlayer(id, row['name']?.toString() ?? 'Pelotero');
    } else {
      await _openTeamProfile(id, team: row);
    }
  }

  Future<void> _openGame(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SwlFanGame(
          gameId: id,
          favorites: _favorites,
          knownTeams: Map.of(_teams),
          toggleFavorite: _toggleFavorite,
          onStatusChanged: () {
            _sectionCache.clear();
            if (mounted) unawaited(_refresh());
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_client.removeChannel(_channel));
    super.dispose();
  }

  void _selectDestination(int index) {
    final value = _destinations[index].$1;
    if (value == 'search') {
      setState(() {
        if (!_showDirectory) _sections = PageStorageBucket();
        _showDirectory = true;
      });
    } else {
      _switchSection(value, keepTeam: true, reuse: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final games = _games ?? [];
    final active = _showDirectory ? 'search' : _section == 'CANCELLED' ? 'OFFICIAL' : _section;
    return Column(
      children: [
        ListTile(
          leading: Image.asset('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
              width: 44, height: 44),
          title: const Text('Fanático SWL', style: TextStyle(fontWeight: FontWeight.w900)),
          subtitle: Text(_destinations.firstWhere((item) => item.$1 == active).$3),
        ),
        if (!_showDirectory && (_section == 'OFFICIAL' || _section == 'CANCELLED'))
          TextButton(
            onPressed: () => _switchSection(
              _section == 'OFFICIAL' ? 'CANCELLED' : 'OFFICIAL', keepTeam: true),
            child: Text(_section == 'OFFICIAL' ? 'Ver partidos cancelados' : 'Ver resultados oficiales'),
          ),
        if (!_showDirectory && _section != 'favorite')
          if (_teamScope case final String id)
            InputChip(
              label: Text(
                _teams[id]?['name']?.toString() ??
                    _favorites['team:$id'] ??
                    'Equipo',
              ),
              onDeleted: () => _switchSection(_section),
            )
          else
            FilterChip(
              label: const Text('Solo mis equipos favoritos'),
              selected: _onlyFavorites,
              selectedColor: Colors.amber,
              labelStyle: TextStyle(color: _onlyFavorites ? Colors.black : Colors.white),
              checkmarkColor: Colors.black,
              onSelected: (value) {
                _onlyFavorites = value;
                _switchSection(_section);
              },
            ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : (details) {
              final next = swlAdjacentTab(
                index: _destinations.indexWhere((item) => item.$1 == active),
                count: _destinations.length,
                velocity: details.primaryVelocity ?? 0,
                keyboardVisible: MediaQuery.viewInsetsOf(context).bottom > 0,
              );
              if (next != null) _selectDestination(next);
            },
            child: PageStorage(bucket: _sections, child: _showDirectory
            ? _SwlFanDirectorySearch(_client, _favorites.containsKey, _toggleFavorite, _openDirectoryResult)
            : RefreshIndicator.noSpinner(
            onRefresh: _refresh,
            child: ListView(
              key: PageStorageKey('fan-$_section'),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (_section == 'IN_PROGRESS' && _teamScope == null) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 10, bottom: 12),
                    child: SwlSponsorCarousel(),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SwlPlayerRanking(),
                  ),
                ],
                if (_section == 'favorite') ...[
                  if (_error)
                    const ListTile(
                      title: Text(
                        'No se pudieron actualizar los logos de favoritos.',
                      ),
                    ),
                  SwlCollapsibleSection(
                    title: 'Mis equipos favoritos',
                    children: [
                      if (_favoriteTeams.isEmpty)
                        const ListTile(
                          subtitle: Text('Añade equipos desde un partido.'),
                        ),
                      for (final id in _favoriteTeams)
                        ListTile(
                          leading: SwlTeamBadge(url: swlTeamLogo(_teams[id])),
                          title: Text(
                            _teams[id]?['name']?.toString() ??
                                _favorites['team:$id']!,
                          ),
                          onTap: () => _openTeamProfile(id),
                          trailing: IconButton(
                            icon: const Icon(Icons.star, color: Colors.amber),
                            tooltip: 'Quitar equipo favorito',
                            onPressed: () => _toggleFavorite(
                              'team:$id',
                              _favorites['team:$id']!,
                            ),
                          ),
                        ),
                    ],
                  ),
                  _favoritePlayersSection(),
                ] else ...[
                  if (_error)
                    ListTile(
                      title: Text(_confirmedUnavailable
                          ? swlConfirmedScheduleUnavailable
                          : 'No se pudo cargar esta información.'),
                      trailing: IconButton(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  if (_games == null && !_error)
                    const ListTile(subtitle: Text('Consultando encuentros…')),
                  if (_games != null && games.isEmpty)
                    ListTile(
                      title: Text(
                        _onlyFavorites && _teamScope == null
                            ? (_favoriteTeams.isEmpty
                                ? 'Todavía no tienes equipos favoritos.'
                                : _section == 'IN_PROGRESS'
                                    ? 'No hay partidos en vivo de tus equipos favoritos.'
                                    : _section == 'SCHEDULED' ? 'No hay próximos partidos confirmados de tus equipos favoritos.' : 'No hay resultados de tus equipos favoritos.')
                            : _section == 'IN_PROGRESS'
                                ? 'No hay partidos en vivo.'
                                : _section == 'SCHEDULED' ? 'No hay próximos partidos confirmados.'
                                : _section == 'CANCELLED' ? 'No hay partidos cancelados.' : 'Aún no hay resultados oficiales.',
                      ),
                    ),
                  if (_section == 'IN_PROGRESS' && games.isNotEmpty) _gameTile(games.first),
                  if (games.length > (_section == 'IN_PROGRESS' ? 1 : 0))
                    SwlCollapsibleSection(
                      title: switch (_section) {
                        'SCHEDULED' => 'Próximos confirmados',
                        'CANCELLED' => 'Partidos cancelados',
                        'OFFICIAL' => 'Resultados oficiales',
                        _ => 'Más partidos en vivo',
                      },
                      children: [_gameCards(games.skip(_section == 'IN_PROGRESS' ? 1 : 0))],
                    ),
                  if (games.isNotEmpty && _more)
                    TextButton(
                      onPressed: () => _refresh(append: true),
                      child: const Text('Ver más'),
                    ),
                  if (_section == 'IN_PROGRESS' &&
                      _favorites.keys.any((key) => key.startsWith('player:')))
                    _favoritePlayersSection(),
                ],
              ],
            ),
          )),
          ),
        ),
        SwlAdBanner(
          readOnly: true,
          publicCampaigns: true,
          scopes: {
            'team': {
              if (_teamScope case final String id) id,
              if (_section == 'IN_PROGRESS' && games.firstOrNull?['home_team_id'] is String)
                games.first['home_team_id'] as String,
              if (_section == 'IN_PROGRESS' && games.firstOrNull?['away_team_id'] is String)
                games.first['away_team_id'] as String,
            },
          },
        ),
        NavigationBar(
          indicatorColor: Colors.amber,
          labelBehavior: MediaQuery.sizeOf(context).width < 360
              ? NavigationDestinationLabelBehavior.onlyShowSelected
              : NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: _destinations.indexWhere((item) => item.$1 == active),
          onDestinationSelected: _selectDestination,
          destinations: [
            for (final (_, icon, label) in _destinations)
              NavigationDestination(icon: Icon(icon), selectedIcon: Icon(icon, color: Colors.black), label: label),
          ],
        ),
      ],
    );
  }

  Widget _favoritePlayersSection() {
    final players = _favorites.entries.where((item) => item.key.startsWith('player:')).toList();
    return SwlCollapsibleSection(
      title: 'Mis peloteros favoritos',
      subtitle: players.isEmpty ? null : Text('${players.length}'),
      children: [
        if (players.isEmpty)
          const ListTile(subtitle: Text('Marca la estrella de un pelotero para seguirlo.')),
        for (final item in players)
          ListTile(
            leading: const Icon(Icons.star, color: Colors.amber),
            title: _SwlFavoritePlayerName(
              key: ValueKey(item.key), client: _client, playerId: item.key.substring(7)),
            onTap: () => _openFavoritePlayer(item.key.substring(7), 'Pelotero'),
            trailing: IconButton(
              icon: const Icon(Icons.star, color: Colors.amber),
              tooltip: 'Quitar pelotero favorito',
              onPressed: () => _toggleFavorite(item.key, item.value),
            ),
          ),
      ],
    );
  }

  Widget _gameCards(Iterable<Map<String, dynamic>> games) => LayoutBuilder(
    builder: (_, constraints) {
      final columns = constraints.maxWidth >= 680 ? 2 : 1;
      return Wrap(children: [
        for (final row in games)
          SizedBox(width: constraints.maxWidth / columns, child: _gameTile(row)),
      ]);
    },
  );

  Widget _gameTile(Map<String, dynamic> row) {
    final home = _teams[row['home_team_id']];
    final away = _teams[row['away_team_id']];
    final favored =
        _favorites.containsKey('team:${row['home_team_id']}') ||
        _favorites.containsKey('team:${row['away_team_id']}');
    final official = row['status'] == 'OFFICIAL';
    final scheduled = row['status'] == 'SCHEDULED';
    final canceled = row['status'] == 'CANCELLED';
    final status = scheduled ? 'Confirmado' : official ? 'Resultado oficial'
        : canceled ? 'Cancelado' : 'En vivo';
    final date = swlGameDate(row);
    Widget side(Map<String, dynamic>? team, Object? runs, String label) =>
        Expanded(child: Column(children: [
          SwlTeamBadge(url: swlTeamLogo(team), size: 42),
          const SizedBox(height: 6),
          Text(team?['name']?.toString() ?? label, textAlign: TextAlign.center,
            maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(runs?.toString() ?? '—', style: const TextStyle(
            fontSize: 30, fontWeight: FontWeight.w900, color: Colors.amber)),
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        ]));
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: const Color(0xFF16202C),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: scheduled ? null : () => _openGame(row['id'] as String),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Row(children: [
              Text(status.toUpperCase(),
                style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.w900)),
              const Spacer(),
              if (favored) const Icon(Icons.star, color: Colors.amber, size: 18),
              const SizedBox(width: 6),
              Text(scheduled ? '' : '${row['game_pin']}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              side(away, row['away_runs'], 'Visitante'),
              const Padding(padding: EdgeInsets.only(top: 55), child: Text('VS')),
              side(home, row['home_runs'], 'Local'),
            ]),
            const Divider(),
            Text(scheduled
                ? '${date == null ? "Fecha por confirmar" : swlVenueDate(date)} · ${row['stadium'] ?? "Estadio por confirmar"}'
                : official
                ? (swlFinishLabelFromGame(row) ?? 'Final')
                : canceled ? 'Partido cancelado'
                : "${row['is_top'] == true ? 'Alta' : row['is_top'] == false ? 'Baja' : 'Entrada'} ${row['inning']}",
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            if (!scheduled && date != null)
              Text(swlVenueDate(date, withTime: false),
                style: const TextStyle(color: Colors.white70)),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: 'Compartir encuentro',
                icon: const Icon(Icons.share_outlined),
                onPressed: () => swlShareMessage(
                  context,
                  subject: 'Encuentro SWL',
                  message: [
                    '${away?['name'] ?? 'Visitante'} vs ${home?['name'] ?? 'Local'}',
                    if (scheduled && date != null) swlVenueDate(date),
                    if (row['stadium'] case final String stadium when scheduled) stadium,
                    if (!scheduled) '${row['away_runs'] ?? '—'} – ${row['home_runs'] ?? '—'}',
                    status,
                    'Softball World Lineup',
                  ].join(' · '),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

Future<List<Map<String, dynamic>>> _publicFanPlayers(
  SupabaseClient client, {String? term, String? playerId}
) => swlFanDirectory(client, term: term, playerId: playerId);

class _SwlFavoritePlayerName extends StatefulWidget {
  const _SwlFavoritePlayerName({super.key, required this.client, required this.playerId});
  final SupabaseClient client;
  final String playerId;

  @override
  State<_SwlFavoritePlayerName> createState() => _SwlFavoritePlayerNameState();
}

class _SwlFavoritePlayerNameState extends State<_SwlFavoritePlayerName> {
  late Future<List<Map<String, dynamic>>> _profile;
  Timer? _refreshTimer;
  late final String? _account;
  bool get _current => mounted && widget.client.auth.currentUser?.id == _account;

  @override
  void initState() {
    super.initState();
    _account = widget.client.auth.currentUser?.id;
    _profile = swlFanDirectory(widget.client, playerId: widget.playerId);
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_current) return;
      setState(() => _profile = swlFanDirectory(widget.client, playerId: widget.playerId));
    });
  }

  @override
  void didUpdateWidget(covariant _SwlFavoritePlayerName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playerId != widget.playerId || oldWidget.client != widget.client) {
      _profile = swlFanDirectory(widget.client, playerId: widget.playerId);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _profile,
    builder: (_, snapshot) {
      if (!_current || snapshot.hasError) return const Text('Ficha pública no disponible');
      if (snapshot.connectionState != ConnectionState.done) {
        return const Text('Pelotero favorito');
      }
      return Text(snapshot.data?.firstOrNull?['name']?.toString()
          ?? 'Ficha pública no disponible');
    },
  );
}

class _SwlFanRoster extends StatefulWidget {
  const _SwlFanRoster({required this.client, required this.teamId,
    required this.openPlayer, required this.isFavorite, required this.toggleFavorite});

  final SupabaseClient client;
  final String teamId;
  final Future<void> Function(String, String) openPlayer;
  final bool Function(String) isFavorite;
  final Future<void> Function(String, String) toggleFavorite;

  @override
  State<_SwlFanRoster> createState() => _SwlFanRosterState();
}

class _SwlFanRosterState extends State<_SwlFanRoster> {
  late Future<List<Map<String, dynamic>>> _rows;
  Timer? _refreshTimer;
  late final String? _account;
  bool _reading = false;
  bool get _current => mounted && widget.client.auth.currentUser?.id == _account;

  @override
  void initState() {
    super.initState();
    _account = widget.client.auth.currentUser?.id;
    _rows = _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_current && !_reading) setState(() => _rows = _load());
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    _reading = true;
    try {
      final players = <Map<String, dynamic>>[];
      final team = widget.teamId;
      while (_current && widget.teamId == team) {
        final page = await swlFanDirectory(widget.client, teamId: team,
          offset: players.length);
        if (!_current || widget.teamId != team) return [];
        players.addAll(page);
        if (page.length < 25) return players;
      }
      return [];
    } finally {
      _reading = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Roster público')),
    body: FutureBuilder<List<Map<String, dynamic>>>(future: _rows, builder: (_, snapshot) {
      if (!_current || snapshot.hasError) return const Center(child: Text('Roster público no disponible.'));
      if (snapshot.connectionState != ConnectionState.done || !snapshot.hasData) return const SizedBox.shrink();
      final rows = snapshot.data!;
      if (rows.isEmpty) return const Center(child: Text('Sin fichas públicas.'));
      return ListView(children: [SwlCollapsibleSection(title: 'Peloteros del equipo', children: [
        for (final row in rows)
          if (row['id'] case final String id)
            ListTile(title: Text('${row['name']}'), subtitle: Text('${row['code']}'),
              onTap: () => widget.openPlayer(id, '${row['name']}'),
              trailing: SwlFavoriteButton(selected: () => widget.isFavorite('player:$id'),
                toggle: () => widget.toggleFavorite('player:$id', '${row['name']}'))),
      ])]);
    }),
  );
}

class _SwlFanDirectorySearch extends StatefulWidget {
  const _SwlFanDirectorySearch(this.client, this.isFavorite, this.toggleFavorite, this.open);
  final SupabaseClient client;
  final bool Function(String) isFavorite;
  final Future<void> Function(String, String) toggleFavorite;
  final Future<void> Function(bool, Map<String, dynamic>) open;

  @override
  State<_SwlFanDirectorySearch> createState() => _SwlFanDirectorySearchState();
}

class _SwlFanDirectorySearchState extends State<_SwlFanDirectorySearch> {
  final _controller = TextEditingController();
  Future<List<Map<String, dynamic>>>? _teams;
  Future<List<Map<String, dynamic>>>? _players;
  int _filter = 0;
  Timer? _debounce;
  String _term = '';
  bool _morePlayers = true;
  static const _playerPageSize = 25;

  @override
  void initState() {
    super.initState();
    _teams = _registeredTeams();
    _players = _playerPage(0);
  }

  Future<List<Map<String, dynamic>>> _registeredTeams() async {
    final client = widget.client;
    final account = client.auth.currentUser?.id;
    final teams = <Map<String, dynamic>>[];
    const pageSize = 100;
    while (true) {
      final offset = teams.length;
      final page = await swlQueryTeams((columns) async => await client
          .from('teams').select(columns).order('name').order('id')
          .range(offset, offset + pageSize - 1).timeout(const Duration(seconds: 12)));
      if (!mounted || client.auth.currentUser?.id != account) return [];
      teams.addAll(page);
      if (page.length < pageSize) return teams;
    }
  }

  Future<List<Map<String, dynamic>>> _playerPage(int offset) =>
      swlFanDirectory(widget.client, term: _term, offset: offset);

  void _loadMorePlayers(List<Map<String, dynamic>> rows) {
    final term = _term;
    final account = widget.client.auth.currentUser?.id;
    final next = _playerPage(rows.length).then((page) {
      if (!mounted || widget.client.auth.currentUser?.id != account) {
        return <Map<String, dynamic>>[];
      }
      if (_term == term) _morePlayers = page.length == _playerPageSize;
      return [...rows, ...page];
    }, onError: (Object error, StackTrace stack) {
      return rows;
    });
    setState(() => _players = next);
  }

  void _queueSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _submit(value));
  }

  void _submit(String value, {bool closeKeyboard = false}) {
    final term = value.trim();
    _debounce?.cancel();
    if (closeKeyboard) FocusScope.of(context).unfocus();
    setState(() {
      _teams = term.isEmpty ? _registeredTeams() : widget.client.rpc('swl_v59_fan_team_search',
        params: {'p_term': term}).timeout(const Duration(seconds: 12)).then(swlRows);
      _term = term;
      _morePlayers = true;
      _players = term.length == 1 ? null : _playerPage(0);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
    TextField(
      controller: _controller,
      textInputAction: TextInputAction.search,
      onChanged: _queueSearch,
      onSubmitted: (value) => _submit(value, closeKeyboard: true),
      decoration: InputDecoration(
        labelText: 'Nombre, código SWL o equipo',
        suffixIcon: IconButton(tooltip: 'Buscar', icon: const Icon(Icons.search),
          onPressed: () => _submit(_controller.text, closeKeyboard: true)),
      ),
    ),
    Wrap(
      spacing: 8,
      children: [
        for (final (index, label) in const [(0, 'Todos'), (1, 'Equipos'), (2, 'Peloteros')])
          ChoiceChip(
            label: Text(label),
            selected: _filter == index,
            onSelected: (_) => setState(() => _filter = index),
          ),
      ],
    ),
    if (_teams != null)
      Offstage(offstage: _filter == 2, child: _results(context, _teams!, isPlayer: false)),
    if (_players != null)
      Offstage(offstage: _filter == 1, child: _results(context, _players!, isPlayer: true)),
    if (_filter == 2 && _players == null)
      const ListTile(subtitle: Text('Escribe dos caracteres para buscar peloteros.')),
  ]);

  Widget _results(BuildContext context, Future<List<Map<String, dynamic>>> future,
      {required bool isPlayer}) => FutureBuilder<List<Map<String, dynamic>>>(
    future: future,
    builder: (_, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      if (snapshot.hasError) {
        return ListTile(subtitle: Text(isPlayer && _missingRpc(snapshot.error!)
            ? 'El directorio de peloteros aún no está habilitado en Oficial.'
            : 'No se pudo completar esta búsqueda.'));
      }
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return ListTile(
        subtitle: Text(isPlayer ? 'Sin peloteros coincidentes.' : 'Sin equipos coincidentes.'),
      );
      return Column(children: [
        for (final row in rows)
          ListTile(
            leading: isPlayer
                ? const Icon(Icons.person_outline)
                : SwlTeamBadge(url: swlTeamLogo(row)),
            title: Text(row['name']?.toString() ?? (isPlayer ? 'Pelotero' : 'Equipo')),
            subtitle: Text(row[isPlayer ? 'code' : 'team_code']?.toString() ?? ''),
            trailing: row['id'] is! String ? null : SwlFavoriteButton(
              selected: () => widget.isFavorite('${isPlayer ? 'player' : 'team'}:${row['id']}'),
              toggle: () => widget.toggleFavorite('${isPlayer ? 'player' : 'team'}:${row['id']}', '${row['name']}'),
            ),
            onTap: () => widget.open(isPlayer, row),
          ),
        if (isPlayer && _morePlayers && rows.length % _playerPageSize == 0)
          TextButton(
            onPressed: () => _loadMorePlayers(rows),
            child: const Text('Ver más peloteros'),
          ),
      ]);
    },
  );
}

Widget swlFanGameFromNotice(String gameId) => _SwlFanGame(
  gameId: gameId, favorites: const {}, knownTeams: const {}, toggleFavorite: null,
);

class _SwlFanGame extends StatefulWidget {
  const _SwlFanGame({
    required this.gameId,
    required this.favorites,
    required this.knownTeams,
    required this.toggleFavorite,
    this.onStatusChanged,
  });
  final String gameId;
  final VoidCallback? onStatusChanged;
  final Map<String, String> favorites;
  final Map<String, Map<String, dynamic>> knownTeams;
  final Future<void> Function(String, String)? toggleFavorite;

  @override
  State<_SwlFanGame> createState() => _SwlFanGameState();
}

class _SwlFanGameState extends State<_SwlFanGame> {
  final _client = Supabase.instance.client;
  late final RealtimeChannel _channel;
  late final Timer _timer;
  Map<String, dynamic>? _game;
  SwlLiveScoreboardSnapshot? _snapshot;
  bool _liveDetailsAvailable = false;
  bool _loading = false;
  bool _queued = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _channel = _client
        .channel('swl-fan-detail-${widget.gameId}-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'swl_live_games',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.gameId,
          ),
          callback: (_) => unawaited(_read()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public', table: 'swl_v59_fan_game_updates',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq,
            column: 'game_id', value: widget.gameId),
          callback: (_) => unawaited(_read()),
        )
        .subscribe();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      unawaited(_read());
    });
    _read();
  }

  Future<void> _read() async {
    if (_loading) {
      _queued = true;
      return;
    }
    _loading = true;
    try {
      final source = await swlReadFanSource(_client, widget.gameId);
      if (!mounted) return;
      if (source != null) {
        final incoming = SwlLiveScoreboardSnapshot.fromGame(
          Map<String, dynamic>.from(source['game'] as Map),
        );
        if (incoming.version < (_snapshot?.version ?? -1)) return;
        if (_snapshot?.status != incoming.status &&
            (incoming.status == 'CANCELLED' || incoming.status == 'OFFICIAL')) {
          widget.onStatusChanged?.call();
        }
        setState(() {
          _snapshot = incoming;
          _game = {
            'source': source,
            if (source['home'] is Map) 'home': source['home'],
            if (source['away'] is Map) 'away': source['away'],
          };
          _liveDetailsAvailable = true;
          _failed = false;
        });
        return;
      }
      // La ficha pública conserva logos, alineaciones y estadísticas oficiales.
      // El marcador detallado usa la misma fila oficial que la pizarra del mánager.
      final reads = await Future.wait<Map<String, dynamic>?>([
        swlReadSpectatorGame(widget.gameId)
            .then<Map<String, dynamic>?>((value) => value)
            .catchError((Object _) => null),
        _client
            .from('swl_live_games')
            .select(
              'id,game_pin,status,version,inning,is_top,balls,strikes,outs,bases_state,'
              'home_team_id,away_team_id,home_runs,away_runs,home_hits,away_hits,'
              'home_errors,away_errors,home_innings,away_innings,'
              'swl_regulation_innings,swl_final_half_completed,swl_finish_reason',
            )
            .eq('id', widget.gameId)
            .inFilter('status', [
              'IN_PROGRESS',
              'FINAL',
              'OFFICIAL',
              'CANCELLED',
            ])
            .maybeSingle()
            .timeout(const Duration(seconds: 8))
            .catchError((Object _) => null),
      ]);
      final row = reads.last;
      if (!mounted) return;
      if (row == null) {
        throw StateError('Marcador no disponible.');
      }
      final game =
          reads.first ??
          _game ??
          <String, dynamic>{
            'code': row['game_pin'],
            for (final side in ['home', 'away'])
              side: widget.knownTeams[row['${side}_team_id']],
          };
      final publicState = <String, dynamic>{
        'id': widget.gameId,
        'game_pin': game['code'],
        'status': game['status'],
        'version': game['version'],
        'inning': game['inning'],
        'swl_finish_reason': game['finish'],
        'swl_regulation_innings': game['regulation_innings'],
        for (final side in ['home', 'away'])
          if (game[side] case final Map team) ...{
            '${side}_team_id': team['id'],
            for (final field in ['runs', 'hits', 'errors', 'innings'])
              '${side}_$field': team[field],
          },
      };
      final direct = SwlLiveScoreboardSnapshot.fromGame(row);
      final reduced = SwlLiveScoreboardSnapshot.fromGame(publicState);
      final detailed = direct.version >= reduced.version;
      final incoming = detailed ? direct : reduced;
      final current = _snapshot;
      if (current != null &&
          (incoming.version < current.version ||
              (incoming.version == current.version &&
                  _liveDetailsAvailable &&
                  !detailed)))
        return;
      setState(() {
        _game = game;
        _snapshot = incoming;
        _liveDetailsAvailable = detailed;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      _loading = false;
      if (_queued && mounted) {
        _queued = false;
        unawaited(_read());
      }
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    unawaited(_client.removeChannel(_channel));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    final snapshot = _snapshot;
    if (game == null || snapshot == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Partido')),
        body: Center(
          child: _failed
              ? TextButton(
                  onPressed: _read,
                  child: const Text('Volver a consultar el marcador'),
                )
              : const Text('Consultando marcador…'),
        ),
      );
    }
    Map<String, dynamic> team(String side, String id) => {
      ...?widget.knownTeams[id],
      if (game[side] case final Map publicTeam)
        for (final entry in publicTeam.entries)
          if (entry.key is String && entry.value != null)
            entry.key as String: entry.value,
    };
    final home = team('home', snapshot.homeTeamId);
    final away = team('away', snapshot.awayTeamId);
    return SwlAdvancedScoreboard(
      gamePin: snapshot.pin,
      homeTeam: home['name']?.toString() ?? 'Local',
      awayTeam: away['name']?.toString() ?? 'Visitante',
      homeLogo: swlTeamLogo(home),
      awayLogo: swlTeamLogo(away),
      liveSnapshot: snapshot,
      spectator: SwlSpectatorView(
        publicGame: game,
        detailed: _liveDetailsAvailable,
        isFavorite: widget.favorites.containsKey,
        toggleFavorite: switch (widget.toggleFavorite) {
          final toggle? => (key, label) async {
            await toggle(key, label);
            if (mounted) setState(() {});
          },
          _ => null,
        },
      ),
    );
  }
}
