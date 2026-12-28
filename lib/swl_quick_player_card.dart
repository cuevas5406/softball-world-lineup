import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import 'swl_favorite_button.dart';
import 'swl_share_message.dart';
import 'package:flutter/material.dart';
import 'swl_accumulated_stats.dart';
import 'swl_agenda_date.dart';
import 'swl_award_standings.dart';
import 'swl_stats_profiles.dart';
import 'swl_team_lookup.dart';

Future<void> swlShowQuickPlayerCard(
  BuildContext context, {
  required String name,
  String? matchStats,
  required Future<SwlStatsProfile> Function()? load,
  Future<Map<String, dynamic>?> Function()? loadIdentity,
  SwlNationalTopLoad? loadNationalTop,
  String? teamLogo,
  bool revalidatePublic = false,
  bool Function()? isFavorite,
  Future<void> Function()? toggleFavorite,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _QuickPlayerCard(name: name, matchStats: matchStats, load: load, loadIdentity: loadIdentity, teamLogo: teamLogo,
      isFavorite: isFavorite, toggleFavorite: toggleFavorite, revalidatePublic: revalidatePublic,
      loadNationalTop: loadNationalTop ?? (swlNationalTopCardEnabled ? swlReadNationalTop : null)),
  );
}

class _QuickPlayerCard extends StatefulWidget {
  const _QuickPlayerCard({required this.name, required this.matchStats, required this.load, this.loadIdentity, this.teamLogo, this.isFavorite, this.toggleFavorite, this.revalidatePublic = false, this.loadNationalTop});
  final bool revalidatePublic;
  final SwlNationalTopLoad? loadNationalTop;
  final String name;
  final String? matchStats;
  final bool Function()? isFavorite;
  final Future<void> Function()? toggleFavorite;
  final String? teamLogo;
  final Future<Map<String, dynamic>?> Function()? loadIdentity;
  final Future<SwlStatsProfile> Function()? load;
  @override
  State<_QuickPlayerCard> createState() => _QuickPlayerCardState();
}

class _QuickPlayerCardState extends State<_QuickPlayerCard> with WidgetsBindingObserver {
  final _imageBoundary = GlobalKey();
  bool _sharingImage = false;
  Future<SwlStatsProfile>? _history;
  int _discipline = 0;
  Future<Map<String, dynamic>?>? _identity;
  @override
  void initState() {
    super.initState();
    if (widget.revalidatePublic) {
      WidgetsBinding.instance.addObserver(this);
      unawaited(_verifyPublic());
      _publicTimer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_verifyPublic()));
    } else {
      _identity = widget.loadIdentity == null ? null : Future.sync(widget.loadIdentity!);
      _history = widget.load == null ? null : Future.sync(widget.load!);
    }
  }

  Timer? _publicTimer;
  bool _checkingPublic = false;
  bool _publicAllowed = false;
  int _publicEpoch = 0;
  bool _publicSuspended = false;
  bool _publicCheckQueued = false;

  Future<void> _verifyPublic() async {
    if (!mounted || _publicSuspended) return;
    if (_checkingPublic) { _publicCheckQueued = true; return; }
    final epoch = _publicEpoch;
    _checkingPublic = true;
    setState(() => _publicAllowed = false);
    try {
      final row = await widget.loadIdentity?.call();
      if (!mounted || _publicSuspended || epoch != _publicEpoch) return;
      if (row == null) {
        setState(() { _identity = null; _history = null; });
        return;
      }
      setState(() {
        _identity = Future.value(row);
        _history ??= widget.load == null ? null : Future.sync(widget.load!);
        _publicAllowed = true;
      });
    } catch (_) {
      if (mounted && epoch == _publicEpoch) setState(() { _identity = null; _history = null; });
    } finally {
      _checkingPublic = false;
      if (_publicCheckQueued && mounted && !_publicSuspended) {
        _publicCheckQueued = false;
        unawaited(_verifyPublic());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.revalidatePublic || !mounted) return;
    if (state == AppLifecycleState.resumed) {
      _publicSuspended = false;
      unawaited(_verifyPublic());
    } else {
      _publicEpoch++;
      _publicSuspended = true;
      setState(() { _publicAllowed = false; _identity = null; _history = null; });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _publicTimer?.cancel();
    super.dispose();
  }

  Future<void> _shareImage(BuildContext context, String code) async {
    if (_sharingImage) return;
    final epoch = _publicEpoch;
    final anchor = context.findRenderObject();
    final origin = anchor is RenderBox && anchor.hasSize
        ? anchor.localToGlobal(Offset.zero) & anchor.size : null;
    setState(() => _sharingImage = true);
    try {
      if (widget.revalidatePublic) {
        final current = await widget.loadIdentity?.call();
        if (!mounted || !_publicAllowed || epoch != _publicEpoch) return;
        if ((current?['code'] ?? current?['universal_id'])?.toString() != code) {
          setState(() { _publicAllowed = false; _identity = null; _history = null; });
          return;
        }
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || epoch != _publicEpoch ||
          (widget.revalidatePublic && !_publicAllowed)) return;
      final boundary = _imageBoundary.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return;
      final image = await boundary.toImage(pixelRatio: 2);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null || !mounted || epoch != _publicEpoch ||
            (widget.revalidatePublic && !_publicAllowed)) return;
        final safeCode = code.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '');
        await SharePlus.instance.share(ShareParams(
          title: 'Ficha deportiva SWL',
          files: [XFile.fromData(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            mimeType: 'image/png',
          )],
          fileNameOverrides: ['Ficha-$safeCode.png'],
          sharePositionOrigin: origin,
        ));
      } finally {
        image.dispose();
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(content: Text('No se pudo compartir la ficha como imagen.')),
      );
    } finally {
      if (mounted) setState(() => _sharingImage = false);
    }
  }

  Widget _achievements(SwlAccumulatedStats stats) {
    final achievements = _discipline == 1
        ? [('Partidos con 5+ ponches', stats.fiveStrikeoutGames),
           ('Partidos con 10+ ponches', stats.tenStrikeoutGames)]
        : [('Ciclo de bateo', stats.battingCycles),
           ('Partidos con 2+ HR', stats.multiHomeRunGames),
           ('Partidos con 4+ hits', stats.fourHitGames)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 16),
      Text('Logros confirmados', style: Theme.of(context).textTheme.titleMedium),
      if (!achievements.any((item) => item.$2 > 0))
        const ListTile(title: Text('Sin logros confirmados para este período.')),
      for (final (label, count) in achievements)
        if (count > 0) ListTile(
          leading: const Icon(Icons.emoji_events_outlined, color: Colors.amber),
          title: Text(label),
          trailing: Text('$count', style: const TextStyle(color: Colors.amber,
            fontSize: 20, fontWeight: FontWeight.bold)),
        ),
    ]);
  }

  Widget _metricGrid(String source, List<String> priority) {
    final metrics = <String, String>{};
    for (final part in source.split(' · ')) {
      final split = part.indexOf(' ');
      if (split > 0) metrics[part.substring(0, split)] = part.substring(split + 1);
    }
    if (metrics.isEmpty) return const ListTile(title: Text('Sin estadísticas verificadas para este período.'));
    final ordered = [...priority.where(metrics.containsKey), ...metrics.keys.where((key) => !priority.contains(key))];
    return LayoutBuilder(builder: (context, constraints) {
      final width = (constraints.maxWidth - 16) / 3;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final key in ordered)
          SizedBox(width: width, child: Card(
            margin: EdgeInsets.zero,
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(children: [
                Text(key, style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 4),
                FittedBox(fit: BoxFit.scaleDown, child: Text(metrics[key]!,
                  style: const TextStyle(color: Colors.amber, fontSize: 22, fontWeight: FontWeight.bold))),
              ])),
          )),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) => widget.revalidatePublic && !_publicAllowed
      ? SafeArea(child: ListTile(title: Text(_checkingPublic ? 'Verificando ficha pública…' : 'Ficha pública no disponible'),
          trailing: IconButton(tooltip: 'Cerrar ficha', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))))
      : SafeArea(
    child: FractionallySizedBox(
      heightFactor: .8,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            SwlTeamBadge(url: widget.teamLogo, size: 44),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.name, style: Theme.of(context).textTheme.headlineSmall)),
            IconButton(tooltip: 'Cerrar ficha', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          if (_identity != null)
            FutureBuilder<Map<String, dynamic>?>(
              future: _identity,
              builder: (_, snapshot) {
                final row = snapshot.data;
                if (row == null) return const SizedBox.shrink();
                final code = (row['code'] ?? row['universal_id'])?.toString();
                final number = (row['number'] ?? row['jersey_number'])?.toString();
                final photo = (row['photo_url'] ?? row['photo'])?.toString();
                final uri = Uri.tryParse(photo ?? '');
                final image = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
                    ? NetworkImage(uri.toString()) : null;
                return Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(child: RepaintBoundary(key: _imageBoundary,
                      child: Material(child: Padding(padding: const EdgeInsets.all(8), child: Row(children: [
                    CircleAvatar(radius: 32, foregroundImage: image,
                      onForegroundImageError: image == null ? null : (_, _) {},
                      child: const Icon(Icons.person, size: 32)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (row['name'] case final String publicName)
                        Text(publicName, style: Theme.of(context).textTheme.titleMedium),
                      Text([if (number != null) '#$number', if (code != null) code].join(' · '),
                        style: Theme.of(context).textTheme.titleMedium),
                      if (row['primary_position'] case final String primary)
                        Text([primary, if (row['secondary_position'] case final String secondary) secondary].join(' / ')),
                    ])),
                    ]))))),
                    if (widget.revalidatePublic && code != null && code.isNotEmpty)
                      IconButton(tooltip: 'Compartir ficha como imagen',
                        icon: const Icon(Icons.image_outlined),
                        onPressed: _sharingImage ? null : () => _shareImage(context, code)),
                    if (widget.isFavorite != null && widget.toggleFavorite != null)
                      SwlFavoriteButton(selected: widget.isFavorite!, toggle: widget.toggleFavorite!),
                    if (code != null && code.isNotEmpty)
                      IconButton(
                        tooltip: 'Compartir código SWL',
                        icon: const Icon(Icons.share_outlined),
                        onPressed: () => swlShareMessage(
                          context,
                          subject: 'Ficha deportiva SWL',
                          message: '${row['name'] ?? widget.name} · $code · Softball World Lineup',
                        ),
                      ),
                  ]));
              },
            ),
          const Text('FICHA DEPORTIVA · SOLO LECTURA', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          if (widget.matchStats case final String stats)
            Card(child: ListTile(title: const Text('Este partido'), subtitle: Text(stats))),
          const SizedBox(height: 12),
          Text('Temporada ${DateTime.now().year} · partidos oficiales', style: Theme.of(context).textTheme.titleMedium),
          if (_history == null)
            const ListTile(title: Text('Identidad deportiva no confirmada.'))
          else FutureBuilder<SwlStatsProfile>(
            future: _history,
            builder: (_, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const ListTile(subtitle: Text('Consultando estadísticas acumuladas…'));
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return ListTile(title: const Text('Estadísticas acumuladas no disponibles.'),
                  trailing: IconButton(tooltip: 'Reintentar', icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() => _history = Future.sync(widget.load!))));
              }
              final profile = snapshot.data!;
              final stats = SwlAccumulatedStats(profile.games, playerId: profile.playerId, filter: swlStatsCurrentYear());
              if (!profile.complete) {
                return ListTile(title: const Text('Historial incompleto. No se muestran totales parciales como definitivos.'),
                  trailing: IconButton(tooltip: 'Reintentar historial', icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() => _history = Future.sync(widget.load!))));
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (widget.loadNationalTop != null && profile.playerId != null && profile.playerId!.trim().isNotEmpty)
                  SwlNationalTopCardRanks(
                    key: ValueKey(profile.playerId), playerId: profile.playerId!,
                    day: swlVenueClock(DateTime.now()), load: widget.loadNationalTop!,
                  ),
                Wrap(spacing: 8, children: [
                  for (final (index, label) in ['Bateo', 'Pitcheo', 'Defensa'].indexed)
                    ChoiceChip(label: Text(label), selected: _discipline == index,
                      selectedColor: Colors.amber,
                      labelStyle: TextStyle(color: _discipline == index ? Colors.black : null),
                      onSelected: (_) => setState(() => _discipline = index)),
                ]),
                if (_discipline == 2)
                  const Card(child: ListTile(title: Text('PO — · A — · E —'),
                    subtitle: Text('Sin estadísticas defensivas individuales verificadas.')))
                else
                  _metricGrid(_discipline == 0 ? stats.battingLabel : stats.pitchingLabel,
                    _discipline == 0 ? ['AVE', 'HR', 'CE'] : ['IP', 'ERA', 'WHIP']),
                if (_discipline != 2) _achievements(stats),

              ]);
            },
          ),
        ],
      ),
    ),
  );
}
