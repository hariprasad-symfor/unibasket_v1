// features/vendor/screens/product_details_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/services/image_hosting.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../widgets/common/custom_text_field.dart';
import '../../../core/utils/helpers.dart';

class ProductDetailsScreen extends StatefulWidget {
  /// vendorId (required) - current vendor's document id
  final String vendorId;

  /// If editing an existing product, pass its id and data
  final String? existingProductId;
  final Map<String, dynamic>? existingData;

  const ProductDetailsScreen({
    super.key,
    required this.vendorId,
    this.existingProductId,
    this.existingData,
  });

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _productNameController = TextEditingController();
  final _packSizeController = TextEditingController();
  final _priceController = TextEditingController();
  final _quantityController = TextEditingController();
  final _descriptionController = TextEditingController();

  // Dropdown selections
  String? _selectedType; // e.g. Dairy/Grocery/Other

  // unit chips
  String _selectedUnit = 'L'; // L, KG, Num

  // image
  File? _image;
  final ImagePicker _picker = ImagePicker();

  bool _isSubmitting = false;

  // Type options as requested
  final List<String> _typeOptions = ['Dairy', 'Grocery', 'Other'];

  @override
  void initState() {
    super.initState();
    if (widget.existingData != null) {
      final d = widget.existingData!;
      _productNameController.text = (d['name'] ?? d['category'] ?? '') as String;
      _selectedType = d['type'] ?? null;
      _packSizeController.text = d['packSize']?.toString() ?? '';
      _priceController.text = (d['price'] != null) ? d['price'].toString() : '';
      _quantityController.text = (d['quantity'] != null) ? d['quantity'].toString() : '';
      _selectedUnit = d['unit'] ?? _selectedUnit;
      _descriptionController.text = d['description'] ?? '';
    }
  }

  @override
  void dispose() {
    _productNameController.dispose();
    _packSizeController.dispose();
    _priceController.dispose();
    _quantityController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (picked != null) {
        setState(() => _image = File(picked.path));
      }
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Failed to pick image');
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_productNameController.text.trim().isEmpty) {
      Helpers.showErrorSnackBar(context, 'Please enter product name');
      return;
    }
    if (_selectedType == null) {
      Helpers.showErrorSnackBar(context, 'Please select Type');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // 1) upload image if provided
      String imageUrl = widget.existingData?['image'] ?? '';
      if (_image != null) {
        imageUrl = await ImageHostingService.uploadToCloudinary(_image!, folder: 'products');
      }

      // 2) build product object
      final productId = widget.existingProductId ?? const Uuid().v4();
      final Map<String, dynamic> productObj = {
        'productId': productId,
        'vendorId': widget.vendorId,
        'name': _productNameController.text.trim(),
        'category': _productNameController.text.trim(),
        'type': _selectedType,
        'packSize': _packSizeController.text.trim(),
        'price': double.tryParse(_priceController.text.trim()) ?? 0.0,
        'quantity': double.tryParse(_quantityController.text.trim()) ?? 0.0,
        'unit': _selectedUnit,
        'description': _descriptionController.text.trim(),
        'image': imageUrl,
        'isActive': true,
        'updatedAt': DateTime.now().toIso8601String(),
        if (widget.existingProductId == null) 'createdAt': DateTime.now().toIso8601String(),
      };

      final vendorProductsRef = FirebaseFirestore.instance
          .collection('vendors')
          .doc(widget.vendorId)
          .collection('products')
          .doc(productId);

      // Save in vendor subcollection
      await vendorProductsRef.set(productObj, SetOptions(merge: true));

      // Also create/update top-level products collection for global queries (optional but useful)
      await FirebaseService.createProduct(productId, productObj);

      // If this is a newly created product, also add its id to vendor document's products array for quick reference
      if (widget.existingProductId == null) {
        final vendorDocRef = FirebaseFirestore.instance.collection('vendors').doc(widget.vendorId);
        await vendorDocRef.set({
          'products': FieldValue.arrayUnion([productId]),
          'updatedAt': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true));
      }

      Helpers.showSuccessSnackBar(context, 'Product saved successfully');
      if (mounted) Navigator.of(context).pop(); // back to products list
    } on FirebaseException catch (e) {
      Helpers.showErrorSnackBar(context, 'Failed to save product: ${e.message ?? e.toString()}');
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Failed to save product: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildDropdown({
    required String label,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: DropdownButtonFormField<String>(
            value: value,
            decoration: const InputDecoration(border: InputBorder.none),
            items: items.map((it) => DropdownMenuItem(value: it, child: Text(it))).toList(),
            onChanged: onChanged,
            validator: (v) => v == null || v.isEmpty ? 'Required' : null,
          ),
        ),
      ],
    );
  }

  Widget _buildUnitChips() {
    final units = ['L', 'KG', 'Num'];
    return Wrap(
      spacing: 8,
      children: units.map((u) {
        final selected = _selectedUnit == u;
        return ChoiceChip(
          label: Text(u),
          selected: selected,
          onSelected: (_) {
            setState(() => _selectedUnit = u);
          },
          selectedColor: AppColors.primary.withOpacity(0.14),
          backgroundColor: Colors.grey.shade100,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          labelStyle: TextStyle(color: selected ? AppColors.primary : Colors.black87),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(12);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: () => Navigator.of(context).maybePop()),
        title: Text(widget.existingProductId == null ? 'Product Details' : 'Edit Product'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Product name (text field instead of dropdown)
                Text('Product Name*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: TextFormField(
                    controller: _productNameController,
                    decoration: const InputDecoration(border: InputBorder.none, hintText: 'e.g. Fresh Milk'),
                    validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
                  ),
                ),
                const SizedBox(height: 16),

                // Type dropdown
                _buildDropdown(
                  label: 'Type*',
                  value: _selectedType,
                  items: _typeOptions,
                  onChanged: (v) => setState(() => _selectedType = v),
                ),
                const SizedBox(height: 16),

                // Quantity and unit chips
                Text('Quantity*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: radius, border: Border.all(color: Colors.grey.shade200)),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _quantityController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(border: InputBorder.none, hintText: 'Quantity (e.g. 1.5)'),
                          validator: (v) {
                            final t = v?.trim() ?? '';
                            if (t.isEmpty) return 'Required';
                            if (double.tryParse(t) == null) return 'Enter valid number';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      _buildUnitChips(),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Pricing row: pack size + price
                Text('Pricing*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: radius, border: Border.all(color: Colors.grey.shade200)),
                        child: TextFormField(
                          controller: _packSizeController,
                          decoration: const InputDecoration(border: InputBorder.none, hintText: '(e.g. 1/2)'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: radius, border: Border.all(color: Colors.grey.shade200)),
                        child: Row(
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(right: 8.0),
                              child: Text('₹', style: TextStyle(fontSize: 16)),
                            ),
                            Expanded(
                              child: TextFormField(
                                controller: _priceController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(border: InputBorder.none, hintText: 'Price'),
                                validator: (v) {
                                  final t = v?.trim() ?? '';
                                  if (t.isEmpty) return 'Required';
                                  if (double.tryParse(t) == null) return 'Enter valid price';
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Optional description
                Text('Description', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _descriptionController,
                  hintText: 'Short description (optional)',
                  maxLines: 3,
                ),

                const SizedBox(height: 16),

                // Image picker tile
                Text('Product Image', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    height: 140,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: _image != null
                        ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(_image!, fit: BoxFit.cover, width: double.infinity))
                        : (widget.existingData != null && (widget.existingData!['image'] as String?)?.isNotEmpty == true)
                        ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(widget.existingData!['image'], fit: BoxFit.cover, width: double.infinity))
                        : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.camera_alt_outlined, size: 36, color: Colors.grey),
                          SizedBox(height: 8),
                          Text('Add product image'),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // Add / Save button
                SizedBox(
                  width: double.infinity,
                  child: CustomButton(
                    text: widget.existingProductId == null ? 'Add' : 'Save',
                    onPressed: _submit,
                    isLoading: _isSubmitting,
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}