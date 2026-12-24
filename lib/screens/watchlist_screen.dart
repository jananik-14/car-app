import 'package:flutter/material.dart';
import '../widgets/buyer_vehicle_gallery_dialog.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import '../widgets/responsive_nav_scaffold.dart';
import '../utils/watchlist_store.dart';
import '../utils/local_listings_store.dart';
import '../widgets/countdown_timer.dart';
import '../widgets/listing_image.dart';
import '../utils/responsive_helper.dart';

class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  final Color navyBlue = const Color(0xFF001128);
  final Color orange = const Color(0xFFFB7800);

  String _formatPrice(dynamic amount) {
    if (amount == null) return 'Not provided';
    int parsed = 0;
    if (amount is int) parsed = amount;
    else if (amount is num) parsed = amount.toInt();
    else if (amount is String) {
      final sanitized = amount.replaceAll(RegExp(r'[^0-9]'), '');
      parsed = int.tryParse(sanitized) ?? 0;
    }
    return '₹${CurrencyFormatter.formatCurrency(parsed)}';
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveNavScaffold(
      currentIndex: 1,
      backgroundColor: Colors.grey.shade50,
      appBar: _buildAppBar(),
      body: ListenableBuilder(
        listenable: Listenable.merge([WatchlistStore(), LocalListingsStore()]),
        builder: (context, child) {
          final savedVehicleIds = WatchlistStore().savedVehicleIds;
          final allListings = LocalListingsStore().acceptedListings;
          
          List<Map<String, dynamic>> liveVehicles = [];
          List<Map<String, dynamic>> closedVehicles = [];

          for (var savedId in savedVehicleIds) {
            Map<String, dynamic>? realVehicle;
            for (var listing in allListings) {
              if (listing['id']?.toString() == savedId.toString()) {
                realVehicle = listing;
                break;
              }
            }
            if (realVehicle == null) continue;

            final status = (realVehicle['status'] ?? '').toString().toLowerCase();
            final now = DateTime.now();
            final endTime = DateTime.tryParse(realVehicle['endTime']?.toString() ?? '');
            final bool isPastEnd = endTime != null && (now.isAfter(endTime) || now.isAtSameMomentAs(endTime));
            final bool isClosed = status == 'ended' || status == 'ended_no_bids' || status == 'sold' || status == 'bought' || realVehicle['endProcessed'] == true || isPastEnd;

            if (isClosed) {
              closedVehicles.add(realVehicle);
            } else if (status == 'live') {
              liveVehicles.add(realVehicle);
            }
          }

          final allSaved = [...liveVehicles, ...closedVehicles];

          return Column(
            children: [
              _buildHeadingRow(allSaved.length),
              Expanded(
                child: _buildListContent(allSaved),
              ),
            ],
          );
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final isMobile = ResponsiveHelper.isMobile(context);
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: isMobile ? 16 : 24,
      title: isMobile
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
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
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Watchlist',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          letterSpacing: -0.3,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          : Text(
              'Watchlist',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    letterSpacing: -0.3,
                  ),
            ),
    );
  }

  Widget _buildHeadingRow(int totalCount) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$totalCount saved lots',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.outline,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildListContent(List<Map<String, dynamic>> vehicles) {
    if (vehicles.isEmpty) return _buildEmptyState('No saved lots yet');
    
    Widget listOrGrid;
    if (ResponsiveHelper.isMobile(context)) {
      listOrGrid = ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: vehicles.length,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(bottom: 16.0),
          child: _buildWatchlistCard(vehicles[index]),
        ),
      );
    } else {
      listOrGrid = GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: ResponsiveHelper.gridColumns(context),
          childAspectRatio: 0.70, // Make it wrap content effectively by adjusting ratio
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
        ),
        itemCount: vehicles.length,
        itemBuilder: (context, index) => _buildWatchlistCard(vehicles[index]),
      );
    }
    
    return listOrGrid;
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.favorite_border, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(color: navyBlue, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tap the heart icon on any vehicle to track it here.',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchlistCard(Map<String, dynamic> vehicle) {
    String status = (vehicle['status'] ?? 'live').toString().toLowerCase();
    final now = DateTime.now();
    final endTime = DateTime.tryParse(vehicle['endTime']?.toString() ?? '');
    final bool isPastEnd = endTime != null && (now.isAfter(endTime) || now.isAtSameMomentAs(endTime));
    bool isClosed = status == 'ended' || status == 'ended_no_bids' || status == 'sold' || status == 'bought' || vehicle['endProcessed'] == true || isPastEnd;

    // Current price logic
    int highestBid = 0;
    final allBids = LocalListingsStore().acceptedBids;
    var vehicleBids = allBids.where((b) => (b['vehicleId'] ?? b['listingId'])?.toString() == vehicle['id']?.toString()).toList();
    for (var b in vehicleBids) {
      var rawAmt = b['bidAmountNum'];
      int amt = rawAmt is int ? rawAmt : int.tryParse(rawAmt?.toString() ?? '') ?? 0;
      if (amt > highestBid) highestBid = amt;
    }
    
    String currentPriceDisplay;
    String priceLabel;
    if (isClosed) {
      final finalPrice = vehicle['finalPrice'] ?? highestBid;
      int finalAmt = finalPrice is int ? finalPrice : int.tryParse(finalPrice?.toString() ?? '') ?? 0;
      if (finalAmt > 0) {
        currentPriceDisplay = _formatPrice(finalAmt);
        priceLabel = status == 'sold' ? 'Sold Price' : 'Final Price';
      } else {
        var rawPrice = vehicle['price'] ?? vehicle['startPrice'];
        int priceAmt = rawPrice is int ? rawPrice : int.tryParse(rawPrice?.toString() ?? '') ?? 0;
        currentPriceDisplay = _formatPrice(priceAmt > 0 ? priceAmt : 0);
        priceLabel = 'Final Price';
      }
    } else if (highestBid > 0) {
      currentPriceDisplay = _formatPrice(highestBid);
      priceLabel = 'Current highest bid';
    } else {
      var rawStart = vehicle['startPrice'];
      int startAmt = rawStart is int ? rawStart : int.tryParse(rawStart?.toString() ?? '') ?? 0;
      if (startAmt == 0) {
        var rawPrice = vehicle['price'];
        startAmt = rawPrice is int ? rawPrice : int.tryParse(rawPrice?.toString() ?? '') ?? 1;
      }
      currentPriceDisplay = _formatPrice(startAmt > 0 ? startAmt : 1);
      priceLabel = 'Starting amount';
    }

    String tagLabel = 'Ended';
    Color tagColor = Colors.black.withValues(alpha: 0.7);
    if (status == 'sold') {
      tagLabel = 'Sold';
      tagColor = navyBlue.withValues(alpha: 0.9);
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: () => BuyerVehicleGalleryDialog.show(context, vehicle),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    child: ListingImage(
                      listing: vehicle,
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      excludeRc: true,
                    ),
                  ),
                ),
              ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: isClosed ? tagColor : Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(16)),
                    child: isClosed 
                        ? Text(tagLabel, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
                        : CountdownTimer(
                            endTime: vehicle['endTime'] != null ? DateTime.tryParse(vehicle['endTime'].toString()) ?? DateTime.now().add(const Duration(hours: 48)) : DateTime.now().add(const Duration(hours: 48)),
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: GestureDetector(
                    onTap: () {
                      WatchlistStore().toggleSave(vehicle['id']);
                    },
                    child: const CircleAvatar(
                      backgroundColor: Colors.white,
                      radius: 16,
                      child: Icon(Icons.favorite, color: Colors.red, size: 16),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(4)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on, color: Colors.white, size: 12),
                        const SizedBox(width: 4),
                        Text(vehicle['city'] ?? vehicle['location'] ?? 'Not provided', style: const TextStyle(color: Colors.white, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    vehicle['title'] ?? 'Not provided',
                    style: TextStyle(color: navyBlue, fontSize: 16, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${vehicle['kilometersDriven'] ?? 'Not provided'} km • ${vehicle['transmission'] ?? 'Not provided'} • ${vehicle['owner'] ?? 'Not provided'}',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          priceLabel,
                          style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(currentPriceDisplay, style: TextStyle(color: navyBlue, fontWeight: FontWeight.bold, fontSize: 16)),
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
