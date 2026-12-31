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
}
