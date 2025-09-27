// lib/core/services/google_maps.dart
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

/// Simple wrapper around Google Maps / Places / Geocoding HTTP APIs + device location.
///
/// Usage:
/// ```dart
/// final maps = GoogleMapsService(apiKey: 'YOUR_API_KEY');
/// final pos = await maps.getCurrentLocation(); // Position (from geolocator)
/// final preds = await maps.fetchPlacePredictions('koramangala'); // List<PlacePrediction>
/// final details = await maps.getPlaceDetails(preds.first.placeId);
/// final address = await maps.reverseGeocode(details.lat, details.lng);
/// ```
class GoogleMapsService {
  final String apiKey;
  final http.Client _http;

  GoogleMapsService({
    required this.apiKey,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  /// Get device's current location (asks for permission if needed).
  Future<Position> getCurrentLocation({
    LocationAccuracy accuracy = LocationAccuracy.high,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled.');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permissions are denied');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permissions are permanently denied.');
    }

    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: accuracy,
      timeLimit: timeout,
    );
    return pos;
  }

  /// Places Autocomplete (typed input -> predictions)
  ///
  /// `sessionToken` is optional but recommended (to group requests).
  Future<List<PlacePrediction>> fetchPlacePredictions(
      String input, {
        String? sessionToken,
        String? region, // country code like 'IN' to bias results
        int limit = 6,
      }) async {
    final encodedInput = Uri.encodeQueryComponent(input);
    final sb = StringBuffer()
      ..write('https://maps.googleapis.com/maps/api/place/autocomplete/json')
      ..write('?input=$encodedInput')
      ..write('&key=$apiKey')
      ..write('&types=geocode') // bias to addresses; change to '(regions)' etc. if needed
      ..write('&components=${region != null ? "country:$region" : ""}')
      ..write(sessionToken != null ? '&sessiontoken=$sessionToken' : '');

    final url = Uri.parse(sb.toString());
    final resp = await _http.get(url);
    if (resp.statusCode != 200) {
      throw Exception('Places API error: ${resp.statusCode} ${resp.body}');
    }
    final decoded = json.decode(resp.body) as Map<String, dynamic>;
    if (decoded['status'] != 'OK' && decoded['status'] != 'ZERO_RESULTS') {
      throw Exception('Places API error: ${decoded['status']} ${decoded['error_message'] ?? ''}');
    }

    final predictions = (decoded['predictions'] as List<dynamic>? ?? [])
        .map((e) => PlacePrediction.fromJson(e as Map<String, dynamic>))
        .take(limit)
        .toList();
    return predictions;
  }

  /// Get Place Details (for a place_id) — returns lat/lng & a formatted address
  Future<PlaceDetails> getPlaceDetails(String placeId, {String? sessionToken}) async {
    final pid = Uri.encodeQueryComponent(placeId);
    final sb = StringBuffer()
      ..write('https://maps.googleapis.com/maps/api/place/details/json')
      ..write('?place_id=$pid')
      ..write('&key=$apiKey')
      ..write('&fields=place_id,formatted_address,geometry,name,address_component,adr_address')
      ..write(sessionToken != null ? '&sessiontoken=$sessionToken' : '');

    final url = Uri.parse(sb.toString());
    final resp = await _http.get(url);
    if (resp.statusCode != 200) {
      throw Exception('Place Details API error: ${resp.statusCode} ${resp.body}');
    }
    final decoded = json.decode(resp.body) as Map<String, dynamic>;
    if (decoded['status'] != 'OK') {
      throw Exception('Place Details API error: ${decoded['status']} ${decoded['error_message'] ?? ''}');
    }
    final result = decoded['result'] as Map<String, dynamic>;
    final geometry = result['geometry'] as Map<String, dynamic>?;
    final location = geometry?['location'] as Map<String, dynamic>?;

    return PlaceDetails(
      placeId: result['place_id'] as String?,
      name: result['name'] as String?,
      formattedAddress: result['formatted_address'] as String?,
      lat: (location != null) ? (location['lat'] as num).toDouble() : null,
      lng: (location != null) ? (location['lng'] as num).toDouble() : null,
      raw: result,
    );
  }

  /// Reverse geocode lat/lng to an address
  Future<List<GeocodingResult>> reverseGeocode(double lat, double lng, {String? language}) async {
    final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json?latlng=$lat,$lng&key=$apiKey${language != null ? "&language=$language" : ""}');
    final resp = await _http.get(url);
    if (resp.statusCode != 200) {
      throw Exception('Geocoding API error: ${resp.statusCode} ${resp.body}');
    }
    final decoded = json.decode(resp.body) as Map<String, dynamic>;
    if (decoded['status'] != 'OK' && decoded['status'] != 'ZERO_RESULTS') {
      throw Exception('Geocoding API error: ${decoded['status']} ${decoded['error_message'] ?? ''}');
    }
    final results = (decoded['results'] as List<dynamic>? ?? [])
        .map((e) => GeocodingResult.fromJson(e as Map<String, dynamic>))
        .toList();
    return results;
  }

  /// Dispose http client if you provided one
  void dispose() {
    try {
      _http.close();
    } catch (_) {}
  }
}

/// Simple models for Predictions / Details
class PlacePrediction {
  final String placeId;
  final String description;
  final String? mainText;
  final String? secondaryText;

  PlacePrediction({
    required this.placeId,
    required this.description,
    this.mainText,
    this.secondaryText,
  });

  factory PlacePrediction.fromJson(Map<String, dynamic> json) {
    final structured = json['structured_formatting'] as Map<String, dynamic>?;
    return PlacePrediction(
      placeId: json['place_id'] as String,
      description: json['description'] as String? ?? '',
      mainText: structured?['main_text'] as String?,
      secondaryText: structured?['secondary_text'] as String?,
    );
  }
}

class PlaceDetails {
  final String? placeId;
  final String? name;
  final String? formattedAddress;
  final double? lat;
  final double? lng;
  final Map<String, dynamic>? raw;

  PlaceDetails({
    this.placeId,
    this.name,
    this.formattedAddress,
    this.lat,
    this.lng,
    this.raw,
  });
}

class GeocodingResult {
  final String formattedAddress;
  final double? lat;
  final double? lng;
  final Map<String, dynamic> raw;

  GeocodingResult({
    required this.formattedAddress,
    required this.lat,
    required this.lng,
    required this.raw,
  });

  factory GeocodingResult.fromJson(Map<String, dynamic> json) {
    final geometry = json['geometry'] as Map<String, dynamic>?;
    final location = geometry?['location'] as Map<String, dynamic>?;
    return GeocodingResult(
      formattedAddress: json['formatted_address'] as String? ?? '',
      lat: location != null ? (location['lat'] as num).toDouble() : null,
      lng: location != null ? (location['lng'] as num).toDouble() : null,
      raw: json,
    );
  }
}