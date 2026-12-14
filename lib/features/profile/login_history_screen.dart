import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/widgets/swipe_back_wrapper.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/profile/models/login_history_item.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:loyallig_flutter/features/profile/services/security_settings_service.dart';

enum _SessionFilter { all, active, signedOut }

class LoginHistoryScreen extends StatefulWidget {
  const LoginHistoryScreen({super.key});

  @override
  State<LoginHistoryScreen> createState() => _LoginHistoryScreenState();
}

class _LoginHistoryScreenState extends State<LoginHistoryScreen> {
  final SecuritySettingsService _service = SecuritySettingsService();
  final AuthService _authService = AuthService();

  LoginHistoryItem? _currentSession;
  List<LoginHistoryItem> _otherSessions = const [];
  bool _loading = true;
  String? _errorMessage;
  String? _revokingSessionId;
  bool _revokingAll = false;
  _SessionFilter _filter = _SessionFilter.all;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      final response = await _service.getAuthSessions(excludeCurrent: true);
      if (!mounted) return;
      setState(() {
        _currentSession = response.currentSession;
        _otherSessions = response.items;
        _loading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = ProfileService.extractErrorMessage(
          e,
          tr('login_history_load_error'),
        );
      });
    }
  }

  List<LoginHistoryItem> get _filteredHistorySessions {
    switch (_filter) {
      case _SessionFilter.all:
        return _otherSessions;
      case _SessionFilter.active:
        return _otherSessions.where((s) => s.isActive).toList();
      case _SessionFilter.signedOut:
        return _otherSessions.where((s) => !s.isActive).toList();
    }
  }

  bool get _canRevokeAll =>
      _currentSession != null || _otherSessions.any((s) => s.isActive);

  Future<void> _terminateSession(LoginHistoryItem session) async {
    if (_revokingSessionId != null || _revokingAll) return;

    final confirmed = await _showConfirmDialog(
      title: tr('login_history_end_session_title'),
      description: tr('login_history_end_session_desc', {
        'device': session.deviceName,
      }),
      confirmLabel: tr('login_history_end_session_btn'),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _revokingSessionId = session.id);

    try {
      await _service.revokeAuthSession(session.id);
      unawaited(HapticFeedback.lightImpact().catchError((_) {}));
      if (!mounted) return;

      if (session.isCurrentDevice) {
        await _authService.clearLocalSession(unregisterPushToken: false);
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
          (route) => false,
        );
        return;
      }

      setState(() {
        _otherSessions = _otherSessions
            .map(
              (s) => s.id == session.id
                  ? s.copyWith(isActive: false, status: 'Revoked')
                  : s,
            )
            .toList();
        _revokingSessionId = null;
      });

      _showSnack(tr('login_history_session_ended'));
      unawaited(_loadSessions(silent: true));
    } catch (e) {
      if (!mounted) return;
      setState(() => _revokingSessionId = null);
      _showSnack(
        ProfileService.extractErrorMessage(e, tr('common_error')),
        isError: true,
      );
    }
  }

  Future<void> _terminateAllSessions() async {
    if (_revokingSessionId != null || _revokingAll) return;

    final confirmed = await _showConfirmDialog(
      title: tr('login_history_revoke_all_title'),
      description: tr('login_history_revoke_all_desc'),
      confirmLabel: tr('login_history_revoke_all_confirm'),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _revokingAll = true);

    try {
      await _service.revokeAllAuthSessions();
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
      // Backend bütün sessiyaları və push tokenləri deaktiv edir;
      // deviceTrustToken qorunur (TokenStorage.clearTokens onu silmir).
      await _authService.clearLocalSession(unregisterPushToken: false);

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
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
                          tr('login_history_title'),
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
                  onPressed: _loadSessions,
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

    final historyList = _filteredHistorySessions;

    return RefreshIndicator(
      color: AppColors.base,
      onRefresh: () => _loadSessions(silent: true),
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
                  if (_currentSession != null) ...[
                    // Bölmə 1: Cari cihaz
                    Text(
                      tr('login_history_current_device').toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: secondaryTextColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _CurrentDeviceCard(
                      item: _currentSession!,
                      isDark: isDark,
                    ),
                  ],

                  if (_canRevokeAll) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed:
                            _revokingAll ? null : _terminateAllSessions,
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
                            : const Icon(Icons.logout_rounded, size: 18),
                        label: Text(
                          tr('login_history_revoke_all_btn'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // Bölmə 2: Digər cihazlar və tarixçə
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('login_history_other_devices').toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: secondaryTextColor,
                        ),
                      ),
                      Text(
                        tr('login_history_count', {
                          'count': '${historyList.length}',
                        }),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: secondaryTextColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Filtr çipləri (Hamısı / Aktiv / Çıxış edilib)
                  Row(
                    children: [
                      _HistoryFilterChip(
                        label: tr('login_history_filter_all'),
                        selected: _filter == _SessionFilter.all,
                        isDark: isDark,
                        onTap: () =>
                            setState(() => _filter = _SessionFilter.all),
                      ),
                      const SizedBox(width: 8),
                      _HistoryFilterChip(
                        label: tr('login_history_filter_active'),
                        selected: _filter == _SessionFilter.active,
                        isDark: isDark,
                        onTap: () =>
                            setState(() => _filter = _SessionFilter.active),
                      ),
                      const SizedBox(width: 8),
                      _HistoryFilterChip(
                        label: tr('login_history_filter_signed_out'),
                        selected: _filter == _SessionFilter.signedOut,
                        isDark: isDark,
                        onTap: () => setState(
                          () => _filter = _SessionFilter.signedOut,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),

          if (historyList.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(24),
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
                        Icons.devices_rounded,
                        size: 36,
                        color: secondaryTextColor,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        tr('login_history_empty'),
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
                itemCount: historyList.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final item = historyList[index];
                  return _DeviceHistoryCard(
                    item: item,
                    isDark: isDark,
                    revoking: _revokingSessionId == item.id,
                    onEndSession: item.isActive
                        ? () => _terminateSession(item)
                        : null,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CurrentDeviceCard extends StatelessWidget {
  const _CurrentDeviceCard({
    required this.item,
    required this.isDark,
  });

  final LoginHistoryItem item;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    const emerald = Color(0xFF22C55E);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: emerald.withValues(alpha: isDark ? 0.35 : 0.30),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF1A2420), Color(0xFF121418)]
              : const [Color(0xFFECFDF5), Color(0xFFFFFFFF)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: -4,
          ),
        ],
      ),
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: emerald.withValues(alpha: isDark ? 0.18 : 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: emerald.withValues(alpha: 0.35)),
            ),
            alignment: Alignment.center,
            child: Icon(
              _platformIcon(item.platform),
              size: 24,
              color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.deviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF111827),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: emerald.withValues(
                          alpha: isDark ? 0.20 : 0.15,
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
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      Icons.login_rounded,
                      size: 14,
                      color: isDark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        '${tr('login_history_login_label')}: ${item.loginTimeLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? const Color(0xFFA1A1AA)
                              : const Color(0xFF4B5563),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceHistoryCard extends StatelessWidget {
  const _DeviceHistoryCard({
    required this.item,
    required this.isDark,
    this.revoking = false,
    this.onEndSession,
  });

  final LoginHistoryItem item;
  final bool isDark;
  final bool revoking;
  final VoidCallback? onEndSession;

  String get _statusLabel {
    if (item.isActive) return tr('login_history_status_active');
    switch (item.status?.toLowerCase()) {
      case 'loggedout':
        return tr('login_history_status_signed_out');
      case 'revoked':
        return tr('login_history_status_revoked');
      case 'expired':
        return tr('login_history_status_expired');
      case 'inactive':
        return tr('login_history_status_inactive');
    }
    if (item.statusName != null && item.statusName!.trim().isNotEmpty) {
      return item.statusName!.trim();
    }
    return tr('login_history_status_signed_out');
  }

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? const Color(0xFF141519) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFEAECEF);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    const emerald = Color(0xFF22C55E);

    final platformAccent = switch (item.platform) {
      LoginDevicePlatform.ios => const Color(0xFF60A5FA),
      LoginDevicePlatform.android => const Color(0xFF34D399),
      LoginDevicePlatform.web => const Color(0xFFA78BFA),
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
                  color: platformAccent.withValues(
                    alpha: isDark ? 0.14 : 0.11,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: platformAccent.withValues(alpha: 0.28),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  _platformIcon(item.platform),
                  size: 22,
                  color: platformAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.deviceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.login_rounded,
                          size: 13.5,
                          color: isDark
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFF16A34A),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${tr('login_history_login_label')}: ${item.loginTimeLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: item.isActive
                      ? emerald.withValues(alpha: isDark ? 0.16 : 0.12)
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : const Color(0xFFF3F4F6)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.isActive) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: emerald,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      _statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: item.isActive
                            ? (isDark
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFF15803D))
                            : secondaryTextColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (onEndSession != null) ...[
            const SizedBox(height: 11),
            Container(height: 1, color: borderColor),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: revoking ? null : onEndSession,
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
                    : const Icon(Icons.power_settings_new_rounded, size: 15),
                label: Text(
                  tr('login_history_end_session_btn'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryFilterChip extends StatelessWidget {
  const _HistoryFilterChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? AppColors.base
        : (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : const Color(0xFFE5E7EB));

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.base.withValues(alpha: isDark ? 0.20 : 0.10)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.white),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? (isDark ? const Color(0xFFFCA5A5) : AppColors.base)
                : (isDark ? const Color(0xFFD4D4D8) : const Color(0xFF4B5563)),
          ),
        ),
      ),
    );
  }
}

IconData _platformIcon(LoginDevicePlatform platform) {
  switch (platform) {
    case LoginDevicePlatform.ios:
      return Icons.phone_iphone_rounded;
    case LoginDevicePlatform.android:
      return Icons.phone_android_rounded;
    case LoginDevicePlatform.web:
      return Icons.laptop_mac_rounded;
  }
}
