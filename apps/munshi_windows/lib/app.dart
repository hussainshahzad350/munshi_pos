import 'purchase_source_view.dart';
import 'supplier_opening_view.dart';
import 'supplier_form_view.dart';
import 'supplier_views.dart';
import 'stock_loss_view.dart';
import 'stock_opening_view.dart';
import 'stock_review_view.dart';
import 'dart:async';
import 'catalogue_view.dart';
import 'product_form_view.dart';
import 'catalogue_metadata_view.dart';
import 'saved_price_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'access_cubit.dart';
import 'strings.dart';
import 'account_setup_view.dart';
import 'user_management_view.dart';
import 'local_backups_view.dart';
import 'retention_view.dart';
import 'cleanup_review_view.dart';
import 'restore_view.dart';
import 'features/backup/backup_repository.dart';
import 'features/backup/backup_view.dart';
import 'features/customers/customers_repository.dart';
import 'features/customers/customers_view.dart';
import 'features/dashboard/dashboard_repository.dart';
import 'features/dashboard/dashboard_view.dart';
import 'features/receiving/receiving_repository.dart';
import 'features/receiving/receiving_view.dart';
import 'features/reports/reports_repository.dart';
import 'features/reports/reports_view.dart';
import 'features/returns/returns_repository.dart';
import 'features/returns/returns_view.dart';
import 'features/sales/sales_repository.dart';
import 'features/sales/sales_view.dart';
import 'features/shifts/shifts_repository.dart';
import 'features/shifts/shifts_view.dart';
import 'features/stock_adjustments/stock_adjustments_repository.dart';
import 'features/stock_adjustments/stock_adjustments_view.dart';
import 'features/supplier_payments/supplier_payments_repository.dart';
import 'features/supplier_payments/supplier_payments_view.dart';
import 'features/shell/desktop_shell.dart';
import 'package:pos_data/appearance.dart';

export 'feature_flags.dart';

ThemeData munshiTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final surface = Color(dark ? 0xFF171C22 : 0xFFFFFFFF);
  final chrome = Color(dark ? 0xFF12171D : 0xFFF5F7F8);
  final outline = Color(dark ? 0xFF485462 : 0xFFD4DCE2);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F5C4D),
        brightness: brightness,
      ).copyWith(
        primary: Color(dark ? 0xFF226D5A : 0xFF0F5C4D),
        onPrimary: Colors.white,
        surface: surface,
        onSurface: Color(dark ? 0xFFE8EDF2 : 0xFF202A34),
        onSurfaceVariant: Color(dark ? 0xFFB2BDC9 : 0xFF586777),
        surfaceContainerLow: chrome,
        outline: outline,
        error: Color(dark ? 0xFFF29B9B : 0xFFAA3434),
      );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Segoe UI',
    colorScheme: scheme,
    scaffoldBackgroundColor: surface,
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 16),
      bodyMedium: TextStyle(fontSize: 14),
      headlineSmall: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
    ),
    inputDecorationTheme: InputDecorationTheme(
      floatingLabelStyle: TextStyle(color: scheme.onSurfaceVariant),
      filled: true,
      fillColor: Color(dark ? 0xFF222A33 : 0xFFFFFFFF),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: Color(dark ? 0xFFA7D9CA : 0xFF0F5C4D),
          width: 2,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Color(dark ? 0xFFA7D9CA : 0xFF0F5C4D),
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Color(dark ? 0xFFA7D9CA : 0xFF0F5C4D),
        minimumSize: const Size(0, 48),
      ),
    ),
  );
}

class MunshiApp extends StatefulWidget {
  final AccessCubit access;
  final AppearanceStore? appearance;
  final AppearanceChoice initialAppearance;
  final SalesRepository? salesRepository;
  final ReturnsRepository? returnsRepository;
  final CustomersRepository? customersRepository;
  final ReceivingRepository? receivingRepository;
  final SupplierPaymentsRepository? supplierPaymentsRepository;
  final ShiftsRepository? shiftsRepository;
  final ReportsRepository? reportsRepository;
  final BackupRepository? backupRepository;
  final StockAdjustmentsRepository? stockAdjustmentsRepository;
  final DashboardRepository? dashboardRepository;
  const MunshiApp({
    super.key,
    required this.access,
    this.appearance,
    this.initialAppearance = const AppearanceChoice(),
    this.salesRepository,
    this.returnsRepository,
    this.customersRepository,
    this.receivingRepository,
    this.supplierPaymentsRepository,
    this.shiftsRepository,
    this.reportsRepository,
    this.backupRepository,
    this.stockAdjustmentsRepository,
    this.dashboardRepository,
  });
  @override
  State<MunshiApp> createState() => _MunshiAppState();
}

class _MunshiAppState extends State<MunshiApp> with WidgetsBindingObserver {
  bool _dark = false;
  bool _appearanceSaving = false, _appearanceWarning = false;
  String? _activeFeature;
  final FocusNode _barcodeFocusNode = FocusNode(debugLabel: 'sales-barcode');
  @override
  void initState() {
    super.initState();
    _dark = widget.initialAppearance.dark;
    _appearanceWarning = !widget.initialAppearance.readable;
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    unawaited(widget.access.start());
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) widget.access.activity();
    return false;
  }

  Future<void> _toggleAppearance() async {
    if (_appearanceSaving) return;
    final next = !_dark;
    setState(() {
      _dark = next;
      _appearanceSaving = true;
    });
    var warning = false;
    try {
      await widget.appearance?.save(next);
    } catch (_) {
      warning = true;
    }
    if (mounted)
      setState(() {
        _appearanceSaving = false;
        _appearanceWarning = warning;
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_activeFeature != null) setState(() => _activeFeature = null);
      unawaited(widget.access.lock(automatic: true));
    }
  }

  @override
  void dispose() {
    _barcodeFocusNode.dispose();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    unawaited(widget.access.close());
    super.dispose();
  }

  void _openSalesAndFocusScan() {
    setState(() => _activeFeature = 'sales');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _barcodeFocusNode.requestFocus();
    });
  }

  void _openCore(VoidCallback action) {
    if (_activeFeature != null) setState(() => _activeFeature = null);
    action();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: widget.access,
    child: MaterialApp(
      title: S.app,
      debugShowCheckedModeBanner: false,
      theme: munshiTheme(Brightness.light),
      darkTheme: munshiTheme(Brightness.dark),
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      home: Listener(
        onPointerDown: (_) => widget.access.activity(),
        onPointerSignal: (_) => widget.access.activity(),
        child: BlocBuilder<AccessCubit, AccessState>(
          builder: (context, state) {
            final useShell =
                state.user != null &&
                state.page != AccessPage.code &&
                state.page != AccessPage.shopSetup;
            if (useShell) {
              final user = state.user!;
              final isManagerOrAdmin =
                  user.role == 'admin' || user.role == 'manager';
              final canSell = widget.salesRepository != null;
              final canReturn =
                  widget.returnsRepository != null && isManagerOrAdmin;
              final canCustomers = widget.customersRepository != null;
              final canReceive =
                  widget.receivingRepository != null && isManagerOrAdmin;
              final canPaySuppliers =
                  widget.supplierPaymentsRepository != null && isManagerOrAdmin;
              final canShifts = widget.shiftsRepository != null;
              final canReports =
                  widget.reportsRepository != null && isManagerOrAdmin;
              final canBackup =
                  widget.backupRepository != null && user.role == 'admin';
              final canStockAdj =
                  widget.stockAdjustmentsRepository != null && isManagerOrAdmin;
              final activeFeature = switch (_activeFeature) {
                'sales' when canSell => 'sales',
                'returns' when canReturn => 'returns',
                'customers' when canCustomers => 'customers',
                'receiving' when canReceive => 'receiving',
                'supplier_payments' when canPaySuppliers => 'supplier_payments',
                'shifts' when canShifts => 'shifts',
                'reports' when canReports => 'reports',
                'backup' when canBackup => 'backup',
                'stock_adjustments' when canStockAdj => 'stock_adjustments',
                _ => null,
              };
              final extraItems = <ShellNavItem>[
                if (canSell)
                  ShellNavItem(
                    id: 'sales',
                    label: S.salesTitle,
                    icon: Icons.point_of_sale_outlined,
                    selected: activeFeature == 'sales',
                    onTap: state.busy
                        ? null
                        : () => setState(() => _activeFeature = 'sales'),
                  ),
                if (canReturn)
                  ShellNavItem(
                    id: 'returns',
                    label: S.returnsTitle,
                    icon: Icons.assignment_return_outlined,
                    selected: activeFeature == 'returns',
                    onTap: state.busy
                        ? null
                        : () => setState(() => _activeFeature = 'returns'),
                  ),
                if (canCustomers)
                  ShellNavItem(
                    id: 'customers',
                    label: S.customersTitle,
                    icon: Icons.people_outline,
                    selected: activeFeature == 'customers',
                    onTap: state.busy
                        ? null
                        : () => setState(() => _activeFeature = 'customers'),
                  ),
                if (canReceive)
                  ShellNavItem(
                    id: 'receiving',
                    label: S.receivingTitle,
                    icon: Icons.move_to_inbox_outlined,
                    selected: activeFeature == 'receiving',
                    onTap: state.busy
                        ? null
                        : () => setState(() => _activeFeature = 'receiving'),
                  ),
                if (canPaySuppliers)
                  ShellNavItem(
                    id: 'supplier_payments',
                    label: S.supplierPaymentsTitle,
                    icon: Icons.payments_outlined,
                    selected: activeFeature == 'supplier_payments',
                    onTap: state.busy
                        ? null
                        : () => setState(
                            () => _activeFeature = 'supplier_payments',
                          ),
                  ),
                if (canShifts)
                  ShellNavItem(
                    id: 'shifts',
                    label: S.shiftsTitle,
                    icon: Icons.point_of_sale,
                    selected: activeFeature == 'shifts',
                    onTap: state.busy
                        ? null
                        : () => setState(() => _activeFeature = 'shifts'),
                  ),
                if (canReports)
                  ShellNavItem(
                    id: 'reports',
                    label: S.reportsTitle,
                    icon: Icons.assessment_outlined,
                    selected: activeFeature == 'reports',
                    onTap: state.busy
                        ? null
                        : () => setState(() => _activeFeature = 'reports'),
                  ),
                if (canStockAdj)
                  ShellNavItem(
                    id: 'stock_adjustments',
                    label: S.stockAdjustmentsTitle,
                    icon: Icons.fact_check_outlined,
                    selected: activeFeature == 'stock_adjustments',
                    onTap: state.busy
                        ? null
                        : () => setState(
                            () => _activeFeature = 'stock_adjustments',
                          ),
                  ),
              ];
              return DesktopShell(
                state: state,
                dark: _dark,
                appearanceSaving: _appearanceSaving,
                appearanceWarning: _appearanceWarning,
                onToggleAppearance: _toggleAppearance,
                onLock: () {
                  if (_activeFeature != null) {
                    setState(() => _activeFeature = null);
                  }
                  unawaited(widget.access.lock());
                },
                onWorkspace: () => _openCore(widget.access.showWorkspace),
                onCatalogue: () =>
                    _openCore(() => widget.access.openCatalogue()),
                onSuppliers: () =>
                    _openCore(() => widget.access.openSuppliers()),
                onAccounts: () => _openCore(() => widget.access.openAccounts()),
                onUsers: () => _openCore(() => widget.access.openUsers()),
                onBackups: () => _openCore(() => widget.access.openBackups()),
                extraPrimaryItems: extraItems,
                extraSecondaryItems: [
                  if (canBackup)
                    ShellNavItem(
                      id: 'backup',
                      label: S.backupRestoreTitle,
                      icon: Icons.health_and_safety_outlined,
                      selected: activeFeature == 'backup',
                      onTap: state.busy
                          ? null
                          : () => setState(() => _activeFeature = 'backup'),
                    ),
                ],
                activeFeatureId: activeFeature,
                onFocusScan: canSell && !state.busy
                    ? _openSalesAndFocusScan
                    : null,
                onBarcodeScanned: canSell && !state.busy
                    ? (_) => _openSalesAndFocusScan()
                    : null,
                functionKeyActions: state.busy
                    ? const {}
                    : {
                        LogicalKeyboardKey.f1: () =>
                            _openCore(widget.access.showWorkspace),
                        if (canSell)
                          LogicalKeyboardKey.f2: _openSalesAndFocusScan,
                        if (canReturn)
                          LogicalKeyboardKey.f3: () =>
                              setState(() => _activeFeature = 'returns'),
                        if (canCustomers)
                          LogicalKeyboardKey.f4: () =>
                              setState(() => _activeFeature = 'customers'),
                        if (canReceive)
                          LogicalKeyboardKey.f5: () =>
                              setState(() => _activeFeature = 'receiving'),
                        if (canPaySuppliers)
                          LogicalKeyboardKey.f6: () => setState(
                            () => _activeFeature = 'supplier_payments',
                          ),
                        if (canShifts)
                          LogicalKeyboardKey.f7: () =>
                              setState(() => _activeFeature = 'shifts'),
                        if (canReports)
                          LogicalKeyboardKey.f8: () =>
                              setState(() => _activeFeature = 'reports'),
                        if (canBackup)
                          LogicalKeyboardKey.f9: () =>
                              setState(() => _activeFeature = 'backup'),
                      },
                statusStrip: _StatusStrip(state: state),
                child: switch (activeFeature) {
                  'sales' => SalesView(
                    key: ValueKey(
                      'sales-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.salesRepository!,
                    actorId: user.id,
                    barcodeFocusNode: _barcodeFocusNode,
                  ),
                  'returns' => ReturnsView(
                    key: ValueKey(
                      'returns-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.returnsRepository!,
                    actorId: user.id,
                  ),
                  'customers' => CustomersView(
                    key: ValueKey(
                      'customers-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.customersRepository!,
                    actorId: user.id,
                    canWaive: isManagerOrAdmin,
                  ),
                  'receiving' => ReceivingView(
                    key: ValueKey(
                      'receiving-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.receivingRepository!,
                    actorId: user.id,
                  ),
                  'supplier_payments' => SupplierPaymentsView(
                    key: ValueKey(
                      'supplier-payments-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.supplierPaymentsRepository!,
                    actorId: user.id,
                  ),
                  'shifts' => ShiftsView(
                    key: ValueKey(
                      'shifts-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.shiftsRepository!,
                    actorId: user.id,
                    canManageMoney: isManagerOrAdmin,
                  ),
                  'reports' => ReportsView(
                    key: ValueKey(
                      'reports-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.reportsRepository!,
                    actorId: user.id,
                  ),
                  'backup' => BackupView(
                    key: ValueKey(
                      'backup-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.backupRepository!,
                    actorId: user.id,
                  ),
                  'stock_adjustments' => StockAdjustmentsView(
                    key: ValueKey(
                      'stock-adj-${widget.access.privacyGeneration}-${user.id}',
                    ),
                    repository: widget.stockAdjustmentsRepository!,
                    actorId: user.id,
                  ),
                  _ =>
                    state.page == AccessPage.workspace &&
                            widget.dashboardRepository != null
                        ? DashboardView(
                            key: ValueKey(
                              'dashboard-${widget.access.privacyGeneration}-${user.id}',
                            ),
                            repository: widget.dashboardRepository!,
                            actorId: user.id,
                            onOpenSales: canSell
                                ? _openSalesAndFocusScan
                                : null,
                            onOpenCustomers: canCustomers
                                ? () => setState(
                                    () => _activeFeature = 'customers',
                                  )
                                : null,
                            onOpenShifts: canShifts
                                ? () =>
                                      setState(() => _activeFeature = 'shifts')
                                : null,
                            onOpenBackup: canBackup
                                ? () =>
                                      setState(() => _activeFeature = 'backup')
                                : null,
                          )
                        : _page(state),
                },
              );
            }
            return Scaffold(
              appBar: AppBar(
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerLow,
                scrolledUnderElevation: 0,
                title: Text(
                  state.user?.shop?.name == null
                      ? S.app
                      : '${S.app} · ${state.user!.shop!.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  if (state.user != null)
                    TextButton.icon(
                      onPressed: () => widget.access.lock(),
                      icon: const Icon(Icons.lock_outline),
                      label: const Text(S.lock),
                    ),
                  IconButton(
                    tooltip: S.theme,
                    onPressed: _appearanceSaving ? null : _toggleAppearance,
                    icon: Icon(
                      _dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
              bottomNavigationBar: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_appearanceWarning)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 6,
                      ),
                      child: Text(
                        S.appearanceUnsaved,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  _StatusStrip(state: state),
                ],
              ),
              body: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Material(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: _page(state),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  Widget _page(AccessState state) => switch (state.page) {
    AccessPage.restore => RestoreView(
      key: ValueKey('restore-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.backups => LocalBackupsView(state: state),
    AccessPage.cleanupReview => CleanupReviewView(
      key: ValueKey(
        'cleanup-${widget.access.privacyGeneration}-${state.cleanupPlan?.id}',
      ),
      state: state,
    ),
    AccessPage.retention => RetentionView(
      key: ValueKey('retention-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.purchaseSource => PurchaseSourceView(state: state),
    AccessPage.supplierOpening => SupplierOpeningView(
      key: ValueKey('supplier-opening-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.supplierForm => SupplierFormView(
      key: ValueKey('supplier-form-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.suppliers => SuppliersView(
      key: ValueKey('suppliers-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.supplier => SupplierReviewView(state: state),
    AccessPage.supplierPurchase => SupplierPurchaseView(state: state),
    AccessPage.stockLoss => StockLossView(
      key: ValueKey('stock-loss-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.stockOpening => StockOpeningView(
      key: ValueKey('stock-opening-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.stock => StockReviewView(state: state),
    AccessPage.prices => SavedPriceView(
      key: ValueKey('prices-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.metadata => CatalogueMetadataView(
      key: ValueKey('metadata-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.productForm => ProductFormView(
      key: ValueKey('product-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.catalogue => CatalogueView(
      key: ValueKey('catalogue-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.users => UserManagementView(
      key: ValueKey('users-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.starting => const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 24),
        Text(S.opening),
      ],
    ),
    AccessPage.unavailable => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Heading(S.unavailable, S.unavailableHelp),
        FilledButton(
          onPressed: state.busy ? null : widget.access.start,
          child: Text(state.busy ? S.working : S.retry),
        ),
      ],
    ),
    AccessPage.code => _CodePage(key: const ValueKey('code'), state: state),
    AccessPage.workspace => _Workspace(
      key: const ValueKey('workspace'),
      state: state,
    ),
    AccessPage.shopSetup => _ShopForm(
      key: ValueKey('shop-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.openings => AccountSetupView(
      key: ValueKey('accounts-${widget.access.privacyGeneration}'),
      state: state,
    ),
    AccessPage.openingReview => AccountOpeningReview(
      key: ValueKey('opening-review-${widget.access.privacyGeneration}'),
      state: state,
    ),
    _ => _AccessForm(
      key: ValueKey('${state.page}-${widget.access.privacyGeneration}'),
      state: state,
    ),
  };
}

class _StatusStrip extends StatelessWidget {
  final AccessState state;
  const _StatusStrip({required this.state});
  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 24,
      runSpacing: 8,
      children: [
        Text(
          state.page == AccessPage.starting
              ? S.opening
              : (state.page == AccessPage.unavailable
                    ? S.storageUnavailable
                    : S.local),
        ),
        if (state.user != null)
          if (state.external?.enabled == true)
            Text(
              '${S.externalLast}: ${state.external?.lastSuccessUtc ?? S.externalNever} · ${S.externalUncertified}',
            )
          else
            Text(
              state.backups?.lastVerifiedUtc != null
                  ? '${S.backupVerified}: ${state.backups!.lastVerifiedUtc} · ${S.backupUnconfigured}'
                  : state.schedule?.lastSuccessUtc != null
                  ? '${S.scheduleLast}: ${state.schedule!.lastSuccessUtc} · ${S.backupUnconfigured}'
                  : S.backupUnconfigured,
              textAlign: TextAlign.end,
            ),
        if (state.user != null &&
            [
              'failed',
              'paused',
              'clock',
              'error',
              'running',
            ].contains(state.schedule?.phase))
          Text(
            S.scheduleWarning,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (state.user != null &&
            [
              'failed',
              'paused',
              'clock',
              'error',
              'running',
              'unavailable',
            ].contains(state.external?.phase))
          Text(
            S.externalWarning,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (state.user != null && state.cleanupAttention)
          Text(
            S.cleanupAttention,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  final String title, description;
  const _Heading(this.title, this.description);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      Text(description),
      const SizedBox(height: 20),
    ],
  );
}

class _Feedback extends StatelessWidget {
  final AccessState state;
  const _Feedback(this.state);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (state.error != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              S.message(state.error!),
              key: const ValueKey('error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ),
      if (state.notice != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(S.message(state.notice!)),
          ),
        ),
    ],
  );
}

String? _required(String? value) =>
    value == null || value.trim().isEmpty ? S.required : null;
String? _pin(String? value) =>
    RegExp(r'^\d{6,12}$').hasMatch(value ?? '') ? null : S.invalidPin;

Widget _field(
  String label,
  TextEditingController controller, {
  bool secret = false,
  bool recoverySecret = false,
  FocusNode? focusNode,
  bool autofocus = false,
  String? help,
  String? Function(String?)? validator,
  VoidCallback? submit,
  bool enabled = true,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      const SizedBox(height: 8),
      TextFormField(
        key: ValueKey(label),
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        obscureText: secret || recoverySecret,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        enabled: enabled,
        maxLength: secret ? 12 : (label == S.username ? 80 : null),
        keyboardType: secret ? TextInputType.number : TextInputType.text,
        textInputAction: submit == null
            ? TextInputAction.next
            : TextInputAction.done,
        decoration: InputDecoration(
          counterText: '',
          helperText: help,
          helperMaxLines: 3,
          errorMaxLines: 3,
        ),
        validator: validator ?? _required,
        onFieldSubmitted: (_) => submit?.call(),
      ),
    ],
  ),
);

class _AccessForm extends StatefulWidget {
  final AccessState state;
  const _AccessForm({super.key, required this.state});
  @override
  State<_AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends State<_AccessForm> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController(), _name = TextEditingController();
  final _pinController = TextEditingController(),
      _confirm = TextEditingController();
  final _code = TextEditingController();
  final _nameFocus = FocusNode(), _usernameFocus = FocusNode();
  final _pinFocus = FocusNode(),
      _confirmFocus = FocusNode(),
      _codeFocus = FocusNode();
  String? _usernameError(String? value) => widget.state.page == AccessPage.setup
      ? (RegExp(
              r'^[a-z][a-z0-9._-]{0,79}$',
            ).hasMatch((value ?? '').trim().toLowerCase())
            ? null
            : S.invalidUser)
      : _required(value);
  String? _confirmError(String? value) =>
      value == _pinController.text ? null : S.mismatch;
  void _focus(FocusNode node) {
    node.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && node.context != null) {
        unawaited(Scrollable.ensureVisible(node.context!, alignment: 0.3));
      }
    });
  }

  @override
  void dispose() {
    for (final c in [_username, _name, _pinController, _confirm, _code]) {
      c.clear();
      c.dispose();
    }
    for (final node in [
      _nameFocus,
      _usernameFocus,
      _pinFocus,
      _confirmFocus,
      _codeFocus,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.state.busy) return;
    if (!_form.currentState!.validate()) {
      final page = widget.state.page;
      final errors = <(FocusNode, String?)>[
        if (page == AccessPage.setup) (_nameFocus, _required(_name.text)),
        (_usernameFocus, _usernameError(_username.text)),
        if (page == AccessPage.recovery) (_codeFocus, _required(_code.text)),
        (_pinFocus, _pin(_pinController.text)),
        if (page != AccessPage.login)
          (_confirmFocus, _confirmError(_confirm.text)),
      ];
      _focus(errors.firstWhere((e) => e.$2 != null).$1);
      return;
    }
    final access = context.read<AccessCubit>();
    final pin = _pinController.text;
    final code = _code.text;
    final page = widget.state.page;
    // Clear secret controls immediately; in-flight values stay only in memory.
    _pinController.clear();
    _confirm.clear();
    _code.clear();
    switch (page) {
      case AccessPage.setup:
        await access.setup(_username.text, _name.text, pin);
      case AccessPage.login:
        await access.login(_username.text, pin);
      case AccessPage.recovery:
        await access.recover(_username.text, code, pin);
      default:
        break;
    }
    if (mounted && widget.state.error != null) {
      _focus(_pinFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final setup = state.page == AccessPage.setup;
    final recovery = state.page == AccessPage.recovery;
    final access = context.read<AccessCubit>();
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(
            setup ? S.setup : (recovery ? S.recovery : S.unlock),
            setup ? S.setupIntro : (recovery ? S.recoveryIntro : S.unlockIntro),
          ),
          if (setup)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(S.pilot),
            ),
          _Feedback(state),
          if (setup)
            _field(
              S.name,
              _name,
              autofocus: true,
              focusNode: _nameFocus,
              enabled: !state.busy,
            ),
          _field(
            S.username,
            _username,
            focusNode: _usernameFocus,
            autofocus: !setup,
            enabled: !state.busy,
            help: setup ? S.usernameHelp : null,
            validator: _usernameError,
          ),
          if (recovery) ...[
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text(S.recoveryCaution),
            ),
            _field(
              S.recoveryCode,
              _code,
              focusNode: _codeFocus,
              recoverySecret: true,
              enabled: !state.busy,
            ),
          ],
          _field(
            recovery ? S.newPin : S.pin,
            _pinController,
            focusNode: _pinFocus,
            secret: true,
            enabled: !state.busy,
            help: setup || recovery ? S.pinHelp : null,
            validator: _pin,
            submit: setup || recovery ? null : _submit,
          ),
          if (setup || recovery)
            _field(
              S.confirmPin,
              _confirm,
              focusNode: _confirmFocus,
              secret: true,
              enabled: !state.busy,
              validator: _confirmError,
              submit: _submit,
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: state.busy ? null : _submit,
            child: Text(
              state.busy
                  ? S.working
                  : (setup ? S.create : (recovery ? S.reset : S.unlock)),
            ),
          ),
          if (!setup)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextButton(
                onPressed: state.busy
                    ? null
                    : (recovery ? access.showLogin : access.showRecovery),
                child: Text(recovery ? S.back : S.recoverLink),
              ),
            ),
        ],
      ),
    );
  }
}

class _CodePage extends StatefulWidget {
  final AccessState state;
  const _CodePage({super.key, required this.state});
  @override
  State<_CodePage> createState() => _CodePageState();
}

class _CodePageState extends State<_CodePage> {
  bool _saved = false;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Heading(S.saveCode, S.codeIntro),
      DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            widget.state.code ?? '',
            key: const ValueKey('offline-code'),
            style: const TextStyle(
              fontSize: 18,
              fontFamily: 'Consolas',
              height: 1.6,
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      const Text(S.codeWarning),
      const SizedBox(height: 16),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _saved,
        onChanged: (v) => setState(() => _saved = v ?? false),
        title: const Text(S.savedCode),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _saved ? context.read<AccessCubit>().acknowledgeCode : null,
        child: const Text(S.continueLabel),
      ),
    ],
  );
}

class _Workspace extends StatefulWidget {
  final AccessState state;
  const _Workspace({super.key, required this.state});
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final _form = GlobalKey<FormState>();
  final _pinController = TextEditingController();
  @override
  void dispose() {
    _pinController.clear();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _rotate() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final pin = _pinController.text;
    _pinController.clear();
    await context.read<AccessCubit>().rotate(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          S.signedIn,
          '${state.user!.name} · ${S.role(state.user!.role)}',
        ),
        _Feedback(state),
        const Padding(
          padding: EdgeInsets.only(bottom: 20),
          child: Text(S.workspaceIntro),
        ),
        if (state.user!.shop != null && state.user!.role != 'admin')
          const Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: Text(S.accountSetupAdmin),
          ),
        if (state.user!.role == 'admin')
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  S.security,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                const Text(S.rotateIntro),
                const SizedBox(height: 20),
                _field(
                  S.pin,
                  _pinController,
                  secret: true,
                  validator: _pin,
                  enabled: !state.busy,
                  submit: _rotate,
                ),
                FilledButton(
                  onPressed: state.busy ? null : _rotate,
                  child: Text(state.busy ? S.working : S.rotate),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        const Text(S.lockedHelp),
      ],
    );
  }
}

class _ShopForm extends StatefulWidget {
  final AccessState state;
  const _ShopForm({super.key, required this.state});
  @override
  State<_ShopForm> createState() => _ShopFormState();
}

class _ShopFormState extends State<_ShopForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController();
  final _register = TextEditingController(text: S.mainRegister);
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode(),
      _registerFocus = FocusNode(),
      _cashFocus = FocusNode();
  String? _nameError(String? value) =>
      value == null || value.trim().isEmpty || value.trim().length > 160
      ? S.invalidShopName
      : null;
  String? _registerError(String? value) =>
      value == null || value.trim().isEmpty || value.trim().length > 80
      ? S.invalidRegisterName
      : null;
  String? _phoneError(String? value) =>
      (value ?? '').trim().length > 80 ? S.invalidContact : null;
  String? _cash;
  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _register.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _registerFocus.dispose();
    _cashFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.state.busy) return;
    if (!_form.currentState!.validate()) {
      final errors = <(FocusNode, String?)>[
        (_nameFocus, _nameError(_name.text)),
        (_phoneFocus, _phoneError(_phone.text)),
        (_registerFocus, _registerError(_register.text)),
        if (widget.state.drawers.isNotEmpty)
          (_cashFocus, _cash == null ? S.chooseDrawer : null),
      ];
      final node = errors.firstWhere((e) => e.$2 != null).$1;
      node.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && node.context != null)
          unawaited(Scrollable.ensureVisible(node.context!, alignment: 0.3));
      });
      return;
    }
    await context.read<AccessCubit>().saveShop(
      _name.text,
      _phone.text,
      _register.text,
      _cash,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading(S.shopSetup, S.shopSetupIntro),
          const Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: Text(S.shopDefaults),
          ),
          _Feedback(state),
          _field(
            S.shopName,
            _name,
            focusNode: _nameFocus,
            autofocus: true,
            enabled: !state.busy,
            validator: _nameError,
          ),
          _field(
            S.phone,
            _phone,
            focusNode: _phoneFocus,
            enabled: !state.busy,
            validator: _phoneError,
          ),
          _field(
            S.registerName,
            _register,
            focusNode: _registerFocus,
            enabled: !state.busy,
            validator: _registerError,
            submit: _submit,
          ),
          if (state.drawers.isNotEmpty) ...[
            const Text(S.cashDrawer),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const ValueKey('cash-drawer-choice'),
              focusNode: _cashFocus,
              initialValue: _cash,
              isExpanded: true,
              hint: const Text(S.chooseDrawer),
              items: [
                for (final drawer in state.drawers)
                  DropdownMenuItem(
                    value: drawer.id,
                    child: Text(drawer.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => setState(() => _cash = value),
              validator: (value) => value == null ? S.chooseDrawer : null,
            ),
          ] else
            const Text(S.newDrawerNote),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: state.busy ? null : _submit,
            child: Text(state.busy ? S.working : S.saveShop),
          ),
        ],
      ),
    );
  }
}
