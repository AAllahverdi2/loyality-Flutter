import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/routes/smooth_page_route.dart';
import 'package:loyallig_flutter/core/services/pin_code_service.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/auth/widgets/primary_button.dart';
import 'package:loyallig_flutter/features/profile/pin_code_settings_screen.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:loyallig_flutter/features/profile/widgets/profile_verification_widgets.dart';

class DeleteAccountScreen extends StatefulWidget {
  final String? currentEmail;
  final bool? isHideEmail;
  final bool? hasPinCode;

  const DeleteAccountScreen({
    this.currentEmail,
    this.isHideEmail,
    this.hasPinCode,
    super.key,
  });

  /// Hesabı silmə axınını başlatmazdan əvvəl istifadəçidən təsdiq alır.
  static Future<void> confirmAndOpen(
    BuildContext context, {
    String? currentEmail,
    bool? isHideEmail,
    bool? hasPinCode,
  }) async {
    final cached = ProfileService.cachedProfile;
    final effectiveIsHideEmail = isHideEmail ?? cached?.isHideEmail ?? false;
    final effectiveHasPinCode = hasPinCode ?? cached?.hasPinCode;
    final effectiveEmail = effectiveIsHideEmail
        ? ''
        : (currentEmail ?? cached?.email ?? '').trim();

    final confirmed = await showProfileConfirmDialog(
      context,
      icon: Icons.delete_forever_outlined,
      title: tr('delete_account_confirm_title'),
      description: effectiveIsHideEmail
          ? tr('delete_account_confirm_pin_desc')
          : tr('delete_account_confirm_desc'),
      confirmLabel: effectiveIsHideEmail
          ? tr('delete_account_confirm_pin_proceed')
          : tr('delete_account_confirm_proceed'),
      email: effectiveEmail.isNotEmpty ? effectiveEmail : null,
      accentColor: const Color(0xFFDC2626),
    );

    if (!confirmed || !context.mounted) return;

    await Navigator.of(context).push<void>(
      SmoothPageRoute<void>(
        builder: (_) => DeleteAccountScreen(
          currentEmail: effectiveEmail.isNotEmpty ? effectiveEmail : null,
          isHideEmail: effectiveIsHideEmail,
          hasPinCode: effectiveHasPinCode,
        ),
      ),
    );
  }

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  static const int _initialCountdownSeconds = 300;
  static const Color _dangerColor = Color(0xFFDC2626);

  final ProfileService _profileService = ProfileService();
  final OtpBoxesController _otp = OtpBoxesController();

  String _currentEmail = '';
  bool _isHideEmail = false;
  bool _hasPinCode = true;
  bool _resolvingMode = false;
  String _pinInput = '';
  bool _hasSentCode = false;
  bool _loading = false;
  bool _resending = false;
  String? _errorMessage;

  Timer? _timer;
  int _secondsRemaining = _initialCountdownSeconds;

  @override
  void initState() {
    super.initState();
    final cached = ProfileService.cachedProfile;
    if (widget.isHideEmail != null) {
      _isHideEmail = widget.isHideEmail!;
      _hasPinCode = widget.hasPinCode ?? cached?.hasPinCode ?? true;
      _currentEmail = _isHideEmail
          ? ''
          : (widget.currentEmail ?? cached?.email ?? '').trim();
      if (_isHideEmail) {
        if (widget.hasPinCode == null && cached == null) {
          _checkLocalPinAvailability();
        }
      } else {
        _initAndSendCode();
      }
    } else if (cached != null) {
      _isHideEmail = cached.isHideEmail;
      _hasPinCode = widget.hasPinCode ?? cached.hasPinCode;
      _currentEmail = _isHideEmail
          ? ''
          : (widget.currentEmail ?? cached.email ?? '').trim();
      if (!_isHideEmail) {
        _initAndSendCode();
      }
    } else {
      _currentEmail = (widget.currentEmail ?? '').trim();
      if (_currentEmail.isEmpty) {
        _resolveModeAndInit();
      } else {
        _initAndSendCode();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _checkLocalPinAvailability() async {
    final hasPin = await TokenStorage.hasPinCode();
    if (!mounted) return;
    setState(() => _hasPinCode = hasPin);
  }

  Future<void> _resolveModeAndInit() async {
    setState(() => _resolvingMode = true);
    try {
      final profile = await _profileService.getMyProfile();
      if (!mounted) return;
      final isHide = profile?.isHideEmail ?? false;
      final hasPin = widget.hasPinCode ?? profile?.hasPinCode ?? true;
      setState(() {
        _isHideEmail = isHide;
        _hasPinCode = hasPin;
        _currentEmail = isHide
            ? ''
            : (_currentEmail.isNotEmpty
                ? _currentEmail
                : (profile?.email ?? '').trim());
        _resolvingMode = false;
      });
      if (!isHide) {
        await _sendCode(isInitial: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _resolvingMode = false);
      await _sendCode(isInitial: true);
    }
  }

  Future<void> _initAndSendCode() async {
    if (_currentEmail.isEmpty) {
      try {
        final profile = await _profileService.getMyProfile();
        if (mounted && profile != null) {
          if (profile.isHideEmail) {
            setState(() {
              _isHideEmail = true;
              _hasPinCode = widget.hasPinCode ?? profile.hasPinCode;
              _currentEmail = '';
            });
            return;
          }
          if (profile.email != null) {
            setState(() {
              _currentEmail = profile.email!.trim();
            });
          }
        }
      } catch (_) {}
    }
    await _sendCode(isInitial: true);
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

  void _showSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF16A34A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  Future<void> _sendCode({bool isInitial = false}) async {
    if (_loading || _resending) return;

    setState(() {
      if (isInitial || !_hasSentCode) {
        _loading = true;
      } else {
        _resending = true;
      }
      _errorMessage = null;
    });

    try {
      await _profileService.sendDeleteAccountCode();
      if (!mounted) return;

      setState(() {
        _hasSentCode = true;
        _loading = false;
        _resending = false;
        _errorMessage = null;
      });

      _otp.clear(requestFirstFocus: true, isMounted: () => mounted);
      _startTimer();

      if (!isInitial) {
        _showSnackbar(tr('change_email_code_sent'));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _resending = false;
        _errorMessage = ProfileService.extractErrorMessage(e);
      });
    }
  }

  Future<void> _handleConfirmDelete() async {
    if (_loading) return;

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
      await _profileService.deleteMyAccount(code);
      _timer?.cancel();
      // Backend sessiyaları artıq bağladığı üçün yalnız lokal sessiyanı təmizləyirik
      await AuthService().clearLocalSession(unregisterPushToken: false);

      if (!mounted) return;
      _showSnackbar(tr('delete_account_success'));
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = ProfileService.extractErrorMessage(e);
      });
    }
  }

  void _onPinDigitTap(String digit) {
    if (_loading || _pinInput.length >= 4) return;
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
    setState(() {
      _pinInput += digit;
      _errorMessage = null;
    });
    if (_pinInput.length == 4) {
      unawaited(_handleConfirmPinDelete());
    }
  }

  void _onPinBackspaceTap() {
    if (_loading || _pinInput.isEmpty) return;
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
    setState(() {
      _pinInput = _pinInput.substring(0, _pinInput.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _handleConfirmPinDelete() async {
    if (_loading) return;
    if (_pinInput.length < 4) {
      setState(() => _errorMessage = tr('delete_account_pin_incomplete'));
      return;
    }

    final pinToVerify = _pinInput;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final isPinValid = await PinCodeService.instance.verifyPinCode(
        pinToVerify,
        allowOfflineFallback: false,
      );
      if (!mounted) return;

      if (!isPinValid) {
        unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
        setState(() {
          _loading = false;
          _pinInput = '';
          _errorMessage = tr('pin_code_invalid');
        });
        return;
      }

      // Gizli e-poçt zamanı OTP göndərilmir, PIN təsdiqindən sonra code: null göndərilir
      await _profileService.deleteMyAccount(null);
      await AuthService().clearLocalSession(unregisterPushToken: false);

      if (!mounted) return;
      _showSnackbar(tr('delete_account_success'));
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
      setState(() {
        _loading = false;
        _pinInput = '';
        _errorMessage = ProfileService.extractErrorMessage(e);
      });
    }
  }

  Future<void> _openPinSetup() async {
    final result = await Navigator.of(context).push<bool>(
      SmoothPageRoute<bool>(
        builder: (_) => const PinCodeSettingsScreen(showHeader: true),
      ),
    );
    if (!mounted) return;
    if (result == true || await TokenStorage.hasPinCode()) {
      if (!mounted) return;
      setState(() {
        _hasPinCode = true;
        _pinInput = '';
        _errorMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? const Color(0xFF000000) : Colors.white;
    final cardBg = isDark ? const Color(0xFF18181B) : const Color(0xFFF9FAFB);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE5E7EB);

    return SwipeBackWrapper(
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xFF171717) : Colors.white,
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
                          tr('delete_account_title'),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: _buildBody(
                    cardBg: cardBg,
                    textColor: textColor,
                    secondaryTextColor: secondaryTextColor,
                    borderColor: borderColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required Color cardBg,
    required Color textColor,
    required Color secondaryTextColor,
    required Color borderColor,
  }) {
    if (_resolvingMode) {
      return const Padding(
        padding: EdgeInsets.only(top: 64),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.base),
        ),
      );
    }

    if (_isHideEmail) {
      return _buildPinDeleteBody(
        cardBg: cardBg,
        textColor: textColor,
        secondaryTextColor: secondaryTextColor,
        borderColor: borderColor,
      );
    }

    if (!_hasSentCode && _loading) {
      return Padding(
        padding: const EdgeInsets.only(top: 64),
        child: Column(
          children: [
            const CircularProgressIndicator(color: AppColors.base),
            const SizedBox(height: 20),
            Text(
              tr('delete_account_sending_code'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                color: secondaryTextColor,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    if (!_hasSentCode && _errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Column(
          children: [
            const ProfileStageHeaderIcon(
              icon: Icons.delete_outline_rounded,
              color: _dangerColor,
            ),
            const SizedBox(height: 16),
            Text(
              tr('delete_account_otp_title'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 16),
            ProfileErrorBanner(message: _errorMessage!),
            const SizedBox(height: 16),
            PrimaryButton(
              label: tr('change_email_send_code_btn'),
              onPressed: () => _sendCode(isInitial: true),
              height: 52,
              borderRadius: 14,
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 12),
        const ProfileStageHeaderIcon(
          icon: Icons.delete_forever_outlined,
          color: _dangerColor,
        ),
        const SizedBox(height: 16),
        Text(
          tr('delete_account_otp_title'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('delete_account_otp_desc'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: secondaryTextColor,
            height: 1.45,
          ),
        ),
        if (_currentEmail.isNotEmpty) ...[
          const SizedBox(height: 12),
          ProfileEmailPill(
            email: _currentEmail,
            cardBg: cardBg,
            borderColor: borderColor,
            textColor: textColor,
            accentColor: _dangerColor,
          ),
        ],
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: _dangerColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('delete_account_grace_note'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: secondaryTextColor,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ProfileOtpBoxes(
          controllers: _otp.controllers,
          focusNodes: _otp.focusNodes,
          keyboardFocusNodes: _otp.keyboardFocusNodes,
          hasError: _errorMessage != null && _errorMessage!.trim().isNotEmpty,
          onDigitChanged: (index, val) => _otp.onDigitChanged(
            index,
            val,
            onClearError: _clearError,
            onCompleted: _handleConfirmDelete,
          ),
          onKeyDown: _otp.onKeyDown,
          onPaste: () => unawaited(
            _otp.handleClipboardPaste(
              isMounted: () => mounted,
              onClearError: _clearError,
              onCompleted: _handleConfirmDelete,
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (_errorMessage != null && _errorMessage!.trim().isNotEmpty)
          ProfileErrorBanner(message: _errorMessage!),
        ProfileOtpTimerResend(
          secondsRemaining: _secondsRemaining,
          resending: _resending,
          onResend: () => _sendCode(isInitial: false),
        ),
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: _loading ? null : _handleConfirmDelete,
            style: ElevatedButton.styleFrom(
              backgroundColor: _dangerColor,
              disabledBackgroundColor: _dangerColor.withValues(alpha: 0.6),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _loading
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        tr('delete_account_deleting'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  )
                : Text(
                    tr('delete_account_confirm_btn'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildPinDeleteBody({
    required Color cardBg,
    required Color textColor,
    required Color secondaryTextColor,
    required Color borderColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!_hasPinCode) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const ProfileStageHeaderIcon(
              icon: Icons.lock_outline_rounded,
              color: _dangerColor,
            ),
            const SizedBox(height: 16),
            Text(
              tr('delete_account_pin_title'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              tr('delete_account_pin_required_desc'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: secondaryTextColor,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              label: tr('security_tab_set_pin'),
              onPressed: _openPinSetup,
              height: 52,
              borderRadius: 14,
            ),
          ],
        ),
      );
    }

    final hasError = _errorMessage != null && _errorMessage!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 8),
        const ProfileStageHeaderIcon(
          icon: Icons.delete_forever_outlined,
          color: _dangerColor,
        ),
        const SizedBox(height: 14),
        Text(
          tr('delete_account_pin_title'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('delete_account_pin_desc'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: secondaryTextColor,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: _dangerColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('delete_account_grace_note'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: secondaryTextColor,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          key: const ValueKey('delete_account_pin_dots'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (index) {
            final filled = index < _pinInput.length;
            return Container(
              width: 18,
              height: 18,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled
                    ? _dangerColor
                    : (isDark
                        ? const Color(0xFF27272A)
                        : const Color(0xFFE5E7EB)),
                border: Border.all(
                  color: hasError
                      ? _dangerColor
                      : filled
                          ? _dangerColor
                          : (isDark
                              ? const Color(0xFF3F3F46)
                              : const Color(0xFFD1D5DB)),
                  width: 1.5,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 16),
        if (_loading) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: _dangerColor,
                  strokeWidth: 2,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                tr('delete_account_deleting'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: secondaryTextColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (hasError) ...[
          ProfileErrorBanner(message: _errorMessage!),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              _buildPinKeypadRow(['1', '2', '3'], textColor, isDark),
              const SizedBox(height: 14),
              _buildPinKeypadRow(['4', '5', '6'], textColor, isDark),
              const SizedBox(height: 14),
              _buildPinKeypadRow(['7', '8', '9'], textColor, isDark),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  const SizedBox(width: 68, height: 68),
                  _buildPinKeypadButton('0', textColor, isDark),
                  Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const ValueKey('delete_account_pin_backspace'),
                      customBorder: const CircleBorder(),
                      onTap: _loading ? null : _onPinBackspaceTap,
                      child: SizedBox(
                        width: 68,
                        height: 68,
                        child: Center(
                          child: Icon(
                            Icons.backspace_outlined,
                            size: 24,
                            color: textColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildPinKeypadRow(
    List<String> digits,
    Color textColor,
    bool isDark,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map((d) => _buildPinKeypadButton(d, textColor, isDark))
          .toList(),
    );
  }

  Widget _buildPinKeypadButton(
    String label,
    Color textColor,
    bool isDark,
  ) {
    return Material(
      color: isDark ? const Color(0xFF18181B) : const Color(0xFFF3F4F6),
      shape: const CircleBorder(),
      child: InkWell(
        key: ValueKey('delete_account_pin_key_$label'),
        customBorder: const CircleBorder(),
        onTap: _loading ? null : () => _onPinDigitTap(label),
        child: SizedBox(
          width: 68,
          height: 68,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
