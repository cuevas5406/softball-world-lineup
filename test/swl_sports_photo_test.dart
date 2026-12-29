import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_sports_photo.dart';

void main() {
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
  test('JPEG size and signature guard', () {
    expect(swlValidSportsJpeg(Uint8List.fromList([255,216,255,0])), isTrue);
    expect(swlValidSportsJpeg(Uint8List.fromList([1,2,3])), isFalse);
    expect(swlValidSportsJpeg(Uint8List(2)), isFalse);
    final large = Uint8List(2*1024*1024+1)..setRange(0,3,[255,216,255]);
    expect(swlValidSportsJpeg(large), isFalse);
  });
}
