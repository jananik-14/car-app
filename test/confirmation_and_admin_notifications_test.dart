import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/admin_notifications_screen.dart';
import 'package:wheels2drive/screens/confirmation_screen.dart';
import 'package:wheels2drive/services/admin_notification_store.dart';
import 'package:wheels2drive/theme/app_theme.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    AdminNotificationStore().notifications.clear();
  });

  for (final size in [const Size(393, 852), const Size(1280, 900)]) {
    testWidgets('ConfirmationScreen (listing) renders professionally and navigates to /browse at ${size.width.toInt()}px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final visited = <String>[];
      final router = GoRouter(
        initialLocation: '/confirmation/listing',
        routes: [
          GoRoute(
            path: '/confirmation/:type',
            builder: (context, state) => ConfirmationScreen(type: state.pathParameters['type']!),
          ),
          GoRoute(
            path: '/browse',
            builder: (context, state) {
              visited.add('/browse');
              return const Scaffold(body: Text('Live Auctions'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Listing Confirmation'), findsOneWidget);
      expect(find.text('Vehicle Submitted Successfully!'), findsOneWidget);
      expect(find.text('Pending Admin Approval'), findsOneWidget);
      expect(find.textContaining('Reference No: #W24-'), findsOneWidget);
      expect(find.textContaining('within 2 hours'), findsOneWidget);
      expect(find.text('Go to Dashboard'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Go to Dashboard'));
      await tester.pumpAndSettle();
      expect(visited, ['/browse']);
    });

    testWidgets('AdminNotificationsScreen combines client registration and login into one card at ${size.width.toInt()}px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AdminNotificationStore().addNotification('Client login: jan logged in', 'login');
      AdminNotificationStore().addNotification('New client registered: jan', 'client');
      AdminNotificationStore().addNotification('New listing submitted: 2022 Creta', 'listing', relatedItemId: 'veh_1');

      final visited = <String>[];
      final router = GoRouter(
        initialLocation: '/admin/notifications',
        routes: [
          GoRoute(
            path: '/admin/notifications',
            builder: (context, state) => const AdminNotificationsScreen(),
          ),
          GoRoute(
            path: '/admin',
            builder: (context, state) {
              visited.add('/admin');
              return const Scaffold(body: Text('Admin Home'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();

      // Original 3 records remain preserved in the store
      expect(AdminNotificationStore().notifications.length, 3);

      // UI displays combined card instead of separate login/registration cards
      expect(find.text('Client Activity: jan'), findsOneWidget);
      expect(find.text('New client registered and logged in'), findsOneWidget);
      expect(find.text('Client login: jan logged in'), findsNothing);
      expect(find.text('New client registered: jan'), findsNothing);

      // Unrelated listing notification remains separate
      expect(find.text('New listing submitted: 2022 Creta'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Tapping combined card preserves navigation to /admin
      await tester.tap(find.text('Client Activity: jan'));
      await tester.pumpAndSettle();
      expect(visited, ['/admin']);
    });
  }
}
