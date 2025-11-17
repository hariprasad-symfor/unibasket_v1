// lib/core/constants/api_constants.dart
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConstants {
  // Google Maps API Key
  static String googleMapsApiKey = dotenv.env['GOOGLE_API_KEY'] ?? '';

  static const String cloudinaryCloudName = 'drqjgrbph';
  static const String cloudinaryUploadPreset = 'milkman';

  // Optional: default folder for uploads
  static const String cloudinaryFolder = 'milkman-uploads';

// You can also add other constants here
// static const String firebaseWebApiKey = '...';
// static const String baseUrl = 'https://api.yourbackend.com';
}