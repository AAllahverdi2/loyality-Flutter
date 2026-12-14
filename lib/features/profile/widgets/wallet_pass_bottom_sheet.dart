import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/services/biometric_service.dart';
import 'package:loyallig_flutter/features/history/services/wallet_service.dart';
import 'package:loyallig_flutter/features/profile/models/user_profile.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:url_launcher/url_launcher.dart';

enum WalletPlatformType { apple, google, both }

class WalletPassBottomSheet extends StatefulWidget {
  const WalletPassBottomSheet({
    this.profile,
    this.barcode,
    super.key,
  });

  final UserProfile? profile;
  final String? barcode;

  static WalletPlatformType get currentPlatformType {
    if (kIsWeb) return WalletPlatformType.both;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return WalletPlatformType.apple;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return WalletPlatformType.google;
    }
    return WalletPlatformType.both;
  }

  static String get profileItemTitle {
    switch (currentPlatformType) {
      case WalletPlatformType.apple:
        return tr('wallet_add_apple');
      case WalletPlatformType.google:
        return tr('wallet_add_google');
      case WalletPlatformType.both:
        return tr('wallet_add_generic');
    }
  }

  static Future<void> show(
    BuildContext context, {
    UserProfile? profile,
    String? barcode,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WalletPassBottomSheet(
        profile: profile,
        barcode: barcode,
      ),
    );
  }

  @override
  State<WalletPassBottomSheet> createState() => _WalletPassBottomSheetState();
}

class _WalletPassBottomSheetState extends State<WalletPassBottomSheet> {
  final WalletService _walletService = WalletService();
  final ProfileService _profileService = ProfileService();

  String? _resolvedBarcode;
  double? _coinBalance;
  bool _loadingGoogle = false;
  bool _showApplePendingNotice = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initCardPreviewData();
  }

  void _initCardPreviewData() {
    // 1. Barkod
    final direct = widget.barcode?.trim() ??
        widget.profile?.barcode?.trim() ??
        ProfileService.cachedBarcode?.trim() ??
        TokenStorage.barcodeNotifier.value?.trim();
    if (direct != null && direct.isNotEmpty) {
      _resolvedBarcode = direct;
    } else {
      TokenStorage.getBarcode().then((saved) {
        if (mounted && saved != null && saved.trim().isNotEmpty) {
          setState(() => _resolvedBarcode = saved.trim());
        } else {
          _profileService.getMyBarcode().then((remote) {
            if (mounted && remote != null && remote.trim().isNotEmpty) {
              setState(() => _resolvedBarcode = remote.trim());
            }
          }).catchError((_) {});
        }
      });
    }

    // 2. Ümumi bonus balansı
    if (WalletService.cachedBalance != null) {
      _coinBalance = WalletService.cachedBalance!.coinBalance;
    }
    _walletService.getMyBalance().then((bal) {
      if (mounted && bal != null) {
        setState(() => _coinBalance = bal.coinBalance);
      }
    }).catchError((_) {});
  }

  Future<void> _handleAddGoogleTap() async {
    if (_loadingGoogle) return;
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    setState(() {
      _loadingGoogle = true;
      _errorMessage = null;
      _showApplePendingNotice = false;
    });

    try {
      final saveUrl = await _walletService.getGoogleWalletPassSaveUrl();
      final uri = Uri.tryParse(saveUrl);
      if (uri == null || !uri.hasScheme) {
        throw Exception(tr('wallet_open_url_error'));
      }

      final launched = await BiometricService.instance.runWithSuppressedLock(
        () async {
          final externalOk = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          if (externalOk) return true;
          return launchUrl(uri, mode: LaunchMode.platformDefault);
        },
      );

      if (!mounted) return;
      setState(() => _loadingGoogle = false);

      if (launched) {
        Navigator.of(context).pop();
      } else {
        setState(() => _errorMessage = tr('wallet_open_url_error'));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingGoogle = false;
        _errorMessage = ProfileService.extractErrorMessage(
          e,
          tr('wallet_google_pass_error'),
        );
      });
    }
  }

  void _handleAddAppleTap() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    // Apple Wallet (GET /api/Wallet/apple-pass) sertifikatı hazır olduqda bura qoşulacaq.
    setState(() {
      _errorMessage = null;
      _showApplePendingNotice = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF121212) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final handleColor =
        isDark ? const Color(0xFF374151) : const Color(0xFFE5E7EB);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final platform = WalletPassBottomSheet.currentPlatformType;
    final profile = widget.profile ?? ProfileService.cachedProfile;
    final holderName = profile?.displayName.trim().isNotEmpty == true
        ? profile!.displayName.trim()
        : 'Azera Loyallıq';
    final statusLabel = profile?.isPremium == true
        ? tr('home_premium_member')
        : tr('home_standard_member');
    final cleanCode = _resolvedBarcode?.replaceAll(' ', '').trim() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            offset: Offset(0, -4),
            blurRadius: 16,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            14,
            24,
            20 + (bottomInset > 0 ? 4 : 0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: handleColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Başlıq
              Text(
                WalletPassBottomSheet.profileItemTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('wallet_sheet_desc'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: secondaryTextColor,
                ),
              ),
              const SizedBox(height: 20),

              // Wallet Pass önizləmə kartı (Ad/Soyad + Bonus balansı + CODE_128 barkod)
              _WalletPassPreviewCard(
                holderName: holderName,
                statusLabel: statusLabel,
                barcode: cleanCode,
                coinBalance: _coinBalance,
                isDark: isDark,
              ),
              const SizedBox(height: 18),

              // Qısa üstünlüklər
              _WalletBenefitRow(
                icon: Icons.bolt_rounded,
                text: tr('wallet_benefit_fast'),
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              _WalletBenefitRow(
                icon: Icons.wifi_off_rounded,
                text: tr('wallet_benefit_offline'),
                isDark: isDark,
              ),
              const SizedBox(height: 20),

              // Platformaya uyğun Wallet düymələri
              if (platform == WalletPlatformType.apple ||
                  platform == WalletPlatformType.both) ...[
                _WalletActionButton(
                  label: tr('wallet_add_apple'),
                  isApple: true,
                  isDark: isDark,
                  loading: false,
                  onTap: _handleAddAppleTap,
                ),
              ],
              if (platform == WalletPlatformType.both)
                const SizedBox(height: 10),
              if (platform == WalletPlatformType.google ||
                  platform == WalletPlatformType.both) ...[
                _WalletActionButton(
                  label: tr('wallet_add_google'),
                  isApple: false,
                  isDark: isDark,
                  loading: _loadingGoogle,
                  onTap: _handleAddGoogleTap,
                ),
              ],

              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: _errorMessage != null
                    ? Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(
                            alpha: isDark ? 0.16 : 0.08,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.error.withValues(
                              alpha: isDark ? 0.35 : 0.25,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: isDark
                                  ? const Color(0xFFF87171)
                                  : AppColors.error,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: isDark
                                      ? const Color(0xFFFECACA)
                                      : AppColors.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : _showApplePendingNotice
                        ? Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 14),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.base.withValues(
                                alpha: isDark ? 0.14 : 0.08,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.base.withValues(
                                  alpha: isDark ? 0.30 : 0.20,
                                ),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 18,
                                  color: isDark
                                      ? const Color(0xFFF87171)
                                      : AppColors.base,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    tr('wallet_apple_coming_soon_hint'),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.4,
                                      color: isDark
                                          ? const Color(0xFFE4E4E7)
                                          : const Color(0xFF374151),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletPassPreviewCard extends StatelessWidget {
  const _WalletPassPreviewCard({
    required this.holderName,
    required this.statusLabel,
    required this.barcode,
    required this.isDark,
    this.coinBalance,
  });

  final String holderName;
  final String statusLabel;
  final String barcode;
  final double? coinBalance;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.08),
        ),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF282D3A),
            Color(0xFF171A22),
            Color(0xFF0E1015),
          ],
          stops: [0.0, 0.55, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
            offset: const Offset(0, 12),
            blurRadius: 24,
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          children: [
            Positioned(
              top: -55,
              right: -45,
              width: 160,
              height: 160,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.base.withValues(alpha: 0.28),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Image.asset(
                        'assets/logo.png',
                        width: 118,
                        height: 28,
                        fit: BoxFit.contain,
                        alignment: Alignment.centerLeft,
                        color: Colors.white,
                        colorBlendMode: BlendMode.srcIn,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('wallet_card_holder').toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              holderName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (coinBalance != null) ...[
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              tr('home_bonus').toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${coinBalance!.toStringAsFixed(2)} ₼',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: barcode.isNotEmpty
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BarcodeWidget(
                                barcode: Barcode.code128(),
                                data: barcode,
                                width: double.infinity,
                                height: 52,
                                drawText: false,
                                color: Colors.black,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                barcode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                  color: Color(0xFF111827),
                                ),
                              ),
                            ],
                          )
                        : const SizedBox(
                            height: 64,
                            child: Center(
                              child: Icon(
                                Icons.qr_code_2_rounded,
                                size: 32,
                                color: Color(0xFF9CA3AF),
                              ),
                            ),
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

class _WalletBenefitRow extends StatelessWidget {
  const _WalletBenefitRow({
    required this.icon,
    required this.text,
    required this.isDark,
  });

  final IconData icon;
  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: AppColors.base.withValues(alpha: isDark ? 0.16 : 0.09),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 16,
            color: isDark ? const Color(0xFFF87171) : AppColors.base,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFFD4D4D8) : const Color(0xFF374151),
            ),
          ),
        ),
      ],
    );
  }
}

class _WalletActionButton extends StatelessWidget {
  const _WalletActionButton({
    required this.label,
    required this.isApple,
    required this.isDark,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool isApple;
  final bool isDark;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Material(
        color: const Color(0xFF000000),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: loading ? null : onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.22 : 0.08),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading) ...[
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  ),
                ] else ...[
                  _WalletBadgeGlyph(isApple: isApple),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletBadgeGlyph extends StatelessWidget {
  const _WalletBadgeGlyph({required this.isApple});

  final bool isApple;

  @override
  Widget build(BuildContext context) {
    final stripColors = isApple
        ? const [
            Color(0xFF38BDF8),
            Color(0xFFFACC15),
            Color(0xFF4ADE80),
            Color(0xFFFB7185),
          ]
        : const [
            Color(0xFF4285F4),
            Color(0xFF34A853),
            Color(0xFFFBBC05),
            Color(0xFFEA4335),
          ];

    return Container(
      width: 28,
      height: 22,
      decoration: BoxDecoration(
        color: const Color(0xFF1F2937),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < stripColors.length; i++)
            Expanded(
              flex: i == stripColors.length - 1 ? 3 : 1,
              child: Container(color: stripColors[i]),
            ),
        ],
      ),
    );
  }
}
