// lib/models/vendor_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class DeliverySlot {
  final bool enabled;
  final String startTime; // e.g. "06:00"
  final String endTime;   // e.g. "09:00"

  const DeliverySlot({
    required this.enabled,
    required this.startTime,
    required this.endTime,
  });

  factory DeliverySlot.fromJson(dynamic json) {
    if (json == null) {
      return const DeliverySlot(enabled: false, startTime: '', endTime: '');
    }
    if (json is DeliverySlot) return json;

    if (json is Map<String, dynamic> || json is Map) {
      final Map m = json as Map;
      return DeliverySlot(
        enabled: (m['enabled'] is bool)
            ? m['enabled'] as bool
            : (m['enabled'] is num
            ? (m['enabled'] as num) != 0
            : (m['enabled']?.toString().toLowerCase() == 'true')),
        startTime: (m['startTime'] ?? m['start_time'] ?? '').toString(),
        endTime: (m['endTime'] ?? m['end_time'] ?? '').toString(),
      );
    }

    return const DeliverySlot(enabled: false, startTime: '', endTime: '');
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'startTime': startTime,
    'endTime': endTime,
  };

  dynamic operator [](String key) {
    switch (key) {
      case 'enabled':
        return enabled;
      case 'startTime':
      case 'start_time':
        return startTime;
      case 'endTime':
      case 'end_time':
        return endTime;
      default:
        return null;
    }
  }

  @override
  String toString() => 'DeliverySlot(enabled: $enabled, start: $startTime, end: $endTime)';
}

class VendorModel {
  final String id;                 // Firestore doc id
  final String vendorId;           // mirrors field stored in doc
  final String userId;
  final String shopName;           // primary display name
  final String businessType;
  final String email;
  final String website;
  final String phone;
  final String description;        // NEW: persisted description
  final Map<String, dynamic> timings;           // open/close + raw fields
  final Map<String, String> images;             // inside/outside
  final Map<String, DeliverySlot> deliverySlots; // e.g. morning/evening/custom
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double? distance;          // computed client-side
  final List<String> workingDays;

  VendorModel({
    required this.id,
    this.vendorId = '',
    this.userId = '',
    this.shopName = '',
    this.businessType = '',
    this.email = '',
    this.website = '',
    this.phone = '',
    this.description = '',        // <-- added
    Map<String, dynamic>? timings,
    Map<String, String>? images,
    Map<String, DeliverySlot>? deliverySlots,
    this.isActive = true,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.distance,
    List<String>? workingDays,
  })  : timings = timings ?? const {},
        images = images ?? const {},
        deliverySlots = deliverySlots ?? const {},
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        workingDays = workingDays ?? const [];

  factory VendorModel.fromDocument(DocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? {};
    return VendorModel.fromJson(data, id: doc.id);
  }

  factory VendorModel.fromJson(Map<String, dynamic> json, {required String id}) {
    // deliverySlots
    final Map<String, DeliverySlot> slots = {};
    final rawSlots = json['deliverySlots'];
    if (rawSlots is Map) {
      rawSlots.forEach((key, value) {
        try {
          slots[key.toString()] = DeliverySlot.fromJson(value);
        } catch (_) {}
      });
    }

    // images
    final imagesMap = <String, String>{};
    if (json['images'] is Map) {
      (json['images'] as Map).forEach((k, v) {
        imagesMap[k.toString()] = (v ?? '').toString();
      });
    }

    final parsedCreated = _parseDate(json['createdAt']);
    final parsedUpdated = _parseDate(json['updatedAt']);

    return VendorModel(
      id: id,
      vendorId: (json['vendorId'] ?? json['vendor_id'] ?? id).toString(),
      userId: (json['userId'] ?? '').toString(),
      shopName: (json['shopName'] ?? json['businessName'] ?? '').toString(),
      businessType: (json['businessType'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      website: (json['website'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      description: (json['description'] ?? '').toString(), // <-- added
      timings: (json['timings'] is Map) ? Map<String, dynamic>.from(json['timings']) : {},
      images: imagesMap,
      deliverySlots: slots,
      isActive: json['isActive'] is bool
          ? json['isActive'] as bool
          : (json['isActive']?.toString().toLowerCase() == 'true'),
      createdAt: parsedCreated,
      updatedAt: parsedUpdated,
      distance: (json['distance'] is num)
          ? (json['distance'] as num).toDouble()
          : (json['distance'] is String ? double.tryParse(json['distance']) : null),
      workingDays: (json['workingDays'] is List)
          ? List<String>.from((json['workingDays'] as List).map((e) => e.toString()))
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'vendorId': vendorId,
      'userId': userId,
      'shopName': shopName,
      'businessType': businessType,
      'email': email,
      'website': website,
      'phone': phone,
      'description': description, // <-- added
      'timings': timings,
      'images': images,
      'deliverySlots': deliverySlots.map((k, v) => MapEntry(k, v.toJson())),
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'workingDays': workingDays,
      if (distance != null) 'distance': distance,
    };
  }

  // Back-compat: some places used businessName; keep a convenience getter.
  String get businessName => shopName;

  // Prefer inside then outside
  String? get profileImage {
    if (images.containsKey('inside') && images['inside']!.isNotEmpty) return images['inside'];
    if (images.containsKey('outside') && images['outside']!.isNotEmpty) return images['outside'];
    return null;
  }

  VendorModel copyWith({
    String? id,
    String? vendorId,
    String? userId,
    String? shopName,
    String? businessType,
    String? email,
    String? website,
    String? phone,
    String? description, // <-- added
    Map<String, dynamic>? timings,
    Map<String, String>? images,
    Map<String, DeliverySlot>? deliverySlots,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    double? distance,
    List<String>? workingDays,
  }) {
    return VendorModel(
      id: id ?? this.id,
      vendorId: vendorId ?? this.vendorId,
      userId: userId ?? this.userId,
      shopName: shopName ?? this.shopName,
      businessType: businessType ?? this.businessType,
      email: email ?? this.email,
      website: website ?? this.website,
      phone: phone ?? this.phone,
      description: description ?? this.description, // <-- added
      timings: timings ?? this.timings,
      images: images ?? this.images,
      deliverySlots: deliverySlots ?? this.deliverySlots,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      distance: distance ?? this.distance,
      workingDays: workingDays ?? this.workingDays,
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }

  String get distanceText => distance != null ? '${distance!.toStringAsFixed(1)} km' : '—';

  @override
  String toString() => 'VendorModel(id: $id, shopName: $shopName, type: $businessType, distance: $distance)';
}