// features/customer/screens/customer_orders_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import 'manage_subscription_screen.dart';

class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  final _auth = FirebaseAuth.instance;
  String _tab = 'active'; // active | paused | cancelled | all

  Stream<QuerySnapshot<Map<String, dynamic>>> _subsStream() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
    }
    Query<Map<String, dynamic>> q = FirebaseFirestore.instance
        .collection('subscriptions')
        .where('customerId', isEqualTo: uid)
        .limit(200);

    if (_tab != 'all') {
      q = q.where('status', isEqualTo: _tab);
    }
    return q.snapshots();
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'active':
        return Colors.green;
      case 'paused':
        return Colors.orange;
      case 'cancelled':
        return Colors.redAccent;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('My Subscriptions')),
      body: Column(
        children: [
          // Filter chips
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in ['active', 'paused', 'cancelled', 'all'])
                  ChoiceChip(
                    label: Text(s.toUpperCase()),
                    selected: _tab == s,
                    onSelected: (_) => setState(() => _tab = s),
                  ),
              ],
            ),
          ),

          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _subsStream(),
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(child: Text('Failed to load: ${snap.error}'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snap.data!.docs.toList()
                  ..sort((a, b) {
                    // newest updated first
                    final ua = a.data()['updatedAt'];
                    final ub = b.data()['updatedAt'];
                    final ta = ua is Timestamp ? ua.toDate() : DateTime.tryParse('${ua ?? ''}') ?? DateTime(2000);
                    final tb = ub is Timestamp ? ub.toDate() : DateTime.tryParse('${ub ?? ''}') ?? DateTime(2000);
                    return tb.compareTo(ta);
                  });

                if (docs.isEmpty) {
                  return const Center(child: Text('No subscriptions here.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final ref = docs[i].reference;
                    final s = docs[i].data();

                    final vendorName = (s['vendorName'] ?? 'Vendor').toString();
                    final product = (s['productName'] ?? 'Product').toString();
                    final qty = '${s['quantityPerDelivery'] ?? ''} ${s['unit'] ?? ''}'.trim();
                    final slot = s['timeSlot'];
                    final slotText = (slot is Map && (slot['label'] ?? '').toString().isNotEmpty)
                        ? '${slot['label']} (${slot['start']} - ${slot['end']})'
                        : (slot is Map ? '${slot['start']} - ${slot['end']}' : '—');

                    final days = (s['days'] is List)
                        ? (s['days'] as List).map((e) => e.toString().substring(0,3)).join(', ')
                        : '—';

                    final status = (s['status'] ?? 'active').toString();

                    final created = s['createdAt'];
                    final createdAt = created is Timestamp
                        ? created.toDate()
                        : DateTime.tryParse('${created ?? ''}');
                    final createdTxt = createdAt != null
                        ? DateFormat('dd MMM, yyyy').format(createdAt)
                        : '--';

                    return ListTile(
                      tileColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              product,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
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
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6.0),
                        child: Text(
                          '$vendorName • $qty\n$slotText • $days\nStarted: $createdTxt',
                        ),
                      ),
                      isThreeLine: true,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ManageSubscriptionScreen(subscriptionId: ref.id),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}