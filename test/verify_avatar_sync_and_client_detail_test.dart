import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/admin_clients_details_screen.dart';
import 'package:wheels2drive/widgets/user_avatar.dart';
import 'package:wheels2drive/utils/blob_storage.dart';
import 'package:wheels2drive/utils/profile_storage_helper.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'registered_client_phones': ['9876543210'],
      'user_name_9876543210': 'Alexander Bartholomew Richardson',
      'user_email_9876543210': 'alexander.richardson@example.com',
      'user_city_9876543210': 'Bengaluru Metro City',
      'kyc_uploaded_9876543210': true,
      'client_blocked_9876543210': false,
    });

    // Seed mock KYC document
    final mockKyc = Uint8List.fromList([1, 2, 3, 4]);
    await BlobStorage().put('9876543210/kyc', mockKyc);
  });

  group('Fix 1: AdminClientsDetailsScreen Client Detail mobile responsiveness', () {
    for (final width in [320.0, 360.0, 393.0]) {
      testWidgets('No overflow stripes at ${width.toInt()}px in Client Detail and Header Row', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const MaterialApp(
          home: AdminClientsDetailsScreen(),
        ));
        await tester.pumpAndSettle();

        // Find the client card and tap to open detail view
        final clientCard = find.textContaining('Alexander Bartholomew');
        expect(clientCard, findsOneWidget);
        await tester.tap(clientCard);
        await tester.pumpAndSettle();

        // Verify we are in the detail view
        // 1. Header row
        expect(find.byIcon(Icons.arrow_back), findsOneWidget);
        expect(find.text('Block'), findsOneWidget); // Compact below 600px!
        expect(find.text('Block Client'), findsNothing); // Full label hidden on mobile!

        // 2. KYC Document Card
        await tester.scrollUntilVisible(
          find.text('KYC Document Uploaded'),
          100.0,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('KYC Document Uploaded'), findsOneWidget);
        expect(find.text('View Full Document'), findsOneWidget);
        expect(find.byType(Wrap), findsWidgets);

        // Verify zero overflow stripes / zero Flutter errors
        expect(tester.takeException(), isNull, reason: 'Overflow exception at ${width.toInt()}px');
      });
    }
  });

  group('Fix 2: UserAvatar sync, versioning, and cache invalidation', () {
    testWidgets('Shows fallback initial letter, updates on refresh, and reverts immediately on photo removal', (tester) async {
      const phone = '9988776655';
      const name = 'Janani Kumar';
      final normPhone = ProfileStorageHelper.normalizePhone(phone);

      // 1. Initial state: No photo -> Shows 'J'
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(
            child: UserAvatar(phone, name, size: 40),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('J'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      // 2. Simulate photo added to BlobStorage
      // 1x1 transparent PNG bytes
      final dummyPng = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82
      ]);

      await BlobStorage().put('$normPhone/avatar', dummyPng);
      await ProfileStorageHelper.setHasProfilePhoto(phone, true);

      // Trigger refresh
      UserAvatar.refresh(phone);
      await tester.pump();
      await tester.pumpAndSettle();

      // Now Image is displayed, fallback text is gone
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('J'), findsNothing);

      // 3. Simulate photo removal
      await BlobStorage().delete('$normPhone/avatar');
      await BlobStorage().delete('$phone/avatar');
      await ProfileStorageHelper.setHasProfilePhoto(phone, false);

      // Trigger refresh
      UserAvatar.refresh(phone);
      await tester.pump();
      await tester.pumpAndSettle();

      // Immediately shows fallback initial letter 'J' everywhere!
      expect(find.byType(Image), findsNothing);
      expect(find.text('J'), findsOneWidget);

      // 4. Verify after simulated restart / reload
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(
            child: UserAvatar(phone, name, size: 40),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsNothing);
      expect(find.text('J'), findsOneWidget);
    });
  });
}
