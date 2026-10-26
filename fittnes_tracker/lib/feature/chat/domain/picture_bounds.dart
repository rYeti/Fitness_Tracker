import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The most pixels a received picture may have before it is decoded.
///
/// An honest sender re-encodes every picture at most 1600 px wide
/// (`ImageDownscale.targetWidth`), and 16384 px is the tallest texture most
/// GPUs draw, so nothing a ForgeForm client sends is larger. About 26 MP, or
/// 105 MB once decoded to RGBA.
const maxPicturePixels = 1600 * 16384;

/// Whether [bytes] is a picture whose header says it fits [maxPicturePixels].
///
/// Read from the header alone, before Flutter decodes anything: a decoder
/// allocates the image's full size first, and a few kilobytes of PNG can claim
/// 30000 x 30000 (3.6 GB). `cacheWidth` doesn't help — a format that can't be
/// decoded scaled (PNG) is decoded whole and resized afterwards.
///
/// Fails closed: only JPEG, PNG, GIF and WebP are read, the formats whose
/// header gives the size the engine allocates, and anything else — another
/// format Flutter would still decode, or a header that doesn't parse — is
/// refused. An honest sender only ever sends JPEG.
bool pictureFitsDecode(Uint8List bytes) {
  try {
    final decoder = img.findDecoderForData(bytes);
    if (decoder == null ||
        (decoder is! img.JpegDecoder &&
            decoder is! img.PngDecoder &&
            decoder is! img.GifDecoder &&
            decoder is! img.WebPDecoder)) {
      return false;
    }
    final info = decoder.startDecode(bytes);
    if (info == null || info.width <= 0 || info.height <= 0) return false;
    return info.width * info.height <= maxPicturePixels;
  } catch (_) {
    return false;
  }
}
