import 'swl_document_edge.dart';
import 'swl_sports_photo.dart';
import 'swl_identity_document.dart';
import 'swl_ad_banner.dart';
import 'swl_fielding_stats.dart';
import 'swl_stats_performance.dart';
import 'swl_agenda_date.dart';
import 'swl_collapsible_section.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_accumulated_stats.dart';
import 'swl_award_standings.dart';
import 'swl_game_box_data.dart';
import 'swl_official_box_score.dart';
import 'swl_stats_profiles.dart';
import 'swl_tab_pages.dart';
import 'swl_team_lookup.dart';

const swlPlayerSurface = Color(0xff080d14);
const _panel = Color(0xff151b24);
const _muted = Color(0xffb8c2d0);
const _line = Color(0xff2d3847);
const _yellow = Color(0xffffd83e);
const _red = Color(0xffff555f);
const _brand = 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';

const swlConfirmedScheduleUnavailable = 'Los próximos confirmados aún no están disponibles en este entorno.';

class SwlConfirmedScheduleUnavailable implements Exception {
  const SwlConfirmedScheduleUnavailable();
}

typedef SwlPlayerSchedule = ({List<SwlRow> games, Map<String, SwlRow> teams});
typedef SwlOpenPlayerGame = void Function(String id, Map<String, SwlRow> teams,
    {required bool boxScore});

class SwlPlayerHub extends StatefulWidget {
  const SwlPlayerHub({
    super.key,
    required this.profile,
    required this.loadStats,
    required this.loadTeams,
    required this.loadSchedule,
    this.loadConfirmed,
    required this.openGame,
    required this.refreshProfile,
    required this.changePhoto,
    required this.changeBio,
    this.legacyStats,
    this.ranking,
    this.loadNationalTop,
    this.changeVisibility,
    this.changeSportsPhoto,
    this.now,
    this.savedFilter,
    this.saveFilter,
  });

  final SwlRow profile;
  final Future<SwlStatsProfile> Function() loadStats;
  final Future<List<SwlRow>> Function() loadTeams;
  final Future<SwlPlayerSchedule> Function(List<SwlRow>) loadSchedule;
  final Future<SwlPlayerSchedule> Function(List<SwlRow>)? loadConfirmed;
  final SwlOpenPlayerGame openGame;
  final Future<void> Function() refreshProfile;
  final VoidCallback? changePhoto, changeBio, changeVisibility, changeSportsPhoto;
  final Widget? legacyStats, ranking;
  final SwlNationalTopLoad? loadNationalTop;
  final DateTime? now;
  final ({String period, String? team, DateTime? date})? savedFilter;
  final void Function(String period, String? team, DateTime? date)? saveFilter;

  @override
  State<SwlPlayerHub> createState() => _SwlPlayerHubState();
}

enum _Period {
  week('Semana'),
  month('Mes'),
  year('Año'),
  all('Histórico');

  const _Period(this.label);
  final String label;
}

class _SwlPlayerHubState extends State<SwlPlayerHub> {
  final _sections = PageStorageBucket();
  int _tab = 0;
  int _discipline = 0;
  late _Period _period = _Period.values
      .where((period) => period.name == widget.savedFilter?.period)
      .firstOrNull ?? _Period.year;
  late DateTime? _reference = widget.savedFilter?.date;
  late String? _team = widget.savedFilter?.team;
  void _rememberFilter() => widget.saveFilter?.call(_period.name, _team, _reference);
  Future<SwlStatsProfile>? _statsFuture;
  Future<List<SwlRow>>? _teamsFuture;
  Future<SwlPlayerSchedule>? _scheduleFuture, _confirmedFuture;
  SwlStatsProfile? _statsSource;
  final _aggregates = <SwlStatsFilter, SwlAccumulatedStats>{};

  DateTime get _date => _reference ?? widget.now ?? DateTime.now();
  Future<SwlStatsProfile> get _stats => _statsFuture ??= widget.loadStats();
  bool _teamsFailed = false;
  Future<List<SwlRow>> get _teams => _teamsFuture ??= _loadMemberships();
  Future<List<SwlRow>> _loadMemberships() async {
    _teamsFailed = false;
    try {
      return await widget.loadTeams();
    } catch (_) {
      _teamsFailed = true;
      rethrow;
    }
  }

  Future<SwlPlayerSchedule> _confirmed(
      Future<SwlPlayerSchedule> Function(List<SwlRow>) loader) =>
      _confirmedFuture ??= _teams.then(loader);
  Future<SwlPlayerSchedule> get _schedule =>
      _scheduleFuture ??= _teams.then(widget.loadSchedule);

  SwlStatsFilter get _filter {
    final date = _date;
    final monday = DateTime(date.year, date.month, date.day - date.weekday + 1);
    return switch (_period) {
      _Period.week => (from: monday, until: DateTime(monday.year, monday.month, monday.day + 7), teamId: _team),
      _Period.month => (from: DateTime(date.year, date.month), until: DateTime(date.year, date.month + 1), teamId: _team),
      _Period.year => (from: DateTime(date.year), until: DateTime(date.year + 1), teamId: _team),
      _Period.all => (from: null, until: null, teamId: _team),
    };
  }

  @override
  void didUpdateWidget(covariant SwlPlayerHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldRoster = swlRows(oldWidget.profile['teams']);
    final newRoster = swlRows(widget.profile['teams']);
    if (oldRoster.toString() != newRoster.toString()) {
      _teamsFuture = null;
      _scheduleFuture = null;
      _confirmedFuture = null;
    }
  }

  SwlAccumulatedStats _aggregate(SwlStatsProfile source, SwlStatsFilter filter) {
    if (!identical(source, _statsSource)) {
      _statsSource = source;
      _aggregates.clear();
    }
    return _aggregates.putIfAbsent(filter, () => SwlAccumulatedStats(
      source.games, playerId: source.playerId, filter: filter,
    ));
  }

  void _select(int index, {String? teamId}) => setState(() {
    _tab = index;
    if (teamId != null) {
      _team = teamId.isEmpty ? null : teamId;
      _rememberFilter();
    }
  });

  Future<void> _refresh() async {
    setState(() {
      _statsFuture = null;
      _teamsFuture = null;
      _scheduleFuture = null;
      _confirmedFuture = null;
    });
    try {
      await widget.refreshProfile();
    } catch (_) {
      // El contenedor de perfil presenta el error y permite reintentar.
    }
  }

  Widget _page(String title, List<Widget> children) => RefreshIndicator.noSpinner(
    onRefresh: _refresh,
    child: LayoutBuilder(builder: (context, constraints) => ListView(
      key: PageStorageKey(title),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        constraints.maxWidth > 1180 ? (constraints.maxWidth - 1120) / 2 : 16,
        18,
        constraints.maxWidth > 1180 ? (constraints.maxWidth - 1120) / 2 : 16,
        28,
      ),
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1)),
        const SizedBox(height: 16),
        ...children,
      ],
    )),
  );

  Widget _load<T>(Future<T> future, Widget Function(T) content,
      {required VoidCallback retry, Widget? fallback, String? failure}) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            title: Text(snapshot.error is SwlConfirmedScheduleUnavailable
                ? swlConfirmedScheduleUnavailable
                : failure ?? 'No se pudo cargar esta información.'),
            trailing: TextButton(onPressed: retry, child: const Text('Reintentar')),
          ),
          if (fallback != null) fallback,
        ]);
      }
      if (snapshot.hasData) {
        try {
          return content(snapshot.data as T);
        } catch (error, stack) {
          FlutterError.reportError(FlutterErrorDetails(
            exception: error, stack: stack, library: 'SWL Pelotero',
          ));
          return ListTile(
            title: const Text('No se pudo presentar esta información.'),
            trailing: TextButton(onPressed: retry, child: const Text('Reintentar')),
          );
        }
      }
      return const ListTile(subtitle: Text('Consultando información…'));
    },
  );

  void _retryStats() => setState(() => _statsFuture = null);
  void _retryTeams() => setState(() => _teamsFuture = null);
  void _retrySchedule() => setState(() {
    if (_teamsFailed) _teamsFuture = null;
    _scheduleFuture = null;
  });

  Widget _home() => _page('Inicio', [
    _load(_teams, (memberships) => _PlayerIdentity(
        profile: {...widget.profile, 'teams': memberships}),
        retry: _retryTeams, fallback: _PlayerIdentity(profile: widget.profile)),
    const SizedBox(height: 20),
    _adaptivePair(
      _load(_stats, (source) {
      final stats = _aggregate(source, _filter);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Rendimiento oficial · ${_period.label}'),
        const SizedBox(height: 8),
        _highlightCards(stats),
        if (_team != null)
          Padding(padding: const EdgeInsets.only(top: 6),
            child: Text('Equipo representado: ${source.teams[_team]?['name'] ?? 'Equipo seleccionado'}')),
      ]);
    }, retry: _retryStats),
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Accesos'),
      Wrap(spacing: 8, runSpacing: 8, children: [
      OutlinedButton.icon(onPressed: () => _select(1), icon: const Icon(Icons.bar_chart), label: const Text('Estadísticas')),
      OutlinedButton.icon(onPressed: () => _select(2), icon: const Icon(Icons.calendar_month), label: const Text('Agenda')),
      OutlinedButton.icon(onPressed: () => _select(3), icon: const Icon(Icons.groups_outlined), label: const Text('Mis equipos')),
      OutlinedButton.icon(onPressed: () => _select(4), icon: const Icon(Icons.person_outline), label: const Text('Mi perfil')),
      FilledButton.icon(onPressed: _openCard, icon: const Icon(Icons.badge_outlined), label: const Text('Tarjeta deportiva')),
      ]),
    ])),
    if (widget.ranking case final ranking?) ranking,
  ]);

  Widget _statistics() => _page('Estadísticas', [
    _load(_stats, (source) {
      final stats = _aggregate(source, _filter);
      final all = _aggregate(source, (from: null, until: null, teamId: null));
      final represented = {for (final (_, team) in all.history) if (team.isNotEmpty) team};
      if (_team case final String team when team.isNotEmpty) represented.add(team);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final period in _Period.values)
            ChoiceChip(label: Text(period.label, style: TextStyle(color: _period == period ? swlPlayerSurface : _muted)), selected: _period == period,
              onSelected: (_) => setState(() { _period = period; _rememberFilter(); })),
          if (_period != _Period.all)
            OutlinedButton.icon(onPressed: _chooseDate, icon: const Icon(Icons.event),
              label: Text(DateFormat('dd/MM/yyyy').format(_date))),
        ]),
        const SizedBox(height: 12),
        DropdownButton<String>(
          value: represented.contains(_team) ? _team : '',
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('Todos los equipos representados')),
            for (final id in represented)
              DropdownMenuItem(value: id, child: Text(source.teams[id]?['name']?.toString() ?? 'Equipo seleccionado')),
          ],
          onChanged: (id) => setState(() { _team = id == '' ? null : id; _rememberFilter(); }),
        ),
        const SizedBox(height: 8),
        const Text('≥ Mínimo confirmado. — Dato insuficiente o tasa no calculable.'),
        Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
          onPressed: _openCard,
          icon: const Icon(Icons.badge_outlined),
          label: const Text('Tarjeta deportiva'),
        )),
        if (stats.ambiguousParticipation)
          const ListTile(title: Text('El historial contiene representación ambigua.')),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          showSelectedIcon: false,
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? _yellow : _panel),
            foregroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? swlPlayerSurface : _muted),
          ),
          segments: const [
            ButtonSegment(value: 0, label: Text('Bateo')),
            ButtonSegment(value: 1, label: Text('Pitcheo')),
            ButtonSegment(value: 2, label: Text('Defensa')),
          ],
          selected: {_discipline},
          onSelectionChanged: (values) => setState(() => _discipline = values.single),
        ),
        const SizedBox(height: 12),
        _adaptivePair(
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            switch (_discipline) {
              0 => _statSection('Rendimiento al bate', stats.battingLabel),
              1 => _statSection('Rendimiento en el círculo', stats.pitchingLabel),
              _ => SwlCollapsibleSection(title: 'Créditos individuales', children: [
                _metricGrid([
                  ('Partidos en defensa', '${stats.fieldingAppearances}'),
                  ('Partidos con créditos', '${stats.fieldingGamesWithCredits}'),
                  ('PO', SwlFieldingLine.minimumLabel(stats.fielding.putouts)),
                  ('Asistencias', SwlFieldingLine.minimumLabel(stats.fielding.assists)),
                  ('Errores individuales', SwlFieldingLine.minimumLabel(stats.fielding.errors)),
                  ('Doble plays', SwlFieldingLine.minimumLabel(stats.fielding.doublePlays)),
                ]),
              ]),
            },
            if (_discipline == 2 && stats.fieldingByPosition.isNotEmpty)
              SwlCollapsibleSection(title: 'Créditos por posición', children: [
                for (final entry in stats.fieldingByPosition.entries)
                  ListTile(
                    title: Text(entry.key),
                    subtitle: Text([
                      'PO ${SwlFieldingLine.minimumLabel(entry.value.putouts)}',
                      'A ${SwlFieldingLine.minimumLabel(entry.value.assists)}',
                      'E ${SwlFieldingLine.minimumLabel(entry.value.errors)}',
                      'DP ${SwlFieldingLine.minimumLabel(entry.value.doublePlays)}',
                    ].join(' · ')),
                  ),
              ]),
            if (_discipline != 2)
              SwlStatsPerformance(stats: stats, playerId: source.playerId,
                pitching: _discipline == 1),
            if (_discipline != 2) _achievements(stats),
          ]),
          SwlCollapsibleSection(title: 'Historial oficial', children: [
            if (stats.history.isEmpty) const ListTile(title: Text('Sin partidos oficiales para este filtro.')),
            for (final (game, team) in stats.history) _officialMatch(game, source.teams, represented: team),
          ]),
        ),
      ]);
    }, retry: _retryStats, fallback: widget.legacyStats),
  ]);

  Widget _achievements(SwlAccumulatedStats stats) {
    final achievements = _discipline == 1
        ? [('Partidos con 5+ ponches', stats.fiveStrikeoutGames),
           ('Partidos con 10+ ponches', stats.tenStrikeoutGames)]
        : [('Ciclo de bateo', stats.battingCycles),
           ('Partidos con 2+ HR', stats.multiHomeRunGames),
           ('Partidos con 4+ hits', stats.fourHitGames)];
    return SwlCollapsibleSection(
      title: 'Logros confirmados',
      subtitle: Text(_period.label),
      children: [
      if (!achievements.any((item) => item.$2 > 0))
        const ListTile(title: Text('Sin logros confirmados para este filtro.')),
      for (final (label, count) in achievements)
        if (count > 0) ListTile(
          leading: const Icon(Icons.emoji_events_outlined, color: _yellow),
          title: Text(label),
          trailing: Text('$count', style: const TextStyle(
            color: _yellow, fontSize: 20, fontWeight: FontWeight.w900)),
        ),
    ]);
  }

  Future<void> _chooseDate() async {
    final value = await showDatePicker(
      context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100),
    );
    if (mounted && value != null) setState(() { _reference = value; _rememberFilter(); });
  }

  Widget _officialMatch(SwlOfficialStatsGame game, Map<String, SwlRow> teams,
      {String? represented}) => _match(game.game, teams, represented: represented, boxScore: true);

  Widget _match(SwlRow row, Map<String, SwlRow> teams, {String? represented,
      required bool boxScore}) {
    final id = row['id'];
    final scheduled = row['status'] == 'SCHEDULED';
    final live = row['status'] == 'IN_PROGRESS';
    final status = scheduled ? 'Confirmado' : live ? 'En juego' : 'Oficial';
    final date = swlGameDate(row);
    final action = scheduled || id is! String ? null : () => widget.openGame(id, teams, boxScore: boxScore);
    return Card(child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: action,
      child: Padding(padding: const EdgeInsets.all(13), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            _statusLabel(status, color: live ? _red : _yellow),
            const SizedBox(width: 8),
            Expanded(child: Text(scheduled ? '' : '${row['game_pin'] ?? 'Partido'}',
              textAlign: TextAlign.end, style: const TextStyle(color: _muted))),
          ]),
          const SizedBox(height: 12),
          for (final side in const ['away', 'home'])
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
              SwlTeamBadge(url: swlTeamLogo(teams[row['${side}_team_id']]), size: 30),
              const SizedBox(width: 10),
              Expanded(child: Text(
                teams[row['${side}_team_id']]?['name']?.toString() ??
                    (side == 'home' ? 'Local' : 'Visitante'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              )),
              if (!scheduled)
                Text('${row['${side}_runs'] ?? '—'}',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ])),
          const Divider(height: 10),
          Row(children: [
            Expanded(child: Text([
              if (date != null) swlVenueDate(date, withTime: scheduled),
              if (scheduled && date == null) 'Fecha por confirmar',
              if (scheduled) row['stadium']?.toString() ?? 'Estadio por confirmar',
              if (represented != null && teams[represented]?['name'] != null)
                'Representó a ${teams[represented]!['name']}',
            ].join(' · '), style: const TextStyle(color: _muted, fontSize: 12))),
            if (action != null) Icon(
              boxScore ? Icons.table_chart_outlined : Icons.chevron_right,
              semanticLabel: boxScore ? 'Ver Box Score' : 'Ver encuentro', color: _yellow,
            ),
          ]),
        ],
      )),
    ));
  }

  String _agendaGroup(SwlRow game) {
    final status = game['status']?.toString() ?? '';
    if (status != 'SCHEDULED') return status;
    final date = swlParseGameInstant(game['scheduled_at']);
    if (date == null) return 'UNDATED';
    return date.isBefore(widget.now ?? DateTime.now()) ? 'PAST_SCHEDULED' : 'SCHEDULED';
  }

  Widget _agenda() => _page('Agenda', [
    _adaptivePair(
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _load(_schedule, (data) => _scheduleGroups(data, live: true,
        confirmed: widget.loadConfirmed == null),
        retry: _retrySchedule, failure: 'No se pudieron cargar los encuentros en vivo.'),
      if (widget.loadConfirmed case final loader?)
        _load(_confirmed(loader), (data) => _scheduleGroups(data, live: false),
          retry: () => setState(() {
            if (_teamsFailed) _teamsFuture = null;
            _confirmedFuture = null;
          }), failure: 'No se pudieron cargar los próximos encuentros confirmados.'),
    ]),
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    SwlCollapsibleSection(title: 'Resultados oficiales', children: [
    _load(_stats, (source) {
      final history = _aggregate(source, (from: null, until: null, teamId: null)).history;
      return Column(children: [
        if (history.isEmpty) const ListTile(title: Text('Sin resultados oficiales relacionados.')),
        for (final (game, team) in history) _officialMatch(game, source.teams, represented: team),
      ]);
    }, retry: _retryStats),
    ]),
    ])),
  ]);

  List<SwlRow> _agendaRows(List<SwlRow> games, String group) =>
      games.where((game) => _agendaGroup(game) == group).toList()
        ..sort(group == 'SCHEDULED' ? swlCompareScheduled : swlCompareRecentGames);

  Widget _scheduleGroups(SwlPlayerSchedule data, {required bool live, bool confirmed = true}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (status, title, empty) in const [
        ('IN_PROGRESS', 'En vivo', 'Sin encuentros activos en tus equipos.'),
        ('SCHEDULED', 'Próximos con fecha', 'Sin próximos encuentros con fecha.'),
        ('UNDATED', 'Fecha por confirmar', 'Sin encuentros pendientes de fecha.'),
        ('PAST_SCHEDULED', 'Programados con fecha vencida', 'Sin encuentros programados vencidos.'),
      ])
        if (status == 'IN_PROGRESS' ? live : confirmed)
          SwlCollapsibleSection(title: title, children: [
          if (!data.games.any((game) => _agendaGroup(game) == status))
            ListTile(title: Text(empty)),
          for (final game in _agendaRows(data.games, status))
            _match(game, data.teams, boxScore: false),
        ]),
    ]);

  Widget _myTeams() => _page('Mis equipos', [
    _adaptivePair(
    _load(_teams, (memberships) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (refuerzo, title) in const [(false, 'Equipo oficial'), (true, 'Refuerzos')])
        SwlCollapsibleSection(title: title, children: [
        if (!memberships.any((team) => (team['refuerzo'] == true) == refuerzo))
          const ListTile(title: Text('Sin equipo registrado.')),
        for (final team in memberships.where((team) => (team['refuerzo'] == true) == refuerzo))
          _teamTile(team),
        ]),
    ]), retry: _retryTeams),
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _sectionTitle('Participación oficial por equipo'),
    _load(_stats, (source) {
      final history = _aggregate(source, (from: null, until: null, teamId: null)).history;
      final represented = {for (final (_, team) in history) team};
      return Column(children: [
        if (represented.isEmpty) const ListTile(title: Text('Sin participación oficial registrada.')),
        for (final id in represented)
          SwlCollapsibleSection(
            storageId: 'represented-team-$id',
            title: source.teams[id]?['name']?.toString() ?? 'Equipo',
            subtitle: Text('${history.where((entry) => entry.$2 == id).length} partidos oficiales'),
            children: [
              TextButton(onPressed: () => _select(1, teamId: id), child: const Text('Ver estadísticas del equipo representado')),
              for (final (game, team) in history.where((entry) => entry.$2 == id))
                _officialMatch(game, source.teams, represented: team),
            ],
          ),
      ]);
    }, retry: _retryStats),
    ])),
  ]);

  Widget _teamTile(SwlRow team) => Card(child: ListTile(
    contentPadding: const EdgeInsets.all(14),
    leading: SwlTeamBadge(url: swlTeamLogo(team), size: 44),
    title: Text(team['name']?.toString() ?? 'Equipo',
      style: const TextStyle(fontWeight: FontWeight.w800)),
    subtitle: Text(team['team_code']?.toString() ?? 'Código no disponible',
      style: const TextStyle(color: _muted)),
    trailing: team['id'] is String
        ? const Icon(Icons.insights_outlined, color: _yellow, semanticLabel: 'Ver estadísticas')
        : null,
    onTap: team['id'] is String ? () => _select(1, teamId: team['id'] as String) : null,
  ));

  Widget _profile() => _page('Mi perfil', [
    _adaptivePair(
      _load(_teams, (memberships) => _PlayerIdentity(
        profile: {...widget.profile, 'teams': memberships}),
        retry: _retryTeams, fallback: _PlayerIdentity(profile: widget.profile)),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if ((widget.profile['bio']?.toString() ?? '').trim().isNotEmpty)
          Card(child: ListTile(title: const Text('Sobre mí'), subtitle: Text(widget.profile['bio'].toString()))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: widget.changePhoto, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Cambiar foto')),
          if (!swlUnifiedPhotoEnabled && widget.changeSportsPhoto != null)
            OutlinedButton.icon(onPressed: widget.changeSportsPhoto,
              icon: const Icon(Icons.photo_camera_outlined), label: const Text('Foto deportiva pública')),
          OutlinedButton.icon(onPressed: widget.changeBio, icon: const Icon(Icons.edit_outlined), label: const Text('Editar información')),
          if (widget.changeVisibility != null)
            OutlinedButton.icon(onPressed: widget.changeVisibility,
              icon: const Icon(Icons.visibility_outlined), label: Text(switch (widget.profile['public_visibility']) {
                'public' => 'Visibilidad deportiva · Pública',
                'hidden' => 'Visibilidad deportiva · Oculta',
                'pending' => 'Visibilidad deportiva · Pendiente',
                _ => 'Visibilidad deportiva',
              })),
          if (swlDocumentEdgeEnabled)
            OutlinedButton.icon(
              onPressed: () => swlShowIdentityDocument(context, Supabase.instance.client),
              icon: const Icon(Icons.lock_outline), label: const Text('Documento privado')),
          FilledButton.icon(onPressed: _openCard, icon: const Icon(Icons.badge_outlined), label: const Text('Tarjeta deportiva')),
        ]),
      ]),
    ),
  ]);

  void _openCard() {
    final period = _period.label;
    final filter = _filter;
    final date = _date;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (context) => Theme(
      data: _theme,
      child: Scaffold(
        backgroundColor: swlPlayerSurface,
        appBar: AppBar(title: const Text('Tarjeta deportiva')),
        body: _load(_stats, (source) => _load(_teams, (memberships) => _SwlSharePlayerCard(
          profile: {...widget.profile, 'teams': memberships},
          period: _periodCaption(period, filter, date, source.teams),
          stats: _aggregate(source, filter),
          playerId: source.playerId,
          rankingDay: period == 'Histórico'
              ? swlVenueClock(widget.now ?? DateTime.now()) : date,
          loadNationalTop: widget.loadNationalTop ??
              (swlNationalTopCardEnabled ? swlReadNationalTop : null),
        ), retry: _retryTeams), retry: () {
          Navigator.of(context).pop();
          _retryStats();
        }),
      ),
    )));
  }

  String _periodCaption(String label, SwlStatsFilter filter, DateTime date,
      Map<String, SwlRow> teams) {
    final span = switch (label) {
      'Semana' => 'Semana del ${DateFormat('dd/MM/yyyy').format(filter.from!)}',
      'Mes' => DateFormat('MM/yyyy').format(date),
      'Año' => '${date.year}',
      _ => 'Histórico',
    };
    return [span, if (filter.teamId != null)
      teams[filter.teamId]?['name']?.toString() ?? 'Equipo seleccionado',
    ].join(' · ');
  }

  static final _theme = ThemeData(
    brightness: Brightness.dark,
    fontFamilyFallback: const ['SwlMath'],
    colorScheme: const ColorScheme.dark(
      primary: _yellow, secondary: _yellow, secondaryContainer: _yellow,
      onSecondaryContainer: swlPlayerSurface, surface: _panel,
      onPrimary: swlPlayerSurface, outline: _line,
    ),
    chipTheme: const ChipThemeData(
      selectedColor: _yellow, secondarySelectedColor: _yellow,
      secondaryLabelStyle: TextStyle(color: swlPlayerSurface, fontWeight: FontWeight.w800),
      side: BorderSide(color: _line),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: _panel,
      indicatorColor: _yellow,
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
        color: states.contains(WidgetState.selected) ? swlPlayerSurface : _muted,
      )),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
        color: states.contains(WidgetState.selected) ? _yellow : _muted,
        fontSize: 11, fontWeight: FontWeight.w700,
      )),
    ),
    scaffoldBackgroundColor: swlPlayerSurface,
    cardTheme: CardThemeData(
      color: _panel,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _line)),
    ),
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: _theme,
    child: Scaffold(
      body: SafeArea(top: false, bottom: false, child: Column(children: [
        Expanded(child: PageStorage(bucket: _sections, child: SwlTabPages(
          index: _tab, count: 5, onChanged: _select,
          buildPage: (_, index) => SwlSectionVisibility(visible: index == _tab, child: switch (index) {
            1 => _statistics(),
            2 => _agenda(),
            3 => _myTeams(),
            4 => _profile(),
            _ => _home(),
          }),
        ))),
        SwlAdBanner(
          key: const ValueKey('player-fixed-ad'),
          readOnly: true,
          publicCampaigns: true,
          scopes: {'team': {
            for (final team in swlRows(widget.profile['teams']))
              if (team['id']?.toString() case final String id when id.isNotEmpty) id,
          }},
        ),
      ])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => _select(index),
        height: 64,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), label: 'Estadísticas'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: 'Agenda'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), label: 'Equipos'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Perfil'),
        ],
      ),
    ),
  );
}

Widget _sectionTitle(String title) => Padding(
  padding: const EdgeInsets.only(top: 12, bottom: 6),
  child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
);

Map<String, String> _metrics(String line) => {
  for (final cell in line.split(' · '))
    if (cell.lastIndexOf(' ') > 0)
      cell.substring(0, cell.lastIndexOf(' ')): cell.substring(cell.lastIndexOf(' ') + 1),
};

Widget _highlightCards(SwlAccumulatedStats stats) {
  final bat = _metrics(stats.battingLabel);
  final pitch = _metrics(stats.pitchingLabel);
  return _metricGrid([
    ('AVE', bat['AVE'] ?? '—'), ('HR (bateo)', bat['HR'] ?? '—'),
    ('IP', pitch['IP'] ?? '—'), ('ERA', pitch['ERA'] ?? '—'),
  ]);
}

Widget _statSection(String title, String line) => SwlCollapsibleSection(
  title: title,
  children: [
    if (line == '—') const ListTile(title: Text('Sin datos suficientes para este filtro.'))
    else _metricGrid([for (final entry in _metrics(line).entries) (entry.key, entry.value)], compact: true),
  ],
);

Widget _adaptivePair(Widget first, Widget second) => LayoutBuilder(
  builder: (context, constraints) {
    if (constraints.maxWidth < 680) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        first, const SizedBox(height: 14), second,
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: first), const SizedBox(width: 18), Expanded(child: second),
    ]);
  },
);

Widget _statusLabel(String label, {Color color = _yellow}) => DecoratedBox(
  decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(6)),
  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Text(label.toUpperCase(), style: TextStyle(
      color: color, fontWeight: FontWeight.w800, letterSpacing: .65, fontSize: 10,
    ))),
);

Widget _metricGrid(List<(String, String)> metrics, {bool compact = false}) => LayoutBuilder(
  builder: (context, constraints) {
    final columns = constraints.maxWidth >= 430 ? 4 :
        compact && constraints.maxWidth >= 350 &&
            MediaQuery.textScalerOf(context).scale(26) <= 32 ? 3 : 2;
    final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (label, value) in metrics)
        SizedBox(width: width, child: DecoratedBox(
          decoration: BoxDecoration(
            color: _panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line),
          ),
          child: Padding(padding: const EdgeInsets.all(11), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(value, style: const TextStyle(fontSize: 26, height: 1.05,
                color: _yellow, fontWeight: FontWeight.w900, fontFeatures: [ui.FontFeature.tabularFigures()])),
              const SizedBox(height: 5),
              Text(label, style: const TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600)),
            ],
          )),
        )),
    ]);
  },
);

class _PlayerIdentity extends StatelessWidget {
  const _PlayerIdentity({required this.profile, this.card = false});
  final SwlRow profile;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final official = swlRows(profile['teams']).where((team) => team['refuerzo'] != true).firstOrNull;
    final photo = profile['photo'] as String?;
    final name = profile['name']?.toString().trim() ?? '';
    final initials = name.split(RegExp(r'\s+')).where((word) => word.isNotEmpty)
        .take(2).map((word) => word.characters.first).join().toUpperCase();
    final meta = [
      if (profile['number'] != null) '#${profile['number']}',
      if (profile['code'] != null) '${profile['code']}',
    ].join(' · ');
    return Container(
      padding: EdgeInsets.all(card ? 15 : 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xff252e3a), Color(0xff141b25), Color(0xff0e131b)],
        ),
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Container(
          width: 3, height: 57,
          decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle, border: Border.all(color: _yellow, width: 1.4),
          ),
          child: CircleAvatar(
            radius: card ? 38 : 36, backgroundColor: swlPlayerSurface,
            child: Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
              Center(child: Text(initials.isEmpty ? 'SWL' : initials,
                style: const TextStyle(color: _yellow, fontSize: 21, fontWeight: FontWeight.w900))),
              if (photo != null && photo.isNotEmpty)
                ClipOval(child: Image.network(photo,
                  key: ValueKey(profile['code'] ?? photo),
                  fit: BoxFit.cover, gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                )),
            ]),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (official?['name'] != null)
            Row(children: [
              SwlTeamBadge(url: swlTeamLogo(official), size: 26),
              const SizedBox(width: 7),
              Expanded(child: Text('${official!['name']}'.toUpperCase(),
                style: const TextStyle(color: _muted, fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w800))),
            ]),
          Text(name.isEmpty ? 'Pelotero' : name, style: TextStyle(fontSize: card ? 23 : 27,
            height: 1.05, letterSpacing: -.7, fontWeight: FontWeight.w900)),
          const SizedBox(height: 7),
          Text(meta, style: const TextStyle(color: _yellow, fontWeight: FontWeight.w800)),
          if (profile['position'] != null || profile['secondary_position'] != null)
            Text([profile['position'], profile['secondary_position']].whereType<String>()
              .where((value) => value.isNotEmpty).join(' / '), style: const TextStyle(color: _muted)),
        ])),
      ]),
    );
  }
}

class _SwlSharePlayerCard extends StatefulWidget {
  const _SwlSharePlayerCard({
    required this.profile, required this.period, required this.stats,
    required this.playerId, required this.rankingDay, required this.loadNationalTop,
  });

  final SwlRow profile;
  final String period;
  final SwlAccumulatedStats stats;
  final String? playerId;
  final DateTime rankingDay;
  final SwlNationalTopLoad? loadNationalTop;

  @override
  State<_SwlSharePlayerCard> createState() => _SwlSharePlayerCardState();
}

class _SwlSharePlayerCardState extends State<_SwlSharePlayerCard> {
  final _boundary = GlobalKey();
  bool _sharing = false;
  bool _useInitials = false;
  late int _discipline = widget.profile['position'] == 'P' ||
      widget.profile['secondary_position'] == 'P' ? 1 : 0;
  bool get _pitching => _discipline == 1;
  final _ranks = <SwlAwardKind, Future<SwlAwardPosition?>>{};

  Future<SwlAwardPosition?>? _selectedRank() {
    final id = widget.playerId;
    final load = widget.loadNationalTop;
    if (_discipline == 2 || id == null || id.trim().isEmpty || load == null) {
      return null;
    }
    final kind = _pitching ? SwlAwardKind.pitching : SwlAwardKind.batting;
    return _ranks.putIfAbsent(kind, () async {
      try {
        final award = await load(kind, widget.rankingDay)
            .timeout(const Duration(seconds: 20));
        return swlNationalTopPosition(award, id);
      } catch (_) {
        // The card and its export remain available if ranking is unavailable.
        return null;
      }
    });
  }

  @override
  void didUpdateWidget(covariant _SwlSharePlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playerId != widget.playerId ||
        oldWidget.rankingDay.year != widget.rankingDay.year ||
        oldWidget.loadNationalTop != widget.loadNationalTop) {
      _ranks.clear();
    }
  }

  Widget _specialtyMetrics() {
    if (_discipline == 2) {
      final credits = _metrics(widget.stats.fieldingCreditLabel);
      return _metricGrid([
        for (final label in const ['PO', 'A', 'E', 'DP']) (label, credits[label] ?? '—'),
        ('PD', widget.stats.fieldingPercentageLabel),
      ]);
    }
    final metrics = _metrics(_pitching ? widget.stats.pitchingLabel : widget.stats.battingLabel);
    final labels = _pitching
        ? const ['ERA', 'WHIP', 'IP', 'K', 'H', 'BF']
        : const ['AVE', 'HR', 'H', 'CE', 'CA', 'BB'];
    return _metricGrid([for (final label in labels) (label, metrics[label] ?? '—')]);
  }

  Future<bool> _prepareImage(String url) async {
    var decoded = true;
    try {
      await precacheImage(NetworkImage(url), context,
        onError: (_, _) => decoded = false,
      ).timeout(const Duration(seconds: 5));
      return decoded;
    } catch (_) {
      return false;
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    try {
      final photo = widget.profile['photo'];
      if (photo is String && photo.isNotEmpty && !_useInitials) {
        final loaded = await _prepareImage(photo);
        if (!mounted) return;
        if (!loaded) setState(() => _useInitials = true);
      }
      if (!mounted) return;
      final official = swlRows(widget.profile['teams'])
          .where((team) => team['refuerzo'] != true).firstOrNull;
      final logo = swlTeamLogo(official);
      if (logo != null && logo.isNotEmpty) await _prepareImage(logo);
      if (!mounted) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary = _boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null || !mounted) return;
        final code = (widget.profile['code']?.toString() ?? 'SWL')
            .replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '');
        await SharePlus.instance.share(ShareParams(
          title: 'Tarjeta deportiva $code',
          files: [XFile.fromData(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), mimeType: 'image/png')],
          fileNameOverrides: ['Tarjeta-$code.png'],
          sharePositionOrigin: origin,
        ));
      } finally {
        image.dispose();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo compartir la tarjeta.')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<SwlAwardPosition?>(
    future: _selectedRank(),
    builder: (context, snapshot) {
      final rank = snapshot.connectionState == ConnectionState.done ? snapshot.data : null;
      final loadingRank = snapshot.connectionState == ConnectionState.waiting;
      return _buildCard(rank, loadingRank: loadingRank);
    },
  );

  Widget _buildCard(SwlAwardPosition? rank, {required bool loadingRank}) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 482),
    child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 0, label: Text('Bateo')),
          ButtonSegment(value: 1, label: Text('Pitcheo')),
          ButtonSegment(value: 2, label: Text('Defensa')),
        ],
        selected: {_discipline},
        onSelectionChanged: _sharing ? null : (value) => setState(() => _discipline = value.first),
      ),
      const SizedBox(height: 12),
      RepaintBoundary(
        key: _boundary,
        child: Material(
          color: swlPlayerSurface,
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 4, child: ColoredBox(color: _yellow)),
              const SizedBox(height: 11),
              Row(children: [
                Image.asset(_brand, width: 48, height: 48),
                const SizedBox(width: 9),
                const Expanded(child: Text('SOFTBALL WORLD LINEUP',
                  style: TextStyle(color: _yellow, fontSize: 13, letterSpacing: 1.4, fontWeight: FontWeight.w900))),
              ]),
              const SizedBox(height: 12),
              _PlayerIdentity(profile: _useInitials ? {...widget.profile, 'photo': null} : widget.profile, card: true),
              const SizedBox(height: 12),
              Text('Rendimiento oficial · ${widget.period}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(const ['BATEO', 'PITCHEO', 'DEFENSA'][_discipline], style: const TextStyle(color: _yellow, fontWeight: FontWeight.w900)),
              if (_discipline != 2 && rank != null) ...[
                const SizedBox(height: 6),
                Row(children: [
                  const Icon(Icons.emoji_events_outlined, color: _yellow, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text('#${rank.place} nacional · Top 100 · ${widget.rankingDay.year}',
                    style: const TextStyle(color: _yellow, fontWeight: FontWeight.w800))),
                ]),
              ],
              const SizedBox(height: 8),
              _specialtyMetrics(),
              if (_pitching && widget.stats.fiveStrikeoutGames > 0) ...[
                const SizedBox(height: 12),
                const Text('LOGROS CONFIRMADOS', style: TextStyle(
                  color: _yellow, fontWeight: FontWeight.w900)),
                for (final (label, count) in [
                  ('Partidos con 5+ ponches', widget.stats.fiveStrikeoutGames),
                  ('Partidos con 10+ ponches', widget.stats.tenStrikeoutGames),
                ])
                  if (count > 0) Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      const Icon(Icons.emoji_events_outlined, color: _yellow, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(label)),
                      Text('$count', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ],
              if (_discipline == 0 && (widget.stats.battingCycles > 0 ||
                  widget.stats.multiHomeRunGames > 0 || widget.stats.fourHitGames > 0)) ...[
                const SizedBox(height: 12),
                const Text('LOGROS CONFIRMADOS', style: TextStyle(
                  color: _yellow, fontWeight: FontWeight.w900)),
                for (final (label, count) in [
                  ('Ciclo de bateo', widget.stats.battingCycles),
                  ('Partidos con 2+ HR', widget.stats.multiHomeRunGames),
                  ('Partidos con 4+ hits', widget.stats.fourHitGames),
                ])
                  if (count > 0) Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      const Icon(Icons.emoji_events_outlined, color: _yellow, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(label)),
                      Text('$count', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ],
              const SizedBox(height: 8),
              const Text('≥ Mínimo confirmado · — Dato insuficiente', style: TextStyle(color: _muted, fontSize: 11)),
              const SizedBox(height: 10),
              const SizedBox(height: 3, child: ColoredBox(color: _red)),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Builder(builder: (buttonContext) => FilledButton.icon(
        onPressed: _sharing || loadingRank ? null : () => _share(buttonContext),
        icon: const Icon(Icons.share_outlined),
        label: Text(_sharing || loadingRank ? 'Preparando tarjeta…' : 'Compartir por WhatsApp'),
      )),
    ]),
  ));
}
