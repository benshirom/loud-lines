// Checks that an error report keeps the error type and stack but no personal text or drawing data.
// Covers scrubEvent in lib/platform/error_reports.dart. Runs in CI with flutter test.

import 'package:flutter_test/flutter_test.dart';
import 'package:loudlines/platform/error_reports.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('a scrubbed report carries no names, emails, board text or points', () {
    const secretBits = <String>[
      'ben@example.test',
      'Our secret board',
      '[12.5,40.1]',
      'Ben',
    ];
    final event = SentryEvent(
      message: SentryMessage(
        'Could not save "Our secret board" for ben@example.test',
      ),
      exceptions: <SentryException>[
        SentryException(
          type: 'StateError',
          value: 'stroke [12.5,40.1] by Ben',
          stackTrace: SentryStackTrace(
            frames: <SentryStackFrame>[
              SentryStackFrame(
                function: 'saveStroke',
                absPath: r'C:\Users\Ben\app\lib\board.dart',
              ),
            ],
          ),
        ),
      ],
      breadcrumbs: <Breadcrumb>[Breadcrumb(message: 'typed Our secret board')],
      user: SentryUser(id: 'u1', email: 'ben@example.test', name: 'Ben'),
      tags: <String, String>{'board': 'Our secret board'},
      // ignore: deprecated_member_use
      extra: <String, dynamic>{'points': '[12.5,40.1]'},
      transaction: 'Our secret board',
    );

    final scrubbed = scrubEvent(event);
    final sent = scrubbed.toJson().toString();

    for (final bit in secretBits) {
      expect(
        sent.contains(bit),
        isFalse,
        reason: 'report still contains "$bit": $sent',
      );
    }
    expect(scrubbed.exceptions!.single.type, 'StateError');
    expect(
      scrubbed.exceptions!.single.stackTrace!.frames.single.function,
      'saveStroke',
    );
  });
}
