import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/admin_approval_center_screen.dart';
import 'package:wheels2drive/screens/admin_clients_details_screen.dart';
import 'package:wheels2drive/screens/browse_vehicles_screen.dart';
import 'package:wheels2drive/screens/my_activity_screen.dart';
import 'package:wheels2drive/screens/notifications_screen.dart';
import 'package:wheels2drive/screens/post_vehicle_form_screen.dart';
import 'package:wheels2drive/screens/profile_screen.dart';
import 'package:wheels2drive/screens/subscription_plans_screen.dart';
import 'package:wheels2drive/screens/watchlist_screen.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/theme/app_theme.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'isLoggedIn': true,
      'user_phone': '9111111111',
      'user_name_9111111111': 'Janani',
      'user_email_9111111111': 'janani@example.com',
      'user_city_9111111111': 'Chennai',
      'kyc_uploaded_9111111111': true,
    });
    await AuthService().login('9111111111');
  });

  testWidgets('Mobile 393px: Client pages show top-left logo with page title beside it and without overflow', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final clientPages = <(Widget, String)>[
      (const BrowseVehiclesScreen(), 'Featured Live Lots'),
      (const WatchlistScreen(), 'Watchlist'),
      (const PostVehicleFormScreen(), 'Post or Sell'),
      (const NotificationsScreen(), 'Notifications'),
      (const ProfileScreen(), 'Profile'),
    ];

    for (final (page, expectedTitle) in clientPages) {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: page));
      await tester.pumpAndSettle();

      final logoFinder = find.byType(Image);
      expect(logoFinder, findsWidgets);
      final topLeft = tester.getTopLeft(logoFinder.first);
      expect(topLeft.dx, lessThan(40));
      expect(topLeft.dy, lessThan(60));
      final appBarTitleFinder = find.descendant(
        of: find.byType(AppBar),
        matching: find.text(expectedTitle),
      );
      expect(appBarTitleFinder, findsOneWidget);
      // Title must NOT appear again inside the scrollable body (no duplicate heading)
      if (expectedTitle == 'Featured Live Lots' ||
          expectedTitle == 'Notifications' ||
          expectedTitle == 'Profile') {
        expect(
          find.descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.text(expectedTitle),
          ),
          findsNothing,
        );
      }
      final titleTopLeft = tester.getTopLeft(appBarTitleFinder);
      expect(titleTopLeft.dx, greaterThan(topLeft.dx));
      expect(titleTopLeft.dy, lessThan(60));
      expect(find.text('Wheels2Drive'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Desktop 1280px: Client and Admin pages show 132x132 top-left logo and Watchlist has no extra small logo', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final desktopPages = <Widget>[
      const BrowseVehiclesScreen(),
      const WatchlistScreen(),
      const PostVehicleFormScreen(),
      const NotificationsScreen(),
      const ProfileScreen(),
      const MyActivityScreen(),
      const SubscriptionPlansScreen(),
      const AdminClientsDetailsScreen(),
      const AdminApprovalCenterScreen(),
    ];

    for (final page in desktopPages) {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: page));
      await tester.pumpAndSettle();

      final logoFinder = find.byType(Image).first;
      final size = tester.getSize(logoFinder);
      final topLeft = tester.getTopLeft(logoFinder);
      expect(size, const Size(132.0, 132.0));
      expect(topLeft.dy, lessThan(24));
      if (page is WatchlistScreen ||
          page is AdminClientsDetailsScreen ||
          page is AdminApprovalCenterScreen) {
        // Only the 1 large sidebar logo, no extra small logo in header
        expect(find.byType(Image), findsOneWidget);
      }
      expect(find.text('Wheels2Drive'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Mobile 393px: Admin pages show compact top-left logo in AdminAppBar without Wheels2Drive text', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final page in [const AdminClientsDetailsScreen(), const AdminApprovalCenterScreen()]) {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: page));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsWidgets);
      expect(find.text('Wheels2Drive'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
