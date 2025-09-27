// lib/features/vendor/screens/vendor_dashboard.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';
import '../../auth/screens/splash_screen.dart';
import '../../vendor/screens/add_product_screen.dart';
import '../../shared/screens/location_screen.dart';
import 'buyers_screen.dart';

class VendorDashboard extends StatefulWidget {
  const VendorDashboard({super.key});

  @override
  State<VendorDashboard> createState() => _VendorDashboardState();
}

class _VendorDashboardState extends State<VendorDashboard> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _dateScroll = ScrollController();

  String? _vendorId;
  String? _shopName;
  String? _shopDescOrType;
  String? _outsideImageUrl;

  StreamSubscription<DocumentSnapshot>? _vendorSub;

  DateTime _selectedDate = DateTime.now();
  List<DateTime> _dateWindow = []; // [-30, +30] days

  int _selectedIndexBottom = 0;

  @override
  void initState() {
    super.initState();
    final user = FirebaseService.getCurrentUser();
    _vendorId = user?.uid;

    _dateWindow = _buildDateWindow(_selectedDate);

    // center to "today" after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _centerDateStripOnToday();
    });

    // Live vendor info
    if (_vendorId != null) {
      _vendorSub = FirebaseFirestore.instance
          .collection('vendors')
          .doc(_vendorId)
          .snapshots()
          .listen((snap) {
        final data = (snap.data() ?? {});
        setState(() {
          _shopName = (data['shopName'] ?? data['businessName'] ?? 'My Shop').toString();
          _shopDescOrType = (data['description'] ?? data['businessType'] ?? '').toString();
          final images = (data['images'] is Map) ? Map<String, dynamic>.from(data['images']) : {};
          _outsideImageUrl = (images['outside'] ?? '').toString().trim().isEmpty ? null : images['outside'];
        });
      });
    }
  }

  @override
  void dispose() {
    _vendorSub?.cancel();
    _dateScroll.dispose();
    super.dispose();
  }

  // Build a 61-day window centered on 'center': [-30, +30]
  List<DateTime> _buildDateWindow(DateTime center) {
    final List<DateTime> days = [];
    for (var i = -30; i <= 30; i++) {
      days.add(DateTime(center.year, center.month, center.day + i));
    }
    return days;
  }

  void _centerDateStripOnToday() {
    // today index is 30 (0..60)
    const int todayIndex = 30;
    // approx tile width including spacing
    const double tileW = 72.0;
    const double spacing = 12.0;
    final double itemExtent = tileW + spacing;
    // center today in the viewport:
    final viewportW = MediaQuery.of(context).size.width;
    final targetOffset = (todayIndex * itemExtent) - (viewportW / 2 - tileW / 2);
    _dateScroll.jumpTo(targetOffset.clamp(0.0, _dateScroll.position.maxScrollExtent));
  }

  void _onSelectDate(DateTime dt) {
    setState(() {
      _selectedDate = dt;
      final inWindow = _dateWindow.any((d) => _isSameDate(d, dt));
      if (!inWindow) {
        _dateWindow = _buildDateWindow(dt);
        WidgetsBinding.instance.addPostFrameCallback((_) => _centerDateStripOnToday());
      }
    });
  }

  bool _isSameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dayLabel(DateTime d) => DateFormat.E().format(d); // Mon/Tue
  String _dayNumber(DateTime d) => DateFormat.d().format(d); // 21
  String _monthLabel(DateTime d) => DateFormat.MMM().format(d).toUpperCase();

  Widget _buildTopDateScroller() {
    return SizedBox(
      height: 130,
      child: ListView.separated(
        controller: _dateScroll,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        scrollDirection: Axis.horizontal,
        itemBuilder: (context, index) {
          final dt = _dateWindow[index];
          final selected = _isSameDate(dt, _selectedDate);
          return GestureDetector(
            onTap: () => _onSelectDate(dt),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 72,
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
                  Text(_dayLabel(dt), style: TextStyle(color: selected ? AppColors.primary : Colors.black54)),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary.withOpacity(0.08) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      _dayNumber(dt),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: selected ? AppColors.primary : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(_monthLabel(dt), style: const TextStyle(fontSize: 11, color: Colors.black38)),
                ],
              ),
            ),
          );
        },
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemCount: _dateWindow.length,
      ),
    );
  }

  Widget _productsGrid() {
    if (_vendorId == null) {
      return const Center(child: Text('No vendor logged in'));
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseService.streamVendorProducts(_vendorId!),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load products right now.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return const Center(child: Text('No products added yet'));
        }

        return GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, childAspectRatio: 1.6, crossAxisSpacing: 12, mainAxisSpacing: 12),
          itemBuilder: (context, i) {
            final d = docs[i].data() as Map<String, dynamic>;
            final name = (d['name'] ?? 'Product') as String;
            final qty = (d['quantity'] ?? 0).toString();
            final unit = (d['unit'] ?? '');
            final pack = (d['packSize'] ?? '').toString();
            final price = (d['price'] is num)
                ? (d['price'] as num).toDouble()
                : double.tryParse((d['price'] ?? '').toString()) ?? 0.0;

            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  if (pack.isNotEmpty)
                    Text('Pack: $pack', style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(qty, style: TextStyle(fontSize: 18, color: AppColors.primary, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      Text(unit, style: const TextStyle(color: Colors.black54)),
                      const Spacer(),
                      Text('₹ ${price.toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _deliveriesList() {
    if (_vendorId == null) return const SizedBox.shrink();

    final dateKey = DateFormat('yyyy-MM-dd').format(_selectedDate);
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseService.streamVendorDeliveries(_vendorId!, dateKey),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('No Deliveries Scheduled for Today'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('No deliveries scheduled for this day'),
          );
        }

        return ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemBuilder: (context, index) {
            final d = docs[index].data() as Map<String, dynamic>;
            final custName = d['customerName'] ?? 'Customer';
            final items = d['itemsSummary'] ?? d['items'] ?? 'Order';
            final addr = d['address'] ?? '';
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  CircleAvatar(backgroundColor: Colors.grey.shade200, child: const Icon(Icons.person, color: Colors.black54)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(custName, style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        Text(items.toString(), style: const TextStyle(color: Colors.black87)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.location_on, size: 14, color: Colors.blueAccent),
                            const SizedBox(width: 6),
                            Expanded(child: Text(addr.toString(), style: const TextStyle(color: Colors.black45))),
                          ],
                        )
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text((d['status'] ?? 'P').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            );
          },
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemCount: docs.length,
        );
      },
    );
  }

  Widget _buildBody() {
    return SingleChildScrollView(
      child: Column(
        children: [
          _buildTopDateScroller(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('What you deliver Today',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 8),
          _productsGrid(),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Deliveries',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 8),
          _deliveriesList(),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  void _onTapBottom(int idx) {
    setState(() => _selectedIndexBottom = idx);
    if (idx == 1) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocationScreen()));
    } else if (idx == 2) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BuyersScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.background,

      appBar: AppBar(
        title: Text(_shopName ?? 'My Shop'),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.chat_bubble_outline),
            tooltip: 'Messages',
          ),
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none),
            tooltip: 'Notifications',
          ),
        ],
      ),

      // Drawer with outside image, name, desc/type, actions, sign out
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 44,
                      backgroundColor: Colors.grey.shade200,
                      backgroundImage: (_outsideImageUrl != null && _outsideImageUrl!.isNotEmpty)
                          ? NetworkImage(_outsideImageUrl!) as ImageProvider
                          : null,
                      child: (_outsideImageUrl == null || _outsideImageUrl!.isEmpty)
                          ? const Icon(Icons.storefront, size: 42, color: Colors.grey)
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(_shopName ?? 'Vendor',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    if ((_shopDescOrType ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(_shopDescOrType!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.black54)),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),

              ListTile(
                leading: const Icon(Icons.home),
                title: const Text('Dashboard'),
                onTap: () => Navigator.pop(context),
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: const Text('Products'),
                onTap: () {
                  Navigator.pop(context);
                  if (_vendorId != null) {
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => AddProductScreen(vendorId: _vendorId!),
                    ));
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.people),
                title: const Text('Buyers'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BuyersScreen()));
                },
              ),
              ListTile(
                leading: const Icon(Icons.location_on),
                title: const Text('Location'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocationScreen()));
                },
              ),

              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.redAccent),
                title: const Text('Sign out', style: TextStyle(color: Colors.redAccent)),
                onTap: () async {
                  Navigator.pop(context); // close drawer
                  await FirebaseService.signOut();
                  if (!mounted) return;
                  // Reset to splash using GoRouter (clears history)
                  context.go(AppRoutes.splash);
                },
              ),
            ],
          ),
        ),
      ),

      body: SafeArea(child: _buildBody()),

      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.primary,
        onPressed: () async {
          if (_vendorId == null) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No vendor logged in')));
            return;
          }
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddProductScreen(vendorId: _vendorId!)));
        },
        child: const Icon(Icons.add, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,

      bottomNavigationBar: BottomAppBar(
        elevation: 8,
        shape: const CircularNotchedRectangle(),
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Left group (Home)
              Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.home, color: _selectedIndexBottom == 0 ? AppColors.primary : Colors.grey),
                    onPressed: () => _onTapBottom(0),
                  ),
                ],
              ),
              // Right group (People -> Buyers)
              Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.people, color: _selectedIndexBottom == 2 ? AppColors.primary : Colors.grey),
                    onPressed: () => _onTapBottom(2),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}