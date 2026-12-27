import 'dart:convert';
import 'dart:io';
import '../lib/exact.dart';
import '../lib/settlement.dart';
import 'exact_test.dart' show equal, rejects;

void main() {
  final receiptFragments = [
    for (var i = 0; i < 3; i++)
      settleDeficit(
        deficitQuantity: 1,
        provisionalValue: 0,
        alreadyMatched: 0,
        receiptQuantity: 3,
        receiptValue: 100,
        receiptAlreadyMatched: i,
      ).settlementCost,
  ];
  equal(receiptFragments, [33, 34, 33]);
  final fixture =
      jsonDecode(
            File(
              '../../Munshi_Codex_Handoff/fixtures/reference_cases.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final partial = fixture['partial_payment'] as Map<String, dynamic>;
  equal(
    settleDues(
      partial['bill_paisa'] as int,
      partial['received_paisa'] as int,
    ).remainingDues,
    partial['expected_dues_paisa'],
  );
  final cash = fixture['cash_excess'] as Map<String, dynamic>;
  final result = cashReceipt(
    cash['dues_paisa'] as int,
    cash['tender_paisa'] as int,
    cash['actual_change_paisa'] as int,
  );
  equal(result.retained, cash['expected_retained_paisa']);
  equal(result.refundDue, cash['expected_refund_due_paisa']);
  equal(result.remainingDues, cash['expected_dues_paisa']);
  equal(
    cashReceipt(500000, 600000, 0).refundDue,
    100000,
  ); // unreturned excess is obligation
  final electronic = fixture['electronic_excess'] as Map<String, dynamic>;
  equal(
    settleDues(
      electronic['dues_paisa'] as int,
      electronic['received_paisa'] as int,
    ).refundDue,
    electronic['expected_refund_due_paisa'],
  );
  final returned = fixture['return'] as Map<String, dynamic>;
  equal(
    settleDues(
      returned['dues_paisa'] as int,
      returned['return_paisa'] as int,
    ).refundDue,
    returned['expected_refund_due_paisa'],
  );
  final advance = fixture['supplier_advance'] as Map<String, dynamic>;
  equal(
    (advance['accepted_paisa'] as int) - (advance['advance_paisa'] as int),
    advance['expected_payable_paisa'],
  );
  final waiver = fixture['waiver'] as Map<String, dynamic>;
  equal(
    settleDues(
      settleDues(
        waiver['dues_paisa'] as int,
        waiver['received_paisa'] as int,
      ).remainingDues,
      waiver['waived_paisa'] as int,
    ).remainingDues,
    waiver['expected_dues_paisa'],
  );
  final transfer = fixture['transfer_fee'] as Map<String, dynamic>;
  final movement = completedTransfer(
    transfer['transfer_paisa'] as int,
    transfer['fee_paisa'] as int,
  );
  equal(
    (transfer['source_before_paisa'] as int) + movement.sourceDelta,
    transfer['expected_source_paisa'],
  );
  equal(
    (transfer['destination_before_paisa'] as int) + movement.destinationDelta,
    transfer['expected_destination_paisa'],
  );
  final sr = fixture['supplier_return_variance'] as Map<String, dynamic>;
  final removal = supplierReturn(
    1,
    sr['inventory_value_before_paisa'] as int,
    1,
    sr['credit_paisa'] as int,
  );
  equal(removal.removedCost, sr['expected_removed_value_paisa']);
  equal(removal.varianceLoss, sr['expected_variance_loss_paisa']);
  // E-02 changed receipt cost and partial matching; one extra unit remains available at receipt cost.
  final first = settleDeficit(
    deficitQuantity: 2,
    provisionalValue: 20000,
    alreadyMatched: 0,
    receiptQuantity: 1,
    receiptValue: 12000,
  );
  equal(first.settlementCost, 2000);
  equal(first.remainingDeficit, 1);
  final second = settleDeficit(
    deficitQuantity: 2,
    provisionalValue: 20000,
    alreadyMatched: 1,
    receiptQuantity: 2,
    receiptValue: 26000,
  );
  equal(second.settlementCost, 3000);
  equal(second.matchedQuantity, 1);
  equal(second.remainingDeficit, 0);
  equal(
    settleDeficit(
      deficitQuantity: 1,
      provisionalValue: 0,
      alreadyMatched: 0,
      receiptQuantity: 1,
      receiptValue: 100,
    ).settlementCost,
    100,
  );
  rejects(
    () => settleDeficit(
      deficitQuantity: 1,
      provisionalValue: 0,
      alreadyMatched: 1,
      receiptQuantity: 1,
      receiptValue: 100,
    ),
  );
  validateReviewedFreight(
    paid: 100000,
    inventory: 80000,
    recoverableClaim: 20000,
    agreedLoss: 0,
  );
  validateReviewedFreight(
    paid: 100000,
    inventory: 80000,
    recoverableClaim: 0,
    agreedLoss: 20000,
  );
  rejects(
    () => validateReviewedFreight(
      paid: 100000,
      inventory: 80000,
      recoverableClaim: 0,
      agreedLoss: 0,
    ),
  );
  rejects(() => cashReceipt(100, 100, 101));
  rejects(() => settleDues(-1, 1));
  // Entire worked-day domain state; no expected value is used as a posting input.
  final day =
      jsonDecode(
            File(
              '../../Munshi_Codex_Handoff/fixtures/shop_day.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final state = Map<String, int>.from(day['starting_state'] as Map);
  var sales = 0,
      cogs = 0,
      loss = 0,
      expenses = 0,
      variance = 0,
      soldQty = 0,
      soldCost = 0;
  for (final rawEvent in day['events'] as List<dynamic>) {
    final event = rawEvent as Map<String, dynamic>;
    int n(String key) => event[key] as int;
    switch (event['type']) {
      case 'supplier_payment':
        state['cash_paisa'] = state['cash_paisa']! - n('amount_paisa');
        state['supplier_net_paisa'] =
            state['supplier_net_paisa']! - n('amount_paisa');
      case 'receipt':
        state['stock_qty_g'] = state['stock_qty_g']! + n('qty_g');
        state['stock_value_paisa'] =
            state['stock_value_paisa']! + n('cost_paisa');
        state['supplier_net_paisa'] =
            state['supplier_net_paisa']! + n('cost_paisa');
      case 'sale':
        soldQty = n('qty_g');
        soldCost = removalCost(
          state['stock_qty_g']!,
          state['stock_value_paisa']!,
          soldQty,
        );
        state['stock_qty_g'] = state['stock_qty_g']! - soldQty;
        state['stock_value_paisa'] = state['stock_value_paisa']! - soldCost;
        sales += n('bill_paisa');
        cogs += soldCost;
        state['customer_dues_paisa'] =
            state['customer_dues_paisa']! +
            n('bill_paisa') -
            n('cash_paid_paisa');
        state['cash_paisa'] = state['cash_paisa']! + n('cash_paid_paisa');
        equal(soldCost, event['expected_cogs_paisa']);
      case 'customer_receipt':
        final account = event['account'] as String;
        state[account] = state[account]! + n('amount_paisa');
        state['customer_dues_paisa'] = settleDues(
          state['customer_dues_paisa']!,
          n('amount_paisa'),
        ).remainingDues;
      case 'sale_return':
        final restored = cumulativeShare(soldCost, soldQty, 0, n('qty_g'));
        state['stock_qty_g'] = state['stock_qty_g']! + n('qty_g');
        state['stock_value_paisa'] = state['stock_value_paisa']! + restored;
        state['customer_dues_paisa'] = settleDues(
          state['customer_dues_paisa']!,
          n('credit_paisa'),
        ).remainingDues;
        sales -= n('credit_paisa');
        cogs -= restored;
      case 'stock_loss':
        loss = removalCost(
          state['stock_qty_g']!,
          state['stock_value_paisa']!,
          n('qty_g'),
        );
        state['stock_qty_g'] = state['stock_qty_g']! - n('qty_g');
        state['stock_value_paisa'] = state['stock_value_paisa']! - loss;
        equal(loss, event['expected_loss_paisa']);
      case 'expense':
        expenses += n('amount_paisa');
        state['cash_paisa'] = state['cash_paisa']! - n('amount_paisa');
      case 'owner_withdrawal':
        state['cash_paisa'] = state['cash_paisa']! - n('amount_paisa');
      case 'transfer':
        final move = completedTransfer(n('amount_paisa'), 0);
        final source = event['source'] as String,
            destination = event['destination'] as String;
        state[source] = state[source]! + move.sourceDelta;
        state[destination] = state[destination]! + move.destinationDelta;
      case 'cash_count':
        variance = n('counted_paisa') - state['cash_paisa']!;
        state['cash_paisa'] = state['cash_paisa']! + variance;
        equal(variance, event['expected_variance_paisa']);
      default:
        throw StateError('Unsupported fixture event');
    }
    for (final key in state.keys) {
      equal(state[key], event['expected'][key]);
    }
  }
  final expected = day['expected_result'];
  equal(sales, expected['net_sales_paisa']);
  equal(cogs, expected['net_cogs_paisa']);
  equal(sales - cogs, expected['gross_profit_paisa']);
  equal(loss, expected['stock_loss_paisa']);
  equal(expenses, expected['paid_expense_paisa']);
  equal(variance, expected['cash_variance_paisa']);
  equal(
    recordedOperatingResult(
      netSales: sales,
      netCogs: cogs,
      stockLoss: loss,
      paidExpenses: expenses,
      waivers: 0,
      cashVariance: variance,
      settlementLoss: 0,
    ),
    expected['operating_result_paisa'],
  );
  equal(
    state['cash_paisa']! + state['jazzcash_paisa']!,
    expected['total_money_paisa'],
  );
  stdout.writeln(
    'PASS financial domain fixtures and all 11 shop-day checkpoints; not database postings',
  );
}
