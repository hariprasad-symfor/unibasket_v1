// features/vendor/screens/vendor_registration_screen.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:milkman/features/vendor/screens/add_product_screen.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/services/image_hosting.dart'; // Cloudinary helper
import '../../../widgets/common/custom_button.dart';
import '../../../widgets/common/custom_text_field.dart';
import '../../../core/utils/helpers.dart';

class VendorRegistrationScreen extends StatefulWidget {
  const VendorRegistrationScreen({super.key});

  @override
  State<VendorRegistrationScreen> createState() => _VendorRegistrationScreenState();
}

class _VendorRegistrationScreenState extends State<VendorRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();

  // image pickers
  File? _shopInsideImage;
  File? _shopOutsideImage;
  final ImagePicker _picker = ImagePicker();

  // controllers
  final _shopNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _websiteController = TextEditingController();
  final _mobileController = TextEditingController();
  final _descriptionController = TextEditingController();

  // business type
  String? _businessType;
  final List<String> _businessTypes = ['dairy', 'grocery', 'water-cans'];

  // timings: we keep start/end time as TimeOfDay
  TimeOfDay _openTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _closeTime = const TimeOfDay(hour: 20, minute: 0);

  // Delivery slots state:
  bool _morningSlot = true;  // Morning 06:00 - 09:00
  bool _eveningSlot = false; // Evening 17:00 - 19:00

  // custom slots list (UI)
  final List<Map<String, String>> _customSlots = []; // {label, start, end}
  final _customLabelController = TextEditingController();
  TimeOfDay? _customStart;
  TimeOfDay? _customEnd;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseService.getCurrentUser();
    if (user != null) {
      if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty) {
        _mobileController.text = user.phoneNumber!;
      }
    }
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _emailController.dispose();
    _websiteController.dispose();
    _mobileController.dispose();
    _descriptionController.dispose();
    _customLabelController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(bool isInside) async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (picked == null) return;
      setState(() {
        if (isInside) {
          _shopInsideImage = File(picked.path);
        } else {
          _shopOutsideImage = File(picked.path);
        }
      });
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Image pick failed: ${e.toString()}');
    }
  }

  Future<void> _pickTime({required bool forOpen}) async {
    final initial = forOpen ? _openTime : _closeTime;
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        if (forOpen) _openTime = picked;
        else _closeTime = picked;
      });
    }
  }

  Future<void> _pickCustomTime({required bool isStart}) async {
    final initial = isStart ? (_customStart ?? const TimeOfDay(hour: 9, minute: 0)) : (_customEnd ?? const TimeOfDay(hour: 10, minute: 0));
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        if (isStart) _customStart = picked;
        else _customEnd = picked;
      });
    }
  }

  String _formatTimeOfDay(TimeOfDay t) {
    final localizations = MaterialLocalizations.of(context);
    return localizations.formatTimeOfDay(t, alwaysUse24HourFormat: false);
  }

  String _formatTimeOfDayHHMM(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  // Convert a label to a safe key for Firestore map keys (lower_snake)
  String _slugify(String input) {
    final s = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return s.replaceAll(RegExp(r'^_+|_+$'), '');
  }

  Future<void> _handleSubmit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (!_morningSlot && !_eveningSlot && _customSlots.isEmpty) {
      Helpers.showErrorSnackBar(context, 'Please select at least one delivery slot');
      return;
    }

    if (_businessType == null || _businessType!.isEmpty) {
      Helpers.showErrorSnackBar(context, 'Please select business type');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // 1) Upload images to Cloudinary (if provided)
      String? insideUrl;
      String? outsideUrl;
      if (_shopInsideImage != null) {
        insideUrl = await ImageHostingService.uploadToCloudinary(_shopInsideImage!, folder: 'vendors');
      }
      if (_shopOutsideImage != null) {
        outsideUrl = await ImageHostingService.uploadToCloudinary(_shopOutsideImage!, folder: 'vendors');
      }

      // 2) prepare vendor object
      final user = FirebaseService.getCurrentUser();
      final vendorId = user?.uid ?? DateTime.now().millisecondsSinceEpoch.toString();

      // Build deliverySlots as a MAP (align with VendorModel)
      final Map<String, dynamic> deliverySlots = {};
      if (_morningSlot) {
        deliverySlots['morning'] = {
          'enabled': true,
          'startTime': '06:00',
          'endTime': '09:00',
        };
      }
      if (_eveningSlot) {
        deliverySlots['evening'] = {
          'enabled': true,
          'startTime': '17:00',
          'endTime': '19:00',
        };
      }
      for (final slot in _customSlots) {
        final key = _slugify(slot['label'] ?? 'custom');
        if (key.isEmpty) continue;
        deliverySlots[key] = {
          'enabled': true,
          'startTime': (slot['start'] ?? '').toString(),
          'endTime': (slot['end'] ?? '').toString(),
        };
      }

      final vendorDoc = {
        'vendorId': vendorId,
        'userId': user?.uid ?? vendorId,
        'shopName': _shopNameController.text.trim(),
        'businessType': _businessType,
        'email': _emailController.text.trim(),
        'website': _websiteController.text.trim(),
        'phone': _mobileController.text.trim(),
        'description': _descriptionController.text.trim(),
        'timings': {
          'open': _formatTimeOfDay(_openTime),
          'close': _formatTimeOfDay(_closeTime),
          'openRaw': {'hour': _openTime.hour, 'minute': _openTime.minute},
          'closeRaw': {'hour': _closeTime.hour, 'minute': _closeTime.minute},
        },
        'images': {
          'inside': insideUrl ?? '',
          'outside': outsideUrl ?? '',
        },
        'deliverySlots': deliverySlots, // <-- aligned (Map<String, DeliverySlot-like>)
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // 3) persist to Firestore
      await FirebaseService.createVendor(vendorId, vendorDoc);

      Helpers.showSuccessSnackBar(context, 'Registration successful');

      // 4) go to add products
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => AddProductScreen(vendorId: vendorId)),
        );
      }
    } on FirebaseException catch (e) {
      final code = (e.code).toLowerCase();
      if (code.contains('permission-denied')) {
        Helpers.showErrorSnackBar(
          context,
          'Permission denied: check your Firestore rules. For development, you can temporarily allow writes.',
        );
      } else {
        Helpers.showErrorSnackBar(context, 'Registration failed: ${e.message ?? e.toString()}');
      }
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Registration failed: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _imageTile({required String label, File? file, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 110,
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        padding: const EdgeInsets.all(8),
        child: file == null
            ? Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.image_outlined, size: 32, color: Colors.grey),
            const SizedBox(height: 8),
            Text(label, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
          ],
        )
            : ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(file, fit: BoxFit.cover, width: double.infinity, height: double.infinity),
        ),
      ),
    );
  }

  Widget _buildCustomSlotEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Add custom slot', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _customLabelController,
                decoration: InputDecoration(
                  hintText: 'Label (e.g. Afternoon)',
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => _pickCustomTime(isStart: true),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
                child: Text(_customStart != null ? _formatTimeOfDay(_customStart!) : 'Start'),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => _pickCustomTime(isStart: false),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
                child: Text(_customEnd != null ? _formatTimeOfDay(_customEnd!) : 'End'),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                final label = _customLabelController.text.trim();
                if (label.isEmpty || _customStart == null || _customEnd == null) {
                  Helpers.showErrorSnackBar(context, 'Please provide label, start and end time for the slot');
                  return;
                }
                final startMinutes = _customStart!.hour * 60 + _customStart!.minute;
                final endMinutes = _customEnd!.hour * 60 + _customEnd!.minute;
                if (endMinutes <= startMinutes) {
                  Helpers.showErrorSnackBar(context, 'End time must be after start time');
                  return;
                }

                setState(() {
                  _customSlots.add({
                    'label': label,
                    'start': _formatTimeOfDayHHMM(_customStart!),
                    'end': _formatTimeOfDayHHMM(_customEnd!),
                  });
                  _customLabelController.clear();
                  _customStart = null;
                  _customEnd = null;
                });
              },
              style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(12);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('Enter the Details', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text('Photos*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: _imageTile(
                        label: 'Add Shop Inside\nImage',
                        file: _shopInsideImage,
                        onTap: () => _pickImage(true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _imageTile(
                        label: 'Add Shop Outside\nImage',
                        file: _shopOutsideImage,
                        onTap: () => _pickImage(false),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                Text('Shop Name*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _shopNameController,
                  hintText: 'Enter here',
                  maxLines: 1,
                  borderRadius: borderRadius,
                  validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
                ),

                const SizedBox(height: 16),

                Text('Business Type*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: DropdownButtonFormField<String>(
                    value: _businessType,
                    decoration: const InputDecoration(border: InputBorder.none),
                    items: _businessTypes.map((bt) => DropdownMenuItem(value: bt, child: Text(bt))).toList(),
                    onChanged: (v) => setState(() => _businessType = v),
                    validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                  ),
                ),

                const SizedBox(height: 16),

                Text('Email', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _emailController,
                  hintText: '@gmail.com',
                  keyboardType: TextInputType.emailAddress,
                  maxLines: 1,
                  borderRadius: borderRadius,
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return null;
                    if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(t)) return 'Enter valid email';
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                Text('Timings*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickTime(forOpen: true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Text(_formatTimeOfDay(_openTime), style: theme.textTheme.bodyMedium),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () => _pickTime(forOpen: false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Text(_formatTimeOfDay(_closeTime), style: theme.textTheme.bodyMedium),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                Text('Delivery Time Slots', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _morningSlot,
                        onChanged: (v) => setState(() => _morningSlot = v ?? false),
                        title: const Text('Morning'),
                        subtitle: const Text('06:00 - 09:00'),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _eveningSlot,
                        onChanged: (v) => setState(() => _eveningSlot = v ?? false),
                        title: const Text('Evening'),
                        subtitle: const Text('17:00 - 19:00'),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                _buildCustomSlotEditor(),
                const SizedBox(height: 12),

                if (_customSlots.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Custom slots', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Column(
                    children: _customSlots.asMap().entries.map((e) {
                      final idx = e.key;
                      final slot = e.value;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(slot['label'] ?? ''),
                        subtitle: Text('${slot['start']} - ${slot['end']}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () {
                            setState(() => _customSlots.removeAt(idx));
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ],

                const SizedBox(height: 16),

                Text('Website Link', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _websiteController,
                  hintText: 'http://website link',
                  keyboardType: TextInputType.url,
                  maxLines: 1,
                  borderRadius: borderRadius,
                ),

                const SizedBox(height: 16),

                Text('Mobile Number*', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _mobileController,
                  hintText: '+91 9876543210',
                  keyboardType: TextInputType.phone,
                  maxLines: 1,
                  borderRadius: borderRadius,
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return 'Required';
                    if (!RegExp(r'^\+?\d{10,15}$').hasMatch(t)) return 'Enter valid phone number';
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                Text('About your business (optional)', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _descriptionController,
                  hintText: 'Short description (e.g. Fresh milk daily, hygienic packaging...)',
                  maxLines: 3,
                  borderRadius: borderRadius,
                ),

                const SizedBox(height: 28),

                SizedBox(
                  width: double.infinity,
                  child: CustomButton(
                    text: 'Register as Vendor',
                    onPressed: _handleSubmit,
                    isLoading: _isSubmitting,
                  ),
                ),

                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}