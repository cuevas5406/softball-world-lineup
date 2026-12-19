import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/rendering.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'swl_ad_location.dart';
import 'swl_collapsible_section.dart' show SwlSectionVisibility;

({double width, double height}) swlSponsorBannerSize(double available) => (
  width: available.clamp(0.0, double.infinity).toDouble(),
  height: (available / 5).clamp(52.0, 180.0).toDouble(),
);

({double width, double height}) swlCarouselSize(double available) => (
  width: (available - 32).clamp(0.0, double.infinity).toDouble(),
  height: ((available - 32) / 3).clamp(80.0, 240.0).toDouble(),
);

const swlSponsorBackofficeEnabled = bool.fromEnvironment('SWL_V59_BACKOFFICE_ENABLED');

/// Prefill the advertiser's WhatsApp conversation, without sending anything.
Uri swlSponsorClickDestination(Uri uri) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return uri;
  final direct = uri.host == 'wa.me' && RegExp(r'^/[1-9]\d{7,14}/?
  const SwlSponsor({required this.name, required this.image, required this.destination,
    required this.starts, required this.ends, this.enabled = true, this.scope = 'general',
    this.target, this.zones = const [], this.editorialId, this.commercialExposure,
    this.commercialPriority = 0, this.commercialInterval});

  final String name, scope;
  final String? target, editorialId;
  final int? commercialExposure, commercialInterval;
  final int commercialPriority;
  final Uri image, destination;
  final DateTime starts, ends;
  final bool enabled;
  final List<Map> zones;

  bool isAvailable(DateTime now, Map<String, Set<String>> scopes, [SwlAdLocation? location]) =>
      enabled && name.trim().isNotEmpty && !now.isBefore(starts) && now.isBefore(ends) &&
      _web(image) && _contact(destination) &&
      (zones.isEmpty || zones.any((zone) => location?.matches(zone) == true)) &&
      (scope == 'general' || (target != null && scopes[scope]?.contains(target) == true));

  static bool _web(Uri uri) =>
      uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;

  static final configured = _read(const String.fromEnvironment('SWL_SPONSOR_CAMPAIGNS'))
      .where((sponsor) => !RegExp(r'alex\s*mono|credi\s*go', caseSensitive: false)
          .hasMatch(sponsor.name)).toList(growable: false);

  static Uri? contactDestination(Map<dynamic, dynamic> row) {
    for (final field in ['destination', 'contact_url', 'website']) {
      final uri = Uri.tryParse(row[field]?.toString().trim() ?? '');
      if (uri != null && _web(uri)) return uri;
    }
    for (final (field, scheme) in [('whatsapp', 'https'), ('phone', 'tel')]) {
      final value = row[field]?.toString().trim() ?? '';
      if (!RegExp(r'^\+?[0-9 ().-]+$').hasMatch(value)) continue;
      final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
      if (!RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(digits)) continue;
      return scheme == 'https'
          ? Uri.https('wa.me', '/$digits')
          : Uri(scheme: 'tel', path: '+$digits');
    }
    return null;
  }

  static bool _contact(Uri uri) => _web(uri) ||
      (uri.scheme == 'tel' && !uri.hasAuthority && !uri.hasQuery &&
          !uri.hasFragment && RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(uri.path));


  static final _campaignCache = <String, (DateTime, Future<List<SwlSponsor>>)>{};

  static final _viewed = <String, DateTime>{};
  static final _lastFeed = <String, List<SwlSponsor>>{};

  static void invalidateRemoteCampaigns() {
    _campaignCache.clear();
    _lastFeed.clear();
    _viewed.clear();
  }

  String get _pacingKey => _feedKey('exposure', [editorialId ?? image.toString()]);

  bool canAppear(DateTime now) {
    final interval = commercialInterval;
    if (interval == null) return true;
    final last = _viewed[_pacingKey];
    return last == null || now.difference(last) >= Duration(seconds: interval);
  }

  void noteVisible(DateTime now) {
    if (commercialInterval == null) return;
    _viewed.removeWhere((_, seen) => now.difference(seen) >= const Duration(days: 1));
    _viewed[_pacingKey] = now;
  }

  static String _feedKey(String placement, Iterable<String> teams) {
    final sorted = teams.toList()..sort();
    return '$placement:${Supabase.instance.client.auth.currentUser?.id}:${sorted.join(',')}';
  }

  static List<SwlSponsor> lastFeed(String placement, Iterable<String> teams) {
    try { return _lastFeed[_feedKey(placement, teams)] ?? const []; }
    catch (_) { return const []; }
  }

  static Future<List<SwlSponsor>> remoteCampaigns(Set<String> ids) {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Future.value(const <SwlSponsor>[]);
    }
    final teams = ids.toList()..sort();
    final key = _feedKey('banner', teams);
    final now = DateTime.now();
    _campaignCache.removeWhere((_, value) => now.difference(value.$1) > const Duration(seconds: 30));
    return _campaignCache.putIfAbsent(key, () => (now, _fetch(client, teams).then((items) => _lastFeed[key] = items))).$2;
  }

  static Future<List<SwlSponsor>> carouselPublications() async {
    final key = _feedKey('carousel', const []);
    return _lastFeed[key] = await _fetchPlacement(Supabase.instance.client, 'carousel', const []);
  }

  static Future<List<SwlSponsor>> _fetch(SupabaseClient client, List<String> teams) =>
      _fetchPlacement(client, 'banner', teams);

  static Future<List<SwlSponsor>> _fetchPlacement(
      SupabaseClient client, String placement, List<String> teams) async {
    try {
      final value = await client.rpc('swl_pf_ad_placement', params: {
        'p_placement': placement, 'p_teams': teams,
      }).timeout(const Duration(seconds: 6));
      return value is List ? _parse(value) : const [];
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202' && error.code != '42883') {
        rethrow;
      }
      final value = await (placement == 'carousel'
          ? client.rpc('swl_pf_carousel')
          : client.rpc('swl_v59_sponsor_campaigns', params: {'p_teams': teams}))
          .timeout(const Duration(seconds: 6));
      return value is List ? _parse(value) : const [];
    }
  }

  static List<SwlSponsor> _read(String raw) {
    if (raw.isEmpty) return const [];
    try {
      final value = jsonDecode(raw);
      return value is List ? _parse(value) : const [];
    } on FormatException {
      return const [];
    }
  }

  static List<SwlSponsor> _parse(List<dynamic> rows) => [
    for (final row in rows.whereType<Map>())
      if (DateTime.tryParse('${row['starts']}') case final DateTime starts)
        if (DateTime.tryParse('${row['ends']}') case final DateTime ends)
          if (Uri.tryParse('${row['image']}') case final Uri image)
            if (contactDestination(row) case final Uri destination)
              SwlSponsor(name: '${row['name'] ?? ''}', image: image,
                destination: destination, starts: starts, ends: ends,
                enabled: row['enabled'] == true, scope: '${row['scope'] ?? 'general'}',
                target: row['target']?.toString(),
                editorialId: row['editorial_id']?.toString(),
                commercialInterval: (row['commercial'] as Map?)?['interval_seconds'] as int?,
                commercialExposure: (row['commercial'] as Map?)?['exposure_seconds'] as int?,
                commercialPriority: (row['commercial'] as Map?)?['priority'] as int? ?? 0,
                zones: row['zones'] is List ? (row['zones'] as List).whereType<Map>().toList() : const []),
  ];

}

class SwlAdBanner extends StatefulWidget {
  const SwlAdBanner({super.key, required this.readOnly, this.sponsors,
    this.scopes = const {}, this.now, this.networkBanner, this.publicCampaigns = false});

  final bool readOnly;
  final bool publicCampaigns;
  final List<SwlSponsor>? sponsors;
  final Map<String, Set<String>> scopes;
  final DateTime? now;
  final Widget Function(Widget fallback)? networkBanner;

  @override
  State<SwlAdBanner> createState() => _SwlAdBannerState();
}

class _SwlAdBannerState extends State<SwlAdBanner> {
  Timer? _rotation;
  String? _lastShownKey;
  String _creativeKey(SwlSponsor sponsor) => sponsor.editorialId ?? sponsor.image.toString();
  SwlSponsor? _current;

  @override
  void dispose() {
    _rotation?.cancel();
    super.dispose();
  }

  static const _testEnabled = bool.fromEnvironment('SWL_ADMOB_TEST_ENABLED');

  @override
  Widget build(BuildContext context) {
    if ((!swlSponsorBackofficeEnabled && !widget.publicCampaigns) || widget.sponsors != null) {
      return _banner(widget.sponsors ?? SwlSponsor.configured);
    }
    return _SwlCampaignRefresh(
      teams: widget.scopes['team'] ?? const {},
      builder: (_, campaigns) => ValueListenableBuilder(
        valueListenable: SwlAdLocation.current,
        builder: (_, location, _) => _banner([
          ...campaigns, ...SwlSponsor.configured,
        ], location),
      ),
    );
  }

  Widget _banner(List<SwlSponsor> active, [SwlAdLocation? location]) {
    final date = widget.now ?? DateTime.now();
    final eligible = active.where((item) => item.isAvailable(date, widget.scopes, location)).toList();
    final ranked = eligible.indexed.toList()..sort((a, b) {
      final byPriority = b.$2.commercialPriority.compareTo(a.$2.commercialPriority);
      return byPriority == 0 ? a.$1.compareTo(b.$1) : byPriority;
    });
    final current = _current;
    final same = current == null ? null : eligible.where(
        (ad) => _creativeKey(ad) == _creativeKey(current)).firstOrNull;
    final lastIndex = ranked.indexWhere((entry) => _creativeKey(entry.$2) == _lastShownKey);
    final available = same ?? [
      for (var offset = 1; offset <= ranked.length; offset++)
        ranked[(lastIndex + offset) % ranked.length].$2,
    ].where((ad) => ad.canAppear(date)).firstOrNull;
    if (ranked.length > 1 || ranked.any((entry) => entry.$2.commercialExposure != null)) {
      if (current != null && (same == null ||
          same.commercialExposure != current.commercialExposure)) {
        _rotation?.cancel();
        _rotation = null;
      }
      _current = available;
      _rotation ??= Timer(Duration(seconds: available?.commercialExposure ?? 4), () {
        if (!mounted) return;
        final visible = SwlSectionVisibility.of(context) && TickerMode.of(context) &&
            ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        setState(() {
          _rotation = null;
          if (visible) {
            final shown = _current;
            if (shown != null) _lastShownKey = _creativeKey(shown);
            _current = null;
          }
        });
      });
    } else {
      _rotation?.cancel();
      _rotation = null;
      _lastShownKey = null;
      _current = null;
    }
    return LayoutBuilder(builder: (context, constraints) {
      const fallback = _Promotion();
      final sponsorSize = swlSponsorBannerSize(constraints.maxWidth);
      final networkAllowed = widget.readOnly && constraints.maxWidth >= 320;
      Widget withoutSponsor() => networkAllowed && widget.networkBanner != null
          ? widget.networkBanner!(fallback)
          : networkAllowed && _testEnabled && !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android
          ? const _AdMobBanner(fallback: fallback)
          : fallback;

      return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.readOnly && active.any((item) => item.zones.isNotEmpty))
            const _AdLocationControl(compact: true)
          else
            const Text('Publicidad', style: TextStyle(color: Color(0xffb8c2d0), fontSize: 10)),
          const SizedBox(height: 3),
          if (available == null)
            withoutSponsor()
          else
            Image.network(available.image.toString(),
                width: sponsorSize.width, height: sponsorSize.height, fit: BoxFit.contain,
                frameBuilder: (_, image, frame, synchronous) {
                  if (!synchronous && frame == null) return fallback;
                  return _SwlVisibleCreative(sponsor: available, placement: 'banner',
                    clickable: widget.readOnly, child: image);
                },
                errorBuilder: (_, _, _) => withoutSponsor(),
            ),
        ]),
      );
    });
  }
}

class _SwlCampaignRefresh extends StatefulWidget {
  const _SwlCampaignRefresh({required this.teams, required this.builder});

  final Set<String> teams;
  final Widget Function(BuildContext, List<SwlSponsor>) builder;

  @override
  State<_SwlCampaignRefresh> createState() => _SwlCampaignRefreshState();
}

class _SwlCampaignRefreshState extends State<_SwlCampaignRefresh> {
  late List<SwlSponsor> _campaigns = SwlSponsor.lastFeed('banner', widget.teams);
  Timer? _refresh;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_load()));
  }

  @override
  void didUpdateWidget(covariant _SwlCampaignRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!setEquals(oldWidget.teams, widget.teams)) {
      _campaigns = SwlSponsor.lastFeed('banner', widget.teams);
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final campaigns = await SwlSponsor.remoteCampaigns(widget.teams);
      if (mounted && request == _request) setState(() => _campaigns = campaigns);
    } catch (_) {
      if (mounted && request == _request) setState(() {});
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _campaigns);
}

class _SwlVisibleCreative extends StatefulWidget {
  const _SwlVisibleCreative({required this.sponsor, required this.placement,
    required this.clickable, required this.child});

  final SwlSponsor sponsor;
  final String placement;
  final bool clickable;
  final Widget child;

  @override
  State<_SwlVisibleCreative> createState() => _SwlVisibleCreativeState();
}

class _SwlVisibleCreativeState extends State<_SwlVisibleCreative> with WidgetsBindingObserver {
  Timer? _timer;
  final _visibleTime = Stopwatch();
  late String _view = _newView();
  bool _impressionSent = false;
  bool _clickSent = false;

  static String _newView() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-'
        '${hex.substring(16,20)}-${hex.substring(20)}';
  }

  bool get _commercial => widget.sponsor.editorialId != null &&
      widget.sponsor.commercialExposure != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startMeasurement();
  }

  @override
  void didUpdateWidget(covariant _SwlVisibleCreative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sponsor.editorialId != widget.sponsor.editorialId ||
        oldWidget.sponsor.image != widget.sponsor.image ||
        oldWidget.sponsor.commercialExposure != widget.sponsor.commercialExposure) {
      _view = _newView();
      _impressionSent = _clickSent = false;
      _visibleTime..stop()..reset();
      _startMeasurement();
    }
  }

  bool _isVisible() {
    if (!mounted || !SwlSectionVisibility.of(context) || !TickerMode.of(context) ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) return false;
    final object = context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize || object.size.isEmpty) return false;
    final ad = object.localToGlobal(Offset.zero) & object.size;
    var visible = ad.intersect(Offset.zero & MediaQuery.sizeOf(context));
    for (RenderObject? ancestor = object.parent as RenderObject?;
        ancestor != null; ancestor = ancestor.parent) {
      if (ancestor is RenderAbstractViewport && ancestor is RenderBox) {
        final RenderBox viewport = ancestor as RenderBox;
        if (viewport.hasSize) {
          visible = visible.intersect(viewport.localToGlobal(Offset.zero) & viewport.size);
        }
      }
      if (visible.isEmpty) return false;
    }
    return visible.width * visible.height >= ad.width * ad.height * .5;
  }

  void _startMeasurement() {
    _timer?.cancel();
    _timer = _commercial ? Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!_isVisible()) {
        _interruptView();
      } else if (!_visibleTime.isRunning) {
        _visibleTime.start();
      } else if (!_impressionSent && _visibleTime.elapsed >= const Duration(seconds: 1)) {
        _impressionSent = true;
        final now = DateTime.now();
        if (widget.sponsor.canAppear(now)) {
          widget.sponsor.noteVisible(now);
          unawaited(_record('impression'));
        }
      }
    }) : null;
  }

  void _interruptView() {
    _visibleTime..stop()..reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _interruptView();
  }

  Future<void> _record(String kind) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      await client.rpc('swl_pf_ad_commercial_event', params: {
        'p_id': widget.sponsor.editorialId, 'p_view': _view,
        'p_kind': kind, 'p_placement': widget.placement,
      }).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Delivery and navigation remain independent of analytics.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(label: widget.sponsor.name,
    child: InkWell(onTap: widget.clickable ? () async {
      if (_commercial && !_clickSent && _isVisible()) {
        _clickSent = true;
        unawaited(_record('click'));
      }
      try {
        await launchUrl(swlSponsorClickDestination(widget.sponsor.destination), mode: LaunchMode.externalApplication);
      } catch (_) { /* Destination errors must leave the app usable. */ }
    } : null, child: widget.child),
  );
}

class _Promotion extends StatelessWidget {
  const _Promotion();

  @override
  Widget build(BuildContext context) => Container(
    width: 320, height: 50,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: const Color(0xff111a25),
      border: Border.all(color: const Color(0xff394353)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Row(children: [
      Icon(Icons.sports_baseball_outlined, color: Colors.amber, size: 20),
      SizedBox(width: 8),
      Expanded(child: Text('Softball World Lineup', maxLines: 1,
        overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
    ]),
  );
}

class _AdMobBanner extends StatefulWidget {
  const _AdMobBanner({required this.fallback});
  final Widget fallback;

  @override
  State<_AdMobBanner> createState() => _AdMobBannerState();
}

class _AdMobBannerState extends State<_AdMobBanner> {
  // Production IDs require a separate configuration review.
  static const _testUnit = 'ca-app-pub-3940256099942544/6300978111';
  static Future<void>? _initialize;
  BannerAd? _pending, _shown;
  bool _privacyRequired = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_request());
    });
  }

  Future<void> _request() async {
    try {
      final update = Completer<bool>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () { if (!update.isCompleted) update.complete(true); },
        (_) { if (!update.isCompleted) update.complete(false); },
      );
      if (!await update.future.timeout(const Duration(seconds: 12)) || !mounted) return;
      final form = Completer<bool>();
      ConsentForm.loadAndShowConsentFormIfRequired((error) {
        if (!form.isCompleted) form.complete(error == null);
      });
      final collected = await form.future.timeout(const Duration(seconds: 90));
      final privacy = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus()
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      setState(() => _privacyRequired = privacy == PrivacyOptionsRequirementStatus.required);
      if (collected) await _load();
    } catch (_) {
      // Fail closed. The SWL promotion occupies the same slot.
    }
  }

  Future<void> _load() async {
    final allowed = await ConsentInformation.instance.canRequestAds()
        .timeout(const Duration(seconds: 5));
    if (!mounted || !allowed) return;
    await (_initialize ??= MobileAds.instance.initialize().then<void>((_) {}))
        .timeout(const Duration(seconds: 12));
    if (!mounted) return;
    final ad = BannerAd(adUnitId: _testUnit, size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loaded) {
          if (!mounted || !identical(loaded, _pending)) return;
          _pending = null;
          setState(() => _shown = loaded as BannerAd);
        },
        onAdFailedToLoad: (failed, _) {
          if (!identical(failed, _pending)) return;
          _pending = null;
          unawaited(failed.dispose());
        },
      ));
    _pending = ad;
    try {
      await ad.load().timeout(const Duration(seconds: 12));
    } catch (_) {
      if (identical(ad, _pending)) {
        _pending = null;
        unawaited(ad.dispose());
      }
    }
  }

  void _privacy() {
    final shown = _shown;
    final pending = _pending;
    setState(() { _shown = null; _pending = null; });
    if (pending != null) unawaited(pending.dispose());
    if (shown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(shown.dispose()));
    }
    ConsentForm.showPrivacyOptionsForm((error) {
      if (mounted && error == null) {
        unawaited(_load().catchError((Object _) {}));
      }
    });
  }

  @override
  void dispose() {
    if (_pending case final pending?) unawaited(pending.dispose());
    if (_shown case final shown?) unawaited(shown.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    if (_shown case final ad?)
      SizedBox(width: 320, height: 50, child: AdWidget(ad: ad))
    else
      widget.fallback,
    if (_privacyRequired)
      Padding(padding: const EdgeInsets.only(top: 8), child: TextButton(
        onPressed: _privacy, child: const Text('Privacidad publicitaria'),
      )),
  ]);
}

/// Central campaign strip. The fixed banner retains its independent ad priority.
class SwlSponsorCarousel extends StatefulWidget {
  const SwlSponsorCarousel({super.key});

  @override
  State<SwlSponsorCarousel> createState() => _SwlSponsorCarouselState();
}

class _SwlSponsorCarouselState extends State<SwlSponsorCarousel> {
  List<SwlSponsor> _campaigns = SwlSponsor.lastFeed('carousel', const []);
  bool _refreshing = false;
  final _pages = PageController();
  late final Timer _timer;
  late final Timer _feedTimer;
  List<SwlSponsor> _displayed = const [];
  final _lastAdvance = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCampaigns());
    const configuredMs = int.fromEnvironment('SWL_CAROUSEL_ROTATION_MS', defaultValue: 3500);
    final rotation = Duration(milliseconds: configuredMs.clamp(2000, 15000).toInt());
    _feedTimer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_refreshCampaigns()));
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!SwlSectionVisibility.of(context) || !TickerMode.of(context) ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if (_displayed.isEmpty || _displayed.any((ad) => !DateTime.now().isBefore(ad.ends))) {
        setState(() {});
      }
      if (_displayed.length < 2 || !_pages.hasClients ||
          _pages.position.isScrollingNotifier.value) return;
      final page = (_pages.page ?? 0).round().clamp(0, _displayed.length - 1).toInt();
      final exposure = _displayed[page].commercialExposure;
      if (_lastAdvance.elapsed < (exposure == null ? rotation : Duration(seconds: exposure))) return;
      final now = DateTime.now();
      for (var offset = 1; offset < _displayed.length; offset++) {
        final next = (page + offset) % _displayed.length;
        if (!_displayed[next].canAppear(now)) continue;
        _lastAdvance.reset();
        unawaited(_pages.animateToPage(next,
          duration: const Duration(milliseconds: 600), curve: Curves.easeInOut));
        break;
      }
    });
  }

  Future<void> _refreshCampaigns() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final campaigns = await SwlSponsor.carouselPublications();
      if (mounted) setState(() => _campaigns = campaigns);
    } catch (_) {
      // Keep eligible campaigns while the feed is temporarily unavailable.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _feedTimer.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: SwlAdLocation.current,
    builder: (_, location, _) {
        final campaigns = {
          for (final sponsor in [..._campaigns, ...SwlSponsor.configured])
            if (sponsor.isAvailable(DateTime.now(), const {}, location))
              sponsor.image: sponsor,
        }.values.toList();
        final ordered = campaigns.indexed.toList()..sort((a, b) {
          final priority = b.$2.commercialPriority.compareTo(a.$2.commercialPriority);
          return priority == 0 ? a.$1.compareTo(b.$1) : priority;
        });
        _displayed = [for (final entry in ordered) entry.$2];
        return Column(mainAxisSize: MainAxisSize.min, children: [
          LayoutBuilder(builder: (_, constraints) {
              final size = swlCarouselSize(constraints.maxWidth);
              return SizedBox(height: size.height, child: campaigns.isEmpty
                  ? const Center(child: _Promotion()) : PageView.builder(
                controller: _pages, itemCount: _displayed.length,
                onPageChanged: (_) => _lastAdvance.reset(),
                itemBuilder: (_, index) {
                  final sponsor = _displayed[index];
                  return Center(child: SizedBox(width: size.width, height: size.height,
                    child: Material(
                      borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
                      color: const Color(0xff0f1722),
                      child: Image.network(sponsor.image.toString(), fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Center(child: _Promotion()),
                        frameBuilder: (_, child, frame, synchronous) =>
                            synchronous || frame != null
                              ? _SwlVisibleCreative(sponsor: sponsor, placement: 'carousel',
                                  clickable: true, child: child)
                              : const Center(child: _Promotion()),
                      ),
                    ),
                  ));
                },
              ));
            }),
          if (_campaigns.any((item) => item.zones.isNotEmpty))
            const _AdLocationControl(),
        ]);
    },
  );
}


class _AdLocationControl extends StatefulWidget {
  const _AdLocationControl({this.compact = false});
  final bool compact;

  @override
  State<_AdLocationControl> createState() => _AdLocationControlState();
}

class _AdLocationControlState extends State<_AdLocationControl> with WidgetsBindingObserver {
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) SwlAdLocation.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    await SwlAdLocation.locateOnce();
    if (mounted) setState(() => _locating = false);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return widget.compact ? const Text('Publicidad', style: TextStyle(fontSize: 10))
          : const SizedBox.shrink();
    }
    return ValueListenableBuilder(valueListenable: SwlAdLocation.current,
      builder: (_, location, _) => TextButton(
        onPressed: _locating ? null : location == null ? _locate : SwlAdLocation.clear,
        child: Text(_locating ? 'Buscando ubicación…' : location == null
          ? 'Usar ubicación para anuncios cercanos' : 'Volver a anuncios nacionales'),
      ),
    );
  }
}
).hasMatch(uri.path);
  final api = uri.host == 'api.whatsapp.com' && uri.path == '/send' &&
      RegExp(r'^\+?[1-9]\d{7,14}
  const SwlSponsor({required this.name, required this.image, required this.destination,
    required this.starts, required this.ends, this.enabled = true, this.scope = 'general',
    this.target, this.zones = const [], this.editorialId, this.commercialExposure,
    this.commercialPriority = 0, this.commercialInterval});

  final String name, scope;
  final String? target, editorialId;
  final int? commercialExposure, commercialInterval;
  final int commercialPriority;
  final Uri image, destination;
  final DateTime starts, ends;
  final bool enabled;
  final List<Map> zones;

  bool isAvailable(DateTime now, Map<String, Set<String>> scopes, [SwlAdLocation? location]) =>
      enabled && name.trim().isNotEmpty && !now.isBefore(starts) && now.isBefore(ends) &&
      _web(image) && _contact(destination) &&
      (zones.isEmpty || zones.any((zone) => location?.matches(zone) == true)) &&
      (scope == 'general' || (target != null && scopes[scope]?.contains(target) == true));

  static bool _web(Uri uri) =>
      uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;

  static final configured = _read(const String.fromEnvironment('SWL_SPONSOR_CAMPAIGNS'))
      .where((sponsor) => !RegExp(r'alex\s*mono|credi\s*go', caseSensitive: false)
          .hasMatch(sponsor.name)).toList(growable: false);

  static Uri? contactDestination(Map<dynamic, dynamic> row) {
    for (final field in ['destination', 'contact_url', 'website']) {
      final uri = Uri.tryParse(row[field]?.toString().trim() ?? '');
      if (uri != null && _web(uri)) return uri;
    }
    for (final (field, scheme) in [('whatsapp', 'https'), ('phone', 'tel')]) {
      final value = row[field]?.toString().trim() ?? '';
      if (!RegExp(r'^\+?[0-9 ().-]+$').hasMatch(value)) continue;
      final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
      if (!RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(digits)) continue;
      return scheme == 'https'
          ? Uri.https('wa.me', '/$digits')
          : Uri(scheme: 'tel', path: '+$digits');
    }
    return null;
  }

  static bool _contact(Uri uri) => _web(uri) ||
      (uri.scheme == 'tel' && !uri.hasAuthority && !uri.hasQuery &&
          !uri.hasFragment && RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(uri.path));


  static final _campaignCache = <String, (DateTime, Future<List<SwlSponsor>>)>{};

  static final _viewed = <String, DateTime>{};
  static final _lastFeed = <String, List<SwlSponsor>>{};

  static void invalidateRemoteCampaigns() {
    _campaignCache.clear();
    _lastFeed.clear();
    _viewed.clear();
  }

  String get _pacingKey => _feedKey('exposure', [editorialId ?? image.toString()]);

  bool canAppear(DateTime now) {
    final interval = commercialInterval;
    if (interval == null) return true;
    final last = _viewed[_pacingKey];
    return last == null || now.difference(last) >= Duration(seconds: interval);
  }

  void noteVisible(DateTime now) {
    if (commercialInterval == null) return;
    _viewed.removeWhere((_, seen) => now.difference(seen) >= const Duration(days: 1));
    _viewed[_pacingKey] = now;
  }

  static String _feedKey(String placement, Iterable<String> teams) {
    final sorted = teams.toList()..sort();
    return '$placement:${Supabase.instance.client.auth.currentUser?.id}:${sorted.join(',')}';
  }

  static List<SwlSponsor> lastFeed(String placement, Iterable<String> teams) {
    try { return _lastFeed[_feedKey(placement, teams)] ?? const []; }
    catch (_) { return const []; }
  }

  static Future<List<SwlSponsor>> remoteCampaigns(Set<String> ids) {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Future.value(const <SwlSponsor>[]);
    }
    final teams = ids.toList()..sort();
    final key = _feedKey('banner', teams);
    final now = DateTime.now();
    _campaignCache.removeWhere((_, value) => now.difference(value.$1) > const Duration(seconds: 30));
    return _campaignCache.putIfAbsent(key, () => (now, _fetch(client, teams).then((items) => _lastFeed[key] = items))).$2;
  }

  static Future<List<SwlSponsor>> carouselPublications() async {
    final key = _feedKey('carousel', const []);
    return _lastFeed[key] = await _fetchPlacement(Supabase.instance.client, 'carousel', const []);
  }

  static Future<List<SwlSponsor>> _fetch(SupabaseClient client, List<String> teams) =>
      _fetchPlacement(client, 'banner', teams);

  static Future<List<SwlSponsor>> _fetchPlacement(
      SupabaseClient client, String placement, List<String> teams) async {
    try {
      final value = await client.rpc('swl_pf_ad_placement', params: {
        'p_placement': placement, 'p_teams': teams,
      }).timeout(const Duration(seconds: 6));
      return value is List ? _parse(value) : const [];
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202' && error.code != '42883') {
        rethrow;
      }
      final value = await (placement == 'carousel'
          ? client.rpc('swl_pf_carousel')
          : client.rpc('swl_v59_sponsor_campaigns', params: {'p_teams': teams}))
          .timeout(const Duration(seconds: 6));
      return value is List ? _parse(value) : const [];
    }
  }

  static List<SwlSponsor> _read(String raw) {
    if (raw.isEmpty) return const [];
    try {
      final value = jsonDecode(raw);
      return value is List ? _parse(value) : const [];
    } on FormatException {
      return const [];
    }
  }

  static List<SwlSponsor> _parse(List<dynamic> rows) => [
    for (final row in rows.whereType<Map>())
      if (DateTime.tryParse('${row['starts']}') case final DateTime starts)
        if (DateTime.tryParse('${row['ends']}') case final DateTime ends)
          if (Uri.tryParse('${row['image']}') case final Uri image)
            if (contactDestination(row) case final Uri destination)
              SwlSponsor(name: '${row['name'] ?? ''}', image: image,
                destination: destination, starts: starts, ends: ends,
                enabled: row['enabled'] == true, scope: '${row['scope'] ?? 'general'}',
                target: row['target']?.toString(),
                editorialId: row['editorial_id']?.toString(),
                commercialInterval: (row['commercial'] as Map?)?['interval_seconds'] as int?,
                commercialExposure: (row['commercial'] as Map?)?['exposure_seconds'] as int?,
                commercialPriority: (row['commercial'] as Map?)?['priority'] as int? ?? 0,
                zones: row['zones'] is List ? (row['zones'] as List).whereType<Map>().toList() : const []),
  ];

}

class SwlAdBanner extends StatefulWidget {
  const SwlAdBanner({super.key, required this.readOnly, this.sponsors,
    this.scopes = const {}, this.now, this.networkBanner, this.publicCampaigns = false});

  final bool readOnly;
  final bool publicCampaigns;
  final List<SwlSponsor>? sponsors;
  final Map<String, Set<String>> scopes;
  final DateTime? now;
  final Widget Function(Widget fallback)? networkBanner;

  @override
  State<SwlAdBanner> createState() => _SwlAdBannerState();
}

class _SwlAdBannerState extends State<SwlAdBanner> {
  Timer? _rotation;
  int _slot = 0;
  SwlSponsor? _current;

  @override
  void dispose() {
    _rotation?.cancel();
    super.dispose();
  }

  static const _testEnabled = bool.fromEnvironment('SWL_ADMOB_TEST_ENABLED');

  @override
  Widget build(BuildContext context) {
    if ((!swlSponsorBackofficeEnabled && !widget.publicCampaigns) || widget.sponsors != null) {
      return _banner(widget.sponsors ?? SwlSponsor.configured);
    }
    return _SwlCampaignRefresh(
      teams: widget.scopes['team'] ?? const {},
      builder: (_, campaigns) => ValueListenableBuilder(
        valueListenable: SwlAdLocation.current,
        builder: (_, location, _) => _banner([
          ...campaigns, ...SwlSponsor.configured,
        ], location),
      ),
    );
  }

  Widget _banner(List<SwlSponsor> active, [SwlAdLocation? location]) {
    final date = widget.now ?? DateTime.now();
    final eligible = active.where((item) => item.isAvailable(date, widget.scopes, location)).toList();
    final ranked = eligible.indexed.toList()..sort((a, b) {
      final byPriority = b.$2.commercialPriority.compareTo(a.$2.commercialPriority);
      return byPriority == 0 ? a.$1.compareTo(b.$1) : byPriority;
    });
    final current = _current;
    final available = current != null && eligible.contains(current) ? current : [
      for (var offset = 0; offset < ranked.length; offset++)
        ranked[(_slot + offset) % ranked.length].$2,
    ].where((ad) => ad.canAppear(date)).firstOrNull;
    if (ranked.any((entry) => entry.$2.commercialExposure != null)) {
      _current = available;
      _rotation ??= Timer(Duration(seconds: available?.commercialExposure ?? 4), () {
        if (!mounted) return;
        setState(() {
          _rotation = null;
          if (SwlSectionVisibility.of(context) && ModalRoute.of(context)?.isCurrent == true &&
              WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
            final index = ranked.indexWhere((entry) => entry.$2 == available);
            _slot = index + 1;
            _current = null;
          }
        });
      });
    } else {
      _rotation?.cancel();
      _rotation = null;
      _slot = 0;
      _current = null;
    }
    return LayoutBuilder(builder: (context, constraints) {
      const fallback = _Promotion();
      final sponsorSize = swlSponsorBannerSize(constraints.maxWidth);
      final networkAllowed = widget.readOnly && constraints.maxWidth >= 320;
      Widget withoutSponsor() => networkAllowed && widget.networkBanner != null
          ? widget.networkBanner!(fallback)
          : networkAllowed && _testEnabled && !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android
          ? const _AdMobBanner(fallback: fallback)
          : fallback;

      return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.readOnly && active.any((item) => item.zones.isNotEmpty))
            const _AdLocationControl(compact: true)
          else
            const Text('Publicidad', style: TextStyle(color: Color(0xffb8c2d0), fontSize: 10)),
          const SizedBox(height: 3),
          if (available == null)
            withoutSponsor()
          else
            Image.network(available.image.toString(),
                width: sponsorSize.width, height: sponsorSize.height, fit: BoxFit.contain,
                frameBuilder: (_, image, frame, synchronous) {
                  if (!synchronous && frame == null) return fallback;
                  return _SwlVisibleCreative(sponsor: available, placement: 'banner',
                    clickable: widget.readOnly, child: image);
                },
                errorBuilder: (_, _, _) => withoutSponsor(),
            ),
        ]),
      );
    });
  }
}

class _SwlCampaignRefresh extends StatefulWidget {
  const _SwlCampaignRefresh({required this.teams, required this.builder});

  final Set<String> teams;
  final Widget Function(BuildContext, List<SwlSponsor>) builder;

  @override
  State<_SwlCampaignRefresh> createState() => _SwlCampaignRefreshState();
}

class _SwlCampaignRefreshState extends State<_SwlCampaignRefresh> {
  late List<SwlSponsor> _campaigns = SwlSponsor.lastFeed('banner', widget.teams);
  Timer? _refresh;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_load()));
  }

  @override
  void didUpdateWidget(covariant _SwlCampaignRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!setEquals(oldWidget.teams, widget.teams)) {
      _campaigns = SwlSponsor.lastFeed('banner', widget.teams);
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final campaigns = await SwlSponsor.remoteCampaigns(widget.teams);
      if (mounted && request == _request) setState(() => _campaigns = campaigns);
    } catch (_) {
      if (mounted && request == _request) setState(() {});
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _campaigns);
}

class _SwlVisibleCreative extends StatefulWidget {
  const _SwlVisibleCreative({required this.sponsor, required this.placement,
    required this.clickable, required this.child});

  final SwlSponsor sponsor;
  final String placement;
  final bool clickable;
  final Widget child;

  @override
  State<_SwlVisibleCreative> createState() => _SwlVisibleCreativeState();
}

class _SwlVisibleCreativeState extends State<_SwlVisibleCreative> with WidgetsBindingObserver {
  Timer? _timer;
  final _visibleTime = Stopwatch();
  late String _view = _newView();
  bool _impressionSent = false;
  bool _clickSent = false;

  static String _newView() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-'
        '${hex.substring(16,20)}-${hex.substring(20)}';
  }

  bool get _commercial => widget.sponsor.editorialId != null &&
      widget.sponsor.commercialExposure != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startMeasurement();
  }

  @override
  void didUpdateWidget(covariant _SwlVisibleCreative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sponsor.editorialId != widget.sponsor.editorialId ||
        oldWidget.sponsor.image != widget.sponsor.image ||
        oldWidget.sponsor.commercialExposure != widget.sponsor.commercialExposure) {
      _view = _newView();
      _impressionSent = _clickSent = false;
      _visibleTime..stop()..reset();
      _startMeasurement();
    }
  }

  bool _isVisible() {
    if (!mounted || !SwlSectionVisibility.of(context) || !TickerMode.of(context) ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) return false;
    final object = context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize || object.size.isEmpty) return false;
    final ad = object.localToGlobal(Offset.zero) & object.size;
    var visible = ad.intersect(Offset.zero & MediaQuery.sizeOf(context));
    for (RenderObject? ancestor = object.parent as RenderObject?;
        ancestor != null; ancestor = ancestor.parent) {
      if (ancestor is RenderAbstractViewport && ancestor is RenderBox) {
        final RenderBox viewport = ancestor as RenderBox;
        if (viewport.hasSize) {
          visible = visible.intersect(viewport.localToGlobal(Offset.zero) & viewport.size);
        }
      }
      if (visible.isEmpty) return false;
    }
    return visible.width * visible.height >= ad.width * ad.height * .5;
  }

  void _startMeasurement() {
    _timer?.cancel();
    _timer = _commercial ? Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!_isVisible()) {
        _interruptView();
      } else if (!_visibleTime.isRunning) {
        _visibleTime.start();
      } else if (!_impressionSent && _visibleTime.elapsed >= const Duration(seconds: 1)) {
        _impressionSent = true;
        final now = DateTime.now();
        if (widget.sponsor.canAppear(now)) {
          widget.sponsor.noteVisible(now);
          unawaited(_record('impression'));
        }
      }
    }) : null;
  }

  void _interruptView() {
    _visibleTime..stop()..reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _interruptView();
  }

  Future<void> _record(String kind) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      await client.rpc('swl_pf_ad_commercial_event', params: {
        'p_id': widget.sponsor.editorialId, 'p_view': _view,
        'p_kind': kind, 'p_placement': widget.placement,
      }).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Delivery and navigation remain independent of analytics.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(label: widget.sponsor.name,
    child: InkWell(onTap: widget.clickable ? () async {
      if (_commercial && !_clickSent && _isVisible()) {
        _clickSent = true;
        unawaited(_record('click'));
      }
      try {
        await launchUrl(widget.sponsor.destination, mode: LaunchMode.externalApplication);
      } catch (_) { /* Destination errors must leave the app usable. */ }
    } : null, child: widget.child),
  );
}

class _Promotion extends StatelessWidget {
  const _Promotion();

  @override
  Widget build(BuildContext context) => Container(
    width: 320, height: 50,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: const Color(0xff111a25),
      border: Border.all(color: const Color(0xff394353)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Row(children: [
      Icon(Icons.sports_baseball_outlined, color: Colors.amber, size: 20),
      SizedBox(width: 8),
      Expanded(child: Text('Softball World Lineup', maxLines: 1,
        overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
    ]),
  );
}

class _AdMobBanner extends StatefulWidget {
  const _AdMobBanner({required this.fallback});
  final Widget fallback;

  @override
  State<_AdMobBanner> createState() => _AdMobBannerState();
}

class _AdMobBannerState extends State<_AdMobBanner> {
  // Production IDs require a separate configuration review.
  static const _testUnit = 'ca-app-pub-3940256099942544/6300978111';
  static Future<void>? _initialize;
  BannerAd? _pending, _shown;
  bool _privacyRequired = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_request());
    });
  }

  Future<void> _request() async {
    try {
      final update = Completer<bool>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () { if (!update.isCompleted) update.complete(true); },
        (_) { if (!update.isCompleted) update.complete(false); },
      );
      if (!await update.future.timeout(const Duration(seconds: 12)) || !mounted) return;
      final form = Completer<bool>();
      ConsentForm.loadAndShowConsentFormIfRequired((error) {
        if (!form.isCompleted) form.complete(error == null);
      });
      final collected = await form.future.timeout(const Duration(seconds: 90));
      final privacy = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus()
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      setState(() => _privacyRequired = privacy == PrivacyOptionsRequirementStatus.required);
      if (collected) await _load();
    } catch (_) {
      // Fail closed. The SWL promotion occupies the same slot.
    }
  }

  Future<void> _load() async {
    final allowed = await ConsentInformation.instance.canRequestAds()
        .timeout(const Duration(seconds: 5));
    if (!mounted || !allowed) return;
    await (_initialize ??= MobileAds.instance.initialize().then<void>((_) {}))
        .timeout(const Duration(seconds: 12));
    if (!mounted) return;
    final ad = BannerAd(adUnitId: _testUnit, size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loaded) {
          if (!mounted || !identical(loaded, _pending)) return;
          _pending = null;
          setState(() => _shown = loaded as BannerAd);
        },
        onAdFailedToLoad: (failed, _) {
          if (!identical(failed, _pending)) return;
          _pending = null;
          unawaited(failed.dispose());
        },
      ));
    _pending = ad;
    try {
      await ad.load().timeout(const Duration(seconds: 12));
    } catch (_) {
      if (identical(ad, _pending)) {
        _pending = null;
        unawaited(ad.dispose());
      }
    }
  }

  void _privacy() {
    final shown = _shown;
    final pending = _pending;
    setState(() { _shown = null; _pending = null; });
    if (pending != null) unawaited(pending.dispose());
    if (shown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(shown.dispose()));
    }
    ConsentForm.showPrivacyOptionsForm((error) {
      if (mounted && error == null) {
        unawaited(_load().catchError((Object _) {}));
      }
    });
  }

  @override
  void dispose() {
    if (_pending case final pending?) unawaited(pending.dispose());
    if (_shown case final shown?) unawaited(shown.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    if (_shown case final ad?)
      SizedBox(width: 320, height: 50, child: AdWidget(ad: ad))
    else
      widget.fallback,
    if (_privacyRequired)
      Padding(padding: const EdgeInsets.only(top: 8), child: TextButton(
        onPressed: _privacy, child: const Text('Privacidad publicitaria'),
      )),
  ]);
}

/// Central campaign strip. The fixed banner retains its independent ad priority.
class SwlSponsorCarousel extends StatefulWidget {
  const SwlSponsorCarousel({super.key});

  @override
  State<SwlSponsorCarousel> createState() => _SwlSponsorCarouselState();
}

class _SwlSponsorCarouselState extends State<SwlSponsorCarousel> {
  List<SwlSponsor> _campaigns = SwlSponsor.lastFeed('carousel', const []);
  bool _refreshing = false;
  final _pages = PageController();
  late final Timer _timer;
  late final Timer _feedTimer;
  List<SwlSponsor> _displayed = const [];
  final _lastAdvance = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCampaigns());
    const configuredMs = int.fromEnvironment('SWL_CAROUSEL_ROTATION_MS', defaultValue: 3500);
    final rotation = Duration(milliseconds: configuredMs.clamp(2000, 15000).toInt());
    _feedTimer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_refreshCampaigns()));
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!SwlSectionVisibility.of(context) || !TickerMode.of(context) ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if (_displayed.isEmpty || _displayed.any((ad) => !DateTime.now().isBefore(ad.ends))) {
        setState(() {});
      }
      if (_displayed.length < 2 || !_pages.hasClients ||
          _pages.position.isScrollingNotifier.value) return;
      final page = (_pages.page ?? 0).round().clamp(0, _displayed.length - 1).toInt();
      final exposure = _displayed[page].commercialExposure;
      if (_lastAdvance.elapsed < (exposure == null ? rotation : Duration(seconds: exposure))) return;
      final now = DateTime.now();
      for (var offset = 1; offset < _displayed.length; offset++) {
        final next = (page + offset) % _displayed.length;
        if (!_displayed[next].canAppear(now)) continue;
        _lastAdvance.reset();
        unawaited(_pages.animateToPage(next,
          duration: const Duration(milliseconds: 600), curve: Curves.easeInOut));
        break;
      }
    });
  }

  Future<void> _refreshCampaigns() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final campaigns = await SwlSponsor.carouselPublications();
      if (mounted) setState(() => _campaigns = campaigns);
    } catch (_) {
      // Keep eligible campaigns while the feed is temporarily unavailable.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _feedTimer.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: SwlAdLocation.current,
    builder: (_, location, _) {
        final campaigns = {
          for (final sponsor in [..._campaigns, ...SwlSponsor.configured])
            if (sponsor.isAvailable(DateTime.now(), const {}, location))
              sponsor.image: sponsor,
        }.values.toList();
        final ordered = campaigns.indexed.toList()..sort((a, b) {
          final priority = b.$2.commercialPriority.compareTo(a.$2.commercialPriority);
          return priority == 0 ? a.$1.compareTo(b.$1) : priority;
        });
        _displayed = [for (final entry in ordered) entry.$2];
        return Column(mainAxisSize: MainAxisSize.min, children: [
          LayoutBuilder(builder: (_, constraints) {
              final size = swlCarouselSize(constraints.maxWidth);
              return SizedBox(height: size.height, child: campaigns.isEmpty
                  ? const Center(child: _Promotion()) : PageView.builder(
                controller: _pages, itemCount: _displayed.length,
                onPageChanged: (_) => _lastAdvance.reset(),
                itemBuilder: (_, index) {
                  final sponsor = _displayed[index];
                  return Center(child: SizedBox(width: size.width, height: size.height,
                    child: Material(
                      borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
                      color: const Color(0xff0f1722),
                      child: Image.network(sponsor.image.toString(), fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Center(child: _Promotion()),
                        frameBuilder: (_, child, frame, synchronous) =>
                            synchronous || frame != null
                              ? _SwlVisibleCreative(sponsor: sponsor, placement: 'carousel',
                                  clickable: true, child: child)
                              : const Center(child: _Promotion()),
                      ),
                    ),
                  ));
                },
              ));
            }),
          if (_campaigns.any((item) => item.zones.isNotEmpty))
            const _AdLocationControl(),
        ]);
    },
  );
}


class _AdLocationControl extends StatefulWidget {
  const _AdLocationControl({this.compact = false});
  final bool compact;

  @override
  State<_AdLocationControl> createState() => _AdLocationControlState();
}

class _AdLocationControlState extends State<_AdLocationControl> with WidgetsBindingObserver {
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) SwlAdLocation.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    await SwlAdLocation.locateOnce();
    if (mounted) setState(() => _locating = false);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return widget.compact ? const Text('Publicidad', style: TextStyle(fontSize: 10))
          : const SizedBox.shrink();
    }
    return ValueListenableBuilder(valueListenable: SwlAdLocation.current,
      builder: (_, location, _) => TextButton(
        onPressed: _locating ? null : location == null ? _locate : SwlAdLocation.clear,
        child: Text(_locating ? 'Buscando ubicación…' : location == null
          ? 'Usar ubicación para anuncios cercanos' : 'Volver a anuncios nacionales'),
      ),
    );
  }
}
).hasMatch(uri.queryParameters['phone'] ?? '');
  if (!direct && !api) return uri;
  final previous = uri.queryParameters['text'] ?? '';
  if (previous.contains('Softball World Lineup (SWL)')) return uri;
  return uri.replace(queryParameters: {
    ...uri.queryParametersAll,
    'text': previous.trim().isEmpty
        ? '¡Hola! Vi su publicidad en Softball World Lineup (SWL) y me gustaría conocer más sobre su oferta.'
        : '$previous\nVi su publicidad en Softball World Lineup (SWL).',
  });
}

class SwlSponsor {
  const SwlSponsor({required this.name, required this.image, required this.destination,
    required this.starts, required this.ends, this.enabled = true, this.scope = 'general',
    this.target, this.zones = const [], this.editorialId, this.commercialExposure,
    this.commercialPriority = 0, this.commercialInterval});

  final String name, scope;
  final String? target, editorialId;
  final int? commercialExposure, commercialInterval;
  final int commercialPriority;
  final Uri image, destination;
  final DateTime starts, ends;
  final bool enabled;
  final List<Map> zones;

  bool isAvailable(DateTime now, Map<String, Set<String>> scopes, [SwlAdLocation? location]) =>
      enabled && name.trim().isNotEmpty && !now.isBefore(starts) && now.isBefore(ends) &&
      _web(image) && _contact(destination) &&
      (zones.isEmpty || zones.any((zone) => location?.matches(zone) == true)) &&
      (scope == 'general' || (target != null && scopes[scope]?.contains(target) == true));

  static bool _web(Uri uri) =>
      uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;

  static final configured = _read(const String.fromEnvironment('SWL_SPONSOR_CAMPAIGNS'))
      .where((sponsor) => !RegExp(r'alex\s*mono|credi\s*go', caseSensitive: false)
          .hasMatch(sponsor.name)).toList(growable: false);

  static Uri? contactDestination(Map<dynamic, dynamic> row) {
    for (final field in ['destination', 'contact_url', 'website']) {
      final uri = Uri.tryParse(row[field]?.toString().trim() ?? '');
      if (uri != null && _web(uri)) return uri;
    }
    for (final (field, scheme) in [('whatsapp', 'https'), ('phone', 'tel')]) {
      final value = row[field]?.toString().trim() ?? '';
      if (!RegExp(r'^\+?[0-9 ().-]+$').hasMatch(value)) continue;
      final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
      if (!RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(digits)) continue;
      return scheme == 'https'
          ? Uri.https('wa.me', '/$digits')
          : Uri(scheme: 'tel', path: '+$digits');
    }
    return null;
  }

  static bool _contact(Uri uri) => _web(uri) ||
      (uri.scheme == 'tel' && !uri.hasAuthority && !uri.hasQuery &&
          !uri.hasFragment && RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(uri.path));


  static final _campaignCache = <String, (DateTime, Future<List<SwlSponsor>>)>{};

  static final _viewed = <String, DateTime>{};
  static final _lastFeed = <String, List<SwlSponsor>>{};

  static void invalidateRemoteCampaigns() {
    _campaignCache.clear();
    _lastFeed.clear();
    _viewed.clear();
  }

  String get _pacingKey => _feedKey('exposure', [editorialId ?? image.toString()]);

  bool canAppear(DateTime now) {
    final interval = commercialInterval;
    if (interval == null) return true;
    final last = _viewed[_pacingKey];
    return last == null || now.difference(last) >= Duration(seconds: interval);
  }

  void noteVisible(DateTime now) {
    if (commercialInterval == null) return;
    _viewed.removeWhere((_, seen) => now.difference(seen) >= const Duration(days: 1));
    _viewed[_pacingKey] = now;
  }

  static String _feedKey(String placement, Iterable<String> teams) {
    final sorted = teams.toList()..sort();
    return '$placement:${Supabase.instance.client.auth.currentUser?.id}:${sorted.join(',')}';
  }

  static List<SwlSponsor> lastFeed(String placement, Iterable<String> teams) {
    try { return _lastFeed[_feedKey(placement, teams)] ?? const []; }
    catch (_) { return const []; }
  }

  static Future<List<SwlSponsor>> remoteCampaigns(Set<String> ids) {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Future.value(const <SwlSponsor>[]);
    }
    final teams = ids.toList()..sort();
    final key = _feedKey('banner', teams);
    final now = DateTime.now();
    _campaignCache.removeWhere((_, value) => now.difference(value.$1) > const Duration(seconds: 30));
    return _campaignCache.putIfAbsent(key, () => (now, _fetch(client, teams).then((items) => _lastFeed[key] = items))).$2;
  }

  static Future<List<SwlSponsor>> carouselPublications() async {
    final key = _feedKey('carousel', const []);
    return _lastFeed[key] = await _fetchPlacement(Supabase.instance.client, 'carousel', const []);
  }

  static Future<List<SwlSponsor>> _fetch(SupabaseClient client, List<String> teams) =>
      _fetchPlacement(client, 'banner', teams);

  static Future<List<SwlSponsor>> _fetchPlacement(
      SupabaseClient client, String placement, List<String> teams) async {
    try {
      final value = await client.rpc('swl_pf_ad_placement', params: {
        'p_placement': placement, 'p_teams': teams,
      }).timeout(const Duration(seconds: 6));
      return value is List ? _parse(value) : const [];
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202' && error.code != '42883') {
        rethrow;
      }
      final value = await (placement == 'carousel'
          ? client.rpc('swl_pf_carousel')
          : client.rpc('swl_v59_sponsor_campaigns', params: {'p_teams': teams}))
          .timeout(const Duration(seconds: 6));
      return value is List ? _parse(value) : const [];
    }
  }

  static List<SwlSponsor> _read(String raw) {
    if (raw.isEmpty) return const [];
    try {
      final value = jsonDecode(raw);
      return value is List ? _parse(value) : const [];
    } on FormatException {
      return const [];
    }
  }

  static List<SwlSponsor> _parse(List<dynamic> rows) => [
    for (final row in rows.whereType<Map>())
      if (DateTime.tryParse('${row['starts']}') case final DateTime starts)
        if (DateTime.tryParse('${row['ends']}') case final DateTime ends)
          if (Uri.tryParse('${row['image']}') case final Uri image)
            if (contactDestination(row) case final Uri destination)
              SwlSponsor(name: '${row['name'] ?? ''}', image: image,
                destination: destination, starts: starts, ends: ends,
                enabled: row['enabled'] == true, scope: '${row['scope'] ?? 'general'}',
                target: row['target']?.toString(),
                editorialId: row['editorial_id']?.toString(),
                commercialInterval: (row['commercial'] as Map?)?['interval_seconds'] as int?,
                commercialExposure: (row['commercial'] as Map?)?['exposure_seconds'] as int?,
                commercialPriority: (row['commercial'] as Map?)?['priority'] as int? ?? 0,
                zones: row['zones'] is List ? (row['zones'] as List).whereType<Map>().toList() : const []),
  ];

}

class SwlAdBanner extends StatefulWidget {
  const SwlAdBanner({super.key, required this.readOnly, this.sponsors,
    this.scopes = const {}, this.now, this.networkBanner, this.publicCampaigns = false});

  final bool readOnly;
  final bool publicCampaigns;
  final List<SwlSponsor>? sponsors;
  final Map<String, Set<String>> scopes;
  final DateTime? now;
  final Widget Function(Widget fallback)? networkBanner;

  @override
  State<SwlAdBanner> createState() => _SwlAdBannerState();
}

class _SwlAdBannerState extends State<SwlAdBanner> {
  Timer? _rotation;
  int _slot = 0;
  SwlSponsor? _current;

  @override
  void dispose() {
    _rotation?.cancel();
    super.dispose();
  }

  static const _testEnabled = bool.fromEnvironment('SWL_ADMOB_TEST_ENABLED');

  @override
  Widget build(BuildContext context) {
    if ((!swlSponsorBackofficeEnabled && !widget.publicCampaigns) || widget.sponsors != null) {
      return _banner(widget.sponsors ?? SwlSponsor.configured);
    }
    return _SwlCampaignRefresh(
      teams: widget.scopes['team'] ?? const {},
      builder: (_, campaigns) => ValueListenableBuilder(
        valueListenable: SwlAdLocation.current,
        builder: (_, location, _) => _banner([
          ...campaigns, ...SwlSponsor.configured,
        ], location),
      ),
    );
  }

  Widget _banner(List<SwlSponsor> active, [SwlAdLocation? location]) {
    final date = widget.now ?? DateTime.now();
    final eligible = active.where((item) => item.isAvailable(date, widget.scopes, location)).toList();
    final ranked = eligible.indexed.toList()..sort((a, b) {
      final byPriority = b.$2.commercialPriority.compareTo(a.$2.commercialPriority);
      return byPriority == 0 ? a.$1.compareTo(b.$1) : byPriority;
    });
    final current = _current;
    final available = current != null && eligible.contains(current) ? current : [
      for (var offset = 0; offset < ranked.length; offset++)
        ranked[(_slot + offset) % ranked.length].$2,
    ].where((ad) => ad.canAppear(date)).firstOrNull;
    if (ranked.any((entry) => entry.$2.commercialExposure != null)) {
      _current = available;
      _rotation ??= Timer(Duration(seconds: available?.commercialExposure ?? 4), () {
        if (!mounted) return;
        setState(() {
          _rotation = null;
          if (SwlSectionVisibility.of(context) && ModalRoute.of(context)?.isCurrent == true &&
              WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
            final index = ranked.indexWhere((entry) => entry.$2 == available);
            _slot = index + 1;
            _current = null;
          }
        });
      });
    } else {
      _rotation?.cancel();
      _rotation = null;
      _slot = 0;
      _current = null;
    }
    return LayoutBuilder(builder: (context, constraints) {
      const fallback = _Promotion();
      final sponsorSize = swlSponsorBannerSize(constraints.maxWidth);
      final networkAllowed = widget.readOnly && constraints.maxWidth >= 320;
      Widget withoutSponsor() => networkAllowed && widget.networkBanner != null
          ? widget.networkBanner!(fallback)
          : networkAllowed && _testEnabled && !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android
          ? const _AdMobBanner(fallback: fallback)
          : fallback;

      return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.readOnly && active.any((item) => item.zones.isNotEmpty))
            const _AdLocationControl(compact: true)
          else
            const Text('Publicidad', style: TextStyle(color: Color(0xffb8c2d0), fontSize: 10)),
          const SizedBox(height: 3),
          if (available == null)
            withoutSponsor()
          else
            Image.network(available.image.toString(),
                width: sponsorSize.width, height: sponsorSize.height, fit: BoxFit.contain,
                frameBuilder: (_, image, frame, synchronous) {
                  if (!synchronous && frame == null) return fallback;
                  return _SwlVisibleCreative(sponsor: available, placement: 'banner',
                    clickable: widget.readOnly, child: image);
                },
                errorBuilder: (_, _, _) => withoutSponsor(),
            ),
        ]),
      );
    });
  }
}

class _SwlCampaignRefresh extends StatefulWidget {
  const _SwlCampaignRefresh({required this.teams, required this.builder});

  final Set<String> teams;
  final Widget Function(BuildContext, List<SwlSponsor>) builder;

  @override
  State<_SwlCampaignRefresh> createState() => _SwlCampaignRefreshState();
}

class _SwlCampaignRefreshState extends State<_SwlCampaignRefresh> {
  late List<SwlSponsor> _campaigns = SwlSponsor.lastFeed('banner', widget.teams);
  Timer? _refresh;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_load()));
  }

  @override
  void didUpdateWidget(covariant _SwlCampaignRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!setEquals(oldWidget.teams, widget.teams)) {
      _campaigns = SwlSponsor.lastFeed('banner', widget.teams);
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final campaigns = await SwlSponsor.remoteCampaigns(widget.teams);
      if (mounted && request == _request) setState(() => _campaigns = campaigns);
    } catch (_) {
      if (mounted && request == _request) setState(() {});
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _campaigns);
}

class _SwlVisibleCreative extends StatefulWidget {
  const _SwlVisibleCreative({required this.sponsor, required this.placement,
    required this.clickable, required this.child});

  final SwlSponsor sponsor;
  final String placement;
  final bool clickable;
  final Widget child;

  @override
  State<_SwlVisibleCreative> createState() => _SwlVisibleCreativeState();
}

class _SwlVisibleCreativeState extends State<_SwlVisibleCreative> with WidgetsBindingObserver {
  Timer? _timer;
  final _visibleTime = Stopwatch();
  late String _view = _newView();
  bool _impressionSent = false;
  bool _clickSent = false;

  static String _newView() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-'
        '${hex.substring(16,20)}-${hex.substring(20)}';
  }

  bool get _commercial => widget.sponsor.editorialId != null &&
      widget.sponsor.commercialExposure != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startMeasurement();
  }

  @override
  void didUpdateWidget(covariant _SwlVisibleCreative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sponsor.editorialId != widget.sponsor.editorialId ||
        oldWidget.sponsor.image != widget.sponsor.image ||
        oldWidget.sponsor.commercialExposure != widget.sponsor.commercialExposure) {
      _view = _newView();
      _impressionSent = _clickSent = false;
      _visibleTime..stop()..reset();
      _startMeasurement();
    }
  }

  bool _isVisible() {
    if (!mounted || !SwlSectionVisibility.of(context) || !TickerMode.of(context) ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) return false;
    final object = context.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize || object.size.isEmpty) return false;
    final ad = object.localToGlobal(Offset.zero) & object.size;
    var visible = ad.intersect(Offset.zero & MediaQuery.sizeOf(context));
    for (RenderObject? ancestor = object.parent as RenderObject?;
        ancestor != null; ancestor = ancestor.parent) {
      if (ancestor is RenderAbstractViewport && ancestor is RenderBox) {
        final RenderBox viewport = ancestor as RenderBox;
        if (viewport.hasSize) {
          visible = visible.intersect(viewport.localToGlobal(Offset.zero) & viewport.size);
        }
      }
      if (visible.isEmpty) return false;
    }
    return visible.width * visible.height >= ad.width * ad.height * .5;
  }

  void _startMeasurement() {
    _timer?.cancel();
    _timer = _commercial ? Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!_isVisible()) {
        _interruptView();
      } else if (!_visibleTime.isRunning) {
        _visibleTime.start();
      } else if (!_impressionSent && _visibleTime.elapsed >= const Duration(seconds: 1)) {
        _impressionSent = true;
        final now = DateTime.now();
        if (widget.sponsor.canAppear(now)) {
          widget.sponsor.noteVisible(now);
          unawaited(_record('impression'));
        }
      }
    }) : null;
  }

  void _interruptView() {
    _visibleTime..stop()..reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _interruptView();
  }

  Future<void> _record(String kind) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      await client.rpc('swl_pf_ad_commercial_event', params: {
        'p_id': widget.sponsor.editorialId, 'p_view': _view,
        'p_kind': kind, 'p_placement': widget.placement,
      }).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Delivery and navigation remain independent of analytics.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(label: widget.sponsor.name,
    child: InkWell(onTap: widget.clickable ? () async {
      if (_commercial && !_clickSent && _isVisible()) {
        _clickSent = true;
        unawaited(_record('click'));
      }
      try {
        await launchUrl(widget.sponsor.destination, mode: LaunchMode.externalApplication);
      } catch (_) { /* Destination errors must leave the app usable. */ }
    } : null, child: widget.child),
  );
}

class _Promotion extends StatelessWidget {
  const _Promotion();

  @override
  Widget build(BuildContext context) => Container(
    width: 320, height: 50,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: const Color(0xff111a25),
      border: Border.all(color: const Color(0xff394353)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Row(children: [
      Icon(Icons.sports_baseball_outlined, color: Colors.amber, size: 20),
      SizedBox(width: 8),
      Expanded(child: Text('Softball World Lineup', maxLines: 1,
        overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
    ]),
  );
}

class _AdMobBanner extends StatefulWidget {
  const _AdMobBanner({required this.fallback});
  final Widget fallback;

  @override
  State<_AdMobBanner> createState() => _AdMobBannerState();
}

class _AdMobBannerState extends State<_AdMobBanner> {
  // Production IDs require a separate configuration review.
  static const _testUnit = 'ca-app-pub-3940256099942544/6300978111';
  static Future<void>? _initialize;
  BannerAd? _pending, _shown;
  bool _privacyRequired = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_request());
    });
  }

  Future<void> _request() async {
    try {
      final update = Completer<bool>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () { if (!update.isCompleted) update.complete(true); },
        (_) { if (!update.isCompleted) update.complete(false); },
      );
      if (!await update.future.timeout(const Duration(seconds: 12)) || !mounted) return;
      final form = Completer<bool>();
      ConsentForm.loadAndShowConsentFormIfRequired((error) {
        if (!form.isCompleted) form.complete(error == null);
      });
      final collected = await form.future.timeout(const Duration(seconds: 90));
      final privacy = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus()
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      setState(() => _privacyRequired = privacy == PrivacyOptionsRequirementStatus.required);
      if (collected) await _load();
    } catch (_) {
      // Fail closed. The SWL promotion occupies the same slot.
    }
  }

  Future<void> _load() async {
    final allowed = await ConsentInformation.instance.canRequestAds()
        .timeout(const Duration(seconds: 5));
    if (!mounted || !allowed) return;
    await (_initialize ??= MobileAds.instance.initialize().then<void>((_) {}))
        .timeout(const Duration(seconds: 12));
    if (!mounted) return;
    final ad = BannerAd(adUnitId: _testUnit, size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loaded) {
          if (!mounted || !identical(loaded, _pending)) return;
          _pending = null;
          setState(() => _shown = loaded as BannerAd);
        },
        onAdFailedToLoad: (failed, _) {
          if (!identical(failed, _pending)) return;
          _pending = null;
          unawaited(failed.dispose());
        },
      ));
    _pending = ad;
    try {
      await ad.load().timeout(const Duration(seconds: 12));
    } catch (_) {
      if (identical(ad, _pending)) {
        _pending = null;
        unawaited(ad.dispose());
      }
    }
  }

  void _privacy() {
    final shown = _shown;
    final pending = _pending;
    setState(() { _shown = null; _pending = null; });
    if (pending != null) unawaited(pending.dispose());
    if (shown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(shown.dispose()));
    }
    ConsentForm.showPrivacyOptionsForm((error) {
      if (mounted && error == null) {
        unawaited(_load().catchError((Object _) {}));
      }
    });
  }

  @override
  void dispose() {
    if (_pending case final pending?) unawaited(pending.dispose());
    if (_shown case final shown?) unawaited(shown.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    if (_shown case final ad?)
      SizedBox(width: 320, height: 50, child: AdWidget(ad: ad))
    else
      widget.fallback,
    if (_privacyRequired)
      Padding(padding: const EdgeInsets.only(top: 8), child: TextButton(
        onPressed: _privacy, child: const Text('Privacidad publicitaria'),
      )),
  ]);
}

/// Central campaign strip. The fixed banner retains its independent ad priority.
class SwlSponsorCarousel extends StatefulWidget {
  const SwlSponsorCarousel({super.key});

  @override
  State<SwlSponsorCarousel> createState() => _SwlSponsorCarouselState();
}

class _SwlSponsorCarouselState extends State<SwlSponsorCarousel> {
  List<SwlSponsor> _campaigns = SwlSponsor.lastFeed('carousel', const []);
  bool _refreshing = false;
  final _pages = PageController();
  late final Timer _timer;
  late final Timer _feedTimer;
  List<SwlSponsor> _displayed = const [];
  final _lastAdvance = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCampaigns());
    const configuredMs = int.fromEnvironment('SWL_CAROUSEL_ROTATION_MS', defaultValue: 3500);
    final rotation = Duration(milliseconds: configuredMs.clamp(2000, 15000).toInt());
    _feedTimer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_refreshCampaigns()));
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!SwlSectionVisibility.of(context) || !TickerMode.of(context) ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if (_displayed.isEmpty || _displayed.any((ad) => !DateTime.now().isBefore(ad.ends))) {
        setState(() {});
      }
      if (_displayed.length < 2 || !_pages.hasClients ||
          _pages.position.isScrollingNotifier.value) return;
      final page = (_pages.page ?? 0).round().clamp(0, _displayed.length - 1).toInt();
      final exposure = _displayed[page].commercialExposure;
      if (_lastAdvance.elapsed < (exposure == null ? rotation : Duration(seconds: exposure))) return;
      final now = DateTime.now();
      for (var offset = 1; offset < _displayed.length; offset++) {
        final next = (page + offset) % _displayed.length;
        if (!_displayed[next].canAppear(now)) continue;
        _lastAdvance.reset();
        unawaited(_pages.animateToPage(next,
          duration: const Duration(milliseconds: 600), curve: Curves.easeInOut));
        break;
      }
    });
  }

  Future<void> _refreshCampaigns() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final campaigns = await SwlSponsor.carouselPublications();
      if (mounted) setState(() => _campaigns = campaigns);
    } catch (_) {
      // Keep eligible campaigns while the feed is temporarily unavailable.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _feedTimer.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: SwlAdLocation.current,
    builder: (_, location, _) {
        final campaigns = {
          for (final sponsor in [..._campaigns, ...SwlSponsor.configured])
            if (sponsor.isAvailable(DateTime.now(), const {}, location))
              sponsor.image: sponsor,
        }.values.toList();
        final ordered = campaigns.indexed.toList()..sort((a, b) {
          final priority = b.$2.commercialPriority.compareTo(a.$2.commercialPriority);
          return priority == 0 ? a.$1.compareTo(b.$1) : priority;
        });
        _displayed = [for (final entry in ordered) entry.$2];
        return Column(mainAxisSize: MainAxisSize.min, children: [
          LayoutBuilder(builder: (_, constraints) {
              final size = swlCarouselSize(constraints.maxWidth);
              return SizedBox(height: size.height, child: campaigns.isEmpty
                  ? const Center(child: _Promotion()) : PageView.builder(
                controller: _pages, itemCount: _displayed.length,
                onPageChanged: (_) => _lastAdvance.reset(),
                itemBuilder: (_, index) {
                  final sponsor = _displayed[index];
                  return Center(child: SizedBox(width: size.width, height: size.height,
                    child: Material(
                      borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
                      color: const Color(0xff0f1722),
                      child: Image.network(sponsor.image.toString(), fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Center(child: _Promotion()),
                        frameBuilder: (_, child, frame, synchronous) =>
                            synchronous || frame != null
                              ? _SwlVisibleCreative(sponsor: sponsor, placement: 'carousel',
                                  clickable: true, child: child)
                              : const Center(child: _Promotion()),
                      ),
                    ),
                  ));
                },
              ));
            }),
          if (_campaigns.any((item) => item.zones.isNotEmpty))
            const _AdLocationControl(),
        ]);
    },
  );
}


class _AdLocationControl extends StatefulWidget {
  const _AdLocationControl({this.compact = false});
  final bool compact;

  @override
  State<_AdLocationControl> createState() => _AdLocationControlState();
}

class _AdLocationControlState extends State<_AdLocationControl> with WidgetsBindingObserver {
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) SwlAdLocation.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    await SwlAdLocation.locateOnce();
    if (mounted) setState(() => _locating = false);
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return widget.compact ? const Text('Publicidad', style: TextStyle(fontSize: 10))
          : const SizedBox.shrink();
    }
    return ValueListenableBuilder(valueListenable: SwlAdLocation.current,
      builder: (_, location, _) => TextButton(
        onPressed: _locating ? null : location == null ? _locate : SwlAdLocation.clear,
        child: Text(_locating ? 'Buscando ubicación…' : location == null
          ? 'Usar ubicación para anuncios cercanos' : 'Volver a anuncios nacionales'),
      ),
    );
  }
}
