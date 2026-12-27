import 'dart:convert';
import 'dart:io';
import '../lib/exact.dart';

var checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (jsonEncode(actual) != jsonEncode(expected))
    throw StateError('$actual != $expected');
}

void rejects(void Function() operation) {
  checks++;
  try {
    operation();
  } on ArgumentError {
    return;
  } on FormatException {
    return;
  }
  throw StateError('Expected rejection');
}

void main() {
  final f =
      jsonDecode(
            File(
              '../../Munshi_Codex_Handoff/fixtures/reference_cases.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  equal(formatMoney(125000), '1,250');
  equal(formatMoney(125050), '1,250.50');
  equal(formatMoney(-51), '-0.51');
  equal(money('1250.51'), 125051);
  equal(quantity('0.001', 'kg'), 1);
  equal(quantity('2', 'pc'), 2);
  rejects(() => quantity('1.5', 'pc'));
  rejects(() => quantity('0.0001', 'kg'));
  rejects(() => money('12.005'));
  rejects(() => money('10000000000.01'));
  equal(money('10000000000'), maxAmount);
  equal(halfUp(BigInt.from(-5), BigInt.two), -3);
  equal(halfUp(BigInt.from(5), BigInt.two), 3);
  rejects(() => halfUp(BigInt.from(maxAmount) * BigInt.two, BigInt.one));
  equal(allocate(2, [1, 1, 1, 1]), [1, 1, 0, 0]);
  equal(allocate(0, [0, 0]), [0, 0]);
  equal(allocate(2, [0, 2]), [0, 2]);
  rejects(() => allocate(3, [1, 1]));
  rejects(() => allocate(-1, [1]));
  for (var a = 0; a < 10; a++) {
    for (var b = 0; b < 10; b++) {
      for (var c = 0; c < 10; c++) {
        for (var total = 0; total <= a + b + c; total++) {
          final weights = [a, b, c];
          final result = allocate(total, weights);
          equal(result.reduce((a, b) => a + b), total);
          for (var i = 0; i < 3; i++) {
            equal(result[i] >= 0 && result[i] <= weights[i], true);
          }
          equal(allocate(total, weights), result);
        }
      }
    }
  }
  equal(allocate(maxAmount, [maxAmount, maxAmount]), [
    maxAmount ~/ 2,
    maxAmount ~/ 2,
  ]);
  equal(
    [for (var i = 0; i < 3; i++) cumulativeShare(100, 3, i, 1)],
    [33, 34, 33],
  );
  rejects(() => cumulativeShare(100, 3, 2, 2));
  final wa = f['weighted_average'];
  final qty = (wa['qty_g'] as List).cast<int>().reduce((a, b) => a + b);
  final value = (wa['values_paisa'] as List).cast<int>().reduce(
    (a, b) => a + b,
  );
  equal(qty, wa['expected_qty_g']);
  equal(value, wa['expected_value_paisa']);
  equal(removalCost(qty, value, 1000), wa['expected_rate_paisa_per_kg']);
  equal(
    removalCost(1, 15000, 1),
    f['supplier_return_variance']['expected_removed_value_paisa'],
  );
  // Shop-day valuation checkpoints execute production primitives, independent expected JSON.
  final day =
      jsonDecode(
            File(
              '../../Munshi_Codex_Handoff/fixtures/shop_day.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final startingState = day['starting_state'] as Map<String, dynamic>;
  var q = startingState['stock_qty_g'] as int;
  var v = startingState['stock_value_paisa'] as int;
  var originalCost = 0;
  var originalQty = 0;
  for (final rawEvent in day['events'] as List<dynamic>) {
    final event = rawEvent as Map<String, dynamic>;
    switch (event['type']) {
      case 'receipt':
        q += event['qty_g'] as int;
        v += event['cost_paisa'] as int;
      case 'sale':
        originalQty = event['qty_g'] as int;
        originalCost = removalCost(q, v, originalQty);
        equal(originalCost, event['expected_cogs_paisa']);
        q -= originalQty;
        v -= originalCost;
      case 'sale_return':
        final restored = cumulativeShare(
          originalCost,
          originalQty,
          0,
          event['qty_g'] as int,
        );
        equal(restored, event['original_cogs_paisa']);
        q += event['qty_g'] as int;
        v += restored;
      case 'stock_loss':
        final cost = removalCost(q, v, event['qty_g'] as int);
        equal(cost, event['expected_loss_paisa']);
        q -= event['qty_g'] as int;
        v -= cost;
    }
    final expected = event['expected'] as Map<String, dynamic>;
    equal(q, expected['stock_qty_g']);
    equal(v, expected['stock_value_paisa']);
  }
  stdout.writeln(
    'PASS $checks domain assertions; stock checkpoints only, not full shop-day postings',
  );
}
