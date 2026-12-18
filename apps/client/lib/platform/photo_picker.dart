// Picks a photo from the camera or the gallery, shrinks it and makes a clean PNG of its pixels.
// Owns the image_picker call and the limits of what we upload: at most 1600 px on the long side,
// under the bucket's 10 MB, and no metadata (no location: docs/PLAN.md, photos; reviewer M3).
// Used by the photo panel; tests pass a fake PickPhoto instead.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

enum PhotoSource { camera, gallery }

/// A picked photo: clean PNG bytes and its pixel size.
class PickedPhoto {
  const PickedPhoto(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

/// Picks a photo; null when the person cancels.
typedef PickPhoto = Future<PickedPhoto?> Function(PhotoSource source);

/// True when this device can take a photo with a camera (Android and iOS).
bool get canUseCamera => Platform.isAndroid || Platform.isIOS;

/// Asks the system for a photo, then makes the upload copy with [cleanPhoto]. The picker's own size
/// options are only a first step: on Windows it ignores them, and on Android it keeps location data.
Future<PickedPhoto?> pickPhotoWithSystem(PhotoSource source) async {
  final file = await ImagePicker().pickImage(
    source: source == PhotoSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 85,
  );
  if (file == null) return null;
  return cleanPhoto(await file.readAsBytes());
}

/// Largest side of an uploaded photo, in pixels.
const int photoMaxSide = 1600;

/// Most pixels a picked file may claim before decoding (a 50 MP camera photo still passes).
const int pickMaxPixels = 80 * 1000 * 1000;

/// Under the bucket's 10 MB limit, with room to spare.
const int photoMaxBytes = 9 * 1000 * 1000;

/// Decodes [bytes] (any format Flutter reads) at most [photoMaxSide] on its long side and encodes
/// the pixels as PNG, which carries no metadata. Shrinks more while the file is too big. Throws
/// [FormatException] for a file that is not a photo or is far too large.
Future<PickedPhoto> cleanPhoto(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  try {
    final w = descriptor.width, h = descriptor.height;
    if (w <= 0 || h <= 0 || w * h > pickMaxPixels) {
      throw const FormatException('not a photo, or too large');
    }
    var side = photoMaxSide;
    while (true) {
      final scale = math.min(1.0, side / math.max(w, h));
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (w * scale).round()),
        targetHeight: math.max(1, (h * scale).round()),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      final image = frame.image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final result = PickedPhoto(
        png!.buffer.asUint8List(),
        image.width,
        image.height,
      );
      image.dispose();
      if (result.bytes.length <= photoMaxBytes || side <= 400) {
        if (result.bytes.length > photoMaxBytes) {
          throw const FormatException('photo too big');
        }
        return result;
      }
      side = (side * 0.75).round();
    }
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}
