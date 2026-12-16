import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

class EmployeeVerifyDialog extends StatefulWidget {
  const EmployeeVerifyDialog({
    this.onSubmit,
    super.key,
  });

  final Future<void> Function(String userId)? onSubmit;

  static Future<String?> show(
    BuildContext context, {
    Future<void> Function(String userId)? onSubmit,
  }) {
    return showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return EmployeeVerifyDialog(onSubmit: onSubmit);
      },
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final scale = Tween<double>(begin: 0.92, end: 1.0).animate(
          CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeInCubic,
          ),
        );

        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 10 * fade.value,
            sigmaY: 10 * fade.value,
          ),
          child: FadeTransition(
            opacity: fade,
            child: ScaleTransition(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  State<EmployeeVerifyDialog> createState() => _EmployeeVerifyDialogState();
}

class _EmployeeVerifyDialogState extends State<EmployeeVerifyDialog> {
  final TextEditingController _idController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  String? _errorText;
  bool _submitting = false;
  bool _isFocused = false;
  bool _hasText = false;
  bool _submitPressed = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _idController.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    final cleanCode = _idController.text
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toUpperCase();
    if (cleanCode.isEmpty) {
      unawaited(HapticFeedback.selectionClick().catchError((_) {}));
      setState(() => _errorText = tr('employee_verify_empty_error'));
      _focusNode.requestFocus();
      return;
    }
    if (cleanCode.length < 6) {
      unawaited(HapticFeedback.selectionClick().catchError((_) {}));
      setState(() => _errorText = tr('employee_verify_incomplete_error'));
      _focusNode.requestFocus();
      return;
    }

    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
    setState(() {
      _errorText = null;
      _submitting = true;
    });

    try {
      if (widget.onSubmit != null) {
        await widget.onSubmit!(cleanCode);
      }
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
      Navigator.of(context).pop(cleanCode);
    } catch (e) {
      if (mounted) {
        unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
        setState(() {
          _submitting = false;
          _errorText = ProfileService.extractErrorMessage(
            e,
            tr('employee_verify_failed'),
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final amberBright =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final amberDeep =
        isDark ? const Color(0xFFD97706) : const Color(0xFFB45309);
    final inputBg =
        isDark ? const Color(0xFF111216) : const Color(0xFFF3F4F6);
    final idleBorder =
        isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE5E7EB);
    final activeBorder = _errorText != null
        ? AppColors.error
        : (_isFocused ? AppColors.base : idleBorder);

    return Center(
      child: Padding(
        padding: EdgeInsets.only(
          left: 22,
          right: 22,
          top: 24,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 372),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.72 : 0.22),
                    blurRadius: 40,
                    offset: const Offset(0, 20),
                    spreadRadius: -6,
                  ),
                  if (isDark)
                    BoxShadow(
                      color: amberBright.withValues(alpha: 0.10),
                      blurRadius: 32,
                      offset: const Offset(0, -2),
                      spreadRadius: -8,
                    ),
                ],
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 1,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? const [Color(0xFF1C1D24), Color(0xFF101115)]
                        : const [Color(0xFFFFFFFF), Color(0xFFF8F9FB)],
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(27),
                  child: Stack(
                    children: [
                      // Üst kəhrəba-qızılı atmosferik işıq parıltısı
                      Positioned(
                        top: -85,
                        left: -40,
                        right: -40,
                        height: 220,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment.topCenter,
                                radius: 0.95,
                                colors: [
                                  amberBright.withValues(
                                    alpha: isDark ? 0.22 : 0.13,
                                  ),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Əsas məzmun
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Üç qatlı heykəltəraş qızılı emblem
                            Container(
                              width: 82,
                              height: 82,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    amberBright.withValues(
                                      alpha: isDark ? 0.24 : 0.16,
                                    ),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 62,
                                height: 62,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: amberBright.withValues(
                                    alpha: isDark ? 0.12 : 0.10,
                                  ),
                                  border: Border.all(
                                    color: amberBright.withValues(
                                      alpha: isDark ? 0.36 : 0.28,
                                    ),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [amberBright, amberDeep],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            amberBright.withValues(alpha: 0.42),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.verified_user_rounded,
                                    size: 24,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Qızılı kateqoriya nişanı
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: amberBright.withValues(
                                  alpha: isDark ? 0.14 : 0.11,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: amberBright.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Text(
                                tr('employee_verify_badge'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: amberBright,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Əsas başlıq / tələb mətni
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                tr('employee_verify_desc'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.4,
                                  letterSpacing: -0.25,
                                  color: textColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),

                            // İşıqlı fokus halqalı premium input sahəsi
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOut,
                              decoration: BoxDecoration(
                                color: inputBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: activeBorder,
                                  width: _isFocused || _errorText != null
                                      ? 1.5
                                      : 1.0,
                                ),
                                boxShadow: [
                                  if (_isFocused && _errorText == null)
                                    BoxShadow(
                                      color:
                                          AppColors.base.withValues(alpha: 0.20),
                                      blurRadius: 16,
                                      spreadRadius: -2,
                                    ),
                                  if (_errorText != null)
                                    BoxShadow(
                                      color: AppColors.error
                                          .withValues(alpha: 0.18),
                                      blurRadius: 14,
                                      spreadRadius: -2,
                                    ),
                                ],
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: _isFocused
                                          ? AppColors.base.withValues(
                                              alpha: isDark ? 0.22 : 0.12,
                                            )
                                          : (isDark
                                              ? Colors.white
                                                  .withValues(alpha: 0.06)
                                              : Colors.black
                                                  .withValues(alpha: 0.05)),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.badge_outlined,
                                      size: 18,
                                      color: _isFocused
                                          ? (isDark
                                              ? const Color(0xFFF87171)
                                              : AppColors.base)
                                          : secondaryTextColor,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _idController,
                                      focusNode: _focusNode,
                                      autofocus: true,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      textInputAction: TextInputAction.done,
                                      inputFormatters: [
                                        _PersonalCodeInputFormatter(),
                                      ],
                                      onSubmitted: (_) => _handleSubmit(),
                                      onChanged: (val) {
                                        final nowHasText =
                                            val.trim().isNotEmpty;
                                        if (_errorText != null ||
                                            nowHasText != _hasText) {
                                          setState(() {
                                            _errorText = null;
                                            _hasText = nowHasText;
                                          });
                                        }
                                      },
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.8,
                                        color: textColor,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: tr('employee_verify_id_hint'),
                                        hintStyle: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w400,
                                          letterSpacing: 0,
                                          color: secondaryTextColor,
                                        ),
                                        filled: false,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        errorBorder: InputBorder.none,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  if (_hasText)
                                    GestureDetector(
                                      onTap: () {
                                        _idController.clear();
                                        setState(() {
                                          _hasText = false;
                                          _errorText = null;
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 6),
                                        child: Icon(
                                          Icons.cancel_rounded,
                                          size: 18,
                                          color: secondaryTextColor.withValues(
                                            alpha: 0.7,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),

                            // Smooth inline error
                            AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOut,
                              child: _errorText != null
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.error_outline_rounded,
                                            size: 14,
                                            color: AppColors.error,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              _errorText!,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w500,
                                                color: AppColors.error,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            const SizedBox(height: 20),

                            // Yığcam, parıltılı qradient Submit düyməsi
                            GestureDetector(
                              onTapDown: _submitting
                                  ? null
                                  : (_) =>
                                      setState(() => _submitPressed = true),
                              onTapCancel: () =>
                                  setState(() => _submitPressed = false),
                              onTapUp: (_) =>
                                  setState(() => _submitPressed = false),
                              onTap: _submitting ? null : _handleSubmit,
                              child: AnimatedScale(
                                scale: _submitPressed ? 0.96 : 1.0,
                                duration: const Duration(milliseconds: 120),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 28,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFFDC2626),
                                        Color(0xFFA81414),
                                      ],
                                    ),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.18),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.base
                                            .withValues(alpha: 0.42),
                                        blurRadius: 18,
                                        offset: const Offset(0, 6),
                                        spreadRadius: -3,
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (_submitting)
                                        const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      else ...[
                                        Text(
                                          tr('employee_verify_submit'),
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        const Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 17,
                                          color: Colors.white,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Sağ yuxarı şüşəvi bağla düyməsi (Stack-in ən üstündə ki, toxunuşları alsın)
                      Positioned(
                        top: 14,
                        right: 14,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => Navigator.of(context).pop(),
                            customBorder: const CircleBorder(),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.07)
                                    : Colors.black.withValues(alpha: 0.05),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.09)
                                      : Colors.black.withValues(alpha: 0.05),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: secondaryTextColor,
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
        ),
      ),
    );
  }
}

class _PersonalCodeInputFormatter extends TextInputFormatter {
  static final RegExp _nonAlnum = RegExp(r'[^A-Za-z0-9]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final oldRaw = oldValue.text.replaceAll(_nonAlnum, '').toUpperCase();
    var newRaw = newValue.text.replaceAll(_nonAlnum, '').toUpperCase();

    // "T6Y-" vəziyyətində Backspace basanda tirenin arxasında ilişməsin
    final deletedTrailingDash = oldValue.text.endsWith('-') &&
        oldRaw == newRaw &&
        newValue.text.length == oldValue.text.length - 1;
    if (deletedTrailingDash && newRaw.isNotEmpty) {
      newRaw = newRaw.substring(0, newRaw.length - 1);
    }

    if (newRaw.length > 6) {
      newRaw = newRaw.substring(0, 6);
    }

    final String formatted;
    if (newRaw.length > 3) {
      formatted = '${newRaw.substring(0, 3)}-${newRaw.substring(3)}';
    } else if (newRaw.length == 3 && newRaw.length > oldRaw.length) {
      formatted = '$newRaw-';
    } else {
      formatted = newRaw;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
