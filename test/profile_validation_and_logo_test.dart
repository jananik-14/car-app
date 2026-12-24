import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/browse_vehicles_screen.dart';
import 'package:wheels2drive/screens/login_screen.dart';
import 'package:wheels2drive/screens/notifications_screen.dart';
import 'package:wheels2drive/screens/post_vehicle_form_screen.dart';
import 'package:wheels2drive/screens/profile_creation_screen.dart';
import 'package:wheels2drive/screens/profile_screen.dart';
import 'package:wheels2drive/screens/watchlist_screen.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/theme/app_theme.dart';
import 'package:wheels2drive/utils/profile_storage_helper.dart';
import 'package:wheels2drive/widgets/kyc_upload_field.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AuthService().login('9111111111');
  });

  Widget buildProfileApp(List<String> routes) {
    final router = GoRouter(
      initialLocation: '/profile_creation',
      routes: [
        GoRoute(
          path: '/profile_creation',
          builder: (context, state) => const ProfileCreationScreen(),
        ),
        GoRoute(
          path: '/terms',
          builder: (context, state) {
            routes.add('/terms');
            return const Scaffold(body: Text('Terms Screen'));
          },
        ),
      ],
    );
    return MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
  }

  testWidgets('Empty and whitespace-only inputs show inline errors and block submission', (tester) async {
    final routes = <String>[];
    await tester.pumpWidget(buildProfileApp(routes));
    await tester.pump();

    final submitBtn = find.text('Complete Profile');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();

    expect(find.text('Full Name is required.'), findsOneWidget);
    expect(find.text('Email Address is required.'), findsOneWidget);
    expect(find.text('City is required.'), findsOneWidget);
    expect(find.text('Date of Birth is required.'), findsOneWidget);
    expect(find.text('KYC verification document is required.'), findsOneWidget);
    expect(routes, isEmpty);
    expect(await ProfileStorageHelper.isProfileComplete('9111111111'), isFalse);

    // Whitespace-only input
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '   ');
    await tester.enterText(fields.at(1), '   ');
    await tester.enterText(fields.at(2), '   ');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();

    expect(find.text('Full Name is required.'), findsOneWidget);
    expect(find.text('Email Address is required.'), findsOneWidget);
    expect(find.text('City is required.'), findsOneWidget);
    expect(routes, isEmpty);
  });

  testWidgets('Full Name rejects digits/special chars; Email enforces lowercase and valid format; errors clear on fix', (tester) async {
    final routes = <String>[];
    await tester.pumpWidget(buildProfileApp(routes));
    await tester.pump();

    final fields = find.byType(TextField);
    final submitBtn = find.text('Complete Profile');

    // Invalid name (numbers)
    await tester.enterText(fields.at(0), 'Janani123');
    // Uppercase emails
    for (final badEmail in ['JANANI@gmail.com', 'Janani@gmail.com', 'janani@GMAIL.com']) {
      await tester.enterText(fields.at(1), badEmail);
      await tester.pump();
      expect(find.text('Please enter your email address in lowercase.'), findsOneWidget);
    }

    // Invalid email format
    await tester.enterText(fields.at(1), 'janani@');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();

    expect(find.text('Full Name can only contain letters and spaces.'), findsOneWidget);
    expect(find.text('Please enter a valid email address.'), findsOneWidget);

    // Fix name, email, city -> inline errors clear
    await tester.enterText(fields.at(0), '  Janani K  ');
    await tester.enterText(fields.at(1), 'janani@gmail.com');
    await tester.enterText(fields.at(2), '  Chennai  ');
    await tester.pump();

    expect(find.text('Full Name can only contain letters and spaces.'), findsNothing);
    expect(find.text('Please enter a valid email address.'), findsNothing);
    expect(find.text('Please enter your email address in lowercase.'), findsNothing);
    expect(find.text('City is required.'), findsNothing);
    expect(routes, isEmpty); // Still blocked due to missing DOB & KYC
  });

  testWidgets('Profile succeeds only when all fields including DOB and KYC are valid, trimming spaces', (tester) async {
    final routes = <String>[];
    await tester.pumpWidget(buildProfileApp(routes));
    await tester.pump();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '  Janani K  ');
    await tester.enterText(fields.at(1), 'janani@gmail.com');
    await tester.enterText(fields.at(2), '  Chennai  ');

    // Select DOB via dropdowns (Day: 01, Month: Jan, Year: first available)
    await tester.ensureVisible(find.text('Day'));
    await tester.tap(find.byType(DropdownButton<int>).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('01').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<int>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jan').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<int>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${DateTime.now().year - 18}').last);
    await tester.pumpAndSettle();

    // Still blocked because KYC is missing
    final submitBtn = find.text('Complete Profile');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();
    expect(find.text('KYC verification document is required.'), findsOneWidget);
    expect(routes, isEmpty);

    // Trigger KYC upload callback
    final kycWidget = tester.widget<KycUploadField>(find.byType(KycUploadField));
    kycWidget.onChanged('pan.pdf', Uint8List.fromList([1, 2, 3, 4]));
    await tester.pump();
    expect(find.text('KYC verification document is required.'), findsNothing);

    // Submit valid form
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(routes, ['/terms']);
    expect(await ProfileStorageHelper.getProfileField('9111111111', 'user_name'), 'Janani K');
    expect(await ProfileStorageHelper.getProfileField('9111111111', 'user_email'), 'janani@gmail.com');
    expect(await ProfileStorageHelper.getProfileField('9111111111', 'user_city'), 'Chennai');
    expect(await ProfileStorageHelper.isProfileComplete('9111111111'), isTrue);
  });

  testWidgets('Logo size matches Login page (132x132 inside 150x150) across all 5 desktop pages and renders cleanly at 393px', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()));
    await tester.pump();
    final loginLogoSize = tester.getSize(find.byType(Image).first);
    expect(loginLogoSize, const Size(132.0, 132.0));

    final pages = <Widget>[
      const BrowseVehiclesScreen(),
      const WatchlistScreen(),
      const PostVehicleFormScreen(),
      const NotificationsScreen(),
      const ProfileScreen(),
    ];

    for (final page in pages) {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: page));
      await tester.pumpAndSettle();
      final logoSize = tester.getSize(find.byType(Image).first);
      expect(logoSize, loginLogoSize);
      expect(tester.takeException(), isNull);
    }

    // Mobile 393px check on ProfileCreationScreen
    tester.view.physicalSize = const Size(393, 852);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const ProfileCreationScreen()));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
