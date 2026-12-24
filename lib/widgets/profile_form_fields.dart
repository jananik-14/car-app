import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import 'user_avatar.dart';

class ProfileFormFields extends StatefulWidget {
  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController cityController;
  final TextEditingController dobController;
  final TextEditingController? mobileController;
  final Uint8List? initialProfileImageBytes;
  final Function(XFile?, Uint8List?) onImageChanged;
  final VoidCallback onChanged;
  final String? nameError;
  final String? emailError;
  final String? cityError;
  final String? dobError;

  const ProfileFormFields({
    super.key,
    required this.nameController,
    required this.emailController,
    required this.cityController,
    required this.dobController,
    this.mobileController,
    this.initialProfileImageBytes,
    required this.onImageChanged,
    required this.onChanged,
    this.nameError,
    this.emailError,
    this.cityError,
    this.dobError,
  });

  @override
  State<ProfileFormFields> createState() => _ProfileFormFieldsState();
}

class _ProfileFormFieldsState extends State<ProfileFormFields> {
  Uint8List? _profileImageBytes;
  
  int? selectedDay;
  int? selectedMonth;
  int? selectedYear;
  bool isDateInvalid = false;

  final List<int> days = List.generate(31, (i) => i + 1);
  final List<String> monthNames = [
    'January','February','March','April','May','June',
    'July','August','September','October','November','December'
  ];
  late final List<int> years;

  @override
  void initState() {
    super.initState();
    _profileImageBytes = widget.initialProfileImageBytes;
    years = List.generate(
      (DateTime.now().year - 18) - 1940 + 1,
      (i) => (DateTime.now().year - 18) - i,
    );

    // Parse existing DOB
    if (widget.dobController.text.isNotEmpty) {
      try {
        final parsedDate = DateTime.parse(widget.dobController.text);
        selectedDay = parsedDate.day;
        selectedMonth = parsedDate.month;
        selectedYear = parsedDate.year;
      } catch (_) {
        try {
          final parsedDate = DateFormat('dd MMM yyyy').parse(widget.dobController.text);
          selectedDay = parsedDate.day;
          selectedMonth = parsedDate.month;
          selectedYear = parsedDate.year;
        } catch (_) {}
      }
    }
  }

  @override
  void didUpdateWidget(covariant ProfileFormFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialProfileImageBytes != widget.initialProfileImageBytes) {
      setState(() {
        _profileImageBytes = widget.initialProfileImageBytes;
      });
    }
  }

  void _updateDobController() {
    if (selectedDay != null && selectedMonth != null && selectedYear != null) {
      final date = DateTime(selectedYear!, selectedMonth!, selectedDay!);
      if (date.day != selectedDay) {
        setState(() {
          isDateInvalid = true;
        });
        widget.dobController.text = "";
      } else {
        setState(() {
          isDateInvalid = false;
        });
        widget.dobController.text = date.toIso8601String();
      }
    } else {
      setState(() {
        isDateInvalid = false;
      });
      widget.dobController.text = "";
    }
    widget.onChanged();
  }

  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (pickedFile != null) {
        final name = pickedFile.name.toLowerCase();
        final mime = pickedFile.mimeType?.toLowerCase() ?? '';
        final isJpg = name.endsWith('.jpg') || name.endsWith('.jpeg') || mime == 'image/jpeg';
        final isPng = name.endsWith('.png') || mime == 'image/png';
        if (!isJpg && !isPng) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Only JPG and PNG images are allowed.'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }

        final bytes = await pickedFile.readAsBytes();
        if (bytes.lengthInBytes > 2 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Image size must be less than 2MB.'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }

        setState(() {
          _profileImageBytes = bytes;
        });
        widget.onImageChanged(pickedFile, bytes);
        widget.onChanged();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _removePhoto() {
    setState(() {
      _profileImageBytes = null;
    });
    widget.onImageChanged(null, null);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildProfilePhoto(),
        const SizedBox(height: 32),
        _buildTextField('Full Name *', widget.nameController, TextInputType.name, errorText: widget.nameError),
        if (widget.mobileController != null) ...[
          const SizedBox(height: 16),
          _buildTextField('Mobile Number', widget.mobileController!, TextInputType.phone, readOnly: true),
        ],
        const SizedBox(height: 16),
        _buildTextField('Email Address *', widget.emailController, TextInputType.emailAddress, errorText: widget.emailError),
        const SizedBox(height: 16),
        _buildTextField('City / Location *', widget.cityController, TextInputType.text, errorText: widget.cityError),
        const SizedBox(height: 16),
        _buildDobRow(),
      ],
    );
  }

  Widget _buildProfilePhoto() {
    return Column(
      children: [
        Stack(
          alignment: Alignment.bottomRight,
          children: [
            _profileImageBytes != null
                ? ClipOval(
                    child: Image.memory(
                      _profileImageBytes!,
                      width: 100,
                      height: 100,
                      fit: BoxFit.cover,
                    ),
                  )
                : UserAvatar(
                    widget.mobileController?.text,
                    widget.nameController.text.isNotEmpty ? widget.nameController.text : null,
                    size: 100,
                  ),
            GestureDetector(
              onTap: _pickImage,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: AppColors.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.camera_alt,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        if (_profileImageBytes != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _removePhoto,
            icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
            label: const Text(
              'Remove photo',
              style: TextStyle(color: Colors.red, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDobDropdown<T>({
    required String label,
    required T? value,
    required List<T> items,
    required String Function(T) itemLabel,
    required void Function(T?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.outlineVariant.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              menuMaxHeight: 280,
              hint: Text('--', style: TextStyle(color: Colors.grey.shade400)),
              icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF001128), size: 20),
              borderRadius: BorderRadius.circular(12),
              dropdownColor: Colors.white,
              items: items.map((item) {
                return DropdownMenuItem<T>(
                  value: item,
                  child: Text(itemLabel(item), style: const TextStyle(fontSize: 14, color: Color(0xFF001128))),
                );
              }).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDobRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Date of Birth',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildDobDropdown<int>(
                label: 'Day',
                value: selectedDay,
                items: days,
                itemLabel: (d) => d.toString().padLeft(2, '0'),
                onChanged: (val) {
                  setState(() => selectedDay = val);
                  _updateDobController();
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _buildDobDropdown<int>(
                label: 'Month',
                value: selectedMonth,
                items: List.generate(12, (i) => i + 1),
                itemLabel: (m) => monthNames[m - 1].substring(0, 3),
                onChanged: (val) {
                  setState(() => selectedMonth = val);
                  _updateDobController();
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildDobDropdown<int>(
                label: 'Year',
                value: selectedYear,
                items: years,
                itemLabel: (y) => y.toString(),
                onChanged: (val) {
                  setState(() => selectedYear = val);
                  _updateDobController();
                },
              ),
            ),
          ],
        ),
        if (isDateInvalid || widget.dobError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8.0, left: 4.0),
            child: Text(
              isDateInvalid ? 'Please select a valid date.' : widget.dobError!,
              style: TextStyle(
                color: Colors.red.shade700,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    TextInputType keyboardType, {
    bool readOnly = false,
    VoidCallback? onTap,
    String? errorText,
  }) {
    final hasError = errorText != null && errorText.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          readOnly: readOnly,
          onTap: onTap,
          onChanged: (_) => widget.onChanged(),
          style: TextStyle(
            color: readOnly && label == 'Mobile Number' ? Colors.grey.shade600 : Colors.black87,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: readOnly && label == 'Mobile Number' ? Colors.grey.shade50 : Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: hasError ? Colors.red.shade400 : Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: hasError ? Colors.red.shade400 : AppColors.outlineVariant.withValues(alpha: 0.7),
                width: hasError ? 1.5 : 1.0,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: hasError ? Colors.red.shade600 : AppColors.secondaryContainer,
                width: 1.5,
              ),
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 6.0, left: 4.0),
            child: Text(
              errorText,
              style: TextStyle(
                color: Colors.red.shade700,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }
}
