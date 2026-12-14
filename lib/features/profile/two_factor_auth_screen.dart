import 'dart:async';
import 'dart:ui';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/routes/smooth_page_route.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';
import 'package:loyallig_flutter/features/profile/models/two_factor_models.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:loyallig_flutter/features/profile/services/security_settings_service.dart';
import 'package:loyallig_flutter/features/profile/trusted_devices_screen.dart';
import 'package:url_launcher/url_launcher.dart';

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
  final SecuritySettingsService _service = SecuritySettingsService();

  bool _loadingInitial = true;
  String? _loadError;

  _TwoFactorStep _step = _TwoFactorStep.setupQr;
  TwoFactorSetupData? _setupData;
  int _trustedDevicesCount = 0;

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
  bool _trustThisDevice = false;
  String? _codeError;
  bool _verifying = false;

  String get _qrPayload {
    final uri = _setupData?.authenticatorUri.trim() ?? '';
    if (uri.isNotEmpty) return uri;
    final key = _setupData?.copyKey ?? '';
    final issuerRaw = (_setupData?.issuer != null &&
            _setupData!.issuer!.trim().isNotEmpty)
        ? _setupData!.issuer!.trim()
        : 'Azera Loyalliq';
    final accountRaw = (_setupData?.accountName != null &&
            _setupData!.accountName!.trim().isNotEmpty)
        ? _setupData!.accountName!.trim()
        : (widget.userEmail?.trim() ?? '');
    final encodedIssuer = Uri.encodeComponent(issuerRaw);
    final label = accountRaw.isNotEmpty
        ? '$encodedIssuer:${Uri.encodeComponent(accountRaw)}'
        : encodedIssuer;
    return 'otpauth://totp/$label'
        '?secret=$key&issuer=$encodedIssuer&algorithm=SHA1&digits=6&period=30';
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
    _initializeTwoFactor();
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

  Future<void> _initializeTwoFactor() async {
    setState(() {
      _loadingInitial = true;
      _loadError = null;
    });

    try {
      final status = await _service.getTwoFactorStatus();
      if (!mounted) return;

      if (status.isEnabled) {
        setState(() {
          _trustedDevicesCount = status.trustedDevicesCount;
          _step = _TwoFactorStep.activated;
          _loadingInitial = false;
        });
        return;
      }

      final setup = await _service.setupTwoFactor();
      if (!mounted) return;
      for (final c in _digitControllers) {
        c.clear();
      }
      setState(() {
        _setupData = setup;
        _trustedDevicesCount = status.trustedDevicesCount;
        _trustThisDevice = false;
        _codeError = null;
        _step = _TwoFactorStep.setupQr;
        _loadingInitial = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingInitial = false;
        _loadError = ProfileService.extractErrorMessage(
          e,
          tr('two_fa_load_error'),
        );
      });
    }
  }

  Future<void> _refreshStatusOnly() async {
    try {
      final status = await _service.getTwoFactorStatus();
      if (!mounted) return;
      setState(() {
        _trustedDevicesCount = status.trustedDevicesCount;
      });
      if (!status.isEnabled) {
        await _initializeTwoFactor();
      }
    } catch (_) {}
  }

  Future<void> _copySetupKey() async {
    final key = _setupData?.copyKey ?? '';
    if (key.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: key));
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    _copyResetTimer?.cancel();
    if (!mounted) return;
    setState(() => _keyCopied = true);
    _copyResetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() => _keyCopied = false);
      }
    });

    _showSnack(tr('two_fa_key_copied'), isSuccess: true);
  }

  Future<void> _openInAuthenticatorApp() async {
    final rawUri = _qrPayload;
    final uri = Uri.tryParse(rawUri);
    if (uri == null) return;

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _showSnack(tr('two_fa_open_app_unavailable'));
      }
    } catch (_) {
      if (mounted) {
        _showSnack(tr('two_fa_open_app_unavailable'));
      }
    }
  }

  void _showSnack(String message, {bool isSuccess = false, bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              if (isSuccess) ...[
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: Color(0xFF4ADE80),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: isError ? AppColors.error : null,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 2200),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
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

  String get _currentCode =>
      _digitControllers.map((c) => c.text.trim()).join();

  void _applyPastedDigits(String rawDigits) {
    final digits = rawDigits.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;

    final count = digits.length > 6 ? 6 : digits.length;
    for (var i = 0; i < 6; i++) {
      _digitControllers[i].text = i < count ? digits[i] : '';
    }

    if (_codeError != null) {
      setState(() => _codeError = null);
    }

    if (count >= 6) {
      FocusManager.instance.primaryFocus?.unfocus();
      unawaited(_submitVerifyCode());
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

      final lastDigit = digitsOnly[digitsOnly.length - 1];
      _digitControllers[index].text = lastDigit;
      _digitControllers[index].selection = const TextSelection.collapsed(
        offset: 1,
      );
      if (_codeError != null) {
        setState(() => _codeError = null);
      }
      if (_currentCode.length == 6) {
        FocusManager.instance.primaryFocus?.unfocus();
        unawaited(_submitVerifyCode());
      } else if (index < 5) {
        _digitFocusNodes[index + 1].requestFocus();
      } else {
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

    if (digitsOnly.isNotEmpty) {
      if (_currentCode.length == 6) {
        FocusManager.instance.primaryFocus?.unfocus();
        unawaited(_submitVerifyCode());
      } else if (index < 5) {
        _digitFocusNodes[index + 1].requestFocus();
      } else {
        FocusManager.instance.primaryFocus?.unfocus();
      }
    } else if (index > 0) {
      _digitFocusNodes[index - 1].requestFocus();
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

    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
    setState(() {
      _codeError = null;
      _verifying = true;
    });

    try {
      final deviceId = await DeviceHelper.getDeviceId();
      final deviceName = await DeviceHelper.getDeviceName();

      await _service.enableTwoFactor(
        code: code,
        trustThisDevice: _trustThisDevice,
        deviceId: deviceId,
        deviceName: deviceName,
      );

      // Aktiv status və trustedDevicesCount-u serverdən yeniləyirik
      int updatedTrustedCount = _trustThisDevice ? 1 : 0;
      try {
        final status = await _service.getTwoFactorStatus();
        updatedTrustedCount = status.trustedDevicesCount;
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _verifying = false;
        _trustedDevicesCount = updatedTrustedCount;
        _step = _TwoFactorStep.activated;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _codeError = ProfileService.extractErrorMessage(
          e,
          tr('two_fa_enable_failed'),
        );
      });
    }
  }

  Future<void> _openTrustedDevices() async {
    await Navigator.of(context).push(
      SmoothPageRoute<void>(
        builder: (_) => const TrustedDevicesScreen(),
      ),
    );
    if (mounted) {
      await _refreshStatusOnly();
    }
  }

  Future<void> _showDisableDialog() async {
    final disabled = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (_) => _DisableTwoFactorDialog(service: _service),
    );

    if (disabled == true && mounted) {
      _showSnack(tr('two_fa_disabled_success'), isSuccess: true);
      await _initializeTwoFactor();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? const Color(0xFF000000) : const Color(0xFFF6F7F9);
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
                        (!_loadingInitial &&
                                _loadError == null &&
                                _step == _TwoFactorStep.activated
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
                            if (!_loadingInitial &&
                                _loadError == null &&
                                _step == _TwoFactorStep.verifyCode) {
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
                  if (!_loadingInitial &&
                      _loadError == null &&
                      _step != _TwoFactorStep.activated)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 4),
                      child: _StepProgressBar(
                        currentStep: _step == _TwoFactorStep.setupQr ? 0 : 1,
                        isDark: isDark,
                      ),
                    ),

                  // Məzmun — bir ekrana rahat sığır, yalnız klaviatura/çox kiçik ekranda sürüşdürülür
                  Expanded(
                    child: _loadingInitial
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.base,
                            ),
                          )
                        : _loadError != null
                            ? _buildLoadError(
                                isDark: isDark,
                                textColor: textColor,
                                secondaryTextColor: secondaryTextColor,
                              )
                            : LayoutBuilder(
                                builder: (context, constraints) {
                                  final availableHeight = constraints.maxHeight;
                                  final qrSize = (availableHeight * 0.24)
                                      .clamp(112.0, 144.0);

                                  return SingleChildScrollView(
                                    physics: const ClampingScrollPhysics(),
                                    padding:
                                        const EdgeInsets.fromLTRB(18, 6, 18, 12),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight:
                                            (availableHeight - 18).clamp(
                                          0.0,
                                          double.infinity,
                                        ),
                                      ),
                                      child: Center(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 420,
                                          ),
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 240,
                                            ),
                                            switchInCurve: Curves.easeOutCubic,
                                            switchOutCurve: Curves.easeInCubic,
                                            transitionBuilder: (child, anim) {
                                              return FadeTransition(
                                                opacity: anim,
                                                child: SlideTransition(
                                                  position: Tween<Offset>(
                                                    begin:
                                                        const Offset(0.03, 0),
                                                    end: Offset.zero,
                                                  ).animate(anim),
                                                  child: child,
                                                ),
                                              );
                                            },
                                            child: switch (_step) {
                                              _TwoFactorStep.setupQr =>
                                                _buildQrSetupCard(
                                                  isDark: isDark,
                                                  textColor: textColor,
                                                  secondaryTextColor:
                                                      secondaryTextColor,
                                                  qrSize: qrSize,
                                                ),
                                              _TwoFactorStep.verifyCode =>
                                                _buildVerifyCodeCard(
                                                  isDark: isDark,
                                                  textColor: textColor,
                                                  secondaryTextColor:
                                                      secondaryTextColor,
                                                ),
                                              _TwoFactorStep.activated =>
                                                _buildActivatedCard(
                                                  isDark: isDark,
                                                  textColor: textColor,
                                                  secondaryTextColor:
                                                      secondaryTextColor,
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

  Widget _buildLoadError({
    required bool isDark,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141519) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE5E7EB),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 38,
                color: AppColors.error,
              ),
              const SizedBox(height: 12),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: secondaryTextColor,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _initializeTwoFactor,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.base,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(tr('common_retry')),
              ),
            ],
          ),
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
    final displayKey = _setupData?.displayKey ?? '';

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
                            data: _qrPayload,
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

                    // "Quraşdırma açarı:" + "Tətbiqdə aç" yığcam düyməsi
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('two_fa_setup_key_label'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: secondaryTextColor,
                          ),
                        ),
                        GestureDetector(
                          onTap: _openInAuthenticatorApp,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.open_in_new_rounded,
                                size: 13.5,
                                color: isDark
                                    ? const Color(0xFF60A5FA)
                                    : const Color(0xFF2563EB),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                tr('two_fa_open_in_app'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFF60A5FA)
                                      : const Color(0xFF2563EB),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
                                displayKey,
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
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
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
              size: 27,
              color: AppColors.base,
            ),
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 6),
          Text(
            tr('two_fa_verify_desc'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: secondaryTextColor,
            ),
          ),
          const SizedBox(height: 20),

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
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 52,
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
                      enabled: !_verifying,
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
                    padding: const EdgeInsets.only(top: 10),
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
          const SizedBox(height: 16),

          // "Bu cihaza güvən (30 gün)" seçimi (default: seçilməmiş / false)
          InkWell(
            onTap: _verifying
                ? null
                : () {
                    unawaited(
                      HapticFeedback.selectionClick().catchError((_) {}),
                    );
                    setState(() => _trustThisDevice = !_trustThisDevice);
                  },
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: _trustThisDevice
                    ? AppColors.base.withValues(alpha: isDark ? 0.10 : 0.05)
                    : boxBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _trustThisDevice
                      ? AppColors.base.withValues(alpha: 0.45)
                      : cardBorder,
                ),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _trustThisDevice
                          ? AppColors.base
                          : (isDark
                              ? const Color(0xFF181920)
                              : Colors.white),
                      borderRadius: BorderRadius.circular(6.5),
                      border: Border.all(
                        color: _trustThisDevice
                            ? AppColors.base
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.24)
                                : const Color(0xFFD1D5DB)),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('two_fa_trust_device_title'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          tr('two_fa_trust_device_desc'),
                          style: TextStyle(
                            fontSize: 11,
                            color: secondaryTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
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
                  height: 46,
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
    final innerBg = isDark ? const Color(0xFF0E0F12) : const Color(0xFFF9FAFB);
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
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: emerald.withValues(alpha: isDark ? 0.16 : 0.10),
              border: Border.all(color: emerald.withValues(alpha: 0.35)),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: emerald,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.verified_user_rounded,
                size: 28,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 18),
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
              height: 1.45,
              color: secondaryTextColor,
            ),
          ),
          const SizedBox(height: 20),

          // İcazə verilmiş cihazlar keçid kartı
          Material(
            color: innerBg,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: _openTrustedDevices,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cardBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: emerald.withValues(alpha: isDark ? 0.16 : 0.10),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.devices_rounded,
                        size: 20,
                        color: emerald,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('trusted_devices_title'),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr('two_fa_trusted_count_desc', {
                              'count': '$_trustedDevicesCount',
                            }),
                            style: TextStyle(
                              fontSize: 12,
                              color: secondaryTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: emerald.withValues(alpha: isDark ? 0.18 : 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$_trustedDevicesCount',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFF15803D),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: secondaryTextColor,
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 46,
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
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: _showDisableDialog,
              style: OutlinedButton.styleFrom(
                backgroundColor: AppColors.error.withValues(
                  alpha: isDark ? 0.12 : 0.05,
                ),
                foregroundColor: AppColors.error,
                side: BorderSide(
                  color: AppColors.error.withValues(alpha: 0.32),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              icon: const Icon(Icons.gpp_bad_outlined, size: 18),
              label: Text(
                tr('two_fa_disable_btn'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DisableTwoFactorDialog extends StatefulWidget {
  const _DisableTwoFactorDialog({required this.service});

  final SecuritySettingsService service;

  @override
  State<_DisableTwoFactorDialog> createState() =>
      _DisableTwoFactorDialogState();
}

class _DisableTwoFactorDialogState extends State<_DisableTwoFactorDialog> {
  final TextEditingController _codeController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _confirmDisable() async {
    if (_submitting) return;
    final code = _codeController.text.replaceAll(RegExp(r'[^0-9]'), '').trim();
    if (code.length < 6) {
      setState(() => _error = tr('two_fa_code_incomplete'));
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await widget.service.disableTwoFactor(code: code);
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = ProfileService.extractErrorMessage(
          e,
          tr('two_fa_disable_failed'),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF16171C) : Colors.white;
    final border =
        isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE5E7EB);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.error.withValues(alpha: isDark ? 0.18 : 0.10),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.35),
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.gpp_bad_outlined,
                  color: AppColors.error,
                  size: 26,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr('two_fa_disable_title'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('two_fa_disable_desc'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: secondaryColor,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _codeController,
                enabled: !_submitting,
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (val) {
                  if (_error != null) setState(() => _error = null);
                  final clean = val.replaceAll(RegExp(r'[^0-9]'), '').trim();
                  if (clean.length == 6 && !_submitting) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    unawaited(_confirmDisable());
                  }
                },
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 8,
                  color: textColor,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '000000',
                  hintStyle: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 8,
                    color: secondaryColor.withValues(alpha: 0.35),
                  ),
                  filled: true,
                  fillColor:
                      isDark ? const Color(0xFF0E0F12) : const Color(0xFFF9FAFB),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: _error != null ? AppColors.error : border,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.error,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textColor,
                          side: BorderSide(color: border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          tr('common_cancel'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _confirmDisable,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                tr('two_fa_disable_confirm'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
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
