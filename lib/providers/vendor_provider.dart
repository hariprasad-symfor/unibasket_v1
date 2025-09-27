import 'package:flutter/material.dart';
import '../models/vendor_model.dart';

/// Simple Vendor provider to hold selected vendor and vendor list.
/// Replace with real fetching logic from Firestore / API.
class VendorProvider extends ChangeNotifier {
  final List<VendorModel> _vendors = [];
  VendorModel? _selectedVendor;
  bool _isLoading = false;

  List<VendorModel> get vendors => List.unmodifiable(_vendors);
  VendorModel? get selectedVendor => _selectedVendor;
  bool get isLoading => _isLoading;

  Future<void> loadVendors() async {
    _isLoading = true;
    notifyListeners();
    try {
      // TODO: Replace with real fetch
      await Future.delayed(const Duration(milliseconds: 800));
      // keep empty or seed with sample data
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setVendors(List<VendorModel> vendors) {
    _vendors.clear();
    _vendors.addAll(vendors);
    notifyListeners();
  }

  void selectVendor(VendorModel vendor) {
    _selectedVendor = vendor;
    notifyListeners();
  }

  void clearSelectedVendor() {
    _selectedVendor = null;
    notifyListeners();
  }
}