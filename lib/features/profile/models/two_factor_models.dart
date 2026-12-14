import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/features/profile/models/login_history_item.dart';

/// ISO tarix sətrini lokal dilə uyğun (məs: `11 Dek 2026, 15:40`) formatlayır
String formatSecurityDateTime(DateTime? dt, {bool includeTime = true}) {
  if (dt == null) return '—';
  final local = dt.toLocal();
  final lang = AppLocalizations.currentLanguageCode.toLowerCase();

  const monthsAz = [
    'Yan',
    'Fev',
    'Mar',
    'Apr',
    'May',
    'İyn',
    'İyl',
    'Avq',
    'Sen',
    'Okt',
    'Noy',
    'Dek',
  ];
  const monthsEn = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  const monthsRu = [
    'Янв',
    'Фев',
    'Мар',
    'Апр',
    'Май',
    'Июн',
    'Июл',
    'Авг',
    'Сен',
    'Окт',
    'Ноя',
    'Дек',
  ];

  final months = switch (lang) {
    'en' => monthsEn,
    'ru' => monthsRu,
    _ => monthsAz,
  };

  final dd = local.day.toString().padLeft(2, '0');
  final monthLabel = months[(local.month - 1).clamp(0, 11)];
  final yyyy = local.year;

  if (!includeTime) {
    return '$dd $monthLabel $yyyy';
  }

  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$dd $monthLabel $yyyy, $hh:$mm';
}

DateTime? parseBackendDateTime(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  final str = raw.toString().trim();
  if (str.isEmpty) return null;
  final parsed = DateTime.tryParse(str);
  if (parsed == null) return null;
  // Backend UTC tarixi "Z" suffix-siz göndərərsə UTC kimi qəbul edirik
  final hasZone = str.endsWith('Z') ||
      str.endsWith('z') ||
      RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(str);
  if (!hasZone && !parsed.isUtc) {
    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
      parsed.microsecond,
    );
  }
  return parsed;
}

bool parseBoolFlag(dynamic raw, {bool fallback = false}) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final str = raw?.toString().trim().toLowerCase();
  if (str == 'true' || str == '1') return true;
  if (str == 'false' || str == '0') return false;
  return fallback;
}

int parseIntValue(dynamic raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString().trim() ?? '') ?? fallback;
}

LoginDevicePlatform detectDevicePlatform({
  String? deviceName,
  String? platform,
  String? userAgent,
}) {
  final combined =
      '${platform ?? ''} ${deviceName ?? ''} ${userAgent ?? ''}'.toLowerCase();

  if (combined.contains('iphone') ||
      combined.contains('ipad') ||
      combined.contains('ios') ||
      combined.contains('darwin') ||
      combined.contains('cfnetwork')) {
    return LoginDevicePlatform.ios;
  }
  if (combined.contains('android') ||
      combined.contains('samsung') ||
      combined.contains('sm-') ||
      combined.contains('xiaomi') ||
      combined.contains('redmi') ||
      combined.contains('poco') ||
      combined.contains('huawei') ||
      combined.contains('honor') ||
      combined.contains('oppo') ||
      combined.contains('vivo') ||
      combined.contains('pixel') ||
      combined.contains('oneplus') ||
      combined.contains('realme')) {
    return LoginDevicePlatform.android;
  }
  if (combined.contains('web') ||
      combined.contains('chrome') ||
      combined.contains('safari') ||
      combined.contains('firefox') ||
      combined.contains('edge') ||
      combined.contains('windows') ||
      combined.contains('macintosh') ||
      combined.contains('macos') ||
      combined.contains('linux')) {
    return LoginDevicePlatform.web;
  }
  return LoginDevicePlatform.android;
}

class TwoFactorStatus {
  const TwoFactorStatus({
    required this.isEnabled,
    required this.trustedDevicesCount,
  });

  final bool isEnabled;
  final int trustedDevicesCount;

  factory TwoFactorStatus.fromJson(Map<String, dynamic> json) {
    return TwoFactorStatus(
      isEnabled: parseBoolFlag(json['isEnabled'] ?? json['isTwoFactorEnabled']),
      trustedDevicesCount: parseIntValue(json['trustedDevicesCount']),
    );
  }
}

class TwoFactorSetupData {
  const TwoFactorSetupData({
    required this.sharedKey,
    required this.formattedKey,
    required this.authenticatorUri,
    this.issuer,
    this.accountName,
  });

  final String sharedKey;
  final String formattedKey;
  final String authenticatorUri;
  final String? issuer;
  final String? accountName;

  String get displayKey =>
      formattedKey.trim().isNotEmpty ? formattedKey.trim() : sharedKey.trim();

  String get copyKey =>
      sharedKey.trim().isNotEmpty
          ? sharedKey.trim()
          : formattedKey.replaceAll(RegExp(r'\s+'), '');

  factory TwoFactorSetupData.fromJson(Map<String, dynamic> json) {
    final shared = (json['sharedKey'] ?? json['secretKey'] ?? '')
        .toString()
        .trim();
    final formatted = (json['formattedKey'] ?? shared).toString().trim();
    final uri = (json['authenticatorUri'] ?? json['qrCodeUri'] ?? '')
        .toString()
        .trim();
    return TwoFactorSetupData(
      sharedKey: shared,
      formattedKey: formatted,
      authenticatorUri: uri,
      issuer: json['issuer']?.toString().trim(),
      accountName: json['accountName']?.toString().trim(),
    );
  }
}

class TwoFactorEnableResult {
  const TwoFactorEnableResult({
    required this.isEnabled,
    this.deviceTrustToken,
  });

  final bool isEnabled;
  final String? deviceTrustToken;

  factory TwoFactorEnableResult.fromJson(Map<String, dynamic> json) {
    final rawTrust = json['deviceTrustToken']?.toString().trim();
    return TwoFactorEnableResult(
      isEnabled: parseBoolFlag(json['isEnabled'], fallback: true),
      deviceTrustToken:
          (rawTrust == null || rawTrust.isEmpty) ? null : rawTrust,
    );
  }
}

class TrustedDeviceItem {
  const TrustedDeviceItem({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    this.ipAddress,
    this.userAgent,
    this.trustedAt,
    this.lastUsedAt,
    this.expiresAt,
    this.isCurrent = false,
  });

  final String id;
  final String deviceId;
  final String deviceName;
  final LoginDevicePlatform platform;
  final String? ipAddress;
  final String? userAgent;
  final DateTime? trustedAt;
  final DateTime? lastUsedAt;
  final DateTime? expiresAt;
  final bool isCurrent;

  String get trustedAtLabel => formatSecurityDateTime(trustedAt);
  String get lastUsedAtLabel => formatSecurityDateTime(lastUsedAt);
  String get expiresAtLabel =>
      formatSecurityDateTime(expiresAt, includeTime: false);

  factory TrustedDeviceItem.fromJson(
    Map<String, dynamic> json, {
    String? currentDeviceId,
  }) {
    final devId = (json['deviceId'] ?? '').toString().trim();
    final rawName = (json['deviceName'] ?? json['device'] ?? '')
        .toString()
        .trim();
    final userAgent = json['userAgent']?.toString().trim();
    final ipAddress = json['ipAddress']?.toString().trim();
    final isCurrentFlag = json.containsKey('isCurrent')
        ? parseBoolFlag(json['isCurrent'])
        : (currentDeviceId != null &&
            currentDeviceId.isNotEmpty &&
            devId.isNotEmpty &&
            devId == currentDeviceId);

    return TrustedDeviceItem(
      id: (json['id'] ?? '').toString().trim(),
      deviceId: devId,
      deviceName: rawName.isNotEmpty ? rawName : 'Unknown Device',
      platform: detectDevicePlatform(
        deviceName: rawName,
        userAgent: userAgent,
      ),
      ipAddress: (ipAddress == null || ipAddress.isEmpty) ? null : ipAddress,
      userAgent: (userAgent == null || userAgent.isEmpty) ? null : userAgent,
      trustedAt: parseBackendDateTime(json['trustedAt'] ?? json['createdAt']),
      lastUsedAt: parseBackendDateTime(json['lastUsedAt']),
      expiresAt: parseBackendDateTime(json['expiresAt']),
      isCurrent: isCurrentFlag,
    );
  }
}

class AuthSessionsResponse {
  const AuthSessionsResponse({
    required this.totalCount,
    required this.deviceCount,
    required this.activeCount,
    required this.loggedOutCount,
    required this.inactiveCount,
    required this.currentSession,
    required this.items,
  });

  final int totalCount;
  final int deviceCount;
  final int activeCount;
  final int loggedOutCount;
  final int inactiveCount;
  final LoginHistoryItem? currentSession;
  final List<LoginHistoryItem> items;

  factory AuthSessionsResponse.fromJson(
    Map<String, dynamic> json, {
    String? currentDeviceId,
  }) {
    LoginHistoryItem? current;
    final rawCurrent = json['currentSession'];
    if (rawCurrent is Map) {
      current = LoginHistoryItem.fromJson(
        Map<String, dynamic>.from(rawCurrent),
        currentDeviceId: currentDeviceId,
        forceCurrent: true,
      );
    }

    final rawItems = json['items'];
    final parsedItems = <LoginHistoryItem>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          final item = LoginHistoryItem.fromJson(
            Map<String, dynamic>.from(entry),
            currentDeviceId: currentDeviceId,
          );
          if (current == null && item.isCurrentDevice) {
            current = item;
          }
          parsedItems.add(item);
        }
      }
    }

    // Cari sessiya həm currentSession, həm də items içində gəlirsə dublikat yaratmırıq
    final currentId = current?.id;
    final otherItems = parsedItems.where((item) {
      if (current != null) {
        if (currentId != null && currentId.isNotEmpty && item.id == currentId) {
          return false;
        }
        if (item.isCurrentDevice) return false;
      }
      return true;
    }).toList();

    return AuthSessionsResponse(
      totalCount: parseIntValue(
        json['totalCount'],
        fallback: parsedItems.length,
      ),
      deviceCount: parseIntValue(
        json['deviceCount'],
        fallback: parsedItems.length,
      ),
      activeCount: parseIntValue(
        json['activeCount'],
        fallback: parsedItems.where((e) => e.isActive).length,
      ),
      loggedOutCount: parseIntValue(json['loggedOutCount']),
      inactiveCount: parseIntValue(json['inactiveCount']),
      currentSession: current,
      items: otherItems,
    );
  }
}
