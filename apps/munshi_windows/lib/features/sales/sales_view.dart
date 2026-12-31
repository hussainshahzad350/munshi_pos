import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_devices/pos_devices.dart';
import '../../strings.dart';
import '../printing/print_preview_dialog.dart';
import 'expiry_policy.dart';
import 'sales_cubit.dart';
import 'sales_repository.dart';

/// Feature-scoped Sales/POS cart & checkout screen (S10–S14, E-04).
class SalesView extends StatefulWidget {
  final SalesRepository repository;
  final String actorId;
  final String? initialDate;
  final FocusNode? barcodeFocusNode;

  const SalesView({
    super.key,
    required this.repository,
    required this.actorId,
    this.initialDate,
    this.barcodeFocusNode,
  });

  @override
  State<SalesView> createState() => _SalesViewState();
}

class _SalesViewState extends State<SalesView> {
  late final SalesCubit _cubit;
  final _searchController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  final _rateController = TextEditingController();
  final _expiryController = TextEditingController();
  final _paidController = TextEditingController();
  final _tenderController = TextEditingController();
  late final TextEditingController _dateController;

  SellableProduct? _selectedProduct;
  String _selectedUnit = 'pc';

  @override
  void initState() {
    super.initState();
    final initialDate =
        widget.initialDate ?? DateTime.now().toIso8601String().substring(0, 10);
    _dateController = TextEditingController(text: initialDate);
    _cubit = SalesCubit(
      widget.repository,
      actorId: widget.actorId,
      initialDate: initialDate,
    )..load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _barcodeController.dispose();
    _qtyController.dispose();
    _rateController.dispose();
    _expiryController.dispose();
    _paidController.dispose();
    _tenderController.dispose();
    _dateController.dispose();
    _cubit.close();
    super.dispose();
  }

  List<String> _unitsForBase(String baseUnit) => switch (baseUnit) {
    'g' => const ['kg', 'g'],
    'ml' => const ['L', 'ml'],
    _ => const ['pc'],
  };

  String _formatQty(int baseQty, String baseUnit) => switch (baseUnit) {
    'g' =>
      baseQty % 1000 == 0
          ? '${baseQty ~/ 1000} kg'
          : '${(baseQty / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} kg',
    'ml' =>
      baseQty % 1000 == 0
          ? '${baseQty ~/ 1000} L'
          : '${(baseQty / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} L',
    _ => '$baseQty pc',
  };

  void _pickProduct(SellableProduct product) {
    final units = _unitsForBase(product.baseUnit);
    setState(() {
      _selectedProduct = product;
      _selectedUnit = units.contains(product.defaultSellUnit)
          ? product.defaultSellUnit
          : units.first;
      _qtyController.text = '1';
      _rateController.text = product.savedRatePaisa != null
          ? formatMoney(product.savedRatePaisa!).replaceAll(',', '')
          : '';
      _expiryController.text = product.defaultExpiryYearMonth ?? '';
    });
  }

  String _message(String key) => switch (key) {
    'salesLoadFailed' => S.salesLoadFailed,
    'salesBarcodeNotFound' => S.salesBarcodeNotFound,
    'salesPriceRequired' => S.salesPriceRequired,
    'salesLineInvalid' => S.salesLineInvalid,
    'salesInvalidCheckout' => S.salesInvalidCheckout,
    'salesSaved' => S.salesSaved,
    _ => S.salesFailed,
  };

  SalesAccountOption? _findAccount(SalesState state) {
    for (final a in state.accounts) {
      if (a.id == state.selectedAccountId) return a;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<SalesCubit, SalesState>(
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final warnings = state.expiryWarnings;
        final selectedAccount = _findAccount(state);
        final isCash = selectedAccount?.kind == 'cash';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        S.salesTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      const Text(S.salesHelp),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: state.busy ? null : () => _cubit.load(),
                  child: const Text(S.refresh),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _message(state.error!),
                  style: TextStyle(color: scheme.error),
                ),
              ),
            if (state.notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _message(state.notice!),
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (state.lastResult != null)
              _buildReceiptBanner(context, state.lastResult!),

            // Barcode scan + catalog search bar
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('sales-barcode-input'),
                    controller: _barcodeController,
                    focusNode: widget.barcodeFocusNode,
                    enabled: !state.busy,
                    decoration: const InputDecoration(
                      labelText: S.salesBarcodeScan,
                    ),
                    onSubmitted: (value) async {
                      await _cubit.scanBarcode(value);
                      _barcodeController.clear();
                      widget.barcodeFocusNode?.requestFocus();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  key: const ValueKey('sales-barcode-submit'),
                  onPressed: state.busy
                      ? null
                      : () async {
                          await _cubit.scanBarcode(_barcodeController.text);
                          _barcodeController.clear();
                        },
                  child: const Text(S.salesBarcodeAdd),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const ValueKey('sales-search-input'),
                    controller: _searchController,
                    enabled: !state.busy,
                    decoration: const InputDecoration(labelText: S.salesSearch),
                    onSubmitted: (value) => _cubit.load(search: value),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: state.busy
                      ? null
                      : () => _cubit.load(search: _searchController.text),
                  child: const Text(S.salesFind),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Product picker + add-to-cart strip
            _buildCatalogSection(context, state),
            if (_selectedProduct != null)
              _buildAddLinePanel(context, state, _selectedProduct!),
            const SizedBox(height: 20),

            // Cart table + E-04 non-blocking expiry warnings
            _buildCartSection(context, state, warnings, dark),
            const SizedBox(height: 20),

            // Checkout panel (Customer, Account, Cash/Partial/Udhaar, Complete sale)
            _buildCheckoutPanel(context, state, isCash, selectedAccount),

            if (state.recentSales.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                S.salesRecentHeading,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              for (final sale in state.recentSales)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${sale.date} · ${sale.customerName} · '
                    'Total Rs ${formatMoney(sale.totalPaisa)} · '
                    'Paid Rs ${formatMoney(sale.paidPaisa)} (${sale.documentId})',
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );

  Widget _buildReceiptBanner(BuildContext context, SaleCheckoutResult result) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('sales-receipt-banner'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${S.salesPostedDoc}: ${result.documentId}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Total Rs ${formatMoney(result.totalPaisa)} · '
            'Paid Rs ${formatMoney(result.paidPaisa)} · '
            'Udhaar +Rs ${formatMoney(result.udhaarAddedPaisa)} · '
            'Change Rs ${formatMoney(result.changePaisa)} · '
            'Customer dues Rs ${formatMoney(result.customerDuesAfterPaisa)}',
          ),
          if (result.expiryAuditRecorded)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(S.salesExpiryAuditRecorded),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('sales-print-receipt-button'),
            onPressed: () => PrintPreviewDialog.showSaleReceipt(
              context,
              SaleReceiptData(
                shopName: S.app,
                invoiceId: result.documentId,
                dateLabel: DateTime.now().toIso8601String().substring(0, 10),
                cashierName: widget.actorId,
                items: const [],
                totalPaisa: result.totalPaisa,
                paidPaisa: result.paidPaisa,
                duePaisa: result.udhaarAddedPaisa,
                changePaisa: result.changePaisa,
              ),
            ),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text(S.printReceiptAction),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogSection(BuildContext context, SalesState state) {
    final scheme = Theme.of(context).colorScheme;
    if (state.products.isEmpty) {
      return const Text(S.salesNoProducts);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final product in state.products.take(6))
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border.all(color: scheme.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Stock: ${_formatQty(product.availableBase, product.baseUnit)} · '
                        '${product.savedRatePaisa != null ? 'Rs ${formatMoney(product.savedRatePaisa!)} / ${product.savedUnit}' : S.salesPriceNotSet}'
                        '${product.barcodes.isEmpty ? '' : ' · ${product.barcodes.first}'}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  key: ValueKey('sales-select-${product.id}'),
                  onPressed: state.busy ? null : () => _pickProduct(product),
                  child: const Text(S.salesSelectProduct),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAddLinePanel(
    BuildContext context,
    SalesState state,
    SellableProduct product,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final units = _unitsForBase(product.baseUnit);
    final unitValue = units.contains(_selectedUnit)
        ? _selectedUnit
        : units.first;
    return Container(
      key: const ValueKey('sales-add-line-panel'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${S.salesAddToCart}: ${product.name}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('sales-line-qty'),
                  controller: _qtyController,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.salesQty),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('sales-line-unit'),
                  initialValue: unitValue,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: S.receivingUnit),
                  items: [
                    for (final u in units)
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: state.busy
                      ? null
                      : (v) {
                          if (v != null) setState(() => _selectedUnit = v);
                        },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const ValueKey('sales-line-rate'),
                  controller: _rateController,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.salesRate),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const ValueKey('sales-line-expiry'),
                  controller: _expiryController,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.salesExpiry),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                onPressed: state.busy
                    ? null
                    : () => setState(() => _selectedProduct = null),
                child: const Text(S.back),
              ),
              FilledButton(
                key: const ValueKey('sales-add-line-confirm'),
                onPressed: state.busy
                    ? null
                    : () {
                        _cubit.addProductLine(
                          product: product,
                          quantityText: _qtyController.text,
                          unit: unitValue,
                          rateText: _rateController.text,
                          expiryYearMonth: _expiryController.text,
                        );
                        setState(() => _selectedProduct = null);
                      },
                child: const Text(S.salesAddToCart),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCartSection(
    BuildContext context,
    SalesState state,
    List<({SaleCartLine line, ExpiryEvaluation evaluation})> warnings,
    bool dark,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final warningColor = Color(dark ? 0xFFE9B65D : 0xFF875500);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  S.salesCartHeading,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${S.salesTotal}: Rs ${formatMoney(state.totalPaisa)}',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (state.cart.isEmpty)
            const Text(S.salesCartEmpty)
          else
            for (var i = 0; i < state.cart.length; i++) ...[
              Builder(
                builder: (context) {
                  final line = state.cart[i];
                  final eval = evaluateMonthYearExpiry(
                    line.expiryYearMonth,
                    state.checkoutDate,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${line.productName} · ${_formatQty(line.quantityBase, line.baseUnit)} '
                                '@ Rs ${formatMoney(line.ratePaisa)}/${line.unit} = Rs ${formatMoney(line.amountPaisa)}',
                              ),
                              if (eval.needsWarning)
                                Container(
                                  key: ValueKey('sales-expiry-badge-$i'),
                                  margin: const EdgeInsets.only(top: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: eval.status == ExpiryStatus.expired
                                          ? scheme.error
                                          : warningColor,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    eval.status == ExpiryStatus.expired
                                        ? '${S.salesExpiredBadge}: ${eval.yearMonth} (${eval.lastDayIso})'
                                        : '${S.salesExpiringSoonBadge}: ${eval.yearMonth} (${eval.daysRemaining}d)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: eval.status == ExpiryStatus.expired
                                          ? scheme.error
                                          : warningColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: S.salesRemoveLine,
                          onPressed: state.busy
                              ? null
                              : () => _cubit.removeCartLine(i),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          if (warnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                S.salesExpiryOwnerNotice,
                key: const ValueKey('sales-expiry-owner-notice'),
                style: TextStyle(
                  color: warningColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCheckoutPanel(
    BuildContext context,
    SalesState state,
    bool isCash,
    SalesAccountOption? selectedAccount,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            S.salesCheckoutHeading,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('sales-customer-select'),
                  initialValue: state.selectedCustomerId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: S.salesCustomer),
                  items: [
                    for (final c in state.customers)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(
                          '${c.name} (Dues Rs ${formatMoney(c.duesPaisa)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: state.busy ? null : _cubit.selectCustomer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('sales-account-select'),
                  initialValue: state.selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: S.salesAccount),
                  items: [
                    for (final a in state.accounts)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          '${a.name} (${a.kind})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: state.busy ? null : _cubit.selectAccount,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('sales-paid-input'),
                  controller: _paidController,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.salesPaidNow),
                ),
              ),
              const SizedBox(width: 12),
              if (isCash)
                Expanded(
                  child: TextField(
                    key: const ValueKey('sales-tender-input'),
                    controller: _tenderController,
                    enabled: !state.busy,
                    decoration: const InputDecoration(labelText: S.salesTender),
                  ),
                ),
              if (isCash) const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const ValueKey('sales-date-input'),
                  controller: _dateController,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.salesDate),
                  onChanged: _cubit.setCheckoutDate,
                ),
              ),
            ],
          ),
          if (!isCash && selectedAccount != null)
            CheckboxListTile(
              key: const ValueKey('sales-electronic-confirm'),
              contentPadding: EdgeInsets.zero,
              value: state.electronicConfirmed,
              onChanged: state.busy
                  ? null
                  : (v) => _cubit.setElectronicConfirmed(v ?? false),
              title: Text('${S.salesElectronicConfirm} (${selectedAccount.name})'),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(
                key: const ValueKey('sales-complete-checkout'),
                onPressed: state.busy || state.cart.isEmpty
                    ? null
                    : () => _cubit.completeSale(
                        paidText: _paidController.text,
                        tenderText: _tenderController.text,
                        date: _dateController.text,
                      ),
                child: Text(state.busy ? S.working : S.salesCompleteAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
