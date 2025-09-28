// lib/features/customer/screens/subscription_setup_screen.dart
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/common/custom_button.dart';

/// Currency helper (use your global Helpers if available)
String _fmtCurrency(num v) =>
    '₹${v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2)}';

/// ---------- Lightweight adapters so this screen accepts real models OR plain maps ----------
class VendorRef {
  final String id;
  final String name; // shopName / businessName
  /// Normalized deliverySlots as a list of {label,start,end} maps.
  final List<Map<String, String>> deliverySlots;

  VendorRef({
    required this.id,
    required this.name,
    required this.deliverySlots,
  });

  factory VendorRef.fromAny(dynamic any) {
    if (any is VendorRef) return any;

    String id = '';
    String name = '';
    List<Map<String, String>> slots = [];

    if (any is Map<String, dynamic>) {
      id = (any['id'] ?? any['vendorId'] ?? '').toString();
      name = (any['shopName'] ?? any['businessName'] ?? 'Vendor').toString();

      final raw = any['deliverySlots'];
      if (raw is List) {
        for (final e in raw) {
          if (e is Map) {
            slots.add({
              'label': (e['label'] ?? '').toString(),
              'start': (e['start'] ?? '').toString(),
              'end': (e['end'] ?? '').toString(),
            });
          }
        }
      } else if (raw is Map) {
        // compat for {morning:{enabled,startTime,endTime}, evening:{...}}
        raw.forEach((key, v) {
          if (v is Map &&
              (v['enabled'] == true || (v['enabled']?.toString() == 'true'))) {
            slots.add({
              'label': key.toString()[0].toUpperCase() + key.toString().substring(1),
              'start': (v['startTime'] ?? v['start'] ?? '').toString(),
              'end': (v['endTime'] ?? v['end'] ?? '').toString(),
            });
          }
        });
      }
    } else {
      // Try your VendorModel getters safely
      try {
        id = (any.id ?? '').toString();
        name = (any.shopName ?? any.businessName ?? 'Vendor').toString();
        final raw = any.deliverySlots;

        if (raw is Map) {
          raw.forEach((key, v) {
            try {
              final enabled = (v['enabled'] == true) || (v.enabled == true);
              final start =
              (v['startTime'] ?? v['start'] ?? v.startTime ?? '').toString();
              final end =
              (v['endTime'] ?? v['end'] ?? v.endTime ?? '').toString();
              if (enabled) {
                slots.add({
                  'label': key.toString()[0].toUpperCase() + key.toString().substring(1),
                  'start': start,
                  'end': end,
                });
              }
            } catch (_) {}
          });
        } else if (raw is List) {
          for (final e in raw) {
            if (e is Map) {
              slots.add({
                'label': (e['label'] ?? '').toString(),
                'start': (e['start'] ?? '').toString(),
                'end': (e['end'] ?? '').toString(),
              });
            }
          }
        }
      } catch (_) {}
    }

    if (slots.isEmpty) {
      slots = const [
        {'label': 'Morning', 'start': '06:00', 'end': '09:00'},
        {'label': 'Evening', 'start': '17:00', 'end': '19:00'},
      ];
    }

    return VendorRef(
      id: id,
      name: name.isEmpty ? 'Vendor' : name,
      deliverySlots: slots,
    );
  }
}

class ProductRef {
  final String id;
  final String name;
  final double pricePerUnit;
  final String unit;

  ProductRef({
    required this.id,
    required this.name,
    required this.pricePerUnit,
    required this.unit,
  });

  factory ProductRef.fromAny(dynamic any) {
    if (any is ProductRef) return any;

    if (any is Map<String, dynamic>) {
      return ProductRef(
        id: (any['id'] ?? any['productId'] ?? '').toString(),
        name: (any['name'] ?? '').toString(),
        pricePerUnit: (any['pricePerUnit'] is num)
            ? (any['pricePerUnit'] as num).toDouble()
            : (any['price'] is num)
            ? (any['price'] as num).toDouble()
            : double.tryParse(
            any['pricePerUnit']?.toString() ?? any['price']?.toString() ?? '0') ??
            0,
        unit: (any['unit'] ?? '').toString(),
      );
    }
    try {
      return ProductRef(
        id: (any.id ?? '').toString(),
        name: (any.name ?? '').toString(),
        pricePerUnit: ((any.pricePerUnit ?? any.price) as num?)?.toDouble() ?? 0,
        unit: (any.unit ?? '').toString(),
      );
    } catch (_) {
      return ProductRef(id: '', name: 'Product', pricePerUnit: 0, unit: '');
    }
  }
}

/// ---------- Screen ----------
class SubscriptionSetupScreen extends StatefulWidget {
  final dynamic vendor;  // Accept VendorModel or Map
  final dynamic product; // Accept ProductModel or Map

  const SubscriptionSetupScreen({
    super.key,
    required this.vendor,
    required this.product,
  });

  @override
  State<SubscriptionSetupScreen> createState() =>
      _SubscriptionSetupScreenState();
}

class _SubscriptionSetupScreenState extends State<SubscriptionSetupScreen> {
  late final VendorRef _vendor;
  late final ProductRef _product;

  int _quantity = 1;
  String _subscriptionType = 'monthly'; // monthly | weekly
  int _selectedSlotIndex = 0;

  final Map<String, bool> _selectedDays = {
    'Monday': true,
    'Tuesday': true,
    'Wednesday': true,
    'Thursday': true,
    'Friday': true,
    'Saturday': true,
    'Sunday': false,
  };

  @override
  void initState() {
    super.initState();
    _vendor = VendorRef.fromAny(widget.vendor);
    _product = ProductRef.fromAny(widget.product);
  }

  // ---------- Firestore: create subscription + today's order + seed 30 days ----------
  Future<void> _createSubscriptionAndOrders() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please login first')),
      );
      return;
    }

    // Pull user profile to embed name/phone/address
    final userDoc =
    await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    final userData = userDoc.data() ?? {};
    final customerName = (userData['name'] ?? '').toString();
    final customerPhone = (userData['phone'] ?? '').toString();
    final address = (userData['address'] ?? {}) as Map? ?? {};

    final selectedDays = _selectedDays.entries
        .where((e) => e.value)
        .map((e) => e.key.toLowerCase())
        .toList();

    if (selectedDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one delivery day')),
      );
      return;
    }

    final slot = _vendor.deliverySlots[_selectedSlotIndex];
    final slotLabel = (slot['label'] ?? '').toString();
    final slotStart = (slot['start'] ?? '').toString();
    final slotEnd = (slot['end'] ?? '').toString();

    final totalPerDelivery = _quantity * _product.pricePerUnit;

    // Create subscription
    final subRef = FirebaseFirestore.instance.collection('subscriptions').doc();
    final now = DateTime.now();

    final subscriptionDoc = {
      'subscriptionId': subRef.id,
      'status': 'active',
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),

      // links
      'customerId': user.uid,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'vendorId': _vendor.id,
      'vendorName': _vendor.name,

      // product snapshot
      'productId': _product.id,
      'productName': _product.name,
      'unit': _product.unit,
      'pricePerUnit': _product.pricePerUnit,

      // plan
      'quantityPerDelivery': _quantity,
      'days': selectedDays, // ["monday",...]
      'timeSlot': {'label': slotLabel, 'start': slotStart, 'end': slotEnd},
      'subscriptionType': _subscriptionType, // monthly | weekly

      if (address.isNotEmpty) 'address': address,
    };

    // First scheduled date from selection
    final nextDate = _nextOccurrenceForDays(selectedDays, from: now);

    // First order (today/next)
    final orderRef = FirebaseFirestore.instance.collection('orders').doc();
    final deliveryDateStr = _yyyyMmDd(nextDate);
    final timeText = slotLabel.isNotEmpty
        ? '$slotLabel ($slotStart - $slotEnd)'
        : '$slotStart - $slotEnd';

    final firstOrderDoc = {
      'orderId': orderRef.id,
      'subscriptionId': subRef.id,
      'status': 'scheduled',
      'createdAt': Timestamp.fromDate(now),

      // links
      'customerId': user.uid,
      'customerName': customerName,
      'vendorId': _vendor.id,
      'vendorName': _vendor.name,

      // product snapshot
      'productId': _product.id,
      'productName': _product.name,
      'quantity': _quantity,
      'unit': _product.unit,
      'pricePerUnit': _product.pricePerUnit,
      'totalPrice': totalPerDelivery,

      // both formats for your dashboards
      'timeSlot': timeText,
      'deliveryDate': deliveryDateStr,
      'scheduledAt': Timestamp.fromDate(
        DateTime(nextDate.year, nextDate.month, nextDate.day, 8),
      ),

      if (address.isNotEmpty) 'address': address,
    };

    // Write subscription & first order
    final batch = FirebaseFirestore.instance.batch();
    batch.set(subRef, subscriptionDoc);
    batch.set(orderRef, firstOrderDoc);
    await batch.commit();

    // Seed next 30 days (only the selected weekdays)
    await _seedUpcomingOrders(
      subscriptionId: subRef.id,
      customerId: user.uid,
      customerName: customerName,
      vendorId: _vendor.id,
      vendorName: _vendor.name,
      productId: _product.id,
      productName: _product.name,
      quantity: _quantity,
      unit: _product.unit,
      pricePerUnit: _product.pricePerUnit,
      slot: {'label': slotLabel, 'start': slotStart, 'end': slotEnd},
      address: address.isEmpty ? null : Map<String, dynamic>.from(address),
      selectedDaysLower: selectedDays,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('You are now subscribed.')),
    );
    Navigator.of(context).pop(); // back to vendor/details/dashboard
  }

  // --- Seed next 30 days of orders (scheduled only) ---
  Future<void> _seedUpcomingOrders({
    required String subscriptionId,
    required String customerId,
    required String customerName,
    required String vendorId,
    required String vendorName,
    required String productId,
    required String productName,
    required int quantity,
    required String unit,
    required double pricePerUnit,
    required Map<String, String> slot,          // {label,start,end}
    required Map<String, dynamic>? address,     // nullable
    required List<String> selectedDaysLower,    // ["monday", ...]
    int horizonDays = 30,
  }) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(Duration(days: horizonDays));

    const week = {
      1: 'monday',
      2: 'tuesday',
      3: 'wednesday',
      4: 'thursday',
      5: 'friday',
      6: 'saturday',
      7: 'sunday',
    };

    final timeText = (slot['label'] ?? '').isNotEmpty
        ? '${slot['label']} (${slot['start']} - ${slot['end']})'
        : '${slot['start']} - ${slot['end']}';

    WriteBatch? batch;
    int created = 0;

    for (DateTime d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      final wd = week[d.weekday]!;
      if (!selectedDaysLower.contains(wd)) continue;

      batch ??= FirebaseFirestore.instance.batch();

      final oid = FirebaseFirestore.instance.collection('orders').doc();
      final deliveryDateStr = _yyyyMmDd(d);
      final dailyTotal = quantity * pricePerUnit;

      batch.set(oid, {
        'orderId': oid.id,
        'subscriptionId': subscriptionId,
        'customerId': customerId,
        'customerName': customerName,
        'vendorId': vendorId,
        'vendorName': vendorName,
        'productId': productId,
        'productName': productName,
        'quantity': quantity,
        'unit': unit,
        'pricePerUnit': pricePerUnit,
        'totalPrice': dailyTotal,
        'timeSlot': timeText,
        'deliveryDate': deliveryDateStr,
        'scheduledAt': Timestamp.fromDate(DateTime(d.year, d.month, d.day, 8)),
        'status': 'scheduled',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        if (address != null && address.isNotEmpty) 'address': address,
      });

      created++;
      if (created % 400 == 0) {
        await batch.commit();
        batch = null;
      }
    }

    if (batch != null) {
      await batch.commit();
    }
  }

  // Returns next date (>= today) that matches any of selected weekdays.
  DateTime _nextOccurrenceForDays(List<String> days, {required DateTime from}) {
    const byIndex = {
      1: 'monday',
      2: 'tuesday',
      3: 'wednesday',
      4: 'thursday',
      5: 'friday',
      6: 'saturday',
      7: 'sunday',
    };
    for (int i = 0; i < 14; i++) {
      final d = from.add(Duration(days: i));
      final name = byIndex[d.weekday]!;
      if (days.contains(name)) return d;
    }
    return from.add(const Duration(days: 1));
  }

  String _yyyyMmDd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  int _selectedDaysCount() => _selectedDays.values.where((v) => v).length;

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final slot = _vendor.deliverySlots[_selectedSlotIndex];
    final dailyPrice = _quantity * _product.pricePerUnit;
    final weeklyPrice = dailyPrice * math.max(1, _selectedDaysCount());
    final monthlyPrice = weeklyPrice * 4; // simple approx

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Setup Subscription')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _vendorProductHeader(),
            const SizedBox(height: 16),
            _quantityCard(),
            const SizedBox(height: 16),
            _daysCard(),
            const SizedBox(height: 16),
            _slotCard(),
            const SizedBox(height: 16),
            _typeCard(),
            const SizedBox(height: 20),
            _summaryCard(dailyPrice, weeklyPrice, monthlyPrice, slot),
            const SizedBox(height: 24),
            CustomButton(
              text: 'Subscribe Now',
              onPressed: _createSubscriptionAndOrders,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _vendorProductHeader() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              height: 56,
              width: 56,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.local_drink, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_product.name,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  Text(_vendor.name,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 4),
                  Text(
                    '${_fmtCurrency(_product.pricePerUnit)}/${_product.unit}',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(
                        color: AppColors.primary, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quantityCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Quantity per delivery',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null,
              icon: const Icon(Icons.remove_circle_outline),
              color: AppColors.primary,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.textHint),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$_quantity ${_product.unit}',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              onPressed: () => setState(() => _quantity++),
              icon: const Icon(Icons.add_circle_outline),
              color: AppColors.primary,
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _daysCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Delivery Days',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedDays.entries.map((e) {
              final short = e.key.substring(0, 3);
              return FilterChip(
                label: Text(short),
                selected: e.value,
                onSelected: (sel) => setState(() => _selectedDays[e.key] = sel),
                selectedColor: AppColors.primary.withOpacity(0.18),
                checkmarkColor: AppColors.primary,
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Text('${_selectedDaysCount()} days per week',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textSecondary)),
        ]),
      ),
    );
  }

  Widget _slotCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Preferred Time Slot',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Column(
            children: List.generate(_vendor.deliverySlots.length, (i) {
              final s = _vendor.deliverySlots[i];
              final selected = _selectedSlotIndex == i;
              final label = (s['label'] ?? '').toString();
              final start = (s['start'] ?? '').toString();
              final end = (s['end'] ?? '').toString();

              return Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                child: InkWell(
                  onTap: () => setState(() => _selectedSlotIndex = i),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: selected
                              ? AppColors.primary
                              : AppColors.textHint,
                          width: selected ? 2 : 1),
                      borderRadius: BorderRadius.circular(10),
                      color:
                      selected ? AppColors.primary.withOpacity(0.08) : null,
                    ),
                    child: Row(
                      children: [
                        Icon(selected ? Icons.wb_sunny : Icons.access_time,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textSecondary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label.isEmpty ? 'Slot' : label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: selected
                                            ? AppColors.primary
                                            : null)),
                                Text('$start - $end',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                        color: AppColors.textSecondary)),
                              ]),
                        ),
                        if (selected)
                          const Icon(Icons.check_circle,
                              color: AppColors.primary),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ]),
      ),
    );
  }

  Widget _typeCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Subscription Type',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _typeOption('monthly', 'Monthly', 'Pay monthly')),
            const SizedBox(width: 10),
            Expanded(child: _typeOption('weekly', 'Weekly', 'Pay weekly')),
          ]),
        ]),
      ),
    );
  }

  Widget _typeOption(String value, String title, String subtitle) {
    final selected = _subscriptionType == value;
    return InkWell(
      onTap: () => setState(() => _subscriptionType = value),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.textHint,
              width: selected ? 2 : 1),
          borderRadius: BorderRadius.circular(10),
          color: selected ? AppColors.primary.withOpacity(0.08) : null,
        ),
        child: Column(children: [
          Text(title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.primary : null,
              )),
          const SizedBox(height: 4),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.textSecondary)),
        ]),
      ),
    );
  }

  Widget _summaryCard(
      num daily, num weekly, num monthly, Map<String, String> slot) {
    final slotLabel = (slot['label'] ?? '').toString();
    final timeText = slotLabel.isNotEmpty
        ? '$slotLabel (${slot['start']} - ${slot['end']})'
        : '${slot['start']} - ${slot['end']}';

    return Card(
      color: AppColors.primary.withOpacity(0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child:
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Price Summary',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          _row('Per delivery', _fmtCurrency(daily)),
          _row('Per week', _fmtCurrency(weekly)),
          const Divider(),
          _row(
              _subscriptionType == 'monthly'
                  ? 'Monthly Total'
                  : 'Weekly Total',
              _subscriptionType == 'monthly'
                  ? _fmtCurrency(monthly)
                  : _fmtCurrency(weekly),
              isTotal: true),
          const SizedBox(height: 10),
          _row('Time Slot', timeText),
          _row('Quantity', '$_quantity ${_product.unit}'),
        ]),
      ),
    );
  }

  Widget _row(String label, String value, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: isTotal ? FontWeight.bold : FontWeight.normal)),
        Text(value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isTotal ? AppColors.primary : null)),
      ]),
    );
  }
}