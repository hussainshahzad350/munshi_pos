import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../access_cubit.dart';
import '../../feature_flags.dart';
import '../../strings.dart';
import 'barcode_shortcuts.dart';

/// Navigation item rendered in the persistent desktop sidebar.
///
/// Phase C–E feature modules under `lib/features/<name>/` can register
/// additional items via [DesktopShell.extraPrimaryItems] without modifying
/// [AccessCubit] or [SqliteAccessRepository].
class ShellNavItem {
  final String id;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  const ShellNavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
}

/// Persistent Windows desktop shell for signed-in Munshi POS sessions:
/// - Top bar + top status strip (brand, operator, theme/lock, live backup/storage status)
/// - Collapsible left sidebar navigation wired to existing views & future feature modules
/// - Scrollable main content canvas
class DesktopShell extends StatefulWidget {
  final AccessState state;
  final bool dark;
  final bool appearanceSaving;
  final bool appearanceWarning;
  final VoidCallback onToggleAppearance;
  final VoidCallback onLock;
  final VoidCallback onWorkspace;
  final VoidCallback onCatalogue;
  final VoidCallback onSuppliers;
  final VoidCallback onAccounts;
  final VoidCallback onUsers;
  final VoidCallback onBackups;
  final Widget statusStrip;
  final Widget child;
  final List<ShellNavItem> extraPrimaryItems;
  final List<ShellNavItem> extraSecondaryItems;
  final String? activeFeatureId;
  final Map<LogicalKeyboardKey, VoidCallback> functionKeyActions;
  final VoidCallback? onFocusScan;
  final ValueChanged<String>? onBarcodeScanned;

  const DesktopShell({
    super.key,
    required this.state,
    required this.dark,
    required this.appearanceSaving,
    required this.appearanceWarning,
    required this.onToggleAppearance,
    required this.onLock,
    required this.onWorkspace,
    required this.onCatalogue,
    required this.onSuppliers,
    required this.onAccounts,
    required this.onUsers,
    required this.onBackups,
    required this.statusStrip,
    required this.child,
    this.extraPrimaryItems = const [],
    this.extraSecondaryItems = const [],
    this.activeFeatureId,
    this.functionKeyActions = const {},
    this.onFocusScan,
    this.onBarcodeScanned,
  });

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  bool _collapsed = false;

  static const _cataloguePages = {
    AccessPage.catalogue,
    AccessPage.productForm,
    AccessPage.metadata,
    AccessPage.prices,
    AccessPage.stock,
    AccessPage.stockOpening,
    AccessPage.stockLoss,
  };

  static const _supplierPages = {
    AccessPage.suppliers,
    AccessPage.supplier,
    AccessPage.supplierPurchase,
    AccessPage.supplierForm,
    AccessPage.supplierOpening,
    AccessPage.purchaseSource,
  };

  static const _accountPages = {AccessPage.openings, AccessPage.openingReview};

  static const _backupPages = {
    AccessPage.backups,
    AccessPage.retention,
    AccessPage.cleanupReview,
    AccessPage.restore,
  };

  List<ShellNavItem> _primaryItems() {
    final user = widget.state.user!;
    final busy = widget.state.busy;
    final page = widget.state.page;
    final role = user.role;
    final coreActive = widget.activeFeatureId == null;
    return [
      ShellNavItem(
        id: 'workspace',
        label: S.workspace,
        icon: Icons.home_outlined,
        selected: coreActive && page == AccessPage.workspace,
        onTap: busy ? null : widget.onWorkspace,
      ),
      ShellNavItem(
        id: 'products',
        label: S.products,
        icon: Icons.inventory_2_outlined,
        selected: coreActive && _cataloguePages.contains(page),
        onTap: busy ? null : widget.onCatalogue,
      ),
      if (role == 'admin' || role == 'manager')
        ShellNavItem(
          id: 'suppliers',
          label: S.suppliers,
          icon: Icons.local_shipping_outlined,
          selected: coreActive && _supplierPages.contains(page),
          onTap: busy ? null : widget.onSuppliers,
        ),
      if (user.shop != null && role == 'admin')
        ShellNavItem(
          id: 'accounts',
          label: S.accounts,
          icon: Icons.account_balance_wallet_outlined,
          selected: coreActive && _accountPages.contains(page),
          onTap: busy ? null : widget.onAccounts,
        ),
      if (kEnableMultiUserUi && role == 'admin')
        ShellNavItem(
          id: 'users',
          label: S.users,
          icon: Icons.manage_accounts_outlined,
          selected: coreActive && page == AccessPage.users,
          onTap: busy ? null : widget.onUsers,
        ),
      ...widget.extraPrimaryItems,
    ];
  }

  List<ShellNavItem> _secondaryItems() {
    final user = widget.state.user!;
    final busy = widget.state.busy;
    final page = widget.state.page;
    final coreActive = widget.activeFeatureId == null;
    return [
      if (user.role == 'admin')
        ShellNavItem(
          id: 'backups',
          label: S.backups,
          icon: Icons.backup_outlined,
          selected: coreActive && _backupPages.contains(page),
          onTap: busy ? null : widget.onBackups,
        ),
      ...widget.extraSecondaryItems,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final user = widget.state.user!;
    final shopName = user.shop?.name;
    final primaryItems = _primaryItems();
    final secondaryItems = _secondaryItems();

    return DesktopShortcutHost(
      functionKeyActions: widget.functionKeyActions,
      onFocusScan: widget.onFocusScan,
      onBarcodeScanned: widget.onBarcodeScanned,
      child: Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top bar (58 px reference geometry per DESIGN.md)
          Container(
            key: const ValueKey('desktop-top-bar'),
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: scheme.outline)),
            ),
            child: Row(
              children: [
                IconButton(
                  key: const ValueKey('sidebar-toggle'),
                  tooltip: _collapsed
                      ? S.expandNavigation
                      : S.collapseNavigation,
                  onPressed: () => setState(() => _collapsed = !_collapsed),
                  icon: Icon(_collapsed ? Icons.menu : Icons.menu_open),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'M',
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    shopName == null ? S.app : '${S.app} · $shopName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  flex: 0,
                  child: Text(
                    '${user.name} · ${S.role(user.role)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: widget.onLock,
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const Text(S.lock),
                ),
                IconButton(
                  tooltip: S.theme,
                  onPressed: widget.appearanceSaving
                      ? null
                      : widget.onToggleAppearance,
                  icon: Icon(
                    widget.dark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                ),
              ],
            ),
          ),
          // Persistent top status strip (storage, backup, schedule & appearance alerts)
          Container(
            key: const ValueKey('desktop-top-status-strip'),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: scheme.outline)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.appearanceWarning)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 6,
                    ),
                    child: Text(
                      S.appearanceUnsaved,
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                widget.statusStrip,
              ],
            ),
          ),
          // Persistent left sidebar + main content area
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  key: const ValueKey('desktop-sidebar'),
                  width: _collapsed ? 68 : 208,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    border: Border(right: BorderSide(color: scheme.outline)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final item in primaryItems)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: _SidebarButton(
                                      item: item,
                                      collapsed: _collapsed,
                                      dark: dark,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (secondaryItems.isNotEmpty) ...[
                          Divider(color: scheme.outline, height: 20),
                          for (final item in secondaryItems)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: _SidebarButton(
                                item: item,
                                collapsed: _collapsed,
                                dark: dark,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    key: const ValueKey('desktop-main-content'),
                    color: scheme.surface,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                widget.activeFeatureId == null &&
                                    widget.state.page == AccessPage.workspace
                                ? 720
                                : 1080,
                          ),
                          child: Material(
                            color: scheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              side: BorderSide(color: scheme.outline),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: widget.child,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _SidebarButton extends StatelessWidget {
  final ShellNavItem item;
  final bool collapsed;
  final bool dark;

  const _SidebarButton({
    required this.item,
    required this.collapsed,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectionBg = Color(dark ? 0xFF213B36 : 0xFFE6F2EE);
    final selectionFg = Color(dark ? 0xFFA7D9CA : 0xFF0F5C4D);

    final button = OutlinedButton(
      key: ValueKey('nav-${item.id}'),
      onPressed: item.onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: EdgeInsets.symmetric(
          horizontal: collapsed ? 0 : 12,
          vertical: 10,
        ),
        alignment: collapsed ? Alignment.center : Alignment.centerLeft,
        backgroundColor: item.selected ? selectionBg : Colors.transparent,
        foregroundColor: item.selected ? selectionFg : scheme.onSurface,
        side: item.selected
            ? BorderSide(color: selectionFg.withValues(alpha: 0.35))
            : BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: collapsed
          ? Icon(item.icon, size: 20)
          : Row(
              children: [
                Icon(item.icon, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: item.selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
    );

    return collapsed ? Tooltip(message: item.label, child: button) : button;
  }
}
