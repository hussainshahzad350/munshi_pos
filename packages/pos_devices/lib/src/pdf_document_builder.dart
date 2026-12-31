import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';
import 'thermal_escpos.dart';

/// Zero-dependency PDF 1.4 renderer using built-in Type1 Courier/Helvetica fonts.
/// Generates valid, printable multi-page offline PDF bytes without network or
/// native plugins. (Urdu/non-ASCII font embedding remains deferred to Phase H.)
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

  static List<List<String>> _paginate(List<String> lines, int linesPerPage) {
    final safePerPage = linesPerPage < 1 ? 1 : linesPerPage;
    if (lines.isEmpty) return const [<String>[]];
    final pages = <List<String>>[];
    for (var i = 0; i < lines.length; i += safePerPage) {
      final end = (i + safePerPage < lines.length)
          ? i + safePerPage
          : lines.length;
      pages.add(lines.sublist(i, end));
    }
    return pages;
  }

  static Uint8List _buildMultiPagePdf({
    required double pageWidthPt,
    required double pageHeightPt,
    required List<String> lines,
    String fontName = 'Courier',
    double fontSize = 9.0,
    double leading = 11.5,
    double marginX = 12.0,
    double marginTop = 20.0,
    double marginBottom = 20.0,
  }) {
    final usableHeight = pageHeightPt - marginTop - marginBottom;
    final linesPerPage = (usableHeight / leading).floor().clamp(1, 10000);
    final pages = _paginate(lines, linesPerPage);

    // Object numbering:
    //   1: Catalog
    //   2: Pages
    //   3: Font (/F1)
    //   For each page i in 0..pages.length-1:
    //     pageObjId = 4 + i * 2
    //     contentObjId = 5 + i * 2
    final pageIds = <int>[
      for (var i = 0; i < pages.length; i++) 4 + i * 2,
    ];
    final kidsStr = pageIds.map((id) => '$id 0 R').join(' ');

    final objects = <String>[
      '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
      '2 0 obj\n<< /Type /Pages /Kids [$kidsStr] /Count ${pages.length} >>\nendobj\n',
      '3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /$fontName >>\nendobj\n',
    ];

    for (var i = 0; i < pages.length; i++) {
      final pageObjId = 4 + i * 2;
      final contentObjId = 5 + i * 2;
      final pageLines = pages[i];

      final content = StringBuffer()
        ..writeln('BT')
        ..writeln('/F1 ${fontSize.toStringAsFixed(1)} Tf')
        ..writeln('${leading.toStringAsFixed(1)} TL')
        ..writeln(
          '${marginX.toStringAsFixed(1)} ${(pageHeightPt - marginTop).toStringAsFixed(1)} Td',
        );

      for (var j = 0; j < pageLines.length; j++) {
        final escaped = _escapePdfText(pageLines[j]);
        if (j == 0) {
          content.writeln('($escaped) Tj');
        } else {
          content.writeln('T* ($escaped) Tj');
        }
      }
      content.writeln('ET');

      final streamStr = content.toString();
      final streamBytes = ascii.encode(streamStr);

      objects.add(
        '$pageObjId 0 obj\n<< /Type /Page /Parent 2 0 R '
        '/MediaBox [0 0 ${pageWidthPt.toStringAsFixed(1)} ${pageHeightPt.toStringAsFixed(1)}] '
        '/Resources << /Font << /F1 3 0 R >> >> /Contents $contentObjId 0 R >>\nendobj\n',
      );
      objects.add(
        '$contentObjId 0 obj\n<< /Length ${streamBytes.length} >>\nstream\n${streamStr}endstream\nendobj\n',
      );
    }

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
  /// Automatically paginates onto multiple pages when receipts exceed
  /// the maximum single-page thermal strip height.
  static Uint8List renderSaleReceipt(
    SaleReceiptData data, {
    ThermalPaperWidth width = ThermalPaperWidth.mm80,
  }) {
    final text = ThermalReceiptFormatter.formatSaleReceipt(data, width: width);
    final lines = text.split('\n').where((l) => l.isNotEmpty).toList();
    final fontSize = width == ThermalPaperWidth.mm58 ? 7.0 : 8.0;
    final leading = width == ThermalPaperWidth.mm58 ? 9.5 : 10.5;
    const maxThermalPageHeight = 1400.0;
    final desiredHeight = lines.length * leading + 48.0;
    final pageHeight = desiredHeight.clamp(180.0, maxThermalPageHeight);
    return _buildMultiPagePdf(
      pageWidthPt: width.pdfWidthPt,
      pageHeightPt: pageHeight,
      lines: lines,
      fontSize: fontSize,
      leading: leading,
      marginX: 10.0,
      marginTop: 18.0,
      marginBottom: 18.0,
    );
  }

  /// Renders a printable multi-page A4 PDF customer udhaar statement.
  static Uint8List renderUdhaarStatement(UdhaarStatementData data) {
    final lines = ThermalReceiptFormatter.formatUdhaarStatement(
      data,
      width: ThermalPaperWidth.mm80,
    ).split('\n').where((l) => l.isNotEmpty).toList();
    const a4Width = 595.3;
    const a4Height = 841.9;
    return _buildMultiPagePdf(
      pageWidthPt: a4Width,
      pageHeightPt: a4Height,
      lines: lines,
      fontSize: 10.0,
      leading: 13.5,
      marginX: 40.0,
      marginTop: 48.0,
      marginBottom: 48.0,
    );
  }
}
