// No binary floating point is accepted at business boundaries.
const maxAmount = 1000000000000; // paisa, per persisted amount
const maxQuantity = 1000000000; // pieces, grams or millilitres

int bounded(int value, int maximum) {
  if (value.abs() > maximum) throw RangeError('Supported range exceeded');
  return value;
}

int halfUp(BigInt numerator, BigInt denominator) {
  if (denominator <= BigInt.zero)
    throw ArgumentError('Positive denominator required');
  final rounded =
      (numerator.abs() * BigInt.two + denominator) ~/
      (denominator * BigInt.two);
  final signed = numerator.isNegative ? -rounded : rounded;
  if (signed.abs() > BigInt.from(maxAmount))
    throw RangeError('Amount overflow');
  return signed.toInt();
}

int parseScaled(String input, int decimals, int maximum) {
  if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(input))
    throw FormatException('Invalid number');
  final negative = input.startsWith('-');
  final parts = (negative ? input.substring(1) : input).split('.');
  final fraction = parts.length == 2 ? parts[1] : '';
  if (fraction.length > decimals)
    throw FormatException('Unsupported precision');
  final value =
      BigInt.parse(parts[0]) * BigInt.from(10).pow(decimals) +
      BigInt.parse(
        fraction.padRight(decimals, '0').isEmpty
            ? '0'
            : fraction.padRight(decimals, '0'),
      );
  if (value > BigInt.from(maximum))
    throw RangeError('Supported range exceeded');
  return negative ? -value.toInt() : value.toInt();
}

int money(String input) => parseScaled(input, 2, maxAmount);
int quantity(String input, String unit) => switch (unit) {
  'kg' || 'L' => parseScaled(input, 3, maxQuantity),
  'g' || 'ml' || 'pc' => parseScaled(input, 0, maxQuantity),
  _ => throw ArgumentError('Unsupported unit'),
};

String formatMoney(int paisa) {
  bounded(paisa, maxAmount);
  final absolute = paisa.abs();
  final whole = (absolute ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  final fraction = absolute % 100;
  return '${paisa < 0 ? '-' : ''}$whole${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
}

// Eligible line values are both weights and capacities. Stable input order breaks ties.
List<int> allocate(int total, List<int> eligible) {
  bounded(total, maxAmount);
  if (total < 0 || eligible.any((v) => v < 0 || v > maxAmount))
    throw ArgumentError('Negative or oversized allocation');
  final sum = eligible.fold(BigInt.zero, (a, b) => a + BigInt.from(b));
  if (BigInt.from(total) > sum)
    throw ArgumentError('Discount exceeds capacity');
  if (sum == BigInt.zero) return List.filled(eligible.length, 0);
  final products = eligible
      .map((v) => BigInt.from(v) * BigInt.from(total))
      .toList();
  final shares = products.map((v) => (v ~/ sum).toInt()).toList();
  final order = List.generate(eligible.length, (i) => i)
    ..sort((a, b) {
      final comparison = (products[b] % sum).compareTo(products[a] % sum);
      return comparison == 0 ? a.compareTo(b) : comparison;
    });
  final remaining = total - shares.fold(0, (a, b) => a + b);
  for (var i = 0; i < remaining; i++) {
    shares[order[i]]++;
  }
  return shares;
}

int cumulativeShare(
  int original,
  int totalQuantity,
  int previouslyReturned,
  int returning,
) {
  if (original < 0 ||
      totalQuantity <= 0 ||
      previouslyReturned < 0 ||
      returning <= 0 ||
      previouslyReturned + returning > totalQuantity)
    throw ArgumentError('Return exceeds original');
  int at(int q) => halfUp(
    BigInt.from(original) * BigInt.from(q),
    BigInt.from(totalQuantity),
  );
  return at(previouslyReturned + returning) - at(previouslyReturned);
}

int removalCost(int quantityBefore, int valueBefore, int removing) {
  bounded(quantityBefore, maxQuantity);
  bounded(valueBefore, maxAmount);
  if (quantityBefore <= 0 ||
      valueBefore < 0 ||
      removing <= 0 ||
      removing > quantityBefore) {
    throw ArgumentError('Positive available stock required');
  }
  return removing == quantityBefore
      ? valueBefore
      : halfUp(
          BigInt.from(valueBefore) * BigInt.from(removing),
          BigInt.from(quantityBefore),
        );
}
