// lib/features/vendor/screens/product_details_screen.dart
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/services/image_hosting.dart';
import '../../../core/utils/helpers.dart';
import '../../../widgets/common/custom_button.dart';

class ProductDetailsScreen extends StatefulWidget {
  final String vendorId;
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

/* ---------- JSON models ---------- */
class _Brand {
  final String name;
  final String logoUrl;
  final List<_BrandProduct> products;
  _Brand({required this.name, required this.logoUrl, required this.products});
  factory _Brand.fromMap(Map<String, dynamic> m) => _Brand(
    name: (m['brand'] ?? '').toString(),
    logoUrl: (m['logo_url'] ?? '').toString(),
    products: (m['products'] as List<dynamic>? ?? [])
        .map((e) => _BrandProduct.fromMap(Map<String, dynamic>.from(e)))
        .toList(),
  );
}

class _BrandProduct {
  final String name;
  final List<String> quantities;
  _BrandProduct({required this.name, required this.quantities});
  factory _BrandProduct.fromMap(Map<String, dynamic> m) => _BrandProduct(
    name: (m['name'] ?? '').toString(),
    quantities:
    (m['quantities'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
  );
}

/* ---------- Quantity line state (checkbox + price) ---------- */
class _QtyLine {
  final String label; // e.g. 500ml
  bool selected;
  String priceText; // edit field text
  _QtyLine({required this.label, this.selected = false, this.priceText = ''});

  Map<String, dynamic> toMap() => {
    'label': label,
    'price': double.tryParse(priceText) ?? 0.0,
  };
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  // Core state
  String? _category; // Milk, Curd, Water Can, Newspaper, Other
  List<_Brand> _brands = [];
  bool _loadingBrands = false;

  // Selections (JSON-driven flow)
  int? _selectedBrandIdx;
  int? _selectedProductIdx;

  // Multiple quantities (checkbox + price)
  List<_QtyLine> _qtyLines = [];

  // Custom brand toggle
  bool _useCustomBrand = false;

  // Inputs
  final _customNameController = TextEditingController(); // custom product name
  File? _image; // only for branded flow (optional)

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingData != null) {
      _prefillFromExisting(widget.existingData!);
    }
  }

  @override
  void dispose() {
    _customNameController.dispose();
    super.dispose();
  }

  /* -------------------- Prefill (Edit Mode) -------------------- */
  Future<void> _prefillFromExisting(Map<String, dynamic> d) async {
    // Category
    final cat = (d['category'] ?? d['tag'] ?? '').toString();
    if (cat.isNotEmpty) {
      _category = _normalizeCategory(cat);
      await _loadBrandsForCategory(_category!);
    }

    // Custom?
    _useCustomBrand = (d['isCustomBrand'] == true);

    // Build qty lines from new (quantities[]) or legacy single (quantityLabel + price)
    List<_QtyLine> parsed = [];
    if (d['quantities'] is List) {
      for (final q in (d['quantities'] as List)) {
        final m = Map<String, dynamic>.from(q as Map);
        final label = (m['label'] ?? '').toString();
        final price = (m['price'] is num) ? (m['price'] as num).toString() : (m['price']?.toString() ?? '');
        parsed.add(_QtyLine(label: label, selected: true, priceText: price));
      }
    } else {
      final label = (d['quantityLabel'] ?? d['quantity'] ?? '').toString();
      final price = d['price']?.toString() ?? '';
      if (label.isNotEmpty && price.isNotEmpty) {
        parsed.add(_QtyLine(label: label, selected: true, priceText: price));
      }
    }
    _qtyLines = parsed;

    if (!_useCustomBrand) {
      // Brand + product selections
      final brandName = (d['brand'] ?? '').toString();
      if (brandName.isNotEmpty) {
        _selectedBrandIdx = _brands.indexWhere((b) => b.name == brandName);
      }
      final baseProduct = _extractBaseProductName((d['productName'] ?? d['name'] ?? '').toString(), brandName);
      if (_selectedBrandIdx != null && _selectedBrandIdx! >= 0) {
        final idx = _brands[_selectedBrandIdx!].products.indexWhere((p) => p.name == baseProduct);
        if (idx >= 0) {
          _selectedProductIdx = idx;
          // If we came from legacy with only 1 quantity, but brand product has many, show all lines
          if (_qtyLines.isEmpty) {
            _qtyLines = _brands[_selectedBrandIdx!]
                .products[idx]
                .quantities
                .map((q) => _QtyLine(label: q))
                .toList();
          }
        }
      }
    } else {
      _customNameController.text = _extractBaseProductName(
        (d['productName'] ?? d['name'] ?? '').toString(),
        (d['brand'] ?? '').toString(),
      );
      // If no qty lines yet, seed defaults for category
      if (_qtyLines.isEmpty) _qtyLines = _defaultCustomQtyLinesFor(_category);
    }

    setState(() {});
  }

  String _extractBaseProductName(String full, String brand) {
    if (brand.isEmpty) return full;
    final prefix = '$brand ';
    return full.startsWith(prefix) ? full.substring(prefix.length) : full;
  }

  /* -------------------- Category & JSON -------------------- */
  String _normalizeCategory(String c) {
    final s = c.trim().toLowerCase();
    if (s.contains('milk')) return 'Milk';
    if (s.contains('curd')) return 'Curd';
    if (s.contains('water')) return 'Water Can';
    if (s.contains('paper')) return 'Newspaper';
    return 'Other';
  }

  String _jsonForCategory(String category) {
    switch (category) {
      case 'Milk':
        return 'lib/core/utils/milk_products.json';
      case 'Curd':
        return 'lib/core/utils/curd_products.json';
      case 'Water Can':
        return 'lib/core/utils/water_can_products.json';
      case 'Newspaper':
        return 'lib/core/utils/newspaper_products.json';
      case 'Other':
      default:
        return 'lib/core/utils/other_products.json';
    }
  }

  Future<void> _loadBrandsForCategory(String category) async {
    setState(() {
      _loadingBrands = true;
      _brands = [];
      _selectedBrandIdx = null;
      _selectedProductIdx = null;
      _qtyLines = [];
    });
    try {
      final raw = await rootBundle.loadString(_jsonForCategory(category));
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final arr = (map['brands'] as List<dynamic>? ?? []);
      _brands = arr.map((e) => _Brand.fromMap(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      _brands = [];
    } finally {
      if (mounted) setState(() => _loadingBrands = false);
    }
  }

  /* -------------------- Defaults for Custom flow -------------------- */
  List<_QtyLine> _defaultCustomQtyLinesFor(String? category) {
    if (category == 'Milk') {
      return [
        _QtyLine(label: '250ml'),
        _QtyLine(label: '500ml'),
        _QtyLine(label: '1L'),
      ];
    }
    if (category == 'Curd') {
      return [
        _QtyLine(label: '250g'),
        _QtyLine(label: '500g'),
        _QtyLine(label: '1KG'),
      ];
    }
    // Others → single "Standard" line (still lets vendor set a price)
    return [_QtyLine(label: 'Standard')];
  }

  /* -------------------- Image Picker (branded only) -------------------- */
  Future<void> _pickImage() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 82);
      if (picked != null) setState(() => _image = File(picked.path));
    } catch (_) {
      Helpers.showErrorSnackBar(context, 'Failed to pick image');
    }
  }

  /* -------------------- Submit -------------------- */
  Future<void> _submit() async {
    if (_category == null || _category!.isEmpty) {
      Helpers.showErrorSnackBar(context, 'Please select a Category');
      return;
    }

    // Resolve brand/product & quantities
    String brandName = '';
    String brandLogo = '';
    String baseProductName = ''; // unprefixed (for branded we combine later)

    if (_useCustomBrand) {
      if (_customNameController.text.trim().isEmpty) {
        Helpers.showErrorSnackBar(context, 'Enter your product name');
        return;
      }
      baseProductName = _customNameController.text.trim();
      if (_qtyLines.isEmpty) _qtyLines = _defaultCustomQtyLinesFor(_category);
    } else {
      if (_selectedBrandIdx == null) {
        Helpers.showErrorSnackBar(context, 'Please select a Brand');
        return;
      }
      if (_selectedProductIdx == null) {
        Helpers.showErrorSnackBar(context, 'Please select a Product');
        return;
      }
      final b = _brands[_selectedBrandIdx!];
      final p = b.products[_selectedProductIdx!];

      brandName = b.name;
      brandLogo = b.logoUrl;
      baseProductName = p.name;

      // If first time selecting a product (no qty lines yet), seed lines from JSON
      if (_qtyLines.isEmpty) {
        _qtyLines = p.quantities.map((q) => _QtyLine(label: q)).toList();
      }
    }

    // Collect selected quantities with valid price
    final selected = <Map<String, dynamic>>[];
    for (final q in _qtyLines) {
      if (q.selected) {
        final price = double.tryParse(q.priceText);
        if (price == null || price <= 0) {
          Helpers.showErrorSnackBar(context, 'Enter a valid price for "${q.label}"');
          return;
        }
        selected.add({'label': q.label, 'price': price});
      }
    }
    if (selected.isEmpty) {
      Helpers.showErrorSnackBar(context, 'Select at least one quantity and enter its price');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Image (only for branded)
      String imageUrl = widget.existingData?['image'] ?? '';
      if (!_useCustomBrand && _image != null) {
        imageUrl = await ImageHostingService.uploadToCloudinary(_image!, folder: 'products');
      }

      final productId = widget.existingProductId ?? const Uuid().v4();
      final nowIso = DateTime.now().toIso8601String();

      // Combined display name: "Brand + Product" (brand omitted for custom)
      final displayName = brandName.isNotEmpty ? '$brandName $baseProductName' : baseProductName;

      final data = <String, dynamic>{
        'productId': productId,
        'vendorId': widget.vendorId,

        'category': _category,
        'isCustomBrand': _useCustomBrand,

        'brand': brandName,
        'brandLogo': brandLogo,

        // Names
        'productName': displayName, // e.g. "Heritage Foods Toned Milk" OR "Farm Fresh Cow Milk"

        // Multiple quantities with price
        'quantities': selected, // [{label, price}]

        // Image (only relevant for branded)
        'image': _useCustomBrand ? '' : imageUrl,

        'isActive': true,
        'searchText': '${_category ?? ''} $displayName ${selected.map((e) => e['label']).join(" ")}'
            .trim()
            .toLowerCase(),

        'updatedAt': nowIso,
        if (widget.existingProductId == null) 'createdAt': nowIso,
      };

      // Write to vendor subcollection
      final vendorRef = FirebaseFirestore.instance
          .collection('vendors')
          .doc(widget.vendorId)
          .collection('products')
          .doc(productId);
      await vendorRef.set(data, SetOptions(merge: true));

      // Mirror to top-level products
      await FirebaseService.createProduct(productId, data);

      // Link id to vendor doc once on creation
      if (widget.existingProductId == null) {
        final vendorDocRef = FirebaseFirestore.instance.collection('vendors').doc(widget.vendorId);
        await vendorDocRef.set({
          'products': FieldValue.arrayUnion([productId]),
          'updatedAt': nowIso,
        }, SetOptions(merge: true));
      }

      if (!mounted) return;
      Helpers.showSuccessSnackBar(context, 'Product saved successfully');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      Helpers.showErrorSnackBar(context, 'Failed to save product: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /* -------------------- UI -------------------- */
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(widget.existingProductId == null ? 'Add Product' : 'Edit Product'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Category
              Text('Category*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _categoryPicker(),

              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('My own brand (custom product)'),
                value: _useCustomBrand,
                onChanged: (v) {
                  setState(() {
                    _useCustomBrand = v;
                    _image = null; // no image for custom
                    _selectedBrandIdx = null;
                    _selectedProductIdx = null;
                    _qtyLines = _defaultCustomQtyLinesFor(_category);
                  });
                },
              ),

              const SizedBox(height: 12),

              if (!_useCustomBrand) ...[
                // Brand grid (logos)
                Text('Select Brand*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _brandPicker(),

                const SizedBox(height: 16),

                if (_selectedBrandIdx != null) ...[
                  Text('Select Product*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  _productPicker(),
                ],

                const SizedBox(height: 16),

                if (_selectedBrandIdx != null && _selectedProductIdx != null) ...[
                  Text('Quantities & Prices*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  _quantitiesWithPricesSection(),
                ],

                const SizedBox(height: 16),

                // Optional image (branded only)
                Text('Product Image (optional)', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _imagePickerBox(),
              ] else ...[
                // Custom product name
                Text('Product Name*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _boxed(TextFormField(
                  controller: _customNameController,
                  decoration: const InputDecoration(border: InputBorder.none, hintText: 'e.g. Farm Fresh Cow Milk'),
                  validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
                )),

                const SizedBox(height: 16),
                Text('Quantities & Prices*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                _quantitiesWithPricesSection(),
              ],

              const SizedBox(height: 20),
              _summaryCard(),

              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: CustomButton(
                  text: widget.existingProductId == null ? 'Add' : 'Save',
                  onPressed: _submit,
                  isLoading: _isSubmitting,
                ),
              ),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ),
    );
  }

  /* -------------------- Widgets -------------------- */

  Widget _categoryPicker() {
    final cats = const ['Milk', 'Curd', 'Water Can', 'Newspaper', 'Other'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: cats.map((c) {
        final sel = _category == c;
        return ChoiceChip(
          label: Text(c),
          selected: sel,
          onSelected: (_) async {
            setState(() {
              _category = c;
              _selectedBrandIdx = null;
              _selectedProductIdx = null;
              _qtyLines = _useCustomBrand ? _defaultCustomQtyLinesFor(c) : [];
            });
            if (!_useCustomBrand) {
              await _loadBrandsForCategory(c);
            }
          },
          selectedColor: AppColors.primary.withOpacity(0.14),
          labelStyle: TextStyle(
            color: sel ? AppColors.primary : Colors.black87,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
          ),
          side: BorderSide(color: sel ? AppColors.primary : Colors.black26),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        );
      }).toList(),
    );
  }

  Widget _brandPicker() {
    if (_category == null) {
      return _placeholderCard('Pick a category to see brands');
    }
    if (_loadingBrands) {
      return const Center(
        child: Padding(padding: EdgeInsets.symmetric(vertical: 24), child: CircularProgressIndicator()),
      );
    }
    if (_brands.isEmpty) {
      return _placeholderCard('No brand data found for $_category');
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _brands.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.9,
      ),
      itemBuilder: (_, i) {
        final b = _brands[i];
        final sel = _selectedBrandIdx == i;
        return InkWell(
          onTap: () {
            setState(() {
              _selectedBrandIdx = i;
              _selectedProductIdx = null;
              _qtyLines = [];
            });
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: sel ? AppColors.primary : Colors.grey.shade200, width: sel ? 1.5 : 1),
              borderRadius: BorderRadius.circular(12),
              boxShadow: sel ? [const BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3))] : null,
            ),
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: b.logoUrl.isEmpty
                      ? const Icon(Icons.image_not_supported_outlined, size: 32, color: Colors.black38)
                      : Image.network(b.logoUrl, fit: BoxFit.contain),
                ),
                const SizedBox(height: 8),
                Text(
                  b.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: sel ? AppColors.primary : Colors.black87,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _productPicker() {
    final products = _brands[_selectedBrandIdx!].products;
    if (products.isEmpty) return _placeholderCard('No products for this brand');

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(products.length, (i) {
        final p = products[i];
        final sel = _selectedProductIdx == i;
        return ChoiceChip(
          label: Text(p.name),
          selected: sel,
          onSelected: (_) {
            setState(() {
              _selectedProductIdx = i;
              // Seed qty lines fresh from this product
              _qtyLines = p.quantities.map((q) => _QtyLine(label: q)).toList();
            });
          },
          selectedColor: AppColors.primary.withOpacity(0.14),
          labelStyle: TextStyle(
            color: sel ? AppColors.primary : Colors.black87,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
          ),
          side: BorderSide(color: sel ? AppColors.primary : Colors.black26),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        );
      }),
    );
  }

  Widget _quantitiesWithPricesSection() {
    if (_qtyLines.isEmpty) {
      return _placeholderCard('No quantities available');
    }
    return Column(
      children: List.generate(_qtyLines.length, (i) {
        final line = _qtyLines[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Checkbox(
                value: line.selected,
                onChanged: (v) => setState(() => line.selected = v ?? false),
              ),
              Expanded(
                child: Text(line.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 110,
                child: TextField(
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixText: '₹ ',
                    hintText: 'Price',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => line.priceText = v.trim(),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _imagePickerBox() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 140,
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: _image != null
            ? ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(_image!, fit: BoxFit.cover, width: double.infinity),
        )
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
    );
  }

  Widget _summaryCard() {
    // Build preview text
    String title = '';
    String subtitle = '';
    if (_useCustomBrand) {
      title = _customNameController.text.trim();
      subtitle = _category ?? '';
    } else {
      final brand = (_selectedBrandIdx != null && _selectedBrandIdx! >= 0) ? _brands[_selectedBrandIdx!].name : '';
      final product =
      (_selectedProductIdx != null && _selectedProductIdx! >= 0) ? _brands[_selectedBrandIdx!].products[_selectedProductIdx!].name : '';
      title = brand.isNotEmpty ? '$brand $product' : product;
      subtitle = (_category ?? '');
    }

    final selectedLines = _qtyLines.where((q) => q.selected && (double.tryParse(q.priceText) ?? 0) > 0).toList();
    if (title.isEmpty && selectedLines.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              height: 54,
              width: 54,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.inventory_2, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title.isNotEmpty) Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2.0),
                    child: Text(subtitle, style: const TextStyle(color: Colors.black54)),
                  ),
                if (selectedLines.isNotEmpty) const SizedBox(height: 6),
                if (selectedLines.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: selectedLines
                        .map((q) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${q.label} • ₹${q.priceText}',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
                    ))
                        .toList(),
                  ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  /* -------------------- Small helpers -------------------- */

  Widget _boxed(Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget _placeholderCard(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Text(text, style: const TextStyle(color: Colors.black54)),
    );
  }
}