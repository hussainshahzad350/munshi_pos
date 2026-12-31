import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';
import 'thermal_escpos.dart';

/// Zero-dependency PDF 1.4 renderer using built-in Type1 Courier/Helvetica fonts.
/// Generates valid, printable offline PDF bytes without network or native plugins.
class PdfReceiptRenderer {
  static String _escapePdfText(String input) {
    final sanitized = input
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '?');
    return sanitized
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)');
  }

  static Uint8List _buildSinglePagePdf({
    required double pageWidthPt,
    required double pageHeightPt,
    required List<String> lines,
    String fontName = 'Courier',
    double fontSize = 9.0,
    double leading = 11.5,
    double marginX = 12.0,
    double marginTop = 20.0,
  }) {
    final content = StringBuffer()
      ..writeln('BT')
      ..writeln('/F1 ${fontSize.toStringAsFixed(1)} Tf')
      ..writeln('${leading.toStringAsFixed(1)} TL')
      ..writeln(
        '${marginX.toStringAsFixed(1)} ${(pageHeightPt - marginTop).toStringAsFixed(1)} Td',
      );

    for (var i = 0; i < lines.length; i++) {
      final escaped = _escapePdfText(lines[i]);
      if (i == 0) {
        content.writeln('($escaped) Tj');
      } else {
        content.writeln('T* ($escaped) Tj');
      }
    }
    content.writeln('ET');

    final streamStr = content.toString();
    final streamBytes = ascii.encode(streamStr);

    final objects = <String>[
      '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
      '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
      '3 0 obj\n<< /Type /Page /Parent 2 0 R '
          '/MediaBox [0 0 ${pageWidthPt.toStringAsFixed(1)} ${pageHeightPt.toStringAsFixed(1)}] '
          '/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>\nendobj\n',
      '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /$fontName >>\nendobj\n',
      '5 0 obj\n<< /Length ${streamBytes.length} >>\nstream\n${streamStr}endstream\nendobj\n',
    ];

    final out = BytesBuilder(copy: false);
    out.add(ascii.encode('%PDF-1.4\n'));
    final offsets = <int>[0];
    for (final obj in objects) {
      offsets.add(out.length);
      out.add(ascii.encode(obj));
    }
    final xrefOffset = out.length;
    out.add(ascii.encode('xref\n0 ${objects.length + 1}\n'));
    out.add(ascii.encode('0000000000 65535 f \n'));
    for (var i = 1; i < offsets.length; i++) {
      out.add(
        ascii.encode('${offsets[i].toString().padLeft(10, '0')} 00000 n \n'),
      );
    }
    out.add(
      ascii.encode(
        'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
        'startxref\n$xrefOffset\n%%EOF\n',
      ),
    );
    return out.toBytes();
  }

  /// Renders a printable PDF receipt sized for 58mm or 80mm thermal paper.
  static Uint8List renderSaleReceipt(
    SaleReceiptData data, {
    ThermalPaperWidth width = ThermalPaperWidth.mm80,
  }) {
    final text = ThermalReceiptFormatter.formatSaleReceipt(data, width: width);
    final lines = text.split('\n').where((l) => l.isNotEmpty).toList();
    final fontSize = width == ThermalPaperWidth.mm58 ? 7.0 : 8.0;
    final leading = width == ThermalPaperWidth.mm58 ? 9.5 : 10.5;
    final height = (lines.length * leading + 48.0).clamp(180.0, 2000.0);
    return _buildSinglePagePdf(
      pageWidthPt: width.pdfWidthPt,
      pageHeightPt: height,
      lines: lines,
      fontSize: fontSize,
      leading: leading,
      marginX: 10.0,
      marginTop: 18.0,
    );
  }

  /// Renders a printable A4 PDF customer udhaar statement.
  static Uint8List renderUdhaarStatement(UdhaarStatementData data) {
    final lines = ThermalReceiptFormatter.formatUdhaarStatement(
      data,
      width: ThermalPaperWidth.mm80,
    ).split('\n').where((l) => l.isNotEmpty).toList();
    const a4Width = 595.3;
    const a4Height = 841.9;
    return _buildSinglePagePdf(
      pageWidthPt: a4Width,
      pageHeightPt: a4Height,
      lines: lines,
      fontSize: 10.0,
      leading: 13.5,
      marginX: 40.0,
      marginTop: 48.0,
    );
  }
}
