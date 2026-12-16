import 'dart:async';
import 'dart:ui';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/network_monitor.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';

/// Üzərindən xətt çəkilmiş Wi-Fi işarəsi ilə şəbəkə xətası görünüşü
class NetworkErrorView extends StatefulWidget {
  const NetworkErrorView({
    super.key,
    required this.onRetry,
    this.compact = false,
    this.title,
    this.description,
    this.showRetryStatusFeedback = false,
  });

  final Future<bool> Function() onRetry;
  final bool compact;
  final String? title;
  final String? description;
  final bool showRetryStatusFeedback;

  @override
  State<NetworkErrorView> createState() => _NetworkErrorViewState();
}

class _NetworkErrorViewState extends State<NetworkErrorView> {
  bool _isRetrying = false;
  bool _stillOfflineHint = false;

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _stillOfflineHint = false;
    });

    final ok = await widget.onRetry();
    if (!mounted) return;
    setState(() {
      _isRetrying = false;
      _stillOfflineHint = widget.showRetryStatusFeedback && !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final outerCircleColor = isDark
        ? AppColors.base.withValues(alpha: 0.12)
        : AppColors.base.withValues(alpha: 0.08);
    final innerCircleColor = isDark
        ? AppColors.base.withValues(alpha: 0.22)
        : AppColors.base.withValues(alpha: 0.14);

    final badgeOuterSize = widget.compact ? 84.0 : 124.0;
    final badgeInnerSize = widget.compact ? 62.0 : 88.0;
    final iconSize = widget.compact ? 32.0 : 44.0;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? 20 : 32,
          vertical: 24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: badgeOuterSize,
                height: badgeOuterSize,
                decoration: BoxDecoration(
                  color: outerCircleColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: badgeInnerSize,
                  height: badgeInnerSize,
                  decoration: BoxDecoration(
                    color: innerCircleColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.wifi_off_rounded,
                    size: iconSize,
                    color: AppColors.base,
                  ),
                ),
              ),
              SizedBox(height: widget.compact ? 18 : 28),
              Text(
                widget.title ?? tr('network_error_title'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: widget.compact ? 18 : 22,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.description ?? tr('network_error_desc'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: widget.compact ? 13.5 : 14.5,
                  height: 1.5,
                  color: secondaryTextColor,
                ),
              ),
              SizedBox(height: widget.compact ? 20 : 28),
              SizedBox(
                width: double.infinity,
                height: widget.compact ? 46 : 52,
                child: ElevatedButton(
                  onPressed: _isRetrying ? null : _handleRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.base,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        AppColors.base.withValues(alpha: 0.7),
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_isRetrying)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else
                        const Icon(Icons.refresh_rounded, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        _isRetrying
                            ? tr('network_checking')
                            : tr('network_error_retry'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_stillOfflineHint) ...[
                const SizedBox(height: 14),
                Text(
                  tr('network_still_offline'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Şəbəkə kəsildikdə və ya server əlçatmaz olduqda bütün ekranlar üzərində görünən qlobal səhifə.
/// Aktiv sessiyalı istifadəçinin yaddaşda saxlanan loyallıq barkodu varsa, onu dərhal oflayn kart kimi göstərir.
class GlobalNetworkErrorOverlay extends StatefulWidget {
  const GlobalNetworkErrorOverlay({super.key});

  @override
  State<GlobalNetworkErrorOverlay> createState() =>
      _GlobalNetworkErrorOverlayState();
}

class _GlobalNetworkErrorOverlayState extends State<GlobalNetworkErrorOverlay> {
  bool _isFullscreenBarcode = false;
  bool _isRetrying = false;
  bool _stillOfflineHint = false;
  bool _showCopiedToast = false;
  Timer? _copiedToastTimer;

  @override
  void initState() {
    super.initState();
    NetworkMonitor.instance.isOfflineNotifier.addListener(_onOfflineChanged);
    if (NetworkMonitor.instance.isOffline) {
      unawaited(TokenStorage.loadSessionBarcode());
    }
  }

  @override
  void dispose() {
    NetworkMonitor.instance.isOfflineNotifier.removeListener(_onOfflineChanged);
    _copiedToastTimer?.cancel();
    super.dispose();
  }

  void _onOfflineChanged() {
    if (NetworkMonitor.instance.isOffline) {
      unawaited(TokenStorage.loadSessionBarcode());
    } else if (mounted) {
      setState(() {
        _isFullscreenBarcode = false;
        _stillOfflineHint = false;
        _isRetrying = false;
      });
    }
  }

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() {
      _isRetrying = true;
      _stillOfflineHint = false;
    });

    final ok = await NetworkMonitor.instance.checkConnection();
    if (!mounted) return;
    setState(() {
      _isRetrying = false;
      _stillOfflineHint = !ok;
    });
  }

  Future<void> _copyBarcode(String cleanCode) async {
    await Clipboard.setData(ClipboardData(text: cleanCode));
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));

    _copiedToastTimer?.cancel();
    if (!mounted) return;
    setState(() => _showCopiedToast = true);
    _copiedToastTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() => _showCopiedToast = false);
      }
    });
  }

  void _openFullscreen() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    setState(() => _isFullscreenBarcode = true);
  }

  void _closeFullscreen() {
    setState(() => _isFullscreenBarcode = false);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: NetworkMonitor.instance.isOfflineNotifier,
      builder: (context, isOffline, _) {
        if (!isOffline) {
          return const SizedBox.shrink();
        }

        FocusManager.instance.primaryFocus?.unfocus();

        return ValueListenableBuilder<String?>(
          valueListenable: TokenStorage.barcodeNotifier,
          builder: (context, savedBarcode, _) {
            final cleanBarcode =
                savedBarcode?.replaceAll(' ', '').trim() ?? '';
            final hasBarcode = cleanBarcode.isNotEmpty;

            if (!hasBarcode) {
              return Positioned.fill(
                child: PopScope(
                  canPop: false,
                  child: _OfflineGlassScaffold(
                    key: const ValueKey('offline_glass_no_barcode'),
                    barcode: null,
                    isRetrying: _isRetrying,
                    stillOfflineHint: _stillOfflineHint,
                    onRetry: _handleRetry,
                    onOpenFullscreen: _openFullscreen,
                    onCopy: () async {},
                  ),
                ),
              );
            }

            return Positioned.fill(
              child: PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop && _isFullscreenBarcode) {
                    _closeFullscreen();
                  }
                },
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _isFullscreenBarcode
                            ? FullscreenOfflineBarcodeView(
                                key: const ValueKey(
                                  'fullscreen_offline_barcode',
                                ),
                                barcode: cleanBarcode,
                                onClose: _closeFullscreen,
                                onCopy: () => _copyBarcode(cleanBarcode),
                              )
                            : _OfflineGlassScaffold(
                                key: const ValueKey('offline_barcode_scaffold'),
                                barcode: cleanBarcode,
                                isRetrying: _isRetrying,
                                stillOfflineHint: _stillOfflineHint,
                                onRetry: _handleRetry,
                                onOpenFullscreen: _openFullscreen,
                                onCopy: () => _copyBarcode(cleanBarcode),
                              ),
                      ),
                    ),
                    OfflineCopiedToast(
                      visible: _showCopiedToast,
                      onLightCanvas: _isFullscreenBarcode,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _OfflineGlassScaffold extends StatelessWidget {
  const _OfflineGlassScaffold({
    super.key,
    required this.barcode,
    required this.isRetrying,
    required this.stillOfflineHint,
    required this.onRetry,
    required this.onOpenFullscreen,
    required this.onCopy,
  });

  final String? barcode;
  final bool isRetrying;
  final bool stillOfflineHint;
  final Future<void> Function() onRetry;
  final VoidCallback onOpenFullscreen;
  final Future<void> Function() onCopy;

  @override
  Widget build(BuildContext context) {
    final hasBarcode = barcode != null && barcode!.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // Dərin tünd gecə fonu + zərif qırmızı/göy atmosfer parıltıları
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF0A0D14),
                    Color(0xFF07090E),
                    Color(0xFF0B0A10),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: -90,
                    right: -60,
                    width: 300,
                    height: 300,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.base.withValues(alpha: 0.22),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -100,
                    left: -60,
                    width: 280,
                    height: 280,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFF1E293B).withValues(alpha: 0.35),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: hasBarcode ? 386 : 366),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.62),
                          blurRadius: 36,
                          offset: const Offset(0, 18),
                          spreadRadius: -4,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF1A1D26).withValues(alpha: 0.88),
                                const Color(0xFF101218).withValues(alpha: 0.92),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 1,
                            ),
                          ),
                          child: Stack(
                            children: [
                              // Üst-sağ qırmızı parıltı
                              Positioned(
                                top: -40,
                                right: -40,
                                width: 220,
                                height: 220,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          const Color(0xFFE52536)
                                              .withValues(alpha: 0.28),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Orta-sol zərif qırmızı parıltı
                              Positioned(
                                top: 150,
                                left: -70,
                                width: 210,
                                height: 210,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          const Color(0xFFDC2626)
                                              .withValues(alpha: 0.22),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Alt qırmızı əks-işıq
                              Positioned(
                                bottom: -60,
                                right: -20,
                                width: 200,
                                height: 160,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          const Color(0xFFFF2E43)
                                              .withValues(alpha: 0.18),
                                          Colors.transparent,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              Padding(
                                padding: hasBarcode
                                    ? const EdgeInsets.fromLTRB(16, 16, 16, 18)
                                    : const EdgeInsets.fromLTRB(22, 26, 22, 20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (hasBarcode) ...[
                                      // 1. Barkod kartı ən yuxarıda
                                      OfflineLoyaltyBarcodeCard(
                                        barcode: barcode!,
                                        isDark: true,
                                        onTapCard: onOpenFullscreen,
                                        onCopy: onCopy,
                                      ),
                                      const SizedBox(height: 18),

                                      // 2. Şəbəkə statusu başlığı + izah (tam enli)
                                      SizedBox(
                                        width: double.infinity,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.wifi_off_rounded,
                                                    size: 18,
                                                    color: Color(0xFFFF5C6C),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      tr('network_error_title'),
                                                      style: const TextStyle(
                                                        fontSize: 16.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: Colors.white,
                                                        letterSpacing: -0.2,
                                                        height: 1.28,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                tr('offline_barcode_desc'),
                                                style: TextStyle(
                                                  fontSize: 13.2,
                                                  height: 1.5,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.74),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                    ] else ...[
                                      // Barkod yoxdursa (giriş olunmayıbsa) mərkəzləşdirilmiş şüşə xəta görünüşü
                                      Container(
                                        width: 60,
                                        height: 60,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          gradient: const LinearGradient(
                                            colors: [
                                              Color(0xFFFF4B5C),
                                              Color(0xFFDC2638),
                                              Color(0xFFB91C2B),
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.34),
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFFF2E43)
                                                  .withValues(alpha: 0.45),
                                              blurRadius: 18,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.wifi_off_rounded,
                                          size: 28,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      Text(
                                        tr('network_error_title'),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 18.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        tr('network_error_desc'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.5,
                                          color: Colors.white
                                              .withValues(alpha: 0.74),
                                        ),
                                      ),
                                      const SizedBox(height: 22),
                                    ],

                                    // 3. Parlaq qırmızı şüşə "Yenidən cəhd et" düyməsi
                                    _OfflineGlassRetryButton(
                                      label: isRetrying
                                          ? tr('network_checking')
                                          : tr('network_error_retry'),
                                      loading: isRetrying,
                                      onTap: onRetry,
                                    ),

                                    AnimatedSize(
                                      duration:
                                          const Duration(milliseconds: 200),
                                      curve: Curves.easeOut,
                                      child: stillOfflineHint
                                          ? Padding(
                                              padding: const EdgeInsets.only(
                                                top: 12,
                                              ),
                                              child: Text(
                                                tr('network_still_offline'),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: Color(0xFFFCA5A5),
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink(),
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
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineGlassRetryButton extends StatefulWidget {
  const _OfflineGlassRetryButton({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool loading;
  final Future<void> Function() onTap;

  @override
  State<_OfflineGlassRetryButton> createState() =>
      _OfflineGlassRetryButtonState();
}

class _OfflineGlassRetryButtonState extends State<_OfflineGlassRetryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.loading ? null : (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: Container(
          width: double.infinity,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(
              colors: [
                Color(0xFFFF4B5C),
                Color(0xFFE62739),
                Color(0xFFC91B2C),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.34),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF2E43).withValues(alpha: 0.42),
                blurRadius: 14,
                offset: const Offset(0, 5),
                spreadRadius: -2,
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: widget.loading ? null : () => widget.onTap(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.loading) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ] else ...[
                      const Icon(
                        Icons.refresh_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ],
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.1,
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
    );
  }
}

class OfflineLoyaltyBarcodeCard extends StatefulWidget {
  const OfflineLoyaltyBarcodeCard({
    super.key,
    required this.barcode,
    required this.isDark,
    required this.onTapCard,
    required this.onCopy,
    this.badgeText,
    this.compact = false,
  });

  final String barcode;
  final bool isDark;
  final VoidCallback onTapCard;
  final Future<void> Function() onCopy;
  final String? badgeText;
  final bool compact;

  @override
  State<OfflineLoyaltyBarcodeCard> createState() =>
      _OfflineLoyaltyBarcodeCardState();
}

class _OfflineLoyaltyBarcodeCardState
    extends State<OfflineLoyaltyBarcodeCard> {
  bool _pressed = false;
  bool _copied = false;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleCopyTap() async {
    await widget.onCopy();
    _copiedResetTimer?.cancel();
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedResetTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final radius = compact ? 20.0 : 22.0;
    final innerRadius = compact ? 14.0 : 16.0;
    final barcodeHeight = compact ? 54.0 : 64.0;
    final badgeLabel = widget.badgeText ?? tr('offline_barcode_badge');

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTapCard,
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.17),
              width: 1,
            ),
            gradient: const LinearGradient(
              colors: [
                Color(0xFF282D3A),
                Color(0xFF171A23),
                Color(0xFF121218),
              ],
              stops: [0.0, 0.55, 1.0],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.36),
                blurRadius: 20,
                offset: const Offset(0, 10),
                spreadRadius: -4,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius - 1),
            child: Stack(
              children: [
                // Üst-sağ qırmızı işıltı
                Positioned(
                  top: -55,
                  right: -45,
                  width: 190,
                  height: 190,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFFE52536).withValues(alpha: 0.38),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Alt-sol zərif qırmızı parıltı
                Positioned(
                  bottom: -65,
                  left: -35,
                  width: 170,
                  height: 170,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFFB91C1C).withValues(alpha: 0.30),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Kartın əsas məzmunu
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 13, 12, 11),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Yuxarı sətir: Azera loqosu + Qırmızı status nişanı
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Image.asset(
                              'assets/logo.png',
                              width: compact ? 104 : 112,
                              height: compact ? 25 : 28,
                              fit: BoxFit.contain,
                              alignment: Alignment.centerLeft,
                              color: Colors.white,
                              colorBlendMode: BlendMode.srcIn,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5.5,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    const Color(0xFFEF3345)
                                        .withValues(alpha: 0.78),
                                    const Color(0xFF991B26)
                                        .withValues(alpha: 0.78),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFFCA5A5)
                                      .withValues(alpha: 0.45),
                                  width: 0.9,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFEF3345)
                                        .withValues(alpha: 0.32),
                                    blurRadius: 12,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFF6B7A),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    badgeLabel,
                                    style: TextStyle(
                                      fontSize: compact ? 10.5 : 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      letterSpacing: 0.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Ağ barkod paneli (üst saf ağ, alt yumşaq boz nömrə zolağı)
                      Container(
                        width: double.infinity,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(innerRadius),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              offset: const Offset(0, 6),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 12, 14, 10),
                              child: BarcodeWidget(
                                barcode: Barcode.code128(),
                                data: widget.barcode,
                                width: double.infinity,
                                height: barcodeHeight,
                                drawText: false,
                                color: Colors.black,
                                errorBuilder: (context, error) => SizedBox(
                                  height: barcodeHeight,
                                  child: const Center(
                                    child: Icon(
                                      Icons.qr_code_2_rounded,
                                      size: 32,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: double.infinity,
                              color: const Color(0xFFF3F5F9),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const SizedBox(width: 36),
                                  Flexible(
                                    child: Text(
                                      widget.barcode,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF111827),
                                        letterSpacing: 2.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _handleCopyTap,
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 180),
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: _copied
                                            ? const Color(0xFFDCFCE7)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: _copied
                                              ? const Color(0xFF86EFAC)
                                              : const Color(0xFFD1D5DB),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        _copied
                                            ? Icons.check_rounded
                                            : Icons.copy_rounded,
                                        size: 14.5,
                                        color: _copied
                                            ? const Color(0xFF16A34A)
                                            : const Color(0xFF4B5563),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Tam ekran üçün toxunma ipucu
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.open_in_full_rounded,
                            size: 12.5,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tr('offline_barcode_tap_fullscreen'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.76),
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FullscreenOfflineBarcodeView extends StatefulWidget {
  const FullscreenOfflineBarcodeView({
    super.key,
    required this.barcode,
    required this.onClose,
    required this.onCopy,
  });

  final String barcode;
  final VoidCallback onClose;
  final Future<void> Function() onCopy;

  @override
  State<FullscreenOfflineBarcodeView> createState() =>
      _FullscreenOfflineBarcodeViewState();
}

class _FullscreenOfflineBarcodeViewState
    extends State<FullscreenOfflineBarcodeView> {
  bool _copied = false;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleCopy() async {
    await widget.onCopy();
    _copiedResetTimer?.cancel();
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedResetTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isPortrait = screenSize.height >= screenSize.width;
    final verticalBarcodeHeight = screenSize.height * 0.64;
    final verticalBarcodeWidth =
        (screenSize.width * 0.44).clamp(140.0, 220.0);
    final horizontalBarcodeWidth =
        (screenSize.width * 0.72).clamp(260.0, 520.0);
    final horizontalBarcodeHeight =
        (screenSize.height * 0.32).clamp(100.0, 165.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // Üst panel: Loqo + Kopyala + Bağla
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Image.asset(
                      'assets/logo.png',
                      width: 120,
                      height: 30,
                      fit: BoxFit.contain,
                      alignment: Alignment.centerLeft,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: _handleCopy,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: _copied
                                  ? const Color(0xFFDCFCE7)
                                  : const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _copied
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFE5E7EB),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _copied
                                      ? Icons.check_rounded
                                      : Icons.copy_rounded,
                                  size: 17,
                                  color: _copied
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFF111827),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _copied
                                      ? tr('offline_barcode_copied_short')
                                      : tr('offline_barcode_copy'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _copied
                                        ? const Color(0xFF16A34A)
                                        : const Color(0xFF111827),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: widget.onClose,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF3F4F6),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.close_rounded,
                              size: 22,
                              color: Color(0xFF111827),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Mərkəzdə iri skaner barkodu
              Expanded(
                child: Center(
                  child: isPortrait
                      ? SizedBox(
                          height: verticalBarcodeHeight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 14),
                                child: RotatedBox(
                                  quarterTurns: 1,
                                  child: Text(
                                    widget.barcode,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.black,
                                      letterSpacing: 4,
                                    ),
                                  ),
                                ),
                              ),
                              RotatedBox(
                                quarterTurns: 1,
                                child: BarcodeWidget(
                                  barcode: Barcode.code128(),
                                  data: widget.barcode,
                                  width: verticalBarcodeHeight,
                                  height: verticalBarcodeWidth,
                                  drawText: false,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BarcodeWidget(
                                barcode: Barcode.code128(),
                                data: widget.barcode,
                                width: horizontalBarcodeWidth,
                                height: horizontalBarcodeHeight,
                                drawText: false,
                                color: Colors.black,
                              ),
                              const SizedBox(height: 18),
                              Text(
                                widget.barcode,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.black,
                                  letterSpacing: 4.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),

              // Alt skaner ipucu
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.qr_code_scanner_rounded,
                        size: 16,
                        color: Color(0xFF4B5563),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          tr('offline_barcode_fullscreen_hint'),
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OfflineCopiedToast extends StatelessWidget {
  const OfflineCopiedToast({
    super.key,
    required this.visible,
    required this.onLightCanvas,
  });

  final bool visible;
  final bool onLightCanvas;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final toastBg = onLightCanvas || !isDark
        ? const Color(0xFF111827)
        : const Color(0xFF1F2937);

    return Positioned(
      left: 24,
      right: 24,
      bottom: 28,
      child: IgnorePointer(
        child: SafeArea(
          top: false,
          child: Center(
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, 0.35),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: visible ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: toastBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.32),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: Color(0xFF4ADE80),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        tr('home_barcode_copied'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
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
