/// Supported thermal receipt printer paper widths.
enum ThermalPaperWidth {
  mm58(32, 164.4),
  mm80(48, 226.8);

  /// Standard monospaced character columns per line.
  final int charsPerLine;

  /// Approximate PDF page width in points (72 pt/in).
  final double pdfWidthPt;

  const ThermalPaperWidth(this.charsPerLine, this.pdfWidthPt);
}

/// Formats integer paisa into human-readable Pakistani Rupee display text.
String formatPaisaRs(int paisa) {
  final negative = paisa < 0;
  final abs = paisa.abs();
  final rupees = abs ~/ 100;
  final frac = abs % 100;
  final raw = rupees.toString();
  final buf = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final fromEnd = raw.length - i;
    if (i > 0 && fromEnd % 3 == 0) buf.write(',');
    buf.write(raw[i]);
  }
  final sign = negative ? '-' : '';
  if (frac == 0) return '${sign}Rs $buf';
  return '${sign}Rs $buf.${frac.toString().padLeft(2, '0')}';
}

/// Single line item on a thermal or PDF sale receipt.
class ReceiptLineItem {
  final String name;
  final String quantityLabel;
  final int unitPricePaisa;
  final int totalPaisa;

  const ReceiptLineItem({
    required this.name,
    required this.quantityLabel,
    required this.unitPricePaisa,
    required this.totalPaisa,
  });
}

/// Data payload for rendering a sale receipt (thermal text, ESC/POS, or PDF).
class SaleReceiptData {
  final String shopName;
  final String shopAddress;
  final String invoiceId;
  final String dateLabel;
  final String cashierName;
  final String customerName;
  final List<ReceiptLineItem> items;
  final int totalPaisa;
  final int paidPaisa;
  final int duePaisa;
  final int? cashTenderPaisa;
  final int? changePaisa;
  final String footerNote;

  const SaleReceiptData({
    required this.shopName,
    this.shopAddress = '',
    required this.invoiceId,
    required this.dateLabel,
    this.cashierName = 'Owner',
    this.customerName = 'Walk-in Customer',
    required this.items,
    required this.totalPaisa,
    required this.paidPaisa,
    required this.duePaisa,
    this.cashTenderPaisa,
    this.changePaisa,
    this.footerNote = 'Thank you for shopping with us!',
  });
}

/// Single ledger row on a customer udhaar statement.
class UdhaarStatementEntry {
  final String dateLabel;
  final String reference;
  final String description;
  final int amountPaisa;

  const UdhaarStatementEntry({
    required this.dateLabel,
    required this.reference,
    required this.description,
    required this.amountPaisa,
  });
}

/// Data payload for rendering a printable customer udhaar statement.
class UdhaarStatementData {
  final String shopName;
  final String customerName;
  final String customerPhone;
  final String asOfLabel;
  final int currentBalancePaisa;
  final int openRefundPaisa;
  final List<UdhaarStatementEntry> entries;

  const UdhaarStatementData({
    required this.shopName,
    required this.customerName,
    this.customerPhone = '',
    required this.asOfLabel,
    required this.currentBalancePaisa,
    this.openRefundPaisa = 0,
    required this.entries,
  });
}
