import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

void main() {
  testWidgets(
    'persistent Windows desktop shell renders top status strip, left sidebar, main content, and switches existing screens',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'admin',
          'Synthetic Owner',
          'admin',
          shop: ShopProfile('Synthetic Kiryana', '', 'Main register', 'cash'),
        );
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();

      // Pre-login auth screen does not render the desktop sidebar.
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsNothing);

      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      // Signed-in session renders persistent top bar, top status strip, left sidebar, and main content area.
      expect(find.byKey(const ValueKey('desktop-top-bar')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop-top-status-strip')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop-main-content')),
        findsOneWidget,
      );

      // Single-User Owner Mode keeps User Management hidden from the sidebar.
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);
      expect(find.text(S.users), findsNothing);

      // Sidebar navigates to existing Products screen while staying persistent.
      await tester.tap(find.byKey(const ValueKey('nav-products')));
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.catalogue);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsOneWidget);

      // Sidebar navigates to Suppliers.
      await tester.tap(find.byKey(const ValueKey('nav-suppliers')));
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.suppliers);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsOneWidget);

      // Sidebar navigates to Money accounts.
      await tester.tap(find.byKey(const ValueKey('nav-accounts')));
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.openings);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsOneWidget);

      // Sidebar navigates to Backups.
      await tester.tap(find.byKey(const ValueKey('nav-backups')));
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.backups);
      expect(find.byKey(const ValueKey('desktop-sidebar')), findsOneWidget);

      // Sidebar returns to Workspace overview.
      await tester.tap(find.byKey(const ValueKey('nav-workspace')));
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.workspace);

      // Sidebar collapses and expands cleanly without errors.
      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('desktop-sidebar'))).width,
        68,
      );
      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('desktop-sidebar'))).width,
        208,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'desktop shell respects role visibility and fits 1093x614 scaled viewport without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1093, 614);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'cash',
          'Synthetic Cashier',
          'cashier',
          shop: ShopProfile('Synthetic Kiryana', '', 'Main register', 'cash'),
        );
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('cashier', '468135');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('nav-workspace')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-products')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-suppliers')), findsNothing);
      expect(find.byKey(const ValueKey('nav-accounts')), findsNothing);
      expect(find.byKey(const ValueKey('nav-backups')), findsNothing);
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
