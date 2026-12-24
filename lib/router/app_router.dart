import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../screens/login_screen.dart';
import '../screens/profile_creation_screen.dart';
import '../screens/otp_verification_screen.dart';
import '../screens/terms_conditions_screen.dart';
import '../screens/browse_vehicles_screen.dart';
import '../screens/watchlist_screen.dart';
import '../screens/vehicle_detail_screen.dart';
import '../screens/inspection_report_screen.dart';
import '../screens/post_vehicle_form_screen.dart';
import '../screens/listing_pdf_screen.dart';
import '../screens/confirmation_screen.dart';
import '../screens/admin_approval_center_screen.dart';
import '../screens/admin_clients_details_screen.dart';
import '../screens/admin_post_management_screen.dart';
import '../screens/admin_bidding_screen.dart';
import '../screens/admin_alerts_screen.dart';
import '../screens/admin_notifications_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/subscription_plans_screen.dart';
import '../screens/email_screen.dart';
import '../screens/debug_menu_screen.dart';
import '../screens/my_activity_screen.dart';
import '../screens/profile_edit_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/help_support_screen.dart';
import '../screens/payment_screen.dart';
import '../screens/subscription_checkout_screen.dart';

import '../services/auth_service.dart';
import '../utils/profile_storage_helper.dart';

void openVehicleDetail(BuildContext context, String listingId) {
  context.push('/vehicle_detail/$listingId');
}

class AppRouter {
  static final router = GoRouter(
    initialLocation: '/login',
    refreshListenable: AuthService(),
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(
        title: const Text('Page Not Found'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/browse'),
        ),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Oops! This page doesn\'t exist.', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.go('/browse'),
              child: const Text('Back to Live Auctions'),
            ),
          ],
        ),
      ),
    ),
    redirect: (context, state) async {
      final loggedIn = AuthService().isLoggedIn;
      final location = state.uri.path;
      final isAuthRoute = location == '/login' || location == '/otp';

      if (!loggedIn) {
        if (location == '/otp' && (state.extra == null || (state.extra as String).isEmpty)) {
          return '/login';
        }
        if (!isAuthRoute) {
          return '/login';
        }
        return null;
      }

      final isAdmin = AuthService.currentUserRole == 'admin';
      if (isAdmin) {
        if (location == '/login') {
          return '/admin';
        }
        return null;
      }

      final phone = AuthService().currentPhone ?? '';
      final isProfileComplete = await ProfileStorageHelper.isProfileComplete(phone);
      final isTermsAccepted = await ProfileStorageHelper.isTermsAccepted(phone);

      if (!isProfileComplete) {
        return location == '/profile_creation' ? null : '/profile_creation';
      }

      if (!isTermsAccepted) {
        return location == '/terms' ? null : '/terms';
      }

      if (location == '/login' ||
          location == '/otp' ||
          location == '/profile_creation' ||
          location == '/terms') {
        return '/browse';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/otp',
        builder: (context, state) {
          final phone = state.extra as String? ?? '';
          return OtpVerificationScreen(phoneNumber: phone);
        },
      ),
      GoRoute(
        path: '/profile_creation',
        builder: (context, state) => const ProfileCreationScreen(),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) => const TermsConditionsScreen(),
      ),
      GoRoute(
        path: '/browse',
        builder: (context, state) => const BrowseVehiclesScreen(),
      ),
      GoRoute(
        path: '/watchlist',
        builder: (context, state) => const WatchlistScreen(),
      ),
      GoRoute(
        path: '/vehicle_detail/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return VehicleDetailScreen(vehicleId: id);
        },
      ),
      GoRoute(
        path: '/inspection-report/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return InspectionReportScreen(vehicleId: id);
        },
      ),
      GoRoute(
        path: '/post_vehicle',
        builder: (context, state) => const PostVehicleFormScreen(),
      ),
      GoRoute(
        path: '/listing-pdf/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ListingPdfScreen(listingId: id);
        },
      ),
      GoRoute(
        path: '/confirmation/:type',
        builder: (context, state) {
          final type = state.pathParameters['type'] ?? 'listing';
          return ConfirmationScreen(type: type);
        },
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminClientsDetailsScreen(),
      ),
      GoRoute(
        path: '/admin-clients',
        builder: (context, state) => const AdminClientsDetailsScreen(),
      ),
      GoRoute(
        path: '/admin-approval',
        builder: (context, state) {
          final categoryStr = state.uri.queryParameters['category'];
          final highlightId = state.uri.queryParameters['highlightId'];
          
          MainCategory? initialCategory;
          if (categoryStr == 'subscriptions') initialCategory = MainCategory.subscriptions;
          if (categoryStr == 'vehiclePosts') initialCategory = MainCategory.vehiclePosts;
          if (categoryStr == 'payments') initialCategory = MainCategory.payments;

          return AdminApprovalCenterScreen(initialCategory: initialCategory, highlightId: highlightId);
        },
      ),
      GoRoute(
        path: '/admin/post-management',
        builder: (context, state) => const AdminPostManagementScreen(),
      ),
      GoRoute(
        path: '/admin/bidding',
        builder: (context, state) => const AdminBiddingScreen(),
      ),
      GoRoute(
        path: '/admin-bidding',
        builder: (context, state) => const AdminBiddingScreen(),
      ),
      GoRoute(
        path: '/admin/alerts',
        builder: (context, state) => const AdminAlertsScreen(),
      ),
      GoRoute(
        path: '/admin/notifications',
        builder: (context, state) => const AdminNotificationsScreen(),
      ),
      GoRoute(
        path: '/admin-notifications',
        builder: (context, state) => const AdminNotificationsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/subscription',
        builder: (context, state) => const SubscriptionPlansScreen(),
      ),
      GoRoute(
        path: '/subscription_checkout',
        builder: (context, state) {
          final planId = state.uri.queryParameters['planId'] ?? 'monthly';
          return SubscriptionCheckoutScreen(planId: planId);
        },
      ),
      GoRoute(
        path: '/email/:plan',
        builder: (context, state) {
          final plan = state.pathParameters['plan'] ?? '';
          return EmailScreen(planName: plan);
        },
      ),
      GoRoute(
        path: '/debug',
        builder: (context, state) => const DebugMenuScreen(),
      ),
      GoRoute(
        path: '/my_activity',
        builder: (context, state) {
          final tab = state.uri.queryParameters['tab'] ??
              (state.extra is Map ? (state.extra as Map)['tab'] : null);
          final filter = state.uri.queryParameters['filter'] ??
              (state.extra is Map ? (state.extra as Map)['filter'] : null);
          return MyActivityScreen(
            initialTab: tab?.toString(),
            initialFilter: filter?.toString(),
          );
        },
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/profile_edit',
        builder: (context, state) => const ProfileEditScreen(),
      ),
      GoRoute(
        path: '/help_support',
        builder: (context, state) => const HelpSupportScreen(),
      ),
      GoRoute(
        path: '/payment',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          return PaymentScreen(
            id: extra['id'] ?? '',
            title: extra['title'] ?? 'Vehicle',
            image: extra['image'] ?? 'assets/images/placeholder.png',
            amount: extra['amount'] ?? 0,
            seller: extra['seller'] ?? 'Unknown',
            initialStep: extra['initialStep'] ?? 'token',
          );
        },
      ),
    ],
  );
}
