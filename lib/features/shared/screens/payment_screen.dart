// features/shared/screens/payment_screen.dart
import 'package:flutter/material.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../core/utils/helpers.dart';

class PaymentScreen extends StatefulWidget {
  final double amount;
  final String subscriptionId;
  final Map<String, dynamic>? subscriptionDetails;

  const PaymentScreen({
    super.key,
    required this.amount,
    required this.subscriptionId,
    this.subscriptionDetails,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late Razorpay _razorpay;
  bool _isProcessing = false;
  String _selectedPaymentMethod = 'razorpay';

  final List<PaymentMethodModel> _paymentMethods = [
    PaymentMethodModel(
      id: 'razorpay',
      name: 'UPI / Card / Wallet',
      description: 'Pay using UPI, Credit/Debit Card, or Wallet',
      icon: Icons.payment,
      isEnabled: true,
    ),
    PaymentMethodModel(
      id: 'cash',
      name: 'Cash on Delivery',
      description: 'Pay cash when your order is delivered',
      icon: Icons.money,
      isEnabled: true,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _initializeRazorpay();
  }

  void _initializeRazorpay() {
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(AppStrings.payment),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Payment Summary Card
            _buildPaymentSummaryCard(),
            const SizedBox(height: 24),

            // Subscription Details Card
            if (widget.subscriptionDetails != null) ...[
              _buildSubscriptionDetailsCard(),
              const SizedBox(height: 24),
            ],

            // Payment Methods
            _buildPaymentMethodsSection(),
            const SizedBox(height: 32),

            // Pay Button
            CustomButton(
              // Pass a non-null VoidCallback — use a no-op when processing to satisfy the type.
              text: 'Pay ${Helpers.formatCurrency(widget.amount)}',
              onPressed: _isProcessing ? () {} : _processPayment,
              isLoading: _isProcessing,
            ),
            const SizedBox(height: 16),

            // Security Info
            _buildSecurityInfo(),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentSummaryCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Payment Summary',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),
            _buildSummaryRow('Subscription Amount', widget.amount),
            _buildSummaryRow('Taxes & Fees', 0.0),
            const Divider(),
            _buildSummaryRow(
              'Total Amount',
              widget.amount,
              isTotal: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, double amount, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
                ),
          ),
          Text(
            Helpers.formatCurrency(amount),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isTotal ? AppColors.primary : null,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionDetailsCard() {
    final details = widget.subscriptionDetails!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Subscription Details',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),
            _buildDetailRow('Vendor', details['vendorName'] ?? 'N/A'),
            _buildDetailRow('Product', details['productName'] ?? 'N/A'),
            _buildDetailRow('Quantity', '${details['quantity'] ?? 0} ${details['unit'] ?? ''}'),
            _buildDetailRow('Delivery Days', _formatDeliveryDays(details['deliveryDays'])),
            _buildDetailRow('Time Slot', Helpers.capitalize(details['timeSlot'] ?? '')),
            _buildDetailRow('Billing Period', Helpers.capitalize(details['subscriptionType'] ?? '')),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Payment Method',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 16),

        // Spread the mapped widgets into the column
        ..._paymentMethods.map((method) => _buildPaymentMethodCard(method)).toList(),
      ],
    );
  }

  Widget _buildPaymentMethodCard(PaymentMethodModel method) {
    final isSelected = _selectedPaymentMethod == method.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isSelected ? AppColors.primary.withOpacity(0.1) : null,
      child: InkWell(
        onTap: method.isEnabled ? () => setState(() => _selectedPaymentMethod = method.id) : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : AppColors.textHint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  method.icon,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      method.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: method.isEnabled ? null : AppColors.textHint,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      method.description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: method.isEnabled ? AppColors.textSecondary : AppColors.textHint,
                          ),
                    ),
                  ],
                ),
              ),
              Radio<String>(
                value: method.id,
                groupValue: _selectedPaymentMethod,
                onChanged: method.isEnabled ? (value) => setState(() => _selectedPaymentMethod = value!) : null,
                activeColor: AppColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecurityInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.success.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.success.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.security,
            color: AppColors.success,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Your payment information is secure and encrypted. We do not store your payment details.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.success,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDeliveryDays(dynamic days) {
    if (days is List) {
      return days.map((day) => Helpers.capitalize(day)).join(', ');
    }
    return days?.toString() ?? 'N/A';
  }

  void _processPayment() {
    if (_selectedPaymentMethod == 'cash') {
      _processCashPayment();
    } else {
      _processOnlinePayment();
    }
  }

  void _processCashPayment() {
    setState(() => _isProcessing = true);

    // Simulate processing delay
    Future.delayed(const Duration(seconds: 2), () {
      setState(() => _isProcessing = false);

      // Create payment record with cash status
      _createPaymentRecord('cash', 'pending');

      // Show success dialog
      _showPaymentSuccessDialog(isCash: true);
    });
  }

  void _processOnlinePayment() {
    setState(() => _isProcessing = true);

    var options = {
      'key': 'rzp_test_1DP5mmOlF5G5ag', // Replace with your Razorpay key
      'amount': (widget.amount * 100).toInt(), // Amount in paise
      'name': 'Local Marketplace',
      'description': 'Subscription Payment',
      'prefill': {
        'contact': '+919876543210', // Get from user data
        'email': 'customer@example.com', // Get from user data
      },
      'theme': {
        'color': '#2E7D32', // AppColors.primary
      },
    };

    try {
      _razorpay.open(options);
    } catch (e) {
      setState(() => _isProcessing = false);
      Helpers.showErrorSnackBar(context, 'Error: $e');
    }
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    setState(() => _isProcessing = false);

    // Create payment record
    _createPaymentRecord('online', 'success', paymentId: response.paymentId);

    // Show success dialog
    _showPaymentSuccessDialog();
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    setState(() => _isProcessing = false);

    // Create payment record with failed status
    _createPaymentRecord('online', 'failed', errorMessage: response.message);

    Helpers.showErrorSnackBar(
      context,
      'Payment failed: ${response.message ?? 'Unknown error'}',
    );
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    setState(() => _isProcessing = false);
    Helpers.showSnackBar(context, 'External wallet selected: ${response.walletName}');
  }

  void _createPaymentRecord(String method, String status, {String? paymentId, String? errorMessage}) {
    // Create payment record in Firebase
    final paymentData = {
      'subscriptionId': widget.subscriptionId,
      'amount': widget.amount,
      'paymentMethod': method,
      'status': status,
      'paymentId': paymentId,
      'errorMessage': errorMessage,
      'createdAt': DateTime.now().toIso8601String(),
    };

    // FirebaseService.createPayment(paymentId ?? DateTime.now().millisecondsSinceEpoch.toString(), paymentData);
    print('Payment record created: $paymentData');
  }

  void _showPaymentSuccessDialog({bool isCash = false}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: AppColors.success,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check,
                color: Colors.white,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isCash ? 'Subscription Confirmed' : 'Payment Successful',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              isCash
                  ? 'Your subscription is confirmed. You can pay cash on delivery.'
                  : 'Your payment of ${Helpers.formatCurrency(widget.amount)} was successful.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
          ],
        ),
        actions: [
          CustomButton(
            text: 'Continue',
            onPressed: () {
              Navigator.of(context).pop(); // Close dialog
              Navigator.of(context).pop(true); // Return to previous screen with success
            },
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }
}

// Payment Method Model
class PaymentMethodModel {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final bool isEnabled;

  PaymentMethodModel({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    this.isEnabled = true,
  });
}