import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pos_devices/pos_devices.dart';

import '../../strings.dart';

/// Shared preview & offline export dialog for thermal receipts (58mm/80mm),
/// ESC/POS binary payloads, and printable PDF 1.4 documents.
class PrintPreviewDialog extends StatefulWidget {
  final String title;
  final String defaultFileStem;
  final String Function(ThermalPaperWidth width) buildPreviewText;
  final Uint8List Function(ThermalPaperWidth width) buildEscPosBytes;
  final Uint8List Function(ThermalPaperWidth width) buildPdfBytes;
  final bool showPaperToggle;

  const PrintPreviewDialog({
    super.key,
    required this.title,
    required this.defaultFileStem,
    required this.buildPreviewText,
    required this.buildEscPosBytes,
    required this.buildPdfBytes,
    this.showPaperToggle = true,
  });

  static Future<void> showSaleReceipt(
    BuildContext context,
    SaleReceiptData receipt,
  ) => showDialog<void>(
    context: context,
    builder: (_) => PrintPreviewDialog(
      title: S.printPreviewTitle,
      defaultFileStem:
          'receipt_${receipt.invoiceId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}',
      buildPreviewText: (w) =>
          ThermalReceiptFormatter.formatSaleReceipt(receipt, width: w),
      buildEscPosBytes: (w) =>
          EscPosEncoder.encodeSaleReceipt(receipt, width: w),
      buildPdfBytes: (w) =>
          PdfReceiptRenderer.renderSaleReceipt(receipt, width: w),
    ),
  );

  static Future<void> showUdhaarStatement(
    BuildContext context,
    UdhaarStatementData statement,
  ) => showDialog<void>(
    context: context,
    builder: (_) => PrintPreviewDialog(
      title: S.printStatementTitle,
      defaultFileStem:
          'udhaar_${statement.customerName.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}',
      showPaperToggle: false,
      buildPreviewText: (w) =>
          ThermalReceiptFormatter.formatUdhaarStatement(statement, width: w),
      buildEscPosBytes: (w) =>
          EscPosEncoder.encodeUdhaarStatement(statement, width: w),
      buildPdfBytes: (_) => PdfReceiptRenderer.renderUdhaarStatement(statement),
    ),
  );

  @override
  State<PrintPreviewDialog> createState() => _PrintPreviewDialogState();
}

class _PrintPreviewDialogState extends State<PrintPreviewDialog> {
  ThermalPaperWidth _width = ThermalPaperWidth.mm80;
  final _dirController = TextEditingController();
  String? _status;
  bool _isError = false;

  @override
  void dispose() {
    _dirController.dispose();
    super.dispose();
  }

  Future<void> _export(String ext, Uint8List bytes) async {
    final rawDir = _dirController.text.trim();
    final targetDir = rawDir.isEmpty
        ? '${Directory.systemTemp.path}${Platform.pathSeparator}munshi_exports'
        : rawDir;
    try {
      final file = File(
        '$targetDir${Platform.pathSeparator}${widget.defaultFileStem}.$ext',
      );
      await DeviceExportWriter.writeBytesAtomic(file, bytes);
      if (mounted) {
        setState(() {
          _isError = false;
          _status = 'Saved (${bytes.length} bytes): ${file.path}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _status = 'Export failed. Check destination folder permissions.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final previewText = widget.buildPreviewText(_width);
    final escPosLength = widget.buildEscPosBytes(_width).length;

    return AlertDialog(
      key: const ValueKey('print-preview-dialog'),
      title: Text(widget.title),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showPaperToggle)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      key: const ValueKey('print-paper-58'),
                      label: const Text(S.printPaper58),
                      selected: _width == ThermalPaperWidth.mm58,
                      onSelected: (_) =>
                          setState(() => _width = ThermalPaperWidth.mm58),
                    ),
                    ChoiceChip(
                      key: const ValueKey('print-paper-80'),
                      label: const Text(S.printPaper80),
                      selected: _width == ThermalPaperWidth.mm80,
                      onSelected: (_) =>
                          setState(() => _width = ThermalPaperWidth.mm80),
                    ),
                  ],
                ),
              ),
            Flexible(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border.all(color: scheme.outline),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    previewText,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'ESC/POS payload ready: $escPosLength bytes (${_width.charsPerLine} cols)',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('print-export-dir-input'),
              controller: _dirController,
              decoration: const InputDecoration(
                labelText: 'Export folder (optional)',
                hintText: 'Leave blank to use temporary exports folder',
              ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 8),
              Text(
                _status!,
                style: TextStyle(
                  fontSize: 12,
                  color: _isError ? scheme.error : const Color(0xFF0F5C4D),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(S.printClose),
        ),
        OutlinedButton.icon(
          key: const ValueKey('print-export-escpos-button'),
          onPressed: () => _export('bin', widget.buildEscPosBytes(_width)),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text(S.printExportEscPos),
        ),
        FilledButton.icon(
          key: const ValueKey('print-export-pdf-button'),
          onPressed: () => _export('pdf', widget.buildPdfBytes(_width)),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: const Text(S.printExportPdf),
        ),
      ],
    );
  }
}
