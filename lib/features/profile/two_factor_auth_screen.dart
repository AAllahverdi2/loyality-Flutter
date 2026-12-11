import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';

class TwoFactorAuthScreen extends StatefulWidget {
  const TwoFactorAuthScreen({
    this.userEmail,
    super.key,
  });

  final String? userEmail;

  @override
  State<TwoFactorAuthScreen> createState() => _TwoFactorAuthScreenState();
}

enum _TwoFactorStep { setupQr, verifyCode, activated }

class _TwoFactorAuthScreenState extends State<TwoFactorAuthScreen> {
  // Mock quraşdırma açarı — backend 2FA endpoint-i qoşulanda serverdən gələcək
  static const String _mockSetupKey = 'QN4QUERLWAE2IAF5NTJXW4XGUPM267MN';

  _TwoFactorStep _step = _TwoFactorStep.setupQr;
  bool _keyCopied = false;
  Timer? _copyResetTimer;

  // 6 rəqəmli autentifikator kodu üçün kontrollerlər
  final List<TextEditingController> _digitControllers = List.generate(
    6,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _digitFocusNodes = List.generate(
    6,
    (_) => FocusNode(),
  );
  int _activeDigitIndex = -1;
  String? _codeError;
  bool _verifying = false;

  String get _otpAuthUri {
    final account = (widget.userEmail != null &&
            widget.userEmail!.trim().isNotEmpty)
        ? Uri.encodeComponent(widget.userEmail!.trim())
        : 'user%40azera.az';
    return 'otpauth://totp/Azera%20Loyalliq:$account'
        '?secret=$_mockSetupKey&issuer=Azera%20Loyalliq&algorithm=SHA1&digits=6&period=30';
  }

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
  }

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    for (final c in _digitControllers) {
      c.dispose();
    }
    for (final f in _digitFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _copySetupKey() async {
    await Clipboard.setData(const ClipboardData(text: _mockSetupKey));
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    _copyResetTimer?.cancel();
    if (!mounted) return;
    setState(() => _keyCopied = true);
    _copyResetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() => _keyCopied = false);
      }
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: Color(0xFF4ADE80),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('two_fa_key_copied'))),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  void _goToVerifyStep() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    setState(() {
      _codeError = null;
      _step = _TwoFactorStep.verifyCode;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _digitFocusNodes.first.requestFocus();
      }
    });
  }

  void _backToQrStep() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _codeError = null;
      _step = _TwoFactorStep.setupQr;
    });
  }

  void _onDigitChanged(int index, String value) {
    final digitsOnly = value.replaceAll(RegExp(r'[^0-9]'), '');

    if (digitsOnly.length > 1) {
      // 6 rəqəmli kod yapışdırılanda bütün xanalara paylayırıq
      for (var i = 0; i < 6; i++) {
        _digitControllers[i].text = i < digitsOnly.length ? digitsOnly[i] : '';
      }
      final nextIndex = digitsOnly.length.clamp(0, 5);
      _digitFocusNodes[nextIndex].requestFocus();
      if (_codeError != null) {
        setState(() => _codeError = null);
      }
      if (digitsOnly.length >= 6) {
        FocusManager.instance.primaryFocus?.unfocus();
      }
      return;
    }

    if (_digitControllers[index].text != digitsOnly) {
      _digitControllers[index].text = digitsOnly;
      _digitControllers[index].selection = TextSelection.collapsed(
        offset: digitsOnly.length,
      );
    }

    if (_codeError != null) {
      setState(() => _codeError = null);
    }

    if (digitsOnly.isNotEmpty && index < 5) {
      _digitFocusNodes[index + 1].requestFocus();
    } else if (digitsOnly.isEmpty && index > 0) {
      _digitFocusNodes[index - 1].requestFocus();
    } else if (digitsOnly.isNotEmpty && index == 5) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  Future<void> _submitVerifyCode() async {
    if (_verifying) return;
    final code = _digitControllers.map((c) => c.text.trim()).join();
    if (code.length < 6) {
      unawaited(HapticFeedback.selectionClick().catchError((_) {}));
      setState(() => _codeError = tr('two_fa_code_incomplete'));
      return;
    }

    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
    setState(() {
      _codeError = null;
      _verifying = true;
    });

    // Mock təsdiqləmə gecikməsi — backend qoşulanda real API sorğusu olacaq
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    setState(() {
      _verifying = false;
      _step = _TwoFactorStep.activated;
    });
  }

  void _resetMockFlow() {
    for (final c in _digitControllers) {
      c.clear();
    }
    setState(() {
      _codeError = null;
      _step = _TwoFactorStep.setupQr;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? const Color(0xFF000000) : const Color(0xFFF6F7F9);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    return SwipeBackWrapper(
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: Stack(
          children: [
            // Üst atmosferik parıltı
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
                        (_step == _TwoFactorStep.activated
                                ? const Color(0xFF16A34A)
                                : AppColors.base)
                            .withValues(alpha: isDark ? 0.17 : 0.07),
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
                  // Top bar
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (_step == _TwoFactorStep.verifyCode) {
                              _backToQrStep();
                            } else {
                              Navigator.of(context).pop();
                            }
                          },
                          child: Container(
                            width: 40,
                            height: 40,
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
                              size: 24,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              tr('two_fa_title'),
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 40),
                      ],
                    ),
                  ),

                  // Addım göstəricisi (Step 1 / Step 2)
                  if (_step != _TwoFactorStep.activated)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 4),
                      child: _StepProgressBar(
                        currentStep: _step == _TwoFactorStep.setupQr ? 0 : 1,
                        isDark: isDark,
                      ),
                    ),

                  // Məzmun — bir ekrana rahat sığır, yalnız klaviatura/çox kiçik ekranda sürüşdürülür
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final availableHeight = constraints.maxHeight;
                        final qrSize =
                            (availableHeight * 0.24).clamp(112.0, 144.0);

                        return SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: (availableHeight - 18).clamp(
                                0.0,
                                double.infinity,
                              ),
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 240),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, anim) {
                                    return FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: const Offset(0.03, 0),
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: switch (_step) {
                                    _TwoFactorStep.setupQr => _buildQrSetupCard(
                                        isDark: isDark,
                                        textColor: textColor,
                                        secondaryTextColor: secondaryTextColor,
                                        qrSize: qrSize,
                                      ),
                                    _TwoFactorStep.verifyCode =>
                                      _buildVerifyCodeCard(
                                        isDark: isDark,
                                        textColor: textColor,
                                        secondaryTextColor: secondaryTextColor,
                                      ),
                                    _TwoFactorStep.activated =>
                                      _buildActivatedCard(
                                        isDark: isDark,
                                        textColor: textColor,
                                        secondaryTextColor: secondaryTextColor,
                                      ),
                                  },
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

  Widget _buildQrSetupCard({
    required bool isDark,
    required Color textColor,
    required Color secondaryTextColor,
    required double qrSize,
  }) {
    final cardSurface = isDark ? const Color(0xFF141519) : Colors.white;
    final cardBorder =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);
    final innerPanelBg =
        isDark ? const Color(0xFF0E0F12) : const Color(0xFFF9FAFB);
    final dividerColor =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);

    return Column(
      key: const ValueKey('two_fa_step_qr'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Əsas premium yığcam kart
        Container(
          decoration: BoxDecoration(
            color: cardSurface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: cardBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, 10),
                spreadRadius: -4,
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Başlıq sətri: ikon + "Autentifikator tətbiqi"
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.base.withValues(
                        alpha: isDark ? 0.18 : 0.10,
                      ),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: AppColors.base.withValues(alpha: 0.28),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.phonelink_lock_rounded,
                      size: 19,
                      color: AppColors.base,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('two_fa_authenticator_title'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          tr('two_fa_scan_subtitle'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: secondaryTextColor,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Daxili çərçivə: QR podium + VƏ YA + Quraşdırma açarı
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: innerPanelBg,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: cardBorder),
                ),
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Skaner künc bucaqlı saf ağ QR podiumu
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _ScannerCornersPainter(
                              color: AppColors.base.withValues(
                                alpha: isDark ? 0.78 : 0.65,
                              ),
                            ),
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.all(8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.42 : 0.10,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: BarcodeWidget(
                            barcode: Barcode.qrCode(
                              errorCorrectLevel:
                                  BarcodeQRCorrectionLevel.medium,
                            ),
                            data: _otpAuthUri,
                            width: qrSize,
                            height: qrSize,
                            color: const Color(0xFF0A0A0A),
                            backgroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // "VƏ YA" ayırıcısı
                    Row(
                      children: [
                        Expanded(
                          child: Container(height: 1, color: dividerColor),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            tr('two_fa_or'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(height: 1, color: dividerColor),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // "Quraşdırma açarı:"
                    Text(
                      tr('two_fa_setup_key_label'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: secondaryTextColor,
                      ),
                    ),
                    const SizedBox(height: 7),

                    // Açar qutusu + kopyala düyməsi
                    GestureDetector(
                      onTap: _copySetupKey,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF17181E) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _keyCopied
                                ? const Color(0xFF22C55E).withValues(alpha: 0.6)
                                : cardBorder,
                            width: _keyCopied ? 1.3 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _mockSetupKey,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7,
                                  color: textColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: _keyCopied
                                    ? const Color(0xFF16A34A)
                                        .withValues(alpha: isDark ? 0.22 : 0.12)
                                    : (isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : const Color(0xFFEFF6FF)),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: _keyCopied
                                      ? const Color(0xFF22C55E)
                                          .withValues(alpha: 0.45)
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.10)
                                          : const Color(0xFFBFDBFE)),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                _keyCopied
                                    ? Icons.check_rounded
                                    : Icons.copy_rounded,
                                size: 15.5,
                                color: _keyCopied
                                    ? const Color(0xFF22C55E)
                                    : (isDark
                                        ? const Color(0xFF60A5FA)
                                        : const Color(0xFF2563EB)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 13),
              Divider(height: 1, color: dividerColor),
              const SizedBox(height: 13),

              // Alt düymələr: "İmtina et" + "Növbəti"
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF3F4F6),
                          foregroundColor: textColor,
                          side: BorderSide(color: cardBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          tr('two_fa_cancel'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFDC2626), Color(0xFFA81414)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.base.withValues(alpha: 0.35),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                            spreadRadius: -3,
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _goToVerifyStep,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                tr('two_fa_next'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ],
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
      ],
    );
  }

  Widget _buildVerifyCodeCard({
    required bool isDark,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    final cardSurface = isDark ? const Color(0xFF141519) : Colors.white;
    final cardBorder =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);
    final boxBg = isDark ? const Color(0xFF0E0F12) : const Color(0xFFF9FAFB);

    return Container(
      key: const ValueKey('two_fa_step_verify'),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.08),
            blurRadius: 28,
            offset: const Offset(0, 12),
            spreadRadius: -4,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: AppColors.base.withValues(alpha: isDark ? 0.16 : 0.10),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.base.withValues(alpha: 0.30),
              ),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.pin_outlined,
              size: 28,
              color: AppColors.base,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tr('two_fa_verify_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: textColor,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr('two_fa_verify_desc'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: secondaryTextColor,
            ),
          ),
          const SizedBox(height: 24),

          // 6 xanalı kod inputu
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(6, (index) {
              final isFocused = _activeDigitIndex == index;
              final hasValue = _digitControllers[index].text.isNotEmpty;
              final borderCol = _codeError != null
                  ? AppColors.error
                  : (isFocused
                      ? AppColors.base
                      : (hasValue
                          ? AppColors.base.withValues(alpha: 0.45)
                          : cardBorder));

              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: index == 0 ? 0 : (index == 3 ? 10 : 5),
                    right: index == 5 ? 0 : 0,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 54,
                    decoration: BoxDecoration(
                      color: boxBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: borderCol,
                        width: isFocused ? 1.6 : 1.0,
                      ),
                      boxShadow: [
                        if (isFocused)
                          BoxShadow(
                            color: AppColors.base.withValues(alpha: 0.22),
                            blurRadius: 12,
                            spreadRadius: -2,
                          ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: TextField(
                      controller: _digitControllers[index],
                      focusNode: _digitFocusNodes[index],
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: (val) => _onDigitChanged(index, val),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                      decoration: const InputDecoration(
                        counterText: '',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),

          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: _codeError != null
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _codeError!,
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
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _verifying ? null : _backToQrStep,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF3F4F6),
                      foregroundColor: textColor,
                      side: BorderSide(color: cardBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: Text(
                      tr('two_fa_back'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFDC2626), Color(0xFFA81414)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.base.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                        spreadRadius: -3,
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: _verifying ? null : _submitVerifyCode,
                      child: Center(
                        child: _verifying
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                tr('two_fa_activate'),
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActivatedCard({
    required bool isDark,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    final cardSurface = isDark ? const Color(0xFF141519) : Colors.white;
    final cardBorder =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);
    const emerald = Color(0xFF16A34A);

    return Container(
      key: const ValueKey('two_fa_step_done'),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.08),
            blurRadius: 28,
            offset: const Offset(0, 12),
            spreadRadius: -4,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: emerald.withValues(alpha: isDark ? 0.16 : 0.10),
              border: Border.all(color: emerald.withValues(alpha: 0.35)),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: emerald,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.verified_user_rounded,
                size: 30,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            tr('two_fa_enabled_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            tr('two_fa_enabled_desc'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.48,
              color: secondaryTextColor,
            ),
          ),
          const SizedBox(height: 26),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.base,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: Text(
                tr('two_fa_done'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _resetMockFlow,
            style: TextButton.styleFrom(foregroundColor: secondaryTextColor),
            child: Text(
              tr('two_fa_view_qr_again'),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({
    required this.currentStep,
    required this.isDark,
  });

  final int currentStep;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final trackColor =
        isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE5E7EB);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Row(
        children: [
          Expanded(
            child: _StepSegment(
              label: '1. ${tr('two_fa_step_scan')}',
              active: currentStep >= 0,
              isDark: isDark,
              trackColor: trackColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StepSegment(
              label: '2. ${tr('two_fa_step_verify')}',
              active: currentStep >= 1,
              isDark: isDark,
              trackColor: trackColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepSegment extends StatelessWidget {
  const _StepSegment({
    required this.label,
    required this.active,
    required this.isDark,
    required this.trackColor,
  });

  final String label;
  final bool active;
  final bool isDark;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 3.5,
          decoration: BoxDecoration(
            color: active ? AppColors.base : trackColor,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active
                ? (isDark ? Colors.white : const Color(0xFF111827))
                : (isDark ? const Color(0xFF71717A) : const Color(0xFF9CA3AF)),
          ),
        ),
      ],
    );
  }
}

class _ScannerCornersPainter extends CustomPainter {
  const _ScannerCornersPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const len = 22.0;
    const r = 14.0;

    // Top-left
    final tl = Path()
      ..moveTo(0, len)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(len, 0);
    canvas.drawPath(tl, paint);

    // Top-right
    final trPath = Path()
      ..moveTo(size.width - len, 0)
      ..lineTo(size.width - r, 0)
      ..quadraticBezierTo(size.width, 0, size.width, r)
      ..lineTo(size.width, len);
    canvas.drawPath(trPath, paint);

    // Bottom-left
    final bl = Path()
      ..moveTo(0, size.height - len)
      ..lineTo(0, size.height - r)
      ..quadraticBezierTo(0, size.height, r, size.height)
      ..lineTo(len, size.height);
    canvas.drawPath(bl, paint);

    // Bottom-right
    final br = Path()
      ..moveTo(size.width - len, size.height)
      ..lineTo(size.width - r, size.height)
      ..quadraticBezierTo(
        size.width,
        size.height,
        size.width,
        size.height - r,
      )
      ..lineTo(size.width, size.height - len);
    canvas.drawPath(br, paint);
  }

  @override
  bool shouldRepaint(covariant _ScannerCornersPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
