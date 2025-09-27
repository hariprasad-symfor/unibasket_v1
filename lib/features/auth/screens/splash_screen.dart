import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/routes.dart';
import '../../../core/constants/app_colors.dart';

class SplashScreen extends StatelessWidget {
  static const routeName = '/splash';

  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                          extra: {'prefRole': 'customer'}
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
                                  extra: {'prefRole': 'vendor'}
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
    return   InkWell(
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
                  child: Image.asset(asset, fit: BoxFit.contain,height: 120.08,width: 55),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontSize: 16,fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );

  }
}