import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/my_activity_screen.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/services/subscription_store.dart';
import 'package:wheels2drive/utils/local_listings_store.dart';
import 'package:wheels2drive/utils/watchlist_store.dart';
import 'package:wheels2drive/widgets/listing_image.dart';
import 'package:wheels2drive/widgets/live_auction_vehicle_card.dart';

void main() {
  late Map<String, dynamic> buyerVehicle;
  late Map<String, dynamic> sellerVehicle;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'isLoggedIn': true,
      'user_phone': '9876543210',
      'user_role': 'buyer',
      'user_name_9876543210': 'Test User',
    });

    await AuthService().login('9876543210');
    SubscriptionStore().resetSession();
    await SubscriptionStore().init('9876543210');

    final store = LocalListingsStore();
    store.pendingListings.clear();
    store.acceptedListings.clear();
    store.rejectedListings.clear();
    store.acceptedBids.clear();

    buyerVehicle = {
      'id': 'veh_buyer_1',
      'title': '2022 Hyundai Creta SX',
      'regNo': 'KA01AB1234',
      'location': 'Bengaluru',
      'city': 'Bengaluru',
      'price': 1000000,
      'currentBid': 1000000,
      'bidsPlaced': 0,
      'sellerPhone': '9999988888',
      'status': 'live',
      'endTime': DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    };
    sellerVehicle = {
      'id': 'veh_seller_1',
      'title': '2021 Honda City ZX',
      'regNo': 'TN09XY5678',
      'location': 'Chennai',
      'city': 'Chennai',
      'price': 900000,
      'currentBid': 900000,
      'bidsPlaced': 0,
      'sellerPhone': '9876543210',
      'phone': '9876543210',
      'status': 'live',
      'endTime': DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    };
    store.acceptedListings.addAll([buyerVehicle, sellerVehicle]);
    WatchlistStore().savedVehicleIds.clear();
  });

  Widget buildCardTestApp(Map<String, dynamic> vehicle, List<String> navigatedRoutes) {
    final router = GoRouter(
      initialLocation: '/browse',
      routes: [
        GoRoute(
          path: '/browse',
          builder: (context, state) => Scaffold(
            body: SingleChildScrollView(
              child: LiveAuctionVehicleCard(
                vehicle: vehicle,
                lightBlueGrey: const Color(0xFFEEF1F7),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/vehicle_detail/:id',
          builder: (context, state) {
            navigatedRoutes.add('/vehicle_detail/${state.pathParameters['id']}');
            return Scaffold(body: Text('Vehicle Detail ${state.pathParameters['id']}'));
          },
        ),
        GoRoute(
          path: '/inspection-report/:id',
          builder: (context, state) {
            navigatedRoutes.add('/inspection-report/${state.pathParameters['id']}');
            return Scaffold(body: Text('Inspection PDF ${state.pathParameters['id']}'));
          },
        ),
        GoRoute(
          path: '/listing-pdf/:id',
          builder: (context, state) {
            navigatedRoutes.add('/listing-pdf/${state.pathParameters['id']}');
            return Scaffold(body: Text('Listing PDF ${state.pathParameters['id']}'));
          },
        ),
        GoRoute(
          path: '/subscription',
          builder: (context, state) {
            navigatedRoutes.add('/subscription');
            return Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => context.pop(),
                ),
                title: const Text('Subscription Plans'),
              ),
              body: const Text('Subscription Plans Page'),
            );
          },
        ),
      ],
    );
    return MaterialApp.router(routerConfig: router);
  }

  testWidgets('Task 1: Buyer card clicks do NOT navigate; only Inspection opens PDF; Heart toggles Watchlist', (tester) async {
    final routes = <String>[];
    await tester.pumpWidget(buildCardTestApp(buyerVehicle, routes));
    await tester.pump();

    await tester.tap(find.byType(ListingImage));
    await tester.pumpAndSettle();
    expect(routes, isEmpty);

    await tester.tap(find.text('2022 Hyundai Creta SX'));
    await tester.pumpAndSettle();
    expect(routes, isEmpty);

    await tester.tap(find.text('Bengaluru'));
    await tester.pumpAndSettle();
    expect(routes, isEmpty);

    await tester.tap(find.byIcon(Icons.favorite_border));
    await tester.pump();
    expect(routes, isEmpty);
    expect(WatchlistStore().isSaved('veh_buyer_1'), isTrue);

    final inspectionBtn = find.text('Inspection');
    await tester.ensureVisible(inspectionBtn);
    await tester.tap(inspectionBtn);
    await tester.pumpAndSettle();
    expect(routes, ['/inspection-report/veh_buyer_1']);
  });

  testWidgets('Task 2: Seller card clicks do NOT navigate; only Inspection opens PDF', (tester) async {
    final routes = <String>[];
    await tester.pumpWidget(buildCardTestApp(sellerVehicle, routes));
    await tester.pump();

    await tester.tap(find.byType(ListingImage));
    await tester.pumpAndSettle();
    expect(routes, isEmpty);

    await tester.tap(find.text('2021 Honda City ZX'));
    await tester.pumpAndSettle();
    expect(routes, isEmpty);

    await tester.tap(find.text('Your listing'));
    await tester.pumpAndSettle();
    expect(routes, isEmpty);

    final inspectionBtn = find.text('Inspection');
    await tester.ensureVisible(inspectionBtn);
    await tester.tap(inspectionBtn);
    await tester.pumpAndSettle();
    expect(routes, ['/inspection-report/veh_seller_1']);
  });

  testWidgets('Task 3: Unsubscribed Place Bid shows message & Subscribe Now -> Subscription Plans; active subscriber bids normally', (tester) async {
    final routes = <String>[];
    await tester.pumpWidget(buildCardTestApp(buyerVehicle, routes));
    await tester.pump();

    final placeBidBtn = find.text('Place Bid');
    await tester.ensureVisible(placeBidBtn);
    await tester.tap(placeBidBtn);
    await tester.pumpAndSettle();

    expect(routes, isEmpty);
    expect(find.text('Please subscribe to a plan to participate in live auctions.'), findsOneWidget);
    expect(find.text('Subscribe Now'), findsOneWidget);

    await tester.tap(find.text('Subscribe Now'));
    await tester.pumpAndSettle();
    expect(routes, ['/subscription']);

    await SubscriptionStore().activate('9876543210', 'monthly');
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    final offerField = find.byType(TextField);
    await tester.ensureVisible(offerField);
    await tester.enterText(offerField, '1005000');
    await tester.pump();

    await tester.ensureVisible(placeBidBtn);
    await tester.tap(placeBidBtn);
    await tester.pump();

    expect(LocalListingsStore().acceptedBids.length, 1);
    expect(LocalListingsStore().acceptedBids.first['bidAmountNum'], 1005000);
  });

  testWidgets('Task 4: My Activity View Details opens Vehicle Details PDF (/listing-pdf/:id)', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final routes = <String>[];
    final router = GoRouter(
      initialLocation: '/my_activity',
      routes: [
        GoRoute(
          path: '/my_activity',
          builder: (context, state) => const MyActivityScreen(initialTab: 'listings'),
        ),
        GoRoute(
          path: '/listing-pdf/:id',
          builder: (context, state) {
            routes.add('/listing-pdf/${state.pathParameters['id']}');
            return Scaffold(body: Text('Vehicle Details PDF ${state.pathParameters['id']}'));
          },
        ),
        GoRoute(
          path: '/vehicle_detail/:id',
          builder: (context, state) {
            routes.add('/vehicle_detail/${state.pathParameters['id']}');
            return const Scaffold(body: Text('Vehicle Detail'));
          },
        ),
        GoRoute(
          path: '/inspection-report/:id',
          builder: (context, state) {
            routes.add('/inspection-report/${state.pathParameters['id']}');
            return const Scaffold(body: Text('Inspection PDF'));
          },
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    final viewDetailsBtn = find.text('View Details');
    expect(viewDetailsBtn, findsOneWidget);
    await tester.ensureVisible(viewDetailsBtn);
    await tester.tap(viewDetailsBtn);
    await tester.pumpAndSettle();

    expect(routes, ['/listing-pdf/veh_seller_1']);
    expect(find.text('Vehicle Details PDF veh_seller_1'), findsOneWidget);
  });

  testWidgets('Buyer My Activity View Vehicle opens 5-step Vehicle Details PDF (/listing-pdf/:id)', (tester) async {
    tester.view.physicalSize = const Size(470, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    LocalListingsStore().acceptedBids.add({
      'id': 'bid_test_1',
      'vehicleId': 'veh_buyer_1',
      'title': '2022 Hyundai Creta SX',
      'bidAmountNum': 1005000,
      'bidderUsername': '9876543210',
      'time': DateTime.now().toIso8601String(),
    });

    final routes = <String>[];
    final router = GoRouter(
      initialLocation: '/my_activity',
      routes: [
        GoRoute(
          path: '/my_activity',
          builder: (context, state) => const MyActivityScreen(initialTab: 'bids'),
        ),
        GoRoute(
          path: '/listing-pdf/:id',
          builder: (context, state) {
            routes.add('/listing-pdf/${state.pathParameters['id']}');
            return Scaffold(body: Text('Vehicle Details PDF ${state.pathParameters['id']}'));
          },
        ),
        GoRoute(
          path: '/vehicle_detail/:id',
          builder: (context, state) {
            routes.add('/vehicle_detail/${state.pathParameters['id']}');
            return const Scaffold(body: Text('Vehicle Detail'));
          },
        ),
        GoRoute(
          path: '/inspection-report/:id',
          builder: (context, state) {
            routes.add('/inspection-report/${state.pathParameters['id']}');
            return const Scaffold(body: Text('Inspection PDF'));
          },
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    final viewVehicleBtn = find.text('View Vehicle');
    expect(viewVehicleBtn, findsOneWidget);
    await tester.ensureVisible(viewVehicleBtn);
    await tester.tap(viewVehicleBtn);
    await tester.pumpAndSettle();

    expect(routes, ['/listing-pdf/veh_buyer_1']);
    expect(find.text('Vehicle Details PDF veh_buyer_1'), findsOneWidget);
  });
}
