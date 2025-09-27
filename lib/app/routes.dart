// app/routes.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// Screens
import 'package:milkman/features/auth/screens/splash_screen.dart';
import 'package:milkman/features/auth/screens/login_screen.dart';
import 'package:milkman/features/auth/screens/otp_verification_screen.dart';

import 'package:milkman/features/shared/screens/location_screen.dart';
import 'package:milkman/features/shared/screens/profile_screen.dart';
import 'package:milkman/features/shared/screens/notifications_screen.dart';
import 'package:milkman/features/shared/screens/payment_screen.dart';

import 'package:milkman/features/customer/screens/customer_dashboard.dart';
import 'package:milkman/features/customer/screens/find_vendors_screen.dart';
import 'package:milkman/features/customer/screens/vendor_details_screen.dart';
import 'package:milkman/features/customer/screens/subscription_setup_screen.dart' hide VendorModel, ProductModel;
import 'package:milkman/features/vendor/screens/add_product_screen.dart';

import 'package:milkman/features/vendor/screens/vendor_dashboard.dart';
import 'package:milkman/features/vendor/screens/vendor_registration_screen.dart';
import 'package:milkman/features/vendor/screens/product_management_screen.dart';

// (Optional) mock fallbacks if you open subscription-setup directly
import 'package:milkman/models/vendor_model.dart' show VendorModel;
import 'package:milkman/models/product_model.dart' show ProductModel;

class AppRoutes {
  // Top-level route names
  static const String splash = '/';
  static const String login = '/login';
  static const String otpVerification = '/otp-verification';

  static const String customerDashboard = '/customer-dashboard';
  static const String findVendors = '/find-vendors';
  static const String vendorDetails = '/vendor-details'; // parent; we use nested for :vendorId
  static const String subscriptionSetup = '/subscription-setup';

  static const String vendorDashboard = '/vendor-dashboard';
  static const String vendorRegistration = '/vendor-registration';
  static const String productManagement = '/product-management';

  static const String location = '/location';
  static const String profile = '/profile';
  static const String notifications = '/notifications';
  static const String payment = '/payment';

  static final GoRouter router = GoRouter(
    initialLocation: splash,
    routes: [
      // Splash (entry / role select)
      GoRoute(
        path: splash,
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),

      // Auth
      GoRoute(
        path: login,
        name: 'login',
        builder: (context, state) {
          final args = state.extra as Map<String, dynamic>?;
          return LoginScreen(prefRole: args?['prefRole'] as String?);
        },
      ),
      GoRoute(
        path: otpVerification,
        name: 'otp-verification',
        builder: (context, state) {
          final args = state.extra as Map<String, dynamic>?;

          return OtpVerificationScreen(
            phoneNumber: args?['phoneNumber'] ?? '',
            verificationId: args?['verificationId'] ?? '',
            isVendor: (args?['isVendor'] as bool?) ?? false,
          );
        },
      ),

      // Shared
      GoRoute(
        path: location,
        name: 'location',
        builder: (context, state) => const LocationScreen(),
      ),
      GoRoute(
        path: profile,
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: notifications,
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: payment,
        name: 'payment',
        builder: (context, state) {
          final data = (state.extra as Map<String, dynamic>?) ?? {};
          return PaymentScreen(
            amount: data['amount'],
            subscriptionId: data['subscriptionId'],
          );
        },
      ),

      // Customer area
      GoRoute(
        path: customerDashboard,
        name: 'customer-dashboard',
        builder: (context, state) => const CustomerDashboard(),
        routes: [
          GoRoute(
            path: 'find-vendors',
            name: 'find-vendors',
            builder: (context, state) => const FindVendorsScreen(),
          ),
          GoRoute(
            path: 'vendor-details/:vendorId',
            name: 'vendor-details',
            builder: (context, state) {
              final vendorId = state.pathParameters['vendorId']!;
              return VendorDetailsScreen(vendorId: vendorId);
            },
          ),
          // GoRoute(
          //   path: 'subscription-setup',
          //   name: 'subscription-setup-nested',
          //   builder: (context, state) {
          //     // Preferred: pass real models via extra.
          //     // Fallback to mocks so route can still open during dev.
          //     final extra = state.extra as Map<String, dynamic>?;
          //     final vendor = extra?['vendor'] as VendorModel? ?? VendorModel.mock();
          //     final product = extra?['product'] as ProductModel? ?? ProductModel.mock();
          //     return SubscriptionSetupScreen(vendor: vendor, product: product);
          //   },
          // ),
        ],
      ),

      // Vendor area
      GoRoute(
        path: vendorDashboard,
        name: 'vendor-dashboard',
        builder: (context, state) => const VendorDashboard(),
        routes: [
          GoRoute(
            path: 'product-management',
            name: 'product-management',
            builder: (context, state) {
              final vendorId = state.pathParameters['vendorId']!;
              return AddProductScreen(vendorId: vendorId);
            },


          ),
        ],
      ),
      GoRoute(
        path: vendorRegistration,
        name: 'vendor-registration',
        builder: (context, state) => const VendorRegistrationScreen(),
      ),

      // Standalone customer routes (if you ever navigate from elsewhere)
      GoRoute(
        path: findVendors,
        name: 'findVendorsStandalone',
        builder: (context, state) => const FindVendorsScreen(),
      ),
      // GoRoute(
      //   path: subscriptionSetup,
      //   name: 'subscription-setup',
      //   builder: (context, state) {
      //     final extra = state.extra as Map<String, dynamic>?;
      //     final vendor = extra?['vendor'] as VendorModel? ?? VendorModel.mock();
      //     final product = extra?['product'] as ProductModel? ?? ProductModel.mock();
      //     return SubscriptionSetupScreen(vendor: vendor, product: product);
      //   },
      // ),
    ],

    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 56, color: Colors.red),
            const SizedBox(height: 12),
            Text('Page not found:\n${state.uri}', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.go(splash),
              child: const Text('Back to start'),
            ),
          ],
        ),
      ),
    ),
  );
}