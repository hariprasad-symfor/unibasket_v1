// features/customer/screens/customer_dashboard.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/utils/helpers.dart';

import '../../shared/screens/location_screen.dart';
import '../../shared/screens/notifications_screen.dart';
import '../../shared/screens/payment_screen.dart';

import '../../customer/screens/find_vendors_screen.dart';
import '../../customer/screens/customer_orders_screen.dart';
import '../../customer/screens/customer_profile_screen.dart';
import '../../customer/screens/vendor_details_screen.dart';

import '../../../widgets/common/delivery_status_card.dart';
import '../../../widgets/common/vendor_card.dart';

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

  // Bottom nav index
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _listenUser();
  }

  @override
  void dispose() {
    _userSub?.cancel();
    super.dispose();
  }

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
      });
    });
  }

  // ----- Firestore helpers -----

  String get _todayKey => DateFormat('yyyy-MM-dd').format(DateTime.now());

  /// Stream today's orders for this customer. Works with either `deliveryDate` (string)
  /// OR `scheduledAt` (Timestamp) (we include both paths and merge locally).
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _todayOrdersStream() async* {
    if (_user == null) {
      yield <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      return;
    }

    final uid = _user!.uid;

    // Query path A: deliveryDate exact match (no index needed).
    final q1 = FirebaseFirestore.instance
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .where('deliveryDate', isEqualTo: _todayKey)
        .limit(50);

    // Query path B: scheduledAt within today (avoid orderBy to dodge composite index).
    final start = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final end = start.add(const Duration(days: 1));

    final q2 = FirebaseFirestore.instance
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .where('scheduledAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('scheduledAt', isLessThan: Timestamp.fromDate(end))
        .limit(50);

    // Combine both streams and merge unique docs by id
    await for (final combined in StreamZip([
      q1.snapshots().map((s) => s.docs),
      q2.snapshots().map((s) => s.docs),
    ])) {
      final Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> map = {};
      for (final d in combined.expand((x) => x)) {
        map[d.id] = d;
      }
      yield map.values.toList()
        ..sort((a, b) {
          final ca = a.data()['createdAt'];
          final cb = b.data()['createdAt'];
          final ta = ca is Timestamp ? ca.toDate() : DateTime.tryParse(ca?.toString() ?? '') ?? DateTime(2000);
          final tb = cb is Timestamp ? cb.toDate() : DateTime.tryParse(cb?.toString() ?? '') ?? DateTime(2000);
          return tb.compareTo(ta);
        });
    }
  }

  /// Recent vendors derived from recent orders (up to 10). We fetch vendor docs in one go.
  Future<List<Map<String, dynamic>>> _recentVendors() async {
    if (_user == null) return [];
    final uid = _user!.uid;

    final snap = await FirebaseFirestore.instance
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .limit(25)
        .get();

    final ids = <String>{};
    for (final d in snap.docs) {
      final v = (d.data()['vendorId'] ?? '').toString();
      if (v.isNotEmpty) ids.add(v);
      if (ids.length >= 10) break;
    }
    if (ids.isEmpty) return [];

    // Firestore 'in' supports up to 10 ids
    final vendorsSnap = await FirebaseFirestore.instance
        .collection('vendors')
        .where(FieldPath.documentId, whereIn: ids.toList())
        .get();

    return vendorsSnap.docs.map((d) => {'id': d.id, ...((d.data() as Map<String, dynamic>) )}).toList();
  }

  // ----- UI -----

  @override
  Widget build(BuildContext context) {
    // Scaffold switches body by tab, but we keep FAB and Drawer.
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Milkman'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {
              // If using GoRouter:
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
          // Quick: find vendors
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
        // Make labels black for both states
        selectedItemColor: Colors.black,
        unselectedItemColor: Colors.black,
        showUnselectedLabels: true,
        selectedLabelStyle: const TextStyle(color: Colors.black),
        unselectedLabelStyle: const TextStyle(color: Colors.black),
        // Per-icon animation via icon/activeIcon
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
              leading: const Icon(Icons.payment_outlined),
              title: const Text('Payments'),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PaymentScreen(amount: 0, subscriptionId: '')),
                );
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Today
          Text(
            "Today's Deliveries",
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
            stream: _todayOrdersStream(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: CircularProgressIndicator(),
                ));
              }
              final orders = snap.data ?? [];
              if (orders.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: const Text('No deliveries scheduled for today.'),
                );
              }

              return Column(
                children: orders.map((doc) {
                  final o = doc.data();
                  final vendorName = (o['vendorName'] ?? '').toString();
                  final productName = (o['productName'] ?? 'Product').toString();
                  final qty = '${o['quantity'] ?? ''} ${o['unit'] ?? ''}'.trim();
                  final timeSlot = (o['timeSlot'] ?? '').toString();
                  final status = (o['status'] ?? 'scheduled').toString();
                  String? deliveredAt;
                  final del = o['deliveredAt'];
                  if (del != null) {
                    final dt = del is Timestamp ? del.toDate() : DateTime.tryParse(del.toString());
                    if (dt != null) deliveredAt = DateFormat.jm().format(dt);
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DeliveryStatusCard(
                      vendorName: vendorName.isEmpty ? 'Vendor' : vendorName,
                      productName: productName,
                      quantity: qty,
                      timeSlot: timeSlot.isEmpty ? '—' : timeSlot,
                      status: status,
                      deliveredAt: deliveredAt,
                    ),
                  );
                }).toList(),
              );
            },
          ),

          const SizedBox(height: 28),

          // My Vendors
          Text(
            'My Vendors',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _recentVendors(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: CircularProgressIndicator(),
                ));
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
                children: vendors.map((v) {
                  final vendorId = v['id'] as String;
                  final name = (v['shopName'] ?? v['businessName'] ?? 'Vendor').toString();
                  final type = (v['businessType'] ?? '').toString();

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: VendorCard(
                      vendorName: name,
                      businessType: type,
                      rating: 0, // (optional: attach later)
                      distance: '—',
                      isSubscribed: true,
                      onTap: () {
                        // open vendor details
                        try {
                          context.push('${AppRoutes.customerDashboard}/vendor-details/$vendorId');
                        } catch (_) {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => VendorDetailsScreen(vendorId: vendorId)),
                          );
                        }
                      },
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _safeSignOut(BuildContext context) async {
    await FirebaseService.signOut();
    if (!mounted) return;
    // Prefer GoRouter
    try {
      context.go(AppRoutes.splash);
      return;
    } catch (_) {
      // Fallback to imperative navigation
      Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.splash, (route) => false);
    }
  }
}

/// Utility to zip multiple streams without a dependency.
/// Minimal version for 2 streams used above.
class StreamZip<T> extends Stream<List<T>> {
  final List<Stream<T>> _streams;
  StreamZip(this._streams);

  @override
  StreamSubscription<List<T>> listen(void Function(List<T>)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    final values = List<T?>.filled(_streams.length, null, growable: false);
    final hasValue = List<bool>.filled(_streams.length, false, growable: false);
    bool done = false;

    late final List<StreamSubscription<T>> subs;

    void tryEmit() {
      if (done) return;
      if (hasValue.every((v) => v)) {
        onData?.call(values.cast<T>());
      }
    }

    subs = List.generate(_streams.length, (i) {
      return _streams[i].listen((event) {
        values[i] = event;
        hasValue[i] = true;
        tryEmit();
      }, onError: onError, onDone: () {
        if (!done) {
          done = true;
          onDone?.call();
          for (final s in subs) {
            s.cancel();
          }
        }
      }, cancelOnError: cancelOnError);
    });

    return StreamSubscriptionList<T>(subs);
  }
}

class StreamSubscriptionList<T> implements StreamSubscription<List<T>> {
  final List<StreamSubscription> _subs;
  StreamSubscriptionList(this._subs);

  @override
  Future<void> cancel() async {
    for (final s in _subs) {
      await s.cancel();
    }
  }

  // Unused members for our simple case:
  @override void onData(void Function(List<T> data)? handleData) {}
  @override void onDone(void Function()? handleDone) {}
  @override void onError(Function? handleError) {}
  @override void pause([Future<void>? resumeSignal]) { for (final s in _subs) { s.pause(resumeSignal); } }
  @override void resume() { for (final s in _subs) { s.resume(); } }
  @override Future<E> asFuture<E>([E? futureValue]) => Future.value(futureValue);

  @override
  // TODO: implement isPaused
  bool get isPaused => throw UnimplementedError();
}