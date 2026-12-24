import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wheels2drive/screens/admin_approval_center_screen.dart';
import 'package:wheels2drive/utils/blob_storage.dart';
import 'package:wheels2drive/utils/local_listings_store.dart';

// Minimal valid 1x1 PNG bytes
final Uint8List _validPngBytes = Uint8List.fromList([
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
    await BlobStorage().put('9111111111/subscription/sub_test_1', _validPngBytes);

    final store = LocalListingsStore();
    store.pendingSubscriptions.clear();
    store.acceptedSubscriptions.clear();
    store.rejectedSubscriptions.clear();

    store.addPendingSubscription({
      'id': 'sub_test_1',
      'businessName': 'Janani',
      'tier': '1 Month',
      'planId': 'monthly',
      'price': 999,
      'payRef': 'UTR123456789012',
      'phone': '9111111111',
      'screenshot': '9111111111/subscription/sub_test_1',
      'submittedAt': DateTime.now().toIso8601String(),
    });
  });

  for (final size in [const Size(393, 852), const Size(1280, 900)]) {
    testWidgets('Subscription payment screenshot dialog is compact and overflow-free at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdminApprovalCenterScreen(initialCategory: MainCategory.subscriptions),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final viewBtn = find.text('View');
      expect(viewBtn, findsOneWidget);
      await tester.ensureVisible(viewBtn);
      await tester.tap(viewBtn);
      await tester.pumpAndSettle();

      expect(find.text('Payment Screenshot'), findsOneWidget);
      final dialogSize = tester.getSize(
        find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first,
      );

      if (size.width < 600) {
        expect(dialogSize.width, lessThanOrEqualTo(size.width * 0.88 + 1));
        expect(dialogSize.height, lessThanOrEqualTo(size.height * 0.58 + 1));
      } else {
        expect(dialogSize.width, lessThanOrEqualTo(460.0));
        expect(dialogSize.height, lessThanOrEqualTo(500.0));
      }

      // Bottom Close button must be removed; top X close icon closes dialog
      expect(find.text('Close'), findsNothing);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Payment Screenshot'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
