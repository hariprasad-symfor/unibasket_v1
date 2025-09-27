// features/customer/screens/vendor_details_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/helpers.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../models/vendor_model.dart';
import 'subscription_setup_screen.dart';

class VendorDetailsScreen extends StatelessWidget {
  final String vendorId;

  const VendorDetailsScreen({super.key, required this.vendorId});

  Stream<DocumentSnapshot<Map<String, dynamic>>> _vendorStream() {
    return FirebaseFirestore.instance.collection('vendors').doc(vendorId).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _productsStream() {
    return FirebaseFirestore.instance
        .collection('vendors')
        .doc(vendorId)
        .collection('products')
        .orderBy('createdAt', descending: false)
        .snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> _vendorUserStream(String userId) {
    return FirebaseFirestore.instance.collection('users').doc(userId).snapshots();
  }

  String _titleCase(String s) {
    if (s.isEmpty) return s;
    return s
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _vendorStream(),
      builder: (context, vSnap) {
        if (vSnap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!vSnap.hasData || !vSnap.data!.exists) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: Text('Vendor not found')),
          );
        }

        final vendor = VendorModel.fromDocument(vSnap.data!);
        final images = vendor.images;
        final inside = images['inside'] ?? '';
        final outside = images['outside'] ?? '';

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: vendor.userId.isNotEmpty ? _vendorUserStream(vendor.userId) : const Stream.empty(),
          builder: (context, uSnap) {
            double? lat;
            double? lng;
            if (uSnap.hasData && uSnap.data!.exists) {
              final userData = uSnap.data!.data() ?? {};
              final addr = userData['address'] as Map<String, dynamic>?;
              if (addr != null) {
                final la = addr['latitude'];
                final lo = addr['longitude'];
                if (la is num) lat = la.toDouble();
                if (lo is num) lng = lo.toDouble();
              }
            }

            return Scaffold(
              backgroundColor: AppColors.background,
              body: CustomScrollView(
                slivers: [
                  // Image-only app bar (no title here)
                  SliverAppBar(
                    expandedHeight: 230,
                    pinned: true,
                    flexibleSpace: FlexibleSpaceBar(
                      background: _ImagesHeader(insideUrl: inside, outsideUrl: outside),
                    ),
                  ),

                  // Content
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Shop name under the carousel
                          Text(
                            vendor.shopName.isEmpty ? 'Vendor' : vendor.shopName,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (vendor.businessType.isNotEmpty)
                            Text(
                              _titleCase(vendor.businessType),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          const SizedBox(height: 16),

                          _buildVendorInfoCard(context, vendor),

                          const SizedBox(height: 12),
                          if (vendor.phone.isNotEmpty || (lat != null && lng != null))
                            _quickActionsRow(context, vendor.phone, lat, lng),

                          const SizedBox(height: 20),
                          _buildProductsSection(context, vendor),

                          const SizedBox(height: 24),
                          _buildReviewsSection(context),

                          const SizedBox(height: 90),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showReviewDialog(context, vendorId),
                        icon: const Icon(Icons.rate_review_outlined),
                        label: const Text('Give a Rating/Review'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _quickActionsRow(BuildContext context, String phone, double? lat, double? lng) {
    return Row(
      children: [
        if (phone.isNotEmpty)
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _callVendor(phone),
              icon: const Icon(Icons.phone),
              label: const Text('Call Vendor'),
            ),
          ),
        if (phone.isNotEmpty && lat != null && lng != null) const SizedBox(width: 12),
        if (lat != null && lng != null)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _openInMaps(lat, lng),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Open in Maps'),
            ),
          ),
      ],
    );
  }

  Future<void> _callVendor(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // ignore; optionally show a snackbar if needed
    }
  }

  Future<void> _openInMaps(double lat, double lng) async {
    final url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // ignore
    }
  }

  Widget _buildVendorInfoCard(BuildContext context, VendorModel vendor) {
    // If you later add rating fields to vendor, wire them here. For now, hide when 0.
    final double rating = 0.0;
    final int totalRatings = 0;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (vendor.website.isNotEmpty)
                      _chip(context, Icons.link, vendor.website),
                    if (vendor.email.isNotEmpty)
                      _chip(context, Icons.email_outlined, vendor.email),
                    if (vendor.phone.isNotEmpty)
                      _chip(context, Icons.phone, vendor.phone),
                  ],
                ),
              ),
              if (vendor.isActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.success.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.verified, size: 16, color: AppColors.success),
                    const SizedBox(width: 4),
                    Text('Active',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.success, fontWeight: FontWeight.w500)),
                  ]),
                ),
            ],
          ),
          if (rating > 0 && totalRatings > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Helpers.buildStarRating(rating),
                const SizedBox(width: 8),
                Text(
                  '${rating.toStringAsFixed(1)} ($totalRatings reviews)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
          if (vendor.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(vendor.description, style: Theme.of(context).textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          Row(children: [
            const Icon(Icons.access_time, size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(
              '${vendor.timings['open'] ?? '--'} - ${vendor.timings['close'] ?? '--'}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 6),
        Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.primary)),
      ]),
    );
  }

  Widget _buildProductsSection(BuildContext context, VendorModel vendor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Products', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),

        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _productsStream(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: Padding(
                padding: EdgeInsets.only(top: 24),
                child: CircularProgressIndicator(),
              ));
            }
            final docs = snap.data?.docs ?? [];
            if (docs.isEmpty) {
              return const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('No products yet.'),
              );
            }

            return Column(
              children: docs.map((d) {
                final data = d.data();

                final String id = d.id;
                final String name = (data['name'] ?? data['category'] ?? 'Product').toString();
                final String desc = (data['description'] ?? '').toString();
                final String unit = (data['unit'] ?? '').toString();

                // image (support either image or imageUrl)
                final String imageUrl = (data['image'] ?? data['imageUrl'] ?? '').toString();

                // support either 'pricePerUnit' or 'price' and coerce to double
                final double price = (data['pricePerUnit'] is num)
                    ? (data['pricePerUnit'] as num).toDouble()
                    : (data['price'] is num)
                    ? (data['price'] as num).toDouble()
                    : double.tryParse('${data['pricePerUnit'] ?? data['price'] ?? 0}') ?? 0.0;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        // product image
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: imageUrl.isNotEmpty
                              ? Image.network(
                            imageUrl,
                            height: 60,
                            width: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _productIconPlaceholder(),
                          )
                              : _productIconPlaceholder(),
                        ),
                        const SizedBox(width: 12),

                        // text
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                              if (desc.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    desc,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: AppColors.textSecondary),
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Text(
                                '${Helpers.formatCurrency(price)}${unit.isNotEmpty ? '/$unit' : ''}',
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // smaller subscribe button
                        SizedBox(
                          height: 42,
                          child: ElevatedButton(
                            onPressed: () {
                              final vendorMap = vendor.toJson()..['id'] = vendor.id;
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => SubscriptionSetupScreen(
                                    vendor: vendorMap,
                                    product: {
                                      'id': id,
                                      'name': name,
                                      'description': desc,
                                      'unit': unit,
                                      'pricePerUnit': price,
                                      'imageUrl': imageUrl,
                                    },
                                  ),
                                ),
                              );
                            },
                            child: const Text('Subscribe'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _productIconPlaceholder() {
    return Container(
      height: 60,
      width: 60,
      color: AppColors.primary.withOpacity(0.08),
      child: const Icon(Icons.local_drink, color: AppColors.primary, size: 28),
    );
  }

  Widget _buildReviewsSection(BuildContext context) {
    // Placeholder for now
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Reviews', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        _reviewCard(context, 'John Doe', 5, 'Excellent service! Fresh milk delivered on time every day.', '2 days ago'),
        _reviewCard(context, 'Jane Smith', 4, 'Good quality milk. Sometimes delivery is a bit late.', '1 week ago'),
      ],
    );
  }

  Widget _reviewCard(BuildContext context, String name, int rating, String comment, String time) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(name, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
            Text(time, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textHint)),
          ]),
          const SizedBox(height: 4),
          Helpers.buildStarRating(rating.toDouble()),
          const SizedBox(height: 8),
          Text(comment, style: Theme.of(context).textTheme.bodyMedium),
        ]),
      ),
    );
  }

  Future<void> _showReviewDialog(BuildContext context, String vendorId) async {
    final formKey = GlobalKey<FormState>();
    int rating = 5;
    final commentCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rate & Review'),
        content: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<int>(
              value: rating,
              decoration: const InputDecoration(labelText: 'Rating (1-5)'),
              items: List.generate(5, (i) => i + 1)
                  .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                  .toList(),
              onChanged: (v) => rating = v ?? 5,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: commentCtrl,
              decoration: const InputDecoration(labelText: 'Comment'),
              maxLines: 3,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Please add a comment' : null,
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              final ref = FirebaseFirestore.instance
                  .collection('vendors')
                  .doc(vendorId)
                  .collection('reviews')
                  .doc();
              await ref.set({
                'reviewId': ref.id,
                'rating': rating,
                'comment': commentCtrl.text.trim(),
                'createdAt': FieldValue.serverTimestamp(),
              });
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }
}

class _ImagesHeader extends StatefulWidget {
  final String insideUrl;
  final String outsideUrl;

  const _ImagesHeader({required this.insideUrl, required this.outsideUrl});

  @override
  State<_ImagesHeader> createState() => _ImagesHeaderState();
}

class _ImagesHeaderState extends State<_ImagesHeader> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final urls = [widget.outsideUrl, widget.insideUrl].where((u) => u.isNotEmpty).toList();
    if (urls.isEmpty) {
      return Container(
        color: AppColors.primary.withOpacity(0.1),
        child: const Center(child: Icon(Icons.store, size: 80, color: AppColors.primary)),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: urls.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => Image.network(
            urls[i],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: Colors.grey.shade200,
              child: const Center(child: Icon(Icons.broken_image, size: 48)),
            ),
          ),
        ),
        Positioned(
          bottom: 12,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(urls.length, (i) {
              final sel = _index == i;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: sel ? 20 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: sel ? Colors.white : Colors.white70,
                  borderRadius: BorderRadius.circular(8),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}