import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/features/shell/barcode_shortcuts.dart';

void main() {
  test('BarcodeWedgeBuffer captures rapid Enter-terminated barcode bursts', () {
    var clock = 1000;
    final buffer = BarcodeWedgeBuffer(
      maxInterKeyMs: 50,
      minLength: 4,
      nowMs: () => clock,
    );

    KeyDownEvent charKey(LogicalKeyboardKey key, String char) => KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyA,
      logicalKey: key,
      character: char,
      timeStamp: Duration(milliseconds: clock),
    );

    for (final digit in ['8', '9', '0', '1', '2', '3']) {
      expect(
        buffer.handleKeyEvent(charKey(LogicalKeyboardKey.digit1, digit)),
        isNull,
      );
      clock += 15;
    }

    final scanned = buffer.handleKeyEvent(
      KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.enter,
        logicalKey: LogicalKeyboardKey.enter,
        timeStamp: Duration(milliseconds: clock),
      ),
    );
    expect(scanned, '890123');
  });

  test('BarcodeWedgeBuffer rejects slow human typing', () {
    var clock = 1000;
    final buffer = BarcodeWedgeBuffer(
      maxInterKeyMs: 50,
      minLength: 4,
      nowMs: () => clock,
    );

    for (final digit in ['1', '2', '3', '4']) {
      expect(
        buffer.handleKeyEvent(
          KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.keyA,
            logicalKey: LogicalKeyboardKey.digit1,
            character: digit,
            timeStamp: Duration(milliseconds: clock),
          ),
        ),
        isNull,
      );
      clock += 120;
    }

    final result = buffer.handleKeyEvent(
      KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.enter,
        logicalKey: LogicalKeyboardKey.enter,
        timeStamp: Duration(milliseconds: clock),
      ),
    );
    expect(result, isNull);
  });

  testWidgets(
    'DesktopShortcutHost routes F-keys and preserves normal TextField typing',
    (tester) async {
      final calls = <String>[];
      final scanFocus = FocusNode();
      final textController = TextEditingController();
      addTearDown(scanFocus.dispose);
      addTearDown(textController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopShortcutHost(
              functionKeyActions: {
                LogicalKeyboardKey.f2: () {
                  calls.add('f2');
                  scanFocus.requestFocus();
                },
                LogicalKeyboardKey.f8: () => calls.add('f8'),
              },
              onFocusScan: () {
                calls.add('focus_scan');
                scanFocus.requestFocus();
              },
              onBarcodeScanned: (code) => calls.add('scan:$code'),
              child: Column(
                children: [
                  TextField(
                    key: const ValueKey('scan-field'),
                    focusNode: scanFocus,
                  ),
                  TextField(
                    key: const ValueKey('notes-field'),
                    controller: textController,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // F2 routes focus straight to the barcode scan field.
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await tester.pumpAndSettle();
      expect(calls, contains('f2'));
      expect(scanFocus.hasFocus, isTrue);

      // Typing in a regular TextField works normally and does not trigger scan.
      await tester.tap(find.byKey(const ValueKey('notes-field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('notes-field')),
        'hello world',
      );
      expect(textController.text, 'hello world');
      expect(calls.where((c) => c.startsWith('scan:')), isEmpty);

      // T22 (P1-12): F1-F9 navigation shortcuts must NOT fire while editing text.
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'f8'), isEmpty);

      // Once focus leaves editable text back to the host, F8 navigates normally.
      FocusManager.instance.primaryFocus?.unfocus();
      final hostCtx = tester.element(find.byType(Column));
      Focus.of(hostCtx).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(calls, contains('f8'));
    },
  );
}
