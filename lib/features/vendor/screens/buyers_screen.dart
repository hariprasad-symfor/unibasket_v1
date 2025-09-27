// lib/features/vendor/screens/buyers_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';
import 'buyer_details_screen.dart';

class BuyersScreen extends StatelessWidget {
  const BuyersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vendorId = FirebaseService.getCurrentUser()?.uid;

    return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Your Buyers'),
          elevation: 0.5,
          backgroundColor: Colors.white,
        ),
        body: vendorId == null
            ? const _EmptyState(message: 'Please sign in as a vendor to view buyers.')
            : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('subscriptions')
                .where('vendorId', isEqualTo: vendorId)
                .where('status', isEqualTo: 'active')
                .limit(200)
                .snapshots(),
            builder: (context, snap) {
              if (snap.hasError) {
                return const _EmptyState(message: 'Could not load buyers right now.');
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final subs = snap.data!.docs;
              if (subs.isEmpty) {
                return const _EmptyState(
                  title: 'No buyers yet',
                  message: 'When customers subscribe to your products, they will appear here.',
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: subs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final s = subs[i];
                  final data = s.data();
                  final customerId = (data['customerId'] ?? '').toString();
                  final fallbackName = (data['customerName'] ?? '').toString().trim();
                  final productName = (data['productName'] ?? data['product'] ?? 'Product').toString();
                  final slotDisplay = _formatSlot(data['timeSlot']);
                  final daysDisplay = _formatDays(data['days']);

                  // Pull user profile for name and address/lat/lng
                  return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    future: customerId.isEmpty
                        ? Future.value(null)
                        : FirebaseFirestore.instance.collection('users').doc(customerId).get(),
                    builder: (context, uSnap) {
                      String customerName = fallbackName.isNotEmpty ? fallbackName : 'Customer';
                      double? lat;
                      double? lng;

                      if (uSnap.hasData && uSnap.data != null && uSnap.data!.exists) {
                        final user = uSnap.data!.data()!;
                        final n = (user['name'] ?? '').toString().trim();
                        if (n.isNotEmpty) customerName = n;

                        final addr = user['address'];
                        if (addr is Map) {
                          final la = addr['latitude'];
                          final lo = addr['longitude'];
                          if (la is num) lat = la.toDouble();
                          if (lo is num) lng = lo.toDouble();
                        }
                      }

                      return Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppColors.primary.withOpacity(0.15),
                              child: const Icon(Icons.person, color: AppColors.primary),
                            ),
                            title: Text(
                              customerName.isEmpty ? 'Customer' : customerName,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text(
                                  productName,
                                  style: const TextStyle(color: Colors.black87),
                                ),
                                if (slotDisplay.isNotEmpty)
                                  Text(
                                    slotDisplay,
                                    style: const TextStyle(color: Colors.black54),
                                  ),
                                if (daysDisplay.isNotEmpty)
                                  Text(
                                    daysDisplay,
                                    style: const TextStyle(color: Colors.black54),
                                  ),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (lat != null && lng != null)
                                  IconButton(
                                    tooltip: 'Open location',
                                    icon: const Icon(Icons.location_on_outlined),
                                    onPressed: () => _openInMaps(lat!, lng!),
                                  ),
                                IconButton(
                                  tooltip: 'Message',
                                  icon: const Icon(Icons.chat_bubble_outline),
                                  onPressed: () {
                                    // TODO: open chat with customerId
                                  },
                                ),
                              ],
                            ),
                            onTap: () {
                              // TODO: open buyer details if needed
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => BuyerDetailsScreen(customerId: customerId),
                                ),
                              );
                            }

                              )
                      );
                            },
                          );
                      },
                  );
                },
              ),
              );
            }

            static String _formatDays(dynamic daysField) {
    if (daysField is List) {
    final days = daysField
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .map((d) => d.length >= 3 ? d.substring(0, 3) : d)
        .toList();
    return days.isEmpty ? '' : days.join(', ');
    }
    return '';
    // If you store as map or string, add more parsing here.
    }

        static String _formatSlot(dynamic slotField) {
      // Accept common shapes:
      // 1) Map: {label: Evening, start: '17:00', end: '19:00'} or start: 1700
      // 2) String: 'evening' / 'morning' / '6:00-9:00'
      // 3) List or other -> fallback to ''
      if (slotField is Map) {
        final label = (slotField['label'] ?? '').toString();
        final start = _hhmm(slotField['start']);
        final end = _hhmm(slotField['end']);
        if (label.isNotEmpty && (start.isNotEmpty || end.isNotEmpty)) {
          return '$label${(start.isNotEmpty || end.isNotEmpty) ? ' ($start - $end)' : ''}';
        }
        // if only times
        if (start.isNotEmpty || end.isNotEmpty) return '$start - $end';
        return '';
      } else if (slotField is String) {
        final s = slotField.trim();
        if (s.isEmpty) return '';
        // Title-case simple labels
        if (s.toLowerCase() == 'morning') return 'Morning (06:00 - 09:00)';
        if (s.toLowerCase() == 'evening') return 'Evening (17:00 - 19:00)';
        return s; // Already formatted e.g., "6:00 - 9:00"
      }
      return '';
    }

    static String _hhmm(dynamic v) {
      if (v == null) return '';
      // Accept "06:00", "6:00", 600, 1700, 700 etc.
      if (v is num) {
        final n = v.toInt();
        final hh = (n ~/ 100).toString().padLeft(2, '0');
        final mm = (n % 100).toString().padLeft(2, '0');
        return '$hh:$mm';
      }
      final s = v.toString().trim();
      if (RegExp(r'^\d{3,4}$').hasMatch(s)) {
        final n = int.parse(s);
        final hh = (n ~/ 100).toString().padLeft(2, '0');
        final mm = (n % 100).toString().padLeft(2, '0');
        return '$hh:$mm';
      }
      // If already looks like HH:mm
      if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(s)) return s;
      return '';
    }

    Future<void> _openInMaps(double lat, double lng) async {
      final url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      }
    }
  }

  class _EmptyState extends StatelessWidget {
  final String title;
  final String message;
  const _EmptyState({
  super.key,
  this.title = 'Nothing here',
  this.message = 'Please check back later.',
  });

  @override
  Widget build(BuildContext context) {
  return Center(
  child: Padding(
  padding: const EdgeInsets.symmetric(horizontal: 24),
  child: Column(
  mainAxisSize: MainAxisSize.min,
  children: [
  Icon(Icons.people_outline, size: 72, color: Colors.grey.shade400),
  const SizedBox(height: 12),
  Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
  const SizedBox(height: 6),
  Text(message, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
  ],
  ),
  ),
  );
  }
  }