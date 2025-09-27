// features/customer/screens/customer_profile_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../shared/screens/location_screen.dart';
import '../../../core/services/firebase_service.dart';
import '../../../app/routes.dart';

class CustomerProfileScreen extends StatelessWidget {
  const CustomerProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(
        body: Center(child: Text('Not signed in')),
      );
    }

    final userDoc = FirebaseFirestore.instance.collection('users').doc(uid).snapshots();
    final deliveredQuery = FirebaseFirestore.instance
        .collection('orders')
        .where('customerId', isEqualTo: uid)
        .where('status', isEqualTo: 'delivered')
        .snapshots();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Profile')),
      body: StreamBuilder<DocumentSnapshot>(
        stream: userDoc,
        builder: (context, snap) {
          if (!snap.hasData) {
            if (snap.hasError) {
              return Center(child: Text('Failed to load profile: ${snap.error}'));
            }
            return const Center(child: CircularProgressIndicator());
          }
          final data = (snap.data!.data() ?? {}) as Map<String, dynamic>;
          final name = (data['name'] ?? '').toString();
          final phone = (data['phone'] ?? '').toString();
          final createdAt = data['createdAt'];
          final created = createdAt is Timestamp
              ? createdAt.toDate()
              : DateTime.tryParse(createdAt?.toString() ?? '');
          final since = created != null ? DateFormat('dd MMM yyyy').format(created) : '--';
          final addr = (data['address'] ?? {}) as Map?;
          final addressLine = (addr?['addressLine'] ?? '').toString();
          final area = (addr?['area'] ?? '').toString();

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(name.isEmpty ? 'Customer' : name),
                    subtitle: Text(phone),
                    trailing: Text('Since $since'),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text(addressLine.isEmpty ? 'Add your address' : addressLine),
                    subtitle: area.isNotEmpty ? Text(area) : null,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocationScreen())),
                  ),
                ),
                const SizedBox(height: 12),
                StreamBuilder<QuerySnapshot>(
                  stream: deliveredQuery,
                  builder: (context, s) {
                    final deliveredCount = s.hasData ? s.data!.docs.length : 0;
                    return Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: const Icon(Icons.local_shipping_outlined),
                        title: const Text('Total Deliveries'),
                        trailing: Text('$deliveredCount', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: const Icon(Icons.security_outlined),
                  title: const Text('Privacy & Security'),
                  onTap: () {},
                ),
                ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: const Text('Help & Support'),
                  onTap: () {},
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () async {
                    await FirebaseService.signOut();
                    if (context.mounted) {
                      try {
                        context.go(AppRoutes.splash);
                      } catch (_) {
                        Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.splash, (route) => false);
                      }
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}