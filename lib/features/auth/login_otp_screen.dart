import 'dart:async';

import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/auth/utils/social_auth_helper.dart';
import 'package:loyallig_flutter/features/auth/widgets/primary_button.dart';
import 'package:loyallig_flutter/features/profile/widgets/profile_verification_widgets.dart';

class LoginOtpScreen extends StatefulWidget {
  const LoginOtpScreen({
    required this.email,
    required this.authProvider,
    super.key,
  });

  final String email;
  final String authProvider;

  @override
  State<LoginOtpScreen> createState() => _LoginOtpScreenState();
}

class _LoginOtpScreenState extends State<LoginOtpScreen> {
  static const int _initialCountdownSeconds = 300;

  final AuthService _authService = AuthService();
  final OtpBoxesController _otp = OtpBoxesController();

  Timer? _timer;
  int _secondsRemaining = _initialCountdownSeconds;
  bool _loading = false;
  bool _resending = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _startTimer();
    _otp.clear(requestFirstFocus: true, isMounted: () => mounted);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsRemaining = _initialCountdownSeconds);

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  void _clearError() {
    if (_errorMessage != null) {
      setState(() => _errorMessage = null);
    }
  }

  String _resolveDescription() {
    final normalized = widget.authProvider.trim().toLowerCase();
    if (normalized == 'google') {
      return tr('auth_login_otp_desc_provider', {'provider': 'Google'});
    }
    if (normalized == 'apple') {
      return tr('auth_login_otp_desc_provider', {'provider': 'Apple'});
    }
    return tr('auth_login_otp_desc_generic');
  }

  Future<void> _handleVerify() async {
    if (_loading || _resending) return;

    final code = _otp.code;
    if (code.length < 6) {
      setState(() => _errorMessage = tr('change_email_otp_incomplete'));
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final deviceId = await DeviceHelper.getDeviceId();
      final deviceName = await DeviceHelper.getDeviceName();

      final session = await _authService.loginWithFields(
        email: widget.email.trim(),
        otpCode: code,
        deviceId: deviceId,
        deviceName: deviceName,
      );

      _timer?.cancel();
      if (!mounted) return;
      setState(() => _loading = false);

      SocialAuthHelper.navigateAfterAuth(context, session: session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = SocialAuthHelper.extractErrorMessage(
          e,
          fallbackMessage: tr('auth_login_failed'),
        );
      });
    }
  }

  Future<void> _handleResend() async {
    if (_secondsRemaining > 0 || _resending || _loading) return;

    setState(() {
      _resending = true;
      _errorMessage = null;
    });

    try {
      await _authService.initiateLogin(widget.email);
      if (!mounted) return;

      setState(() => _resending = false);
      _otp.clear(requestFirstFocus: true, isMounted: () => mounted);
      _startTimer();

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(tr('auth_login_otp_sent')),
            backgroundColor: const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _errorMessage = SocialAuthHelper.extractErrorMessage(
          e,
          fallbackMessage: tr('auth_login_failed'),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark
        ? AppColors.darkBackground
        : AppColors.background;
    final cardBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF9FAFB);
    final textColor = isDark ? AppColors.darkText : AppColors.text;
    final secondaryTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : AppColors.secondaryText;
    final borderColor = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFE5E7EB);

    return SwipeBackWrapper(
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF171717)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF303030)
                                : const Color(0xFFE5E7EB),
                          ),
                        ),
                        child: Icon(
                          Icons.chevron_left,
                          color: textColor,
                          size: 26,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          tr('auth_login_title'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 12),
                      const ProfileStageHeaderIcon(
                        icon: Icons.mark_email_read_outlined,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr('auth_login_otp_title'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _resolveDescription(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: secondaryTextColor,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ProfileEmailPill(
                        email: widget.email,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textColor: textColor,
                        onEditTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(height: 28),
                      ProfileOtpBoxes(
                        controllers: _otp.controllers,
                        focusNodes: _otp.focusNodes,
                        keyboardFocusNodes: _otp.keyboardFocusNodes,
                        hasError:
                            _errorMessage != null &&
                            _errorMessage!.trim().isNotEmpty,
                        onDigitChanged: (index, val) => _otp.onDigitChanged(
                          index,
                          val,
                          onClearError: _clearError,
                          onCompleted: _handleVerify,
                        ),
                        onKeyDown: _otp.onKeyDown,
                        onPaste: () => unawaited(
                          _otp.handleClipboardPaste(
                            isMounted: () => mounted,
                            onClearError: _clearError,
                            onCompleted: _handleVerify,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_errorMessage != null &&
                          _errorMessage!.trim().isNotEmpty)
                        ProfileErrorBanner(message: _errorMessage!),
                      ProfileOtpTimerResend(
                        secondsRemaining: _secondsRemaining,
                        resending: _resending,
                        onResend: _handleResend,
                      ),
                      const SizedBox(height: 32),
                      PrimaryButton(
                        label: _loading
                            ? tr('common_loading')
                            : tr('auth_login_otp_verify_btn'),
                        onPressed: (_loading || _resending)
                            ? () {}
                            : _handleVerify,
                        height: 52,
                        borderRadius: 12,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
