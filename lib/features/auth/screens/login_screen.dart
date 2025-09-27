// features/auth/screens/login_screen.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:milkman/app/routes.dart';
import '../../../core/constants/app_colors.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/utils/helpers.dart';

class LoginScreen extends StatefulWidget {
  final String? prefRole;
  const LoginScreen({super.key, this.prefRole});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _phoneFocus = FocusNode();

  bool _isVendor = false;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    if (widget.prefRole != null && widget.prefRole == 'vendor') {
      _isVendor = true;
    }
    // Put cursor straight into the phone field.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _phoneFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  String _normalizePhone(String raw10Digits) {
    final trimmed = raw10Digits.replaceAll(RegExp(r'\D'), '');
    // Expecting exactly 10 digits (India)
    if (RegExp(r'^\d{10}$').hasMatch(trimmed)) return '+91$trimmed';
    // Fallback (shouldn’t hit with our formatter)
    if (trimmed.startsWith('91') && trimmed.length == 12) {
      return '+$trimmed';
    }
    return trimmed;
  }

  Future<void> _handleLogin() async {
    // Validate strictly 10 digits typed (without +91)
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final phone = _normalizePhone(_phoneController.text);
    setState(() => _isSending = true);

    try {
      final verificationId = await FirebaseService.sendOTP(phone);
      setState(() => _isSending = false);

      // Android auto verify can return empty verificationId
      if (verificationId.isEmpty) {
        final user = FirebaseService.getCurrentUser();
        if (user != null) {
          final doc = await FirebaseService.getUser(user.uid);
          if (!doc.exists) {
            await FirebaseService.createUser(user.uid, {
              'userId': user.uid,
              'phone': user.phoneNumber ?? phone,
              'name': '',
              'userType': _isVendor ? 'vendor' : 'customer',
              'isActive': true,
              'createdAt': DateTime.now().toIso8601String(),
            });
          }
          _goToDashboard(isVendor: _isVendor);
          return;
        }
      }

      // Go to OTP screen
      context.go(
        AppRoutes.otpVerification,
        extra: {
          'phoneNumber': phone,
          'verificationId': verificationId,
          'isVendor': _isVendor,
        },
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _isSending = false);
      Helpers.showErrorSnackBar(context, e.message ?? 'Failed to send OTP');
    } catch (e) {
      setState(() => _isSending = false);
      Helpers.showErrorSnackBar(context, e.toString());
    }
  }

  void _goToDashboard({required bool isVendor}) {
    if (isVendor) {
      context.go(AppRoutes.vendorDashboard);
    } else {
      context.go(AppRoutes.customerDashboard);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mq = MediaQuery.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => context.go(AppRoutes.splash),
          tooltip: 'Back',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: mq.size.height - mq.padding.vertical - kToolbarHeight,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Text(
                    'Sign in with your mobile',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'We’ll send you a one-time password (OTP)',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 36),

                  // Role hint (optional)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      children: [
                        _roleChip(
                          label: 'Customer',
                          selected: !_isVendor,
                          onTap: () => setState(() => _isVendor = false),
                        ),
                        const SizedBox(width: 8),
                        _roleChip(
                          label: 'Vendor',
                          selected: _isVendor,
                          onTap: () => setState(() => _isVendor = true),
                        ),
                        const Spacer(),
                        Icon(
                          _isVendor ? Icons.store_rounded : Icons.person_rounded,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Phone input with a persistent +91 pill on the left
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Mobile number',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    children: [
                      // Country code pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '+91',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 10-digit input
                      Expanded(
                        child: TextFormField(
                          focusNode: _phoneFocus,
                          controller: _phoneController,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done, // shows enter/done key
                          onFieldSubmitted: (_) => _handleLogin(), // submit with keyboard
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          decoration: InputDecoration(
                            hintText: 'Enter 10-digit number',
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
                            ),
                          ),
                          validator: (value) {
                            final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
                            if (digits.length != 10) {
                              return 'Enter a valid 10-digit number';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  // Continue button
                  SizedBox(
                    width: double.infinity,
                    child: CustomButton(
                      text: 'Continue',
                      onPressed: _handleLogin,
                      isLoading: _isSending,
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Legal
                  Text.rich(
                    TextSpan(
                      text: 'By continuing, you agree to the ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      children: const [
                        TextSpan(
                          text: 'Terms & Conditions',
                          style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black),
                        ),
                        TextSpan(text: ' and '),
                        TextSpan(
                          text: 'Privacy Policy',
                          style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black),
                        ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roleChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withOpacity(0.12) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.grey.shade300,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.primary : Colors.black87,
          ),
        ),
      ),
    );
  }
}