import 'dart:async';
import 'dart:ui';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/services/app_version_service.dart';
import 'package:loyallig_flutter/core/widgets/network_error_view.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

/// Məcburi və ya istəyə bağlı tətbiq yeniləməsini bütün ekranların üzərində göstərən qlobal overlay.
/// İstifadəçi sistemə daxil olubsa, yeniləmə zamanı kassada istifadə etməsi üçün loyallıq barkodunu ən yuxarıda göstərir.
class GlobalAppUpdateOverlay extends StatefulWidget {
  const GlobalAppUpdateOverlay({super.key});

  @override
  State<GlobalAppUpdateOverlay> createState() => _GlobalAppUpdateOverlayState();
}

class _GlobalAppUpdateOverlayState extends State<GlobalAppUpdateOverlay> {
  bool _isFullscreenBarcode = false;
  bool _showCopiedToast = false;
  Timer? _copiedToastTimer;
  bool _fetchingRemoteBarcode = false;

  @override
  void initState() {
    super.initState();
    AppVersionService.instance.stateNotifier.addListener(_onUpdateStateChanged);
    unawaited(_ensureSessionBarcodeLoaded());
  }

  @override
  void reassemble() {
    super.reassemble();
    if (AppVersionService.instance.stateNotifier.value.hasUpdate) {
      unawaited(_ensureSessionBarcodeLoaded());
    }
  }

  @override
  void dispose() {
    AppVersionService.instance.stateNotifier
        .removeListener(_onUpdateStateChanged);
    _copiedToastTimer?.cancel();
    super.dispose();
  }

  void _onUpdateStateChanged() {
    if (AppVersionService.instance.stateNotifier.value.hasUpdate) {
      unawaited(_ensureSessionBarcodeLoaded());
    } else if (mounted && _isFullscreenBarcode) {
      setState(() => _isFullscreenBarcode = false);
    }
  }

  Future<void> _ensureSessionBarcodeLoaded() async {
    final hasInMemoryToken =
        (ApiClient.instance.accessToken?.trim().isNotEmpty ?? false) ||
        (ApiClient.instance.refreshToken?.trim().isNotEmpty ?? false);
    final hasSession = hasInMemoryToken || await TokenStorage.hasValidSession();
    if (kDebugMode) {
      debugPrint(
        '🔎 [UPDATE OVERLAY BARCODE] hasSession=$hasSession '
        '(inMemory=$hasInMemoryToken, notifier=${TokenStorage.barcodeNotifier.value}, '
        'cached=${ProfileService.cachedBarcode})',
      );
    }
    if (!hasSession) {
      TokenStorage.barcodeNotifier.value = null;
      return;
    }

    final localBarcode = await TokenStorage.loadSessionBarcode();
    if (localBarcode != null && localBarcode.trim().isNotEmpty) {
      return;
    }

    final cached = ProfileService.cachedBarcode?.trim();
    if (cached != null && cached.isNotEmpty) {
      await TokenStorage.saveBarcode(cached);
      return;
    }

    if (_fetchingRemoteBarcode) return;
    _fetchingRemoteBarcode = true;
    try {
      final fetched = await ProfileService().getMyBarcode(forceRefresh: true);
      if (kDebugMode) {
        debugPrint('🔎 [UPDATE OVERLAY BARCODE] remote fetched=$fetched');
      }
      if (fetched != null && fetched.trim().isNotEmpty) {
        await TokenStorage.saveBarcode(fetched.trim());
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [UPDATE OVERLAY BARCODE] remote fetch failed: $e');
      }
    } finally {
      _fetchingRemoteBarcode = false;
    }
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
    return ValueListenableBuilder<AppUpdateState>(
      valueListenable: AppVersionService.instance.stateNotifier,
      builder: (context, updateState, _) {
        if (!updateState.hasUpdate) {
          return const SizedBox.shrink();
        }

        FocusManager.instance.primaryFocus?.unfocus();

        return ValueListenableBuilder<String?>(
          valueListenable: TokenStorage.barcodeNotifier,
          builder: (context, savedBarcode, _) {
            final cleanBarcode = (savedBarcode ?? ProfileService.cachedBarcode)
                    ?.replaceAll(' ', '')
                    .trim() ??
                '';
            final hasBarcode = cleanBarcode.isNotEmpty;

            return Positioned.fill(
              child: PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, _) {
                  if (didPop) return;
                  if (_isFullscreenBarcode) {
                    _closeFullscreen();
                  } else if (!updateState.isForceRequired) {
                    AppVersionService.instance.dismissOptionalUpdate();
                  }
                },
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: (_isFullscreenBarcode && hasBarcode)
                            ? FullscreenOfflineBarcodeView(
                                key: const ValueKey(
                                  'update_fullscreen_barcode',
                                ),
                                barcode: cleanBarcode,
                                onClose: _closeFullscreen,
                                onCopy: () => _copyBarcode(cleanBarcode),
                              )
                            : _GlassAppUpdateOverlay(
                                key: ValueKey(
                                  updateState.isForceRequired
                                      ? 'force_update_glass'
                                      : 'optional_update_glass',
                                ),
                                updateState: updateState,
                                barcode: hasBarcode ? cleanBarcode : null,
                                onOpenFullscreen: _openFullscreen,
                                onCopyBarcode: () => _copyBarcode(cleanBarcode),
                              ),
                      ),
                    ),
                    OfflineCopiedToast(
                      visible: _showCopiedToast,
                      onLightCanvas: _isFullscreenBarcode && hasBarcode,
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

/// Həm məcburi (Force Update), həm də istəyə bağlı yeniləmə üçün vahid
/// tünd şüşə (glassmorphism) və qırmızı vurğulu yeniləmə ekranı.
class _GlassAppUpdateOverlay extends StatefulWidget {
  const _GlassAppUpdateOverlay({
    super.key,
    required this.updateState,
    this.barcode,
    required this.onOpenFullscreen,
    required this.onCopyBarcode,
  });

  final AppUpdateState updateState;
  final String? barcode;
  final VoidCallback onOpenFullscreen;
  final Future<void> Function() onCopyBarcode;

  @override
  State<_GlassAppUpdateOverlay> createState() => _GlassAppUpdateOverlayState();
}

class _GlassAppUpdateOverlayState extends State<_GlassAppUpdateOverlay> {
  bool _isOpeningStore = false;
  bool _isRechecking = false;
  bool _storeOpenFailed = false;

  Future<void> _handleOpenStore() async {
    if (_isOpeningStore) return;
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
    setState(() {
      _isOpeningStore = true;
      _storeOpenFailed = false;
    });

    final opened = await AppVersionService.instance.openStore();
    if (!mounted) return;
    setState(() {
      _isOpeningStore = false;
      _storeOpenFailed = !opened;
    });
  }

  Future<void> _handleRecheck() async {
    if (_isRechecking) return;
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    setState(() {
      _isRechecking = true;
      _storeOpenFailed = false;
    });

    await AppVersionService.instance.checkForUpdate(force: true);
    if (!mounted) return;
    setState(() => _isRechecking = false);
  }

  void _handleDismiss() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    AppVersionService.instance.dismissOptionalUpdate();
  }

  String _formatVersionLine() {
    final current = widget.updateState.currentVersion.trim();
    final target = widget.updateState.targetVersion.trim();
    if (target.isEmpty) return '';
    if (current.isNotEmpty && current != target) {
      return '(v$current → v$target)';
    }
    return '(v$target)';
  }

  @override
  Widget build(BuildContext context) {
    final isForce = widget.updateState.isForceRequired;
    final config = widget.updateState.config;
    final title = (config?.title?.isNotEmpty ?? false)
        ? config!.title!
        : tr('app_update_title');
    final description = (config?.message?.isNotEmpty ?? false)
        ? config!.message!
        : (isForce
            ? tr('app_update_force_desc')
            : tr('app_update_optional_desc'));
    final versionLine = _formatVersionLine();
    final hasBarcode = widget.barcode != null && widget.barcode!.isNotEmpty;

    final cardContent = Container(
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
                // Üst-sağ qırmızı atmosfer parıltısı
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
                            const Color(0xFFE52536).withValues(alpha: 0.28),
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
                            const Color(0xFFDC2626).withValues(alpha: 0.22),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Alt-sağ yenilə düyməsi arxasında incə qırmızı əks-işıq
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
                            const Color(0xFFFF2E43).withValues(alpha: 0.18),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. Login olmuş istifadəçinin loyallıq barkodu ən yuxarıda
                      if (hasBarcode) ...[
                        _UpdateGlassBarcodeCard(
                          barcode: widget.barcode!,
                          onTapCard: widget.onOpenFullscreen,
                          onCopy: widget.onCopyBarcode,
                        ),
                        const SizedBox(height: 20),
                      ] else ...[
                        const SizedBox(height: 6),
                      ],

                      // 2. Yeniləmə başlığı + versiya + izah (tam enli)
                      SizedBox(
                        width: double.infinity,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: -0.2,
                                  height: 1.28,
                                ),
                              ),
                              if (versionLine.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  versionLine,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.88),
                                    letterSpacing: -0.1,
                                    height: 1.28,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 120,
                                ),
                                child: SingleChildScrollView(
                                  child: Text(
                                    description,
                                    style: TextStyle(
                                      fontSize: 13.2,
                                      height: 1.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.74,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      if (_storeOpenFailed) ...[
                        const SizedBox(height: 12),
                        Text(
                          tr('app_update_store_error'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFFCA5A5),
                          ),
                        ),
                      ],

                      const SizedBox(height: 18),

                      // 3. Eyni ölçülü yan-yana şüşə düymələr
                      Row(
                        children: [
                          Expanded(
                            child: isForce
                                ? _GlassSecondaryButton(
                                    label: tr('app_update_recheck'),
                                    icon: Icons.refresh_rounded,
                                    loading: _isRechecking,
                                    onTap: _handleRecheck,
                                  )
                                : _GlassSecondaryButton(
                                    label: tr('app_update_later'),
                                    icon: Icons.schedule_rounded,
                                    onTap: _handleDismiss,
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _GlassPrimaryUpdateButton(
                              label: tr('app_update_button'),
                              loading: _isOpeningStore,
                              onTap: _handleOpenStore,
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

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // Arxa plan: həm məcburi, həm də istəyə bağlı yeniləmədə eyni dərin tünd fon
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
                  constraints: const BoxConstraints(maxWidth: 386),
                  child: cardContent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateGlassBarcodeCard extends StatefulWidget {
  const _UpdateGlassBarcodeCard({
    required this.barcode,
    required this.onTapCard,
    required this.onCopy,
  });

  final String barcode;
  final VoidCallback onTapCard;
  final Future<void> Function() onCopy;

  @override
  State<_UpdateGlassBarcodeCard> createState() =>
      _UpdateGlassBarcodeCardState();
}

class _UpdateGlassBarcodeCardState extends State<_UpdateGlassBarcodeCard> {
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
            borderRadius: BorderRadius.circular(22),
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
            borderRadius: BorderRadius.circular(21),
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

                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 13, 12, 11),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Üst sətir: AZERA HOLDING loqo + Qırmızı Loyallıq kartı nişanı
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Image.asset(
                              'assets/logo.png',
                              width: 112,
                              height: 28,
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
                                    tr('app_update_barcode_badge'),
                                    style: const TextStyle(
                                      fontSize: 11.5,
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
                          borderRadius: BorderRadius.circular(16),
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
                                height: 64,
                                drawText: false,
                                color: Colors.black,
                                errorBuilder: (context, error) =>
                                    const SizedBox(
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

                      // Tam ekran ipucu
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

class _GlassPrimaryUpdateButton extends StatefulWidget {
  const _GlassPrimaryUpdateButton({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool loading;
  final VoidCallback onTap;

  @override
  State<_GlassPrimaryUpdateButton> createState() =>
      _GlassPrimaryUpdateButtonState();
}

class _GlassPrimaryUpdateButtonState extends State<_GlassPrimaryUpdateButton> {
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
          height: 42,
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
              onTap: widget.loading ? null : widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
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
                        Icons.file_download_outlined,
                        size: 17,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ],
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

class _GlassSecondaryButton extends StatefulWidget {
  const _GlassSecondaryButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool loading;

  @override
  State<_GlassSecondaryButton> createState() => _GlassSecondaryButtonState();
}

class _GlassSecondaryButtonState extends State<_GlassSecondaryButton> {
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
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0.09),
                Colors.white.withValues(alpha: 0.04),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.24),
              width: 1.0,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: widget.loading ? null : widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.loading) ...[
                      const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ] else ...[
                      Icon(
                        widget.icon,
                        size: 16,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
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
