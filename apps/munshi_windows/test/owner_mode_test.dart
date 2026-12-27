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
    'Single-User Owner Mode hides User Management from navigation while keeping Owner session and backend route intact',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      expect(kEnableMultiUserUi, isFalse);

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

      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      // Active Owner user_id remains stamped on the signed-in session.
      expect(access.state.page, AccessPage.workspace);
      expect(access.state.user?.id, 'admin');
      expect(access.state.user?.role, 'admin');

      // User Management is hidden from navigation when kEnableMultiUserUi is false.
      expect(find.text(S.users), findsNothing);

      // Core owner navigation targets remain visible.
      expect(find.text(S.products), findsOneWidget);
      expect(find.text(S.suppliers), findsOneWidget);
      expect(find.text(S.accounts), findsOneWidget);
      expect(find.text(S.backups), findsOneWidget);

      // Underlying multi-user screen/route remains preserved (UI-only flag).
      await access.openUsers();
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.users);
      expect(find.text(S.users), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
