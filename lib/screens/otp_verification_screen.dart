import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../services/auth_api.dart';
import '../services/admin_notification_store.dart';
import '../utils/profile_storage_helper.dart';
import '../services/subscription_store.dart';
import '../services/auth_service.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber;
  const OtpVerificationScreen({super.key, this.phoneNumber = ''});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final List<TextEditingController> _controllers = List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());
  
  bool _isVerifying = false;
  String _errorMessage = '';
  
  int _failedAttempts = 0;
  bool _isLocked = false;
  int _lockTimer = 0;
  Timer? _lockTimerObj;

  int _resendTimer = 30;
  Timer? _resendTimerObj;

  int _expiryTimer = 300; // 5 minutes
  Timer? _expiryTimerObj;
  bool _isExpired = false;

  @override
  void initState() {
    super.initState();
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNodes[0].requestFocus();
      setState(() {});
    });

    for (var node in _focusNodes) {
      node.addListener(() {
        setState(() {});
      });
    }

    _startResendTimer();
    _startExpiryTimer();
  }

  void _startResendTimer() {
    _resendTimer = 30;
    _resendTimerObj?.cancel();
    _resendTimerObj = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_resendTimer > 0) {
          _resendTimer--;
        } else {
          timer.cancel();
        }
      });
    });
  }

  void _startExpiryTimer() {
    _expiryTimer = 300;
    _isExpired = false;
    _expiryTimerObj?.cancel();
    _expiryTimerObj = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_expiryTimer > 0) {
          _expiryTimer--;
        } else {
          _isExpired = true;
          timer.cancel();
        }
      });
    });
  }

  void _startLockTimer() {
    _isLocked = true;
    _lockTimer = 30;
    _lockTimerObj?.cancel();
    _lockTimerObj = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_lockTimer > 0) {
          _lockTimer--;
        } else {
          _isLocked = false;
          _failedAttempts = 0;
          _errorMessage = '';
          timer.cancel();
        }
      });
    });
  }

  void _handleResend() async {
    if (_resendTimer > 0) return;
    setState(() {
      _errorMessage = '';
      for (var c in _controllers) { c.clear(); }
    });
    await AuthApi.sendOtp(widget.phoneNumber);
    if (!mounted) return;
    _startResendTimer();
    _startExpiryTimer();
  }

  @override
  void dispose() {
    _resendTimerObj?.cancel();
    _expiryTimerObj?.cancel();
    _lockTimerObj?.cancel();
    for (var c in _controllers) { c.dispose(); }
    for (var f in _focusNodes) { f.dispose(); }
    super.dispose();
  }
  
  bool get _isComplete => _controllers.every((c) => c.text.isNotEmpty);
  String get _enteredOtp => _controllers.map((c) => c.text).join();

  Future<void> _handleVerify() async {
    if (!_isComplete || _isLocked || _isExpired) return;
    
    setState(() {
      _isVerifying = true;
      _errorMessage = '';
    });
    
    bool isValid = await AuthApi.verifyOtp(widget.phoneNumber, _enteredOtp);
    
    if (!mounted) return;
    
    if (isValid) {
      _expiryTimerObj?.cancel();
      _resendTimerObj?.cancel();
      
      await AuthService().login(widget.phoneNumber);
      await SubscriptionStore().init(widget.phoneNumber);
      
      if (AuthService.currentUserRole == 'admin') {
        if (context.mounted) context.go('/admin');
        return;
      }

      final bool isProfileComplete = await ProfileStorageHelper.isProfileComplete(widget.phoneNumber);
      final bool isTermsAccepted = await ProfileStorageHelper.isTermsAccepted(widget.phoneNumber);

      final realName = await ProfileStorageHelper.getProfileField(widget.phoneNumber, 'user_name');
      final displayName = (realName != null && realName.isNotEmpty) ? realName : widget.phoneNumber;
      AdminNotificationStore().addNotification('Client login: $displayName logged in', 'login');
      
      if (!isProfileComplete) {
        if (context.mounted) context.go('/profile_creation');
      } else if (!isTermsAccepted) {
        if (context.mounted) context.go('/terms');
      } else {
        if (context.mounted) context.go('/browse');
      }
    } else {
      _failedAttempts++;
      if (_failedAttempts >= 3) {
        _errorMessage = 'Too many failed attempts. Locked for 30s.';
        for (var c in _controllers) { c.clear(); }
        _startLockTimer();
      } else {
        _errorMessage = 'Invalid OTP';
        for (var c in _controllers) { c.clear(); }
        _focusNodes[0].requestFocus();
      }
      setState(() {
        _isVerifying = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const lightBlueGrey = Color(0xFFEEF1F7);
    final isCompact = MediaQuery.sizeOf(context).width < 360;
    final boxSpacing = isCompact ? 6.0 : 14.0;
    final formattedTimer = '00:${_resendTimer.toString().padLeft(2, '0')}';

    Widget content = Padding(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 8.0 : 20.0, vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Wheels2Drive Logo (exact match to LoginScreen)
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
          const SizedBox(height: 20),

          Text(
            'Verify Your Number',
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                  letterSpacing: -0.4,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),

          Text(
            'Enter the 4-digit verification code sent to your mobile number.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.outline,
                  height: 1.45,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: lightBlueGrey,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.phoneNumber.isNotEmpty ? widget.phoneNumber : '+91 98765 43210',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => context.pop(),
                  child: Row(
                    children: [
                      Text(
                        'Change',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: AppColors.secondaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.edit,
                        color: AppColors.secondaryContainer,
                        size: 14,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < 4; i++) ...[
                _buildOtpBox(i, isCompact: isCompact),
                if (i < 3) SizedBox(width: boxSpacing),
              ]
            ],
          ),

          if (_errorMessage.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 14.0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 16, color: Colors.red.shade700),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _errorMessage,
                      style: TextStyle(
                        color: Colors.red.shade700,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 24),

          if (_isExpired)
            GestureDetector(
              onTap: _handleResend,
              child: Text(
                'OTP expired. Resend OTP',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.secondaryContainer,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.secondaryContainer,
                    ),
              ),
            )
          else if (_resendTimer > 0)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.access_time, size: 16, color: AppColors.outline),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Resend code in $formattedTimer',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.outline,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            )
          else
            GestureDetector(
              onTap: _handleResend,
              child: Text(
                'Resend OTP',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.secondaryContainer,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.secondaryContainer,
                    ),
              ),
            ),

          const SizedBox(height: 28),

          ElevatedButton(
            onPressed: (_isComplete && !_isVerifying && !_isLocked && !_isExpired) ? _handleVerify : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondaryContainer,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
              disabledBackgroundColor: Colors.grey.shade300,
              disabledForegroundColor: Colors.grey.shade600,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isVerifying)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                else ...[
                  Text(
                    'Verify OTP',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: (_isComplete && !_isVerifying && !_isLocked && !_isExpired)
                              ? Colors.white
                              : Colors.grey.shade600,
                        ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward, size: 18),
                ]
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  decoration: const BoxDecoration(
                    color: lightBlueGrey,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, color: AppColors.primary),
                    onPressed: () => context.pop(),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: content,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtpBox(int index, {bool isCompact = false}) {
    bool isActive = _focusNodes[index].hasFocus;
    final boxSize = isCompact ? 44.0 : 62.0;
    return Container(
      width: boxSize,
      height: boxSize,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? AppColors.secondaryContainer : AppColors.outlineVariant.withValues(alpha: 0.7),
          width: isActive ? 2.0 : 1.2,
        ),
        boxShadow: isActive ? [
          BoxShadow(
            color: AppColors.secondaryContainer.withValues(alpha: 0.14),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ] : [],
      ),
      child: Center(
        child: KeyboardListener(
          focusNode: FocusNode(), // Dummy focus node just to catch keyboard events
          onKeyEvent: (event) {
            if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.backspace) {
              if (_controllers[index].text.isEmpty && index > 0) {
                _focusNodes[index - 1].requestFocus();
                _controllers[index - 1].clear();
                setState(() {});
              }
            }
          },
          child: TextField(
            controller: _controllers[index],
            focusNode: _focusNodes[index],
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            maxLength: 4, // allow paste
            enabled: !_isLocked,
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              counterText: '',
              contentPadding: EdgeInsets.zero,
            ),
            onChanged: (value) {
              if (value.length > 1) {
                // Paste detected
                String val = value.substring(0, value.length > 4 ? 4 : value.length);
                for (int i = 0; i < val.length; i++) {
                  _controllers[i].text = val[i];
                }
                _focusNodes[val.length < 4 ? val.length : 3].requestFocus();
                setState(() {});
              } else {
                if (value.isNotEmpty && index < 3) {
                  _focusNodes[index + 1].requestFocus();
                } else if (value.isEmpty && index > 0) {
                  _focusNodes[index - 1].requestFocus();
                }
                setState(() {});
              }
            },
          ),
        ),
      ),
    );
  }
}
