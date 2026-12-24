import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/blob_storage.dart';

class BuyerGalleryPhoto {
  final String label;
  final Uint8List? bytes;

  const BuyerGalleryPhoto({
    required this.label,
    required this.bytes,
  });
}

class BuyerVehicleGalleryDialog extends StatefulWidget {
  final Map<String, dynamic> vehicle;

  const BuyerVehicleGalleryDialog({super.key, required this.vehicle});

  static const List<String> buyerPhotoLabels = [
    'Front View',
    'Rear View',
    'Left / Right View',
    'Interior & Dashboard',
    'Engine & Tyres',
  ];

  static bool isRcCategory(String? categoryOrType) {
    if (categoryOrType == null) return false;
    final lower = categoryOrType.toLowerCase().trim();
    return lower == 'rc' ||
        lower.startsWith('rc ') ||
        lower.startsWith('rc_') ||
        lower.startsWith('rc/') ||
        lower.contains('rc doc') ||
        lower.contains('rc insurance') ||
        lower.contains('rc / insurance') ||
        lower.contains('rcbook');
  }

  static Future<void> show(BuildContext context, Map<String, dynamic> vehicle) {
    return showDialog(
      context: context,
      builder: (ctx) => BuyerVehicleGalleryDialog(vehicle: vehicle),
    );
  }

  @override
  State<BuyerVehicleGalleryDialog> createState() => _BuyerVehicleGalleryDialogState();
}

class _BuyerVehicleGalleryDialogState extends State<BuyerVehicleGalleryDialog> {
  late final PageController _pageController;
  int _currentIndex = 0;
  bool _isLoading = true;
  List<BuyerGalleryPhoto> _photos = const [];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _loadBuyerSafePhotos();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadBuyerSafePhotos() async {
    final String id = widget.vehicle['id']?.toString() ?? '';
    final String phone = widget.vehicle['sellerPhone']?.toString() ??
        widget.vehicle['dealerPhone']?.toString() ??
        'unknown_phone';
    final baseKey = '$phone/$id';
    final blob = BlobStorage();

    final rawCategories = widget.vehicle['photoCategories'];
    final rawPhotos = widget.vehicle['photos'];
    final List<BuyerGalleryPhoto> loaded = [];

    for (int i = 0; i < BuyerVehicleGalleryDialog.buyerPhotoLabels.length; i++) {
      final categoryLabel = (rawCategories is List && i < rawCategories.length)
          ? rawCategories[i]?.toString()
          : BuyerVehicleGalleryDialog.buyerPhotoLabels[i];

      if (BuyerVehicleGalleryDialog.isRcCategory(categoryLabel)) {
        continue;
      }

      Uint8List? bytes = await blob.get('$baseKey/photo_$i');
      if (bytes == null && rawPhotos is List && i < rawPhotos.length) {
        final candidate = rawPhotos[i];
        if (candidate is Uint8List) {
          bytes = candidate;
        } else if (candidate is List<int>) {
          bytes = Uint8List.fromList(candidate);
        } else if (candidate is Map) {
          final docType = candidate['category']?.toString() ??
              candidate['type']?.toString() ??
              candidate['label']?.toString();
          if (BuyerVehicleGalleryDialog.isRcCategory(docType)) {
            continue;
          }
          final mapBytes = candidate['bytes'];
          if (mapBytes is Uint8List) {
            bytes = mapBytes;
          }
        }
      }

      loaded.add(BuyerGalleryPhoto(
        label: BuyerVehicleGalleryDialog.buyerPhotoLabels[i],
        bytes: bytes,
      ));
    }

    if (mounted) {
      setState(() {
        _photos = loaded;
        _isLoading = false;
      });
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _photos.length) return;
    setState(() => _currentIndex = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isMobile = screen.width < 600;
    final title = widget.vehicle['title']?.toString() ?? 'Vehicle Gallery';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 32,
        vertical: 20,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: isMobile ? screen.width * 0.94 : 680,
          maxHeight: isMobile ? screen.height * 0.78 : 620,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _photos.isNotEmpty
                              ? 'Photo ${_currentIndex + 1} of ${_photos.length}: ${_photos[_currentIndex].label}'
                              : 'Vehicle Photos',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.secondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.primary),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Main Preview Area (swipeable on mobile, arrow buttons on desktop)
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.secondaryContainer),
                    )
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        PageView.builder(
                          controller: _pageController,
                          itemCount: _photos.length,
                          onPageChanged: (index) {
                            setState(() => _currentIndex = index);
                          },
                          itemBuilder: (context, index) {
                            final photo = _photos[index];
                            if (photo.bytes == null || photo.bytes!.isEmpty) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24.0),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.image_not_supported_outlined,
                                        size: 48,
                                        color: Colors.grey.shade400,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Image unavailable for ${photo.label}',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            return InteractiveViewer(
                              minScale: 0.8,
                              maxScale: 4.0,
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(12.0),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.memory(
                                      photo.bytes!,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (!isMobile && _currentIndex > 0)
                          Positioned(
                            left: 10,
                            child: CircleAvatar(
                              backgroundColor: Colors.black.withValues(alpha: 0.55),
                              radius: 18,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.chevron_left, color: Colors.white, size: 22),
                                onPressed: () => _goToPage(_currentIndex - 1),
                              ),
                            ),
                          ),
                        if (!isMobile && _currentIndex < _photos.length - 1)
                          Positioned(
                            right: 10,
                            child: CircleAvatar(
                              backgroundColor: Colors.black.withValues(alpha: 0.55),
                              radius: 18,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.chevron_right, color: Colors.white, size: 22),
                                onPressed: () => _goToPage(_currentIndex + 1),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),

            // Thumbnails Strip
            if (!_isLoading && _photos.isNotEmpty)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                child: Container(
                  height: 82,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF8F9FA),
                    border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                  ),
                  child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final photo = _photos[index];
                    final isSelected = index == _currentIndex;
                    return GestureDetector(
                      onTap: () => _goToPage(index),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Container(
                          width: 64,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.secondaryContainer
                                  : Colors.grey.shade300,
                              width: isSelected ? 2.2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: photo.bytes != null && photo.bytes!.isNotEmpty
                              ? Image.memory(
                                  photo.bytes!,
                                  fit: BoxFit.cover,
                                )
                              : Center(
                                  child: Icon(
                                    Icons.image_not_supported_outlined,
                                    size: 18,
                                    color: Colors.grey.shade400,
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
