import 'package:pos_core/exact.dart';

/// The reviewed supplier document and the identities shown when it was recorded.
class PurchaseSourceCommand {
  final String requestId, supplierId, supplierName, productId, productName;
  final String baseUnit, unit, quantityText, date, reference;
  final int totalCostPaisa;

  PurchaseSourceCommand({
    required this.requestId,
    required this.supplierId,
    required this.supplierName,
    required this.productId,
    required this.productName,
    required this.baseUnit,
    required this.unit,
    required this.quantityText,
    required this.date,
    required String reference,
    required this.totalCostPaisa,
  }) : reference = reference.trim() {
    final parsedDate = DateTime.tryParse(date);
    final unitBase = switch (unit) {
      'kg' => 'g',
      'L' => 'ml',
      _ => unit,
    };
    if (!RegExp(r'^purchase-[a-f0-9]{32}$').hasMatch(requestId) ||
        supplierId.isEmpty ||
        productId.isEmpty ||
        supplierName.isEmpty ||
        productName.isEmpty ||
        !['pc', 'g', 'ml'].contains(baseUnit) ||
        unitBase != baseUnit ||
        quantityBase <= 0 ||
        totalCostPaisa < 0 ||
        totalCostPaisa > maxAmount ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        parsedDate == null ||
        parsedDate.toIso8601String().substring(0, 10) != date ||
        this.reference.isEmpty ||
        this.reference.length > 160 ||
        this.reference.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      throw ArgumentError('Invalid purchase source review');
    }
  }

  int get quantityBase => quantity(quantityText, unit);

  Map<String, Object> get values => {
    'requestId': requestId,
    'supplierId': supplierId,
    'supplierName': supplierName,
    'productId': productId,
    'productName': productName,
    'baseUnit': baseUnit,
    'unit': unit,
    'quantity': quantityText,
    'date': date,
    'reference': reference,
    'totalCostPaisa': totalCostPaisa,
  };

  factory PurchaseSourceCommand.read(Map<String, dynamic> value) =>
      PurchaseSourceCommand(
        requestId: value['requestId'] as String,
        supplierId: value['supplierId'] as String,
        supplierName: value['supplierName'] as String,
        productId: value['productId'] as String,
        productName: value['productName'] as String,
        baseUnit: value['baseUnit'] as String,
        unit: value['unit'] as String,
        quantityText: value['quantity'] as String,
        date: value['date'] as String,
        reference: value['reference'] as String,
        totalCostPaisa: value['totalCostPaisa'] as int,
      );

  List<Object> get financialValues => [
    supplierId,
    productId,
    quantityBase,
    totalCostPaisa,
    values,
  ];
}
