
// models/product_model.dart
class ProductModel {
  final String id;
  final String name;
  final String description;
  final String category;
  final String unit;
  final double pricePerUnit;
  bool isAvailable;
  final String? image;

  ProductModel({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.unit,
    required this.pricePerUnit,
    this.isAvailable = true,
    this.image,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'category': category,
      'unit': unit,
      'pricePerUnit': pricePerUnit,
      'isAvailable': isAvailable,
      'image': image,
    };
  }

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'],
      name: json['name'],
      description: json['description'],
      category: json['category'],
      unit: json['unit'],
      pricePerUnit: json['pricePerUnit'].toDouble(),
      isAvailable: json['isAvailable'] ?? true,
      image: json['image'],
    );
  }
}

