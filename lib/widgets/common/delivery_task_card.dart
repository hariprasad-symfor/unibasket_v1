import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';

class DeliveryTaskCard extends StatelessWidget {
  final String customerName;
  final String address;
  final String productName;
  final String quantity;
  final String phone;
  final String status;
  final VoidCallback? onCall;
  final VoidCallback? onStatusTap;

  const DeliveryTaskCard({
    super.key,
    required this.customerName,
    required this.address,
    required this.productName,
    required this.quantity,
    required this.phone,
    required this.status,
    this.onCall,
    this.onStatusTap,
  });

  Color _statusColor() {
    switch (status) {
      case 'delivered':
        return AppColors.success;
      case 'scheduled':
        return AppColors.info;
      case 'out_for_delivery':
        return AppColors.warning;
      case 'missed':
        return AppColors.error;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Customer Name + Call Button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  customerName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                IconButton(
                  icon: const Icon(Icons.call, color: AppColors.primary),
                  tooltip: 'Call customer',
                  onPressed: onCall ??
                      () {
                        // Default: print number
                        print("Calling $phone");
                      },
                ),
              ],
            ),
            const SizedBox(height: 4),

            // Address
            Text(
              address,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 8),

            // Product + Quantity
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$productName - $quantity',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                InkWell(
                  onTap: onStatusTap,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _statusColor().withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: _statusColor(),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}