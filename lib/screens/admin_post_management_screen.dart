import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/admin_navigation_drawer.dart';
import '../widgets/responsive_nav_scaffold.dart';
import '../widgets/admin_app_bar.dart';
import '../widgets/listing_image.dart';
import '../utils/local_listings_store.dart';
import '../utils/blob_storage.dart';
import '../utils/profile_storage_helper.dart';
import '../services/listing_document_service.dart';
import '../services/share_service.dart';
import '../services/client_notification_store.dart';
import '../services/admin_clients_store.dart';
import '../config/app_config.dart';
import '../widgets/user_avatar.dart';
import '../utils/web_download_helper.dart'
    if (dart.library.html) '../utils/web_download_helper_web.dart';

enum PostStatus {
  pending,
  live,
  sold,
  ended,
  rejected,
}

enum PostStatusFilter {
  all,
  pending,
  live,
  sold,
  ended,
  rejected,
}

class AdminPostManagementScreen extends StatefulWidget {
  const AdminPostManagementScreen({super.key});

  @override
  State<AdminPostManagementScreen> createState() =>
      _AdminPostManagementScreenState();
}

class _AdminPostManagementScreenState extends State<AdminPostManagementScreen> {
  PostStatusFilter _selectedFilter = PostStatusFilter.all;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DateTimeRange? _selectedDateRange;
  String _selectedVehicleType = 'All';
  String _selectedFuel = 'All';
  String _selectedSort = 'Newest';
  String? _lastOpenedPostId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkQueryForPostId();
  }

  void _checkQueryForPostId() {
    try {
      final uri = GoRouterState.of(context).uri;
      final postId = uri.queryParameters['postId'] ?? uri.queryParameters['id'];
      if (postId != null && postId.isNotEmpty && postId != _lastOpenedPostId) {
        _lastOpenedPostId = postId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final store = LocalListingsStore();
          final all = [
            ...store.acceptedListings,
            ...store.pendingListings,
            ...store.rejectedListings,
          ];
          final match = all.firstWhere(
            (p) => _s(p['id']) == postId,
            orElse: () => <String, dynamic>{},
          );
          if (match.isNotEmpty) {
            _showPostDetailsDialog(match);
          }
        });
      }
    } catch (_) {}
  }

  final Map<String, Uint8List?> _inspectionBytesCache = {};

  final Color _navy = const Color(0xFF001128);
  final Color _orange = const Color(0xFFFB7800);
  final Color _green = const Color(0xFF22C55E);
  final Color _red = const Color(0xFFEF4444);

  String _s(dynamic v, [String fallback = '']) =>
      v == null ? fallback : v.toString();
  int _i(dynamic v, [int fallback = 0]) =>
      v is int ? v : (int.tryParse('$v') ?? fallback);
  bool _b(dynamic v, [bool fallback = false]) =>
      v == null ? fallback : (v == true || v == 1 || v == 'true');

  String _formatPrice(dynamic amount) {
    if (amount == null) return '—';
    final n = num.tryParse('$amount');
    if (n == null) return amount.toString();
    return NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0)
        .format(n);
  }

  String _formatPostedDate(dynamic dateVal) {
    if (dateVal == null) return '—';
    DateTime? dt;
    if (dateVal is DateTime) {
      dt = dateVal;
    } else {
      dt = DateTime.tryParse(dateVal.toString());
    }
    if (dt == null) {
      final str = dateVal.toString().trim();
      return str.isNotEmpty ? str : '—';
    }
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  String _formatEndTime(dynamic endTimeVal, PostStatus status) {
    if (endTimeVal == null) return '—';
    DateTime? dt;
    if (endTimeVal is DateTime) {
      dt = endTimeVal;
    } else {
      dt = DateTime.tryParse(endTimeVal.toString());
    }
    if (dt == null) return '—';

    if (status == PostStatus.live) {
      final now = DateTime.now();
      if (dt.isBefore(now)) return 'Ended';
      final diff = dt.difference(now);
      if (diff.inDays > 0) {
        return '${diff.inDays}d ${diff.inHours % 24}h left';
      } else if (diff.inHours > 0) {
        return '${diff.inHours}h ${diff.inMinutes % 60}m left';
      } else if (diff.inMinutes > 0) {
        return '${diff.inMinutes}m left';
      } else {
        return '${diff.inSeconds}s left';
      }
    } else {
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    }
  }

  List<Map<String, dynamic>> _getBidsForVehicle(String vehicleId) {
    if (vehicleId.isEmpty) return [];
    return LocalListingsStore().acceptedBids.where((b) {
      final vId = _s(b['vehicleId'] ?? b['listingId']);
      return vId == vehicleId;
    }).toList();
  }

  int _getHighestBid(
      Map<String, dynamic> item, List<Map<String, dynamic>> bids) {
    int highest = _i(item['highestBid'] ?? item['currentBid']);
    for (final b in bids) {
      final amount = _i(b['amount'] ?? b['bidAmount'] ?? b['price']);
      if (amount > highest) {
        highest = amount;
      }
    }
    return highest;
  }

  PostStatus _computePostStatus(Map<String, dynamic> item) {
    final rawStatus = _s(item['status']).toLowerCase().trim();
    final source = _s(item['_source']);

    if (source == 'rejected' || rawStatus == 'rejected') {
      return PostStatus.rejected;
    }

    if (source == 'pending' || rawStatus == 'pending') {
      return PostStatus.pending;
    }

    final bool endProcessed = _b(item['endProcessed']);
    final String? endTimeStr = item['endTime']?.toString();
    DateTime? endDt = endTimeStr != null ? DateTime.tryParse(endTimeStr) : null;
    final bool isExpired = endDt != null && endDt.isBefore(DateTime.now());
    final bool isEnded = endProcessed ||
        isExpired ||
        rawStatus == 'ended' ||
        rawStatus == 'sold' ||
        rawStatus == 'ended_no_bids' ||
        rawStatus == 'cancelled';

    if (!isEnded) {
      return PostStatus.live;
    }

    final bids = _getBidsForVehicle(_s(item['id']));
    final int bidsCount =
        _i(item['bidsCount'] ?? item['bidCount'] ?? bids.length);
    final bool hasWinner = item['winner'] != null ||
        item['winnerPhone'] != null ||
        item['buyerName'] != null ||
        item['buyer'] != null;

    if (rawStatus == 'sold' || hasWinner || bidsCount > 0) {
      return PostStatus.sold;
    } else {
      return PostStatus.ended;
    }
  }

  String _statusLabel(PostStatus status) {
    switch (status) {
      case PostStatus.pending:
        return 'Pending Approval';
      case PostStatus.live:
        return 'Live';
      case PostStatus.sold:
        return 'Sold';
      case PostStatus.ended:
        return 'Ended';
      case PostStatus.rejected:
        return 'Rejected';
    }
  }

  String _getBuyerName(Map<String, dynamic> item, PostStatus status) {
    if (status != PostStatus.sold) return '—';
    final buyer = _s(item['buyerName'] ??
        item['buyer'] ??
        item['winnerName'] ??
        item['winner']);
    if (buyer.isNotEmpty) return buyer;

    final bids = _getBidsForVehicle(_s(item['id']));
    if (bids.isNotEmpty) {
      bids.sort((a, b) => _i(b['amount'] ?? b['bidAmount'])
          .compareTo(_i(a['amount'] ?? a['bidAmount'])));
      final leading = bids.first;
      final leadingName = _s(leading['bidderName'] ?? leading['name']);
      if (leadingName.isNotEmpty) return leadingName;
    }
    return 'Sold';
  }

  String _getBuyerPhone(Map<String, dynamic> item) {
    final phone = _s(item['buyerPhone'] ?? item['winnerPhone']);
    if (phone.isNotEmpty) return phone;
    final bids = _getBidsForVehicle(_s(item['id']));
    if (bids.isNotEmpty) {
      bids.sort((a, b) => _i(b['amount'] ?? b['bidAmount'])
          .compareTo(_i(a['amount'] ?? a['bidAmount'])));
      final leading = bids.first;
      final bPhone = _s(leading['bidderPhone'] ??
          leading['phone'] ??
          leading['bidderUsername']);
      if (bPhone.isNotEmpty) return bPhone;
    }
    return '—';
  }

  List<Map<String, dynamic>> _getAllPosts() {
    final store = LocalListingsStore();
    final List<Map<String, dynamic>> list = [];

    for (var p in store.pendingListings) {
      if (!_b(p['isDeleted'])) {
        list.add({...p, '_source': 'pending'});
      }
    }
    for (var p in store.acceptedListings) {
      if (!_b(p['isDeleted'])) {
        list.add({...p, '_source': 'accepted'});
      }
    }
    for (var p in store.rejectedListings) {
      if (!_b(p['isDeleted'])) {
        list.add({...p, '_source': 'rejected'});
      }
    }
    return list;
  }

  Map<PostStatusFilter, int> _computeCounts(
      List<Map<String, dynamic>> allPosts) {
    int pending = 0;
    int live = 0;
    int sold = 0;
    int ended = 0;
    int rejected = 0;

    for (final post in allPosts) {
      final status = _computePostStatus(post);
      switch (status) {
        case PostStatus.pending:
          pending++;
          break;
        case PostStatus.live:
          live++;
          break;
        case PostStatus.sold:
          sold++;
          break;
        case PostStatus.ended:
          ended++;
          break;
        case PostStatus.rejected:
          rejected++;
          break;
      }
    }

    return {
      PostStatusFilter.all: allPosts.length,
      PostStatusFilter.pending: pending,
      PostStatusFilter.live: live,
      PostStatusFilter.sold: sold,
      PostStatusFilter.ended: ended,
      PostStatusFilter.rejected: rejected,
    };
  }

  List<Map<String, dynamic>> _filterAndSortPosts(
      List<Map<String, dynamic>> allPosts) {
    return allPosts.where((p) {
      final status = _computePostStatus(p);

      // Status tab filter
      if (_selectedFilter == PostStatusFilter.pending &&
          status != PostStatus.pending) {
        return false;
      }
      if (_selectedFilter == PostStatusFilter.live &&
          status != PostStatus.live) {
        return false;
      }
      if (_selectedFilter == PostStatusFilter.sold &&
          status != PostStatus.sold) {
        return false;
      }
      if (_selectedFilter == PostStatusFilter.ended &&
          status != PostStatus.ended) {
        return false;
      }
      if (_selectedFilter == PostStatusFilter.rejected &&
          status != PostStatus.rejected) {
        return false;
      }

      // Search query filter (title, registration number, seller name/phone, city, buyer name)
      if (_searchQuery.isNotEmpty) {
        final title = _s(p['title']).toLowerCase();
        final regNo = _s(p['regNo'] ?? p['stateCode']).toLowerCase();
        final sellerName = _s(p['sellerName'] ?? p['name']).toLowerCase();
        final sellerPhone = _s(p['sellerPhone'] ?? p['phone']).toLowerCase();
        final city = _s(p['city'] ?? p['location']).toLowerCase();
        final buyerName = _getBuyerName(p, status).toLowerCase();

        final match = title.contains(_searchQuery) ||
            regNo.contains(_searchQuery) ||
            sellerName.contains(_searchQuery) ||
            sellerPhone.contains(_searchQuery) ||
            city.contains(_searchQuery) ||
            buyerName.contains(_searchQuery);
        if (!match) return false;
      }

      // Date range filter
      if (_selectedDateRange != null) {
        final dateVal = p['createdAt'] ?? p['time'] ?? p['publishedAt'];
        DateTime? dt;
        if (dateVal is DateTime) {
          dt = dateVal;
        } else if (dateVal != null) {
          dt = DateTime.tryParse(dateVal.toString());
        }
        if (dt != null) {
          final start = DateTime(_selectedDateRange!.start.year,
              _selectedDateRange!.start.month, _selectedDateRange!.start.day);
          final end = DateTime(_selectedDateRange!.end.year,
                  _selectedDateRange!.end.month, _selectedDateRange!.end.day)
              .add(const Duration(days: 1));
          if (dt.isBefore(start) || dt.isAfter(end)) return false;
        }
      }

      // Vehicle type filter
      if (_selectedVehicleType != 'All') {
        final vType =
            _s(p['vehicleType'] ?? p['type'] ?? p['bodyType']).toLowerCase();
        if (!vType.contains(_selectedVehicleType.toLowerCase())) return false;
      }

      // Fuel filter
      if (_selectedFuel != 'All') {
        final fuel = _s(p['fuelType'] ?? p['fuel']).toLowerCase();
        if (fuel != _selectedFuel.toLowerCase()) return false;
      }

      return true;
    }).toList()
      ..sort((a, b) {
        if (_selectedSort == 'Price: High to Low') {
          final priceA = _i(a['expectedPrice'] ?? a['price']);
          final priceB = _i(b['expectedPrice'] ?? b['price']);
          return priceB.compareTo(priceA);
        } else if (_selectedSort == 'Most Bids') {
          final bidsA = _getBidsForVehicle(_s(a['id'])).length;
          final bidsB = _getBidsForVehicle(_s(b['id'])).length;
          return bidsB.compareTo(bidsA);
        } else {
          // Newest
          final dateValA = a['createdAt'] ?? a['time'] ?? a['publishedAt'];
          final dateValB = b['createdAt'] ?? b['time'] ?? b['publishedAt'];
          DateTime? dtA = dateValA is DateTime
              ? dateValA
              : DateTime.tryParse('$dateValA');
          DateTime? dtB = dateValB is DateTime
              ? dateValB
              : DateTime.tryParse('$dateValB');
          dtA ??= DateTime(2020);
          dtB ??= DateTime(2020);
          return dtB.compareTo(dtA);
        }
      });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveNavScaffold(
      isAdmin: true,
      currentIndex: 1, // Posts tab index
      backgroundColor: const Color(0xFFF3F4F6),
      drawer: const AdminNavigationDrawer(),
      appBar: const AdminAppBar(),
      body: ListenableBuilder(
        listenable: LocalListingsStore(),
        builder: (context, _) {
          final allPosts = _getAllPosts();
          final counts = _computeCounts(allPosts);
          final filteredPosts = _filterAndSortPosts(allPosts);

          return LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      _buildStatCards(counts),
                      const SizedBox(height: 12),
                      _buildTabs(counts),
                      _buildSearchAndFilters(allPosts),
                      _buildPostsContent(filteredPosts, allPosts.isEmpty),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Post Details',
            style: TextStyle(
              color: _navy,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Review, manage, and monitor all vehicle listings across auctions',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCards(Map<PostStatusFilter, int> counts) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        int crossAxisCount = 6;
        if (w < 600) {
          crossAxisCount = 2;
        } else if (w < 1000) {
          crossAxisCount = 3;
        }
        final cardWidth =
            (w - 32 - (crossAxisCount - 1) * 12) / crossAxisCount;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _buildStatCard('TOTAL POSTS', '${counts[PostStatusFilter.all]}',
                  _navy, cardWidth),
              _buildStatCard(
                  'PENDING APPROVAL',
                  '${counts[PostStatusFilter.pending]}',
                  _orange,
                  cardWidth),
              _buildStatCard('LIVE', '${counts[PostStatusFilter.live]}', _green,
                  cardWidth),
              _buildStatCard('SOLD', '${counts[PostStatusFilter.sold]}',
                  const Color(0xFF1E3A8A), cardWidth),
              _buildStatCard('ENDED / NO BIDS',
                  '${counts[PostStatusFilter.ended]}', Colors.grey.shade700, cardWidth),
              _buildStatCard('REJECTED', '${counts[PostStatusFilter.rejected]}',
                  _red, cardWidth),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatCard(
      String label, String value, Color valueColor, double width) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs(Map<PostStatusFilter, int> counts) {
    final tabs = [
      {'filter': PostStatusFilter.all, 'label': 'All'},
      {'filter': PostStatusFilter.pending, 'label': 'Pending Approval'},
      {'filter': PostStatusFilter.live, 'label': 'Live'},
      {'filter': PostStatusFilter.sold, 'label': 'Sold'},
      {'filter': PostStatusFilter.ended, 'label': 'Ended'},
      {'filter': PostStatusFilter.rejected, 'label': 'Rejected'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        children: tabs.map((t) {
          final filter = t['filter'] as PostStatusFilter;
          final label = t['label'] as String;
          final count = counts[filter] ?? 0;
          final isSelected = _selectedFilter == filter;

          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                setState(() {
                  _selectedFilter = filter;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? _navy : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? _navy : Colors.grey.shade300,
                  ),
                ),
                child: Text(
                  '$label ($count)',
                  style: TextStyle(
                    color: isSelected ? Colors.white : _navy,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSearchAndFilters(List<Map<String, dynamic>> allPosts) {
    final bool hasActiveFilters = _searchQuery.isNotEmpty ||
        _selectedDateRange != null ||
        _selectedVehicleType != 'All' ||
        _selectedFuel != 'All' ||
        _selectedSort != 'Newest';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search Input
          TextField(
            controller: _searchController,
            onChanged: (val) {
              setState(() {
                _searchQuery = val.trim().toLowerCase();
              });
            },
            decoration: InputDecoration(
              hintText: 'Search by title, reg no, seller, buyer, or city...',
              hintStyle:
                  TextStyle(color: Colors.grey.shade500, fontSize: 13),
              prefixIcon: const Icon(Icons.search, size: 20, color: Colors.grey),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchQuery = '';
                        });
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF9FAFB),
              contentPadding:
                  const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Filters Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // Date Range Button
                OutlinedButton.icon(
                  onPressed: _selectDateRange,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: _selectedDateRange != null ? _orange : _navy,
                    side: BorderSide(
                      color: _selectedDateRange != null
                          ? _orange
                          : Colors.grey.shade300,
                    ),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  icon: Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: _selectedDateRange != null ? _orange : Colors.grey,
                  ),
                  label: Text(
                    _selectedDateRange == null
                        ? 'Date Range'
                        : '${DateFormat('dd MMM').format(_selectedDateRange!.start)} - ${DateFormat('dd MMM').format(_selectedDateRange!.end)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (_selectedDateRange != null) ...[
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => setState(() => _selectedDateRange = null),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close, size: 12),
                    ),
                  ),
                ],
                const SizedBox(width: 8),

                // Vehicle Type Dropdown
                _buildDropdownFilter(
                  label: 'Type',
                  value: _selectedVehicleType,
                  items: const ['All', 'Car', 'Bike', 'Commercial'],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedVehicleType = val);
                  },
                ),
                const SizedBox(width: 8),

                // Fuel Dropdown
                _buildDropdownFilter(
                  label: 'Fuel',
                  value: _selectedFuel,
                  items: const [
                    'All',
                    'Petrol',
                    'Diesel',
                    'Electric',
                    'Hybrid',
                    'CNG'
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedFuel = val);
                  },
                ),
                const SizedBox(width: 8),

                // Sort Dropdown
                _buildDropdownFilter(
                  label: 'Sort',
                  value: _selectedSort,
                  items: const ['Newest', 'Price: High to Low', 'Most Bids'],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedSort = val);
                  },
                ),
                const SizedBox(width: 12),

                // Export CSV
                ElevatedButton.icon(
                  onPressed: () => _exportCsv(allPosts),
                  style: ElevatedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: _navy,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  icon: const Icon(Icons.file_download_outlined, size: 14),
                  label:
                      const Text('Export CSV', style: TextStyle(fontSize: 12)),
                ),

                if (hasActiveFilters) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _selectedDateRange = null;
                        _selectedVehicleType = 'All';
                        _selectedFuel = 'All';
                        _selectedSort = 'Newest';
                      });
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: Colors.grey.shade700,
                    ),
                    child: const Text('Clear', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownFilter({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          style: TextStyle(
            fontSize: 12,
            color: _navy,
            fontWeight: FontWeight.w500,
          ),
          icon: const Icon(Icons.keyboard_arrow_down, size: 16),
          items: items.map((it) {
            return DropdownMenuItem<String>(
              value: it,
              child: Text(it == 'All' ? '$label: All' : it),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: 'Select date range',
      saveText: 'Apply',
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _selectedDateRange ??
          DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 30)),
            end: DateTime.now(),
          ),
      builder: (BuildContext context, Widget? child) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
            child: Theme(
              data: Theme.of(context).copyWith(
                colorScheme: ColorScheme.light(
                  primary: _orange,
                  onPrimary: Colors.white,
                  surface: Colors.white,
                  onSurface: _navy,
                ),
              ),
              child: child!,
            ),
          ),
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDateRange = picked;
      });
    }
  }

  Future<void> _exportCsv(List<Map<String, dynamic>> posts) async {
    final headers = [
      'ID',
      'Title',
      'Registration No',
      'City',
      'Seller Name',
      'Seller Phone',
      'Status',
      'Expected Price',
      'Bids Count',
      'Highest Bid',
      'Buyer Name',
      'Posted Date',
      'End Date',
    ];

    final rows = posts.map((p) {
      final status = _computePostStatus(p);
      final bids = _getBidsForVehicle(_s(p['id']));
      final bidsCount = _i(p['bidsCount'] ?? p['bidCount'] ?? bids.length);
      final highestBid = _getHighestBid(p, bids);
      final expectedPrice =
          _i(p['expectedPrice'] ?? p['price'] ?? p['startingBid']);
      final buyerName = _getBuyerName(p, status);
      final postedDate =
          _formatPostedDate(p['createdAt'] ?? p['time'] ?? p['date']);
      final endDate = _formatPostedDate(p['endTime']);

      return [
        _s(p['id']),
        _s(p['title'], 'Vehicle'),
        _s(p['regNo'] ?? p['stateCode']),
        _s(p['city'] ?? p['location']),
        _s(p['sellerName'] ?? p['name']),
        _s(p['sellerPhone'] ?? p['phone']),
        _statusLabel(status),
        expectedPrice.toString(),
        bidsCount.toString(),
        highestBid.toString(),
        buyerName,
        postedDate,
        endDate,
      ];
    }).toList();

    final buffer = StringBuffer();
    buffer.writeln(
        headers.map((h) => '"${h.replaceAll('"', '""')}"').join(','));
    for (final row in rows) {
      buffer.writeln(
          row.map((c) => '"${c.replaceAll('"', '""')}"').join(','));
    }
    final csvString = buffer.toString();
    final bytes =
        Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csvString)]);
    final filename =
        'vehicle_posts_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';

    try {
      if (kIsWeb) {
        WebDownloadHelper.downloadBytes(bytes, filename);
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final file = File('${dir.path}/$filename');
        await file.writeAsBytes(bytes);
        // ignore: deprecated_member_use
        await Share.shareXFiles(
          [XFile(file.path, mimeType: 'text/csv', name: filename)],
          subject: filename,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Exported ${rows.length} posts to CSV'),
            backgroundColor: _navy,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export CSV: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }

  Widget _buildPostsContent(
      List<Map<String, dynamic>> filteredPosts, bool hasNoPostsAtAll) {
    if (hasNoPostsAtAll) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.directions_car_outlined,
                  size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                'No posts yet',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (filteredPosts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                'No posts found matching criteria',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isMobile = MediaQuery.of(context).size.width < 768;
    if (isMobile) {
      return _buildMobilePostsList(filteredPosts);
    } else {
      return _buildWebPostsTable(filteredPosts);
    }
  }

  Widget _buildMobilePostsList(List<Map<String, dynamic>> posts) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: posts.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, i) => _buildPostCardMobile(posts[i]),
    );
  }

  Widget _buildPostCardMobile(Map<String, dynamic> item) {
    final status = _computePostStatus(item);
    final bids = _getBidsForVehicle(_s(item['id']));
    final bidsCount = _i(item['bidsCount'] ?? item['bidCount'] ?? bids.length);
    final highestBid = _getHighestBid(item, bids);
    final expectedPrice =
        _i(item['expectedPrice'] ?? item['price'] ?? item['startingBid']);
    final buyerName = _getBuyerName(item, status);
    final postedDate =
        _formatPostedDate(item['createdAt'] ?? item['time'] ?? item['date']);
    final timeStr = _formatEndTime(item['endTime'], status);
    final city = _s(item['city'] ?? item['location'], 'N/A');
    final regNo = _s(item['regNo'] ?? item['stateCode'], 'Unregistered');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thumbnail + Title + RegNo + Status
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: ListingImage(
                  listing: item,
                  width: 70,
                  height: 70,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            _s(item['title'], 'Vehicle Title'),
                            style: TextStyle(
                              color: _navy,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _buildStatusChip(status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            regNo,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          city,
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),

          // Seller and Posted date
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Seller: ${_s(item['sellerName'] ?? item['name'], 'Seller')} (${_s(item['sellerPhone'] ?? item['phone'])})',
                style:
                    TextStyle(fontSize: 11, color: Colors.grey.shade700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Posted: $postedDate',
                style:
                    TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
              Text(
                status == PostStatus.live
                    ? 'Time left: $timeStr'
                    : 'End: $timeStr',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: status == PostStatus.live ? _orange : Colors.grey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Price + Bids + Highest Bid
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('EXPECTED',
                        style: TextStyle(fontSize: 9, color: Colors.grey)),
                    Text(
                      _formatPrice(expectedPrice),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _navy),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text('BIDS',
                        style: TextStyle(fontSize: 9, color: Colors.grey)),
                    Text(
                      '$bidsCount',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('HIGHEST BID',
                        style: TextStyle(fontSize: 9, color: Colors.grey)),
                    Text(
                      highestBid > 0 ? _formatPrice(highestBid) : '—',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: highestBid > 0 ? _green : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (status == PostStatus.sold) ...[
            const SizedBox(height: 6),
            Text(
              'Buyer: $buyerName',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _navy,
              ),
            ),
          ],

          const SizedBox(height: 10),

          // Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => _showPostDetailsDialog(item),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                child: const Text('View Details', style: TextStyle(fontSize: 11)),
              ),
              if (status == PostStatus.pending) ...[
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: () => _executeApprovePost(item),
                  style: ElevatedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                  ),
                  child: const Text('Approve', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => _showRejectPostDialog(context, item),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: _red,
                    side: BorderSide(color: _red),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                  ),
                  child: const Text('Reject', style: TextStyle(fontSize: 11)),
                ),
              ] else if (status == PostStatus.live) ...[
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => _showExtendAuctionDialog(context, item),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: _orange,
                    side: BorderSide(color: _orange),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                  ),
                  child: const Text('Extend', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => _showCancelAuctionDialog(context, item),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: _red,
                    side: BorderSide(color: _red),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                  ),
                  child: const Text('Cancel', style: TextStyle(fontSize: 11)),
                ),
                if (kDevMode) ...[
                  const SizedBox(width: 6),
                  ElevatedButton(
                    onPressed: () => _showEndAuctionNowDialog(context, item),
                    style: ElevatedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: _red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                    ),
                    child: const Text('End Now', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ] else if (status == PostStatus.rejected ||
                  status == PostStatus.ended) ...[
                const SizedBox(width: 6),
                TextButton(
                  onPressed: () => _showDeletePostDialog(context, item),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: _red,
                  ),
                  child: const Text('Delete Post', style: TextStyle(fontSize: 11)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWebPostsTable(List<Map<String, dynamic>> posts) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: DataTable(
                  headingRowColor:
                      WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                  headingTextStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _navy,
                  ),
                  dataRowMinHeight: 68,
                  dataRowMaxHeight: 80,
                  columnSpacing: 18,
                  columns: const [
                    DataColumn(label: Text('VEHICLE')),
                    DataColumn(label: Text('SELLER')),
                    DataColumn(label: Text('POSTED DATE')),
                    DataColumn(label: Text('EXPECTED PRICE')),
                    DataColumn(label: Text('BIDS')),
                    DataColumn(label: Text('HIGHEST BID')),
                    DataColumn(label: Text('TIME LEFT / END')),
                    DataColumn(label: Text('BUYER')),
                    DataColumn(label: Text('STATUS')),
                    DataColumn(label: Text('ACTIONS')),
                  ],
                  rows: posts.map((item) {
                    final status = _computePostStatus(item);
                    final bids = _getBidsForVehicle(_s(item['id']));
                    final bidsCount = _i(
                        item['bidsCount'] ?? item['bidCount'] ?? bids.length);
                    final highestBid = _getHighestBid(item, bids);
                    final expectedPrice = _i(item['expectedPrice'] ??
                        item['price'] ??
                        item['startingBid']);
                    final buyerName = _getBuyerName(item, status);
                    final postedDate = _formatPostedDate(
                        item['createdAt'] ?? item['time'] ?? item['date']);
                    final timeStr = _formatEndTime(item['endTime'], status);
                    final city = _s(item['city'] ?? item['location'], 'N/A');
                    final regNo =
                        _s(item['regNo'] ?? item['stateCode'], 'Unregistered');

                    return DataRow(
                      cells: [
                        // Vehicle Thumbnail + Title + RegNo + City
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: ListingImage(
                                  listing: item,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 10),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 160),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _s(item['title'], 'Vehicle Title'),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                        color: _navy,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$regNo • $city',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Seller
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              UserAvatar(
                                ProfileStorageHelper.normalizePhone(_s(item['sellerPhone'] ?? item['phone'])),
                                _s(item['sellerName'] ?? item['name'], 'Seller'),
                                size: 28,
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    _s(item['sellerName'] ?? item['name'], 'Seller'),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    _s(item['sellerPhone'] ?? item['phone']),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Posted Date
                        DataCell(
                          Text(
                            postedDate,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),

                        // Expected Price
                        DataCell(
                          Text(
                            _formatPrice(expectedPrice),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _navy,
                            ),
                          ),
                        ),

                        // Bids count
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$bidsCount bids',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),

                        // Highest Bid
                        DataCell(
                          Text(
                            highestBid > 0 ? _formatPrice(highestBid) : '—',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: highestBid > 0 ? _green : Colors.grey,
                            ),
                          ),
                        ),

                        // Time Left / End Date
                        DataCell(
                          Text(
                            timeStr,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: status == PostStatus.live
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: status == PostStatus.live
                                  ? _orange
                                  : Colors.grey.shade700,
                            ),
                          ),
                        ),

                        // Buyer Name
                        DataCell(
                          Text(
                            buyerName,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: status == PostStatus.sold
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                              color: status == PostStatus.sold
                                  ? _navy
                                  : Colors.grey,
                            ),
                          ),
                        ),

                        // Status Chip
                        DataCell(_buildStatusChip(status)),

                        // Actions
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'View Details',
                                icon: Icon(Icons.visibility_outlined,
                                    size: 18, color: Colors.blue.shade700),
                                onPressed: () => _showPostDetailsDialog(item),
                              ),
                              if (status == PostStatus.pending) ...[
                                IconButton(
                                  tooltip: 'Approve',
                                  icon: Icon(Icons.check_circle_outline,
                                      size: 18, color: _green),
                                  onPressed: () => _executeApprovePost(item),
                                ),
                                IconButton(
                                  tooltip: 'Reject',
                                  icon: Icon(Icons.cancel_outlined,
                                      size: 18, color: _red),
                                  onPressed: () =>
                                      _showRejectPostDialog(context, item),
                                ),
                              ] else if (status == PostStatus.live) ...[
                                IconButton(
                                  tooltip: 'Extend Time',
                                  icon: Icon(Icons.update,
                                      size: 18, color: _orange),
                                  onPressed: () =>
                                      _showExtendAuctionDialog(context, item),
                                ),
                                IconButton(
                                  tooltip: 'Cancel Auction',
                                  icon: Icon(Icons.block, size: 18, color: _red),
                                  onPressed: () =>
                                      _showCancelAuctionDialog(context, item),
                                ),
                                if (kDevMode) ...[
                                  IconButton(
                                    tooltip: 'End Now (Test)',
                                    icon: const Icon(Icons.stop_circle_outlined,
                                        size: 18, color: Colors.purple),
                                    onPressed: () =>
                                        _showEndAuctionNowDialog(context, item),
                                  ),
                                ],
                              ] else if (status == PostStatus.rejected ||
                                  status == PostStatus.ended) ...[
                                IconButton(
                                  tooltip: 'Delete Post',
                                  icon: Icon(Icons.delete_outline,
                                      size: 18, color: _red),
                                  onPressed: () =>
                                      _showDeletePostDialog(context, item),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildStatusChip(PostStatus status) {
    Color color;
    String label;
    switch (status) {
      case PostStatus.pending:
        color = _orange;
        label = 'Pending';
        break;
      case PostStatus.live:
        color = _green;
        label = 'Live';
        break;
      case PostStatus.sold:
        color = _navy;
        label = 'Sold';
        break;
      case PostStatus.ended:
        color = Colors.grey.shade600;
        label = 'Ended';
        break;
      case PostStatus.rejected:
        color = _red;
        label = 'Rejected';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ==========================================
  // VIEW DETAILS DIALOG
  // ==========================================
  void _showPostDetailsDialog(Map<String, dynamic> item) {
    final status = _computePostStatus(item);
    final bids = _getBidsForVehicle(_s(item['id']));
    final expectedPrice =
        _i(item['expectedPrice'] ?? item['price'] ?? item['startingBid']);
    final buyerName = _getBuyerName(item, status);
    final buyerPhone = _getBuyerPhone(item);
    final postedDate =
        _formatPostedDate(item['createdAt'] ?? item['time'] ?? item['date']);
    final endDate = _formatPostedDate(item['endTime']);

    // Check payment status from pendingPayments
    final itemId = _s(item['id']);
    final store = LocalListingsStore();
    final payment = store.pendingPayments.firstWhere(
      (p) => _s(p['id']) == itemId || _s(p['listingId']) == itemId,
      orElse: () => <String, dynamic>{},
    );
    String paymentStatus = 'N/A';
    if (payment.isNotEmpty) {
      paymentStatus = _s(payment['status'], 'Pending Verification');
    } else if (status == PostStatus.sold) {
      paymentStatus = 'Pending Verification / Awaiting Token';
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 850),
            child: Scaffold(
              appBar: AppBar(
                backgroundColor: Colors.white,
                elevation: 1,
                leading: IconButton(
                  icon: const Icon(Icons.close, color: Colors.black),
                  onPressed: () => Navigator.pop(ctx),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _s(item['title'], 'Vehicle Details'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: _navy,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      fit: FlexFit.loose,
                      child: _buildStatusChip(status),
                    ),
                  ],
                ),
              ),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Photo Gallery
                    const Text(
                      'Photo Gallery',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    _buildPhotoGallery(item),
                    const SizedBox(height: 18),

                    // PDF Previews Row
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth < 450) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _navy,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.picture_as_pdf, size: 18),
                                label: const Text('View 5-Step Listing PDF',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                onPressed: () => _openListingPdf(item),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _navy,
                                  side: BorderSide(color: _navy),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.fact_check_outlined, size: 18),
                                label: const Text('View Inspection Report PDF',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                onPressed: () => _openInspectionPdf(item),
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _navy,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.picture_as_pdf, size: 18),
                                label: const Text('View 5-Step Listing PDF',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                onPressed: () => _openListingPdf(item),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _navy,
                                  side: BorderSide(color: _navy),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.fact_check_outlined, size: 18),
                                label: const Text('View Inspection Report PDF',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                onPressed: () => _openInspectionPdf(item),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    // Key Vehicle Specs Grid
                    const Text(
                      'Vehicle Specifications',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 16,
                      runSpacing: 10,
                      children: [
                        _buildSpecChip('Expected Price', _formatPrice(expectedPrice)),
                        _buildSpecChip('Registration', _s(item['regNo'] ?? item['stateCode'], 'N/A')),
                        _buildSpecChip('City / State', _s(item['city'] ?? item['location'], 'N/A')),
                        _buildSpecChip('Fuel Type', _s(item['fuelType'] ?? item['fuel'], 'N/A')),
                        _buildSpecChip('Transmission', _s(item['transmission'], 'N/A')),
                        _buildSpecChip('KM Driven', _s(item['kmDriven'] ?? item['kms'], 'N/A')),
                        _buildSpecChip('Ownership', _s(item['ownership'] ?? item['owner'], 'N/A')),
                        _buildSpecChip('Brand / Model', '${_s(item['brand'] ?? item['make'])} ${_s(item['model'])}'.trim()),
                        _buildSpecChip('Posted Date', postedDate),
                        _buildSpecChip('Auction End', endDate),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    // Contact & Payment Details
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompact = constraints.maxWidth < 450;
                        final sellerCard = Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Seller Contact',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  UserAvatar(
                                    ProfileStorageHelper.normalizePhone(_s(item['sellerPhone'] ?? item['phone'])),
                                    _s(item['sellerName'] ?? item['name'], 'Seller'),
                                    size: 32,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Name: ${_s(item['sellerName'] ?? item['name'], 'N/A')}',
                                          style: const TextStyle(fontSize: 12),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'Phone: ${_s(item['sellerPhone'] ?? item['phone'], 'N/A')}',
                                          style: const TextStyle(fontSize: 12),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );

                        final buyerCard = Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Buyer Contact',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Text(
                                'Name: $buyerName',
                                style: const TextStyle(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Phone: $buyerPhone',
                                style: const TextStyle(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );

                        if (isCompact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              sellerCard,
                              const SizedBox(height: 8),
                              buyerCard,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: sellerCard),
                            const SizedBox(width: 12),
                            Expanded(child: buyerCard),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    // Payment Status
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.payment,
                              size: 18, color: Color(0xFF16A34A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Payment Status: $paymentStatus',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    // Bid History
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Bid History',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${bids.length} total bid(s)',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildBidHistory(bids),
                  ],
                ),
              ),
              bottomNavigationBar: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Colors.grey.shade200)),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (status == PostStatus.pending) ...[
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _executeApprovePost(item);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Approve Post'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showRejectPostDialog(context, item);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          side: BorderSide(color: _red),
                        ),
                        child: const Text('Reject Post'),
                      ),
                    ] else if (status == PostStatus.live) ...[
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showExtendAuctionDialog(context, item);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _orange,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Extend Time'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showCancelAuctionDialog(context, item);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          side: BorderSide(color: _red),
                        ),
                        child: const Text('Cancel Auction'),
                      ),
                      if (kDevMode)
                        ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showEndAuctionNowDialog(context, item);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _red,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('End Now'),
                        ),
                    ] else if (status == PostStatus.rejected ||
                        status == PostStatus.ended) ...[
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showDeletePostDialog(context, item);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          side: BorderSide(color: _red),
                        ),
                        child: const Text('Delete Post'),
                      ),
                    ],
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSpecChip(String label, String value) {
    return Container(
      width: 170,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoGallery(Map<String, dynamic> item) {
    final photoCount = _i(item['photoCount'] ??
        item['imageCount'] ??
        (item['images'] is List ? (item['images'] as List).length : 5));
    final count = photoCount > 0 ? photoCount : 5;

    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          return GestureDetector(
            onTap: () {
              showDialog(
                context: context,
                builder: (ctx) => Dialog(
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: 600, maxHeight: 600),
                    child: Stack(
                      children: [
                        Center(
                          child: InteractiveViewer(
                            child: ListingImage(
                              listing: item,
                              index: idx,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: IconButton(
                            icon: const Icon(Icons.close, color: Colors.white),
                            style: IconButton.styleFrom(
                                backgroundColor: Colors.black54),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
            child: Container(
              width: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListingImage(
                listing: item,
                index: idx,
                fit: BoxFit.cover,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBidHistory(List<Map<String, dynamic>> bids) {
    if (bids.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        alignment: Alignment.center,
        child: Text(
          'No bids placed yet',
          style: TextStyle(
              color: Colors.grey.shade600, fontStyle: FontStyle.italic),
        ),
      );
    }

    final sortedBids = List<Map<String, dynamic>>.from(bids);
    sortedBids.sort((a, b) => _i(b['amount'] ?? b['bidAmount'])
        .compareTo(_i(a['amount'] ?? a['bidAmount'])));

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: sortedBids.length > 5 ? 5 : sortedBids.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final b = sortedBids[i];
        final amount = _i(b['amount'] ?? b['bidAmount'] ?? b['price']);
        final bidderName = _s(b['bidderName'] ?? b['name'], 'Bidder');
        final bidderPhone =
            ProfileStorageHelper.normalizePhone(_s(b['bidderPhone'] ?? b['bidderUsername'] ?? b['phone']));
        final bidTime =
            _formatPostedDate(b['time'] ?? b['timestamp'] ?? b['date']);

        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: i == 0 ? _green : Colors.grey.shade300,
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: i == 0 ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              UserAvatar(ProfileStorageHelper.normalizePhone(bidderPhone), bidderName, size: 24),
            ],
          ),
          title: Text('$bidderName (${_formatPrice(amount)})',
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
          subtitle: Text(
            [if (bidderPhone.isNotEmpty) bidderPhone, bidTime].join(' • '),
            style: const TextStyle(fontSize: 11),
          ),
          trailing: i == 0
              ? Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                      color: _green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4)),
                  child: Text('Leading',
                      style: TextStyle(
                          color: _green,
                          fontSize: 10,
                          fontWeight: FontWeight.bold)),
                )
              : null,
        );
      },
    );
  }

  void _openListingPdf(Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 1,
            leading: IconButton(
              icon: const Icon(Icons.close, color: Colors.black),
              onPressed: () => Navigator.pop(ctx),
            ),
            title: Text(
              'Listing PDF: ${_s(item['title'], 'Vehicle')}',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black),
            ),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: FutureBuilder<Uint8List>(
                future: ListingDocumentService.generateListingPdf(item),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return Center(
                      child: Text(
                          'Failed to generate listing PDF: ${snapshot.error}'),
                    );
                  }
                  final pdfData = snapshot.data!;
                  return Column(
                    children: [
                      Expanded(
                        child: PdfPreview(
                          build: (format) => pdfData,
                          canChangeOrientation: false,
                          canChangePageFormat: false,
                          canDebug: false,
                          useActions: false,
                        ),
                      ),
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 16),
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _orange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 12),
                          ),
                          icon: const Icon(Icons.download),
                          label: const Text('Download PDF'),
                          onPressed: () => ShareService.downloadPdf(
                            context,
                            pdfData,
                            'listing-${_s(item['id'])}.pdf',
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<Uint8List?> _loadInspectionBytes(Map<String, dynamic> item) async {
    final id = _s(item['id']);
    if (_inspectionBytesCache.containsKey(id)) {
      return _inspectionBytesCache[id];
    }
    if (item['inspectionReportBytes'] is Uint8List) {
      final b = item['inspectionReportBytes'] as Uint8List;
      if (b.isNotEmpty) {
        _inspectionBytesCache[id] = b;
        return b;
      }
    }
    final phone = _s(item['sellerPhone'] ?? item['phone'], 'unknown_phone');
    try {
      final blob = BlobStorage();
      var bytes = await blob.get('$phone/$id/inspection');
      if (bytes == null || bytes.isEmpty) {
        bytes = await blob.get('$id/inspection');
      }
      if (bytes != null && bytes.isNotEmpty) {
        _inspectionBytesCache[id] = bytes;
        return bytes;
      }
    } catch (_) {}
    _inspectionBytesCache[id] = null;
    return null;
  }

  void _openInspectionPdf(Map<String, dynamic> item) async {
    final pdfBytes = await _loadInspectionBytes(item);
    if (!mounted) return;
    if (pdfBytes == null ||
        pdfBytes.length < 4 ||
        pdfBytes[0] != 0x25 ||
        pdfBytes[1] != 0x50 ||
        pdfBytes[2] != 0x44 ||
        pdfBytes[3] != 0x46) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inspection report not uploaded or invalid PDF format'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F4F6),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 1,
            leading: IconButton(
              icon: const Icon(Icons.close, color: Colors.black),
              onPressed: () => Navigator.pop(ctx),
            ),
            title: Text(
              'Inspection Report: ${_s(item['title'], 'Vehicle')}',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black),
            ),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                children: [
                  Expanded(
                    child: PdfPreview(
                      build: (format) => pdfBytes,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                      useActions: false,
                    ),
                  ),
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 16),
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _orange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                      ),
                      icon: const Icon(Icons.download),
                      label: const Text('Download Report'),
                      onPressed: () => ShareService.downloadPdf(
                        context,
                        pdfBytes,
                        _s(item['inspectionReportName'],
                            'inspection-${_s(item['id'])}.pdf'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // ACTION HANDLERS
  // ==========================================
  void _executeApprovePost(Map<String, dynamic> item) {
    try {
      final id = _s(item['id']);
      final title = _s(item['title'], 'Vehicle');
      final durationHours = _i(item['durationHours'], 48);
      final publishedAt = DateTime.now();
      final endTime = publishedAt.add(Duration(hours: durationHours));

      LocalListingsStore().acceptListing({
        ...item,
        'status': 'live',
        'publishedAt': publishedAt.toIso8601String(),
        'endTime': endTime.toIso8601String(),
        'endProcessed': false,
        'ref':
            'V-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
        'time': 'Approved recently',
      });

      final sellerPhone = _s(item['sellerPhone'] ?? item['phone']);
      if (sellerPhone.isNotEmpty) {
        ClientNotificationStore().addNotification(
          'Your listing "$title" is now live. Auction ends on ${endTime.toString().substring(0, 16)} ($durationHours hrs)',
          'listing_live',
          sellerPhone,
          refId: id,
          recipientRole: 'seller',
        );
      }

      AdminClientsStore().addHistoryEntry(
        name: 'Admin',
        phone: 'Admin',
        action: 'Approved post "$title"',
        type: 'post_approve',
      );

      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Post "$title" approved and published successfully'),
            backgroundColor: _green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to approve post: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }

  void _showRejectPostDialog(BuildContext context, Map<String, dynamic> item) {
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Reject Post',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Are you sure you want to reject post "${_s(item['title'], 'Vehicle')}"?'),
              const SizedBox(height: 12),
              const Text('Reason for rejection (required):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Enter reason for rejection',
                  border:
                      OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Please enter a rejection reason')),
                  );
                  return;
                }
                Navigator.pop(ctx);
                _executeRejectPost(item, reason);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: _red, foregroundColor: Colors.white),
              child: const Text('Reject'),
            ),
          ],
        );
      },
    );
  }

  void _executeRejectPost(Map<String, dynamic> item, String reason) {
    try {
      final id = _s(item['id']);
      final title = _s(item['title'], 'Vehicle');

      LocalListingsStore().rejectListing({
        ...item,
        'status': 'rejected',
        'rejectReason': reason,
        'reason': reason,
        'rejectedAt': DateTime.now().toIso8601String(),
        'time': 'Declined recently',
      });

      final sellerPhone = _s(item['sellerPhone'] ?? item['phone']);
      if (sellerPhone.isNotEmpty) {
        ClientNotificationStore().addNotification(
          'Your listing "$title" was rejected. Reason: $reason',
          'listing_rejected',
          sellerPhone,
          refId: id,
          recipientRole: 'seller',
        );
      }

      AdminClientsStore().addHistoryEntry(
        name: 'Admin',
        phone: 'Admin',
        action: 'Rejected post "$title". Reason: $reason',
        type: 'post_reject',
      );

      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Post "$title" rejected'),
            backgroundColor: _red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to reject post: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }

  void _showExtendAuctionDialog(
      BuildContext context, Map<String, dynamic> item) {
    int selectedHours = 24;
    final reasonController = TextEditingController(text: 'Admin extension');

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Extend Auction Time',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Extend auction for "${_s(item['title'], 'Vehicle')}"'),
                  const SizedBox(height: 16),
                  const Text('Duration:',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [1, 2, 6, 12, 24, 48].map((h) {
                      final isSel = selectedHours == h;
                      return ChoiceChip(
                        label: Text('$h hr${h > 1 ? 's' : ''}'),
                        selected: isSel,
                        onSelected: (val) {
                          if (val) setDialogState(() => selectedHours = h);
                        },
                        selectedColor: _orange,
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Reason (optional):',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: reasonController,
                    decoration: InputDecoration(
                      hintText: 'e.g. Higher interest, technical delay',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _executeExtendAuction(
                        item, selectedHours, reasonController.text.trim());
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _orange, foregroundColor: Colors.white),
                  child: const Text('Extend Auction'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _executeExtendAuction(
      Map<String, dynamic> item, int hours, String reason) {
    try {
      final currentEndStr = item['endTime']?.toString();
      DateTime baseTime = currentEndStr != null
          ? (DateTime.tryParse(currentEndStr) ?? DateTime.now())
          : DateTime.now();
      if (baseTime.isBefore(DateTime.now())) {
        baseTime = DateTime.now();
      }
      final newEnd = baseTime.add(Duration(hours: hours));

      final updated = Map<String, dynamic>.from(item);
      updated['endTime'] = newEnd.toIso8601String();
      updated['endProcessed'] = false;
      updated['status'] = 'live';

      LocalListingsStore().updateListing(updated);

      final title = _s(item['title'], 'Vehicle');
      final id = _s(item['id']);
      final sellerPhone = _s(item['sellerPhone'] ?? item['phone']);

      if (sellerPhone.isNotEmpty) {
        ClientNotificationStore().addNotification(
          'Auction for "$title" extended by $hours hour(s). Reason: $reason',
          'auction_extended',
          sellerPhone,
          refId: id,
          recipientRole: 'seller',
        );
      }

      final bidderPhones = LocalListingsStore()
          .acceptedBids
          .where((b) => _s(b['vehicleId'] ?? b['listingId']) == id)
          .map((b) => ProfileStorageHelper.normalizePhone(
              _s(b['bidderPhone'] ?? b['bidderUsername'] ?? b['phone'])))
          .where((p) => p.isNotEmpty)
          .toSet();

      for (final bPhone in bidderPhones) {
        ClientNotificationStore().addNotification(
          'Auction for "$title" extended by $hours hour(s).',
          'auction_extended',
          bPhone,
          refId: id,
          recipientRole: 'buyer',
        );
      }

      AdminClientsStore().addHistoryEntry(
        name: 'Admin',
        phone: 'Admin',
        action:
            'Extended auction for "$title" by $hours hr(s). Reason: $reason',
        type: 'auction_extend',
      );

      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Auction extended by $hours hour(s) successfully'),
            backgroundColor: _green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to extend auction: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }

  void _showCancelAuctionDialog(
      BuildContext context, Map<String, dynamic> item) {
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Cancel Auction',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Are you sure you want to cancel the auction for "${_s(item['title'], 'Vehicle')}"?'),
              const SizedBox(height: 12),
              const Text('Reason for cancellation (required):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Enter reason for cancellation',
                  border:
                      OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Dismiss'),
            ),
            ElevatedButton(
              onPressed: () {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Please enter a cancellation reason')),
                  );
                  return;
                }
                Navigator.pop(ctx);
                _executeCancelAuction(item, reason);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: _red, foregroundColor: Colors.white),
              child: const Text('Cancel Auction'),
            ),
          ],
        );
      },
    );
  }

  void _executeCancelAuction(Map<String, dynamic> item, String reason) {
    try {
      final updated = Map<String, dynamic>.from(item);
      updated['status'] = 'cancelled';
      updated['cancellationReason'] = reason;
      updated['endProcessed'] = true;

      LocalListingsStore().updateListing(updated);

      final title = _s(item['title'], 'Vehicle');
      final id = _s(item['id']);
      final sellerPhone = _s(item['sellerPhone'] ?? item['phone']);

      if (sellerPhone.isNotEmpty) {
        ClientNotificationStore().addNotification(
          'Auction for "$title" was cancelled by Admin. Reason: $reason',
          'auction_cancelled',
          sellerPhone,
          refId: id,
          recipientRole: 'seller',
        );
      }

      final bidderPhones = LocalListingsStore()
          .acceptedBids
          .where((b) => _s(b['vehicleId'] ?? b['listingId']) == id)
          .map((b) => ProfileStorageHelper.normalizePhone(
              _s(b['bidderPhone'] ?? b['bidderUsername'] ?? b['phone'])))
          .where((p) => p.isNotEmpty)
          .toSet();

      for (final bPhone in bidderPhones) {
        ClientNotificationStore().addNotification(
          'Auction for "$title" was cancelled by Admin. Reason: $reason',
          'auction_cancelled',
          bPhone,
          refId: id,
          recipientRole: 'buyer',
        );
      }

      AdminClientsStore().addHistoryEntry(
        name: 'Admin',
        phone: 'Admin',
        action: 'Cancelled auction for "$title". Reason: $reason',
        type: 'auction_cancel',
      );

      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Auction cancelled for "$title"'),
            backgroundColor: _red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to cancel auction: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }

  void _showEndAuctionNowDialog(
      BuildContext context, Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('End Auction Now?',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          content: Text(
            'This will immediately end the auction for "${_s(item['title'], 'Vehicle')}". The leading bidder (if any) will be marked as winner and token payment will be initialized.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _executeEndAuctionNow(item);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: _red, foregroundColor: Colors.white),
              child: const Text('End Auction Now'),
            ),
          ],
        );
      },
    );
  }

  void _executeEndAuctionNow(Map<String, dynamic> item) {
    try {
      final id = _s(item['id']);
      final title = _s(item['title'], 'Vehicle');

      LocalListingsStore().endAuction(id);

      AdminClientsStore().addHistoryEntry(
        name: 'Admin',
        phone: 'Admin',
        action: 'Ended auction early for "$title"',
        type: 'auction_end',
      );

      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Auction ended early for "$title"'),
            backgroundColor: _green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to end auction early: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }

  void _showDeletePostDialog(BuildContext context, Map<String, dynamic> item) {
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Delete Post',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Are you sure you want to permanently delete post "${_s(item['title'], 'Vehicle')}"?'),
              const SizedBox(height: 12),
              const Text('Reason for deletion (required):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Enter reason (e.g., spam, duplicate, inappropriate)',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Please enter a deletion reason')),
                  );
                  return;
                }
                Navigator.pop(ctx);
                _executeDeletePost(item, reason);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: _red, foregroundColor: Colors.white),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  void _executeDeletePost(Map<String, dynamic> item, String reason) {
    try {
      final store = LocalListingsStore();
      final id = _s(item['id']);
      final title = _s(item['title'], 'Vehicle');

      for (int i = 0; i < store.acceptedListings.length; i++) {
        if (store.acceptedListings[i]['id'] == id) {
          store.acceptedListings[i] = {
            ...store.acceptedListings[i],
            'isDeleted': true,
            'deleteReason': reason,
            'deletedAt': DateTime.now().toIso8601String(),
          };
          store.updateListing(store.acceptedListings[i]);
          break;
        }
      }

      for (int i = 0; i < store.rejectedListings.length; i++) {
        if (store.rejectedListings[i]['id'] == id) {
          store.rejectedListings[i] = {
            ...store.rejectedListings[i],
            'isDeleted': true,
            'deleteReason': reason,
            'deletedAt': DateTime.now().toIso8601String(),
          };
          break;
        }
      }

      AdminClientsStore().addHistoryEntry(
        name: 'Admin',
        phone: 'Admin',
        action: 'Deleted post "$title". Reason: $reason',
        type: 'post_delete',
      );

      setState(() {});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Post "$title" deleted successfully'),
            backgroundColor: _navy,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete post: $e'),
            backgroundColor: _red,
          ),
        );
      }
    }
  }
}
