import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/features/printing/print_preview_dialog.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_devices/pos_devices.dart';

SaleReceiptData _sampleReceipt({String invoiceId = 'INV-001'}) =>
    SaleReceiptData(
      shopName: 'Munshi Kiryana Store',
      shopAddress: 'Main Bazar, Lahore',
      invoiceId: invoiceId,
      dateLabel: '2026-12-31',
      customerName: 'Tariq Traders',
      items: const [
        ReceiptLineItem(
          name: 'Basmati Rice',
          quantityLabel: '2 kg',
          unitPricePaisa: 30000,
          totalPaisa: 60000,
        ),
        ReceiptLineItem(
          name: 'Sugar',
          quantityLabel: '1 kg',
          unitPricePaisa: 16000,
          totalPaisa: 16000,
        ),
      ],
      totalPaisa: 76000,
      paidPaisa: 50000,
      duePaisa: 26000,
      cashTenderPaisa: 50000,
      changePaisa: 0,
    );

UdhaarStatementData _sampleStatement({String customerName = 'Tariq Traders'}) =>
    UdhaarStatementData(
      shopName: 'Munshi Kiryana Store',
      customerName: customerName,
      customerPhone: '0300-1234567',
      asOfLabel: '2026-12-31',
      currentBalancePaisa: 26000,
      entries: const [
        UdhaarStatementEntry(
          dateLabel: '2026-12-31',
          reference: 'INV-001',
          description: 'Grocery sale',
          amountPaisa: 26000,
        ),
      ],
    );

Widget _host(VoidCallback onOpen) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open-preview'),
        onPressed: onOpen,
        child: const Text('Open'),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'showSaleReceipt renders preview, toggles 58mm/80mm without overflow, and closes cleanly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const ValueKey('open-preview'),
                onPressed: () =>
                    PrintPreviewDialog.showSaleReceipt(context, _sampleReceipt()),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-preview')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('print-preview-dialog')), findsOneWidget);
      expect(find.text(S.printPreviewTitle), findsOneWidget);
      expect(find.textContaining('48 cols'), findsOneWidget);
      expect(find.textContaining('Basmati Rice'), findsOneWidget);

      // Toggle to 58mm paper width.
      await tester.tap(find.byKey(const ValueKey('print-paper-58')));
      await tester.pumpAndSettle();
      expect(find.textContaining('32 cols'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Toggle back to 80mm paper width.
      await tester.tap(find.byKey(const ValueKey('print-paper-80')));
      await tester.pumpAndSettle();
      expect(find.textContaining('48 cols'), findsOneWidget);

      // Close action dismisses the dialog cleanly.
      await tester.tap(find.text(S.printClose));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('print-preview-dialog')), findsNothing);
    },
  );

  testWidgets(
    'showUdhaarStatement hides paper toggle and exports sanitized PDF & ESC/POS filenames',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final exportDir = Directory.systemTemp.createTempSync('munshi_print_t25_');
      addTearDown(() {
        if (exportDir.existsSync()) exportDir.deleteSync(recursive: true);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const ValueKey('open-preview'),
                onPressed: () => PrintPreviewDialog.showUdhaarStatement(
                  context,
                  _sampleStatement(customerName: r'../bad\name: *Tariq*?'),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-preview')));
      await tester.pumpAndSettle();

      expect(find.text(S.printStatementTitle), findsOneWidget);
      expect(find.byKey(const ValueKey('print-paper-58')), findsNothing);
      expect(find.byKey(const ValueKey('print-paper-80')), findsNothing);
      expect(find.textContaining('INV-001'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('print-export-dir-input')),
        exportDir.path,
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('print-export-pdf-button')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved ('), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(
          find.byKey(const ValueKey('print-export-escpos-button')),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      final names = exportDir
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toList()
        ..sort();
      expect(names, hasLength(2));
      for (final name in names) {
        expect(name, isNot(contains('..')));
        expect(name, isNot(contains('/')));
        expect(name, isNot(contains(r'\')));
        expect(name, isNot(contains(' ')));
        expect(name, startsWith('udhaar_'));
      }
      expect(names[0], endsWith('.bin'));
      expect(names[1], endsWith('.pdf'));
    },
  );

  testWidgets(
    'showSaleReceipt sanitizes invoiceId with traversal/separators and handles export failure',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = Directory.systemTemp.createTempSync('munshi_print_err_t25_');
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final exportDir = Directory('${root.path}/out');
      final blockerFile = File('${root.path}/not_a_dir')
        ..writeAsStringSync('block');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const ValueKey('open-preview'),
                onPressed: () => PrintPreviewDialog.showSaleReceipt(
                  context,
                  _sampleReceipt(invoiceId: r'../../evil/INV 1\2'),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-preview')));
      await tester.pumpAndSettle();

      // Export into a valid directory -> sanitized filename with no separators or '..'.
      await tester.enterText(
        find.byKey(const ValueKey('print-export-dir-input')),
        exportDir.path,
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('print-export-pdf-button')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      final files = exportDir
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toList();
      expect(files, hasLength(1));
      expect(files.single, startsWith('receipt_'));
      expect(files.single, endsWith('.pdf'));
      expect(files.single, isNot(contains('..')));
      expect(files.single, isNot(contains(' ')));

      // Export into a path blocked by a regular file -> shows error status cleanly.
      await tester.enterText(
        find.byKey(const ValueKey('print-export-dir-input')),
        blockerFile.path,
      );
      await tester.runAsync(() async {
        await tester.tap(
          find.byKey(const ValueKey('print-export-escpos-button')),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(
        find.text('Export failed. Check destination folder permissions.'),
        findsOneWidget,
      );

      await tester.tap(find.text(S.printClose));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('print-preview-dialog')), findsNothing);

      // Keep helper referenced.
      expect(_host(() {}), isA<Widget>());
    },
  );
}
