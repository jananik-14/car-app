import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_helper.dart';
import '../widgets/responsive_nav_scaffold.dart';
import '../services/client_notification_store.dart';
import '../services/auth_service.dart';
import '../utils/profile_storage_helper.dart';
import '../utils/local_listings_store.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {

  @override
  Widget build(BuildContext context) {
    return ResponsiveNavScaffold(
      currentIndex: 3,
      body: ListenableBuilder(
        listenable: ClientNotificationStore(),
        builder: (context, _) {
          return SingleChildScrollView(
            child: Column(
              children: [
                _buildHeader(),
                _buildNotificationList(),
              ],
            ),
          );
        }
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                'assets/images/logo.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Wheels2Drive',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              Text(
                'Notifications',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.outline,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    const lightBlueGrey = Color(0xFFEEF1F7);
    final isMobile = ResponsiveHelper.isMobile(context);
    final horizontalPadding = MediaQuery.sizeOf(context).width < 360 ? 16.0 : 24.0;
    final unreadCount = ClientNotificationStore().unreadCountFor(AuthService().currentPhone ?? '');
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, isMobile ? 12 : 20, horizontalPadding, 16),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            if (!isMobile || unreadCount > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isMobile)
                    Flexible(
                      child: Text(
                        'Notifications',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                              letterSpacing: -0.3,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (unreadCount > 0) ...[
                    if (!isMobile) const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$unreadCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () {
                  ClientNotificationStore().markAllAsReadFor(AuthService().currentPhone ?? '');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: lightBlueGrey,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.done_all, size: 14, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        'Mark read',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  ClientNotificationStore().clearAllFor(AuthService().currentPhone ?? '');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: lightBlueGrey,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.clear_all, size: 14, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        'Clear',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: AppColors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildNotificationList() {
    final phone = AuthService().currentPhone ?? '';
    final notifs = ClientNotificationStore().forCurrentUser(phone);
    if (notifs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(48.0),
        child: Column(
          children: [
            Icon(Icons.notifications_off_outlined, size: 64, color: AppColors.outline),
            SizedBox(height: 16),
            Text(
              'No notifications',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'You\'re all caught up.',
              style: TextStyle(color: AppColors.outline),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Column(
        children: [
          ...notifs.map((notif) {
            IconData iconData = Icons.notifications;
            Color iconBgColor = AppColors.primary;
            if (notif.type.endsWith('_approved') || notif.type.endsWith('_accepted') || notif.type == 'payment_confirmed') {
              iconData = Icons.check_circle;
              iconBgColor = const Color(0xFF22C55E); // green
            } else if (notif.type.endsWith('_rejected')) {
              iconData = Icons.cancel;
              iconBgColor = const Color(0xFFEF4444); // red
            }

            return Column(
              children: [
                InkWell(
                  onTap: () {
                    ClientNotificationStore().markAsRead(notif);
                    final type = notif.effectiveType;
                    final titleLower = notif.title.toLowerCase();

                    final isPaymentOrSold = type == 'token_confirmed' ||
                        type == 'balance_paid' ||
                        type == 'payment_rejected' ||
                        type == 'payment' ||
                        type == 'sold' ||
                        titleLower.contains('token payment') ||
                        titleLower.contains('full payment') ||
                        titleLower.contains('sold');

                    if (isPaymentOrSold) {
                      // 1. Use recipientRole ('seller'/'buyer') stored in notification first
                      if (notif.recipientRole == 'seller') {
                        context.go('/my_activity?tab=listings&filter=sold');
                        return;
                      } else if (notif.recipientRole == 'buyer') {
                        context.go('/my_activity?tab=bids&filter=won');
                        return;
                      }

                      // 2. Fall back to comparing normalized sellerPhone with current phone, via refId listing lookup
                      final currentPhone = ProfileStorageHelper.normalizePhone(AuthService().currentPhone ?? '');
                      if (notif.refId != null && notif.refId!.isNotEmpty && currentPhone.isNotEmpty) {
                        final allListings = [
                          ...LocalListingsStore().acceptedListings,
                          ...LocalListingsStore().pendingListings,
                          ...LocalListingsStore().rejectedListings,
                        ];
                        final listing = allListings.firstWhere(
                          (l) => l['id']?.toString() == notif.refId.toString(),
                          orElse: () => <String, dynamic>{},
                        );
                        if (listing.isNotEmpty) {
                          final sellerPhone = ProfileStorageHelper.normalizePhone(
                              listing['sellerPhone'] ?? listing['phone'] ?? '');
                          if (sellerPhone.isNotEmpty && sellerPhone == currentPhone) {
                            context.go('/my_activity?tab=listings&filter=sold');
                            return;
                          }

                          final buyerPhone = ProfileStorageHelper.normalizePhone(
                              listing['winnerPhone'] ?? listing['buyerPhone'] ?? '');
                          if (buyerPhone.isNotEmpty && buyerPhone == currentPhone) {
                            context.go('/my_activity?tab=bids&filter=won');
                            return;
                          }

                          final forPhone = ProfileStorageHelper.normalizePhone(notif.forPhone);
                          if (forPhone.isNotEmpty && forPhone == currentPhone && sellerPhone != currentPhone) {
                            context.go('/my_activity?tab=bids&filter=won');
                            return;
                          }
                        }
                      }

                      // Unknown -> no navigation
                      return;
                    }

                    switch (type) {
                      case 'bid_won':
                        context.go('/my_activity?tab=bids&filter=won');
                        break;
                      case 'listing_live':
                      case 'listing_approved':
                      case 'listing_rejected':
                      case 'ended':
                        context.go('/my_activity?tab=listings');
                        break;
                      case 'outbid':
                      case 'bid_lost':
                        context.go('/my_activity?tab=bids');
                        break;
                      case 'subscription_active':
                        context.go('/subscription');
                        break;
                      default:
                        // unknown/missing type -> no navigation
                        break;
                    }
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: _buildNotificationCard(
                    iconData: iconData,
                    iconColor: Colors.white,
                    iconBgColor: iconBgColor,
                    title: notif.title,
                    boldHighlight: '',
                    highlightColor: iconBgColor,
                    content: '', // content was absorbed into title
                    time: _formatTimeAgo(notif.timestamp),
                    showDot: !notif.isRead,
                    dotColor: const Color(0xFFFF9800), // Orange dot
                  ),
                ),
                const SizedBox(height: 16),
              ],
            );
          }),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Widget _buildNotificationCard({
    required IconData iconData,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String boldHighlight,
    required Color highlightColor,
    required String content,
    required String time,
    required bool showDot,
    Color? dotColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconBgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              iconData,
              color: iconColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: showDot ? AppColors.primary : AppColors.onSurface,
                          fontSize: 14,
                          height: 1.45,
                          fontWeight: showDot ? FontWeight.w600 : FontWeight.w400,
                        ),
                    children: [
                      TextSpan(text: title),
                      if (boldHighlight.isNotEmpty)
                        TextSpan(
                          text: boldHighlight,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: highlightColor,
                          ),
                        ),
                      TextSpan(text: content),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (showDot) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      time,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.outline,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
