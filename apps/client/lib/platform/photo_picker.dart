// Picks a photo from the camera or the gallery and reads its size.
// Owns the image_picker call and the size limits of what we upload.
// Used by the photo panel; tests pass a fake PickPhoto instead.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

enum PhotoSource { camera, gallery }

/// A picked photo: JPEG bytes and its pixel size.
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

/// Asks the system for a photo (at most 1600 px, quality 80) and decodes its size.
Future<PickedPhoto?> pickPhotoWithSystem(PhotoSource source) async {
  final file = await ImagePicker().pickImage(
    source: source == PhotoSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 80,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final photo = PickedPhoto(bytes, frame.image.width, frame.image.height);
  frame.image.dispose();
  codec.dispose();
  return photo;
}
