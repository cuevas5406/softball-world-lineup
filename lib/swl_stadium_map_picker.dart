import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

typedef SwlMapPoint = ({double latitude, double longitude});

Offset swlMapProject(SwlMapPoint point, int zoom) {
  final span = 256 * (1 << zoom);
  final latitude = (point.latitude.isFinite ? point.latitude : 18.4861)
      .clamp(-85.05112878, 85.05112878);
  final longitude = (point.longitude.isFinite ? point.longitude : -69.9312)
      .clamp(-180.0, 180.0);
  final sin = math.sin(latitude * math.pi / 180);
  return Offset(
    (longitude + 180) / 360 * span,
    (.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * span,
  );
}

SwlMapPoint swlMapUnproject(Offset point, int zoom) {
  final span = 256 * (1 << zoom);
  final y = math.pi * (1 - 2 * point.dy.clamp(0.0, span.toDouble()) / span);
  return (
    latitude: (2 * math.atan(math.exp(y)) - math.pi / 2) * 180 / math.pi,
    longitude: (point.dx / span * 360 + 360) % 360 - 180,
  );
}

Future<SwlMapPoint?> swlPickStadiumPoint(BuildContext context, SwlMapPoint initial) =>
    showDialog<SwlMapPoint>(context: context, builder: (_) => _MapPicker(initial));

class _MapPicker extends StatefulWidget {
  const _MapPicker(this.initial);
  final SwlMapPoint initial;

  @override
  State<_MapPicker> createState() => _MapPickerState();
}

class _MapPickerState extends State<_MapPicker> {
  int _zoom = 15;
  late Offset _center = swlMapProject(widget.initial, _zoom);
  Offset _drag = Offset.zero;
  final _cache = <String, Future<Uint8List?>>{};
  final _http = HttpClient()..userAgent = 'SoftballWorldLineup/5.9';

  @override
  void dispose() {
    _http.close(force: true);
    super.dispose();
  }

  void _changeZoom(int value) {
    final point = swlMapUnproject(_center, _zoom);
    setState(() {
      _zoom = value;
      _center = swlMapProject(point, value);
    });
  }

  Future<Uint8List?> _load(String key) async {
    try {
      final root = await getTemporaryDirectory();
      final file = File('${root.path}/swl-map-${key.replaceAll('/', '-')}.png');
      final meta = File('${file.path}.cache');
      Map<String, dynamic>? cached;
      if (await file.exists() && await meta.exists()) {
        cached = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
        if (DateTime.now().millisecondsSinceEpoch < (cached['expires'] as int)) {
          return await file.readAsBytes();
        }
      }
      final req = await _http.getUrl(Uri.https('tile.openstreetmap.org', '/$key.png'))
          .timeout(const Duration(seconds: 5));
      if (cached?['etag'] case final String tag) req.headers.set(HttpHeaders.ifNoneMatchHeader, tag);
      if (cached?['modified'] case final String modified) {
        req.headers.set(HttpHeaders.ifModifiedSinceHeader, modified);
      }
      final response = await req.close().timeout(const Duration(seconds: 5));
      final revalidated = response.statusCode == HttpStatus.notModified && cached != null;
      if (!revalidated && response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final Uint8List bytes;
      if (revalidated) {
        await response.drain<void>();
        bytes = await file.readAsBytes();
      } else {
        final body = await response.expand((chunk) => chunk).take(512 * 1024 + 1)
            .toList().timeout(const Duration(seconds: 5));
        if (body.length > 512 * 1024) return null;
        bytes = Uint8List.fromList(body);
      }
      final cache = response.headers.value(HttpHeaders.cacheControlHeader) ?? '';
      if (!cache.contains('no-store') && !cache.contains('no-cache')) {
        final seconds = int.tryParse(RegExp(r'max-age=(\d+)').firstMatch(cache)?.group(1) ?? '');
        final expiresHeader = response.headers.value(HttpHeaders.expiresHeader);
        final now = DateTime.now();
        final expires = seconds == null && expiresHeader != null
            ? HttpDate.parse(expiresHeader) : now.add(Duration(seconds: seconds ?? 604800));
        if (!revalidated) await file.writeAsBytes(bytes);
        await meta.writeAsString(jsonEncode({
          'expires': expires.millisecondsSinceEpoch,
          'etag': response.headers.value(HttpHeaders.etagHeader) ?? cached?['etag'],
          'modified': response.headers.value(HttpHeaders.lastModifiedHeader) ?? cached?['modified'],
        }));
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = swlMapUnproject(_center, _zoom);
    return AlertDialog(
      title: const Text('Ubicación del estadio'),
      content: SizedBox(width: 420, height: 290,
        child: LayoutBuilder(builder: (context, constraints) {
          final size = constraints.biggest;
          final origin = _center - Offset(size.width / 2, size.height / 2);
          final minX = (origin.dx / 256).floor();
          final minY = (origin.dy / 256).floor();
          final maxX = ((origin.dx + size.width) / 256).floor();
          final maxY = ((origin.dy + size.height) / 256).floor();
          final count = 1 << _zoom;
          return ColoredBox(color: const Color(0xff31404c), child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (event) => setState(() => _drag += event.delta),
                onPanEnd: (_) => setState(() {
                  _center -= _drag;
                  _drag = Offset.zero;
                }),
                onPanCancel: () => setState(() => _drag = Offset.zero),
                onTapUp: (event) => setState(() => _center = origin + event.localPosition),
                child: ClipRect(child: Transform.translate(offset: _drag,
                  child: Stack(children: [
                    for (int y = minY; y <= maxY; y++)
                      for (int x = minX; x <= maxX; x++)
                        if (y >= 0 && y < count)
                          Positioned(
                            left: x * 256 - origin.dx, top: y * 256 - origin.dy,
                            width: 256, height: 256,
                            child: FutureBuilder<Uint8List?>(
                              future: _cache.putIfAbsent('$_zoom/${x % count}/$y',
                                () => _load('$_zoom/${x % count}/$y')),
                              builder: (_, snapshot) => snapshot.data == null
                                  ? const SizedBox.shrink()
                                  : Image.memory(snapshot.data!, fit: BoxFit.fill),
                            ),
                          ),
                  ]),
                )),
              ),
              const IgnorePointer(child: Center(child: Icon(
                Icons.add_location_alt, color: Colors.amber, size: 36))),
              Positioned(right: 4, top: 4, child: Column(children: [
                IconButton.filled(onPressed: _zoom < 19 ? () => _changeZoom(_zoom + 1) : null,
                  tooltip: 'Acercar', icon: const Icon(Icons.add)),
                IconButton.filled(onPressed: _zoom > 5 ? () => _changeZoom(_zoom - 1) : null,
                  tooltip: 'Alejar', icon: const Icon(Icons.remove)),
              ])),
              Positioned(left: 4, bottom: 0, child: TextButton(
                style: TextButton.styleFrom(backgroundColor: Colors.black87),
                onPressed: () => launchUrl(Uri.https('www.openstreetmap.org', '/copyright')),
                child: const Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 10)),
              )),
            ],
          ));
        })),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, point), child: const Text('Usar punto')),
      ],
    );
  }
}
