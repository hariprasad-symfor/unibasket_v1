// features/vendor/screens/add_product.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:milkman/features/vendor/screens/product_details_screen.dart';
import 'package:milkman/features/vendor/screens/vendor_dashboard.dart';
import '../../../core/constants/app_colors.dart';
import '../../../widgets/common/custom_button.dart';
import '../../../core/services/firebase_service.dart';

class AddProductScreen extends StatelessWidget {
  final String vendorId;

  const AddProductScreen({super.key, required this.vendorId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Products'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseService.streamVendorProducts(vendorId),
        builder: (context, snapshot) {
          // Loading state
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Error state
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                    const SizedBox(height: 12),
                    const Text(
                      'Failed to load products',
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      snapshot.error.toString(),
                      style: const TextStyle(color: Colors.black54),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        // rebuild by re-entering this route - simple approach
                        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => AddProductScreen(vendorId: vendorId)));
                      },
                      child: const Text('Retry'),
                    )
                  ],
                ),
              ),
            );
          }

          final docs = snapshot.data?.docs ?? [];

          // Show empty placeholder when no products
          if (docs.isEmpty) {
            return Column(
              children: [
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Add  Products',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.black26,
                          ),
                        ),
                        const SizedBox(height: 16),
                        GestureDetector(
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ProductDetailsScreen(vendorId: vendorId),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
                              ],
                            ),
                            child: const Icon(Icons.add, color: Colors.white, size: 28),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom "Continue" button - disabled when there are no products
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: CustomButton(
                      text: 'Continue',
                      onPressed: () {
                        // nothing to continue to yet — you might want to allow continue even if empty
                        Navigator.of(context).maybePop();
                      },
                      // disabled style: pass a no-op if you want to disable visually as well
                      // If your CustomButton supports a disabled state, you can pass isDisabled: true.
                    ),
                  ),
                ),
              ],
            );
          }

          // Products exist -> show list with floating add button and continue button
          return Stack(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 96.0),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final d = doc.data() as Map<String, dynamic>? ?? <String, dynamic>{};
                    final image = (d['image'] as String?) ?? '';
                    final name = (d['name'] as String?) ?? d['productId'] ?? 'Unnamed';
                    final price = d['price'];
                    final subtitle = price != null ? '₹ ${price.toString()}' : (d['unit'] ?? '');

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      leading: image.isNotEmpty
                          ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(image, width: 56, height: 56, fit: BoxFit.cover, errorBuilder: (_, __, ___) {
                          return Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.broken_image, color: Colors.grey),
                          );
                        }),
                      )
                          : Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Icons.image_outlined, color: Colors.grey),
                      ),
                      title: Text(name),
                      subtitle: Text(subtitle, style: const TextStyle(fontSize: 13)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ProductDetailsScreen(
                                    vendorId: vendorId,
                                    existingProductId: doc.id,
                                    existingData: d,
                                  ),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete product'),
                                  content: const Text('Are you sure you want to delete this product?'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                                    TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete')),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                try {
                                  await FirebaseService.deleteVendorProduct(vendorId, doc.id);
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Product deleted')));
                                } catch (e) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
                                }
                              }
                            },
                          ),
                        ],
                      ),
                      onTap: () async {
                        // Open edit page as alternative
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ProductDetailsScreen(vendorId: vendorId, existingProductId: doc.id, existingData: d),
                          ),
                        );
                      },
                    );
                  },
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemCount: docs.length,
                ),
              ),

              // floating add button centered
              Positioned(
                bottom: 86,
                left: 0,
                right: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductDetailsScreen(vendorId: vendorId)));
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 4))],
                      ),
                      child: const Icon(Icons.add, color: Colors.white, size: 28),
                    ),
                  ),
                ),
              ),

              // bottom continue button
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: SizedBox(
                  width: double.infinity,
                  child: CustomButton(
                    text: 'Continue',
                    onPressed: () {
                      //Navigate to Vendor Dashboard
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const VendorDashboard()),
                      );



                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}