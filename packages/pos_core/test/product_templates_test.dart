import 'dart:io';
import '../lib/product_templates.dart';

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
  }
  throw StateError('Expected rejection');
}

void main() {
  equal(ProductTemplate.kiryana.length, 3);
  for (final template in ProductTemplate.kiryana) {
    equal(ProductTemplate.find(template.id, 1), template);
    for (final unit in <String?>[null, 'pc', 'g', 'ml']) {
      final draft = ProductIdentityDraft(
        'Edited rice premium — sealed bag 25 kg',
        unit,
      );
      final kept = template.apply(draft, useSuggestion: false);
      equal(kept.name, draft.name);
      equal(kept.baseUnit, unit);
      final accepted = template.apply(draft, useSuggestion: true);
      equal(accepted.name, draft.name);
      equal(accepted.baseUnit, template.suggestedBaseUnit);
      equal(draft.baseUnit, unit);
    }
  }
  final blank = ProductTemplate.find(
    'loose-weight',
    1,
  ).apply(ProductIdentityDraft('', null), useSuggestion: true);
  equal(blank.name, '');
  equal(blank.baseUnit, 'g');
  final sealedRice = ProductTemplate.find(
    'loose-weight',
    1,
  ).apply(ProductIdentityDraft('Rice 25 kg', 'pc'), useSuggestion: false);
  equal(sealedRice.baseUnit, 'pc');
  rejects(() => ProductTemplate.find('invented', 1));
  rejects(() => ProductTemplate.find('sealed-item', 2));
  rejects(() => ProductIdentityDraft('Draft', 'bag'));
  stdout.writeln(
    'PASS: $checks product-template domain assertions; measurement suggestions and edited drafts only, no database effects.',
  );
}
