// lib/widgets/common/vendor_card.dart
import 'package:flutter/material.dart';

/// A card showing a vendor with details like name, business type, rating, distance, and subscription status.
///
/// Backwards compatible with the old API:
/// - vendorName (required)
/// - businessType (required)
/// - rating (double) - now nullable
/// - distance (String) - now nullable
/// - isSubscribed (bool)
/// - onTap (VoidCallback?)
///
/// New optional params:
/// - imageUrl (String?) - network image for avatar if available
/// - onSubscribe (VoidCallback?) - called when user taps subscribe/unsubscribe pill
class VendorCard extends StatelessWidget {
  const VendorCard({
    super.key,
    required this.vendorName,
    required this.businessType,
    this.rating,
    required this.distance,
    this.isSubscribed = false,
    this.onTap,
    this.imageUrl,
    this.onSubscribe,
  });

  final String vendorName;
  final String businessType;
  final double? rating;
  final String? distance;
  final bool isSubscribed;
  final VoidCallback? onTap;

  /// Optional network image to show as avatar / logo
  final String? imageUrl;

  /// Optional callback for toggling subscription or similar action.
  final VoidCallback? onSubscribe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatar = _buildAvatar(theme);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Avatar / Logo (network -> fallback letter)
              avatar,
              const SizedBox(width: 14),

              // Vendor details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        vendorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      businessType.isNotEmpty ? businessType : '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        // rating
                        Icon(Icons.star, size: 18, color: Colors.amber.shade600),
                        const SizedBox(width: 6),
                        Text(
                          rating != null ? rating!.toStringAsFixed(1) : '—',
                          style: theme.textTheme.bodyMedium,
                        ),

                        const SizedBox(width: 16),

                        // distance
                        Icon(Icons.location_on, size: 18, color: theme.iconTheme.color?.withOpacity(0.75)),
                        const SizedBox(width: 6),
                        Text(
                          distance ?? '—',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Subscribe / status area
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSubscribed)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: theme.colorScheme.primary.withOpacity(0.14)),
                      ),
                      child: Text(
                        'Subscribed',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    ElevatedButton(
                      onPressed: onSubscribe,
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: Colors.white,
                        side: BorderSide(color: theme.colorScheme.primary.withOpacity(0.14)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      child: Text(
                        'Subscribe',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(ThemeData theme) {
    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          imageUrl!,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _letterAvatar(theme),
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return SizedBox(
              width: 56,
              height: 56,
              child: Center(
                child: CircularProgressIndicator(strokeWidth: 2, value: progress.expectedTotalBytes != null ? progress.cumulativeBytesLoaded / (progress.expectedTotalBytes ?? 1) : null),
              ),
            );
          },
        ),
      );
    }

    return _letterAvatar(theme);
  }

  Widget _letterAvatar(ThemeData theme) {
    final letter = vendorName.isNotEmpty ? vendorName[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: 28,
      backgroundColor: theme.colorScheme.primary.withOpacity(0.12),
      child: Text(
        letter,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}