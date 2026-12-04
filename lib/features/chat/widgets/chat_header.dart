import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';

class ChatHeader extends StatelessWidget {
  final VoidCallback onBack;
  final bool isOperatorTyping;
  final bool isClosed;
  final bool hasConversation;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  const ChatHeader({
    super.key,
    required this.onBack,
    required this.isOperatorTyping,
    required this.isClosed,
    this.hasConversation = true,
    required this.onRefresh,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark
        ? const Color(0xFF141414)
        : const Color(0xFFFFFFFF);
    final textColor = isDark
        ? const Color(0xFFF9FAFB)
        : const Color(0xFF111827);
    final borderColor = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFF3F4F6);

    final Color? statusColor = isClosed
        ? const Color(0xFF9CA3AF)
        : (isOperatorTyping ? Colors.blue : null);

    final String? statusText = isClosed
        ? tr('chat_status_closed')
        : (isOperatorTyping ? tr('chat_status_typing') : null);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(bottom: BorderSide(color: borderColor, width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Sol hissə: Geri düyməsi + Avatar + Agent məlumatları
          Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onBack,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  margin: const EdgeInsets.only(right: 8),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 20,
                    color: textColor,
                  ),
                ),
              ),
              Stack(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      shape: BoxShape.circle,
                      border: Border.all(color: borderColor, width: 1),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: Image.asset(
                      'assets/logo.png',
                      fit: BoxFit.contain,
                      color: Colors.white,
                    ),
                  ),
                  if (statusColor != null)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        key: const ValueKey('chat_header_status_dot'),
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: backgroundColor, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr('chat_header_title'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  if (statusText != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: statusColor,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),

          // Sağ hissə: Menyu (yalnız söhbət yaradıldıqdan sonra)
          if (hasConversation)
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert_rounded,
                size: 22,
                color: textColor,
              ),
              color: isDark ? const Color(0xFF1F1F1F) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onSelected: (val) {
                if (val == 'close') {
                  onClose();
                } else if (val == 'refresh') {
                  onRefresh();
                }
              },
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  value: 'refresh',
                  child: Row(
                    children: [
                      const Icon(Icons.refresh_rounded, size: 18),
                      const SizedBox(width: 10),
                      Text(tr('chat_menu_refresh')),
                    ],
                  ),
                ),
                if (!isClosed)
                  PopupMenuItem(
                    value: 'close',
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          tr('chat_menu_end'),
                          style: const TextStyle(color: Color(0xFFEF4444)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
