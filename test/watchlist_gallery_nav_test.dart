import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/vehicle_detail_screen.dart';
import 'package:wheels2drive/screens/watchlist_screen.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/services/subscription_store.dart';
import 'package:wheels2drive/theme/app_theme.dart';
import 'package:wheels2drive/utils/blob_storage.dart';
import 'package:wheels2drive/utils/local_listings_store.dart';
import 'package:wheels2drive/utils/watchlist_store.dart';
import 'package:wheels2drive/widgets/app_sidebar.dart';
import 'package:wheels2drive/widgets/buyer_vehicle_gallery_dialog.dart';
import 'package:wheels2drive/widgets/listing_image.dart';
import 'package:wheels2drive/widgets/live_auction_vehicle_card.dart';
import 'package:wheels2drive/widgets/responsive_nav_scaffold.dart';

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
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AuthService().login('9111111111');
    SubscriptionStore().resetSession();
    await SubscriptionStore().init('9111111111');

    WatchlistStore().savedVehicleIds.clear();
    final store = LocalListingsStore();
    store.acceptedListings.clear();
    store.acceptedBids.clear();

    for (int i = 0; i <= 5; i++) {
      await BlobStorage().put('9999988888/veh_watch_1/photo_$i', _validPng);
    }

    store.acceptedListings.add({
      'id': 'veh_watch_1',
      'title': '2023 Tata Nexon XZ+',
      'regNo': 'KA05MN9999',
      'location': 'Bengaluru',
      'city': 'Bengaluru',
      'price': 950000,
      'currentBid': 950000,
      'bidsPlaced': 0,
      'sellerPhone': '9999988888',
      'status': 'live',
      'kilometersDriven': '12000',
      'transmission': 'Automatic',
      'owner': '1st Owner',
      'endTime': DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    });
  });

  GoRouter buildTestRouter(Map<String, dynamic> vehicle) {
    return GoRouter(
      initialLocation: '/browse',
      routes: [
        GoRoute(
          path: '/browse',
          builder: (context, state) => ResponsiveNavScaffold(
            currentIndex: 0,
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: 560,
                child: LiveAuctionVehicleCard(
                  vehicle: vehicle,
                  lightBlueGrey: const Color(0xFFF1F5F9),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/watchlist',
          builder: (context, state) => const WatchlistScreen(),
        ),
        GoRoute(
          path: '/vehicle_detail/:id',
          builder: (context, state) => VehicleDetailScreen(
            vehicleId: state.pathParameters['id']!,
          ),
        ),
      ],
    );
  }

  for (final size in [const Size(599, 852), const Size(1280, 900)]) {
    testWidgets(
      'Live Auctions -> Watchlist image opens gallery, heart toggles watchlist, and route highlight is accurate at ${size.width.toInt()}px',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final router = buildTestRouter(LocalListingsStore().acceptedListings.first);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        // 1. On Live Auctions: verify highlight on Live Auctions
        if (size.width >= 600) {
          final sidebar = tester.widget<AppSidebar>(find.byType(AppSidebar));
          expect(sidebar.currentIndex, 0);
        } else {
          final nav = tester.widget<BottomNavigationBar>(
            find.byType(BottomNavigationBar),
          );
          expect(nav.currentIndex, 0);
        }

        // 2. Click heart on Live Auctions -> adds to Watchlist without opening gallery or details
        await tester.tap(
          find.descendant(
            of: find.byType(LiveAuctionVehicleCard),
            matching: find.byIcon(Icons.favorite_border),
          ).first,
        );
        await tester.pump();
        expect(WatchlistStore().isSaved('veh_watch_1'), isTrue);
        expect(find.byType(BuyerVehicleGalleryDialog), findsNothing);
        expect(find.byType(VehicleDetailScreen), findsNothing);

        // 3. Click car image on Live Auctions -> opens BuyerVehicleGalleryDialog
        await tester.tap(find.byType(ListingImage).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(BuyerVehicleGalleryDialog), findsOneWidget);
        expect(find.byType(VehicleDetailScreen), findsNothing);

        // Close gallery
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(BuyerVehicleGalleryDialog), findsNothing);

        // 4. Navigate to Watchlist
        router.go('/watchlist');
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();

        // Verify Watchlist is highlighted (index 1) and NOT Live Auctions (index 0)
        if (size.width >= 600) {
          final sidebar = tester.widget<AppSidebar>(find.byType(AppSidebar));
          expect(sidebar.currentIndex, 1);
        } else {
          final nav = tester.widget<BottomNavigationBar>(
            find.byType(BottomNavigationBar),
          );
          expect(nav.currentIndex, 1);
        }

        // 5. Click car image in Watchlist -> opens BuyerVehicleGalleryDialog (NOT VehicleDetailScreen)
        await tester.tap(find.byType(ListingImage).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(BuyerVehicleGalleryDialog), findsOneWidget);
        expect(find.byType(VehicleDetailScreen), findsNothing);
        expect(find.text('Photo 1 of 5: Front View'), findsOneWidget);

        // Close gallery and confirm Watchlist highlight is still index 1
        await tester.tap(find.byIcon(Icons.close));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(BuyerVehicleGalleryDialog), findsNothing);
        if (size.width >= 600) {
          final sidebar = tester.widget<AppSidebar>(find.byType(AppSidebar));
          expect(sidebar.currentIndex, 1);
        } else {
          final nav = tester.widget<BottomNavigationBar>(
            find.byType(BottomNavigationBar),
          );
          expect(nav.currentIndex, 1);
        }

        // 6. Click heart in Watchlist -> removes vehicle without opening gallery or details
        await tester.tap(
          find.descendant(
            of: find.byType(WatchlistScreen),
            matching: find.byIcon(Icons.favorite),
          ).first,
        );
        await tester.pump();
        expect(WatchlistStore().isSaved('veh_watch_1'), isFalse);
        expect(find.byType(BuyerVehicleGalleryDialog), findsNothing);
        expect(find.byType(VehicleDetailScreen), findsNothing);
      },
    );
  }
}
