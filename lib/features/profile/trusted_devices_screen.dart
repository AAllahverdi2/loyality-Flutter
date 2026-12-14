import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';
import 'package:loyallig_flutter/features/profile/models/login_history_item.dart';
import 'package:loyallig_flutter/features/profile/models/two_factor_models.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:loyallig_flutter/features/profile/services/security_settings_service.dart';

class TrustedDevicesScreen extends StatefulWidget {
  const TrustedDevicesScreen({super.key});

  @override
  State<TrustedDevicesScreen> createState() => _TrustedDevicesScreenState();
}

class _TrustedDevicesScreenState extends State<TrustedDevicesScreen> {
  final SecuritySettingsService _service = SecuritySettingsService();

  List<TrustedDeviceItem> _devices = const [];
  bool _loading = true;
  String? _errorMessage;
  String? _revokingId;
  bool _revokingAll = false;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      final list = await _service.getTrustedDevices();
      if (!mounted) return;
      setState(() {
        _devices = list;
        _loading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = ProfileService.extractErrorMessage(
          e,
          tr('trusted_devices_load_error'),
        );
      });
    }
  }

  Future<void> _revokeDevice(TrustedDeviceItem device) async {
    if (_revokingId != null || _revokingAll) return;

    final confirmed = await _showConfirmDialog(
      title: tr('trusted_devices_revoke_title'),
      description: tr('trusted_devices_revoke_desc', {
        'device': device.deviceName,
      }),
      confirmLabel: tr('trusted_devices_revoke_btn'),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _revokingId = device.id);
    try {
      await _service.revokeTrustedDevice(
        id: device.id,
        isCurrent: device.isCurrent,
      );
      unawaited(HapticFeedback.lightImpact().catchError((_) {}));
      if (!mounted) return;
      setState(() {
        _devices = _devices.where((d) => d.id != device.id).toList();
        _revokingId = null;
      });
      _showSnack(tr('trusted_devices_revoked_msg'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _revokingId = null);
      _showSnack(
        ProfileService.extractErrorMessage(e, tr('common_error')),
        isError: true,
      );
    }
  }

  Future<void> _revokeAll() async {
    if (_revokingId != null || _revokingAll || _devices.isEmpty) return;

    final confirmed = await _showConfirmDialog(
      title: tr('trusted_devices_revoke_all_title'),
      description: tr('trusted_devices_revoke_all_desc'),
      confirmLabel: tr('trusted_devices_revoke_all_confirm'),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _revokingAll = true);
    try {
      await _service.revokeAllTrustedDevices();
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
      if (!mounted) return;
      setState(() {
        _devices = const [];
        _revokingAll = false;
      });
      _showSnack(tr('trusted_devices_revoked_all_msg'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _revokingAll = false);
      _showSnack(
        ProfileService.extractErrorMessage(e, tr('common_error')),
        isError: true,
      );
    }
  }

  Future<bool?> _showConfirmDialog({
    required String title,
    required String description,
    required String confirmLabel,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF18181B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF111827),
          ),
        ),
        content: Text(
          description,
          style: TextStyle(
            fontSize: 14,
            height: 1.45,
            color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('common_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              confirmLabel,
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.error : null,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? const Color(0xFF000000) : const Color(0xFFF6F7F9);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    return SwipeBackWrapper(
      child: Scaffold(
        backgroundColor: backgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              // Top bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xFF17171A) : Colors.white,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF2B2B30)
                                : const Color(0xFFE5E7EB),
                          ),
                        ),
                        child: Icon(
                          Icons.chevron_left_rounded,
                          color: textColor,
                          size: 26,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          tr('trusted_devices_title'),
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),

              Expanded(
                child: _buildBody(
                  isDark: isDark,
                  textColor: textColor,
                  secondaryTextColor: secondaryTextColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required bool isDark,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.base),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141519) : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE5E7EB),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 38,
                  color: AppColors.error,
                ),
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: secondaryTextColor,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _loadDevices,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.base,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(tr('common_retry')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.base,
      onRefresh: () => _loadDevices(silent: true),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Info banner
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF141519) : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFE5E7EB),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.base.withValues(
                              alpha: isDark ? 0.16 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.verified_user_outlined,
                            size: 20,
                            color: AppColors.base,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            tr('trusted_devices_info_banner'),
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_devices.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: _revokingAll ? null : _revokeAll,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.error.withValues(
                            alpha: isDark ? 0.12 : 0.06,
                          ),
                          foregroundColor: AppColors.error,
                          side: BorderSide(
                            color: AppColors.error.withValues(alpha: 0.30),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _revokingAll
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.error,
                                ),
                              )
                            : const Icon(
                                Icons.delete_sweep_outlined,
                                size: 19,
                              ),
                        label: Text(
                          tr('trusted_devices_revoke_all_btn'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('trusted_devices_list_header').toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: secondaryTextColor,
                        ),
                      ),
                      Text(
                        tr('login_history_count', {
                          'count': '${_devices.length}',
                        }),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: secondaryTextColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          if (_devices.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 30,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF141519) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.devices_other_rounded,
                        size: 40,
                        color: secondaryTextColor,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('trusted_devices_empty'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: secondaryTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              sliver: SliverList.separated(
                itemCount: _devices.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final item = _devices[index];
                  return _TrustedDeviceCard(
                    item: item,
                    isDark: isDark,
                    revoking: _revokingId == item.id,
                    onRevoke: () => _revokeDevice(item),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _TrustedDeviceCard extends StatelessWidget {
  const _TrustedDeviceCard({
    required this.item,
    required this.isDark,
    required this.revoking,
    required this.onRevoke,
  });

  final TrustedDeviceItem item;
  final bool isDark;
  final bool revoking;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? const Color(0xFF141519) : Colors.white;
    final borderColor = item.isCurrent
        ? const Color(0xFF22C55E).withValues(alpha: isDark ? 0.35 : 0.30)
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFEAECEF));
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    const emerald = Color(0xFF22C55E);

    final platformAccent = item.isCurrent
        ? emerald
        : switch (item.platform) {
            LoginDevicePlatform.ios => const Color(0xFF60A5FA),
            LoginDevicePlatform.android => const Color(0xFF34D399),
            LoginDevicePlatform.web => const Color(0xFFA78BFA),
          };

    final platformIcon = switch (item.platform) {
      LoginDevicePlatform.ios => Icons.phone_iphone_rounded,
      LoginDevicePlatform.android => Icons.phone_android_rounded,
      LoginDevicePlatform.web => Icons.laptop_mac_rounded,
    };

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
            spreadRadius: -3,
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: platformAccent.withValues(alpha: isDark ? 0.15 : 0.11),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: platformAccent.withValues(alpha: 0.30),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(platformIcon, size: 22, color: platformAccent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.deviceName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                        ),
                        if (item.isCurrent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: emerald.withValues(
                                alpha: isDark ? 0.20 : 0.14,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: emerald,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  tr('login_history_this_device'),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (item.lastUsedAt != null)
                      _MetaRow(
                        icon: Icons.schedule_rounded,
                        text:
                            '${tr('trusted_devices_last_used')}: ${item.lastUsedAtLabel}',
                        color: secondaryTextColor,
                      )
                    else if (item.trustedAt != null)
                      _MetaRow(
                        icon: Icons.check_circle_outline_rounded,
                        text:
                            '${tr('trusted_devices_trusted_at')}: ${item.trustedAtLabel}',
                        color: secondaryTextColor,
                      ),
                    if (item.expiresAt != null) ...[
                      const SizedBox(height: 3),
                      _MetaRow(
                        icon: Icons.event_available_rounded,
                        text:
                            '${tr('trusted_devices_expires_at')}: ${item.expiresAtLabel}',
                        color: secondaryTextColor,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Container(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFEAECEF),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (item.ipAddress != null)
                Expanded(
                  child: Text(
                    'IP: ${item.ipAddress}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: secondaryTextColor,
                    ),
                  ),
                )
              else
                const Spacer(),
              TextButton.icon(
                onPressed: revoking ? null : onRevoke,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.error,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: revoking
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.error,
                        ),
                      )
                    : const Icon(Icons.remove_circle_outline_rounded, size: 16),
                label: Text(
                  tr('trusted_devices_revoke_btn'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
