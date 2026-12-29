import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:softball_world_lineup/swl_sports_photo.dart';

void main() {
  if (const bool.fromEnvironment('SWL_EXPECT_SPORTS_PHOTO_ENABLED')) {
    test('LAB release enables sports photo feature', () {
      expect(swlSportsPhotoEnabled, isTrue);
    });
  }
  test('unified photo requires both deployment flags', () {
    expect(swlUnifiedPhotoEnabled, swlSportsPhotoEnabled &&
        const bool.fromEnvironment('SWL_UNIFIED_PHOTO_ENABLED'));
  });
  if (const bool.fromEnvironment('SWL_EXPECT_UNIFIED_PHOTO_ENABLED')) {
    test('LAB unified-photo build enables the atomic workflow', () {
      expect(swlUnifiedPhotoEnabled, isTrue);
    });
  }
  const player = '12345678-abcd-4321-9876-123456789abc';
  const other = '22345678-abcd-4321-9876-123456789abc';
  test('sports photo path uses exact owner and random nonce', () {
    final path = swlNewSportsPhotoPath(player);
    expect(swlOwnSportsPhotoPath(player, path), isTrue);
    expect(swlOwnSportsPhotoPath(other, path), isFalse);
    expect(swlOwnSportsPhotoPath(player, 'private/$player.jpg'), isFalse);
    expect(swlOwnSportsPhotoPath(player, '$path/extra'), isFalse);
    expect(swlOwnSportsPhotoPath(player, path.replaceAll('.jpg', '.png')), isFalse);
    expect(swlNewSportsPhotoPath(player), isNot(path));
    expect(() => swlNewSportsPhotoPath('invalid'), throwsArgumentError);
  });
  test('sports JPEG is decoded and metadata is removed', () {
    final jpeg = img.encodeJpg(img.Image(width: 8, height: 8));
    final marker = utf8.encode('private metadata fixture');
    final len = marker.length + 2;
    final tagged = Uint8List.fromList([
      ...jpeg.take(2), 255, 254, len >> 8, len & 255, ...marker, ...jpeg.skip(2),
    ]);
    expect(latin1.decode(tagged).contains('private metadata fixture'), isTrue);
    final clean = swlSanitizeSportsJpeg(tagged);
    expect(clean, isNotNull);
    expect(latin1.decode(clean!).contains('private metadata fixture'), isFalse);
    expect(img.decodeJpg(clean)?.width, 8);
    expect(swlSanitizeSportsJpeg(Uint8List.fromList([255,216,255,0])), isNull);
    expect(swlSanitizeSportsJpeg(img.encodeJpg(img.Image(width: 1025, height: 1))), isNull);
  });
  test('JPEG size and signature guard', () {
    expect(swlValidSportsJpeg(Uint8List.fromList([255,216,255,0])), isTrue);
    expect(swlValidSportsJpeg(Uint8List.fromList([1,2,3])), isFalse);
    expect(swlValidSportsJpeg(Uint8List(2)), isFalse);
    final large = Uint8List(2*1024*1024+1)..setRange(0,3,[255,216,255]);
    expect(swlValidSportsJpeg(large), isFalse);
  });
}
