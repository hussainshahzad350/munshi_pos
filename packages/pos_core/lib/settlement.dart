import 'exact.dart';

/// A receipt or credit applies to current running dues, never to invoices.
({int applied, int refundDue, int remainingDues}) settleDues(
  int dues,
  int value,
) {
  bounded(dues, maxAmount);
  bounded(value, maxAmount);
  if (dues < 0 || value < 0)
    throw ArgumentError('Nonnegative dues/value required');
  final applied = value < dues ? value : dues;
  return (
    applied: applied,
    refundDue: value - applied,
    remainingDues: dues - applied,
  );
}

({int retained, int applied, int refundDue, int remainingDues}) cashReceipt(
  int dues,
  int tender,
  int actualChange,
) {
  bounded(tender, maxAmount);
  bounded(actualChange, maxAmount);
  if (actualChange < 0 || tender < actualChange)
    throw ArgumentError('Invalid actual change');
  final retained = tender - actualChange;
  final result = settleDues(dues, retained);
  return (
    retained: retained,
    applied: result.applied,
    refundDue: result.refundDue,
    remainingDues: result.remainingDues,
  );
}

({int sourceDelta, int destinationDelta, int paidExpense}) completedTransfer(
  int amount,
  int fee,
) {
  bounded(amount, maxAmount);
  bounded(fee, maxAmount);
  if (amount <= 0 || fee < 0) throw ArgumentError('Invalid transfer');
  return (
    sourceDelta: bounded(-amount - fee, maxAmount),
    destinationDelta: amount,
    paidExpense: fee,
  );
}

({int removedCost, int varianceLoss}) supplierReturn(
  int availableQuantity,
  int inventoryValue,
  int returning,
  int agreedCredit,
) {
  bounded(agreedCredit, maxAmount);
  if (agreedCredit < 0) throw ArgumentError('Negative credit');
  final removed = removalCost(availableQuantity, inventoryValue, returning);
  return (
    removedCost: removed,
    varianceLoss: bounded(removed - agreedCredit, maxAmount),
  );
}

int recordedOperatingResult({
  required int netSales,
  required int netCogs,
  required int stockLoss,
  required int paidExpenses,
  required int waivers,
  required int cashVariance,
  required int settlementLoss,
}) {
  for (final v in [
    netSales,
    netCogs,
    stockLoss,
    paidExpenses,
    waivers,
    cashVariance,
    settlementLoss,
  ]) {
    bounded(v, maxAmount);
  }
  return bounded(
    netSales -
        netCogs -
        stockLoss -
        paidExpenses -
        waivers +
        cashVariance -
        settlementLoss,
    maxAmount,
  );
}

/// E-03: reviewed allocation is explicit. No silent freight destination.
/// Payee/account/evidence/Manager authority must be captured by the posting layer.
void validateReviewedFreight({
  required int paid,
  required int inventory,
  required int recoverableClaim,
  required int agreedLoss,
}) {
  final parts = [paid, inventory, recoverableClaim, agreedLoss];
  for (final part in parts) {
    bounded(part, maxAmount);
    if (part < 0) throw ArgumentError('Negative freight');
  }
  if (BigInt.from(inventory) +
          BigInt.from(recoverableClaim) +
          BigInt.from(agreedLoss) !=
      BigInt.from(paid)) {
    throw ArgumentError('Freight allocation must conserve actual payment');
  }
}

/// E-02: one oldest deficit fragment matched to newly accepted quantity.
/// A caller persists each fragment and settlement as new dated history.
({int matchedQuantity, int settlementCost, int remainingDeficit})
settleDeficit({
  required int deficitQuantity,
  required int provisionalValue,
  required int alreadyMatched,
  required int receiptQuantity,
  required int receiptValue,
  int receiptAlreadyMatched = 0,
}) {
  if (deficitQuantity <= 0 ||
      alreadyMatched < 0 ||
      alreadyMatched >= deficitQuantity ||
      receiptQuantity <= 0 ||
      receiptAlreadyMatched < 0 ||
      receiptAlreadyMatched >= receiptQuantity ||
      provisionalValue < 0 ||
      receiptValue < 0)
    throw ArgumentError('Invalid deficit match');
  bounded(deficitQuantity, maxQuantity);
  bounded(receiptQuantity, maxQuantity);
  bounded(provisionalValue, maxAmount);
  bounded(receiptValue, maxAmount);
  final remaining = deficitQuantity - alreadyMatched;
  final receiptAvailable = receiptQuantity - receiptAlreadyMatched;
  final matched = receiptAvailable < remaining ? receiptAvailable : remaining;
  final actualCost = cumulativeShare(
    receiptValue,
    receiptQuantity,
    receiptAlreadyMatched,
    matched,
  );
  final provisionalCost = cumulativeShare(
    provisionalValue,
    deficitQuantity,
    alreadyMatched,
    matched,
  );
  return (
    matchedQuantity: matched,
    settlementCost: actualCost - provisionalCost,
    remainingDeficit: remaining - matched,
  );
}
