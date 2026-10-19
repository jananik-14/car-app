import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../utils/profile_storage_helper.dart';
import '../services/admin_notification_store.dart';
import '../widgets/profile_form_fields.dart';
import '../widgets/kyc_upload_field.dart';
import '../services/auth_service.dart';
import '../utils/blob_storage.dart';
import '../widgets/user_avatar.dart';
class ProfileCreationScreen extends StatefulWidget {
  const ProfileCreationScreen({super.key});

  @override
  State<ProfileCreationScreen> createState() => _ProfileCreationScreenState();
}

class _ProfileCreationScreenState extends State<ProfileCreationScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  
  Uint8List? _profileImageBytes;
  String? _kycFileName;
  Uint8List? _kycDocumentBytes;
  bool _isFormValid = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _cityController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  void _validateForm() {
    bool isValid = true;
    String? error;

    if (_nameController.text.trim().length < 3) {
      isValid = false;
      error = 'Full Name must be at least 3 characters.';
    } else if (!_isValidEmail(_emailController.text.trim())) {
      isValid = false;
      error = 'Please enter a valid email address.';
    } else if (_cityController.text.trim().isEmpty) {
      isValid = false;
      error = 'City / Location is required.';
    } else if (_kycDocumentBytes == null) {
      isValid = false;
      error = 'KYC document is required.';
    }

    setState(() {
      _isFormValid = isValid;
      _errorMessage = error;
    });
  }

  bool _isValidEmail(String email) {
    final regex = RegExp(r"^[a-zA-Z0-9.a-zA-Z0-9.!#$%&'*+-/=?^_`{|}~]+@[a-zA-Z0-9]+\.[a-zA-Z]+");
    return regex.hasMatch(email);
  }

  Future<void> _saveAndContinue() async {
    if (!_isFormValid) return;

    final phone = AuthService().currentPhone;
    if (phone == null) return; // Fallback, shouldn't happen

    final normPhone = ProfileStorageHelper.normalizePhone(phone);
    await ProfileStorageHelper.saveProfileField(phone, 'user_name', _nameController.text.trim());
    await ProfileStorageHelper.saveProfileField(phone, 'user_email', _emailController.text.trim());
    await ProfileStorageHelper.saveProfileField(phone, 'user_city', _cityController.text.trim());
    await ProfileStorageHelper.saveProfileField(phone, 'user_dob', _dobController.text.trim());
    // Profile completion is now evaluated dynamically based on fields and KYC
    
    final blob = BlobStorage();
    if (_profileImageBytes != null) {
      await blob.put('$normPhone/avatar', _profileImageBytes!);
      await ProfileStorageHelper.setHasProfilePhoto(phone, true);
      UserAvatar.refresh(phone);
    }

    if (_kycDocumentBytes != null) {
      final prefs = await SharedPreferences.getInstance();
      await blob.put('$phone/kyc', _kycDocumentBytes!);
      await prefs.setBool('kyc_uploaded_$phone', true);
      if (_kycFileName != null) {
        await prefs.setString('kyc_file_name_$phone', _kycFileName!);
      }
    }
    
    if (mounted) {
      final fullName = _nameController.text.trim();
      AdminNotificationStore().addNotification('New client registered: $fullName', 'client');
      context.go('/terms');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Complete Your Profile'),
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false, // No back button
        titleTextStyle: const TextStyle(
          color: AppColors.primary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 16),
              Image.asset(
                'assets/images/logo.png', 
                height: 160, 
                width: 160, 
                fit: BoxFit.contain
              ),
              const SizedBox(height: 32),
              const Text(
                'One Last Step!',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'We need a few details before you can start bidding or selling',
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              
              ProfileFormFields(
                nameController: _nameController,
                emailController: _emailController,
                cityController: _cityController,
                dobController: _dobController,
                onImageChanged: (file, bytes) {
                  _profileImageBytes = bytes;
                },
                onChanged: _validateForm,
              ),
              
              const SizedBox(height: 24),
              KycUploadField(
                onChanged: (fileName, bytes) {
                  _kycFileName = fileName;
                  _kycDocumentBytes = bytes;
                  _validateForm();
                },
              ),
              
              if (_errorMessage != null) ...[
                const SizedBox(height: 16),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
              
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isFormValid ? _saveAndContinue : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondaryContainer, // orange #fb7800
                    disabledBackgroundColor: Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Continue',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
),
    );
  }
}
