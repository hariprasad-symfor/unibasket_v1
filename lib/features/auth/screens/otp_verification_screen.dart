// lib/features/auth/screens/otp_verification_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';

// MSG91 SDK package - ensure this is in pubspec.yaml
import 'package:sendotp_flutter_sdk/sendotp_flutter_sdk.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/services/firebase_service.dart';
import '../../../app/routes.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;
  final String verificationId; // MSG91 reqId/requestId passed from login screen
  final bool isVendor;

  const OtpVerificationScreen({
    super.key,
    required this.phoneNumber,
    required this.verificationId,
    this.isVendor = false,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen>
    with SingleTickerProviderStateMixin {
  final List<TextEditingController> _otpControllers =
  List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  bool _isLoading = false;
  bool _canResend = false;
  int _resendTimer = 60;
  String _currentVerificationId = '';

  late final AnimationController _shakeCtrl;
  late final Animation<double> _shakeAnim;

  // Optional backend endpoint to trigger resend server-side (NOT used now).
  static const String? _resendEndpoint = null;

  @override
  void initState() {
    super.initState();
    _currentVerificationId = widget.verificationId;
    _startResendTimer();

    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -8), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8, end: -6), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -6, end: 4), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 4, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.easeOut));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNodes.first.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      if (_resendTimer > 0) {
        setState(() => _resendTimer--);
        _startResendTimer();
      } else {
        setState(() => _canResend = true);
      }
    });
  }

  // ------------------ UI ------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppColors.background,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => context.go(AppRoutes.login),
          tooltip: 'Back',
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Verify OTP',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  )),
              const SizedBox(height: 8),
              Text(
                'Enter the 6-digit code sent to ${Helpers.formatPhoneNumber(widget.phoneNumber)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => context.go(AppRoutes.login),
                child: const Text('Edit phone number'),
              ),
              const SizedBox(height: 18),

              AnimatedBuilder(
                animation: _shakeAnim,
                builder: (_, child) => Transform.translate(
                  offset: Offset(_shakeAnim.value, 0),
                  child: child,
                ),
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      )
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(6, (i) => _otpBox(i)),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  if (!_canResend)
                    Text(
                      'Resend in 00:${_resendTimer.toString().padLeft(2, '0')}',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: AppColors.primary),
                    ),
                  if (_canResend)
                    TextButton(
                      onPressed: _resendOtp,
                      child: const Text('Resend OTP'),
                    ),
                ],
              ),

              const Spacer(),

              SizedBox(
                width: double.infinity,
                child: CustomButton(
                  text: 'Verify',
                  onPressed: _verifyOtp,
                  isLoading: _isLoading,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _otpBox(int index) {
    return RawKeyboardListener(
      focusNode: FocusNode(skipTraversal: true),
      onKey: (RawKeyEvent ev) {
        if (ev is! RawKeyDownEvent) return;
        if (ev.logicalKey == LogicalKeyboardKey.backspace) {
          if (_otpControllers[index].text.isNotEmpty) {
            _otpControllers[index].clear();
            if (index > 0) {
              _focusNodes[index - 1].requestFocus();
              _otpControllers[index - 1].selection = TextSelection.collapsed(
                offset: _otpControllers[index - 1].text.length,
              );
            }
          } else {
            if (index > 0) {
              _focusNodes[index - 1].requestFocus();
              _otpControllers[index - 1].selection = TextSelection.collapsed(
                offset: _otpControllers[index - 1].text.length,
              );
            }
          }
        }
      },
      child: SizedBox(
        width: 48,
        child: TextField(
          controller: _otpControllers[index],
          focusNode: _focusNodes[index],
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          // allow up to 6 so paste works; we'll distribute manually
          maxLength: 6,
          showCursor: true,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) => _onOtpChanged(v, index),
          onTap: () {
            _otpControllers[index].selection = TextSelection(
              baseOffset: 0,
              extentOffset: _otpControllers[index].text.length,
            );
          },
        ),
      ),
    );
  }

  // ------------------ Input helpers ------------------

  // Handle paste of full code (from any box)
  void _distributeIfPasted(int startIndex) {
    final text = _otpControllers[startIndex].text;
    if (text.length <= 1) return;
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;

    // Clear all first
    for (final c in _otpControllers) {
      c.clear();
    }

    // Fill boxes from 0..5
    int di = 0;
    for (int i = 0; i < 6 && di < digits.length; i++, di++) {
      _otpControllers[i].text = digits[di];
    }

    // Move focus to last filled or first empty
    for (int i = 0; i < 6; i++) {
      if (_otpControllers[i].text.isEmpty) {
        _focusNodes[i].requestFocus();
        _tryAutoVerifyIfComplete();
        return;
      }
    }
    _focusNodes.last.requestFocus();
    _tryAutoVerifyIfComplete();
  }

  void _onOtpChanged(String value, int index) {
    // If user pasted multiple characters into one box, distribute across all boxes
    if (value.length > 1) {
      _distributeIfPasted(index);
      return;
    }

    if (value.isNotEmpty) {
      if (index < 5) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _tryAutoVerifyIfComplete();
      }
    }
  }

  void _tryAutoVerifyIfComplete() {
    final code = _otpControllers.map((c) => c.text).join();
    if (code.length == 6 && !code.contains(RegExp(r'[^0-9]'))) {
      _verifyOtp(auto: true);
    }
  }

  // ------------------ Firestore helper (unchanged) ------------------

  Future<bool> _getOrCreateUserRecordWithRetry({
    required String uid,
    required String phone,
    required bool isVendor,
    int maxAttempts = 3,
  }) async {
    int attempt = 0;
    const int baseDelayMs = 500;

    while (attempt < maxAttempts) {
      try {
        final doc = await FirebaseService.getUser(uid);
        if (doc.exists) {
          return false;
        } else {
          await FirebaseService.createUser(uid, {
            'userId': uid,
            'phone': phone,
            'name': '',
            'userType': isVendor ? 'vendor' : 'customer',
            'isActive': true,
            'createdAt': DateTime.now().toIso8601String(),
          });
          return true;
        }
      } on FirebaseException catch (e) {
        final lowerCode = (e.code).toLowerCase();
        final msgLower = (e.message ?? '').toLowerCase();
        if (lowerCode.contains('unavailable') ||
            lowerCode.contains('deadline-exceeded') ||
            lowerCode.contains('aborted') ||
            msgLower.contains('tempor')) {
          attempt++;
          final wait =
          Duration(milliseconds: baseDelayMs * (1 << (attempt - 1)));
          await Future.delayed(wait);
          continue;
        }
        rethrow;
      } catch (_) {
        attempt++;
        final wait =
        Duration(milliseconds: baseDelayMs * (1 << (attempt - 1)));
        await Future.delayed(wait);
        if (attempt >= maxAttempts) rethrow;
      }
    }
    throw FirebaseException(
      plugin: 'cloud_firestore',
      message: 'Firestore unavailable after retries',
      code: 'unavailable',
    );
  }

  // ------------------ MSG91 verification flow + Firebase Auth ------------------

  /// Normalizes dynamic responses from the MSG91 SDK into a Map (if possible).
  Map<String, dynamic>? _normalizeDynamicResponse(dynamic resp) {
    if (resp == null) return null;
    if (resp is Map<String, dynamic>) return resp;
    if (resp is Map) {
      return Map<String, dynamic>.from(resp);
    }
    if (resp is String) {
      try {
        final parsed = jsonDecode(resp);
        if (parsed is Map<String, dynamic>) return parsed;
        if (parsed is Map) return Map<String, dynamic>.from(parsed);
        return null;
      } catch (_) {
        return null;
      }
    }
    try {
      final parsed = jsonDecode(resp.toString());
      if (parsed is Map<String, dynamic>) return parsed;
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } catch (_) {}
    return null;
  }

  /// Flow:
  /// 1. Verify OTP with MSG91.
  /// 2. If no explicit "fail/invalid/expired" from MSG91, treat as success.
  /// 3. Sign in to Firebase Auth (anonymous if not already signed in).
  /// 4. Run existing Firestore user creation + navigation.
  Future<void> _verifyOtp({bool auto = false}) async {
    final otp = _otpControllers.map((c) => c.text).join();
    if (otp.length != 6) {
      if (!auto) {
        Helpers.showErrorSnackBar(context, 'Please enter complete OTP');
      }
      return;
    }

    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      // 1) Verify with MSG91 SDK
      final payload = {
        'reqId': _currentVerificationId,
        'otp': otp,
      };

      dynamic rawResp;
      try {
        rawResp = await OTPWidget.verifyOTP(payload);
      } catch (e) {
        throw Exception('OTP verification failed: $e');
      }

      debugPrint(
          'MSG91 verifyOTP rawResp runtimeType=${rawResp.runtimeType} value=$rawResp');

      final data = _normalizeDynamicResponse(rawResp);

      bool hasExplicitFailure = false;
      String failureReason = '';

      if (data != null) {
        final status = (data['status'] ?? '').toString().toLowerCase();
        final msg = (data['message'] ?? '').toString().toLowerCase();
        final err = (data['error'] ?? '').toString().toLowerCase();

        if (status.contains('fail') ||
            status == 'error' ||
            msg.contains('invalid') ||
            msg.contains('expired') ||
            msg.contains('wrong') ||
            err.isNotEmpty) {
          hasExplicitFailure = true;
          failureReason =
              data['message']?.toString() ?? data['error']?.toString() ?? data.toString();
        }
      } else if (rawResp is String) {
        final s = rawResp.toLowerCase();
        if (s.contains('fail') ||
            s.contains('invalid') ||
            s.contains('expired') ||
            s.contains('wrong')) {
          hasExplicitFailure = true;
          failureReason = rawResp;
        }
      }

      if (hasExplicitFailure) {
        throw Exception('OTP verification failed: $failureReason');
      }

      // 2) Sign in to Firebase Auth (anonymous) and continue as before
      final auth = FirebaseAuth.instance;
      User? user = auth.currentUser;

      if (user == null) {
        final cred = await auth.signInAnonymously();
        user = cred.user;
      }

      if (user == null) {
        setState(() => _isLoading = false);
        _playShake();
        Helpers.showErrorSnackBar(context, 'Failed to sign in to Firebase');
        return;
      }

      try {
        await user.getIdToken(true);
      } catch (_) {}

      // 3) Firestore user creation / navigation (unchanged)
      final isNewUser = await _getOrCreateUserRecordWithRetry(
        uid: user.uid,
        phone: widget.phoneNumber,
        isVendor: widget.isVendor,
      );

      if (isNewUser) {
        Helpers.showSuccessSnackBar(
            context, 'OTP verified — please save your address');
        if (!mounted) return;
        context.go(AppRoutes.location, extra: {'isVendor': widget.isVendor});
        return;
      }

      final doc = await FirebaseService.getUser(user.uid);
      final dataUser = (doc.data() as Map<String, dynamic>? ?? {});
      final userType = (dataUser['userType'] as String?) ?? 'customer';

      if (userType == 'vendor') {
        final vDoc = await FirebaseService.getVendor(user.uid);
        final hasVendorDoc = vDoc.exists;
        final hasAddress = dataUser['address'] != null;

        if (!hasAddress) {
          if (!mounted) return;
          context.go(AppRoutes.location, extra: {'isVendor': true});
        } else if (!hasVendorDoc) {
          if (!mounted) return;
          context.go(AppRoutes.vendorRegistration);
        } else {
          if (!mounted) return;
          context.go(AppRoutes.vendorDashboard);
        }
      } else {
        if (!mounted) return;
        context.go(AppRoutes.customerDashboard);
      }

      setState(() => _isLoading = false);
      Helpers.showSuccessSnackBar(context, 'OTP verified');
    } on FirebaseAuthException catch (e) {
      setState(() => _isLoading = false);
      _playShake();
      Helpers.showErrorSnackBar(context, e.message ?? 'Verification failed');
      _clearOtp();
      _focusNodes.first.requestFocus();
    } on Exception catch (e) {
      setState(() => _isLoading = false);
      _playShake();
      Helpers.showErrorSnackBar(context, e.toString());
      _clearOtp();
      _focusNodes.first.requestFocus();
    } catch (e) {
      setState(() => _isLoading = false);
      _playShake();
      Helpers.showErrorSnackBar(context, e.toString());
      _clearOtp();
      _focusNodes.first.requestFocus();
    }
  }

  // ------------------ Resend flow ------------------

  Future<void> _resendOtp() async {
    setState(() {
      _canResend = false;
      _resendTimer = 60;
    });
    _startResendTimer();

    try {
      // If you ever add backend resend, handle _resendEndpoint here.
      if (_resendEndpoint != null) {
        // Left intentionally empty for now – using MSG91 directly.
      }

      // Try MSG91 SDK retryOTP
      final payload = {
        'reqId': _currentVerificationId,
        'retryChannel': 11, // SMS
      };

      dynamic rawResp;
      try {
        rawResp = await OTPWidget.retryOTP(payload);
      } catch (e) {
        debugPrint(
            'OTPWidget.retryOTP error: $e — attempting sendOTP fallback');
        rawResp = null;
      }

      if (rawResp == null) {
        // fallback to initiating a fresh sendOTP (widget expects identifier without '+')
        final identifier = widget.phoneNumber.replaceFirst('+', '');
        dynamic sendResp;
        try {
          sendResp = await OTPWidget.sendOTP({'identifier': identifier});
        } catch (e) {
          throw Exception('Failed to resend OTP via sendOTP: $e');
        }

        final d = _normalizeDynamicResponse(sendResp);
        String? newReqId;
        if (d != null) {
          newReqId = d['reqId']?.toString() ??
              d['requestId']?.toString() ??
              (d['data'] is Map ? (d['data']['reqId']?.toString()) : null);
        }

        if (newReqId != null && newReqId.isNotEmpty) {
          _currentVerificationId = newReqId;
        }

        Helpers.showSuccessSnackBar(context, 'OTP sent successfully');
        _clearOtp();
        _focusNodes.first.requestFocus();
        return;
      } else {
        final data = _normalizeDynamicResponse(rawResp);
        if (data == null) throw Exception('Failed to parse retry response');

        final newReqId = data['reqId']?.toString() ??
            data['requestId']?.toString() ??
            (data['data'] is Map ? (data['data']['reqId']?.toString()) : null);

        if (newReqId != null && newReqId.isNotEmpty) {
          _currentVerificationId = newReqId;
        }

        Helpers.showSuccessSnackBar(context, 'OTP resent');
        _clearOtp();
        _focusNodes.first.requestFocus();
      }
    } on FirebaseAuthException catch (e) {
      Helpers.showErrorSnackBar(context, e.message ?? 'Failed to resend OTP');
    } catch (e) {
      Helpers.showErrorSnackBar(context, e.toString());
    }
  }

  void _clearOtp() {
    for (final c in _otpControllers) {
      c.clear();
    }
  }

  void _playShake() {
    if (!_shakeCtrl.isAnimating) {
      _shakeCtrl.forward(from: 0);
      HapticFeedback.mediumImpact();
    }
  }
}