// widgets/common/delivery_status_card.dart
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class DeliveryStatusCard extends StatelessWidget {
  final String vendorName;
  final String productName;
  final String quantity;
  final String timeSlot;
  final String status;
  final String? deliveredAt;

  const DeliveryStatusCard({
    super.key,
    required this.vendorName,
    required this.productName,
    required this.quantity,
    required this.timeSlot,
    required this.status,
    this.deliveredAt,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  vendorName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                _buildStatusChip(),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$productName - $quantity',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              timeSlot,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (deliveredAt != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.check_circle,
                    size: 16,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Delivered at $deliveredAt',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip() {
    Color backgroundColor;
    Color textColor;
    String displayText;

    switch (status.toLowerCase()) {
      case 'delivered':
        backgroundColor = AppColors.success;
        textColor = Colors.white;
        displayText = 'Delivered';
        break;
      case 'out_for_delivery':
        backgroundColor = AppColors.info;
        textColor = Colors.white;
        displayText = 'Out for Delivery';
        break;
      case 'scheduled':
        backgroundColor = AppColors.scheduled;
        textColor = Colors.white;
        displayText = 'Scheduled';
        break;
      case 'missed':
        backgroundColor = AppColors.missed;
        textColor = Colors.white;
        displayText = 'Missed';
        break;
      default:
        backgroundColor = AppColors.textHint;
        textColor = Colors.white;
        displayText = 'Unknown';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        displayText,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}