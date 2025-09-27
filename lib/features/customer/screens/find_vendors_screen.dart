// lib/features/customer/screens/find_vendors_screen.dart
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../widgets/common/vendor_card.dart';
import '../../../models/vendor_model.dart';

class FindVendorsScreen extends StatefulWidget {
  const FindVendorsScreen({super.key});

  @override
  State<FindVendorsScreen> createState() => _FindVendorsScreenState();
}

class _FindVendorsScreenState extends State<FindVendorsScreen> {
  final TextEditingController _searchController = TextEditingController();

  final List<String> _categories = ['all', 'dairy', 'grocery', 'water-cans'];
  String _selectedCategory = 'all';

  final List<VendorModel> _vendors = [];
  final Map<String, Map<String, double>> _userLocationCache = {}; // userId -> {lat,lng}

  Timer? _debounce;
  Position? _currentPosition;
  bool _isGettingLocation = false;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _refresh(); // initial load
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _vendors.clear();
      _error = null;
      _isLoading = true;
    });

    try {
      await _maybeGetLocation();
      await _loadVendorsAndAttachDistance();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _maybeGetLocation() async {
    setState(() => _isGettingLocation = true);
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _currentPosition = null; // distance will show as —
        return;
      }
      _currentPosition = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.best);
    } catch (_) {
      _currentPosition = null;
    } finally {
      if (mounted) setState(() => _isGettingLocation = false);
    }
  }

  Future<void> _loadVendorsAndAttachDistance() async {
    // Basic query (NO orderBy to avoid composite index requirement)
    Query q = FirebaseFirestore.instance.collection('vendors').where('isActive', isEqualTo: true);
    if (_selectedCategory != 'all') {
      q = q.where('businessType', isEqualTo: _selectedCategory);
    }

    final snap = await q.get();
    final docs = snap.docs;

    // Parse vendors
    final List<VendorModel> loaded = docs.map((d) => VendorModel.fromDocument(d)).toList();

    if (_currentPosition == null) {
      setState(() => _vendors.addAll(loaded));
      return;
    }

    // For each vendor, fetch user address lat/lng from users/{userId}
    final futures = loaded.map((v) async {
      final coords = await _getUserLatLng(v.userId);
      double? dist;
      if (coords != null) {
        dist = _haversineKm(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          coords['lat']!,
          coords['lng']!,
        );
      }
      return v.copyWith(distance: dist);
    });

    final withDistance = await Future.wait(futures);

    // sort by distance (nulls last)
    withDistance.sort((a, b) {
      if (a.distance == null && b.distance == null) return 0;
      if (a.distance == null) return 1;
      if (b.distance == null) return -1;
      return a.distance!.compareTo(b.distance!);
    });

    setState(() => _vendors.addAll(withDistance));
  }

  Future<Map<String, double>?> _getUserLatLng(String userId) async {
    if (userId.isEmpty) return null;
    if (_userLocationCache.containsKey(userId)) return _userLocationCache[userId];

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
      final data = (doc.data() ?? {});
      Map addr = {};
      // Common shapes: address: { latitude, longitude } or { lat, lng }
      if (data['address'] is Map) addr = data['address'] as Map;

      double? lat = _tryDouble(addr['latitude'] ?? addr['lat']);
      double? lng = _tryDouble(addr['longitude'] ?? addr['lng']);

      if (lat != null && lng != null) {
        final result = {'lat': lat, 'lng': lng};
        _userLocationCache[userId] = result;
        return result;
      }
    } catch (_) {
      // ignore and return null


    }
    return null;
  }

  double? _tryDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) * math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) * math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  double _deg2rad(double d) => d * (math.pi / 180);

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() {});
    });
  }

  List<VendorModel> get _filteredVendors {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return List<VendorModel>.from(_vendors);
    return _vendors.where((v) {
      return v.shopName.toLowerCase().contains(q) ||
          v.businessType.toLowerCase().contains(q) ||
          v.email.toLowerCase().contains(q);
    }).toList();
  }

  void _onChangeCategory(String category) async {
    if (_selectedCategory == category) return;
    setState(() {
      _selectedCategory = category;
    });
    await _refresh();
  }

  void _navigateToVendorDetails(VendorModel vendor) {
    // Using go_router path with vendorId
     context.push('/customer-dashboard/vendor-details/${vendor.id}');
    // If you're not using nested route, just:
    // Navigator.of(context).push(
    //   MaterialPageRoute(
    //     builder: (_) => VendorDetailsScreenShim(vendorId: vendor.id), // temporary shim if needed
    //   ),
    // );
  }

  @override
  Widget build(BuildContext context) {
    final results = _filteredVendors;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Find Vendors'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
            tooltip: 'Refresh',
          )
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: AppColors.surface,
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search vendors...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    )
                        : null,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final isSelected = _selectedCategory == category;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(category.toUpperCase()),
                          selected: isSelected,
                          onSelected: (_) => _onChangeCategory(category),
                          selectedColor: AppColors.primary.withOpacity(0.2),
                          checkmarkColor: AppColors.primary,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          Expanded(child: _buildContent(results)),
        ],
      ),
    );
  }

  Widget _buildContent(List<VendorModel> results) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Error: $_error', style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _refresh, child: const Text('Retry')),
          ],
        ),
      );
    }

    if (_isLoading || _isGettingLocation) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_vendors.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No vendors found', style: TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 12),
            ElevatedButton.icon(icon: const Icon(Icons.refresh), label: const Text('Refresh'), onPressed: _refresh),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemBuilder: (context, index) {
          final v = results[index];
          return VendorCard(
            vendorName: v.shopName,
            businessType: v.businessType,
            // No rating in VendorModel → pass 0.0 (or add rating later)
            rating: 0.0,
            distance: v.distance != null ? '${v.distance!.toStringAsFixed(1)} km' : '—',
            isSubscribed: false,
            onTap: () => _navigateToVendorDetails(v),
          );
        },
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemCount: results.length,
      ),
    );
  }
}

/// Temporary shim screen so this file compiles even if you didn’t wire go_router here.
/// Replace with your real VendorDetailsScreen import/usage.
class VendorDetailsScreenShim extends StatelessWidget {
  final String vendorId;
  const VendorDetailsScreenShim({super.key, required this.vendorId});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vendor Details')),
      body: Center(child: Text('Vendor ID: $vendorId')),
    );
  }
}