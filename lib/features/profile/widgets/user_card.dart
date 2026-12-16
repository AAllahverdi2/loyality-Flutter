import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/widgets/remote_image.dart';

class UserCard extends StatelessWidget {
  const UserCard({
    this.name = 'İstifadəçi',
    this.role = '',
    this.status = 'Standart Üzv',
    this.isEmployee = false,
    this.avatarUrl,
    this.avatarFileName,
    this.onEditTap,
    this.showStatusInfo = false,
    this.onStatusInfoTap,
    super.key,
  });

  final String name;
  final String role;
  final String status;
  final bool isEmployee;
  final String? avatarUrl;
  final String? avatarFileName;
  final VoidCallback? onEditTap;
  final bool showStatusInfo;
  final VoidCallback? onStatusInfoTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF121212) : Colors.white;
    final textColor = isDark ? const Color(0xFFFFFFFF) : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
        // Avatar with edit badge
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          child: Stack(
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: cardBg, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: (avatarUrl != null && avatarUrl!.isNotEmpty)
                      ? RemoteImage(
                          url: avatarUrl!,
                          fileName: avatarFileName,
                          headers: ApiClient.instance.authHeaders,
                          width: 100,
                          height: 100,
                          fit: BoxFit.cover,
                          errorBuilder: (_) => Container(
                            color: isDark
                                ? const Color(0xFF27272A)
                                : const Color(0xFFE5E7EB),
                            child: Icon(
                              Icons.person_rounded,
                              size: 54,
                              color: isDark
                                  ? const Color(0xFF71717A)
                                  : const Color(0xFF9CA3AF),
                            ),
                          ),
                        )
                      : Container(
                          color: isDark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE5E7EB),
                          child: Icon(
                            Icons.person_rounded,
                            size: 54,
                            color: isDark
                                ? const Color(0xFF71717A)
                                : const Color(0xFF9CA3AF),
                          ),
                        ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: GestureDetector(
                  onTap: onEditTap,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: textColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: cardBg, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.edit_rounded,
                      size: 14,
                      color: isDark ? Colors.black : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // User info
        Text(
          name,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        if (role.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            role,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: secondaryTextColor,
            ),
          ),
        ],
        const SizedBox(height: 12),

        // Status badge (Əməkdaş təsdiqlənmiş nişanı və ya kliklənən "Standart Üzv !" düyməsi)
        _StatusBadgePill(
          status: status,
          isDark: isDark,
          isEmployee: isEmployee,
          showExclamation: !isEmployee && showStatusInfo && onStatusInfoTap != null,
          onTap: (!isEmployee && showStatusInfo && onStatusInfoTap != null)
              ? onStatusInfoTap
              : null,
        ),
        const SizedBox(height: 30),
      ],
    ),
  );
}
}

class _StatusBadgePill extends StatefulWidget {
  const _StatusBadgePill({
    required this.status,
    required this.isDark,
    required this.isEmployee,
    required this.showExclamation,
    this.onTap,
  });

  final String status;
  final bool isDark;
  final bool isEmployee;
  final bool showExclamation;
  final VoidCallback? onTap;

  @override
  State<_StatusBadgePill> createState() => _StatusBadgePillState();
}

class _StatusBadgePillState extends State<_StatusBadgePill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.isEmployee
        ? (widget.isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
        : (widget.isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706));
    final gradientColors = widget.isEmployee
        ? (widget.isDark
            ? const [Color(0xFF122B23), Color(0xFF0E1F1A)]
            : const [Color(0xFFECFDF5), Color(0xFFD1FAE5)])
        : (widget.isDark
            ? const [Color(0xFF2E2718), Color(0xFF1F1C14)]
            : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)]);
    final shadowColor = widget.isEmployee
        ? const Color(0xFF10B981)
        : const Color(0xFFFBBF24);
    final interactive = widget.onTap != null;

    final pill = AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          widget.isEmployee ? 11 : 14,
          6.5,
          widget.showExclamation ? 10 : 14,
          6.5,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: accent.withValues(alpha: widget.isDark ? 0.36 : 0.32),
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor.withValues(
                alpha: widget.isDark ? 0.16 : 0.18,
              ),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.isEmployee) ...[
              Icon(
                Icons.verified_rounded,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              widget.status,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                letterSpacing: 0.2,
                color: accent,
              ),
            ),
            if (widget.showExclamation) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: accent,
              ),
            ],
          ],
        ),
      ),
    );

    if (!interactive) return pill;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: () {
        unawaited(HapticFeedback.lightImpact().catchError((_) {}));
        widget.onTap!();
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: pill,
      ),
    );
  }
}
