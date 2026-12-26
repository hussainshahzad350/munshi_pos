#!/usr/bin/env python3
"""Validate this handoff and independent fixtures; NOT a Munshi backend test suite."""
from pathlib import Path
from fractions import Fraction
from itertools import product
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parents[1]

def require(condition, message):
    if not condition:
        raise AssertionError(message)

def load(relative):
    return json.loads((ROOT / relative).read_text(encoding='utf-8'))

def half_up(numerator, denominator):
    require(denominator > 0 and numerator >= 0, 'reference rounding expects nonnegative numerator')
    return (2 * numerator + denominator) // (2 * denominator)

def allocation(total, weights):
    require(type(total) is int and total >= 0 and all(type(w) is int and w > 0 for w in weights), 'invalid reference allocation input')
    exact = [Fraction(total * w, sum(weights)) for w in weights]
    shares = [v.numerator // v.denominator for v in exact]
    order = sorted(range(len(weights)), key=lambda i: (-(exact[i] - shares[i]), i))
    for i in order[:total - sum(shares)]:
        shares[i] += 1
    return shares

def check_links_and_sources():
    mandatory = ['START_HERE.md', 'AGENTS.md', 'SPEC.md', 'DESIGN.md', 'ARCHITECTURE.md', 'DATA_MODEL.md', 'ACCEPTANCE.md', 'PLAN.md', 'DECISIONS.md', 'STATUS.md', 'SOURCE_MAP.md']
    for name in mandatory:
        require((ROOT / name).is_file(), f'missing {name}')
    count = 0
    for path in ROOT.glob('*.md'):
        text = path.read_text(encoding='utf-8')
        for target in re.findall(r'\]\(([^)]+)\)', text):
            if target.startswith(('https://', 'http://', '#')):
                continue
            local = target.split('#', 1)[0]
            require((path.parent / local).is_file(), f'broken link in {path.name}: {target}')
            count += 1
        require('/workspace/scratch/' not in text, f'nonportable workspace path in {path.name}')
    manifest = load('references/manifest.json')
    for name, expected in manifest.items():
        path = ROOT / name
        require(path.is_file(), f'missing reference {name}')
        require(hashlib.sha256(path.read_bytes()).hexdigest() == expected, f'changed reference bytes: {name}')
    require(len(list((ROOT / 'references').glob('*.pdf'))) == 9, 'expected nine reference PDFs')
    require(len(list((ROOT / 'references/screens').glob('*.png'))) == 13, 'expected thirteen screen PNGs')
    print(f'PASS package: {len(mandatory)} canonical/entry Markdown files, {count} links, {len(manifest)} source hashes')

def check_json_types(value, key=''):
    if isinstance(value, dict):
        for k, v in value.items():
            if k.endswith('_paisa') or k.endswith('_g') or k == 'quantity_milli_display_unit':
                if not isinstance(v, list):
                    require(type(v) is int, f'noninteger exact-value fixture {k}')
            check_json_types(v, k)
    elif isinstance(value, list):
        for v in value:
            check_json_types(v, key)
    elif isinstance(value, float):
        raise AssertionError('binary float found in exact fixtures')

def check_reference_cases():
    f = load('fixtures/reference_cases.json')
    check_json_types(f)
    c = f['partial_payment']; require(c['bill_paisa'] - c['received_paisa'] == c['expected_dues_paisa'], 'partial payment')
    c = f['cash_excess']; retained = c['tender_paisa'] - c['actual_change_paisa']
    require(retained == c['expected_retained_paisa'], 'cash retained')
    require(max(c['dues_paisa'] - retained, 0) == c['expected_dues_paisa'], 'cash dues')
    require(max(retained - c['dues_paisa'], 0) == c['expected_refund_due_paisa'], 'cash refund')
    c = f['electronic_excess']; require(max(c['dues_paisa'] - c['received_paisa'], 0) == c['expected_dues_paisa'], 'electronic dues')
    require(max(c['received_paisa'] - c['dues_paisa'], 0) == c['expected_refund_due_paisa'], 'electronic refund')
    c = f['supplier_advance']; require(c['accepted_paisa'] - c['advance_paisa'] == c['expected_payable_paisa'], 'supplier advance')
    c = f['waiver']; require(c['dues_paisa'] - c['received_paisa'] - c['waived_paisa'] == c['expected_dues_paisa'], 'waiver')
    c = f['return']; require(max(c['dues_paisa'] - c['return_paisa'], 0) == c['expected_dues_paisa'], 'return dues')
    require(max(c['return_paisa'] - c['dues_paisa'], 0) == c['expected_refund_due_paisa'], 'return excess')
    c = f['weighted_average']; require(sum(c['qty_g']) == c['expected_qty_g'], 'average qty')
    require(sum(c['values_paisa']) == c['expected_value_paisa'], 'average value')
    require(Fraction(sum(c['values_paisa']) * 1000, sum(c['qty_g'])) == c['expected_rate_paisa_per_kg'], 'average rate')
    c = f['transfer_fee']; require(c['source_before_paisa'] - c['transfer_paisa'] - c['fee_paisa'] == c['expected_source_paisa'], 'transfer source')
    require(c['destination_before_paisa'] + c['transfer_paisa'] == c['expected_destination_paisa'], 'transfer destination')
    require(c['expected_source_paisa'] + c['expected_destination_paisa'] == c['expected_total_paisa'], 'transfer total')
    c = f['supplier_return_variance']; require(c['inventory_value_before_paisa'] - c['expected_removed_value_paisa'] == c['expected_value_after_paisa'] == 0, 'supplier return residual')
    require(c['expected_removed_value_paisa'] - c['credit_paisa'] == c['expected_variance_loss_paisa'], 'supplier variance')
    c = f['statement']; billed = 0
    for bill in c['bills']:
        for line in bill['lines']:
            calculated = half_up(line['quantity_milli_display_unit'] * line['rate_paisa_per_display_unit'], 1000)
            require(calculated == line['amount_paisa'], 'statement line')
        require(sum(x['amount_paisa'] for x in bill['lines']) == bill['total_paisa'], 'bill total')
        billed += bill['total_paisa']
    paid = sum(r['amount_paisa'] for r in c['receipts'])
    require(billed == c['expected_billed_paisa'] and paid == c['expected_paid_paisa'], 'statement totals')
    require(c['previous_balance_paisa'] + billed - paid == c['expected_closing_paisa'], 'statement previous balance')
    print('PASS independent ledger, weighted-average, supplier-return, transfer-fee and statement fixtures')

def check_shop_day():
    f = load('fixtures/shop_day.json'); check_json_types(f)
    state = dict(f['starting_state']); sales = cogs = loss = expense = variance = 0; original_sales = {}
    for e in f['events']:
        t = e['type']
        if t == 'supplier_payment':
            state['cash_paisa'] -= e['amount_paisa']; state['supplier_net_paisa'] -= e['amount_paisa']
        elif t == 'receipt':
            state['stock_qty_g'] += e['qty_g']; state['stock_value_paisa'] += e['cost_paisa']; state['supplier_net_paisa'] += e['cost_paisa']
        elif t == 'sale':
            cost = half_up(state['stock_value_paisa'] * e['qty_g'], state['stock_qty_g'])
            require(cost == e['expected_cogs_paisa'], 'shop-day sale COGS')
            state['stock_qty_g'] -= e['qty_g']; state['stock_value_paisa'] -= cost
            state['cash_paisa'] += e['cash_paid_paisa']; state['customer_dues_paisa'] += e['bill_paisa'] - e['cash_paid_paisa']
            sales += e['bill_paisa']; cogs += cost; original_sales[e['id']] = (e['qty_g'], cost)
        elif t == 'customer_receipt':
            state[e['account']] += e['amount_paisa']; state['customer_dues_paisa'] -= e['amount_paisa']
        elif t == 'sale_return':
            original_qty, original_cost = original_sales[e['original_sale_id']]
            cost = half_up(original_cost * e['qty_g'], original_qty)
            require(cost == e['original_cogs_paisa'], 'return original cost')
            state['stock_qty_g'] += e['qty_g']; state['stock_value_paisa'] += cost; state['customer_dues_paisa'] -= e['credit_paisa']
            sales -= e['credit_paisa']; cogs -= cost
        elif t == 'stock_loss':
            cost = half_up(state['stock_value_paisa'] * e['qty_g'], state['stock_qty_g'])
            require(cost == e['expected_loss_paisa'], 'stock loss cost')
            state['stock_qty_g'] -= e['qty_g']; state['stock_value_paisa'] -= cost; loss += cost
        elif t == 'expense':
            state['cash_paisa'] -= e['amount_paisa']; expense += e['amount_paisa']
        elif t == 'owner_withdrawal':
            state['cash_paisa'] -= e['amount_paisa']
        elif t == 'transfer':
            total_before = state['cash_paisa'] + state['jazzcash_paisa']
            state[e['source']] -= e['amount_paisa']; state[e['destination']] += e['amount_paisa']
            require(state['cash_paisa'] + state['jazzcash_paisa'] == total_before, 'transfer conservation')
        elif t == 'cash_count':
            variance = e['counted_paisa'] - state['cash_paisa']; require(variance == e['expected_variance_paisa'], 'close variance')
            state['cash_paisa'] += variance
        else:
            raise AssertionError(f'unknown reference event: {t}')
        require(state == e['expected'], f"shop-day checkpoint {e['id']}: {state} != {e['expected']}")
    actual = {'net_sales_paisa': sales, 'net_cogs_paisa': cogs, 'gross_profit_paisa': sales - cogs, 'stock_loss_paisa': loss, 'paid_expense_paisa': expense, 'cash_variance_paisa': variance, 'operating_result_paisa': sales - cogs - loss - expense + variance, 'total_money_paisa': state['cash_paisa'] + state['jazzcash_paisa']}
    require(actual == f['expected_result'], f'shop-day results: {actual}')
    print(f"PASS shop-day: {len(f['events'])} checkpoints; closing money3890, stock7293.86, dues3100, supplier3600, operating loss316.14")

def check_allocation():
    cases = 0
    for size in range(1, 5):
        for weights in product(range(1, 5), repeat=size):
            for total in range(21):
                shares = allocation(total, weights)
                require(sum(shares) == total and min(shares) >= 0, 'allocation conservation/sign')
                require(all(abs(Fraction(total * w, sum(weights)) - s) < 1 for w, s in zip(weights, shares)), 'allocation quota')
                cases += 1
    require(allocation(2, [1, 1, 1, 1]) == [1, 1, 0, 0], 'allocation deterministic ties')
    require(cases == 7140, 'allocation case count')
    print(f'PASS {cases} positive-weight largest-remainder cases; capacity/signed/partial cases remain application requirements')

if __name__ == '__main__':
    check_links_and_sources()
    check_reference_cases()
    check_shop_day()
    check_allocation()
    print('NOT RUN: Munshi application/database/Flutter/Windows/device/migration/restore tests. No application code is bundled.')
