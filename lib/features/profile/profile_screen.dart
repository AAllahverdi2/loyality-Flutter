import 'dart:async';

import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/network_monitor.dart';
import 'package:loyallig_flutter/core/routes/smooth_page_route.dart';
import 'package:loyallig_flutter/core/services/app_version_service.dart';
import 'package:loyallig_flutter/core/theme/app_theme.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:loyallig_flutter/features/notifications/services/notifications_store.dart';
import 'package:loyallig_flutter/features/profile/widgets/employee_verify_dialog.dart';
import 'package:loyallig_flutter/features/profile/widgets/language_bottom_sheet.dart';
import 'package:loyallig_flutter/features/profile/widgets/profile_header.dart';
import 'package:loyallig_flutter/features/profile/widgets/profile_item.dart';
import 'package:loyallig_flutter/features/profile/widgets/profile_section.dart';
import 'package:loyallig_flutter/features/profile/widgets/profile_skeleton.dart';
import 'package:loyallig_flutter/features/profile/widgets/terms_bottom_sheet.dart';
import 'package:loyallig_flutter/features/profile/widgets/theme_bottom_sheet.dart';
import 'package:loyallig_flutter/features/profile/widgets/user_card.dart';
import 'package:loyallig_flutter/features/profile/widgets/wallet_pass_bottom_sheet.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/profile/login_history_screen.dart';
import 'package:loyallig_flutter/features/profile/models/user_profile.dart';
import 'package:loyallig_flutter/features/profile/personal_info_screen.dart';
import 'package:loyallig_flutter/features/profile/security_screen.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static String? _cachedAppVersion;

  bool _loading = true;
  String _themeMode = AppTheme.currentModeString;
  String? _appVersion = _cachedAppVersion;
  final AuthService _authService = AuthService();
  final ProfileService _profileService = ProfileService();
  UserProfile? _profile;

  String get _language => AppLocalizations.currentLanguageLabel;

  @override
  void initState() {
    super.initState();
    if (ProfileService.cachedProfile != null) {
      _profile = ProfileService.cachedProfile;
      _loading = false;
    }
    ProfileService.profileNotifier.addListener(_onProfileChanged);
    NetworkMonitor.instance.reconnectNotifier.addListener(_onReconnected);
    unawaited(NotificationsStore.instance.refreshNotificationPermissionStatus());
    _loadAppVersion();
    _loadProfile(forceRefresh: true);
  }

  Future<void> _loadAppVersion({bool forceRefresh = true}) async {
    final cachedRemote =
        AppVersionService.instance.latestPlatformConfig?.formattedVersion;
    if (cachedRemote != null && cachedRemote.isNotEmpty) {
      _cachedAppVersion = cachedRemote;
      if (mounted && _appVersion != cachedRemote) {
        setState(() => _appVersion = cachedRemote);
      }
    }

    try {
      final config = await AppVersionService.instance.fetchPlatformConfig(
        force: forceRefresh,
      );
      final remoteFormatted = config?.formattedVersion ?? '';
      if (remoteFormatted.isNotEmpty) {
        _cachedAppVersion = remoteFormatted;
        if (mounted) {
          setState(() => _appVersion = remoteFormatted);
        }
        return;
      }
    } catch (_) {}

    if (_cachedAppVersion != null && _cachedAppVersion!.isNotEmpty) return;

    // Server əlçatmaz olarsa lokal paket versiyasına fallback edirik
    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      final build = info.buildNumber.trim();
      if (version.isEmpty) return;
      final formatted = build.isNotEmpty ? '$version ($build)' : version;
      _cachedAppVersion = formatted;
      if (mounted) {
        setState(() => _appVersion = formatted);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    ProfileService.profileNotifier.removeListener(_onProfileChanged);
    NetworkMonitor.instance.reconnectNotifier.removeListener(_onReconnected);
    super.dispose();
  }

  void _onProfileChanged() {
    final latest = ProfileService.profileNotifier.value;
    if (mounted && latest != null) {
      setState(() {
        _profile = latest;
        _loading = false;
      });
    }
  }

  void _onReconnected() {
    if (mounted) {
      _loadProfile(forceRefresh: true);
      _loadAppVersion(forceRefresh: true);
    }
  }

  Future<void> _loadProfile({bool forceRefresh = false}) async {
    try {
      final profile = await _profileService.getMyProfile(
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _profile = profile;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _showEmployeeVerifyDialog() async {
    UserProfile? verifiedProfile;
    final submittedCode = await EmployeeVerifyDialog.show(
      context,
      onSubmit: (code) async {
        verifiedProfile = await _profileService.verifyPersonalCode(code);
      },
    );
    if (!mounted) return;

    // Əgər "artıq əməkdaşdır" cavabı ilə profil keşdə yenilənibsə, UI-ı dərhal sinxronlaşdırırıq
    if (submittedCode == null || submittedCode.isEmpty) {
      if (ProfileService.cachedProfile?.isEmployee == true &&
          _profile?.isEmployee != true) {
        setState(() => _profile = ProfileService.cachedProfile);
      }
      return;
    }

    if (verifiedProfile != null) {
      setState(() => _profile = verifiedProfile);
    } else if (ProfileService.cachedProfile != null) {
      setState(() => _profile = ProfileService.cachedProfile);
    } else {
      unawaited(_loadProfile(forceRefresh: true));
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.verified_rounded,
                color: Colors.white,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tr('employee_verify_success')),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  void _handleLogout() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('profile_logout')),
        content: Text(tr('profile_logout_confirm_desc')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('common_cancel')),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();

              // Çıxış zamanı yüklənmə pəncərəsi
              showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const Center(
                  child: CircularProgressIndicator(),
                ),
              );

              // Serverdən və yerli yaddaşdan çıxış edirik
              await _authService.logout();

              if (!mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute<void>(
                  builder: (_) => const LoginScreen(),
                ),
                (route) => false,
              );
            },
            child: Text(
              tr('profile_logout'),
              style: const TextStyle(color: Color(0xFFDC2626)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleNotificationSwitchChange(bool value) async {
    final outcome = await NotificationsStore.instance.toggleNotifications(value);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    switch (outcome) {
      case NotificationToggleOutcome.enabled:
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(tr('notifications_enabled_msg')),
              behavior: SnackBarBehavior.floating,
            ),
          );
      case NotificationToggleOutcome.disabled:
        if (!value) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(tr('notifications_disabled_msg')),
                behavior: SnackBarBehavior.floating,
              ),
            );
        }
      case NotificationToggleOutcome.settingsOpenFailed:
        final isNative = NotificationsStore.instance.isNativeNotificationPlatform;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                isNative
                    ? tr('notifications_settings_open_failed')
                    : tr('notifications_web_blocked_hint'),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
      case NotificationToggleOutcome.openedSystemSettings:
        break;
    }
  }

  String get _themeModeLabel => switch (_themeMode) {
        'light' => tr('profile_theme_light'),
        'dark' => tr('profile_theme_dark'),
        _ => tr('profile_theme_system'),
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? const Color(0xFF000000) : const Color(0xFFF8F9FA);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    if (_loading) {
      return Scaffold(
        backgroundColor: backgroundColor,
        body: const SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: 30),
            child: ProfileSkeleton(),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileHeader(),

              UserCard(
                name: _profile?.displayName ?? 'İstifadəçi',
                role: _profile?.visibleEmail ?? '',
                status: (_profile?.isEmployee == true)
                    ? tr('home_employee_member')
                    : (_profile?.isPremium == true)
                        ? tr('home_premium_member')
                        : tr('home_standard_member'),
                isEmployee: _profile?.isEmployee == true,
                avatarUrl: _profile?.avatarUrl,
                avatarFileName: _profile?.avatarFileName,
                showStatusInfo: _profile?.isEmployee != true &&
                    _profile?.isPremium != true,
                onStatusInfoTap: _showEmployeeVerifyDialog,
                onEditTap: () {
                  Navigator.of(context).push(
                    SmoothPageRoute<void>(
                      builder: (_) => PersonalInfoScreen(profile: _profile),
                    ),
                  ).then((_) => _loadProfile(forceRefresh: true));
                },
              ),

              // Account Settings
              ProfileSection(
                title: tr('profile_account_settings'),
                children: [
                  ProfileItem(
                    icon: Icons.person_outline_rounded,
                    title: tr('profile_personal_info'),
                    onTap: () {
                      Navigator.of(context).push(
                        SmoothPageRoute<void>(
                          builder: (_) => PersonalInfoScreen(profile: _profile),
                        ),
                      ).then((_) => _loadProfile());
                    },
                  ),
                  ProfileItem(
                    icon: Icons.shield_outlined,
                    title: tr('security_title'),
                    onTap: () {
                      Navigator.of(context).push(
                        SmoothPageRoute<void>(
                          builder: (_) => SecurityScreen(profile: _profile),
                        ),
                      ).then((_) => _loadProfile());
                    },
                  ),
                  ProfileItem(
                    icon: Icons.account_balance_wallet_outlined,
                    title: WalletPassBottomSheet.profileItemTitle,
                    onTap: () {
                      WalletPassBottomSheet.show(
                        context,
                        profile: _profile,
                        barcode: _profile?.barcode ?? ProfileService.cachedBarcode,
                      );
                    },
                  ),
                ],
              ),

              // App Settings
              ProfileSection(
                title: tr('profile_app_settings'),
                children: [
                  ProfileItem(
                    icon: Icons.language_rounded,
                    title: tr('profile_language'),
                    value: _language,
                    onTap: () {
                      LanguageBottomSheet.show(
                        context,
                        currentLanguage: _language,
                        onSelect: (lang) {
                          setState(() {});
                        },
                      );
                    },
                  ),
                  ProfileItem(
                    icon: Icons.palette_outlined,
                    title: tr('profile_theme'),
                    value: _themeModeLabel,
                    onTap: () {
                      ThemeBottomSheet.show(
                        context,
                        currentMode: _themeMode,
                        onSelect: (mode) {
                          setState(() => _themeMode = mode);
                          AppTheme.setThemeMode(mode);
                        },
                      );
                    },
                  ),
                  ListenableBuilder(
                    listenable: NotificationsStore.instance,
                    builder: (context, _) {
                      final notifStore = NotificationsStore.instance;
                      final isDeniedAtOs =
                          notifStore.isOsNotificationPermissionDenied;
                      return ProfileItem(
                        icon: Icons.notifications_active_outlined,
                        title: tr('profile_notifications'),
                        subtitle: isDeniedAtOs
                            ? tr(
                                notifStore.isNativeNotificationPlatform
                                    ? 'notifications_system_disabled_hint'
                                    : 'notifications_web_blocked_hint',
                              )
                            : null,
                        isSwitch: true,
                        switchValue: notifStore.isNotificationsEnabled,
                        onSwitchChange: _handleNotificationSwitchChange,
                      );
                    },
                  ),
                  ProfileItem(
                    icon: Icons.description_outlined,
                    title: tr('profile_terms'),
                    onTap: () {
                      TermsBottomSheet.show(context);
                    },
                  ),
                  ProfileItem(
                    icon: Icons.devices_rounded,
                    title: tr('login_history_title'),
                    onTap: () {
                      Navigator.of(context).push(
                        SmoothPageRoute<void>(
                          builder: (_) => const LoginHistoryScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),

              // Logout Button
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Material(
                  color: isDark
                      ? const Color(0xFFDC2626).withValues(alpha: 0.2)
                      : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _handleLogout,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.logout_rounded,
                            size: 20,
                            color: Color(0xFFDC2626),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            tr('profile_logout'),
                            style: const TextStyle(
                              color: Color(0xFFDC2626),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // App Version (GET /api/AppVersion-dan dinamik oxunur, oflaynda lokal fallback)
              if (_appVersion != null && _appVersion!.isNotEmpty)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr('profile_app_version'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: secondaryTextColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _appVersion!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                          color: isDark
                              ? const Color(0xFFD4D4D8)
                              : const Color(0xFF4B5563),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
