import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/admin_navigation_drawer.dart';
import '../widgets/responsive_nav_scaffold.dart';
import '../widgets/admin_app_bar.dart';
import '../services/admin_notification_store.dart';
// Add this for time formatting if needed

class AdminNotificationsScreen extends StatefulWidget {
  const AdminNotificationsScreen({super.key});

  @override
  State<AdminNotificationsScreen> createState() => _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen> {
  final Color _navy = const Color(0xFF001128);
  final Color _orange = const Color(0xFFfb7800);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AdminNotificationStore().markAllRead();
    });
  }

  IconData _iconForType(String type) {
    final t = type.toLowerCase();
    if (t == 'bid' ||
        t == 'bid_placed' ||
        t == 'auction_ended' ||
        t == 'bidding' ||
        t.contains('bid') ||
        t.contains('auction')) {
      return Icons.gavel;
    }
    switch (t) {
      case 'login': return Icons.login;
      case 'listing':
      case 'vehicle_post':
      case 'vehicleposts':
        return Icons.directions_car;
      case 'client': return Icons.person_add;
      case 'subscription':
      case 'subscriptions':
        return Icons.subscriptions;
      case 'profile_edit': return Icons.edit;
      case 'payment':
      case 'payments':
        return Icons.account_balance_wallet;
      default: return Icons.notifications;
    }
  }

  Color _colorForType(String type) {
    final t = type.toLowerCase();
    if (t == 'bid' ||
        t == 'bid_placed' ||
        t == 'auction_ended' ||
        t == 'bidding' ||
        t.contains('bid') ||
        t.contains('auction')) {
      return const Color(0xFFfb7800);
    }
    switch (t) {
      case 'login': return const Color(0xFF06B6D4);
      case 'listing':
      case 'vehicle_post':
      case 'vehicleposts':
        return const Color(0xFF001128);
      case 'client': return const Color(0xFF3B82F6);
      case 'subscription':
      case 'subscriptions':
        return const Color(0xFF8B5CF6);
      case 'profile_edit': return const Color(0xFF64748B);
      case 'payment':
      case 'payments':
        return const Color(0xFF22C55E);
      default: return Colors.grey;
    }
  }

  void _onNotificationTap(AdminNotificationItem notification) {
    final type = notification.type.toLowerCase();

    // Bid placed, auction ended, bid-related types -> /admin-bidding
    if (type == 'bid' ||
        type == 'bid_placed' ||
        type == 'auction_ended' ||
        type == 'bidding' ||
        type.contains('bid') ||
        type.contains('auction')) {
      context.go('/admin-bidding');
      return;
    }

    switch (type) {
      case 'login':
      case 'client':
      case 'profile_edit':
        context.go('/admin');
        break;
      case 'listing':
      case 'vehicle_post':
      case 'vehicleposts':
        final listId = notification.relatedItemId;
        final listQuery = listId != null ? '?category=vehiclePosts&highlightId=$listId' : '?category=vehiclePosts';
        context.go('/admin-approval$listQuery');
        break;
      case 'subscription':
      case 'subscriptions':
        final subId = notification.relatedItemId;
        final subQuery = subId != null ? '?category=subscriptions&highlightId=$subId' : '?category=subscriptions';
        context.go('/admin-approval$subQuery');
        break;
      case 'payment':
      case 'payments':
        final payId = notification.relatedItemId;
        final payQuery = payId != null ? '?category=payments&highlightId=$payId' : '?category=payments';
        context.go('/admin-approval$payQuery');
        break;
      default:
        context.go('/admin');
        break;
    }
  }

  String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
    if (diff.inHours < 24) return '${diff.inHours} hours ago';
    return '${diff.inDays} days ago';
  }

  String? _extractRegisteredName(AdminNotificationItem item) {
    if (item.type.toLowerCase() != 'client') return null;
    const prefix = 'New client registered: ';
    if (!item.title.startsWith(prefix)) return null;
    final name = item.title.substring(prefix.length).trim();
    return name.isNotEmpty ? name : null;
  }

  String? _extractLoginName(AdminNotificationItem item) {
    if (item.type.toLowerCase() != 'login') return null;
    const prefix = 'Client login: ';
    const suffix = ' logged in';
    if (!item.title.startsWith(prefix) || !item.title.endsWith(suffix)) return null;
    final name = item.title.substring(prefix.length, item.title.length - suffix.length).trim();
    return name.isNotEmpty ? name : null;
  }

  List<_DisplayNotificationEntry> _buildDisplayEntries(List<AdminNotificationItem> notifications) {
    final pairedIndices = <int>{};
    final entries = <_DisplayNotificationEntry>[];

    for (int i = 0; i < notifications.length; i++) {
      if (pairedIndices.contains(i)) continue;
      final item = notifications[i];
      final regName = _extractRegisteredName(item);

      if (regName != null) {
        int? matchIdx;
        for (int j = 0; j < notifications.length; j++) {
          if (i == j || pairedIndices.contains(j)) continue;
          final loginItem = notifications[j];
          final loginName = _extractLoginName(loginItem);
          if (loginName == null) continue;

          final sameName = loginName.toLowerCase() == regName.toLowerCase();
          final isPhoneNearReg = RegExp(r'^\+?\d{10,13}$').hasMatch(loginName) &&
              item.timestamp.difference(loginItem.timestamp).inMinutes.abs() <= 15;

          if (sameName || isPhoneNearReg) {
            matchIdx = j;
            break;
          }
        }

        if (matchIdx != null) {
          pairedIndices.add(i);
          pairedIndices.add(matchIdx);
          final loginItem = notifications[matchIdx];
          final regTime = _formatTime(item.timestamp);
          final loginTime = _formatTime(loginItem.timestamp);
          final timeText = regTime == loginTime
              ? regTime
              : 'Registered: $regTime • Login: $loginTime';

          entries.add(_DisplayNotificationEntry(
            primary: item,
            title: 'Client Activity: $regName',
            subtitle: 'New client registered and logged in',
            timeText: timeText,
            isUnread: !item.isRead || !loginItem.isRead,
          ));
          continue;
        }
      }

      entries.add(_DisplayNotificationEntry(
        primary: item,
        title: item.title,
        subtitle: null,
        timeText: _formatTime(item.timestamp),
        isUnread: !item.isRead,
      ));
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveNavScaffold(
      isAdmin: true,
      currentIndex: 4, // Alerts tab index
      backgroundColor: const Color(0xFFF3F4F6),
      drawer: const AdminNavigationDrawer(),
      appBar: const AdminAppBar(),
      body: ListenableBuilder(
        listenable: AdminNotificationStore(),
        builder: (context, _) {
          final notifications = AdminNotificationStore().notifications;
          // Unread count is zero because we mark all read in initState, but let's calculate anyway if it updates
          int unreadCount = AdminNotificationStore().unreadCount;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(unreadCount),
              Expanded(child: _buildListContent(notifications)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(int unreadCount) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          Flexible(
            child: Text(
              'Admin Notifications',
              style: TextStyle(
                color: _navy,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          if (unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$unreadCount Unread',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildListContent(List<AdminNotificationItem> notifications) {
    final entries = _buildDisplayEntries(notifications);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        itemCount: entries.length,
        separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFEEEEEE)),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final notification = entry.primary;
          final color = _colorForType(notification.type);
          
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.1),
              child: Icon(_iconForType(notification.type), color: color),
            ),
            title: Text(
              entry.title,
              style: TextStyle(
                fontWeight: entry.isUnread ? FontWeight.bold : FontWeight.w600,
                color: _navy,
                fontSize: 14,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (entry.subtitle != null) ...[
                    Text(
                      entry.subtitle!,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    entry.timeText,
                    style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            trailing: entry.isUnread
                ? Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _orange,
                      shape: BoxShape.circle,
                    ),
                  )
                : null,
            onTap: () {
              _onNotificationTap(notification);
            },
          );
        },
      ),
    ));
  }
}

class _DisplayNotificationEntry {
  final AdminNotificationItem primary;
  final String title;
  final String? subtitle;
  final String timeText;
  final bool isUnread;

  const _DisplayNotificationEntry({
    required this.primary,
    required this.title,
    required this.subtitle,
    required this.timeText,
    required this.isUnread,
  });
}
