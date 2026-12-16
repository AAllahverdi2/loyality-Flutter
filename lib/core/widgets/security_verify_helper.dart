import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/services/biometric_service.dart';
import 'package:loyallig_flutter/core/services/pin_code_service.dart';

/// Həssas əməliyyatlardan əvvəl (məs: Apple Wallet / Google Wallet-ə əlavə etmə)
/// istifadəçini əvvəlcə biometrika (Face ID / Barmaq izi), mövcud olmadıqda isə
/// PIN kod ilə təsdiqləyir.
class SecurityVerifyHelper {
  SecurityVerifyHelper._();

  /// Uğurlu təsdiqdə `true`, istifadəçi ləğv etdikdə `false` qaytarır.
  /// Heç bir biometrika və ya PIN quraşdırılmayıbsa istisna (`Exception`) atır.
  static Future<bool> verifyForSensitiveAction(
    BuildContext context, {
    required String biometricReason,
    required String pinSubtitle,
    bool? hasAppPinHint,
  }) async {
    final biometricService = BiometricService.instance;
    final canUseBiometrics =
        !kIsWeb && await biometricService.canUseBiometrics();

    // 1. Öncə cihazın biometrikasını (Face ID / Touch ID / Barmaq izi) yoxlayırıq
    if (canUseBiometrics) {
      final result = await biometricService.runWithSuppressedLock(
        () => biometricService.authenticate(
          localizedReason: biometricReason,
          biometricOnly: true,
        ),
      );

      if (result.isSuccess) {
        return true;
      }
      if (result.status == BiometricAuthStatus.canceled) {
        return false;
      }
      // Biometrika uğursuz olduqda və ya bloklandıqda PIN fallback-a keçirik
    }

    // 2. Tətbiqin 4 rəqəmli PIN kodu varsa onu yoxlayırıq
    final hasAppPin =
        (hasAppPinHint == true) || await PinCodeService.instance.hasPinCode();
    if (hasAppPin) {
      if (!context.mounted) return false;
      final verified = await _PinVerifyBottomSheet.show(
        context,
        subtitle: pinSubtitle,
        biometricReason: biometricReason,
        canRetryBiometric: canUseBiometrics,
      );
      return verified;
    }

    // 3. Tətbiqdə PIN təyin edilməyibsə cihazın ekran şifrəsi / PIN-i ilə yoxlayırıq
    if (!kIsWeb && await biometricService.isDeviceSupported()) {
      final deviceResult = await biometricService.runWithSuppressedLock(
        () => biometricService.authenticate(
          localizedReason: biometricReason,
          biometricOnly: false,
        ),
      );

      if (deviceResult.isSuccess) {
        return true;
      }
      if (deviceResult.status == BiometricAuthStatus.canceled) {
        return false;
      }
    }

    throw Exception(tr('wallet_auth_setup_required'));
  }
}

class _PinVerifyBottomSheet extends StatefulWidget {
  const _PinVerifyBottomSheet({
    required this.subtitle,
    required this.biometricReason,
    required this.canRetryBiometric,
  });

  final String subtitle;
  final String biometricReason;
  final bool canRetryBiometric;

  static Future<bool> show(
    BuildContext context, {
    required String subtitle,
    required String biometricReason,
    required bool canRetryBiometric,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PinVerifyBottomSheet(
        subtitle: subtitle,
        biometricReason: biometricReason,
        canRetryBiometric: canRetryBiometric,
      ),
    );
    return result == true;
  }

  @override
  State<_PinVerifyBottomSheet> createState() => _PinVerifyBottomSheetState();
}

class _PinVerifyBottomSheetState extends State<_PinVerifyBottomSheet> {
  final PinCodeService _pinCodeService = PinCodeService.instance;
  final BiometricService _biometricService = BiometricService.instance;

  String _pin = '';
  bool _verifying = false;
  String? _errorMessage;

  void _onDigitTap(String digit) {
    if (_verifying || _pin.length >= 4) return;
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    setState(() {
      _pin += digit;
      _errorMessage = null;
    });

    if (_pin.length == 4) {
      _verifyPin();
    }
  }

  void _onBackspaceTap() {
    if (_verifying || _pin.isEmpty) return;
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _verifyPin() async {
    if (_verifying) return;
    final pinToCheck = _pin;

    setState(() {
      _verifying = true;
      _errorMessage = null;
    });

    try {
      final ok = await _pinCodeService.verifyPinCode(pinToCheck);
      if (!mounted) return;
      if (ok) {
        unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
        Navigator.of(context).pop(true);
      } else {
        unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
        setState(() {
          _verifying = false;
          _pin = '';
          _errorMessage = tr('pin_code_invalid');
        });
      }
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
      final cleaned = e.toString().replaceFirst('Exception: ', '').trim();
      setState(() {
        _verifying = false;
        _pin = '';
        _errorMessage =
            cleaned.isNotEmpty ? cleaned : tr('pin_code_invalid');
      });
    }
  }

  Future<void> _retryBiometric() async {
    if (_verifying || !widget.canRetryBiometric) return;
    setState(() {
      _verifying = true;
      _errorMessage = null;
    });

    final result = await _biometricService.runWithSuppressedLock(
      () => _biometricService.authenticate(
        localizedReason: widget.biometricReason,
        biometricOnly: true,
      ),
    );

    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _verifying = false;
        if (result.status != BiometricAuthStatus.canceled &&
            result.errorMessage != null) {
          _errorMessage = result.errorMessage;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF141416) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final handleColor =
        isDark ? const Color(0xFF3F3F46) : const Color(0xFFE5E7EB);
    final closeBg = isDark ? const Color(0xFF27272A) : const Color(0xFFF3F4F6);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            12,
            24,
            18 + (bottomInset > 0 ? 4 : 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: handleColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                children: [
                  const SizedBox(width: 36),
                  Expanded(
                    child: Text(
                      tr('wallet_auth_pin_title'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: Material(
                      color: closeBg,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _verifying
                            ? null
                            : () => Navigator.of(context).pop(false),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: secondaryColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 22),

              // 4 PIN nöqtəsi
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (index) {
                  final filled = index < _pin.length;
                  final hasError = _errorMessage != null;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? (hasError ? AppColors.error : AppColors.base)
                          : Colors.transparent,
                      border: Border.all(
                        color: hasError
                            ? AppColors.error
                            : filled
                                ? AppColors.base
                                : (isDark
                                    ? const Color(0xFF52525B)
                                    : const Color(0xFFD1D5DB)),
                        width: 2,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 14),

              // Status / xəta mətni
              SizedBox(
                height: 22,
                child: _verifying
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.base,
                          ),
                        ),
                      )
                    : _errorMessage != null
                        ? Text(
                            _errorMessage!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? const Color(0xFFF87171)
                                  : AppColors.error,
                            ),
                          )
                        : const SizedBox.shrink(),
              ),
              const SizedBox(height: 12),

              // Rəqəmsal klaviatura
              _buildKeypadRow(const ['1', '2', '3'], isDark, textColor),
              const SizedBox(height: 12),
              _buildKeypadRow(const ['4', '5', '6'], isDark, textColor),
              const SizedBox(height: 12),
              _buildKeypadRow(const ['7', '8', '9'], isDark, textColor),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (widget.canRetryBiometric)
                    _buildIconKey(
                      icon: defaultTargetPlatform == TargetPlatform.iOS
                          ? Icons.face_rounded
                          : Icons.fingerprint_rounded,
                      onTap: _retryBiometric,
                      isDark: isDark,
                      iconColor: AppColors.base,
                    )
                  else
                    const SizedBox(width: 68, height: 60),
                  _buildDigitKey('0', isDark, textColor),
                  _buildIconKey(
                    icon: Icons.backspace_outlined,
                    onTap: _onBackspaceTap,
                    isDark: isDark,
                    iconColor: textColor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> digits, bool isDark, Color textColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final d in digits) _buildDigitKey(d, isDark, textColor),
      ],
    );
  }

  Widget _buildDigitKey(String digit, bool isDark, Color textColor) {
    final keyBg = isDark ? const Color(0xFF202024) : const Color(0xFFF3F4F6);
    return SizedBox(
      width: 68,
      height: 60,
      child: Material(
        color: keyBg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _verifying ? null : () => _onDigitTap(digit),
          child: Center(
            child: Text(
              digit,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIconKey({
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    required Color iconColor,
  }) {
    return SizedBox(
      width: 68,
      height: 60,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: _verifying ? null : onTap,
          child: Center(
            child: Icon(icon, size: 25, color: iconColor),
          ),
        ),
      ),
    );
  }
}
