import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_helper.dart';
import '../services/admin_clients_store.dart';
import '../services/admin_notification_store.dart';
import '../services/auth_service.dart';
import '../utils/admin_navigation_helper.dart';
import '../utils/local_listings_store.dart';
import '../utils/logout_helper.dart';
import '../utils/profile_storage_helper.dart';
import '../widgets/user_avatar.dart';

class AdminAppBar extends StatelessWidget implements PreferredSizeWidget {
  final List<Widget>? actions;

  const AdminAppBar({super.key, this.actions});

  static const Color navyColor = Color(0xFF001128);
  static const Color orangeColor = Color(0xFFFB7800);

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveHelper.isMobile(context);
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.menu, color: navyColor, size: 24),
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      iconTheme: const IconThemeData(color: navyColor),
      titleSpacing: isMobile ? 4 : 8,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isMobile) ...[
            Container(
              width: 36,
              height: 36,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: AppColors.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(
                  'assets/images/logo.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          const Flexible(
            child: Text(
              'ADMIN PORTAL',
              style: TextStyle(
                color: orangeColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.6,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      actions: actions ?? _buildDefaultActions(context),
    );
  }

  List<Widget> _buildDefaultActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.search, color: navyColor, size: 24),
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(),
        tooltip: 'Search Admin',
        onPressed: () => _openSearchDialog(context),
      ),
      const SizedBox(width: 8),
      ListenableBuilder(
        listenable: AdminNotificationStore(),
        builder: (context, _) {
          final unreadCount = AdminNotificationStore().unreadCount;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined, color: navyColor, size: 24),
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(),
                tooltip: 'Notifications',
                onPressed: () => _openNotificationDropdown(context),
              ),
              if (unreadCount > 0)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    decoration: BoxDecoration(
                      color: orangeColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        unreadCount > 99 ? '99+' : unreadCount.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      const SizedBox(width: 8),
      Builder(
        builder: (avatarContext) => GestureDetector(
          onTap: () => _openProfileMenu(avatarContext),
          child: UserAvatar(
            ProfileStorageHelper.normalizePhone(AuthService().currentPhone ?? kDevAdminPhone),
            'Admin',
            size: 32,
          ),
        ),
      ),
      const SizedBox(width: 12),
    ];
  }

  void _openSearchDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => const _AdminSearchDialog(),
    );
  }

  void _openNotificationDropdown(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    if (isMobile) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _AdminNotificationsSheet(
          onNavigate: (route) {
            Navigator.of(ctx).pop();
            context.go(route);
          },
        ),
      );
    } else {
      showDialog(
        context: context,
        barrierColor: Colors.black12,
        builder: (ctx) => Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.only(top: kToolbarHeight + 4, right: 16),
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380, maxHeight: 520),
                child: _AdminNotificationsContent(
                  onNavigate: (route) {
                    Navigator.of(ctx).pop();
                    context.go(route);
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }
  }

  void _openProfileMenu(BuildContext context) async {
    final phone = AuthService().currentPhone ?? kDevAdminPhone;
    final RenderBox renderBox = context.findRenderObject() as RenderBox;
    final offset = renderBox.localToGlobal(Offset.zero);
    final size = renderBox.size;

    await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        offset.dx - 160,
        offset.dy + size.height + 8,
        offset.dx + size.width,
        offset.dy + size.height + 200,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  UserAvatar(
                    ProfileStorageHelper.normalizePhone(phone),
                    'Admin',
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Admin',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: navyColor),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                phone,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'switch',
          child: Row(
            children: [
              Icon(Icons.swap_horiz, size: 20, color: navyColor),
              SizedBox(width: 10),
              Text('Switch to Client App', style: TextStyle(fontSize: 13, color: navyColor)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, size: 20, color: Colors.red),
              SizedBox(width: 10),
              Text('Logout', style: TextStyle(fontSize: 13, color: Colors.red)),
            ],
          ),
        ),
      ],
    ).then((value) {
      if (!context.mounted) return;
      if (value == 'switch') {
        AdminNavigationHelper.confirmAndSwitchToClient(context);
      } else if (value == 'logout') {
        confirmAndLogout(context);
      }
    });
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

// ============================================================================
// ADMIN SEARCH DIALOG (Live, Grouped, Mobile Full-Width, Esc closes)
// ============================================================================
class _AdminSearchDialog extends StatefulWidget {
  const _AdminSearchDialog();

  @override
  State<_AdminSearchDialog> createState() => _AdminSearchDialogState();
}

class _AdminSearchDialogState extends State<_AdminSearchDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _query = '';

  List<Map<String, String>> _allClients = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSearchData();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadSearchData() async {
    final prefs = await SharedPreferences.getInstance();
    final Set<String> registeredPhones = {};

    final savedList = prefs.getStringList('registered_client_phones') ?? [];
    for (final p in savedList) {
      final norm = ProfileStorageHelper.normalizePhone(p);
      if (norm.isNotEmpty && norm != '9999999999') registeredPhones.add(norm);
    }

    for (final key in prefs.getKeys()) {
      if (key.startsWith('user_name_')) {
        final norm = ProfileStorageHelper.normalizePhone(key.substring('user_name_'.length));
        if (norm.isNotEmpty && norm != '9999999999') registeredPhones.add(norm);
      }
    }

    for (final l in AdminClientsStore().activeLogins) {
      final norm = ProfileStorageHelper.normalizePhone(l['phone']?.toString() ?? '');
      if (norm.isNotEmpty && norm != '9999999999') registeredPhones.add(norm);
    }

    final List<Map<String, String>> clients = [];
    for (final phone in registeredPhones) {
      final name = prefs.getString('user_name_$phone') ?? '';
      final city = prefs.getString('user_city_$phone') ?? '';
      clients.add({
        'phone': phone,
        'name': name.isNotEmpty ? name : 'Client ($phone)',
        'city': city,
      });
    }

    if (mounted) {
      setState(() {
        _allClients = clients;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    final q = _query.toLowerCase().trim();

    final store = LocalListingsStore();
    final allPosts = [
      ...store.acceptedListings,
      ...store.pendingListings,
      ...store.rejectedListings,
    ];
    final allBids = store.acceptedBids;

    // Filter Clients: name, phone, city
    final clientResults = q.isEmpty
        ? <Map<String, String>>[]
        : _allClients.where((c) {
            final name = (c['name'] ?? '').toLowerCase();
            final phone = (c['phone'] ?? '').toLowerCase();
            final city = (c['city'] ?? '').toLowerCase();
            return name.contains(q) || phone.contains(q) || city.contains(q);
          }).toList();

    // Filter Posts: title, reg, seller
    final postResults = q.isEmpty
        ? <Map<String, dynamic>>[]
        : allPosts.where((p) {
            final title = (p['title'] ?? '').toString().toLowerCase();
            final make = (p['brand'] ?? p['make'] ?? '').toString().toLowerCase();
            final model = (p['model'] ?? '').toString().toLowerCase();
            final reg = (p['regNo'] ?? p['stateCode'] ?? '').toString().toLowerCase();
            final seller = (p['sellerName'] ?? p['name'] ?? '').toString().toLowerCase();
            final sellerPhone = (p['sellerPhone'] ?? p['phone'] ?? '').toString().toLowerCase();

            return title.contains(q) ||
                make.contains(q) ||
                model.contains(q) ||
                reg.contains(q) ||
                seller.contains(q) ||
                sellerPhone.contains(q);
          }).toList();

    // Filter Bids: lot, bidder
    final bidResults = q.isEmpty
        ? <Map<String, dynamic>>[]
        : allBids.where((b) {
            final lotId = (b['vehicleId'] ?? b['listingId'] ?? '').toString().toLowerCase();
            final lotTitle = (b['vehicleTitle'] ?? b['title'] ?? '').toString().toLowerCase();
            final bidder = (b['bidderName'] ?? b['name'] ?? '').toString().toLowerCase();
            final bidderPhone = (b['bidderPhone'] ?? b['bidderUsername'] ?? b['phone'] ?? '').toString().toLowerCase();

            return lotId.contains(q) ||
                lotTitle.contains(q) ||
                bidder.contains(q) ||
                bidderPhone.contains(q);
          }).toList();

    final hasResults = clientResults.isNotEmpty || postResults.isNotEmpty || bidResults.isNotEmpty;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: isMobile ? 8 : 32,
          vertical: isMobile ? 16 : 40,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              automaticallyImplyLeading: false,
              titleSpacing: 16,
              title: TextField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                style: const TextStyle(fontSize: 15, color: Color(0xFF001128)),
                decoration: InputDecoration(
                  hintText: isMobile ? 'Search clients, posts, bids...' : 'Search clients (name/phone/city), posts (title/reg/seller), bids...',
                  hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade400),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFF001128), size: 22),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 20),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                ),
                onChanged: (val) => setState(() => _query = val),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF001128)),
                  tooltip: 'Close (Esc)',
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: Column(
              children: [
                const Divider(height: 1, color: Color(0xFFEEEEEE)),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _query.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.search, size: 48, color: Colors.grey.shade300),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Type to search across clients, posts, and bids',
                                    style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                                  ),
                                ],
                              ),
                            )
                          : !hasResults
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.search_off, size: 48, color: Colors.grey.shade300),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'No results',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF001128),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'No matches found for "$_query"',
                                        style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  children: [
                                    if (clientResults.isNotEmpty) ...[
                                      _buildGroupHeader('Clients', clientResults.length, Icons.people_outline),
                                      for (final c in clientResults)
                                        ListTile(
                                          leading: UserAvatar(ProfileStorageHelper.normalizePhone(c['phone'] ?? ''), c['name'], size: 36),
                                          title: Text(c['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                          subtitle: Text(
                                            [c['phone'] ?? '', if ((c['city'] ?? '').isNotEmpty) c['city']!].join(' • '),
                                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                          ),
                                          trailing: const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
                                          onTap: () {
                                            Navigator.of(context).pop();
                                            context.go('/admin-clients?phone=${Uri.encodeComponent(c['phone'] ?? '')}');
                                          },
                                        ),
                                    ],
                                    if (postResults.isNotEmpty) ...[
                                      _buildGroupHeader('Posts', postResults.length, Icons.post_add),
                                      for (final p in postResults)
                                        ListTile(
                                          leading: CircleAvatar(
                                            backgroundColor: const Color(0xFFFB7800).withValues(alpha: 0.12),
                                            child: const Icon(Icons.directions_car, color: Color(0xFFFB7800), size: 20),
                                          ),
                                          title: Text(
                                            p['title']?.toString() ?? 'Vehicle',
                                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            'Reg: ${p['regNo'] ?? p['stateCode'] ?? 'N/A'} • Seller: ${p['sellerName'] ?? p['name'] ?? 'N/A'}',
                                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
                                          onTap: () {
                                            Navigator.of(context).pop();
                                            final id = p['id']?.toString() ?? '';
                                            context.go('/admin/post-management?postId=${Uri.encodeComponent(id)}');
                                          },
                                        ),
                                    ],
                                    if (bidResults.isNotEmpty) ...[
                                      _buildGroupHeader('Bids', bidResults.length, Icons.gavel),
                                      for (final b in bidResults)
                                        ListTile(
                                          leading: CircleAvatar(
                                            backgroundColor: const Color(0xFF22C55E).withValues(alpha: 0.12),
                                            child: const Icon(Icons.gavel, color: Color(0xFF22C55E), size: 20),
                                          ),
                                          title: Text(
                                            'Lot: ${b['vehicleTitle'] ?? b['title'] ?? b['vehicleId'] ?? 'Auction Lot'} — ₹${b['bidAmountNum'] ?? b['bidAmount'] ?? b['amount'] ?? 0}',
                                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            'Bidder: ${b['bidderName'] ?? b['name'] ?? 'Bidder'} (${b['bidderPhone'] ?? b['bidderUsername'] ?? b['phone'] ?? ''})',
                                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
                                          onTap: () {
                                            Navigator.of(context).pop();
                                            context.go('/admin-bidding');
                                          },
                                        ),
                                    ],
                                  ],
                                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupHeader(String title, int count, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFF9FAFB),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF001128)),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF001128),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF001128)),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ADMIN NOTIFICATIONS DROPDOWN / BOTTOM SHEET
// ============================================================================
class _AdminNotificationsSheet extends StatelessWidget {
  final ValueChanged<String> onNavigate;

  const _AdminNotificationsSheet({required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
      child: _AdminNotificationsContent(onNavigate: onNavigate),
    );
  }
}

class _AdminNotificationsContent extends StatelessWidget {
  final ValueChanged<String> onNavigate;

  const _AdminNotificationsContent({required this.onNavigate});

  static IconData _iconForType(String type) {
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

  static Color _colorForType(String type) {
    final t = type.toLowerCase();
    if (t == 'bid' ||
        t == 'bid_placed' ||
        t == 'auction_ended' ||
        t == 'bidding' ||
        t.contains('bid') ||
        t.contains('auction')) {
      return const Color(0xFFFB7800);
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

  static String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  void _routeNotification(AdminNotificationItem notification) {
    AdminNotificationStore().markRead(notification);

    final type = notification.type.toLowerCase();
    if (type == 'bid' ||
        type == 'bid_placed' ||
        type == 'auction_ended' ||
        type == 'bidding' ||
        type.contains('bid') ||
        type.contains('auction')) {
      onNavigate('/admin-bidding');
      return;
    }

    switch (type) {
      case 'login':
      case 'client':
      case 'profile_edit':
        onNavigate('/admin-clients');
        break;
      case 'listing':
      case 'vehicle_post':
      case 'vehicleposts':
        final listId = notification.relatedItemId;
        final listQuery = listId != null ? '?category=vehiclePosts&highlightId=$listId' : '?category=vehiclePosts';
        onNavigate('/admin-approval$listQuery');
        break;
      case 'subscription':
      case 'subscriptions':
        final subId = notification.relatedItemId;
        final subQuery = subId != null ? '?category=subscriptions&highlightId=$subId' : '?category=subscriptions';
        onNavigate('/admin-approval$subQuery');
        break;
      case 'payment':
      case 'payments':
        final payId = notification.relatedItemId;
        final payQuery = payId != null ? '?category=payments&highlightId=$payId' : '?category=payments';
        onNavigate('/admin-approval$payQuery');
        break;
      default:
        onNavigate('/admin-clients');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdminNotificationStore(),
      builder: (context, _) {
        final notifications = AdminNotificationStore().notifications.take(5).toList();
        final unreadCount = AdminNotificationStore().unreadCount;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Notifications',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF001128),
                        ),
                      ),
                      if (unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFB7800),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$unreadCount new',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (unreadCount > 0)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => AdminNotificationStore().markAllRead(),
                      child: const Text('Mark all read', style: TextStyle(fontSize: 12, color: Color(0xFFFB7800))),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFEEEEEE)),
            if (notifications.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.notifications_none, size: 40, color: Colors.grey),
                      SizedBox(height: 8),
                      Text('No notifications yet', style: TextStyle(color: Colors.grey, fontSize: 13)),
                    ],
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: notifications.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFEEEEEE)),
                  itemBuilder: (context, idx) {
                    final item = notifications[idx];
                    final color = _colorForType(item.type);
                    final icon = _iconForType(item.type);

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: color.withValues(alpha: 0.12),
                        child: Icon(icon, color: color, size: 18),
                      ),
                      title: Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: item.isRead ? FontWeight.normal : FontWeight.bold,
                          color: const Color(0xFF001128),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _formatTime(item.timestamp),
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                        ),
                      ),
                      trailing: !item.isRead
                          ? Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFB7800),
                                shape: BoxShape.circle,
                              ),
                            )
                          : null,
                      onTap: () => _routeNotification(item),
                    );
                  },
                ),
              ),
            const Divider(height: 1, color: Color(0xFFEEEEEE)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => AdminNotificationStore().markAllRead(),
                    child: const Text('Mark all read', style: TextStyle(fontSize: 12, color: Color(0xFF001128))),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF001128),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => onNavigate('/admin-notifications'),
                    child: const Text('View all'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
