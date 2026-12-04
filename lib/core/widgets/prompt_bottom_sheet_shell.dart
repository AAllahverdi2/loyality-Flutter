import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/utils/keyboard_utils.dart';

/// Post-login modal pəncərələr (Biometric, Notification) üçün ortaq konteyner:
/// klaviatura açıq qalarsa düymələrin arxasında qalmaması üçün
/// `viewInsets.bottom`-a uyğunlaşır və sürüşdürülə biləndir.
class PromptBottomSheetShell extends StatelessWidget {
  const PromptBottomSheetShell({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1A1A1A) : Colors.white;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final bottomPadding = math.max(safeBottom, viewInsetsBottom) + 20;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: dismissKeyboard,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.15),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(24, 24, 24, bottomPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF333333)
                        : const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
