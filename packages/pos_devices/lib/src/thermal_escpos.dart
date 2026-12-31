import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';

/// Formats sale receipts and udhaar statements as fixed-width plain text for
/// 58mm (32 col) or 80mm (48 col) thermal printers.
class ThermalReceiptFormatter {
  static String _center(String text, int width) {
    final clean = text.trim();
    if (clean.length >= width) return clean.substring(0, width);
    final pad = (width - clean.length) ~/ 2;
    return '${' ' * pad}$clean';
  }

  static String _pair(String left, String right, int width) {
    final space = width - left.length - right.length;
    if (space >= 1) return '$left${' ' * space}$right';
    final maxLeft = width - right.length - 1;
    if (maxLeft <= 0) {
      return right.length <= width ? right : right.substring(0, width);
    }
    return '${left.substring(0, maxLeft)} $right';
  }

  static List<String> _wrap(String text, int width) {
    final words = text.trim().split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';
    for (final word in words) {
      if (word.isEmpty) continue;
      if (current.isEmpty) {
        current = word.length <= width ? word : word.substring(0, width);
      } else if (current.length + 1 + word.length <= width) {
        current = '$current $word';
      } else {
        lines.add(current);
        current = word.length <= width ? word : word.substring(0, width);
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines.isEmpty ? [''] : lines;
  }

  static String formatSaleReceipt(
    SaleReceiptData data, {
    ThermalPaperWidth width = ThermalPaperWidth.mm80,
  }) {
    final w = width.charsPerLine;
    final sep = '-' * w;
    final out = StringBuffer();

    out.writeln(_center(data.shopName, w));
    if (data.shopAddress.trim().isNotEmpty) {
      for (final line in _wrap(data.shopAddress, w)) {
        out.writeln(_center(line, w));
      }
    }
    out.writeln(sep);
    out.writeln(_pair('Invoice:', data.invoiceId, w));
    out.writeln(_pair('Date:', data.dateLabel, w));
    out.writeln(_pair('Customer:', data.customerName, w));
    out.writeln(_pair('Cashier:', data.cashierName, w));
    out.writeln(sep);

    if (data.items.isEmpty) {
      out.writeln('No items listed.');
    } else {
      for (final item in data.items) {
        for (final line in _wrap(item.name, w)) {
          out.writeln(line);
        }
        final detail = '  ${item.quantityLabel} x ${formatPaisaRs(item.unitPricePaisa)}';
        out.writeln(_pair(detail, formatPaisaRs(item.totalPaisa), w));
      }
    }

    out.writeln(sep);
    out.writeln(_pair('TOTAL', formatPaisaRs(data.totalPaisa), w));
    out.writeln(_pair('PAID', formatPaisaRs(data.paidPaisa), w));
    if (data.duePaisa > 0) {
      out.writeln(_pair('UDHAAR DUE', formatPaisaRs(data.duePaisa), w));
    }
    if (data.cashTenderPaisa != null) {
      out.writeln(_pair('TENDERED', formatPaisaRs(data.cashTenderPaisa!), w));
    }
    if (data.changePaisa != null && data.changePaisa! > 0) {
      out.writeln(_pair('CHANGE', formatPaisaRs(data.changePaisa!), w));
    }
    out.writeln(sep);
    if (data.footerNote.trim().isNotEmpty) {
      for (final line in _wrap(data.footerNote, w)) {
        out.writeln(_center(line, w));
      }
    }
    return out.toString();
  }

  static String formatUdhaarStatement(
    UdhaarStatementData data, {
    ThermalPaperWidth width = ThermalPaperWidth.mm80,
  }) {
    final w = width.charsPerLine;
    final sep = '-' * w;
    final out = StringBuffer();

    out.writeln(_center(data.shopName, w));
    out.writeln(_center('UDHAAR STATEMENT', w));
    out.writeln(sep);
    out.writeln(_pair('Customer:', data.customerName, w));
    if (data.customerPhone.trim().isNotEmpty) {
      out.writeln(_pair('Phone:', data.customerPhone, w));
    }
    out.writeln(_pair('As of:', data.asOfLabel, w));
    out.writeln(sep);
    out.writeln(
      _pair('CURRENT BALANCE', formatPaisaRs(data.currentBalancePaisa), w),
    );
    if (data.openRefundPaisa > 0) {
      out.writeln(
        _pair('OPEN REFUND', formatPaisaRs(data.openRefundPaisa), w),
      );
    }
    out.writeln(sep);
    if (data.entries.isEmpty) {
      out.writeln('No ledger entries.');
    } else {
      for (final e in data.entries) {
        out.writeln(
          _pair(
            '${e.dateLabel} ${e.reference}',
            formatPaisaRs(e.amountPaisa),
            w,
          ),
        );
        if (e.description.trim().isNotEmpty) {
          for (final line in _wrap('  ${e.description}', w)) {
            out.writeln(line);
          }
        }
      }
    }
    out.writeln(sep);
    return out.toString();
  }
}

/// Encodes thermal receipt text into standard ESC/POS command bytes.
class EscPosEncoder {
  static const List<int> _cmdInit = [0x1B, 0x40]; // ESC @
  static const List<int> _cmdAlignLeft = [0x1B, 0x61, 0x00]; // ESC a 0
  static const List<int> _cmdAlignCenter = [0x1B, 0x61, 0x01]; // ESC a 1
  static const List<int> _cmdBoldOn = [0x1B, 0x45, 0x01]; // ESC E 1
  static const List<int> _cmdBoldOff = [0x1B, 0x45, 0x00]; // ESC E 0
  static const List<int> _cmdPartialCut = [0x1D, 0x56, 0x42, 0x00]; // GS V 66 0

  static Uint8List _asciiLine(String text) {
    final safe = text
        .replaceAll('\r', '')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '?');
    return Uint8List.fromList([...ascii.encode(safe), 0x0A]);
  }

  /// Generates an ESC/POS byte stream for a thermal sale receipt.
  static Uint8List encodeSaleReceipt(
    SaleReceiptData data, {
    ThermalPaperWidth width = ThermalPaperWidth.mm80,
    bool cut = true,
  }) {
    final builder = BytesBuilder(copy: false);
    builder.add(_cmdInit);
    builder.add(_cmdAlignCenter);
    builder.add(_cmdBoldOn);
    builder.add(_asciiLine(data.shopName));
    builder.add(_cmdBoldOff);
    builder.add(_cmdAlignLeft);

    final body = ThermalReceiptFormatter.formatSaleReceipt(
      data,
      width: width,
    );
    final lines = body.split('\n');
    // Skip first line since shopName was already emitted centered + bold.
    for (var i = 1; i < lines.length; i++) {
      if (i == lines.length - 1 && lines[i].isEmpty) continue;
      builder.add(_asciiLine(lines[i]));
    }
    builder.add(const [0x0A, 0x0A]);
    if (cut) builder.add(_cmdPartialCut);
    return builder.toBytes();
  }

  /// Generates an ESC/POS byte stream for a thermal customer udhaar statement.
  static Uint8List encodeUdhaarStatement(
    UdhaarStatementData data, {
    ThermalPaperWidth width = ThermalPaperWidth.mm80,
    bool cut = true,
  }) {
    final builder = BytesBuilder(copy: false);
    builder.add(_cmdInit);
    builder.add(_cmdAlignCenter);
    builder.add(_cmdBoldOn);
    builder.add(_asciiLine(data.shopName));
    builder.add(_cmdBoldOff);
    builder.add(_cmdAlignLeft);

    final body = ThermalReceiptFormatter.formatUdhaarStatement(
      data,
      width: width,
    );
    final lines = body.split('\n');
    for (var i = 1; i < lines.length; i++) {
      if (i == lines.length - 1 && lines[i].isEmpty) continue;
      builder.add(_asciiLine(lines[i]));
    }
    builder.add(const [0x0A, 0x0A]);
    if (cut) builder.add(_cmdPartialCut);
    return builder.toBytes();
  }
}
