// lib/features/customer/screens/order_details_screen.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';

class OrderDetailsScreen extends StatelessWidget {
  final String orderId;
  const OrderDetailsScreen({super.key, required this.orderId});

  Stream<DocumentSnapshot<Map<String, dynamic>>> _orderStream() {
    return FirebaseFirestore.instance.collection('orders').doc(orderId).snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Order Details')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _orderStream(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Failed to load order: ${snap.error}'));
          }
          if (!snap.hasData || !snap.data!.exists) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snap.data!.data()!;
          final status = _statusOf(data); // normalized: scheduled/on_the_way/delivered/cancelled

          final when = _deliveryWhen(data);
          final line = _deliveryLine(data, when, status);

          final productName = (data['productName'] ?? 'Product').toString();
          final vendorName = (data['vendorName'] ?? 'Vendor').toString();
          final qty = '${data['quantity'] ?? ''} ${data['unit'] ?? ''}'.trim();
          final ppu = (data['pricePerUnit'] is num) ? (data['pricePerUnit'] as num).toDouble() : 0.0;
          final total = (data['totalPrice'] is num) ? (data['totalPrice'] as num).toDouble() : null;

          final subscriptionId = (data['subscriptionId'] ?? '').toString();

          // phone try order snapshot → vendor doc
          final orderPhone = (data['vendorPhone'] ?? '').toString();
          return FutureBuilder<String?>(
            future: _resolveVendorPhone(data),
            builder: (context, phoneSnap) {
              final phone = orderPhone.isNotEmpty ? orderPhone : (phoneSnap.data ?? '');

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _headerCard(
                      vendorName: vendorName,
                      product: productName,
                      qty: qty,
                      ppu: ppu,
                      total: total,
                      phone: phone,
                      onCall: phone.isEmpty ? null : () => _call(phone),
                    ),
                    const SizedBox(height: 16),

                    _deliveryCard(
                      status: status,
                      line: line,
                      when: when,
                      timeSlot: _timeSlotToText(data['timeSlot']),
                    ),
                    const SizedBox(height: 16),

                    _pipeline(status),
                    const SizedBox(height: 16),

                    _timelineCard(data),
                    const SizedBox(height: 16),

                    _addressCardIfAny(data['address']),
                    const SizedBox(height: 16),

                    _actionsCard(
                      context,
                      orderRef: snap.data!.reference,
                      subscriptionId: subscriptionId,
                      status: status,
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ---------- UI pieces ----------

  Widget _headerCard({
    required String vendorName,
    required String product,
    required String qty,
    required double ppu,
    required double? total,
    required String phone,
    VoidCallback? onCall,
  }) {
    String _fmt(num v) => '₹${v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2)}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              height: 54,
              width: 54,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.local_drink, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(product, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text(vendorName, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 6),
                Text('$qty • ${_fmt(ppu)}/unit',
                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
              ]),
            ),
            if (onCall != null)
              IconButton(
                tooltip: 'Call vendor',
                icon: const Icon(Icons.phone),
                onPressed: onCall,
              ),
            if (total != null)
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Total ${_fmt(total)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _deliveryCard({
    required String status,
    required String line,
    required DateTime when,
    required String timeSlot,
  }) {
    final isToday = _isSameDay(when, DateTime.now());
    final title = (status == 'scheduled')
        ? (isToday ? 'Scheduled for Today' : 'Scheduled Delivery')
        : (status == 'on_the_way'
        ? 'On the Way'
        : (status == 'delivered' ? 'Delivered' : 'Cancelled'));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 6),
          Text(line, style: const TextStyle(color: Colors.black87)),
          if (timeSlot.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Time window: $timeSlot', style: const TextStyle(color: Colors.black54)),
          ],
        ]),
      ),
    );
  }

  Widget _pipeline(String status) {
    // Three-step pipeline: Scheduled -> On the Way -> Delivered (Cancelled overlays)
    final scheduledDone = true; // once created
    final onTheWayDone = status == 'on_the_way' || status == 'delivered';
    final deliveredDone = status == 'delivered';
    final cancelled = status == 'cancelled';

    Color node(bool done) => done ? AppColors.primary : Colors.grey.shade400;
    Color line(bool active) => active ? AppColors.primary : Colors.grey.shade300;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            if (cancelled)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            Row(
              children: [
                _pipelineNode(icon: Icons.check_circle, color: node(scheduledDone), label: 'Scheduled'),
                Expanded(child: Container(height: 2, color: line(onTheWayDone))),
                _pipelineNode(icon: Icons.delivery_dining, color: node(onTheWayDone), label: 'On the Way'),
                Expanded(child: Container(height: 2, color: line(deliveredDone))),
                _pipelineNode(icon: Icons.inventory_2, color: node(deliveredDone), label: 'Delivered'),
              ],
            ),
            if (cancelled)
              Positioned.fill(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.redAccent.withOpacity(0.2)),
                    ),
                    child: const Text(
                      'CANCELLED',
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pipelineNode({required IconData icon, required Color color, required String label}) {
    return Column(
      children: [
        Icon(icon, size: 28, color: color),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.black87)),
      ],
    );
  }

  Widget _timelineCard(Map<String, dynamic> o) {
    final created = _toDate(o['createdAt']);
    final outForDelivery = _toDate(o['outForDeliveryAt']); // optional
    final delivered = _toDate(o['deliveredAt']);
    final cancelled = _toDate(o['cancelledAt']);

    final items = <_TimelineItem>[
      if (created != null) _TimelineItem('Created', created, Icons.add_task),
      if (outForDelivery != null) _TimelineItem('On the Way', outForDelivery, Icons.delivery_dining),
      if (delivered != null) _TimelineItem('Delivered', delivered, Icons.inventory_2),
      if (cancelled != null) _TimelineItem('Cancelled', cancelled, Icons.cancel),
    ];

    if (items.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Timeline', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 10),
          for (int i = 0; i < items.length; i++) _timelineRow(items[i], isLast: i == items.length - 1),
        ]),
      ),
    );
  }

  Widget _timelineRow(_TimelineItem item, {bool isLast = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(children: [
          Icon(item.icon, size: 20, color: AppColors.primary),
          if (!isLast)
            Container(
              width: 2,
              height: 24,
              color: Colors.grey.shade300,
            ),
        ]),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.label, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(DateFormat('dd MMM yyyy, hh:mm a').format(item.when),
              style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 8),
        ]),
      ],
    );
  }

  Widget _addressCardIfAny(dynamic addressAny) {
    if (addressAny is! Map) return const SizedBox.shrink();
    final address = Map<String, dynamic>.from(addressAny);
    final name = (address['name'] ?? '').toString();
    final line = (address['addressLine'] ?? '').toString();
    final area = (address['area'] ?? '').toString();

    if (name.isEmpty && line.isEmpty && area.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.location_on_outlined, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (name.isNotEmpty)
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (line.isNotEmpty) Text(line),
                if (area.isNotEmpty)
                  Text(area, style: const TextStyle(color: Colors.black54)),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionsCard(
      BuildContext context, {
        required DocumentReference<Map<String, dynamic>> orderRef,
        required String subscriptionId,
        required String status,
      }) {
    final isScheduled = status == 'scheduled' || status == 'on_the_way';
    final canCancelOrder = isScheduled;
    final canCancelSub = false; // handled elsewhere now

    if (!canCancelOrder && !canCancelSub) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            if (canCancelOrder)
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                  label: const Text('Cancel Order', style: TextStyle(color: Colors.red)),
                  onPressed: () async {
                    final ok = await _confirm(context, 'Cancel this order?');
                    if (ok) {
                      await orderRef.update({
                        'status': 'cancelled',
                        'cancelledAt': FieldValue.serverTimestamp(),
                      });
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Order cancelled')),
                        );
                      }
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- Logic helpers ----------

  /// Normalize status so UI is consistent
  String _statusOf(Map<String, dynamic> o) {
    final raw = (o['status'] ?? 'scheduled').toString().toLowerCase().trim();
    if (raw == 'on_the_way' ||
        raw == 'ontheway' ||
        raw == 'out_for_delivery' ||
        raw == 'outfordelivery' ||
        raw == 'enroute' ||
        raw == 'en_route') {
      return 'on_the_way';
    }
    if (raw == 'delivered') return 'delivered';
    if (raw == 'cancelled') return 'cancelled';
    return 'scheduled';
  }

  String _timeSlotToText(dynamic slotAny) {
    if (slotAny == null) return '';
    if (slotAny is String) return slotAny;
    if (slotAny is Map) {
      final m = Map<String, dynamic>.from(slotAny);
      final label = (m['label'] ?? '').toString();
      final start = (m['start'] ?? '').toString();
      final end = (m['end'] ?? '').toString();
      if (label.isNotEmpty && (start.isNotEmpty || end.isNotEmpty)) {
        return '$label (${start.isNotEmpty ? start : ''}${(start.isNotEmpty && end.isNotEmpty) ? ' - ' : ''}${end.isNotEmpty ? end : ''})';
      }
      if (start.isNotEmpty || end.isNotEmpty) {
        return '${start.isNotEmpty ? start : ''}${(start.isNotEmpty && end.isNotEmpty) ? ' - ' : ''}${end.isNotEmpty ? end : ''}';
      }
      return label;
    }
    return slotAny.toString();
  }

  /// Decide when the delivery is (for display + arriving-by).
  DateTime _deliveryWhen(Map<String, dynamic> o) {
    final sch = o['scheduledAt'];
    if (sch is Timestamp) return sch.toDate();

    final dateStr = (o['deliveryDate'] ?? '').toString();
    if (dateStr.isNotEmpty) {
      try {
        final base = DateTime.parse(dateStr);
        final start = _parseStartTimeFromSlot(_timeSlotToText(o['timeSlot']));
        if (start != null) {
          return DateTime(base.year, base.month, base.day, start.hour, start.minute);
        }
        return base;
      } catch (_) {}
    }

    final created = o['createdAt'];
    if (created is Timestamp) return created.toDate();
    final createdIso = DateTime.tryParse('${created ?? ''}');
    return createdIso ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _deliveryLine(Map<String, dynamic> o, DateTime when, String normalizedStatus) {
    final isToday = _isSameDay(when, DateTime.now());
    final timeSlotText = _timeSlotToText(o['timeSlot']);
    final slotPretty = timeSlotText.isEmpty ? DateFormat.jm().format(when) : timeSlotText;

    if (normalizedStatus == 'scheduled' && isToday) {
      final endHm = _parseEndTimeFromSlot(timeSlotText);
      if (endHm != null) {
        final by = DateTime(when.year, when.month, when.day, endHm.hour, endHm.minute);
        return 'Arriving by ${DateFormat.jm().format(by)} • $slotPretty';
      }
      return 'Arriving today • $slotPretty';
    }
    return '${DateFormat.yMMMd().format(when)} • $slotPretty';
  }

  _Hm? _parseStartTimeFromSlot(String slot) {
    if (slot.isEmpty) return null;
    final paren = RegExp(r'\(([^)]+)\)').firstMatch(slot)?.group(1) ?? slot;
    final text = paren;
    final parts = text.split('-');
    if (parts.isEmpty) return null;
    final startText = parts.first.trim();

    final m24 = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(startText);
    if (m24 != null) {
      final h = int.tryParse(m24.group(1)!) ?? 0;
      final m = int.tryParse(m24.group(2)!) ?? 0;
      return _Hm(h, m);
    }
    final m12 = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(startText);
    if (m12 != null) {
      int h = int.tryParse(m12.group(1)!) ?? 0;
      final m = int.tryParse(m12.group(2)!) ?? 0;
      final ap = (m12.group(3) ?? '').toUpperCase();
      if (ap == 'PM' && h < 12) h += 12;
      if (ap == 'AM' && h == 12) h = 0;
      return _Hm(h, m);
    }
    final m12short = RegExp(r'^(\d{1,2})\s*(AM|PM)$', caseSensitive: false).firstMatch(startText);
    if (m12short != null) {
      int h = int.tryParse(m12short.group(1)!) ?? 0;
      final ap = (m12short.group(2) ?? '').toUpperCase();
      if (ap == 'PM' && h < 12) h += 12;
      if (ap == 'AM' && h == 12) h = 0;
      return _Hm(h, 0);
    }
    return null;
  }

  _Hm? _parseEndTimeFromSlot(String slot) {
    if (slot.isEmpty) return null;
    final paren = RegExp(r'\(([^)]+)\)').firstMatch(slot)?.group(1) ?? slot;
    final splits = paren.split('-');
    if (splits.length < 2) return null;
    final endText = splits.last.trim();

    final m24 = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(endText);
    if (m24 != null) {
      final h = int.tryParse(m24.group(1)!) ?? 0;
      final m = int.tryParse(m24.group(2)!) ?? 0;
      return _Hm(h, m);
    }
    final m12 = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false).firstMatch(endText);
    if (m12 != null) {
      int h = int.tryParse(m12.group(1)!) ?? 0;
      final m = int.tryParse(m12.group(2)!) ?? 0;
      final ap = (m12.group(3) ?? '').toUpperCase();
      if (ap == 'PM' && h < 12) h += 12;
      if (ap == 'AM' && h == 12) h = 0;
      return _Hm(h, m);
    }
    final m12short = RegExp(r'^(\d{1,2})\s*(AM|PM)$', caseSensitive: false).firstMatch(endText);
    if (m12short != null) {
      int h = int.tryParse(m12short.group(1)!) ?? 0;
      final ap = (m12short.group(2) ?? '').toUpperCase();
      if (ap == 'PM' && h < 12) h += 12;
      if (ap == 'AM' && h == 12) h = 0;
      return _Hm(h, 0);
    }
    return null;
  }

  DateTime? _toDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    final p = DateTime.tryParse(v?.toString() ?? '');
    return p;
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<bool> _confirm(BuildContext context, String title) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes')),
        ],
      ),
    );
    return res ?? false;
  }

  Future<String?> _resolveVendorPhone(Map<String, dynamic> order) async {
    // Prefer vendorPhone on order snapshot
    final exists = (order['vendorPhone'] ?? '').toString();
    if (exists.isNotEmpty) return exists;

    // Try vendors/{vendorId} -> phone, else users/{vendorUserId} -> phone
    final vendorId = (order['vendorId'] ?? '').toString();
    if (vendorId.isEmpty) return null;

    try {
      final vDoc = await FirebaseFirestore.instance.collection('vendors').doc(vendorId).get();
      final vData = vDoc.data() ?? {};
      final phone = (vData['phone'] ?? '').toString();
      if (phone.isNotEmpty) return phone;

      final userId = (vData['userId'] ?? '').toString();
      if (userId.isEmpty) return null;
      final uDoc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
      final uData = uDoc.data() ?? {};
      final uphone = (uData['phone'] ?? '').toString();
      return uphone.isEmpty ? null : uphone;
    } catch (_) {
      return null;
    }
  }
}

class _TimelineItem {
  final String label;
  final DateTime when;
  final IconData icon;
  _TimelineItem(this.label, this.when, this.icon);
}

/// Tiny struct for hours/minutes parsing
class _Hm {
  final int hour;
  final int minute;
  _Hm(this.hour, this.minute);
}