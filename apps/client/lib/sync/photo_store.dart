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
  /// Uploads JPEG [bytes] into [boardId]'s folder and returns the stored path.
  Future<String> upload(String boardId, String fileId, Uint8List bytes);

  /// The bytes of the photo at [path].
  Future<Uint8List> download(String path);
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
    final path = '$boardId/$fileId.jpg';
    await _guard(
      () => client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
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
