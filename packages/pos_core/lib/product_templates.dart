/// Immutable kiryana measurement suggestions, not a product catalogue.
/// Keep published IDs/revisions readable for historical reviewed requests.
class ProductTemplate {
  final String id, suggestedBaseUnit;
  final int revision;
  const ProductTemplate._(this.id, this.suggestedBaseUnit, this.revision);
  static const kiryana = [
    ProductTemplate._('sealed-item', 'pc', 1),
    ProductTemplate._('loose-weight', 'g', 1),
    ProductTemplate._('loose-volume', 'ml', 1),
  ];
  static ProductTemplate find(String id, int revision) => kiryana.firstWhere(
    (template) => template.id == id && template.revision == revision,
    orElse: () => throw ArgumentError('Unknown template reference'),
  );

  /// Caller must explicitly choose whether to use the suggested measurement.
  /// No name, stock, price, barcode or tracking state is supplied by a template.
  ProductIdentityDraft apply(
    ProductIdentityDraft draft, {
    required bool useSuggestion,
  }) => ProductIdentityDraft(
    draft.name,
    useSuggestion ? suggestedBaseUnit : draft.baseUnit,
  );
}

class ProductIdentityDraft {
  final String name;
  final String? baseUnit;
  ProductIdentityDraft(this.name, this.baseUnit) {
    if (baseUnit != null && !['pc', 'g', 'ml'].contains(baseUnit)) {
      throw ArgumentError('Unsupported base unit');
    }
  }
}
