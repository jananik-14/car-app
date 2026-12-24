import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/admin_clients_details_screen.dart';
import 'package:wheels2drive/services/admin_clients_store.dart';
import 'package:wheels2drive/services/auth_service.dart';
import 'package:wheels2drive/utils/profile_storage_helper.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    AdminClientsStore().activeLogins.clear();
    AdminClientsStore().clients.clear();
    AdminClientsStore().history.clear();
    await AuthService().logout();
  });

  testWidgets('Case 1 & 4: Profile completed with pending subscription shows registered name in Active Logins and Total Clients', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const phone = '9111111111';
    // Simulate first-time OTP login before profile existed (stores phone as name in activeLogins)
    await AuthService().login(phone);
    expect(AdminClientsStore().activeLogins.first['name'], phone);

    // Simulate profile completion + pending subscription
    await ProfileStorageHelper.saveProfileField(phone, 'user_name', 'Janani');
    await ProfileStorageHelper.saveProfileField(phone, 'user_email', 'janani@example.com');
    await ProfileStorageHelper.saveProfileField(phone, 'user_city', 'Chennai');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('kyc_uploaded_$phone', true);
    await prefs.setString('sub_status_$phone', 'pending');

    await tester.pumpWidget(const MaterialApp(home: AdminClientsDetailsScreen()));
    await tester.pumpAndSettle();

    // Case 4: Total Clients shows Janani & 9111111111
    expect(find.text('Janani'), findsWidgets);
    expect(find.textContaining(phone), findsWidgets);

    // Switch to Active Logins tab
    await tester.tap(find.text('2. Active Logins'));
    await tester.pumpAndSettle();

    // Case 1: Active Logins shows Janani and 9111111111 (never 9111111111 as name)
    expect(find.text('Janani'), findsOneWidget);
    expect(find.textContaining('9111111111 • Login:'), findsOneWidget);
  });

  testWidgets('Case 2 & 3: Active subscription and existing subscribed client show registered name and number in Active Logins', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const phone1 = '9111111111';
    const phone2 = '9222222222';

    await ProfileStorageHelper.saveProfileField(phone1, 'user_name', 'Janani');
    await ProfileStorageHelper.saveProfileField(phone2, 'user_name', 'Rahul Sharma');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sub_status_$phone1', 'active');
    await prefs.setString('sub_end_$phone1', DateTime.now().add(const Duration(days: 30)).toIso8601String());
    await prefs.setString('sub_status_$phone2', 'active');
    await prefs.setString('sub_end_$phone2', DateTime.now().add(const Duration(days: 90)).toIso8601String());

    await AuthService().login(phone1);
    await AuthService().login(phone2);

    await tester.pumpWidget(const MaterialApp(home: AdminClientsDetailsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('2. Active Logins'));
    await tester.pumpAndSettle();

    expect(find.text('Janani'), findsOneWidget);
    expect(find.textContaining('9111111111 • Login:'), findsOneWidget);
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.textContaining('9222222222 • Login:'), findsOneWidget);
  });
}
