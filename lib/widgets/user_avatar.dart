import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../utils/blob_storage.dart';
import '../utils/profile_storage_helper.dart';

class AvatarSyncNotifier extends ValueNotifier<String?> {
  AvatarSyncNotifier() : super(null);

  void refreshPhone(String? phone) {
    value = phone;
    notifyListeners();
  }
}

class UserAvatar extends StatelessWidget {
  final String? phone;
  final String? name;
  final double size;

  const UserAvatar(
    this.phone,
    this.name, {
    super.key,
    this.size = 40.0,
  });

  // In-memory static cache keyed by normalized phone number
  static final Map<String, Uint8List?> _cache = {};

  // Version counter per phone to force FutureBuilder & Image.memory rebuilds
  static final Map<String, int> _phoneVersions = {};

  // Global ValueNotifier/ChangeNotifier to trigger immediate rebuilds across visible avatars
  static final AvatarSyncNotifier syncNotifier = AvatarSyncNotifier();

  /// Clears cache entry for [phone], increments version counter, and notifies visible avatars
  static void refresh(String? phone) {
    if (phone != null && phone.trim().isNotEmpty) {
      final normalized = ProfileStorageHelper.normalizePhone(phone);
      _cache.remove(normalized);
      _cache.remove(phone.trim());
      _phoneVersions[normalized] = (_phoneVersions[normalized] ?? 0) + 1;
      _phoneVersions[phone.trim()] = (_phoneVersions[phone.trim()] ?? 0) + 1;
      syncNotifier.refreshPhone(normalized);
    } else {
      _cache.clear();
      syncNotifier.refreshPhone('*');
    }
  }

  static Future<Uint8List?> _fetchAvatar(String key, String? rawPhone) async {
    if (_cache.containsKey(key)) {
      return _cache[key];
    }
    try {
      final blob = BlobStorage();
      Uint8List? bytes = await blob.get('$key/avatar');
      if (bytes == null && rawPhone != null && rawPhone.trim().isNotEmpty && rawPhone.trim() != key) {
        bytes = await blob.get('${rawPhone.trim()}/avatar');
      }
      _cache[key] = bytes;
      return bytes;
    } catch (_) {
      _cache[key] = null;
      return null;
    }
  }

  String _getNormalizedKey() {
    final rawPhone = phone ?? '';
    if (rawPhone.trim().isEmpty) return '';
    return ProfileStorageHelper.normalizePhone(rawPhone);
  }

  String _getInitial() {
    final n = name?.trim() ?? '';
    if (n.isNotEmpty) {
      if (n == 'AD') return 'AD';
      return n[0].toUpperCase();
    }
    final p = phone?.trim() ?? '';
    if (p.isNotEmpty) {
      return p[0].toUpperCase();
    }
    return 'U';
  }

  Widget _buildFallbackCircle(String initial) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xFF001128), // Navy background
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: Colors.white, // White text
            fontWeight: FontWeight.bold,
            fontSize: size * 0.42,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: UserAvatar.syncNotifier,
      builder: (context, _) {
        final key = _getNormalizedKey();
        final initial = _getInitial();

        if (key.isEmpty) {
          return _buildFallbackCircle(initial);
        }

        final version = UserAvatar._phoneVersions[key] ?? 0;

        return FutureBuilder<Uint8List?>(
          key: ValueKey('${key}_v$version'),
          future: UserAvatar._fetchAvatar(key, phone),
          builder: (context, snapshot) {
            final bytes = snapshot.data ?? UserAvatar._cache[key];
            if (bytes != null && bytes.isNotEmpty) {
              return ClipOval(
                child: Image.memory(
                  bytes,
                  key: ValueKey('img_${key}_v$version'),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => _buildFallbackCircle(initial),
                ),
              );
            }
            return _buildFallbackCircle(initial);
          },
        );
      },
    );
  }
}
