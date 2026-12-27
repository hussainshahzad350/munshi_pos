import 'dart:io';
import '../lib/exact.dart';
import '../lib/saved_price.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

void rejects(void Function() action) {
  try {
    action();
  } on ArgumentError {
    checks++;
    return;
  } on FormatException {
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

void main() {
  equal(SavedPriceRate(25000, 'kg').amountFor(500), 12500);
  equal(SavedPriceRate(26500, 'kg').amountFor(500), 13250);
  equal(SavedPriceRate(26500, 'kg').amountFor(1), 27);
  equal(SavedPriceRate(1, 'kg').amountFor(499), 0);
  equal(SavedPriceRate(1, 'kg').amountFor(500), 1);
  equal(SavedPriceRate(35000, 'pc').amountFor(2), 70000);
  equal(SavedPriceRate(35000, 'L').amountFor(500), 17500);
  equal(SavedPriceRate(25, 'g').amountFor(500), 12500);
  equal(SavedPriceRate(35, 'ml').amountFor(500), 17500);
  for (final unit in ['pc', 'g', 'kg', 'ml', 'L']) {
    final rate = SavedPriceRate(1, unit);
    rate.requireBase(rate.baseUnit);
    checks++;
    rejects(() => rate.requireBase('bag'));
    rejects(() => rate.amountFor(0));
    rejects(() => rate.amountFor(maxQuantity + 1));
  }
  for (final value in [0, -1, maxAmount + 1])
    rejects(() => SavedPriceRate(value, 'pc'));
  rejects(() => SavedPriceRate(100, 'bag'));
  rejects(() => SavedPriceRate(maxAmount, 'pc').amountFor(2));
  equal(formatMoney(26500), '265');
  equal(formatMoney(26550), '265.50');
  equal(money('265.50'), 26550);
  rejects(() => money('265.501'));
  stdout.writeln(
    'PASS: $checks saved-price exact arithmetic assertions; no persisted posting claimed.',
  );
}
