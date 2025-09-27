// lib/providers/auth_provider.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/services/firebase_service.dart';

/// AuthProvider wired to FirebaseService (phone OTP flow).
/// - sendOtp(phone) -> returns verificationId ('' means auto-verified & signed-in)
/// - verifyOtp(otp) -> verifies using stored verificationId (or throws)
/// - signOut() -> signs out
class AuthProvider extends ChangeNotifier {
  String? _userId;
  bool _isLoading = false;
  String? _errorMessage;
  String? _verificationId;
  bool _isVendor = false;

  String? get userId => _userId;
  bool get isAuthenticated => _userId != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isVendor => _isVendor;

  /// Optional: expose Firebase auth state stream
  Stream<User?> authStateChanges() => FirebaseService.authStateChanges();

  AuthProvider() {
    // initialize from current firebase user if present
    final u = FirebaseService.getCurrentUser();
    if (u != null) {
      _userId = u.uid;
    }
  }

  void setIsVendor(bool v) {
    _isVendor = v;
    notifyListeners();
  }

  /// Send OTP to [phoneNumber].
  /// Returns the verificationId (string).
  /// If auto-verification happened and user is signed in, the returned value may be ''.
  /// Throws on error.
  Future<String> sendOtp(String phoneNumber, {bool isVendor = false}) async {
    _isLoading = true;
    _errorMessage = null;
    _isVendor = isVendor;
    notifyListeners();

    try {
      final verificationId = await FirebaseService.sendOTP(phoneNumber);
      _verificationId = verificationId;
      // If verificationId is empty string, firebase auto-signed in (Android auto verify)
      if (verificationId.isEmpty) {
        final user = FirebaseService.getCurrentUser();
        if (user != null) {
          _userId = user.uid;
          // ensure user doc exists
          final doc = await FirebaseService.getUser(user.uid);
          if (!doc.exists) {
            await FirebaseService.createUser(user.uid, {
              'userId': user.uid,
              'phone': user.phoneNumber ?? phoneNumber,
              'name': user.displayName ?? '',
              'userType': _isVendor ? 'vendor' : 'customer',
              'isActive': true,
              'createdAt': DateTime.now().toIso8601String(),
            });
          }
        }
      }
      _isLoading = false;
      notifyListeners();
      return verificationId;
    } on FirebaseAuthException catch (e) {
      _isLoading = false;
      _errorMessage = e.message;
      notifyListeners();
      rethrow;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  /// Verify OTP [smsCode] using stored verificationId (or throw if missing).
  /// Returns true on success.
  Future<bool> verifyOtp(String smsCode, {String? verificationIdFromUi, bool isVendor = false}) async {
    _isLoading = true;
    _errorMessage = null;
    _isVendor = isVendor;
    notifyListeners();

    final vid = verificationIdFromUi ?? _verificationId;
    if (vid == null || vid.isEmpty) {
      _isLoading = false;
      _errorMessage = 'No verification id available. Please request OTP again.';
      notifyListeners();
      throw FirebaseAuthException(code: 'no-verification-id', message: _errorMessage);
    }

    try {
      final userCred = await FirebaseService.verifyOTP(vid, smsCode);
      final user = userCred.user;
      if (user != null) {
        _userId = user.uid;

        // ensure user doc exists
        final doc = await FirebaseService.getUser(user.uid);
        if (!doc.exists) {
          await FirebaseService.createUser(user.uid, {
            'userId': user.uid,
            'phone': user.phoneNumber ?? '',
            'name': user.displayName ?? '',
            'userType': isVendor || _isVendor ? 'vendor' : 'customer',
            'isActive': true,
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
      }

      _isLoading = false;
      notifyListeners();
      return user != null;
    } on FirebaseAuthException catch (e) {
      _isLoading = false;
      _errorMessage = e.message;
      notifyListeners();
      rethrow;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();
    try {
      await FirebaseService.signOut();
      _userId = null;
      _verificationId = null;
      _isVendor = false;
    } catch (e) {
      // ignore for now but record error
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}