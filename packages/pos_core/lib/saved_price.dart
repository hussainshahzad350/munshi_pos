import 'exact.dart';

/// Keep the entered unit/rate intact; never round a per-kg price into per-gram
/// paisa before calculating an actual supported quantity.
class SavedPriceRate {
  final int ratePaisa;
  final String unit;
  SavedPriceRate(this.ratePaisa, this.unit) {
    if (ratePaisa <= 0 ||
        ratePaisa > maxAmount ||
        !['pc', 'g', 'kg', 'ml', 'L'].contains(unit)) {
      throw ArgumentError('Positive supported saved price required');
    }
  }
  int get basePerUnit => ['kg', 'L'].contains(unit) ? 1000 : 1;
  String get baseUnit => switch (unit) {
    'kg' => 'g',
    'L' => 'ml',
    _ => unit,
  };
  void requireBase(String productBaseUnit) {
    if (baseUnit != productBaseUnit)
      throw ArgumentError('Price unit does not match product measurement');
  }

  int amountFor(int quantityBase) {
    if (quantityBase <= 0 || quantityBase > maxQuantity)
      throw ArgumentError('Positive supported quantity required');
    return halfUp(
      BigInt.from(quantityBase) * BigInt.from(ratePaisa),
      BigInt.from(basePerUnit),
    );
  }
}
