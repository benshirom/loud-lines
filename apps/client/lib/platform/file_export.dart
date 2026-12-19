// Writes the person's data export to a JSON file, and shares it on phones.
// Owns the file name, the folder choice and the share sheet call.
// Used by the account screen (export my data).

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Where the export went: the file path, and whether it was handed to the share sheet.
class ExportResult {
  const ExportResult(this.path, {required this.shared});

  final String path;
  final bool shared;
}

/// Saves an export; replaced by a fake in tests.
typedef ExportFile = Future<ExportResult> Function(Map<String, dynamic> data);

/// The file name for today, for example loud-lines-export-2026-12-18.json.
String exportFileName(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'loud-lines-export-${now.year}-${two(now.month)}-${two(now.day)}.json';
}

/// Writes [data] as pretty JSON; on Android and iOS it also opens the share sheet.
Future<ExportResult> exportJsonFile(Map<String, dynamic> data) async {
  final onPhone = Platform.isAndroid || Platform.isIOS;
  final folder = onPhone
      ? await getTemporaryDirectory()
      : (await getDownloadsDirectory()) ??
            await getApplicationDocumentsDirectory();
  final file = File(
    '${folder.path}${Platform.pathSeparator}'
    '${exportFileName(DateTime.now())}',
  );
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  if (onPhone) {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'application/json')],
      ),
    );
  }
  return ExportResult(file.path, shared: onPhone);
}
