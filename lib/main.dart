import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
//import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'app/app.dart';
import 'core/services/firebase_service.dart';
import 'core/services/notification_service.dart';
import 'package:timezone/data/latest.dart' as tz;

// Providers
import 'providers/auth_provider.dart';
import 'providers/vendor_provider.dart';
import 'providers/customer_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();

  // Initialize Firebase
  await Firebase.initializeApp();

  // Initialize Services
  //await NotificationService.initialize();

  await dotenv.load(fileName: ".env");

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<VendorProvider>(create: (_) => VendorProvider()),
        ChangeNotifierProvider<CustomerProvider>(create: (_) => CustomerProvider()),
      ],
      child: const LocalMarketplaceApp(),
    );
  }
}