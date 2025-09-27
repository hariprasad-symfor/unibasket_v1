import 'package:flutter/material.dart';

/// Minimal Customer provider for customer-level state.
/// Expand this with subscriptions, addresses, etc.
class CustomerProvider extends ChangeNotifier {
  String? _customerId;
  bool _isLoading = false;

  String? get customerId => _customerId;
  bool get isLoading => _isLoading;

  void setCustomerId(String id) {
    _customerId = id;
    notifyListeners();
  }

  Future<void> loadCustomerData() async {
    _isLoading = true;
    notifyListeners();
    try {
      // TODO: fetch customer details
      await Future.delayed(const Duration(milliseconds: 700));
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}