// features/customer/screens/customer_orders_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';

class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  final _auth = FirebaseAuth.instance;
  String _status = 'all'; // all | scheduled | delivered | cancelled

  Stream<QuerySnapshot<Map<String, dynamic>>> _ordersStream() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
    }
    // Avoid composite index by not using orderBy; sort locally.
    Query<Map<String, dynamic>> q =
    FirebaseFirestore.instance.collection('orders').where('customerId', isEqualTo: uid).limit(100);

    if (_status != 'all') {
      q = q.where('status', isEqualTo: _status);
    }
    return q.snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('My Orders')),
      body: Column(
        children: [
          // Filters
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in ['all', 'scheduled', 'delivered', 'cancelled'])
                  ChoiceChip(
                    label: Text(s.toUpperCase()),
                    selected: _status == s,
                    onSelected: (_) => setState(() => _status = s),
                  ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _ordersStream(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  if (snap.hasError) {
                    return Center(child: Text('Failed to load orders: ${snap.error}'));
                  }
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snap.data!.docs.toList()
                  ..sort((a, b) {
                    final ca = a.data()['createdAt'];
                    final cb = b.data()['createdAt'];
                    final ta = ca is Timestamp ? ca.toDate() : DateTime.tryParse(ca?.toString() ?? '') ?? DateTime(2000);
                    final tb = cb is Timestamp ? cb.toDate() : DateTime.tryParse(cb?.toString() ?? '') ?? DateTime(2000);
                    return tb.compareTo(ta);
                  });

                if (docs.isEmpty) {
                  return const Center(child: Text('No orders found.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemBuilder: (context, i) {
                    final o = docs[i].data();
                    final vendorName = (o['vendorName'] ?? 'Vendor').toString();
                    final product = (o['productName'] ?? 'Product').toString();
                    final qty = '${o['quantity'] ?? ''} ${o['unit'] ?? ''}'.trim();
                    final status = (o['status'] ?? 'scheduled').toString();
                    final created = o['createdAt'];
                    final createdAt = created is Timestamp
                        ? created.toDate()
                        : DateTime.tryParse(created?.toString() ?? '');
                    final createdTxt = createdAt != null ? DateFormat('dd MMM, hh:mm a').format(createdAt) : '--';

                    return ListTile(
                      tileColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      title: Text(vendorName, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('$product • $qty\n$createdTxt'),
                      isThreeLine: true,
                      trailing: Text(status.toUpperCase(),
                          style: TextStyle(
                            color: status == 'delivered'
                                ? Colors.green
                                : status == 'cancelled'
                                ? Colors.red
                                : AppColors.primary,
                            fontWeight: FontWeight.bold,
                          )),
                    );
                  },
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemCount: docs.length,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}