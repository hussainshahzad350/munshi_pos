import 'dart:convert';
import 'dart:io';

import 'package:pos_devices/pos_devices.dart';
import 'package:test/test.dart';

void main() {
  const sampleReceipt = SaleReceiptData(
    shopName: 'Munshi Kiryana Store',
    shopAddress: 'Main Bazar, Lahore',
    invoiceId: 'SALE-001',
    dateLabel: '2026-12-31 14:30',
    cashierName: 'Owner',
    customerName: 'Tariq Store',
    items: [
      ReceiptLineItem(
        name: 'Basmati Rice Super Kernel 5kg',
        quantityLabel: '2 pc',
        unitPricePaisa: 185000,
        totalPaisa: 370000,
      ),
      ReceiptLineItem(
        name: 'Sugar',
        quantityLabel: '1000 g',
        unitPricePaisa: 16000,
        totalPaisa: 16000,
      ),
    ],
    totalPaisa: 386000,
    paidPaisa: 300000,
    duePaisa: 86000,
    cashTenderPaisa: 300000,
    changePaisa: 0,
  );

  const sampleStatement = UdhaarStatementData(
    shopName: 'Munshi Kiryana Store',
    customerName: 'Tariq Store',
    customerPhone: '0300-1234567',
    asOfLabel: '2026-12-31',
    currentBalancePaisa: 86000,
    entries: [
      UdhaarStatementEntry(
        dateLabel: '2026-12-30',
        reference: 'SALE-001',
        description: 'Credit sale',
        amountPaisa: 100000,
      ),
      UdhaarStatementEntry(
        dateLabel: '2026-12-31',
        reference: 'COL-001',
        description: 'Cash collection',
        amountPaisa: -14000,
      ),
    ],
  );

  test('formats 58mm and 80mm thermal receipts within column limits', () {
    for (final width in ThermalPaperWidth.values) {
      final text = ThermalReceiptFormatter.formatSaleReceipt(
        sampleReceipt,
        width: width,
      );
      final lines = text.split('\n').where((l) => l.isNotEmpty);
      for (final line in lines) {
        expect(
          line.length,
          lessThanOrEqualTo(width.charsPerLine),
          reason: 'Line exceeded ${width.charsPerLine} cols: "$line"',
        );
      }
      expect(text, contains('SALE-001'));
      expect(text, contains('Rs 3,860'));
      expect(text, contains('UDHAAR DUE'));
      expect(text, contains('Rs 860'));
    }
  });

  test('encodes valid ESC/POS bytes with init and partial cut commands', () {
    final bytes = EscPosEncoder.encodeSaleReceipt(
      sampleReceipt,
      width: ThermalPaperWidth.mm58,
      cut: true,
    );
    // ESC @ init
    expect(bytes.sublist(0, 2), equals([0x1B, 0x40]));
    // GS V 66 0 partial cut at end
    expect(
      bytes.sublist(bytes.length - 4),
      equals([0x1D, 0x56, 0x42, 0x00]),
    );
    final decoded = ascii.decode(bytes, allowInvalid: true);
    expect(decoded, contains('Munshi Kiryana Store'));
    expect(decoded, contains('SALE-001'));
  });

  test('renders valid PDF 1.4 receipt and udhaar statement bytes', () {
    final receiptPdf = PdfReceiptRenderer.renderSaleReceipt(
      sampleReceipt,
      width: ThermalPaperWidth.mm80,
    );
    final receiptStr = ascii.decode(receiptPdf);
    expect(receiptStr, startsWith('%PDF-1.4\n'));
    expect(receiptStr, contains('%%EOF'));
    expect(receiptStr, contains('xref'));
    expect(receiptStr, contains('SALE-001'));
    expect(receiptStr, contains('Rs 3,860'));

    final statementPdf = PdfReceiptRenderer.renderUdhaarStatement(
      sampleStatement,
    );
    final statementStr = ascii.decode(statementPdf);
    expect(statementStr, startsWith('%PDF-1.4\n'));
    expect(statementStr, contains('%%EOF'));
    expect(statementStr, contains('UDHAAR STATEMENT'));
    expect(statementStr, contains('Tariq Store'));
    expect(statementStr, contains('Rs 860'));
  });

  test('writes exported bytes atomically without leaving .tmp files', () async {
    final dir = await Directory.systemTemp.createTemp('munshi_pos_devices_');
    try {
      final target = File('${dir.path}/receipt.pdf');
      final pdf = PdfReceiptRenderer.renderSaleReceipt(sampleReceipt);
      final saved = await DeviceExportWriter.writeBytesAtomic(target, pdf);
      expect(saved.existsSync(), isTrue);
      expect(saved.lengthSync(), pdf.length);
      expect(File('${target.path}.tmp').existsSync(), isFalse);
    } finally {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });

  test(
    'T22 58mm thermal receipt does not throw RangeError when right.length == width - 1',
    () {
      final longInvoice = 'I' * 31; // 31 == 32 (58mm width) - 1
      final receipt = SaleReceiptData(
        shopName: 'Munshi Kiryana',
        shopAddress: 'Main Bazar',
        invoiceId: longInvoice,
        dateLabel: '2026-12-31',
        customerName: 'A' * 31,
        items: const [
          ReceiptLineItem(
            name: 'Sugar',
            quantityLabel: '1 kg',
            unitPricePaisa: 16000,
            totalPaisa: 16000,
          ),
        ],
        totalPaisa: 16000,
        paidPaisa: 16000,
        duePaisa: 0,
        changePaisa: 0,
      );
      final formatted = ThermalReceiptFormatter.formatSaleReceipt(
        receipt,
        width: ThermalPaperWidth.mm58,
      );
      expect(formatted, contains(longInvoice));
    },
  );

  test(
    'T22 writeTextAtomic preserves Urdu/UTF-8 text and safely replaces existing file',
    () async {
      final dir = await Directory.systemTemp.createTemp('munshi_utf8_t22_');
      try {
        final target = File('${dir.path}/urdu.txt');
        await DeviceExportWriter.writeTextAtomic(target, 'old content');
        const urduText = 'منشی کریانہ سٹور - طارق ٹریڈرز';
        await DeviceExportWriter.writeTextAtomic(target, urduText);
        final readBack = await target.readAsString(encoding: utf8);
        expect(readBack, urduText);
        expect(File('${target.path}.prev_bak').existsSync(), isFalse);
      } finally {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      }
    },
  );

  test(
    'T24 renders valid multi-page PDF 1.4 for 120+ line A4 statement and long thermal receipt with accurate xref offsets',
    () {
      void verifyXref(List<int> pdfBytes) {
        final pdfStr = ascii.decode(pdfBytes);
        final xrefMatch = RegExp(
          r'xref\n0 (\d+)\n((?:\d{10} \d{5} [fn] \n)+)',
        ).firstMatch(pdfStr);
        expect(xrefMatch, isNotNull, reason: 'Missing xref table');
        final count = int.parse(xrefMatch!.group(1)!);
        final entryLines = xrefMatch.group(2)!.trim().split('\n');
        expect(entryLines, hasLength(count));
        for (var i = 1; i < count; i++) {
          final offset = int.parse(entryLines[i].substring(0, 10));
          final header = ascii.decode(pdfBytes.sublist(offset, offset + 12));
          expect(
            header,
            startsWith('$i 0 obj\n'),
            reason: 'Invalid xref offset for object $i: $header',
          );
        }
      }

      // 120+ line A4 udhaar statement.
      final manyEntries = [
        for (var i = 1; i <= 125; i++)
          UdhaarStatementEntry(
            dateLabel:
                '2026-12-${((i - 1) % 28 + 1).toString().padLeft(2, '0')}',
            reference: 'INV-$i',
            description: 'Invoice #$i item entry',
            amountPaisa: i * 100,
          ),
      ];
      final longStatement = UdhaarStatementData(
        shopName: 'Munshi Kiryana Store',
        customerName: 'Tariq Traders',
        asOfLabel: '2026-12-31',
        currentBalancePaisa: manyEntries.fold<int>(
          0,
          (sum, e) => sum + e.amountPaisa,
        ),
        entries: manyEntries,
      );
      final stmtPdf = PdfReceiptRenderer.renderUdhaarStatement(longStatement);
      final stmtStr = ascii.decode(stmtPdf);
      expect(stmtStr, startsWith('%PDF-1.4\n'));
      expect(stmtStr, contains('%%EOF'));
      final stmtCountMatch = RegExp(r'/Count (\d+)').firstMatch(stmtStr);
      expect(stmtCountMatch, isNotNull);
      final stmtPageCount = int.parse(stmtCountMatch!.group(1)!);
      expect(stmtPageCount, greaterThan(1));
      expect(
        RegExp(r'/Type /Page\b').allMatches(stmtStr).length,
        stmtPageCount,
      );
      expect(stmtStr, contains('Invoice #125'));
      expect(stmtStr, contains('INV-125'));
      verifyXref(stmtPdf);

      // Long thermal receipt (>1400pt strip height).
      final manyItems = [
        for (var i = 1; i <= 150; i++)
          ReceiptLineItem(
            name: 'Item $i',
            quantityLabel: '1 pc',
            unitPricePaisa: 1000,
            totalPaisa: 1000,
          ),
      ];
      final longReceipt = SaleReceiptData(
        shopName: 'Munshi Kiryana Store',
        shopAddress: 'Main Bazar',
        invoiceId: 'INV-LONG-999',
        dateLabel: '2026-12-31',
        customerName: 'Walk-in',
        items: manyItems,
        totalPaisa: 150000,
        paidPaisa: 150000,
        duePaisa: 0,
        changePaisa: 0,
      );
      final rcptPdf = PdfReceiptRenderer.renderSaleReceipt(
        longReceipt,
        width: ThermalPaperWidth.mm80,
      );
      final rcptStr = ascii.decode(rcptPdf);
      final rcptCountMatch = RegExp(r'/Count (\d+)').firstMatch(rcptStr);
      expect(rcptCountMatch, isNotNull);
      final rcptPageCount = int.parse(rcptCountMatch!.group(1)!);
      expect(rcptPageCount, greaterThan(1));
      expect(
        RegExp(r'/Type /Page\b').allMatches(rcptStr).length,
        rcptPageCount,
      );
      expect(rcptStr, contains('Item 150'));
      expect(rcptStr, contains('Thank you'));
      verifyXref(rcptPdf);
    },
  );
}
