// features/shared/screens/profile_screen.dart
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../widgets/common/custom_button.dart';
import '../../../../widgets/common/custom_text_field.dart';
import '../../../../core/utils/helpers.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  File? _profileImage;
  bool _isEditing = false;
  bool _isLoading = false;

  // Mock user data - replace with actual user data from provider/service
  String _userType = 'customer'; // or 'vendor'
  String _currentProfileImageUrl = '';

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  void _loadUserData() {
    // Load user data from Firebase/Provider
    // This is mock data - replace with actual implementation
    _nameController.text = 'John Doe';
    _emailController.text = 'john.doe@example.com';
    _phoneController.text = '+91 98765 43210';
    _addressController.text = '123 Main Street, Bangalore, Karnataka 560001';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(AppStrings.profile),
        actions: [
          if (!_isEditing)
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => setState(() => _isEditing = true),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Profile Image Section
              _buildProfileImageSection(),
              const SizedBox(height: 32),

              // Personal Information Card
              _buildPersonalInfoCard(),
              const SizedBox(height: 24),

              // Account Settings Card
              _buildAccountSettingsCard(),
              const SizedBox(height: 24),

              // Business Info Card (for vendors only)
              if (_userType == 'vendor') ...[
                _buildBusinessInfoCard(),
                const SizedBox(height: 24),
              ],

              // Action Buttons
              if (_isEditing) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _cancelEditing,
                        child: const Text(AppStrings.cancel),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: CustomButton(
                        text: AppStrings.save,
                        onPressed: _saveProfile,
                        isLoading: _isLoading,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              // Logout Button
              CustomButton(
                text: AppStrings.logout,
                onPressed: _showLogoutConfirmation,
                backgroundColor: AppColors.error,
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileImageSection() {
    return Center(
      child: Stack(
        children: [
          CircleAvatar(
            radius: 60,
            backgroundColor: AppColors.primary.withOpacity(0.1),
            backgroundImage: _profileImage != null
                ? FileImage(_profileImage!)
                : _currentProfileImageUrl.isNotEmpty
                ? NetworkImage(_currentProfileImageUrl)
                : null,
            child: _profileImage == null && _currentProfileImageUrl.isEmpty
                ? Text(
                    Helpers.getInitials(_nameController.text),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
          ),
          if (_isEditing)
            Positioned(
              bottom: 0,
              right: 0,
              child: GestureDetector(
                onTap: _pickProfileImage,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.camera_alt,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPersonalInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.personalInformation,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            CustomTextField(
              controller: _nameController,
              label: AppStrings.name,
              prefixIcon: Icon(Icons.person),
              enabled: _isEditing,
              validator: (value) =>
                  value?.isEmpty ?? true ? AppStrings.required : null,
            ),
            const SizedBox(height: 16),

            CustomTextField(
              controller: _emailController,
              label: AppStrings.email,
              prefixIcon: Icon(Icons.email),
              enabled: _isEditing,
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                if (value?.isEmpty ?? true) return AppStrings.required;
                if (!RegExp(
                  r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                ).hasMatch(value!)) {
                  return AppStrings.invalidEmail;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            CustomTextField(
              controller: _phoneController,
              label: AppStrings.phoneNumber,
              prefixIcon: Icon(Icons.phone),
              enabled: false, // Phone number usually can't be changed
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 16),

            CustomTextField(
              controller: _addressController,
              label: AppStrings.address,
              prefixIcon: Icon(Icons.location_on),
              enabled: _isEditing,    

              validator: (value) =>
                  value?.isEmpty ?? true ? AppStrings.required : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountSettingsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.settings,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            _buildSettingsTile(
              icon: Icons.notifications,
              title: 'Notifications',
              subtitle: 'Manage notification preferences',
              onTap: () {
                // Navigate to notification settings
              },
            ),

            _buildSettingsTile(
              icon: Icons.security,
              title: 'Privacy & Security',
              subtitle: 'Manage your privacy settings',
              onTap: () {
                // Navigate to privacy settings
              },
            ),

            _buildSettingsTile(
              icon: Icons.help,
              title: 'Help & Support',
              subtitle: 'Get help and contact support',
              onTap: () {
                // Navigate to help screen
              },
            ),

            _buildSettingsTile(
              icon: Icons.info,
              title: 'About',
              subtitle: 'App version and information',
              onTap: () {
                _showAboutDialog();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBusinessInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Business Information',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            _buildSettingsTile(
              icon: Icons.store,
              title: 'Business Details',
              subtitle: 'Manage your business information',
              onTap: () {
                // Navigate to business details
              },
            ),

            _buildSettingsTile(
              icon: Icons.inventory,
              title: 'Product Management',
              subtitle: 'Manage your products and pricing',
              onTap: () {
                // Navigate to product management
              },
            ),

            _buildSettingsTile(
              icon: Icons.schedule,
              title: 'Delivery Schedule',
              subtitle: 'Manage delivery times and days',
              onTap: () {
                // Navigate to schedule management
              },
            ),

            _buildSettingsTile(
              icon: Icons.analytics,
              title: 'Business Analytics',
              subtitle: 'View your business performance',
              onTap: () {
                // Navigate to analytics
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
      contentPadding: EdgeInsets.zero,
    );
  }

  Future<void> _pickProfileImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );

    if (pickedFile != null) {
      setState(() {
        _profileImage = File(pickedFile.path);
      });
    }
  }

  void _cancelEditing() {
    setState(() {
      _isEditing = false;
      _profileImage = null;
    });
    _loadUserData(); // Reload original data
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // Upload profile image if changed
      String? imageUrl;
      if (_profileImage != null) {
        // imageUrl = await FirebaseService.uploadImage(
        //   _profileImage!,
        //   'profile_images/${FirebaseService.getCurrentUser()?.uid}',
        // );
      }

      // Update user data
      Map<String, dynamic> userData = {
        'name': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'address': _addressController.text.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
      };

      if (imageUrl != null) {
        userData['profileImage'] = imageUrl;
      }

      // await FirebaseService.updateUser(
      //   FirebaseService.getCurrentUser()!.uid,
      //   userData,
      // );

      setState(() {
        _isEditing = false;
        _isLoading = false;
      });

      Helpers.showSuccessSnackBar(context, 'Profile updated successfully');
    } catch (e) {
      setState(() => _isLoading = false);
      Helpers.showErrorSnackBar(context, 'Failed to update profile: $e');
    }
  }

  void _showLogoutConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(AppStrings.cancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _logout();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text(AppStrings.logout),
          ),
        ],
      ),
    );
  }

  void _logout() async {
    try {
      // await FirebaseService.signOut();
      // Navigate to login screen
      // context.go(AppRoutes.login);
      print('User logged out');
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Failed to logout: $e');
    }
  }

  void _showAboutDialog() {
    showAboutDialog(
      context: context,
      applicationName: AppStrings.appName,
      applicationVersion: '1.0.0',
      applicationIcon: Container(
        height: 60,
        width: 60,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.store, color: Colors.white, size: 32),
      ),
      children: [
        const Text('Connect with local vendors for daily essentials.'),
        const SizedBox(height: 16),
        const Text('© 2025 Local Marketplace. All rights reserved.'),
      ],
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }
}
