// Photos on a board: upload to and download from the private board-files bucket, one folder per
// board (`<board id>/<new id>.jpg`; the server refuses a photo operation outside it).
// Owns the bucket calls and a small memory cache of downloaded photos. Pure Dart (package:supabase).
// Used by the board model (photo items) and the history viewer.

import 'dart:async';
import 'dart:typed_data';

import 'package:supabase/supabase.dart';

import 'sync_engine.dart';

/// Where photo files live. Every call throws [OfflineException] without a network.
abstract class PhotoStore {
  /// Uploads JPEG, PNG or WebP [bytes] into [boardId]'s folder and returns the stored path.
  /// Throws [UnsupportedPhoto] for any other file.
  Future<String> upload(String boardId, String fileId, Uint8List bytes);

  /// The bytes of the photo at [path].
  Future<Uint8List> download(String path);
}

/// A file that is not a JPEG, PNG or WebP photo (the only kinds the bucket takes).
class UnsupportedPhoto implements Exception {
  const UnsupportedPhoto();
}

/// The file extension and content type of [bytes], read from their first bytes; null when the
/// file is not a JPEG, PNG or WebP (image_picker may return a PNG as it is on Windows).
(String, String)? photoTypeOf(Uint8List bytes) {
  bool startsWith(List<int> head, [int at = 0]) {
    if (bytes.length < at + head.length) return false;
    for (var i = 0; i < head.length; i++) {
      if (bytes[at + i] != head[i]) return false;
    }
    return true;
  }

  if (startsWith(<int>[0xFF, 0xD8, 0xFF])) return ('jpg', 'image/jpeg');
  if (startsWith(<int>[0x89, 0x50, 0x4E, 0x47])) return ('png', 'image/png');
  if (startsWith(<int>[0x52, 0x49, 0x46, 0x46]) &&
      startsWith(<int>[0x57, 0x45, 0x42, 0x50], 8)) {
    return ('webp', 'image/webp');
  }
  return null;
}

/// [PhotoStore] on Supabase Storage; the bucket policies allow members only.
class SupabasePhotoStore implements PhotoStore {
  SupabasePhotoStore(this.client, {this.timeout = const Duration(seconds: 30)});

  final SupabaseClient client;
  final Duration timeout;
  final Map<String, Uint8List> _cache = <String, Uint8List>{};

  static const String bucket = 'board-files';

  @override
  Future<String> upload(String boardId, String fileId, Uint8List bytes) async {
    final (extension, type) =
        photoTypeOf(bytes) ?? (throw const UnsupportedPhoto());
    final path = '$boardId/$fileId.$extension';
    await _guard(
      () => client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: type),
          ),
    );
    _cache[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List> download(String path) async {
    final cached = _cache[path];
    if (cached != null) return cached;
    final bytes = await _guard(
      () => client.storage.from(bucket).download(path),
    );
    _cache[path] = bytes;
    return bytes;
  }

  /// Runs [call] with the timeout; a storage refusal is passed on, anything else is offline.
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on StorageException {
      rethrow;
    } on Object catch (e) {
      throw OfflineException('photo: $e');
    }
  }
}
