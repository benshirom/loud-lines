// The outbox on disk: one small JSON file per board with the last known live page and the
// operations not yet confirmed.
// Owns writing it so that an app killed in the middle never leaves a broken file (write a temporary
// file, then rename it over the old one). Pure Dart (dart:io).
// Used by the board model in the app and by tool/sync3_device.dart (SYNC-3).

import 'dart:convert';
import 'dart:io';

import 'board_op.dart';
import 'sync_engine.dart';

/// [OutboxStore] in [folder]: `outbox-<board id>.json`.
class FileOutbox implements OutboxStore {
  FileOutbox(this.folder);

  final Directory folder;

  File _file(String boardId) =>
      File('${folder.path}${Platform.pathSeparator}outbox-$boardId.json');

  @override
  Future<void> save(String boardId, OutboxState state) async {
    await folder.create(recursive: true);
    final target = _file(boardId);
    final temporary = File('${target.path}.tmp');
    final json = jsonEncode(<String, Object?>{
      'page': state.pageId,
      'pending': <Map<String, Object?>>[
        for (final op in state.pending) op.toLocalJson(),
      ],
    });
    await temporary.writeAsString(json, flush: true);
    await temporary.rename(target.path);
  }

  @override
  Future<OutboxState> load(String boardId) async {
    final file = _file(boardId);
    if (!await file.exists()) return const OutboxState(null, <BoardOp>[]);
    final saved = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    return OutboxState(saved['page'] as String?, <BoardOp>[
      for (final row in saved['pending']! as List<Object?>)
        BoardOp.fromRow(Map<String, Object?>.from(row! as Map)),
    ]);
  }
}
