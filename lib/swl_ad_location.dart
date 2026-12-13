import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SwlAdLocation {
  const SwlAdLocation(this.data);
  final Map<String, Object?> data;

  static final current = ValueNotifier<SwlAdLocation?>(null);
  static Timer? _expiry;
  static int _request = 0;

  static void clear() {
    _request++;
    _expiry?.cancel();
    current.value = null;
  }

  static Future<void> locateOnce() async {
    clear();
    final request = _request;
    try {
      final data = await const MethodChannel('swl/stadium_gps')
          .invokeMapMethod<String, Object?>('locateAds')
          .timeout(const Duration(seconds: 20));
      if (data == null || request != _request) return;
      current.value = SwlAdLocation(data);
      _expiry = Timer(const Duration(minutes: 5), clear);
    } catch (_) {
      // A missing or denied position leaves national campaigns available.
    }
  }

  static String _normalize(Object? value) {
    var text = (value ?? '').toString().trim().toLowerCase();
    const accented = 'áéíóúüñ';
    const plain = 'aeiouun';
    for (var i = 0; i < accented.length; i++) {
      text = text.replaceAll(accented[i], plain[i]);
    }
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }

  bool matches(Map zone) {
    if (data['country'] != 'DO') return false;
    bool same(String key) => _normalize(zone[key]).isNotEmpty &&
        _normalize(zone[key]) == _normalize(data[key]);
    switch (zone['level']) {
      case 'province': return same('province');
      case 'municipality': return same('province') && same('municipality');
      case 'sector': return same('province') && same('municipality') && same('sector');
      case 'radius':
        final lat = data['latitude'], lng = data['longitude'];
        final targetLat = zone['latitude'], targetLng = zone['longitude'];
        final km = zone['km'], accuracy = data['accuracy'];
        if (lat is! num || lng is! num || targetLat is! num || targetLng is! num ||
            km is! num || accuracy is! num || accuracy < 0) return false;
        double radians(num degrees) => degrees * math.pi / 180;
        final a = math.pow(math.sin(radians(targetLat - lat) / 2), 2) +
            math.cos(radians(lat)) * math.cos(radians(targetLat)) *
            math.pow(math.sin(radians(targetLng - lng) / 2), 2);
        final distance = 12742 * math.asin(math.sqrt(a.clamp(0, 1)));
        return distance + accuracy / 1000 <= km;
      default: return false;
    }
  }
}
