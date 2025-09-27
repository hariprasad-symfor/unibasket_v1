import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';

class BuyerDetailsScreen extends StatefulWidget {
  final String customerId;

  const BuyerDetailsScreen({super.key, required this.customerId});

  @override
  State<BuyerDetailsScreen> createState() => _BuyerDetailsScreenState();
}

class _BuyerDetailsScreenState extends State<BuyerDetailsScreen> {
  final _dateFmt = DateFormat('yyyy-MM-dd');
  final _prettyDate = DateFormat('EEE, dd MMM');
  final _timeFmt = DateFormat.jm();

  String? _vendorId;

  // Buyer fields
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;
  String _name = 'Customer';
  String _phone = '';
  String _addressLine = '';
  double? _lat;
  double? _lng;

  // View state
  String _range = 'month'; // 'week' | 'month'
  DateTime _monthAnchor = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime get _weekStart {
    final now = DateTime.now();
    final diff = now.weekday - DateTime.monday;
    return DateTime(now.year, now.month, now.day).subtract(Duration(days: diff));
  }

  @override
  void initState() {
    super.initState();
    _vendorId = FirebaseService.getCurrentUser()?.uid;
    _listenBuyer();
  }

  @override
  void dispose() {
    _userSub?.cancel();
    super.dispose();
  }

  void _listenBuyer() {
    _userSub = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.customerId)
        .snapshots()
        .listen((snap) {
      final d = snap.data();
      if (d == null) return;
      final nm = (d['name'] ?? '').toString().trim();
      final ph = (d['phone'] ?? '').toString().trim();
      String addr = '';
      double? la, lo;
      final a = d['address'];
      if (a is Map) {
        addr = (a['addressLine'] ?? a['area'] ?? '').toString();
        final la0 = a['latitude'];
        final lo0 = a['longitude'];
        if (la0 is num) la = la0.toDouble();
        if (lo0 is num) lo = lo0.toDouble();
      }
      setState(() {
        _name = nm.isEmpty ? 'Customer' : nm;
        _phone = ph;
        _addressLine = addr;
        _lat = la;
        _lng = lo;
      });
    });
  }

  // -------- Orders Streams --------

  /// Stream all orders for this buyer with this vendor in a rolling 6 months window.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _ordersStream() {
    if (_vendorId == null) {
      return const Stream.empty();
    }

    final vendorId = _vendorId!;
    final customerId = widget.customerId;

    // We’ll query both shapes and merge:
    final sixMonthsAgo = DateTime(DateTime.now().year, DateTime.now().month - 5, 1);

    final qByDate = FirebaseFirestore.instance
        .collection('orders')
        .where('vendorId', isEqualTo: vendorId)
        .where('customerId', isEqualTo: customerId)
    // If you store yyyy-MM-dd strings, we can bound lexicographically by month
        .where('deliveryDate', isGreaterThanOrEqualTo: DateFormat('yyyy-MM-dd').format(sixMonthsAgo))
        .limit(500);

    final qByTs = FirebaseFirestore.instance
        .collection('orders')
        .where('vendorId', isEqualTo: vendorId)
        .where('customerId', isEqualTo: customerId)
        .where('scheduledAt', isGreaterThanOrEqualTo: Timestamp.fromDate(sixMonthsAgo))
        .limit(500);

    return _combine2<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      qByDate.snapshots().map((s) => s.docs),
      qByTs.snapshots().map((s) => s.docs),
    ).map((lists) {
      // merge by id
      final map = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final l in lists) {
        for (final d in l) {
          map[d.id] = d;
        }
      }
      final merged = map.values.toList();
      // sort desc by createdAt/scheduledAt
      merged.sort((a, b) {
        DateTime ta = _extractDate(a.data());
        DateTime tb = _extractDate(b.data());
        return tb.compareTo(ta);
      });
      return merged;
    });
  }

  static DateTime _extractDate(Map<String, dynamic> o) {
    final v1 = o['scheduledAt'];
    if (v1 is Timestamp) return v1.toDate();
    final v2 = o['deliveryDate']?.toString();
    if (v2 != null && v2.isNotEmpty) {
      final parsed = DateTime.tryParse(v2);
      if (parsed != null) return parsed;
      // Try yyyy-MM-dd
      try {
        final p = DateFormat('yyyy-MM-dd').parse(v2);
        return p;
      } catch (_) {}
    }
    final v3 = o['createdAt'];
    if (v3 is Timestamp) return v3.toDate();
    if (v3 is String) {
      return DateTime.tryParse(v3) ?? DateTime(2000);
    }
    return DateTime(2000);
  }

  // simple 2-stream combiner
  static Stream<List<T>> _combine2<T>(Stream<T> a, Stream<T> b) async* {
    T? av;
    T? bv;
    bool ah = false, bh = false;

    await for (final _ in StreamGroup.merge([
      a.map((v) {
        av = v;
        ah = true;
        return 0;
      }),
      b.map((v) {
        bv = v;
        bh = true;
        return 0;
      }),
    ])) {
      if (ah && bh) {
        yield [av as T, bv as T];
      }
    }
  }

  // -------- UI --------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_name),
        elevation: 0.5,
        backgroundColor: Colors.white,
      ),
      body: StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
        stream: _ordersStream(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final orders = snap.data ?? [];

          // Aggregate counts for visuals
          final weekCounts = _computeWeekCounts(orders);
          final monthMap = _computeMonthHeat(orders, _monthAnchor);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buyerHeader(context),
              const SizedBox(height: 16),
              _rangeSwitcher(context),
              const SizedBox(height: 12),
              if (_range == 'week') _weekView(context, weekCounts) else _monthView(context, monthMap),
              const SizedBox(height: 16),
              Text('Deliveries', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (orders.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: const Text('No deliveries found for this buyer.'),
                )
              else
                ...orders.map((d) => _orderTile(context, d.data())),
              const SizedBox(height: 40),
            ],
          );
        },
      ),
    );
  }

  Widget _buyerHeader(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppColors.primary.withOpacity(0.15),
              child: const Icon(Icons.person, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                if (_phone.isNotEmpty)
                  Row(
                    children: [
                      const Icon(Icons.phone, size: 14, color: Colors.black54),
                      const SizedBox(width: 6),
                      Text(_phone, style: const TextStyle(color: Colors.black87)),
                    ],
                  ),
                if (_addressLine.isNotEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: Colors.black54),
                      const SizedBox(width: 6),
                      Expanded(child: Text(_addressLine, style: const TextStyle(color: Colors.black87))),
                    ],
                  ),
              ]),
            ),
            Column(
              children: [
                if (_phone.isNotEmpty)
                  IconButton(
                    tooltip: 'Call',
                    icon: const Icon(Icons.call),
                    onPressed: () => _call(_phone),
                  ),
                if (_lat != null && _lng != null)
                  IconButton(
                    tooltip: 'Open maps',
                    icon: const Icon(Icons.location_on_outlined),
                    onPressed: () => _openMaps(_lat!, _lng!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _rangeSwitcher(BuildContext context) {
    return Row(
      children: [
        ChoiceChip(
          label: const Text('Week'),
          selected: _range == 'week',
          onSelected: (v) => setState(() => _range = 'week'),
          selectedColor: AppColors.primary.withOpacity(0.15),
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          label: const Text('Month'),
          selected: _range == 'month',
          onSelected: (v) => setState(() => _range = 'month'),
          selectedColor: AppColors.primary.withOpacity(0.15),
        ),
        const Spacer(),
        if (_range == 'month') ...[
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(() {
              _monthAnchor = DateTime(_monthAnchor.year, _monthAnchor.month - 1);
            }),
          ),
          Text(DateFormat.yMMM().format(_monthAnchor)),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(() {
              _monthAnchor = DateTime(_monthAnchor.year, _monthAnchor.month + 1);
            }),
          ),
        ],
      ],
    );
  }

  // ---- Week view: simple bars for Mon..Sun ----
  Widget _weekView(BuildContext context, List<int> counts) {
    final max = (counts.isEmpty ? 0 : counts.reduce((a, b) => a > b ? a : b)).clamp(0, 6);
    final labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(7, (i) {
          final v = counts[i];
          final h = max == 0 ? 6.0 : 12 + (v / (max == 0 ? 1 : max)) * 56;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 20,
                height: h,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.25 + (v > 0 ? 0.25 : 0.0)),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Text(labels[i], style: const TextStyle(fontSize: 12, color: Colors.black54)),
              Text(v.toString(), style: const TextStyle(fontSize: 11, color: Colors.black45)),
            ],
          );
        }),
      ),
    );
  }

  // ---- Month view: heat map calendar for the month ----
  Widget _monthView(BuildContext context, Map<int, int> countsByDay) {
    final first = DateTime(_monthAnchor.year, _monthAnchor.month, 1);
    final daysInMonth = DateTime(_monthAnchor.year, _monthAnchor.month + 1, 0).day;
    final startWeekday = (first.weekday + 6) % 7; // 0=Mon .. 6=Sun for grid alignment
    final totalCells = startWeekday + daysInMonth;
    final rows = ((totalCells + 6) ~/ 7);

    int max = 0;
    for (final v in countsByDay.values) {
      if (v > max) max = v;
    }
    max = max.clamp(0, 6);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          // Weekday headers
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              _Wd('Mon'), _Wd('Tue'), _Wd('Wed'), _Wd('Thu'), _Wd('Fri'), _Wd('Sat'), _Wd('Sun'),
            ],
          ),
          const SizedBox(height: 8),
          Column(
            children: List.generate(rows, (r) {
              return Row(
                children: List.generate(7, (c) {
                  final idx = r * 7 + c;
                  final dayNum = idx - startWeekday + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return Expanded(child: SizedBox(height: 42));
                  }
                  final count = countsByDay[dayNum] ?? 0;
                  // Opacity based on count
                  final op = count == 0
                      ? 0.08
                      : 0.18 + (count / (max == 0 ? 1 : max)) * 0.55;
                  return Expanded(
                    child: Container(
                      height: 42,
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(op),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('$dayNum', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            if (count > 0)
                              Text('$count', style: const TextStyle(fontSize: 10, color: Colors.black54)),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              );
            }),
          ),
        ],
      ),
    );
  }

  // ---- Order tile ----
  Widget _orderTile(BuildContext context, Map<String, dynamic> o) {
    final dt = _extractDate(o);
    final status = (o['status'] ?? 'scheduled').toString();
    final product = (o['productName'] ?? o['product'] ?? 'Product').toString();
    final qty = '${o['quantity'] ?? ''} ${o['unit'] ?? ''}'.trim();
    final timeSlot = (o['timeSlot'] ?? '').toString();
    final amount = (o['amount'] is num) ? (o['amount'] as num).toDouble() : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.shopping_bag, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(product, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                '${_prettyDate.format(dt)}  •  ${_timeFmt.format(dt)}'
                    '${timeSlot.isNotEmpty ? '  •  $timeSlot' : ''}',
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
              if (qty.isNotEmpty)
                Text(qty, style: const TextStyle(color: Colors.black54, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _statusChip(status),
              if (amount != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('₹${amount.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    Color bg = Colors.grey.shade200;
    Color fg = Colors.black54;
    final s = status.toLowerCase();
    if (s == 'delivered') {
      bg = Colors.green.withOpacity(0.12);
      fg = Colors.green.shade700;
    } else if (s == 'scheduled') {
      bg = AppColors.primary.withOpacity(0.12);
      fg = AppColors.primary;
    } else if (s == 'missed' || s == 'cancelled') {
      bg = Colors.red.withOpacity(0.12);
      fg = Colors.red.shade700;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(status[0].toUpperCase() + status.substring(1), style: TextStyle(color: fg, fontSize: 12)),
    );
  }

  // ---- Aggregations ----

  List<int> _computeWeekCounts(List<QueryDocumentSnapshot<Map<String, dynamic>>> orders) {
    final start = _weekStart;
    final end = start.add(const Duration(days: 7));
    final counts = List<int>.filled(7, 0);
    for (final d in orders) {
      final dt = _extractDate(d.data());
      if (dt.isBefore(start) || !dt.isBefore(end)) continue;
      final weekdayIndex = (dt.weekday + 6) % 7; // Mon..Sun = 0..6
      counts[weekdayIndex] += 1;
    }
    return counts;
  }

  Map<int, int> _computeMonthHeat(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> orders,
      DateTime monthAnchor,
      ) {
    final first = DateTime(monthAnchor.year, monthAnchor.month, 1);
    final next = DateTime(monthAnchor.year, monthAnchor.month + 1, 1);
    final map = <int, int>{};
    for (final d in orders) {
      final dt = _extractDate(d.data());
      if (dt.isBefore(first) || !dt.isBefore(next)) continue;
      map.update(dt.day, (v) => v + 1, ifAbsent: () => 1);
    }
    return map;
  }

  // ---- Actions ----

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openMaps(double lat, double lng) async {
    final url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }
}

/// tiny helper so we don’t pull a separate package for merging
class StreamGroup<T> {
  static Stream<T> merge<T>(Iterable<Stream<T>> streams) async* {
    final subs = <StreamSubscription<T>>[];
    final controller = StreamController<T>();

    for (final s in streams) {
      final sub = s.listen(
        controller.add,
        onError: controller.addError,
        onDone: () {},
        cancelOnError: false,
      );
      subs.add(sub);
    }

    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
    };

    yield* controller.stream;
  }
}

class _Wd extends StatelessWidget {
  final String t;
  const _Wd(this.t);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Text(
        t,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: Colors.black54),
      ),
    );
  }
}