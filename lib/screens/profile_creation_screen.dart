import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import '../utils/profile_storage_helper.dart';
import '../services/admin_clients_store.dart';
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
  bool _hasSubmitted = false;
  String? _nameError;
  String? _emailError;
  String? _cityError;
  String? _dobError;
  String? _kycError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _cityController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  String? _validateName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Full Name is required.';
    }
    if (trimmed.length < 3) {
      return 'Full Name must be at least 3 characters.';
    }
    if (!RegExp(r"^[a-zA-Z\s.'-]+$").hasMatch(trimmed)) {
      return 'Full Name can only contain letters and spaces.';
    }
    return null;
  }

  String? _validateEmail(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Email Address is required.';
    }
    if (trimmed != trimmed.toLowerCase()) {
      return 'Please enter your email address in lowercase.';
    }
    final regex = RegExp(r"^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9-]+(\.[a-z0-9-]+)+$");
    if (!regex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  String? _validateCity(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'City is required.';
    }
    if (trimmed.length < 2 || !RegExp(r"^[a-zA-Z\s.'-]+$").hasMatch(trimmed)) {
      return 'Please enter a valid city name.';
    }
    return null;
  }

  String? _validateDob(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Date of Birth is required.';
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      return 'Please select a valid Date of Birth.';
    }
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final dobDate = DateTime(parsed.year, parsed.month, parsed.day);
    if (dobDate.isAfter(todayDate)) {
      return 'Date of Birth cannot be in the future.';
    }
    return null;
  }

  String? _validateKyc() {
    if (_kycDocumentBytes == null ||
        _kycDocumentBytes!.isEmpty ||
        _kycFileName == null ||
        _kycFileName!.trim().isEmpty) {
      return 'KYC verification document is required.';
    }
    return null;
  }

  bool _validateAllFields({bool showAllErrors = false}) {
    final nameErr = _validateName(_nameController.text);
    final emailErr = _validateEmail(_emailController.text);
    final cityErr = _validateCity(_cityController.text);
    final dobErr = _validateDob(_dobController.text);
    final kycErr = _validateKyc();

    setState(() {
      if (showAllErrors || _hasSubmitted) {
        _nameError = nameErr;
        _emailError = emailErr;
        _cityError = cityErr;
        _dobError = dobErr;
        _kycError = kycErr;
      } else {
        // Show lowercase email error immediately if user types uppercase
        final rawEmail = _emailController.text.trim();
        _emailError = (rawEmail.isNotEmpty && rawEmail != rawEmail.toLowerCase())
            ? 'Please enter your email address in lowercase.'
            : null;
      }
    });

    return nameErr == null &&
        emailErr == null &&
        cityErr == null &&
        dobErr == null &&
        kycErr == null;
  }

  Future<void> _saveAndContinue() async {
    _hasSubmitted = true;
    if (!_validateAllFields(showAllErrors: true)) return;

    final phone = AuthService().currentPhone;
    if (phone == null) return; // Fallback, shouldn't happen

    final cleanName = _nameController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final cleanEmail = _emailController.text.trim();
    final cleanCity = _cityController.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final cleanDob = _dobController.text.trim();

    final normPhone = ProfileStorageHelper.normalizePhone(phone);
    await ProfileStorageHelper.saveProfileField(phone, 'user_name', cleanName);
    await ProfileStorageHelper.saveProfileField(phone, 'user_email', cleanEmail);
    await ProfileStorageHelper.saveProfileField(phone, 'user_city', cleanCity);
    await ProfileStorageHelper.saveProfileField(phone, 'user_dob', cleanDob);
    // Profile completion is now evaluated dynamically based on fields and KYC
    
    final blob = BlobStorage();
    if (_profileImageBytes != null) {
      await blob.put('$normPhone/avatar', _profileImageBytes!);
      await ProfileStorageHelper.setHasProfilePhoto(phone, true);
      UserAvatar.refresh(phone);
    }

    if (_kycDocumentBytes != null) {
      final prefs = await SharedPreferences.getInstance();
      await blob.put('$normPhone/kyc', _kycDocumentBytes!);
      await prefs.setBool('kyc_uploaded_$normPhone', true);
      await prefs.setBool('kyc_uploaded_$phone', true);
      if (_kycFileName != null) {
        await prefs.setString('kyc_file_name_$normPhone', _kycFileName!);
        await prefs.setString('kyc_file_name_$phone', _kycFileName!);
      }
    }
    
    if (mounted) {
      AdminClientsStore().updateLoginName(phone, cleanName);
      AdminNotificationStore().addNotification('New client registered: $cleanName', 'client');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile completed successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
      context.go('/terms');
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 360;
    final isMobile = width < 600;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        // Prevent accidental bypass of mandatory first-time profile completion.
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 12.0 : (isMobile ? 16.0 : 24.0), vertical: 12.0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 150,
                      height: 150,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: AppColors.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          'assets/images/logo.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Complete Your Profile',
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                            color: AppColors.primary,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Please provide your details to get started.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.outline,
                            height: 1.45,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),

                    Container(
                      padding: EdgeInsets.all(isCompact ? 12.0 : (isMobile ? 16.0 : 24.0)),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.outlineVariant.withValues(alpha: 0.4),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ProfileFormFields(
                            nameController: _nameController,
                            emailController: _emailController,
                            cityController: _cityController,
                            dobController: _dobController,
                            nameError: _nameError,
                            emailError: _emailError,
                            cityError: _cityError,
                            dobError: _dobError,
                            onImageChanged: (file, bytes) {
                              _profileImageBytes = bytes;
                            },
                            onChanged: () => _validateAllFields(),
                          ),
                          const SizedBox(height: 24),
                          KycUploadField(
                            errorText: _kycError,
                            onChanged: (fileName, bytes) {
                              _kycFileName = fileName;
                              _kycDocumentBytes = bytes;
                              _validateAllFields();
                            },
                          ),
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton(
                              onPressed: _saveAndContinue,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.secondaryContainer, // orange #fb7800
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: Text(
                                'Complete Profile',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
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
