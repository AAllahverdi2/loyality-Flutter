import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';

class PremiumCard extends StatelessWidget {
  const PremiumCard({
    this.onPress,
    this.onRetryBarcode,
    this.bonusAmount = '0',
    this.cardNumber = '',
    this.hasBarcodeError = false,
    super.key,
  });

  final VoidCallback? onPress;
  final VoidCallback? onRetryBarcode;
  final String bonusAmount;
  final String cardNumber;
  final bool hasBarcodeError;

  // Exact 1-to-1 Ionicons "gift" SVG from @expo/vector-icons
  static const String _giftSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <path d="M200 144h40V104a40 40 0 10-40 40Z" fill="none"/>
  <path d="M352 104a40 40 0 00-80 0v40h40a40 40 0 0040-40Z" fill="none"/>
  <path d="M80 416a64 64 0 0064 64h92a4 4 0 004-4V292a4 4 0 00-4-4H88a8 8 0 00-8 8Z" fill="#C91C1C"/>
  <path d="M240 252V144h32v108a4 4 0 004 4h140a47.93 47.93 0 0016-2.75 48.09 48.09 0 0032-45.25V192a48 48 0 00-48-48h-40.54a2 2 0 01-1.7-3A72 72 0 00256 58.82 72 72 0 00138.24 141a2 2 0 01-1.7 3H96a48 48 0 00-48 48v16a48.09 48.09 0 0032 45.25A47.93 47.93 0 0096 256h140a4 4 0 004-4Zm32-148a40 40 0 1140 40h-40ZM197.14 64.1A40 40 0 01240 104v40h-40a40 40 0 01-2.86-79.89Z" fill="#C91C1C"/>
  <path d="M276 480h92a64 64 0 0064-64V296a8 8 0 00-8-8H276a4 4 0 00-4 4v184a4 4 0 004 4Z" fill="#C91C1C"/>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: 24,
      ),
      height: 275,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            bottom: -10,
            left: 20,
            right: 20,
            height: 40,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: isDark ? 0.5 : 0.3,
                    ),
                    offset: const Offset(0, 10),
                    blurRadius: 15,
                  ),
                ],
              ),
            ),
          ),

            Positioned.fill(
            child: GestureDetector(
              onTap: onPress,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                    width: 1,
                  ),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF4B5563),
                      Color(0xFF111827),
                      Color(0xFF000000),
                    ],
                    stops: [0.0, 0.6, 1.0],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      Positioned(
                        top: -50,
                        right: -50,
                        width: 200,
                        height: 200,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                      ),

                      // decorativeCircle2: bottom: -80, left: -20, width: 250, height: 250
                      Positioned(
                        bottom: -80,
                        left: -20,
                        width: 250,
                        height: 250,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                      ),

                      // Content column
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // cardTopSection: logo tinted white
                            Image.asset(
                              'assets/logo.png',
                              width: 160,
                              height: 44,
                              fit: BoxFit.contain,
                              color: Colors.white,
                              colorBlendMode: BlendMode.srcIn,
                            ),

                            // barcodePanel
                            Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 10,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // panelHeaderRow
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.start,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      SvgPicture.string(
                                        _giftSvg,
                                        width: 18,
                                        height: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${tr('home_my_bonuses')}:',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.black,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      // panelAmountText
                                      Flexible(
                                        child: Text(
                                          bonusAmount,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 19,
                                            height: 1.05,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.2,
                                            color: Color(0xFFC91C1C),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  // panelDivider
                                  Container(
                                    margin: const EdgeInsets.only(
                                      top: 8,
                                      bottom: 8,
                                    ),
                                    height: 1,
                                    color: const Color(0xFFE5E7EB),
                                    width: double.infinity,
                                  ),

                                  // Barkod mövcuddursa real barkod, yoxdursa xəta / yenidən cəhd bloku
                                  Builder(
                                    builder: (context) {
                                      final cleanCode =
                                          cardNumber.replaceAll(' ', '').trim();
                                      if (cleanCode.isEmpty || hasBarcodeError) {
                                        return _buildBarcodeUnavailable();
                                      }
                                      return Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          BarcodeWidget(
                                            barcode: Barcode.code128(),
                                            data: cleanCode,
                                            width: double.infinity,
                                            height: 64,
                                            drawText: false,
                                            color: Colors.black,
                                            errorBuilder: (context, error) =>
                                                _buildBarcodeUnavailable(),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              const SizedBox(width: 38),
                                              Flexible(
                                                child: Text(
                                                  cardNumber,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.black,
                                                    letterSpacing: 2,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              _BarcodeCopyButton(
                                                value: cleanCode,
                                              ),
                                            ],
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBarcodeUnavailable() {
    return SizedBox(
      height: 82,
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: Color(0xFFDC2626),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  tr('home_barcode_error'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF4B5563),
                  ),
                ),
              ),
            ],
          ),
          if (onRetryBarcode != null) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onRetryBarcode,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFC91C1C).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.refresh_rounded,
                      size: 14,
                      color: Color(0xFFC91C1C),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      tr('common_retry'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFC91C1C),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BarcodeCopyButton extends StatefulWidget {
  const _BarcodeCopyButton({required this.value});

  final String value;

  @override
  State<_BarcodeCopyButton> createState() => _BarcodeCopyButtonState();
}

class _BarcodeCopyButtonState extends State<_BarcodeCopyButton> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleCopy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    _resetTimer?.cancel();
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(tr('home_barcode_copied')),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1500),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey('premium_card_copy_barcode'),
      behavior: HitTestBehavior.opaque,
      onTap: _handleCopy,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: _copied
              ? const Color(0xFFDCFCE7)
              : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _copied
                ? const Color(0xFF86EFAC)
                : const Color(0xFFE5E7EB),
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          _copied ? Icons.check_rounded : Icons.copy_rounded,
          size: 16,
          color: _copied
              ? const Color(0xFF16A34A)
              : const Color(0xFF374151),
        ),
      ),
    );
  }
}
