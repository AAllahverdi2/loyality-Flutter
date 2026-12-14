import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/core/utils/keyboard_utils.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/auth/utils/social_auth_helper.dart';

class TwoFactorLoginScreen extends StatefulWidget {
  const TwoFactorLoginScreen({
    required this.twoFactorToken,
    super.key,
  });

  final String twoFactorToken;

  @override
  State<TwoFactorLoginScreen> createState() => _TwoFactorLoginScreenState();
}

class _TwoFactorLoginScreenState extends State<TwoFactorLoginScreen> {
  final AuthService _authService = AuthService();

  final List<TextEditingController> _digitControllers = List.generate(
    6,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _digitFocusNodes = List.generate(
    6,
    (_) => FocusNode(),
  );

  int _activeDigitIndex = -1;
  bool _trustThisDevice = false;
  bool _verifying = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _digitFocusNodes.length; i++) {
      final index = i;
      _digitFocusNodes[i].addListener(() {
        if (!mounted) return;
        if (_digitFocusNodes[index].hasFocus) {
          setState(() => _activeDigitIndex = index);
        } else if (_activeDigitIndex == index) {
          setState(() => _activeDigitIndex = -1);
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _digitFocusNodes.first.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    for (final c in _digitControllers) {
      c.dispose();
    }
    for (final f in _digitFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _currentCode =>
      _digitControllers.map((c) => c.text.trim()).join();

  void _applyPastedDigits(String rawDigits) {
    final digits = rawDigits.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;

    final count = digits.length > 6 ? 6 : digits.length;
    for (var i = 0; i < 6; i++) {
      _digitControllers[i].text = i < count ? digits[i] : '';
    }

    if (_errorMessage != null) {
      setState(() => _errorMessage = null);
    }

    if (count >= 6) {
      dismissKeyboard();
      unawaited(_submit());
    } else {
      _digitFocusNodes[count].requestFocus();
      _digitControllers[count].selection = TextSelection.collapsed(
        offset: _digitControllers[count].text.length,
      );
    }
  }

  void _onDigitChanged(int index, String value) {
    final digitsOnly = value.replaceAll(RegExp(r'[^0-9]'), '');

    if (digitsOnly.length > 1) {
      if (digitsOnly.length > 2) {
        final clean = digitsOnly.length > 6
            ? digitsOnly.substring(digitsOnly.length - 6)
            : digitsOnly;
        _applyPastedDigits(clean);
        return;
      }

      // Xanada artıq rəqəm olduqda üzərinə yenisi yazılarsa sonuncu rəqəmi saxlayırıq
      final lastDigit = digitsOnly[digitsOnly.length - 1];
      _digitControllers[index].text = lastDigit;
      _digitControllers[index].selection = const TextSelection.collapsed(
        offset: 1,
      );
      if (_errorMessage != null) {
        setState(() => _errorMessage = null);
      }
      if (_currentCode.length == 6) {
        dismissKeyboard();
        unawaited(_submit());
      } else if (index < 5) {
        _digitFocusNodes[index + 1].requestFocus();
      } else {
        dismissKeyboard();
      }
      return;
    }

    if (_digitControllers[index].text != digitsOnly) {
      _digitControllers[index].text = digitsOnly;
      _digitControllers[index].selection = TextSelection.collapsed(
        offset: digitsOnly.length,
      );
    }

    if (_errorMessage != null) {
      setState(() => _errorMessage = null);
    }

    if (digitsOnly.isNotEmpty) {
      if (_currentCode.length == 6) {
        dismissKeyboard();
        unawaited(_submit());
      } else if (index < 5) {
        _digitFocusNodes[index + 1].requestFocus();
      } else {
        dismissKeyboard();
      }
    } else if (index > 0) {
      _digitFocusNodes[index - 1].requestFocus();
    }
  }

  Future<void> _submit() async {
    if (_verifying) return;
    final code = _digitControllers.map((c) => c.text.trim()).join();
    if (code.length < 6) {
      unawaited(HapticFeedback.selectionClick().catchError((_) {}));
      setState(() => _errorMessage = tr('two_fa_code_incomplete'));
      return;
    }

    dismissKeyboard();
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
    setState(() {
      _verifying = true;
      _errorMessage = null;
    });

    try {
      final deviceId = await DeviceHelper.getDeviceId();
      final deviceName = await DeviceHelper.getDeviceName();

      final session = await _authService.verifyTwoFactorLogin(
        twoFactorToken: widget.twoFactorToken,
        code: code,
        trustThisDevice: _trustThisDevice,
        deviceId: deviceId,
        deviceName: deviceName,
      );

      if (!mounted) return;
      setState(() => _verifying = false);

      SocialAuthHelper.navigateAfterAuth(context, session: session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _errorMessage = SocialAuthHelper.extractErrorMessage(
          e,
          fallbackMessage: tr('two_fa_login_failed'),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? const Color(0xFF000000) : const Color(0xFFF6F7F9);
    final cardSurface = isDark ? const Color(0xFF141519) : Colors.white;
    final cardBorder =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);
    final boxBg = isDark ? const Color(0xFF0E0F12) : const Color(0xFFF9FAFB);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    return SwipeBackWrapper(
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: Stack(
          children: [
            Positioned(
              top: -120,
              left: -60,
              right: -60,
              height: 320,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.topCenter,
                      radius: 0.9,
                      colors: [
                        AppColors.base.withValues(alpha: isDark ? 0.17 : 0.07),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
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
                          onTap: _verifying
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF17171A)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF2B2B30)
                                    : const Color(0xFFE5E7EB),
                              ),
                            ),
                            child: Icon(
                              Icons.chevron_left_rounded,
                              color: textColor,
                              size: 26,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              tr('two_fa_title'),
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 42),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: (constraints.maxHeight - 32).clamp(
                                0.0,
                                double.infinity,
                              ),
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: cardSurface,
                                    borderRadius: BorderRadius.circular(26),
                                    border: Border.all(color: cardBorder),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.50 : 0.08,
                                        ),
                                        blurRadius: 28,
                                        offset: const Offset(0, 12),
                                        spreadRadius: -4,
                                      ),
                                    ],
                                  ),
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    26,
                                    20,
                                    22,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 64,
                                        height: 64,
                                        decoration: BoxDecoration(
                                          color: AppColors.base.withValues(
                                            alpha: isDark ? 0.16 : 0.10,
                                          ),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppColors.base.withValues(
                                              alpha: 0.30,
                                            ),
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.phonelink_lock_rounded,
                                          size: 29,
                                          color: AppColors.base,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        tr('two_fa_login_title'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: textColor,
                                          letterSpacing: -0.25,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        tr('two_fa_login_desc'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.45,
                                          color: secondaryTextColor,
                                        ),
                                      ),
                                      const SizedBox(height: 22),

                                      // 6 xanalı kod girişi
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: List.generate(6, (index) {
                                          final isFocused =
                                              _activeDigitIndex == index;
                                          final hasValue =
                                              _digitControllers[index]
                                                  .text
                                                  .isNotEmpty;
                                          final borderCol = _errorMessage !=
                                                  null
                                              ? AppColors.error
                                              : (isFocused
                                                  ? AppColors.base
                                                  : (hasValue
                                                      ? AppColors.base
                                                          .withValues(
                                                          alpha: 0.45,
                                                        )
                                                      : cardBorder));

                                          return Expanded(
                                            child: Padding(
                                              padding: EdgeInsets.only(
                                                left: index == 0
                                                    ? 0
                                                    : (index == 3 ? 10 : 5),
                                              ),
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 160,
                                                ),
                                                height: 54,
                                                decoration: BoxDecoration(
                                                  color: boxBg,
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                  border: Border.all(
                                                    color: borderCol,
                                                    width:
                                                        isFocused ? 1.6 : 1.0,
                                                  ),
                                                  boxShadow: [
                                                    if (isFocused)
                                                      BoxShadow(
                                                        color: AppColors.base
                                                            .withValues(
                                                          alpha: 0.22,
                                                        ),
                                                        blurRadius: 12,
                                                        spreadRadius: -2,
                                                      ),
                                                  ],
                                                ),
                                                alignment: Alignment.center,
                                                child: TextField(
                                                  controller:
                                                      _digitControllers[index],
                                                  focusNode:
                                                      _digitFocusNodes[index],
                                                  enabled: !_verifying,
                                                  keyboardType:
                                                      TextInputType.number,
                                                  textAlign: TextAlign.center,
                                                  maxLength: 6,
                                                  inputFormatters: [
                                                    FilteringTextInputFormatter
                                                        .digitsOnly,
                                                  ],
                                                  onChanged: (val) =>
                                                      _onDigitChanged(
                                                    index,
                                                    val,
                                                  ),
                                                  style: TextStyle(
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.w800,
                                                    color: textColor,
                                                  ),
                                                  decoration:
                                                      const InputDecoration(
                                                    counterText: '',
                                                    filled: false,
                                                    border: InputBorder.none,
                                                    enabledBorder:
                                                        InputBorder.none,
                                                    focusedBorder:
                                                        InputBorder.none,
                                                    contentPadding:
                                                        EdgeInsets.zero,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ),

                                      AnimatedSize(
                                        duration:
                                            const Duration(milliseconds: 180),
                                        child: _errorMessage != null
                                            ? Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 12,
                                                ),
                                                child: Text(
                                                  _errorMessage!,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w500,
                                                    color: AppColors.error,
                                                  ),
                                                ),
                                              )
                                            : const SizedBox.shrink(),
                                      ),

                                      const SizedBox(height: 18),

                                      // "Bu cihaza güvən (30 gün)" seçimi (default: seçilməmiş / false)
                                      InkWell(
                                        onTap: _verifying
                                            ? null
                                            : () {
                                                unawaited(
                                                  HapticFeedback.selectionClick()
                                                      .catchError((_) {}),
                                                );
                                                setState(
                                                  () => _trustThisDevice =
                                                      !_trustThisDevice,
                                                );
                                              },
                                        borderRadius: BorderRadius.circular(14),
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                            vertical: 11,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _trustThisDevice
                                                ? AppColors.base.withValues(
                                                    alpha: isDark ? 0.10 : 0.05,
                                                  )
                                                : boxBg,
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                              color: _trustThisDevice
                                                  ? AppColors.base.withValues(
                                                      alpha: 0.45,
                                                    )
                                                  : cardBorder,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 160,
                                                ),
                                                width: 22,
                                                height: 22,
                                                decoration: BoxDecoration(
                                                  color: _trustThisDevice
                                                      ? AppColors.base
                                                      : (isDark
                                                          ? const Color(
                                                              0xFF181920,
                                                            )
                                                          : Colors.white),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    6.5,
                                                  ),
                                                  border: Border.all(
                                                    color: _trustThisDevice
                                                        ? AppColors.base
                                                        : (isDark
                                                            ? Colors.white
                                                                .withValues(
                                                                alpha: 0.24,
                                                              )
                                                            : const Color(
                                                                0xFFD1D5DB,
                                                              )),
                                                    width: 1.5,
                                                  ),
                                                ),
                                                alignment: Alignment.center,
                                                child: _trustThisDevice
                                                    ? const Icon(
                                                        Icons.check_rounded,
                                                        size: 15,
                                                        color: Colors.white,
                                                      )
                                                    : null,
                                              ),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      tr('two_fa_trust_device_title'),
                                                      style: TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: textColor,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 1),
                                                    Text(
                                                      tr('two_fa_trust_device_desc'),
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color:
                                                            secondaryTextColor,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                      const SizedBox(height: 20),

                                      // Təsdiqlə düyməsi
                                      Container(
                                        width: double.infinity,
                                        height: 50,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Color(0xFFDC2626),
                                              Color(0xFFA81414),
                                            ],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.base.withValues(
                                                alpha: 0.35,
                                              ),
                                              blurRadius: 16,
                                              offset: const Offset(0, 5),
                                              spreadRadius: -3,
                                            ),
                                          ],
                                        ),
                                        child: Material(
                                          color: Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            onTap: _verifying ? null : _submit,
                                            child: Center(
                                              child: _verifying
                                                  ? const SizedBox(
                                                      width: 20,
                                                      height: 20,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2.2,
                                                        color: Colors.white,
                                                      ),
                                                    )
                                                  : Text(
                                                      tr('two_fa_login_verify_btn'),
                                                      style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: Colors.white,
                                                      ),
                                                    ),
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
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
