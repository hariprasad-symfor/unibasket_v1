// lib/features/auth/screens/otp_verification_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/services/firebase_service.dart';
import '../../../app/routes.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;
  final String verificationId;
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
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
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
    // Use RawKeyboardListener with RawKeyDownEvent to capture backspace reliably.
    return RawKeyboardListener(
      focusNode: FocusNode(skipTraversal: true),
      onKey: (RawKeyEvent ev) {
        if (ev is! RawKeyDownEvent) return;
        if (ev.logicalKey == LogicalKeyboardKey.backspace) {
          // If current has a digit -> clear it and move to previous (requested behavior)
          if (_otpControllers[index].text.isNotEmpty) {
            _otpControllers[index].clear();
            if (index > 0) {
              _focusNodes[index - 1].requestFocus();
              _otpControllers[index - 1].selection = TextSelection.collapsed(
                offset: _otpControllers[index - 1].text.length,
              );
            }
          } else {
            // If empty, just move to previous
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
          maxLength: 1,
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

  // Handle paste of full code (from any box)
  void _distributeIfPasted(int startIndex) {
    final text = _otpControllers[startIndex].text;
    if (text.length <= 1) return;
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;

    int di = 0;
    for (int i = startIndex; i < 6 && di < digits.length; i++, di++) {
      _otpControllers[i].text = digits[di];
    }
    for (int i = startIndex - 1; i >= 0 && di < digits.length; i--, di++) {
      _otpControllers[i].text = digits[di];
    }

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
    } else {
      // If cleared programmatically, we don't move focus here
    }
  }

  void _tryAutoVerifyIfComplete() {
    final code = _otpControllers.map((c) => c.text).join();
    if (code.length == 6 && !code.contains(RegExp(r'[^0-9]'))) {
      _verifyOtp(auto: true);
    }
  }

  // -------------------- FLOW / LOGIC (unchanged) --------------------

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
      final userCred =
      await FirebaseService.verifyOTP(_currentVerificationId, otp);
      final user = userCred.user;

      if (user == null) {
        setState(() => _isLoading = false);
        _playShake();
        Helpers.showErrorSnackBar(context, 'Failed to sign in');
        return;
      }

      try {
        await user.getIdToken(true);
      } catch (_) {}

      final isNewUser = await _getOrCreateUserRecordWithRetry(
        uid: user.uid,
        phone: user.phoneNumber ?? widget.phoneNumber,
        isVendor: widget.isVendor,
      );

      if (isNewUser) {
        Helpers.showSuccessSnackBar(
            context, 'OTP verified — please save your address');
        context.go(AppRoutes.location, extra: {'isVendor': widget.isVendor});
        return;
      }

      final doc = await FirebaseService.getUser(user.uid);
      final data = (doc.data() as Map<String, dynamic>? ?? {});
      final userType = (data['userType'] as String?) ?? 'customer';

      if (userType == 'vendor') {
        final vDoc = await FirebaseService.getVendor(user.uid);
        final hasVendorDoc = vDoc.exists;
        final hasAddress = data['address'] != null;

        if (!hasAddress) {
          context.go(AppRoutes.location, extra: {'isVendor': true});
        } else if (!hasVendorDoc) {
          context.go(AppRoutes.vendorRegistration);
        } else {
          context.go(AppRoutes.vendorDashboard);
        }
      } else {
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
    } catch (e) {
      setState(() => _isLoading = false);
      _playShake();
      Helpers.showErrorSnackBar(context, e.toString());
      _clearOtp();
      _focusNodes.first.requestFocus();
    }
  }

  Future<void> _resendOtp() async {
    setState(() {
      _canResend = false;
      _resendTimer = 60;
    });
    _startResendTimer();

    try {
      final newVerId = await FirebaseService.sendOTP(widget.phoneNumber);
      _currentVerificationId = newVerId;
      Helpers.showSuccessSnackBar(context, 'OTP sent successfully');
      _clearOtp();
      _focusNodes.first.requestFocus();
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