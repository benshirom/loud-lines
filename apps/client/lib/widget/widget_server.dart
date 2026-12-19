// The server side of the widget update path: page numbers, image upload, the board-image function,
// and device registration (decision 0015). Owns the Supabase calls for widgets.
// Used by widget_publisher.dart and device_registration.dart; a fake in tests.

import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// The answer of the board-image function.
class ImageAnswer {
  const ImageAnswer({
    required this.status,
    required this.pushed,
    this.retryAfter,
  });

  /// "kept", "same" or "older".
  final String status;
  final bool pushed;

  /// Seconds to wait before reporting the same image again, when the push waits for the throttle.
  final int? retryAfter;
}

/// What the widget publisher needs from the server.
abstract class WidgetServer {
  /// The number of a page (1 for the first page of a board, +1 after each clear).
  Future<int> pageNumber(String pageId);

  /// Uploads a widget image to board-files at [path]. A file already there is fine (a retry).
  Future<void> upload(String path, Uint8List png);

  /// Reports the uploaded image to the board-image function.
  Future<ImageAnswer> report({
    required String boardId,
    required String pageId,
    required int pageSeq,
    required String path,
    String? deviceId,
  });

  /// Makes or takes over this device's row for [token]; returns its id.
  Future<String> registerDevice(String token, String platform);

  /// Removes this device from my account (sign-out): no more widget pushes to it.
  Future<void> unregisterDevice(String deviceId);

  /// Replaces the boards this device shows in widgets.
  Future<void> setWidgetBoards(String deviceId, List<String> boardIds);

  /// The newest stored widget image of a board, or null when there is none yet.
  Future<({int number, int seq, Uint8List png})?> newestImage(String boardId);
}

/// The real server.
class SupabaseWidgetServer implements WidgetServer {
  SupabaseWidgetServer(this.client);

  final SupabaseClient client;

  /// Reads the page number from the pages table (members only, by RLS).
  @override
  Future<int> pageNumber(String pageId) async {
    final row = await client
        .from('pages')
        .select('number')
        .eq('id', pageId)
        .single();
    return (row['number'] as num).toInt();
  }

  /// Uploads without overwrite (there is no update rule); "already exists" means an earlier try worked.
  @override
  Future<void> upload(String path, Uint8List png) async {
    try {
      await client.storage
          .from('board-files')
          .uploadBinary(
            path,
            png,
            fileOptions: const FileOptions(
              contentType: 'image/png',
              upsert: false,
            ),
          );
    } on StorageException catch (e) {
      final exists =
          e.statusCode == '409' || (e.message.toLowerCase().contains('exists'));
      if (!exists) rethrow;
    }
  }

  /// Calls the function with the user's own session.
  @override
  Future<ImageAnswer> report({
    required String boardId,
    required String pageId,
    required int pageSeq,
    required String path,
    String? deviceId,
  }) async {
    final response = await client.functions.invoke(
      'board-image',
      body: <String, Object?>{
        'board_id': boardId,
        'page_id': pageId,
        'page_seq': pageSeq,
        'path': path,
        'device_id': deviceId,
      },
    );
    final body = response.data as Map<String, dynamic>;
    return ImageAnswer(
      status: body['status'] as String,
      pushed: body['push'] == true,
      retryAfter: (body['retry_after'] as num?)?.toInt(),
    );
  }

  /// Registers this phone's push token for my account and returns the device row id.
  @override
  Future<String> registerDevice(String token, String platform) async =>
      await client.rpc(
        'register_device',
        params: {'p_token': token, 'p_platform': platform},
      ) as String;

  /// Reads the image row (members only, by RLS) and downloads the file with my session.
  @override
  Future<({int number, int seq, Uint8List png})?> newestImage(
    String boardId,
  ) async {
    final row = await client
        .from('board_images')
        .select('page_number, page_seq, path')
        .eq('board_id', boardId)
        .maybeSingle();
    if (row == null) return null;
    final png = await client.storage
        .from('board-files')
        .download(row['path'] as String);
    return (
      number: (row['page_number'] as num).toInt(),
      seq: (row['page_seq'] as num).toInt(),
      png: png,
    );
  }

  /// Deletes my own device row (its widget boards go with it).
  @override
  Future<void> unregisterDevice(String deviceId) async {
    await client.rpc('unregister_device', params: {'p_device_id': deviceId});
  }

  /// Sends the boards this device shows in widgets (the server keeps member boards only).
  @override
  Future<void> setWidgetBoards(String deviceId, List<String> boardIds) async {
    await client.rpc(
      'set_widget_boards',
      params: {'p_device_id': deviceId, 'p_board_ids': boardIds},
    );
  }
}
