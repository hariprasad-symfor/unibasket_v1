import 'package:flutter/material.dart';
import '../core/constants/app_theme.dart';
import 'routes.dart';

class LocalMarketplaceApp extends StatelessWidget {
  const LocalMarketplaceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Local Marketplace',
      theme: AppTheme.lightTheme,
      routerConfig: AppRoutes.router,
      debugShowCheckedModeBanner: false,
    );
  }
}
