// lib/core/services/image_hosting.dart
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';

class ImageHostingService {
  /// Upload an image File to Cloudinary (unsigned).
  /// Returns the secure_url (https) on success.
  static Future<String> uploadToCloudinary(File file, {String? folder}) async {
    final uri = Uri.parse('https://api.cloudinary.com/v1_1/${ApiConstants.cloudinaryCloudName}/image/upload');

    final request = http.MultipartRequest('POST', uri);
    request.fields['upload_preset'] = ApiConstants.cloudinaryUploadPreset;
    if (folder != null && folder.isNotEmpty) {
      request.fields['folder'] = folder;
    } else {
      request.fields['folder'] = ApiConstants.cloudinaryFolder;
    }

    // Optional: limit image size / transformations on upload
    // request.fields['transformation'] = 'c_limit,w_1200';

    request.files.add(await http.MultipartFile.fromPath('file', file.path));

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final body = jsonDecode(response.body);
      final secureUrl = body['secure_url'] as String?;
      if (secureUrl != null && secureUrl.isNotEmpty) {
        return secureUrl;
      }
      throw Exception('Cloudinary upload response missing secure_url');
    } else {
      throw Exception('Cloudinary upload failed (${response.statusCode}): ${response.body}');
    }
  }
}