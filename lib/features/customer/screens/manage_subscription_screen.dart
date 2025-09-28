import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import 'order_details_screen.dart';

class ManageSubscriptionScreen extends StatefulWidget {
  final String subscriptionId;
  const ManageSubscriptionScreen({super.key, required this.subscriptionId});

  @override
  State<ManageSubscriptionScreen> createState() => _ManageSubscriptionScreenState();
}

class _ManageSubscriptionScreenState extends State<ManageSubscriptionScreen> {
  Map<String, dynamic>? _sub; // subscription doc
  Map<String, dynamic>? _vendor; // vendor doc (for slots)
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late StreamSubscription<DocumentSnapshot<Map<String, dynamic>>> _subListen;

  /// deliveryDate(yyyy-MM-dd) -> order map
  Map<String, Map<String, dynamic>> _ordersByDate = {};

  @override
  void initState() {
    super.initState();
    _subListen = FirebaseFirestore.instance
        .collection('subscriptions')
        .doc(widget.subscriptionId)
        .snapshots()
        .listen((snap) async {
      if (!snap.exists) return;
      final data = snap.data()!;
      setState(() => _sub = {'id': snap.id, ...data});

      // fetch vendor once (for slots)
      final vendorId = (data['vendorId'] ?? '').toString();
      if (vendorId.isNotEmpty) {
        final vDoc = await FirebaseFirestore.instance.collection('vendors').doc(vendorId).get();
        if (vDoc.exists) {
          setState(() => _vendor = {'id': vDoc.id, ...(vDoc.data() ?? {})});
        }
      }

      _loadOrdersForMonth(_month);
    });
  }

  @override
  void dispose() {
    _subListen.cancel();
    super.dispose();
  }

  /// Safe loader that **avoids composite indexes**:
  /// - Fetches all orders for this subscription (limit 800)
  /// - Filters locally to the visible month using either `scheduledAt` or `deliveryDate`
  Future<void> _loadOrdersForMonth(DateTime month) async {
    if (_sub == null) return;
    final subId = _sub!['subscriptionId'] ?? _sub!['id'];

    // 1) Fetch for subscription only (no range/orderBy -> no composite index)
    final allSnap = await FirebaseFirestore.instance
        .collection('orders')
        .where('subscriptionId', isEqualTo: subId)
        .limit(800)
        .get();

    // 2) Filter locally to current month
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    String ymPrefix = DateFormat('yyyy-MM-').format(start); // "2025-03-"

    final map = <String, Map<String, dynamic>>{};

    for (final d in allSnap.docs) {
      final data = d.data();
      DateTime? when;

      // Prefer scheduledAt if present
      final sch = data['scheduledAt'];
      if (sch is Timestamp) {
        when = sch.toDate();
      } else {
        // Fallback: parse deliveryDate (yyyy-MM-dd)
        final ds = (data['deliveryDate'] ?? '').toString();
        if (ds.length >= 10) {
          try {
            when = DateTime.parse(ds);
          } catch (_) {}
        }
      }

      if (when == null) continue;
      if (when.isBefore(start) || !when.isBefore(end)) continue;

      // Key for the day (yyyy-MM-dd)
      final key = DateFormat('yyyy-MM-dd').format(when);

      // Keep the most recently created for a day if duplicates occur
      final existing = map[key];
      if (existing == null) {
        map[key] = {'id': d.id, ...data};
      } else {
        final a = existing['createdAt'];
        final b = data['createdAt'];
        final ta = a is Timestamp ? a.toDate() : DateTime.tryParse('${a ?? ''}') ?? DateTime(1900);
        final tb = b is Timestamp ? b.toDate() : DateTime.tryParse('${b ?? ''}') ?? DateTime(1900);
        if (tb.isAfter(ta)) map[key] = {'id': d.id, ...data};
      }
    }

    if (!mounted) return;
    setState(() => _ordersByDate = map);
  }

  String _yyyyMmDd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // --- UI helpers ---

  Color _statusColor(String s) {
    switch (s) {
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.redAccent;
      case 'scheduled':
      default:
        return AppColors.primary;
    }
  }

  List<DateTime> _daysInMonth(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    return List.generate(days, (i) => DateTime(first.year, first.month, first.day + i));
  }

  void _prevMonth() {
    setState(() => _month = DateTime(_month.year, _month.month - 1, 1));
    _loadOrdersForMonth(_month);
  }

  void _nextMonth() {
    setState(() => _month = DateTime(_month.year, _month.month + 1, 1));
    _loadOrdersForMonth(_month);
  }

  Future<void> _openEditPlan() async {
    if (_sub == null) return;
    final currentDays = (_sub!['daysOfWeek'] is List)
        ? List<String>.from(_sub!['daysOfWeek'])
        : <String>[];
    final currentSlot = (_sub!['timeSlot'] ?? {}) as Map<String, dynamic>;
    final vendorSlots = (_vendor?['deliverySlots'] is List)
        ? List<Map<String, dynamic>>.from(_vendor!['deliverySlots'])
        : const <Map<String, dynamic>>[];

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _EditPlanSheet(
        initialDays: currentDays,
        initialSlot: currentSlot.map((k, v) => MapEntry(k, v?.toString() ?? '')),
        vendorSlots: vendorSlots.map((e) => e.map((k, v) => MapEntry(k, v?.toString() ?? ''))).toList(),
      ),
    );

    if (result == null) return;

    await FirebaseFirestore.instance
        .collection('subscriptions')
        .doc(widget.subscriptionId)
        .update({
      'daysOfWeek': result['daysOfWeek'],
      'timeSlot': result['timeSlot'],
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Subscription updated')),
    );
  }

  Future<void> _cancelSubscription() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cancel subscription?'),
        content: const Text('Future deliveries will be stopped.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes, cancel')),
        ],
      ),
    );
    if (ok != true) return;

    await FirebaseFirestore.instance
        .collection('subscriptions')
        .doc(widget.subscriptionId)
        .update({'status': 'cancelled', 'updatedAt': FieldValue.serverTimestamp()});

    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Subscription cancelled')));
  }

  @override
  Widget build(BuildContext context) {
    final sub = _sub;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Manage Subscription'),
        actions: [
          if (sub != null)
            TextButton(
              onPressed: _openEditPlan,
              child: const Text('Edit', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: (sub == null)
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _headerCard(sub),
          const SizedBox(height: 16),
          _monthHeader(),
          const SizedBox(height: 8),
          _calendarGrid(),
          const SizedBox(height: 24),
          _helpLegend(),
          const SizedBox(height: 24),
          _dangerZone(),
        ]),
      ),
    );
  }

  Widget _headerCard(Map<String, dynamic> s) {
    final vendor = (s['vendorName'] ?? 'Vendor').toString();
    final product = (s['productName'] ?? 'Product').toString();
    final qty = '${s['quantityPerDelivery'] ?? ''} ${s['unit'] ?? ''}'.trim();
    final slot = (s['timeSlot'] ?? {}) as Map<String, dynamic>;
    final slotText = (slot['label'] ?? '').toString().isNotEmpty
        ? '${slot['label']} (${slot['start']} - ${slot['end']})'
        : slot.isNotEmpty
        ? '${slot['start']} - ${slot['end']}'
        : '—';
    final days = (s['days'] is List)
        ? (s['days'] as List)
        .map((e) {
      final str = e.toString();
      return str.isEmpty ? '' : '${str[0].toUpperCase()}${str.substring(1,3)}';
    })
        .where((t) => t.isNotEmpty)
        .join(', ')
        : '—';
    final status = (s['status'] ?? 'active').toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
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
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(product, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(vendor, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 6),
              Text('$qty • $slotText • $days'),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor(status).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              status.toUpperCase(),
              style: TextStyle(
                color: _statusColor(status),
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _monthHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(onPressed: _prevMonth, icon: const Icon(Icons.chevron_left)),
        Text(DateFormat.yMMMM().format(_month), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        IconButton(onPressed: _nextMonth, icon: const Icon(Icons.chevron_right)),
      ],
    );
  }

  Widget _calendarGrid() {
    final days = _daysInMonth(_month);
    final firstWeekday = days.first.weekday; // Mon=1 .. Sun=7
    final leadingEmpty = (firstWeekday + 6) % 7; // 0 for Mon, 6 for Sun

    const names = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];

    return Column(
      children: [
        // Weekday header
        GridView.count(
          crossAxisCount: 7,
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          childAspectRatio: 2.8,
          padding: EdgeInsets.zero,
          children: [
            for (final n in names)
              Center(
                child: Text(n, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black54)),
              ),
          ],
        ),
        // Days grid
        GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: leadingEmpty + days.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 0.95,
          ),
          itemBuilder: (context, idx) {
            if (idx < leadingEmpty) {
              return const SizedBox.shrink();
            }
            final d = days[idx - leadingEmpty];
            final key = _yyyyMmDd(d);
            final od = _ordersByDate[key];

            // Default to 'scheduled' if an order exists without a status
            final status = (od == null)
                ? ''
                : ((od['status'] ?? 'scheduled').toString().isEmpty ? 'scheduled' : od['status'].toString());

            final overlay = status.isEmpty ? Colors.transparent : _statusColor(status).withOpacity(0.12);
            final border = status.isEmpty ? Colors.grey.shade300 : _statusColor(status).withOpacity(0.35);

            return InkWell(
              onTap: () {
                if (od == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No order for this date')),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => OrderDetailsScreen(orderId: od['id'].toString()),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    children: [
                      // Base card
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: border),
                        ),
                      ),
                      // Soft overlay by status
                      if (status.isNotEmpty)
                        Container(
                          decoration: BoxDecoration(
                            color: overlay,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      // Date text
                      Center(
                        child: Text(
                          '${d.day}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _helpLegend() {
    Widget _chip(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: 10, width: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t),
      ],
    );

    return Wrap(
      spacing: 16, runSpacing: 8,
      children: [
        _chip(_statusColor('scheduled'), 'Scheduled'),
        _chip(_statusColor('delivered'), 'Delivered'),
        _chip(_statusColor('cancelled'), 'Cancelled'),
      ],
    );
  }

  Widget _dangerZone() {
    return Card(
      color: Colors.red.withOpacity(0.04),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.red),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Cancel subscription', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text('Stop all future deliveries for this plan.'),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                ),
                onPressed: _cancelSubscription,
                child: const Text('Cancel Subscription'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Bottom sheet to edit days & time slot
class _EditPlanSheet extends StatefulWidget {
  final List<String> initialDays; // ["monday","tuesday",...]
  final Map<String, String> initialSlot; // {label,start,end}
  final List<Map<String, String>> vendorSlots; // available slots from vendor

  const _EditPlanSheet({
    required this.initialDays,
    required this.initialSlot,
    required this.vendorSlots,
  });

  @override
  State<_EditPlanSheet> createState() => _EditPlanSheetState();
}

class _EditPlanSheetState extends State<_EditPlanSheet> {
  late Map<String, bool> _days;
  int _slotIndex = 0;

  @override
  void initState() {
    super.initState();
    _days = {
      'monday': widget.initialDays.contains('monday'),
      'tuesday': widget.initialDays.contains('tuesday'),
      'wednesday': widget.initialDays.contains('wednesday'),
      'thursday': widget.initialDays.contains('thursday'),
      'friday': widget.initialDays.contains('friday'),
      'saturday': widget.initialDays.contains('saturday'),
      'sunday': widget.initialDays.contains('sunday'),
    };

    final cur = widget.initialSlot;
    final idx = widget.vendorSlots.indexWhere((s) =>
    (s['label'] ?? '') == (cur['label'] ?? '') &&
        (s['start'] ?? '') == (cur['start'] ?? '') &&
        (s['end'] ?? '') == (cur['end'] ?? '')
    );
    _slotIndex = idx >= 0 ? idx : 0;
  }

  int _selectedDaysCount() => _days.values.where((v) => v).length;

  @override
  Widget build(BuildContext context) {
    final vs = widget.vendorSlots.isEmpty
        ? const [
      {'label': 'Morning', 'start': '06:00', 'end': '09:00'},
      {'label': 'Evening', 'start': '17:00', 'end': '19:00'},
    ]
        : widget.vendorSlots;

    String cap3(String k) => k.isEmpty ? k : '${k[0].toUpperCase()}${k.substring(1,3)}';

    return Padding(
      padding: EdgeInsets.only(
        left: 16, right: 16, top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(height: 4, width: 42,
                decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Edit plan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 16),

            const Text('Delivery days', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: [
                for (final e in _days.entries)
                  FilterChip(
                    label: Text(cap3(e.key)),
                    selected: e.value,
                    onSelected: (sel) => setState(() => _days[e.key] = sel),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text('${_selectedDaysCount()} days per week', style: const TextStyle(color: Colors.black54)),

            const SizedBox(height: 18),
            const Text('Time slot', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Column(
              children: List.generate(vs.length, (i) {
                final s = vs[i];
                final selected = _slotIndex == i;
                return Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: InkWell(
                    onTap: () => setState(() => _slotIndex = i),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        border: Border.all(color: selected ? AppColors.primary : Colors.grey.shade300, width: selected ? 2 : 1),
                        borderRadius: BorderRadius.circular(10),
                        color: selected ? AppColors.primary.withOpacity(0.08) : null,
                      ),
                      child: Row(
                        children: [
                          Icon(selected ? Icons.wb_sunny : Icons.access_time,
                              color: selected ? AppColors.primary : Colors.black45),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text((s['label'] ?? 'Slot'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: selected ? AppColors.primary : null,
                                    )),
                                Text('${s['start']} - ${s['end']}',
                                    style: const TextStyle(color: Colors.black54)),
                              ],
                            ),
                          ),
                          if (selected) const Icon(Icons.check_circle, color: AppColors.primary),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),

            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      final days = _days.entries.where((e) => e.value).map((e) => e.key).toList();
                      if (days.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select at least one day')));
                        return;
                      }
                      final slot = vs[_slotIndex];
                      Navigator.pop(context, {
                        'days': days,
                        'timeSlot': slot,
                      });
                    },
                    child: const Text('Save changes'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}