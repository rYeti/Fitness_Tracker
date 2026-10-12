import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:ForgeForm/feature/chat/data/image_downscale.dart';

/// What the downscaler does to a picked photo. The chat's behaviour is the
/// default and must stay what it was; a progress photo's thumbnail asks for a
/// narrower width and gets the same rules.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List png(int width, int height) => Uint8List.fromList(
    img.encodePng(img.Image(width: width, height: height)),
  );

  const cap = 8 * 1024 * 1024;

  test('the chat default still scales a wide photo to 1600 px', () async {
    final result = await ImageDownscale.forChat(png(2400, 1200), maxPlaintextBytes: cap);

    expect(result!.width, 1600);
    expect(result.height, 800);
  });

  test('a width asks for a narrower result, as the thumbnail does', () async {
    final result = await ImageDownscale.forChat(
      png(1600, 1200),
      maxPlaintextBytes: cap,
      width: ImageDownscale.thumbnailWidth,
    );

    expect(result!.width, 480);
    expect(result.height, 360);
  });

  test('a photo narrower than the width is never scaled up', () async {
    final result = await ImageDownscale.forChat(
      png(300, 200),
      maxPlaintextBytes: cap,
      width: ImageDownscale.thumbnailWidth,
    );

    expect(result!.width, 300);
  });

  test('a result over the cap is null, whatever the width', () async {
    expect(await ImageDownscale.forChat(png(400, 400), maxPlaintextBytes: 10), isNull);
  });
}
