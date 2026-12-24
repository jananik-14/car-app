import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/services/subscription_store.dart';
import 'package:wheels2drive/theme/app_theme.dart';
import 'package:wheels2drive/utils/blob_storage.dart';
import 'package:wheels2drive/utils/local_listings_store.dart';
import 'package:wheels2drive/widgets/buyer_vehicle_gallery_dialog.dart';
import 'package:wheels2drive/widgets/listing_image.dart';
import 'package:wheels2drive/widgets/live_auction_vehicle_card.dart';

final Uint8List _validPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  late Map<String, dynamic> testVehicle;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AuthService().login('9111111111');
    SubscriptionStore().resetSession();
    await SubscriptionStore().init('9111111111');

    final store = LocalListingsStore();
    store.acceptedListings.clear();
    store.acceptedBids.clear();

    // Seed all 6 Post/Sell photo slots (0..4 vehicle views, 5 RC document)
    for (int i = 0; i <= 5; i++) {
      await BlobStorage().put('9999988888/veh_gal_1/photo_$i', _validPng);
    }

    testVehicle = {
      'id': 'veh_gal_1',
      'title': '2022 Hyundai Creta SX',
      'regNo': 'KA01AB1234',
      'location': 'Bengaluru',
      'price': 1000000,
      'currentBid': 1000000,
      'bidsPlaced': 0,
      'sellerPhone': '9999988888',
      'status': 'live',
      'endTime': DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    };
    store.acceptedListings.add(testVehicle);
  });

  for (final size in [const Size(600, 852), const Size(1280, 900)]) {
    testWidgets('Buyer gallery works pre & post subscription, excludes RC, and keeps Place Bid restriction at ${size.width.toInt()}px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: LiveAuctionVehicleCard(
                vehicle: testVehicle,
                lightBlueGrey: const Color(0xFFEEF1F7),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Before subscription: tap vehicle image -> opens gallery with 5 vehicle photos, NO RC
      await tester.tap(find.byType(ListingImage));
      await tester.pumpAndSettle();

      expect(find.byType(BuyerVehicleGalleryDialog), findsOneWidget);
      expect(find.text('Photo 1 of 5: Front View'), findsOneWidget);
      expect(find.textContaining('RC'), findsNothing);
      expect(find.textContaining('Photo 6'), findsNothing);

      // Navigate through thumbnails to verify all 5 vehicle categories & absence of RC
      final thumbnails = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(GestureDetector),
      );
      expect(thumbnails, findsNWidgets(5));

      await tester.tap(thumbnails.at(4));
      await tester.pumpAndSettle();
      expect(find.text('Photo 5 of 5: Engine & Tyres'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // 2. Before subscription: Place Bid still blocked
      final placeBidBtn = find.text('Place Bid');
      await tester.ensureVisible(placeBidBtn);
      await tester.tap(placeBidBtn);
      await tester.pumpAndSettle();
      expect(find.text('Please subscribe to a plan to participate in live auctions.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // 3. After subscription: gallery still works & excludes RC; Place Bid works
      await SubscriptionStore().activate('9111111111', 'monthly');
      await tester.pump();

      await tester.ensureVisible(find.byType(ListingImage));
      await tester.tap(find.byType(ListingImage));
      await tester.pumpAndSettle();
      expect(find.text('Photo 1 of 5: Front View'), findsOneWidget);
      expect(find.textContaining('RC'), findsNothing);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1005000');
      await tester.pump();
      await tester.ensureVisible(placeBidBtn);
      await tester.tap(placeBidBtn);
      await tester.pump();
      expect(LocalListingsStore().acceptedBids.length, 1);
      if (size.width >= 600) {
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Gallery renders cleanly at 393px mobile width and shows unavailable message when a photo is missing', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await BlobStorage().delete('9999988888/veh_gal_1/photo_1');
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: BuyerVehicleGalleryDialog(vehicle: testVehicle),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Navigate to Rear View (index 1) via thumbnail tap
    await tester.tap(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(GestureDetector),
      ).at(1),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Photo 2 of 5: Rear View'), findsOneWidget);
    expect(find.text('Image unavailable for Rear View'), findsOneWidget);
  });
}
