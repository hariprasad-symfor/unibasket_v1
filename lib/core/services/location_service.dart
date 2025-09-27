
// core/services/location_service.dart
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:math';
// Import this for address geocoding
import 'package:geocoding/geocoding.dart';

class LocationService {
  static Future<bool> requestLocationPermission() async {
    LocationPermission permission = await Geolocator.checkPermission();
    
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return false;
    }
    
    return true;
  }

  static Future<Position?> getCurrentLocation() async {
    try {
      bool hasPermission = await requestLocationPermission();
      if (!hasPermission) {
        throw Exception('Location permission denied');
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled');
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      return position;
    } catch (e) {
      print('Error getting location: $e');
      return null;
    }
  }

  static Future<double> calculateDistance({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) async {
    return Geolocator.distanceBetween(lat1, lon1, lat2, lon2) / 1000; // Convert to km
  }

  static double calculateDistanceInKm({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    return Geolocator.distanceBetween(lat1, lon1, lat2, lon2) / 1000;
  }

  static Future<List<Map<String, dynamic>>> findNearbyVendors({
    required double userLat,
    required double userLon,
    required List<Map<String, dynamic>> vendors,
    double maxDistanceKm = 10.0,
  }) async {
    List<Map<String, dynamic>> nearbyVendors = [];

    for (var vendor in vendors) {
      if (vendor['address'] != null && 
          vendor['address']['latitude'] != null && 
          vendor['address']['longitude'] != null) {
        
        double distance = calculateDistanceInKm(
          lat1: userLat,
          lon1: userLon,
          lat2: vendor['address']['latitude'],
          lon2: vendor['address']['longitude'],
        );

        if (distance <= maxDistanceKm) {
          vendor['distance'] = distance;
          nearbyVendors.add(vendor);
        }
      }
    }

    // Sort by distance
    nearbyVendors.sort((a, b) => a['distance'].compareTo(b['distance']));
    
    return nearbyVendors;
  }

  static Future<Map<String, double>?> getCoordinatesFromAddress(String address) async {
    try {
      List<Location> locations = await locationFromAddress(address);
      if (locations.isNotEmpty) {
        return {
          'latitude': locations.first.latitude,
          'longitude': locations.first.longitude,
        };
      }
    } catch (e) {
      print('Error getting coordinates from address: $e');
    }
    return null;
  }

  static Future<String?> getAddressFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks.first;
        return '${place.street}, ${place.locality}, ${place.administrativeArea}, ${place.postalCode}';
      }
    } catch (e) {
      print('Error getting address from coordinates: $e');
    }
    return null;
  }

  static bool isWithinServiceRadius({
    required double vendorLat,
    required double vendorLon,
    required double customerLat,
    required double customerLon,
    required double serviceRadiusKm,
  }) {
    double distance = calculateDistanceInKm(
      lat1: vendorLat,
      lon1: vendorLon,
      lat2: customerLat,
      lon2: customerLon,
    );
    
    return distance <= serviceRadiusKm;
  }

  static Future<Position?> getLastKnownPosition() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (e) {
      print('Error getting last known position: $e');
      return null;
    }
  }

  static Stream<Position> getPositionStream() {
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 100, // Update every 100 meters
    );
    
    return Geolocator.getPositionStream(locationSettings: locationSettings);
  }

  static Future<bool> openLocationSettings() async {
    return await Geolocator.openLocationSettings();
  }

  static Future<bool> openAppSettings() async {
    return await Geolocator.openAppSettings();
  }

  // Utility method to format distance for display
  static String formatDistance(double distanceKm) {
    if (distanceKm < 1) {
      return '${(distanceKm * 1000).round()} m';
    } else {
      return '${distanceKm.toStringAsFixed(1)} km';
    }
  }

  // Check if location services are enabled
  static Future<bool> isLocationServiceEnabled() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  // Get location permission status
  static Future<LocationPermission> getLocationPermissionStatus() async {
    return await Geolocator.checkPermission();
  }

  // Calculate estimated delivery time based on distance
  static int calculateEstimatedDeliveryTime(double distanceKm) {
    // Assuming average speed of 20 km/h for local delivery
    const double averageSpeedKmh = 20.0;
    double timeInHours = distanceKm / averageSpeedKmh;
    int timeInMinutes = (timeInHours * 60).round();
    
    // Minimum 15 minutes, maximum 60 minutes
    return timeInMinutes.clamp(15, 60);
  }

  // Generate delivery route waypoints (simplified)
  static List<Map<String, double>> generateRouteWaypoints({
    required double startLat,
    required double startLon,
    required List<Map<String, double>> deliveryPoints,
  }) {
    List<Map<String, double>> waypoints = [
      {'latitude': startLat, 'longitude': startLon}
    ];
    
    // Simple nearest neighbor algorithm for route optimization
    List<Map<String, double>> remainingPoints = List.from(deliveryPoints);
    double currentLat = startLat;
    double currentLon = startLon;
    
    while (remainingPoints.isNotEmpty) {
      double minDistance = double.infinity;
      int nearestIndex = 0;
      
      for (int i = 0; i < remainingPoints.length; i++) {
        double distance = calculateDistanceInKm(
          lat1: currentLat,
          lon1: currentLon,
          lat2: remainingPoints[i]['latitude']!,
          lon2: remainingPoints[i]['longitude']!,
        );
        
        if (distance < minDistance) {
          minDistance = distance;
          nearestIndex = i;
        }
      }
      
      Map<String, double> nearestPoint = remainingPoints.removeAt(nearestIndex);
      waypoints.add(nearestPoint);
      currentLat = nearestPoint['latitude']!;
      currentLon = nearestPoint['longitude']!;
    }
    
    return waypoints;
  }
}

