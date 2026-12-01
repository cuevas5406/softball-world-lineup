import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'swl_accumulated_stats.dart';
import 'swl_game_box_data.dart';
import 'swl_official_box_score.dart';
import 'swl_stats_profiles.dart';
import 'swl_team_lookup.dart';

const swlPlayerSurface = Color(0xff080d14);
const _panel = Color(0xff141e2b);
const _yellow = Color(0xffffd83e);
const _red = Color(0xffff555f);
const _brand = 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';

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
    required this.openGame,
    required this.refreshProfile,
    required this.changePhoto,
    required this.changeBio,
    this.legacyStats,
    this.now,
  });

  final SwlRow profile;
  final Future<SwlStatsProfile> Function() loadStats;
  final Future<List<SwlRow>> Function() loadTeams;
  final Future<SwlPlayerSchedule> Function(List<SwlRow>) loadSchedule;
  final SwlOpenPlayerGame openGame;
  final Future<void> Function() refreshProfile;
  final VoidCallback? changePhoto, changeBio;
  final Widget? legacyStats;
  final DateTime? now;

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
  int _tab = 0;
  _Period _period = _Period.year;
  DateTime? _reference;
  String? _team;
  Future<SwlStatsProfile>? _statsFuture;
  Future<List<SwlRow>>? _teamsFuture;
  Future<SwlPlayerSchedule>? _scheduleFuture;
  SwlStatsProfile? _statsSource;
  final _aggregates = <SwlStatsFilter, SwlAccumulatedStats>{};

  DateTime get _date => _reference ?? widget.now ?? DateTime.now();
  Future<SwlStatsProfile> get _stats => _statsFuture ??= widget.loadStats();
  Future<List<SwlRow>> get _teams => _teamsFuture ??= widget.loadTeams();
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
    if (teamId != null) _team = teamId;
  });

  Future<void> _refresh() async {
    setState(() {
      _statsFuture = null;
      _teamsFuture = null;
      _scheduleFuture = null;
    });
    try {
      await widget.refreshProfile();
    } catch (_) {
      // El contenedor de perfil presenta el error y permite reintentar.
    }
  }

  Widget _page(String title, List<Widget> children) => RefreshIndicator(
    onRefresh: _refresh,
    child: LayoutBuilder(builder: (context, constraints) => ListView(
      key: PageStorageKey(title == 'Estadísticas' ? (title, _team) : title),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        constraints.maxWidth > 920 ? (constraints.maxWidth - 880) / 2 : 16,
        18,
        constraints.maxWidth > 920 ? (constraints.maxWidth - 880) / 2 : 16,
        28,
      ),
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        ...children,
      ],
    )),
  );

  Widget _load<T>(Future<T> future, Widget Function(T) content,
      {required VoidCallback retry, Widget? fallback}) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            title: const Text('No se pudo cargar esta información.'),
            trailing: TextButton(onPressed: retry, child: const Text('Reintentar')),
          ),
          if (fallback != null) fallback,
        ]);
      }
      if (snapshot.hasData) return content(snapshot.data as T);
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    },
  );

  void _retryStats() => setState(() => _statsFuture = null);
  void _retryTeams() => setState(() => _teamsFuture = null);
  void _retrySchedule() => setState(() {
    _teamsFuture = null;
    _scheduleFuture = null;
  });

  Widget _home() => _page('Inicio', [
    _PlayerIdentity(profile: widget.profile),
    const SizedBox(height: 20),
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
    const SizedBox(height: 20),
    Wrap(spacing: 8, runSpacing: 8, children: [
      OutlinedButton.icon(onPressed: () => _select(1), icon: const Icon(Icons.bar_chart), label: const Text('Estadísticas')),
      OutlinedButton.icon(onPressed: () => _select(2), icon: const Icon(Icons.calendar_month), label: const Text('Agenda')),
      OutlinedButton.icon(onPressed: () => _select(3), icon: const Icon(Icons.groups_outlined), label: const Text('Mis equipos')),
      OutlinedButton.icon(onPressed: () => _select(4), icon: const Icon(Icons.person_outline), label: const Text('Mi perfil')),
      FilledButton.icon(onPressed: _openCard, icon: const Icon(Icons.badge_outlined), label: const Text('Tarjeta deportiva')),
    ]),
  ]);

  Widget _statistics() => _page('Estadísticas', [
    _load(_stats, (source) {
      final stats = _aggregate(source, _filter);
      final all = _aggregate(source, (from: null, until: null, teamId: null));
      final represented = {for (final (_, team) in all.history) team};
      if (_team case final String team) represented.add(team);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final period in _Period.values)
            ChoiceChip(label: Text(period.label), selected: _period == period,
              onSelected: (_) => setState(() => _period = period)),
          if (_period != _Period.all)
            OutlinedButton.icon(onPressed: _chooseDate, icon: const Icon(Icons.event),
              label: Text(DateFormat('dd/MM/yyyy').format(_date))),
        ]),
        const SizedBox(height: 12),
        DropdownButton<String>(
          value: _team ?? '',
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('Todos los equipos representados')),
            for (final id in represented)
              DropdownMenuItem(value: id, child: Text(source.teams[id]?['name']?.toString() ?? 'Equipo seleccionado')),
          ],
          onChanged: (id) => setState(() => _team = id == '' ? null : id),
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
        _statSection('Bateo', stats.battingLabel),
        _statSection('Pitcheo', stats.pitchingLabel),
        _sectionTitle('Defensa'),
        _metricGrid([
          ('Partidos con posición', '${stats.fieldingAppearances}'),
          ('PO', '—'), ('Asistencias', '—'), ('Errores individuales', '—'),
        ]),
        const SizedBox(height: 16),
        _sectionTitle('Historial oficial'),
        if (stats.history.isEmpty) const ListTile(title: Text('Sin partidos oficiales para este filtro.')),
        for (final (game, team) in stats.history) _officialMatch(game, source.teams, represented: team),
      ]);
    }, retry: _retryStats, fallback: widget.legacyStats),
  ]);

  Future<void> _chooseDate() async {
    final value = await showDatePicker(
      context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100),
    );
    if (mounted && value != null) setState(() => _reference = value);
  }

  Widget _officialMatch(SwlOfficialStatsGame game, Map<String, SwlRow> teams,
      {String? represented}) => _match(game.game, teams, represented: represented, boxScore: true);

  Widget _match(SwlRow row, Map<String, SwlRow> teams, {String? represented,
      required bool boxScore}) {
    final home = teams[row['home_team_id']]?['name'] ?? 'Local';
    final away = teams[row['away_team_id']]?['name'] ?? 'Visitante';
    final code = row['game_pin'] ?? 'Partido';
    final id = row['id'];
    final scheduled = row['status'] == 'SCHEDULED';
    final date = DateTime.tryParse('${row[scheduled ? 'scheduled_at' : 'created_at']}')?.toLocal();
    return Card(child: ListTile(
      title: Text('$away vs. $home'),
      subtitle: Text([
        '$code',
        if (!scheduled) '${row['away_runs'] ?? '—'} – ${row['home_runs'] ?? '—'}',
        if (date != null) DateFormat(scheduled ? 'dd/MM/yyyy HH:mm' : 'dd/MM/yyyy').format(date),
        if (scheduled && date == null) 'Fecha por confirmar',
        if (represented != null && teams[represented]?['name'] != null)
          'Representó a ${teams[represented]!['name']}',
      ].join(' · ')),
      trailing: scheduled || id is! String ? null : Icon(
        boxScore ? Icons.table_chart_outlined : Icons.chevron_right,
        semanticLabel: boxScore ? 'Ver Box Score' : 'Ver encuentro',
      ),
      onTap: scheduled || id is! String ? null : () => widget.openGame(id, teams, boxScore: boxScore),
    ));
  }

  Widget _agenda() => _page('Agenda', [
    _sectionTitle('Partidos'),
    _load(_schedule, (data) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (status, title, empty) in const [
        ('IN_PROGRESS', 'En vivo', 'Sin encuentros activos en tus equipos.'),
        ('SCHEDULED', 'Próximos', 'Sin próximos encuentros visibles.'),
      ]) ...[
        _sectionTitle(title),
        if (!data.games.any((game) => game['status'] == status)) ListTile(title: Text(empty)),
        for (final game in data.games.where((game) => game['status'] == status))
          _match(game, data.teams, boxScore: false),
      ],
    ]), retry: _retrySchedule),
    const SizedBox(height: 12),
    _sectionTitle('Resultados oficiales'),
    _load(_stats, (source) {
      final history = _aggregate(source, (from: null, until: null, teamId: null)).history;
      return Column(children: [
        if (history.isEmpty) const ListTile(title: Text('Sin resultados oficiales relacionados.')),
        for (final (game, team) in history) _officialMatch(game, source.teams, represented: team),
      ]);
    }, retry: _retryStats),
  ]);

  Widget _myTeams() => _page('Mis equipos', [
    _load(_teams, (memberships) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (refuerzo, title) in const [(false, 'Equipo oficial'), (true, 'Refuerzos')]) ...[
        _sectionTitle(title),
        if (!memberships.any((team) => (team['refuerzo'] == true) == refuerzo))
          const ListTile(title: Text('Sin equipo registrado.')),
        for (final team in memberships.where((team) => (team['refuerzo'] == true) == refuerzo))
          _teamTile(team),
      ],
    ]), retry: _retryTeams),
    const SizedBox(height: 12),
    _sectionTitle('Participación oficial por equipo'),
    _load(_stats, (source) {
      final history = _aggregate(source, (from: null, until: null, teamId: null)).history;
      final represented = {for (final (_, team) in history) team};
      return Column(children: [
        if (represented.isEmpty) const ListTile(title: Text('Sin participación oficial registrada.')),
        for (final id in represented)
          Card(child: ExpansionTile(
            title: Text(source.teams[id]?['name']?.toString() ?? 'Equipo'),
            subtitle: Text('${history.where((entry) => entry.$2 == id).length} partidos oficiales'),
            children: [
              TextButton(onPressed: () => _select(1, teamId: id), child: const Text('Ver estadísticas del equipo representado')),
              for (final (game, team) in history.where((entry) => entry.$2 == id))
                _officialMatch(game, source.teams, represented: team),
            ],
          )),
      ]);
    }, retry: _retryStats),
  ]);

  Widget _teamTile(SwlRow team) => Card(child: ListTile(
    leading: SwlTeamBadge(url: swlTeamLogo(team)),
    title: Text(team['name']?.toString() ?? 'Equipo'),
    subtitle: Text(team['team_code']?.toString() ?? 'Código no disponible'),
    trailing: team['id'] is String ? const Icon(Icons.insights_outlined, semanticLabel: 'Ver estadísticas') : null,
    onTap: team['id'] is String ? () => _select(1, teamId: team['id'] as String) : null,
  ));

  Widget _profile() => _page('Mi perfil', [
    _PlayerIdentity(profile: widget.profile),
    const SizedBox(height: 12),
    if ((widget.profile['bio']?.toString() ?? '').trim().isNotEmpty)
      Card(child: ListTile(title: const Text('Sobre mí'), subtitle: Text(widget.profile['bio'].toString()))),
    Wrap(spacing: 8, runSpacing: 8, children: [
      OutlinedButton.icon(onPressed: widget.changePhoto, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Cambiar foto')),
      OutlinedButton.icon(onPressed: widget.changeBio, icon: const Icon(Icons.edit_outlined), label: const Text('Editar información')),
      FilledButton.icon(onPressed: _openCard, icon: const Icon(Icons.badge_outlined), label: const Text('Tarjeta deportiva')),
    ]),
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
        body: _load(_stats, (source) => _SwlSharePlayerCard(
          profile: widget.profile,
          period: _periodCaption(period, filter, date, source.teams),
          stats: _aggregate(source, filter),
        ), retry: () {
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
    colorScheme: const ColorScheme.dark(primary: _yellow, surface: _panel, onPrimary: swlPlayerSurface),
    scaffoldBackgroundColor: swlPlayerSurface,
    cardTheme: const CardThemeData(color: _panel, margin: EdgeInsets.symmetric(vertical: 5)),
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: _theme,
    child: Scaffold(
      body: SafeArea(top: false, bottom: false, child: switch (_tab) {
        1 => _statistics(),
        2 => _agenda(),
        3 => _myTeams(),
        4 => _profile(),
        _ => _home(),
      }),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => _select(index),
        height: 68,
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

Widget _statSection(String title, String line) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    _sectionTitle(title),
    if (line == '—') const ListTile(title: Text('Sin datos suficientes para este filtro.'))
    else _metricGrid([for (final entry in _metrics(line).entries) (entry.key, entry.value)]),
  ],
);

Widget _metricGrid(List<(String, String)> metrics) => Wrap(
  spacing: 8, runSpacing: 8,
  children: [
    for (final (label, value) in metrics)
      DecoratedBox(
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xff354153))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, color: Color(0xffd3dbe7))),
              Text(value, style: const TextStyle(fontSize: 21, color: _yellow, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
  ],
);

class _PlayerIdentity extends StatelessWidget {
  const _PlayerIdentity({required this.profile, this.card = false});
  final SwlRow profile;
  final bool card;

  @override
  Widget build(BuildContext context) {
    final official = swlRows(profile['teams']).where((team) => team['refuerzo'] != true).firstOrNull;
    final photo = profile['photo'] as String?;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xff24344a), Color(0xff101722)]),
        border: const Border(left: BorderSide(color: _red, width: 4)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: card ? 35 : 32,
          backgroundColor: swlPlayerSurface,
          foregroundImage: photo == null ? null : NetworkImage(photo),
          onForegroundImageError: photo == null ? null : (_, _) {},
          child: const Icon(Icons.person_outline, color: _yellow, size: 32),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(profile['name']?.toString() ?? 'Pelotero',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          Text([
            if (profile['number'] != null) '#${profile['number']}',
            if (profile['code'] != null) '${profile['code']}',
          ].join(' · '), style: const TextStyle(color: _yellow, fontWeight: FontWeight.bold)),
          Text([
            if (official?['name'] != null) '${official!['name']}',
            ...[profile['position'], profile['secondary_position']]
                .whereType<String>().where((value) => value.isNotEmpty),
          ].join(' · ')),
        ])),
      ]),
    );
  }
}

class _SwlSharePlayerCard extends StatefulWidget {
  const _SwlSharePlayerCard({required this.profile, required this.period, required this.stats});

  final SwlRow profile;
  final String period;
  final SwlAccumulatedStats stats;

  @override
  State<_SwlSharePlayerCard> createState() => _SwlSharePlayerCardState();
}

class _SwlSharePlayerCardState extends State<_SwlSharePlayerCard> {
  final _boundary = GlobalKey();
  bool _sharing = false;

  Future<void> _share(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    try {
      final photo = widget.profile['photo'];
      if (photo is String) {
        await precacheImage(NetworkImage(photo), context, onError: (_, _) {})
            .timeout(const Duration(seconds: 5), onTimeout: () {});
      }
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
  Widget build(BuildContext context) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 460),
    child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
      RepaintBoundary(
        key: _boundary,
        child: Material(
          color: swlPlayerSurface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Image.asset(_brand, width: 45, height: 45),
                const SizedBox(width: 10),
                const Expanded(child: Text('Softball World Lineup',
                  style: TextStyle(color: _yellow, fontSize: 18, fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 10),
              _PlayerIdentity(profile: widget.profile, card: true),
              const SizedBox(height: 12),
              Text('Rendimiento oficial · ${widget.period}'),
              const SizedBox(height: 10),
              _highlightCards(widget.stats),
              const SizedBox(height: 8),
              const Text('≥ Mínimo confirmado · — Dato insuficiente'),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Builder(builder: (buttonContext) => FilledButton.icon(
        onPressed: _sharing ? null : () => _share(buttonContext),
        icon: const Icon(Icons.share_outlined),
        label: Text(_sharing ? 'Preparando tarjeta…' : 'Compartir por WhatsApp'),
      )),
    ]),
  ));
}
