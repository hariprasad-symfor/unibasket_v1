// core/utils/validators.dart
class Validators {
  // Phone number validation
  static String? validatePhoneNumber(String? value) {
    if (value == null || value.isEmpty) {
      return 'Phone number is required';
    }

    // Remove all non-digit characters
    String cleanedValue = value.replaceAll(RegExp(r'[^\d]'), '');

    // Check if it's a valid Indian phone number
    if (cleanedValue.length == 10) {
      // Indian mobile numbers start with 6, 7, 8, or 9
      if (RegExp(r'^[6-9]\d{9}$').hasMatch(cleanedValue)) {
        return null;
      }
    } else if (cleanedValue.length == 12 && cleanedValue.startsWith('91')) {
      // With country code
      String withoutCountryCode = cleanedValue.substring(2);
      if (RegExp(r'^[6-9]\d{9}$').hasMatch(withoutCountryCode)) {
        return null;
      }
    }

    return 'Please enter a valid phone number';
  }

  // Email validation
  static String? validateEmail(String? value) {
    if (value == null || value.isEmpty) {
      return 'Email is required';
    }

    if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
      return 'Please enter a valid email address';
    }

    return null;
  }

  // Name validation
  static String? validateName(String? value) {
    if (value == null || value.isEmpty) {
      return 'Name is required';
    }

    if (value.trim().length < 2) {
      return 'Name must be at least 2 characters long';
    }

    if (!RegExp(r'^[a-zA-Z\s]+$').hasMatch(value.trim())) {
      return 'Name can only contain letters and spaces';
    }

    return null;
  }

  // Required field validation
  static String? validateRequired(String? value, String fieldName) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  // Business name validation
  static String? validateBusinessName(String? value) {
    if (value == null || value.isEmpty) {
      return 'Business name is required';
    }

    if (value.trim().length < 3) {
      return 'Business name must be at least 3 characters long';
    }

    if (value.trim().length > 50) {
      return 'Business name must be less than 50 characters';
    }

    return null;
  }

  // Description validation
  static String? validateDescription(String? value) {
    if (value == null || value.isEmpty) {
      return 'Description is required';
    }

    if (value.trim().length < 10) {
      return 'Description must be at least 10 characters long';
    }

    if (value.trim().length > 200) {
      return 'Description must be less than 200 characters';
    }

    return null;
  }

  // Address validation
  static String? validateAddress(String? value) {
    if (value == null || value.isEmpty) {
      return 'Address is required';
    }

    if (value.trim().length < 10) {
      return 'Please enter a complete address';
    }

    return null;
  }

  // Pincode validation (Indian)
  static String? validatePincode(String? value) {
    if (value == null || value.isEmpty) {
      return 'Pincode is required';
    }

    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      return 'Please enter a valid 6-digit pincode';
    }

    return null;
  }

  // Price validation
  static String? validatePrice(String? value) {
    if (value == null || value.isEmpty) {
      return 'Price is required';
    }

    double? price = double.tryParse(value);
    if (price == null) {
      return 'Please enter a valid price';
    }

    if (price <= 0) {
      return 'Price must be greater than 0';
    }

    if (price > 10000) {
      return 'Price seems too high. Please check.';
    }

    return null;
  }

  // Quantity validation
  static String? validateQuantity(String? value) {
    if (value == null || value.isEmpty) {
      return 'Quantity is required';
    }

    int? quantity = int.tryParse(value);
    if (quantity == null) {
      return 'Please enter a valid quantity';
    }

    if (quantity <= 0) {
      return 'Quantity must be greater than 0';
    }

    if (quantity > 100) {
      return 'Quantity seems too high. Please check.';
    }

    return null;
  }

  // OTP validation
  static String? validateOTP(String? value) {
    if (value == null || value.isEmpty) {
      return 'OTP is required';
    }

    if (value.length != 6) {
      return 'OTP must be 6 digits';
    }

    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      return 'OTP can only contain numbers';
    }

    return null;
  }

  // Password validation (if needed for admin)
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }

    if (value.length < 8) {
      return 'Password must be at least 8 characters long';
    }

    if (!RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)').hasMatch(value)) {
      return 'Password must contain at least one uppercase letter, one lowercase letter, and one number';
    }

    return null;
  }

  // Product name validation
  static String? validateProductName(String? value) {
    if (value == null || value.isEmpty) {
      return 'Product name is required';
    }

    if (value.trim().length < 2) {
      return 'Product name must be at least 2 characters long';
    }

    if (value.trim().length > 30) {
      return 'Product name must be less than 30 characters';
    }

    return null;
  }

  // Message validation
  static String? validateMessage(String? value) {
    if (value == null || value.isEmpty) {
      return 'Message is required';
    }

    if (value.trim().length < 5) {
      return 'Message must be at least 5 characters long';
    }

    if (value.trim().length > 500) {
      return 'Message must be less than 500 characters';
    }

    return null;
  }

  // Rating validation
  static String? validateRating(double? value) {
    if (value == null) {
      return 'Rating is required';
    }

    if (value < 1 || value > 5) {
      return 'Rating must be between 1 and 5';
    }

    return null;
  }

  // Service radius validation
  static String? validateServiceRadius(double? value) {
    if (value == null) {
      return 'Service radius is required';
    }

    if (value < 1 || value > 20) {
      return 'Service radius must be between 1 and 20 km';
    }

    return null;
  }

  // Time validation
  static String? validateTime(String? value) {
    if (value == null || value.isEmpty) {
      return 'Time is required';
    }

    if (!RegExp(r'^([0-1]?[0-9]|2[0-3]):[0-5][0-9]$').hasMatch(value)) {
      return 'Please enter time in HH:MM format';
    }

    return null;
  }

  // Date validation
  static String? validateDate(DateTime? value) {
    if (value == null) {
      return 'Date is required';
    }

    if (value.isBefore(DateTime.now().subtract(const Duration(days: 1)))) {
      return 'Date cannot be in the past';
    }

    return null;
  }

  // Custom validation for multiple selections
  static String? validateMultipleSelection(
    List<dynamic>? values,
    String fieldName,
  ) {
    if (values == null || values.isEmpty) {
      return 'Please select at least one $fieldName';
    }

    return null;
  }

  // Bank account validation (if needed for payments)
  static String? validateBankAccount(String? value) {
    if (value == null || value.isEmpty) {
      return 'Bank account number is required';
    }

    if (value.length < 9 || value.length > 18) {
      return 'Bank account number must be between 9 and 18 digits';
    }

    if (!RegExp(r'^\d+$').hasMatch(value)) {
      return 'Bank account number can only contain digits';
    }

    return null;
  }

  // IFSC code validation
  static String? validateIFSC(String? value) {
    if (value == null || value.isEmpty) {
      return 'IFSC code is required';
    }

    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(value.toUpperCase())) {
      return 'Please enter a valid IFSC code';
    }

    return null;
  }

  // UPI ID validation
  static String? validateUPI(String? value) {
    if (value == null || value.isEmpty) {
      return 'UPI ID is required';
    }

    if (!RegExp(r'^[\w\.-]+@[\w\.-]+$').hasMatch(value)) {
      return 'Please enter a valid UPI ID';
    }

    return null;
  }
}
