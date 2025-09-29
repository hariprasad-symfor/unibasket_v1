import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_colors.dart';

class SplashScreen extends StatefulWidget {
  static const routeName = '/splash';
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final _auth = FirebaseAuth.instance;
  bool _checking = true; // while we check Firebase

  @override
  void initState() {
    super.initState();
    // Do the auth+role check after first frame so context/router are ready.
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    try {
      final user = _auth.currentUser;

      // Not logged in -> show role picker UI
      if (user == null) {
        setState(() => _checking = false);
        return;
      }

      // Logged in -> read role from Firestore
      final uid = user.uid;
      final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = snap.data() ?? {};

      // Prefer 'prefRole', fallback to 'role', and legacy 'isVendor' (bool)
      String role = (data['userType'] ?? data['role'] ?? '').toString().trim().toLowerCase();
      final bool? isVendorFlag = (data['isVendor'] is bool) ? data['isVendor'] as bool : null;
      if (role.isEmpty && isVendorFlag != null) {
        role = isVendorFlag ? 'vendor' : 'customer';
      }
      if (role != 'vendor' && role != 'customer') {
        role = 'customer';
      }

      if (!mounted) return;
      if (role == 'vendor') {
        context.go(AppRoutes.vendorDashboard);
      } else {
        context.go(AppRoutes.customerDashboard);
      }
    } catch (_) {
      // On any error fall back to role picker
      if (!mounted) return;
      setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // While checking auth/role, show a minimal loader to avoid UI flicker.
    if (_checking) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Please Wait...'),
              ],
            ),
          ),
        ),
      );
    }

    // Not logged in -> your existing role picker UI
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Hero image (single asset)
              Image.asset(
                'assets/images/splash_hero.png',
                width: size.width * 0.8,
                fit: BoxFit.contain,
              ),

              const SizedBox(height: 36),

              // Title
              Text(
                'Welcome to Milk App!',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              // Subtitle
              SizedBox(
                width: size.width * 0.8,
                child: Text(
                  'Pick your role and simplify your daily essentials.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

              const SizedBox(height: 28),

              // Buyer / Seller cards row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Row(
                  children: [
                    _roleCard(
                      context,
                      'Buyer',
                      'assets/images/icon_buyer.png',
                          () {
                        context.go(
                          AppRoutes.login,
                          extra: {'prefRole': 'customer'},
                        );
                      },
                    ),
                    const SizedBox(width: 12),
                    _roleCard(
                      context,
                      'Seller',
                      'assets/images/icon_seller.png',
                          () {
                        context.go(
                          AppRoutes.login,
                          extra: {'prefRole': 'vendor'},
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roleCard(
      BuildContext context,
      String title,
      String asset,
      VoidCallback onTap,
      ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        child: Column(
          children: [
            Container(
              height: 150,
              width: 135,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10.0),
                child: Image.asset(
                  asset,
                  fit: BoxFit.contain,
                  height: 120.08,
                  width: 55,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}