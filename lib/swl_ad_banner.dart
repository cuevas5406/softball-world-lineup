import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'swl_ad_location.dart';

({double width, double height}) swlSponsorBannerSize(double available) => (
  width: available.clamp(0.0, double.infinity).toDouble(),
  height: (available / 5).clamp(52.0, 180.0).toDouble(),
);

({double width, double height}) swlCarouselSize(double available) => (
  width: (available - 32).clamp(0.0, double.infinity).toDouble(),
  height: ((available - 32) / 3).clamp(80.0, 240.0).toDouble(),
);

const swlSponsorBackofficeEnabled = bool.fromEnvironment('SWL_V59_BACKOFFICE_ENABLED');

class SwlSponsor {
  const SwlSponsor({required this.name, required this.image, required this.destination,
    required this.starts, required this.ends, this.enabled = true, this.scope = 'general',
    this.target, this.zones = const []});

  final String name, scope;
  final String? target;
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

  static void invalidateRemoteCampaigns() => _campaignCache.clear();

  static Future<List<SwlSponsor>> remoteCampaigns(Set<String> ids) {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Future.value(const <SwlSponsor>[]);
    }
    final teams = ids.toList()..sort();
    final key = '${client.auth.currentUser?.id}:${teams.join(",")}';
    final now = DateTime.now();
    _campaignCache.removeWhere((_, value) => now.difference(value.$1) > const Duration(seconds: 30));
    return _campaignCache.putIfAbsent(key, () => (now, _fetch(client, teams))).$2;
  }

  static Future<List<SwlSponsor>> carouselPublications() async {
    return _fetchPlacement(Supabase.instance.client, 'carousel', const []);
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
        if (placement == 'carousel') rethrow;
        return const [];
      }
      try {
        final value = await (placement == 'carousel'
            ? client.rpc('swl_pf_carousel')
            : client.rpc('swl_v59_sponsor_campaigns', params: {'p_teams': teams}))
            .timeout(const Duration(seconds: 6));
        return value is List ? _parse(value) : const [];
      } catch (_) {
        if (placement == 'carousel') rethrow;
        return const [];
      }
    } catch (_) {
      if (placement == 'carousel') rethrow;
      return const [];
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
                zones: row['zones'] is List ? (row['zones'] as List).whereType<Map>().toList() : const []),
  ];

}

class SwlAdBanner extends StatelessWidget {
  const SwlAdBanner({super.key, required this.readOnly, this.sponsors,
    this.scopes = const {}, this.now, this.networkBanner, this.publicCampaigns = false});

  final bool readOnly;
  final bool publicCampaigns;
  final List<SwlSponsor>? sponsors;
  final Map<String, Set<String>> scopes;
  final DateTime? now;
  final Widget Function(Widget fallback)? networkBanner;

  static const _testEnabled = bool.fromEnvironment('SWL_ADMOB_TEST_ENABLED');

  @override
  Widget build(BuildContext context) {
    if ((!swlSponsorBackofficeEnabled && !publicCampaigns) || sponsors != null) {
      return _banner(sponsors ?? SwlSponsor.configured);
    }
    return _SwlCampaignRefresh(
      teams: scopes['team'] ?? const {},
      builder: (_, campaigns) => ValueListenableBuilder(
        valueListenable: SwlAdLocation.current,
        builder: (_, location, _) => _banner([
          ...campaigns, ...SwlSponsor.configured,
        ], location),
      ),
    );
  }

  Widget _banner(List<SwlSponsor> active, [SwlAdLocation? location]) {
    final date = now ?? DateTime.now();
    final available = active.where((item) => item.isAvailable(date, scopes, location)).firstOrNull;
    return LayoutBuilder(builder: (context, constraints) {
      const fallback = _Promotion();
      final sponsorSize = swlSponsorBannerSize(constraints.maxWidth);
      final networkAllowed = readOnly && constraints.maxWidth >= 320;
      Widget withoutSponsor() => networkAllowed && networkBanner != null
          ? networkBanner!(fallback)
          : networkAllowed && _testEnabled && !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android
          ? const _AdMobBanner(fallback: fallback)
          : fallback;

      return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (readOnly && active.any((item) => item.zones.isNotEmpty))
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
                  return Semantics(
                    label: available.name,
                    child: InkWell(
                      onTap: readOnly ? () async {
                        try {
                          await launchUrl(available.destination, mode: LaunchMode.externalApplication);
                        } catch (_) {
                          // An advertiser link can fail without affecting the game.
                        }
                      } : null,
                      child: image,
                    ),
                  );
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
  List<SwlSponsor> _campaigns = const [];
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
      _campaigns = const [];
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    final campaigns = await SwlSponsor.remoteCampaigns(widget.teams);
    if (mounted && request == _request) setState(() => _campaigns = campaigns);
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _campaigns);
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
  List<SwlSponsor> _campaigns = const [];
  bool _refreshing = false;
  final _pages = PageController();
  late final Timer _timer;
  late final Timer _feedTimer;
  int _count = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCampaigns());
    const configuredMs = int.fromEnvironment('SWL_CAROUSEL_ROTATION_MS', defaultValue: 3500);
    final rotation = Duration(milliseconds: configuredMs.clamp(2000, 15000).toInt());
    _feedTimer = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_refreshCampaigns()));
    _timer = Timer.periodic(rotation, (_) {
      setState(() {});
      if (_count > 1 && _pages.hasClients && !_pages.position.isScrollingNotifier.value) {
        unawaited(_pages.animateToPage(((_pages.page ?? 0).round() + 1) % _count,
          duration: const Duration(milliseconds: 600), curve: Curves.easeInOut));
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
        _count = campaigns.length;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          LayoutBuilder(builder: (_, constraints) {
              final size = swlCarouselSize(constraints.maxWidth);
              return SizedBox(height: size.height, child: campaigns.isEmpty
                  ? const Center(child: _Promotion()) : PageView.builder(
                controller: _pages, itemCount: campaigns.length,
                itemBuilder: (_, index) {
                  final sponsor = campaigns[index];
                  return Center(child: SizedBox(width: size.width, height: size.height,
                    child: Material(
                      borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
                      color: const Color(0xff0f1722),
                      child: InkWell(
                        onTap: () async {
                          try { await launchUrl(sponsor.destination, mode: LaunchMode.externalApplication); }
                          catch (_) { /* The ad destination is optional to the game. */ }
                        },
                        child: Semantics(label: sponsor.name, child: Image.network(
                          sponsor.image.toString(), fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(child: _Promotion()),
                          frameBuilder: (_, child, frame, synchronous) =>
                              synchronous || frame != null ? child : const Center(child: _Promotion()),
                        )),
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
