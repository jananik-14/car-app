import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/config/app_config.dart';
import 'package:wheels2drive/router/app_router.dart';
import 'package:wheels2drive/screens/otp_verification_screen.dart';
import 'package:wheels2drive/screens/profile_creation_screen.dart';
import 'package:wheels2drive/screens/terms_conditions_screen.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/utils/profile_storage_helper.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AuthService().logout();
  });

  Widget buildFlowApp({required String phone, List<String>? visitedRoutes}) {
    final routes = visitedRoutes ?? <String>[];
    final router = GoRouter(
      initialLocation: '/otp',
      routes: [
        GoRoute(
          path: '/otp',
          builder: (context, state) {
            routes.add('/otp');
            return OtpVerificationScreen(phoneNumber: phone);
          },
        ),
        GoRoute(
          path: '/profile_creation',
          builder: (context, state) {
            routes.add('/profile_creation');
            return const ProfileCreationScreen();
          },
        ),
        GoRoute(
          path: '/terms',
          builder: (context, state) {
            routes.add('/terms');
            return const TermsConditionsScreen();
          },
        ),
        GoRoute(
          path: '/browse',
          builder: (context, state) {
            routes.add('/browse');
            return const Scaffold(body: Text('Live Auctions Screen'));
          },
        ),
        GoRoute(
          path: '/admin',
          builder: (context, state) {
            routes.add('/admin');
            return const Scaffold(body: Text('Admin Dashboard Screen'));
          },
        ),
      ],
    );
    return MaterialApp.router(routerConfig: router);
  }

  Future<void> enterOtpAndVerify(WidgetTester tester) async {
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));
    for (int i = 0; i < 4; i++) {
      await tester.enterText(fields.at(i), kDevTestOtp[i]);
    }
    await tester.pump();

    final verifyBtn = find.text('Verify OTP');
    await tester.ensureVisible(verifyBtn);
    await tester.tap(verifyBtn);
    // AuthApi.verifyOtp has a 1-second simulated delay
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  testWidgets('Scenario 1 & 2: New user OTP -> Complete Profile -> Terms & Conditions -> Live Auctions', (tester) async {
    final visited = <String>[];
    const newBuyerPhone = '9111111111';
    await tester.pumpWidget(buildFlowApp(phone: newBuyerPhone, visitedRoutes: visited));
    await tester.pump();

    await enterOtpAndVerify(tester);
    expect(visited.last, '/profile_creation');
    expect(await ProfileStorageHelper.isProfileComplete(newBuyerPhone), isFalse);
    expect(await ProfileStorageHelper.isTermsAccepted(newBuyerPhone), isFalse);

    // Simulate completing profile and saving
    await ProfileStorageHelper.saveProfileField(newBuyerPhone, 'user_name', 'New Buyer');
    await ProfileStorageHelper.saveProfileField(newBuyerPhone, 'user_email', 'buyer@test.com');
    await ProfileStorageHelper.saveProfileField(newBuyerPhone, 'user_city', 'Chennai');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('kyc_uploaded_$newBuyerPhone', true);
    expect(await ProfileStorageHelper.isProfileComplete(newBuyerPhone), isTrue);

    // Navigate to Terms & Conditions and accept
    final ctx = tester.element(find.byType(ProfileCreationScreen));
    GoRouter.of(ctx).go('/terms');
    await tester.pumpAndSettle();
    expect(visited.last, '/terms');

    final acceptText = find.text('I accept all platform auction terms & guidelines');
    await tester.ensureVisible(acceptText);
    await tester.tap(acceptText);
    await tester.pump();

    final agreeBtn = find.text('Agree & Continue');
    await tester.ensureVisible(agreeBtn);
    await tester.tap(agreeBtn);
    await tester.pumpAndSettle();

    expect(visited.last, '/browse');
    expect(await ProfileStorageHelper.isTermsAccepted(newBuyerPhone), isTrue);
  });

  testWidgets('Scenario 3: Back navigation on Complete Your Profile does NOT create profile or navigate away', (tester) async {
    const phone = '9222222222';
    await AuthService().login(phone);
    final visited = <String>[];

    final router = GoRouter(
      initialLocation: '/profile_creation',
      routes: [
        GoRoute(
          path: '/profile_creation',
          builder: (context, state) {
            visited.add('/profile_creation');
            return const ProfileCreationScreen();
          },
        ),
        GoRoute(
          path: '/browse',
          builder: (context, state) {
            visited.add('/browse');
            return const Scaffold(body: Text('Live Auctions Screen'));
          },
        ),
        GoRoute(
          path: '/otp',
          builder: (context, state) {
            visited.add('/otp');
            return const Scaffold(body: Text('OTP Screen'));
          },
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    // No back button in AppBar
    expect(find.byIcon(Icons.arrow_back), findsNothing);

    // System back navigation is blocked by PopScope(canPop: false)
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(ProfileCreationScreen), findsOneWidget);
    expect(visited, ['/profile_creation']);
    expect(await ProfileStorageHelper.isProfileComplete(phone), isFalse);
  });

  testWidgets('Scenario 4, 5, 6: Returning Buyer & Seller OTP -> Live Auctions directly, skipping Profile and Terms', (tester) async {
    const returningBuyer = '9333333333';
    const returningSeller = '9444444444';

    final prefs = await SharedPreferences.getInstance();
    for (final phone in [returningBuyer, returningSeller]) {
      await ProfileStorageHelper.saveProfileField(phone, 'user_name', 'Existing User $phone');
      await ProfileStorageHelper.saveProfileField(phone, 'user_email', 'user$phone@test.com');
      await ProfileStorageHelper.saveProfileField(phone, 'user_city', 'Bengaluru');
      await prefs.setBool('kyc_uploaded_$phone', true);
      await ProfileStorageHelper.setTermsAccepted(phone, true);
    }

    // Returning Buyer
    final buyerRoutes = <String>[];
    await tester.pumpWidget(buildFlowApp(phone: returningBuyer, visitedRoutes: buyerRoutes));
    await tester.pump();
    await enterOtpAndVerify(tester);
    expect(buyerRoutes, ['/otp', '/browse']);
    expect(buyerRoutes.contains('/profile_creation'), isFalse);
    expect(buyerRoutes.contains('/terms'), isFalse);

    // Returning Seller
    await AuthService().logout();
    final sellerRoutes = <String>[];
    await tester.pumpWidget(buildFlowApp(phone: returningSeller, visitedRoutes: sellerRoutes));
    await tester.pump();
    await enterOtpAndVerify(tester);
    expect(sellerRoutes, ['/otp', '/browse']);
    expect(sellerRoutes.contains('/profile_creation'), isFalse);
    expect(sellerRoutes.contains('/terms'), isFalse);
  });

  testWidgets('Scenario 7: Admin OTP -> Admin Dashboard directly', (tester) async {
    final adminRoutes = <String>[];
    await tester.pumpWidget(buildFlowApp(phone: kDevAdminPhone, visitedRoutes: adminRoutes));
    await tester.pump();
    await enterOtpAndVerify(tester);
    expect(adminRoutes, ['/otp', '/admin']);
    expect(find.text('Admin Dashboard Screen'), findsOneWidget);
  });

  testWidgets('AppRouter redirect blocks browser back to /login, /otp, or /browse when profile incomplete', (tester) async {
    const phone = '9555555555';
    await AuthService().login(phone);

    await tester.pumpWidget(MaterialApp.router(routerConfig: AppRouter.router));
    await tester.pumpAndSettle();

    expect(AppRouter.router.routeInformationProvider.value.uri.path, '/profile_creation');
    expect(find.byType(ProfileCreationScreen), findsOneWidget);

    // Simulate browser back to /login
    AppRouter.router.go('/login');
    await tester.pumpAndSettle();
    expect(AppRouter.router.routeInformationProvider.value.uri.path, '/profile_creation');

    // Simulate browser back to /otp
    AppRouter.router.go('/otp', extra: phone);
    await tester.pumpAndSettle();
    expect(AppRouter.router.routeInformationProvider.value.uri.path, '/profile_creation');

    // Simulate direct navigation to /browse
    AppRouter.router.go('/browse');
    await tester.pumpAndSettle();
    expect(AppRouter.router.routeInformationProvider.value.uri.path, '/profile_creation');

    // Simulate system back pop
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(AppRouter.router.routeInformationProvider.value.uri.path, '/profile_creation');

    expect(await ProfileStorageHelper.isProfileComplete(phone), isFalse);
    expect(await ProfileStorageHelper.isTermsAccepted(phone), isFalse);
  });
}
