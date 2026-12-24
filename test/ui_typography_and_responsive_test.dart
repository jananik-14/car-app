import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/browse_vehicles_screen.dart';
import 'package:wheels2drive/screens/notifications_screen.dart';
import 'package:wheels2drive/screens/otp_verification_screen.dart';
import 'package:wheels2drive/screens/profile_creation_screen.dart';
import 'package:wheels2drive/screens/profile_screen.dart';
import 'package:wheels2drive/screens/watchlist_screen.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/services/client_notification_store.dart';
import 'package:wheels2drive/theme/app_theme.dart';
import 'package:wheels2drive/utils/local_listings_store.dart';
import 'package:wheels2drive/utils/profile_storage_helper.dart';

void main() {
  const widths = [320.0, 375.0, 393.0, 430.0, 768.0, 1280.0, 1920.0];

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
    await ProfileStorageHelper.saveProfileField('9111111111', 'user_name', 'Janani');
    LocalListingsStore().acceptedListings.clear();
    ClientNotificationStore().clearAllFor('9111111111');
    ClientNotificationStore().addNotification(
      'Your bid on 2022 Hyundai Creta SX was placed',
      'bid',
      '9111111111',
    );
  });

  for (final width in widths) {
    testWidgets('Live Auctions empty search & no Gurugram Hub renders cleanly at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const BrowseVehiclesScreen(),
      ));
      await tester.pump();

      expect(find.text('Featured Live Lots'), findsOneWidget);
      expect(find.text('Gurugram Hub'), findsNothing);

      // Type non-matching search query
      await tester.enterText(find.byType(TextField), 'zzzznonexistent');
      await tester.pump();

      expect(find.text('No Results Found'), findsOneWidget);
      expect(
        find.text("We couldn't find any vehicles matching your search. Try a different keyword."),
        findsOneWidget,
      );

      // Clear search query
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.text('No Results Found'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Watchlist, Notifications, and Profile render cleanly without overflow at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const WatchlistScreen(),
      ));
      await tester.pump();
      expect(find.text('Watchlist'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const NotificationsScreen(),
      ));
      await tester.pump();
      expect(find.text('Notifications'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ProfileScreen(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 393.0, 1280.0]) {
    testWidgets('OtpVerificationScreen and ProfileCreationScreen render cleanly at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const OtpVerificationScreen(phoneNumber: '9111111111'),
      ));
      await tester.pump();

      expect(find.text('Verify Your Number'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(4));
      expect(find.text('Verify OTP'), findsOneWidget);
      expect(find.text('Resend code in 00:30'), findsOneWidget);
      expect(find.textContaining('Test OTP'), findsNothing);
      expect(find.text('1234'), findsNothing);
      final otpLogoSize = tester.getSize(find.byType(Image).first);
      expect(otpLogoSize.width, 132.0); // 150 container - 16 padding - 2 border
      expect(otpLogoSize.height, 132.0);
      final backTopLeft = tester.getTopLeft(find.byIcon(Icons.arrow_back));
      expect(backTopLeft.dx, lessThan(48));
      expect(backTopLeft.dy, lessThan(60));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ProfileCreationScreen(),
      ));
      await tester.pump();

      expect(find.text('Complete Your Profile'), findsOneWidget);
      expect(find.text('Please provide your details to get started.'), findsOneWidget);
      expect(find.text('Complete Profile'), findsOneWidget);
      final profileLogoSize = tester.getSize(find.byType(Image).first);
      expect(profileLogoSize.width, 132.0); // 150 container - 16 padding - 2 border
      expect(profileLogoSize.height, 132.0);
      expect(tester.takeException(), isNull);
    });
  }
}
