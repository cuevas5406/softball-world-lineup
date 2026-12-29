import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

// Se habilita únicamente después del ensayo e instalación autorizados del contrato SQL.
const swlSportsPhotoEnabled = bool.fromEnvironment('SWL_SPORTS_PHOTO_ENABLED');
const swlUnifiedPhotoEnabled = swlSportsPhotoEnabled &&
    bool.fromEnvironment('SWL_UNIFIED_PHOTO_ENABLED');
const swlSportsPhotoBucket = 'swl-player-photos';
const _ttlSeconds = 300;

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

bool swlOwnSportsPhotoPath(String playerId, String path) {
  if (!_uuid.hasMatch(playerId)) return false;
  final parts = path.split('/');
  return parts.length == 3 && parts[0] == 'sports' && parts[1] == playerId &&
      parts[2].endsWith('.jpg') && _uuid.hasMatch(parts[2].substring(0, parts[2].length - 4));
}

String swlNewSportsPhotoPath(String playerId) {
  if (!_uuid.hasMatch(playerId)) throw ArgumentError('Identidad deportiva no válida');
  final bytes = List.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'sports/$playerId/${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}.jpg';
}

bool swlValidSportsJpeg(Uint8List bytes) =>
    bytes.length >= 3 && bytes.length <= 2 * 1024 * 1024 &&
    bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255;

// Volver a codificar exclusivamente píxeles, sin EXIF/GPS, comentarios o perfiles
// adjuntos. Los límites del selector y del decodificador evitan imágenes enormes.
Uint8List? swlSanitizeSportsJpeg(Uint8List bytes) {
  if (!swlValidSportsJpeg(bytes)) return null;
  try {
    final decoder = img.JpegDecoder();
    final info = decoder.startDecode(bytes);
    if (info == null || info.width < 1 || info.height < 1 ||
        info.width > 1024 || info.height > 1024) return null;
    final decoded = decoder.decode(bytes);
    if (decoded == null) return null;
    final oriented = img.bakeOrientation(decoded);
    final clean = img.Image(width: oriented.width, height: oriented.height, numChannels: 3);
    for (var y = 0; y < clean.height; y++) {
      for (var x = 0; x < clean.width; x++) {
        final pixel = oriented.getPixel(x, y);
        clean.setPixelRgb(x, y, pixel.r, pixel.g, pixel.b);
      }
    }
    for (final quality in [85, 70, 55]) {
      final output = img.encodeJpg(clean, quality: quality);
      if (swlValidSportsJpeg(output)) return output;
    }
    return null;
  } catch (_) {
    return null;
  }
}

class SwlSportsPhotoState {
  const SwlSportsPhotoState(this.playerId, this.eligible, this.path);
  final String playerId;
  final bool eligible;
  final String? path;
}

Future<SwlSportsPhotoState?> swlMySportsPhoto(SupabaseClient client) async {
  final account = client.auth.currentUser?.id;
  if (!swlSportsPhotoEnabled || account == null) return null;
  final row = await client.rpc('swl_v59_my_sports_photo').timeout(const Duration(seconds: 8));
  if (client.auth.currentUser?.id != account || row is! Map || row['player_id'] is! String) return null;
  final id = row['player_id'] as String;
  final path = row['object_path'] as String?;
  if (!_uuid.hasMatch(id) || (path != null && !swlOwnSportsPhotoPath(id, path))) return null;
  return SwlSportsPhotoState(id, row['eligible'] == true, path);
}

// La selección explícita publica una copia deportiva, nunca copia automáticamente el retrato privado.
Future<void> swlSetMySportsPhoto(SupabaseClient client, SwlSportsPhotoState state, Uint8List? bytes) async {
  if (!swlSportsPhotoEnabled) throw StateError('Foto deportiva desactivada');
  final account = client.auth.currentUser?.id;
  if (account == null) throw StateError('Sesión no disponible');
  String? path;
  if (bytes != null) {
    if (!state.eligible || !swlValidSportsJpeg(bytes)) throw StateError('Fotografía no elegible');
    final clean = await compute(swlSanitizeSportsJpeg, bytes);
    if (clean == null || client.auth.currentUser?.id != account) {
      throw StateError('No se pudo preparar una fotografía deportiva segura');
    }
    path = swlNewSportsPhotoPath(state.playerId);
    await client.storage.from(swlSportsPhotoBucket).uploadBinary(path, clean,
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false))
        .timeout(const Duration(seconds: 25));
  }
  if (client.auth.currentUser?.id != account) throw StateError('Sesión cambiada');
  // No borrar el archivo recién cargado ante un timeout ambiguo: primero reconciliar el estado.
  final row = await client.rpc('swl_v59_set_my_sports_photo', params: {
    'p_expected': state.path, 'p_path': path,
  }).timeout(const Duration(seconds: 12));
  if (client.auth.currentUser?.id != account || row is! Map ||
      row['player_id'] != state.playerId || row['object_path'] != path) {
    throw StateError('No se pudo confirmar la autorización');
  }
  if (state.path != null && state.path != path) {
    try { await client.storage.from(swlSportsPhotoBucket).remove([state.path!]).timeout(const Duration(seconds: 8)); }
    catch (_) { /* El objeto anterior ya no tiene permiso deportivo. */ }
  }
}

// Una selección, dos copias internas con permisos distintos. No publicar una
 // fotografía privada anterior sin autorización explícita ni actualizar solo
 // una de las dos referencias si la transacción no está instalada.
Future<void> swlSetMyUnifiedPhoto(
  SupabaseClient client,
  SwlSportsPhotoState state,
  String? previousProfilePath,
  Uint8List? bytes, {
  required bool publish,
  required String account,
}) async {
  if (!swlUnifiedPhotoEnabled) throw StateError('Foto unificada desactivada');
  void requireAccount() {
    if (client.auth.currentUser?.id != account) {
      throw StateError('Sesión cambiada');
    }
  }
  requireAccount();
  if (publish && (!state.eligible || bytes == null)) {
    throw StateError('Publicación no elegible');
  }
  var profilePath = previousProfilePath;
  String? sportsPath;
  if (bytes != null) {
    final clean = await compute(swlSanitizeSportsJpeg, bytes);
    requireAccount();
    if (clean == null) throw StateError('Fotografía no válida');
    profilePath = '$account/${DateTime.now().microsecondsSinceEpoch}.jpg';
    await client.storage.from(swlSportsPhotoBucket).uploadBinary(
      profilePath, clean,
      fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
    ).timeout(const Duration(seconds: 25));
    requireAccount();
    if (publish) {
      sportsPath = swlNewSportsPhotoPath(state.playerId);
      await client.storage.from(swlSportsPhotoBucket).uploadBinary(
        sportsPath, clean,
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
      ).timeout(const Duration(seconds: 25));
      requireAccount();
    }
  }
  // Ante un timeout ambiguo, no borrar objetos potencialmente referenciados.
  final row = await client.rpc('swl_v59_set_my_unified_photo', params: {
    'p_expected_profile': previousProfilePath,
    'p_profile_path': profilePath,
    'p_expected_sports': state.path,
    'p_sports_path': sportsPath,
  }).timeout(const Duration(seconds: 20));
  requireAccount();
  if (row is! Map || row['player_id'] != state.playerId ||
      row['profile_path'] != profilePath || row['object_path'] != sportsPath) {
    throw StateError('No se pudo confirmar la foto unificada');
  }
  if (state.path != null && state.path != sportsPath) {
    try {
      await client.storage.from(swlSportsPhotoBucket).remove([state.path!])
          .timeout(const Duration(seconds: 8));
    } catch (_) { /* El objeto anterior ya no tiene permiso deportivo. */ }
  }
}

// Devuelve exclusivamente imágenes de jugadores solicitados con acreditación y autorización vigentes.
Future<Map<String,String>> swlSportsPhotoUrls(SupabaseClient client, Iterable<String> ids) async {
  if (!swlSportsPhotoEnabled) return {};
  final account = client.auth.currentUser?.id;
  if (account == null) return {};
  final wanted = ids.where(_uuid.hasMatch).toSet().take(100).toList();
  if (wanted.isEmpty) return {};
  try {
    final rows = await client.rpc('swl_v59_sports_photo_paths', params: {
      'p_player_ids': wanted,
    }).timeout(const Duration(seconds: 5));
    if (rows is! List || client.auth.currentUser?.id != account) return {};
    final output = <String,String>{};
    final valid = rows.whereType<Map>().where((row) {
      final id = row['player_id'], path = row['object_path'];
      return id is String && path is String && wanted.contains(id) && swlOwnSportsPhotoPath(id,path);
    }).toList();
    for (var i=0; i<valid.length; i+=10) {
      if (client.auth.currentUser?.id != account) return {};
      await Future.wait(valid.skip(i).take(10).map((row) async {
        try {
          final url = await client.storage.from(swlSportsPhotoBucket)
              .createSignedUrl(row['object_path'] as String, _ttlSeconds).timeout(const Duration(seconds: 5));
          if (client.auth.currentUser?.id == account) output[row['player_id'] as String] = url;
        } catch (_) { /* Iniciales o imagen aprobada anterior si no se puede cargar. */ }
      }));
    }
    return client.auth.currentUser?.id == account ? output : {};
  } catch (_) { return {}; }
}
