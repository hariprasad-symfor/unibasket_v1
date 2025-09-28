// lib/features/customer/screens/customer_dashboard.dart
import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';

import '../../shared/screens/location_screen.dart';
import '../../shared/screens/notifications_screen.dart';
import '../../customer/screens/find_vendors_screen.dart';
import '../../customer/screens/customer_orders_screen.dart';
import '../../customer/screens/customer_profile_screen.dart';
import '../../customer/screens/vendor_details_screen.dart';
import 'order_details_screen.dart';
import '../../../widgets/common/delivery_status_card.dart';

class CustomerDashboard extends StatefulWidget {
  const CustomerDashboard({super.key});

  @override
  State<CustomerDashboard> createState() => _CustomerDashboardState();
}

class _CustomerDashboardState extends State<CustomerDashboard> {
  final _auth = FirebaseAuth.instance;
  User? get _user => _auth.currentUser;

  // Drawer live user info
  StreamSubscription<DocumentSnapshot>? _userSub;
  String _displayName = '';
  String _phone = '';
  String _addressLine = '';
  String _area = '';
  double? _userLat, _userLng;

  // Bottom nav index
  int _tab = 0;

  // ---- Date strip state (±30 days, center today only once) ----
  final _dateCtrl = ScrollController();
  DateTime _selectedDate = DateTime.now();
  late List<DateTime> _dateWindow;
  static const double _dateItemWidth = 72;
  static const double _dateItemSpacing = 12;
  bool _didInitialCenter = false;

  @override
  void initState() {
    super.initState();
    _listenUser();
    _dateWindow = _buildDateWindow(DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerDateInitially());
  }

  @override
  void dispose() {
    _userSub?.cancel();
    _dateCtrl.dispose();
    super.dispose();
  }

  // ---- UI helpers ----
  Widget _navIcon(IconData icon, bool selected) {
    return AnimatedScale(
      scale: selected ? 1.18 : 1.0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: AnimatedOpacity(
        opacity: selected ? 1.0 : 0.75,
        duration: const Duration(milliseconds: 180),
        child: Icon(icon),
      ),
    );
  }

  void _listenUser() {
    final uid = _user?.uid;
    if (uid == null) return;
    _userSub = FirebaseFirestore.instance.collection('users').doc(uid).snapshots().listen((snap) {
      final data = (snap.data() ?? {}) as Map<String, dynamic>;
      setState(() {
        _displayName = (data['name'] ?? '').toString();
        _phone = (data['phone'] ?? '').toString();
        final addr = (data['address'] ?? {}) as Map?;
        _addressLine = (addr?['addressLine'] ?? '').toString();
        _area = (addr?['area'] ?? '').toString();
        final la = addr?['latitude'];
        final lo = addr?['longitude'];
        _userLat = la is num ? la.toDouble() : null;
        _userLng = lo is num ? lo.toDouble() : null;
      });
    });
  }

  // ----- Date window helpers -----
  List<DateTime> _buildDateWindow(DateTime center) {
    final base = DateTime(center.year, center.month, center.day);
    return List.generate(61, (i) => base.add(Duration(days: i - 30)));
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dateKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  void _centerDateInitially() {
    if (_didInitialCenter || !_dateCtrl.hasClients) return;
    _didInitialCenter = true;
    final idx = _dateWindow.indexWhere((d) => _isSameDay(d, _selectedDate));
    if (idx < 0) return;

    final screenW = MediaQuery.of(context).size.width;
    final totalItemW = _dateItemWidth + _dateItemSpacing;
    final targetCenterOffset = idx * totalItemW + (_dateItemWidth / 2);
    final viewportCenter = screenW / 2;
    final maxScroll = math.max(0.0, _dateWindow.length * totalItemW - screenW);
    final offset = (targetCenterOffset - viewportCenter).clamp(0.0, maxScroll);

    _dateCtrl.jumpTo(offset);
  }

  void _onSelectDate(DateTime d) {
    setState(() => _selectedDate = d);
    // Do NOT re-center on taps
  }

  // ----- Firestore helpers -----

  // KEEPING THIS METHOD AS-IS (with dedupe + cancelled filtered out)
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _ordersForDateStream(DateTime date) {
    if (_user == null) {
      return Stream.value(<QueryDocumentSnapshot<Map<String, dynamic>>>[]);
    }

    final uid = _user!.uid;
    final key = _dateKey(date);

    final q = FirebaseFirestore.instance
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .where('deliveryDate', isEqualTo: key)
        .limit(200);

    DateTime _createdAtOf(QueryDocumentSnapshot<Map<String, dynamic>> d) {
      final ca = d.data()['createdAt'];
      if (ca is Timestamp) return ca.toDate();
      return DateTime.tryParse('${ca ?? ''}') ?? DateTime(2000);
    }

    return q.snapshots().map((snap) {
      final byKey = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};

      for (final d in snap.docs) {
        final m = d.data();

        // final status = (m['status'] ?? 'scheduled').toString().toLowerCase();
        // // if (status == 'cancelled') continue;

        final subId = (m['subscriptionId'] ?? '').toString();
        final deliveryDate = (m['deliveryDate'] ?? '').toString();

        final k = (subId.isNotEmpty && deliveryDate.isNotEmpty)
            ? '$subId|$deliveryDate'
            : d.id;

        final existing = byKey[k];
        if (existing == null) {
          byKey[k] = d;
        } else {
          if (_createdAtOf(d).isAfter(_createdAtOf(existing))) {
            byKey[k] = d;
          }
        }
      }

      final list = byKey.values.toList()
        ..sort((a, b) => _createdAtOf(b).compareTo(_createdAtOf(a))); // newest first

      return list;
    });
  }

  /// Recent vendors from recent orders; include distance & phone by fetching vendor owner user doc.
  Future<List<_VendorListItem>> _recentVendors() async {
    if (_user == null) return [];
    final uid = _user!.uid;

    final ordersSnap = await FirebaseFirestore.instance
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .limit(25)
        .get();

    final vendorIds = <String>{};
    for (final d in ordersSnap.docs) {
      final v = (d.data()['vendorId'] ?? '').toString();
      if (v.isNotEmpty) vendorIds.add(v);
      if (vendorIds.length >= 10) break;
    }
    if (vendorIds.isEmpty) return [];

    final vendorsSnap = await FirebaseFirestore.instance
        .collection('vendors')
        .where(FieldPath.documentId, whereIn: vendorIds.toList())
        .get();

    final items = <_VendorListItem>[];
    for (final vDoc in vendorsSnap.docs) {
      final v = vDoc.data() as Map<String, dynamic>;
      final vendorId = vDoc.id;
      final rawType = (v['businessType'] ?? '').toString();
      final type = rawType.isEmpty ? '' : '${rawType[0].toUpperCase()}${rawType.substring(1).toLowerCase()}';
      final name = (v['shopName'] ?? v['businessName'] ?? 'Vendor').toString();
      final phone = (v['phone'] ?? '').toString();
      final userId = (v['userId'] ?? '').toString();

      double? vLat, vLng;
      String phoneResolved = phone;

      if (userId.isNotEmpty) {
        final ownerDoc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
        final ownerData = ownerDoc.data() ?? {};
        final addr = ownerData['address'] as Map<String, dynamic>?;
        if (addr != null) {
          final la = addr['latitude'];
          final lo = addr['longitude'];
          if (la is num) vLat = la.toDouble();
          if (lo is num) vLng = lo.toDouble();
        }
        if (phoneResolved.isEmpty) {
          phoneResolved = (ownerData['phone'] ?? '').toString();
        }
      }

      final distanceKm = (_userLat != null && _userLng != null && vLat != null && vLng != null)
          ? _distanceKm(_userLat!, _userLng!, vLat!, vLng!)
          : null;

      final rating = (v['rating'] is num) ? (v['rating'] as num).toDouble() : 0.0;

      items.add(_VendorListItem(
        id: vendorId,
        name: name,
        type: type,
        phone: phoneResolved,
        distanceKm: distanceKm,
        rating: rating > 0 ? rating : null,
      ));
    }

    return items;
  }

  double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) * math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) * math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  double _deg2rad(double deg) => deg * (math.pi / 180.0);

  // ----- UI -----

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Milkman'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {
              try {
                context.push(AppRoutes.notifications);
              } catch (_) {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
              }
            },
          ),
        ],
      ),
      drawer: _buildDrawer(context),
      body: IndexedStack(
        index: _tab,
        children: [
          _buildHomeTab(),
          const FindVendorsScreen(),
          const CustomerOrdersScreen(),
          const CustomerProfileScreen(),
        ],
      ),
      floatingActionButton: (_tab == 0)
          ? FloatingActionButton(
        onPressed: () {
          try {
            context.push('${AppRoutes.customerDashboard}/find-vendors');
          } catch (_) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FindVendorsScreen()));
          }
        },
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.search),
      )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        elevation: 8,
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        selectedItemColor: Colors.black,
        unselectedItemColor: Colors.black,
        showUnselectedLabels: true,
        selectedLabelStyle: const TextStyle(color: Colors.black),
        unselectedLabelStyle: const TextStyle(color: Colors.black),
        items: [
          BottomNavigationBarItem(
            icon: _navIcon(Icons.home_outlined, _tab == 0),
            activeIcon: _navIcon(Icons.home, true),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: _navIcon(Icons.storefront_outlined, _tab == 1),
            activeIcon: _navIcon(Icons.storefront, true),
            label: 'Vendors',
          ),
          BottomNavigationBarItem(
            icon: _navIcon(Icons.receipt_long_outlined, _tab == 2),
            activeIcon: _navIcon(Icons.receipt_long, true),
            label: 'Orders',
          ),
          BottomNavigationBarItem(
            icon: _navIcon(Icons.person_outline, _tab == 3),
            activeIcon: _navIcon(Icons.person, true),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Drawer _buildDrawer(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            UserAccountsDrawerHeader(
              accountName: Text(_displayName.isEmpty ? 'Customer' : _displayName),
              accountEmail: Text(_phone.isEmpty ? '--' : _phone),
              currentAccountPicture: const CircleAvatar(child: Icon(Icons.person)),
            ),
            if (_addressLine.isNotEmpty || _area.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: Text(_addressLine.isNotEmpty ? _addressLine : _area),
                subtitle: _area.isNotEmpty ? Text(_area) : null,
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocationScreen()));
                },
              ),
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Find Vendors'),
              onTap: () {
                Navigator.pop(context);
                setState(() => _tab = 1);
              },
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('My Orders'),
              onTap: () {
                Navigator.pop(context);
                setState(() => _tab = 2);
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profile'),
              onTap: () {
                Navigator.pop(context);
                setState(() => _tab = 3);
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.redAccent),
              title: const Text('Sign out', style: TextStyle(color: Colors.redAccent)),
              onTap: () async {
                Navigator.pop(context);
                await _safeSignOut(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    final isToday = _isSameDay(_selectedDate, DateTime.now());
    final otherFmt = DateFormat('MMM d, E'); // Sep 29, Mon
    final headerText = isToday ? 'Deliveries Today' : 'Deliveries - ${otherFmt.format(_selectedDate)}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _dateStrip(),
          const SizedBox(height: 8),

          Text(
            headerText,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          // Deliveries for selected date
          StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
            stream: _ordersForDateStream(_selectedDate),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final orders = snap.data ?? [];
              if (orders.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: const Text('No deliveries scheduled for this date.'),
                );
              }

              return Column(
                children: orders.map((doc) {
                  final o = doc.data();
                  final vendorName = (o['vendorName'] ?? '').toString();
                  final productName = (o['productName'] ?? 'Product').toString();
                  final qty = '${o['quantity'] ?? ''} ${o['unit'] ?? ''}'.trim();
                  final timeSlot = (o['timeSlot'] ?? '').toString();
                  final status = (o['status'] ?? 'scheduled').toString().toLowerCase();
                  String? deliveredAt;
                  final del = o['deliveredAt'];
                  if (del != null) {
                    final dt = del is Timestamp ? del.toDate() : DateTime.tryParse(del.toString());
                    if (dt != null) deliveredAt = DateFormat.jm().format(dt);
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => OrderDetailsScreen(orderId: doc.id)),
                        );
                      },
                      child: DeliveryStatusCard(
                        vendorName: vendorName.isEmpty ? 'Vendor' : vendorName,
                        productName: productName,
                        quantity: qty,
                        timeSlot: timeSlot.isEmpty ? '—' : timeSlot,
                        status: (o['status'] ?? 'scheduled').toString().toLowerCase(),
                        deliveredAt: deliveredAt,
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),

          const SizedBox(height: 28),

          // ---- My Vendors ----
          Text(
            'My Vendors',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<_VendorListItem>>(
            future: _recentVendors(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final vendors = snap.data ?? [];
              if (vendors.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('No vendors yet.'),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: () => setState(() => _tab = 1),
                        icon: const Icon(Icons.search),
                        label: const Text('Find vendors'),
                      ),
                    ],
                  ),
                );
              }

              return Column(
                children: vendors.map((v) => _vendorTile(context, v)).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _dateStrip() {
    final dayFmt = DateFormat.E();    // Mon
    final numFmt = DateFormat.d();    // 7
    final monFmt = DateFormat.MMM();  // JAN

    return SizedBox(
      height: 130,
      child: ListView.separated(
        controller: _dateCtrl,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        itemCount: _dateWindow.length,
        separatorBuilder: (_, __) => const SizedBox(width: _dateItemSpacing),
        itemBuilder: (context, i) {
          final dt = _dateWindow[i];
          final selected = _isSameDay(dt, _selectedDate);
          return GestureDetector(
            onTap: () => _onSelectDate(dt),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: _dateItemWidth,
              decoration: BoxDecoration(
                color: selected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                boxShadow: selected
                    ? [const BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 4))]
                    : null,
              ),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    dayFmt.format(dt),
                    style: TextStyle(fontSize: 12, color: selected ? AppColors.primary : Colors.black54),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary.withOpacity(0.08) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      numFmt.format(dt),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: selected ? AppColors.primary : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(monFmt.format(dt).toUpperCase(), style: const TextStyle(fontSize: 11, color: Colors.black38)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _vendorTile(BuildContext context, _VendorListItem v) {
    final distanceText = (v.distanceKm != null)
        ? '${v.distanceKm!.toStringAsFixed(v.distanceKm! < 10 ? 1 : 0)} km'
        : '—';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () {
          try {
            context.push('${AppRoutes.customerDashboard}/vendor-details/${v.id}');
          } catch (_) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => VendorDetailsScreen(vendorId: v.id)));
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                height: 52,
                width: 52,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.storefront, color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (v.type.isNotEmpty)
                          Text(v.type, style: const TextStyle(color: Colors.black54)),
                        if (v.type.isNotEmpty) const SizedBox(width: 8),
                        if (v.rating != null) ...[
                          const Icon(Icons.star, size: 16, color: Colors.amber),
                          const SizedBox(width: 2),
                          Text(v.rating!.toStringAsFixed(1), style: const TextStyle(color: Colors.black54)),
                          const SizedBox(width: 8),
                        ],
                        const Icon(Icons.place, size: 14, color: Colors.black45),
                        const SizedBox(width: 2),
                        Text(distanceText, style: const TextStyle(color: Colors.black54)),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Call vendor',
                icon: const Icon(Icons.phone),
                onPressed: (v.phone.isEmpty) ? null : () => _callPhone(v.phone),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _callPhone(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to open dialer')));
    }
  }

  Future<void> _safeSignOut(BuildContext context) async {
    await FirebaseService.signOut();
    if (!mounted) return;
    try {
      context.go(AppRoutes.splash);
      return;
    } catch (_) {
      Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.splash, (route) => false);
    }
  }
}

/// Small struct for vendors list
class _VendorListItem {
  final String id;
  final String name;
  final String type;
  final String phone;
  final double? distanceKm;
  final double? rating;

  _VendorListItem({
    required this.id,
    required this.name,
    required this.type,
    required this.phone,
    required this.distanceKm,
    required this.rating,
  });
}