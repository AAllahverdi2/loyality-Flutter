import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/services/app_version_service.dart';

/// Məcburi və ya istəyə bağlı tətbiq yeniləməsini bütün ekranların üzərində göstərən qlobal overlay.
class GlobalAppUpdateOverlay extends StatelessWidget {
  const GlobalAppUpdateOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUpdateState>(
      valueListenable: AppVersionService.instance.stateNotifier,
      builder: (context, updateState, _) {
        if (!updateState.hasUpdate) {
          return const SizedBox.shrink();
        }

        FocusManager.instance.primaryFocus?.unfocus();

        if (updateState.isForceRequired) {
          return Positioned.fill(
            child: PopScope(
              canPop: false,
              child: _ForceUpdateScreen(updateState: updateState),
            ),
          );
        }

        return Positioned.fill(
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) {
                AppVersionService.instance.dismissOptionalUpdate();
              }
            },
            child: _OptionalUpdateDialogOverlay(updateState: updateState),
          ),
        );
      },
    );
  }
}

class _ForceUpdateScreen extends StatefulWidget {
  const _ForceUpdateScreen({required this.updateState});

  final AppUpdateState updateState;

  @override
  State<_ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

class _ForceUpdateScreenState extends State<_ForceUpdateScreen> {
  bool _isOpeningStore = false;
  bool _isRechecking = false;
  bool _storeOpenFailed = false;

  Future<void> _handleOpenStore() async {
    if (_isOpeningStore) return;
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
    setState(() {
      _isRechecking = true;
      _storeOpenFailed = false;
    });

    await AppVersionService.instance.checkForUpdate(force: true);
    if (!mounted) return;
    setState(() => _isRechecking = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? AppColors.darkBackground : AppColors.background;
    final textColor = isDark ? Colors.white : AppColors.text;
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final outerCircleColor = AppColors.base.withValues(
      alpha: isDark ? 0.12 : 0.08,
    );
    final innerCircleColor = AppColors.base.withValues(
      alpha: isDark ? 0.22 : 0.14,
    );

    final config = widget.updateState.config;
    final title = (config?.title?.isNotEmpty ?? false)
        ? config!.title!
        : tr('app_update_title');
    final description = (config?.message?.isNotEmpty ?? false)
        ? config!.message!
        : tr('app_update_force_desc');

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 124,
                    height: 124,
                    decoration: BoxDecoration(
                      color: outerCircleColor,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: innerCircleColor,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.system_update_rounded,
                        size: 44,
                        color: AppColors.base,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      color: secondaryTextColor,
                    ),
                  ),
                  _VersionPill(
                    currentVersion: widget.updateState.currentVersion,
                    targetVersion: widget.updateState.targetVersion,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isOpeningStore ? null : _handleOpenStore,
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
                          if (_isOpeningStore)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          else
                            const Icon(Icons.download_rounded, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            tr('app_update_button'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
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
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _isRechecking ? null : _handleRecheck,
                    style: TextButton.styleFrom(
                      foregroundColor: secondaryTextColor,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    child: _isRechecking
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: secondaryTextColor,
                            ),
                          )
                        : Text(
                            tr('app_update_recheck'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionalUpdateDialogOverlay extends StatefulWidget {
  const _OptionalUpdateDialogOverlay({required this.updateState});

  final AppUpdateState updateState;

  @override
  State<_OptionalUpdateDialogOverlay> createState() =>
      _OptionalUpdateDialogOverlayState();
}

class _OptionalUpdateDialogOverlayState
    extends State<_OptionalUpdateDialogOverlay> {
  bool _isOpeningStore = false;
  bool _storeOpenFailed = false;

  Future<void> _handleOpenStore() async {
    if (_isOpeningStore) return;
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF141414) : Colors.white;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.border;
    final textColor = isDark ? Colors.white : AppColors.text;
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    final config = widget.updateState.config;
    final title = (config?.title?.isNotEmpty ?? false)
        ? config!.title!
        : tr('app_update_title');
    final description = (config?.message?.isNotEmpty ?? false)
        ? config!.message!
        : tr('app_update_optional_desc');

    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: AppColors.base.withValues(
                          alpha: isDark ? 0.14 : 0.08,
                        ),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: AppColors.base.withValues(
                            alpha: isDark ? 0.24 : 0.14,
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.system_update_rounded,
                          size: 28,
                          color: AppColors.base,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: secondaryTextColor,
                      ),
                    ),
                    _VersionPill(
                      currentVersion: widget.updateState.currentVersion,
                      targetVersion: widget.updateState.targetVersion,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isOpeningStore ? null : _handleOpenStore,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.base,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _isOpeningStore
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                tr('app_update_button'),
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    if (_storeOpenFailed) ...[
                      const SizedBox(height: 10),
                      Text(
                        tr('app_update_store_error'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: TextButton(
                        onPressed: () {
                          AppVersionService.instance.dismissOptionalUpdate();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: secondaryTextColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          tr('app_update_later'),
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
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
    );
  }
}

class _VersionPill extends StatelessWidget {
  const _VersionPill({
    required this.currentVersion,
    required this.targetVersion,
    required this.isDark,
  });

  final String currentVersion;
  final String targetVersion;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final current = currentVersion.trim();
    final target = targetVersion.trim();
    if (target.isEmpty || (current.isEmpty && target.isEmpty)) {
      return const SizedBox.shrink();
    }

    final pillBg =
        isDark ? const Color(0xFF1F1F1F) : const Color(0xFFF4F5F7);
    final pillTextColor =
        isDark ? const Color(0xFFD4D4D8) : const Color(0xFF4B5563);

    final label = (current.isNotEmpty && current != target)
        ? 'v$current  →  v$target'
        : 'v$target';

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: pillTextColor,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}
