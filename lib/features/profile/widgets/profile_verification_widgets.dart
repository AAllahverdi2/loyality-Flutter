import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';

/// 6 xanalı OTP kod girişi üçün controller və fokus idarəçisi.
class OtpBoxesController {
  OtpBoxesController()
      : controllers = List.generate(6, (_) => TextEditingController()),
        focusNodes = List.generate(6, (_) => FocusNode()),
        keyboardFocusNodes = List.generate(6, (_) => FocusNode());

  final List<TextEditingController> controllers;
  final List<FocusNode> focusNodes;
  final List<FocusNode> keyboardFocusNodes;

  String get code => controllers.map((c) => c.text.trim()).join();

  void clear({bool requestFirstFocus = true, bool Function()? isMounted}) {
    for (final c in controllers) {
      c.clear();
    }
    if (requestFirstFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isMounted == null || isMounted()) {
          focusNodes[0].requestFocus();
        }
      });
    }
  }

  void applyPastedDigits(
    String rawText, {
    VoidCallback? onClearError,
    VoidCallback? onCompleted,
  }) {
    final digits = rawText.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    onClearError?.call();

    final count = digits.length > 6 ? 6 : digits.length;
    for (int i = 0; i < 6; i++) {
      controllers[i].text = i < count ? digits[i] : '';
    }

    if (count >= 6) {
      focusNodes[5].unfocus();
      onCompleted?.call();
    } else {
      focusNodes[count].requestFocus();
      controllers[count].selection = TextSelection.collapsed(
        offset: controllers[count].text.length,
      );
    }
  }

  Future<void> handleClipboardPaste({
    bool Function()? isMounted,
    VoidCallback? onClearError,
    VoidCallback? onCompleted,
  }) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    if (isMounted != null && !isMounted()) return;
    applyPastedDigits(
      text,
      onClearError: onClearError,
      onCompleted: onCompleted,
    );
  }

  void onDigitChanged(
    int index,
    String value, {
    VoidCallback? onClearError,
    VoidCallback? onCompleted,
  }) {
    onClearError?.call();

    if (value.length > 1) {
      final digits = value.replaceAll(RegExp(r'\D'), '');
      if (digits.length > 2) {
        final cleanDigits =
            digits.length > 6 ? digits.substring(digits.length - 6) : digits;
        applyPastedDigits(
          cleanDigits,
          onClearError: null,
          onCompleted: onCompleted,
        );
        return;
      }

      final lastDigit = digits.isNotEmpty ? digits[digits.length - 1] : '';
      controllers[index].text = lastDigit;
      controllers[index].selection =
          TextSelection.collapsed(offset: lastDigit.length);
      if (lastDigit.isNotEmpty) {
        if (code.length == 6) {
          FocusManager.instance.primaryFocus?.unfocus();
          onCompleted?.call();
        } else if (index < 5) {
          focusNodes[index + 1].requestFocus();
        } else {
          focusNodes[index].unfocus();
        }
      }
      return;
    }

    if (value.isNotEmpty) {
      if (code.length == 6) {
        FocusManager.instance.primaryFocus?.unfocus();
        onCompleted?.call();
      } else if (index < 5) {
        focusNodes[index + 1].requestFocus();
      } else {
        focusNodes[index].unfocus();
      }
    } else if (index > 0) {
      focusNodes[index - 1].requestFocus();
    }
  }

  void onKeyDown(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace) {
      if (controllers[index].text.isEmpty && index > 0) {
        focusNodes[index - 1].requestFocus();
        controllers[index - 1].clear();
      }
    }
  }

  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    for (final f in focusNodes) {
      f.dispose();
    }
    for (final f in keyboardFocusNodes) {
      f.dispose();
    }
  }
}

/// Profil və təhlükəsizlik axınlarında təkrarlanan təsdiq dialoqu.
Future<bool> showProfileConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String description,
  required String confirmLabel,
  String? email,
  Color accentColor = AppColors.base,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final bgColor = isDark ? const Color(0xFF1F1F1F) : Colors.white;
      final cardBg =
          isDark ? const Color(0xFF27272A) : const Color(0xFFF9FAFB);
      final textColor =
          isDark ? const Color(0xFFF9FAFB) : const Color(0xFF111827);
      final secondaryTextColor =
          isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
      final borderColor = isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06);

      return Dialog(
        backgroundColor: bgColor,
        elevation: 8,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: borderColor, width: 1),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 30, color: accentColor),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: secondaryTextColor,
                  ),
                ),
                if (email != null && email.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ProfileEmailPill(
                    email: email.trim(),
                    cardBg: cardBg,
                    borderColor: borderColor,
                    textColor: textColor,
                    accentColor: accentColor,
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      confirmLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: TextButton.styleFrom(
                      foregroundColor: secondaryTextColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      tr('common_cancel'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return confirmed == true;
}

class ProfileStageHeaderIcon extends StatelessWidget {
  const ProfileStageHeaderIcon({
    required this.icon,
    this.color = AppColors.base,
    super.key,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(icon, color: color, size: 32),
    );
  }
}

class ProfileEmailPill extends StatelessWidget {
  const ProfileEmailPill({
    required this.email,
    required this.cardBg,
    required this.borderColor,
    required this.textColor,
    this.onEditTap,
    this.accentColor = AppColors.base,
    super.key,
  });

  final String email;
  final Color cardBg;
  final Color borderColor;
  final Color textColor;
  final VoidCallback? onEditTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.email_outlined, size: 16, color: accentColor),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              email,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onEditTap != null) ...[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: onEditTap,
              child: Text(
                tr('change_email_edit_new'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ProfileErrorBanner extends StatelessWidget {
  const ProfileErrorBanner({
    required this.message,
    super.key,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.error_outline,
              color: Color(0xFFDC2626),
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileOtpBoxes extends StatelessWidget {
  const ProfileOtpBoxes({
    required this.controllers,
    required this.focusNodes,
    required this.keyboardFocusNodes,
    required this.hasError,
    required this.onDigitChanged,
    required this.onKeyDown,
    required this.onPaste,
    super.key,
  });

  final List<TextEditingController> controllers;
  final List<FocusNode> focusNodes;
  final List<FocusNode> keyboardFocusNodes;
  final bool hasError;
  final void Function(int index, String value) onDigitChanged;
  final void Function(int index, KeyEvent event) onKeyDown;
  final VoidCallback onPaste;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);

    return Actions(
      actions: <Type, Action<Intent>>{
        PasteTextIntent: CallbackAction<PasteTextIntent>(
          onInvoke: (intent) {
            onPaste();
            return null;
          },
        ),
      },
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(6, (index) {
          return SizedBox(
            width: 48,
            height: 56,
            child: KeyboardListener(
              focusNode: keyboardFocusNodes[index],
              onKeyEvent: (event) => onKeyDown(index, event),
              child: TextField(
                controller: controllers[index],
                focusNode: focusNodes[index],
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                cursorColor: AppColors.base,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  fillColor: isDark
                      ? AppColors.darkInputBackground
                      : AppColors.inputBackground,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: hasError
                          ? AppColors.error
                          : (isDark ? AppColors.darkBorder : AppColors.border),
                      width: hasError ? 1.5 : 1,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: hasError ? AppColors.error : AppColors.base,
                      width: 1.8,
                    ),
                  ),
                ),
                onChanged: (val) => onDigitChanged(index, val),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class ProfileOtpTimerResend extends StatelessWidget {
  const ProfileOtpTimerResend({
    required this.secondsRemaining,
    required this.resending,
    required this.onResend,
    super.key,
  });

  final int secondsRemaining;
  final bool resending;
  final VoidCallback onResend;

  String get _formattedTime {
    final minutes = (secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (secondsRemaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final isTimerActive = secondsRemaining > 0;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 18,
              color: isTimerActive ? AppColors.base : AppColors.secondaryText,
            ),
            const SizedBox(width: 6),
            Text(
              _formattedTime,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isTimerActive ? AppColors.base : AppColors.secondaryText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: (isTimerActive || resending) ? null : onResend,
          child: Text(
            resending
                ? tr('change_email_sending')
                : (isTimerActive
                    ? tr('change_email_wait_timer')
                    : tr('change_email_resend')),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: isTimerActive ? AppColors.secondaryText : AppColors.base,
              decoration: isTimerActive
                  ? TextDecoration.none
                  : TextDecoration.underline,
            ),
          ),
        ),
      ],
    );
  }
}
