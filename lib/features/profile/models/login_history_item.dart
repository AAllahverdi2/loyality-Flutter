import 'package:loyallig_flutter/features/profile/models/two_factor_models.dart';

enum LoginDevicePlatform { ios, android, web }

class LoginHistoryItem {
  const LoginHistoryItem({
    required this.id,
    required this.deviceName,
    required this.platform,
    required this.loginTimeLabel,
    this.deviceId,
    this.ipAddress,
    this.userAgent,
    this.status,
    this.statusName,
    this.osLabel = '',
    this.location = '',
    this.loginAt,
    this.lastSeenAt,
    this.isCurrentDevice = false,
    this.isActive = false,
  });

  final String id;
  final String? deviceId;
  final String deviceName;
  final LoginDevicePlatform platform;
  final String? ipAddress;
  final String? userAgent;
  final String? status;
  final String? statusName;
  final String osLabel;
  final String location;
  final String loginTimeLabel;
  final DateTime? loginAt;
  final DateTime? lastSeenAt;
  final bool isCurrentDevice;
  final bool isActive;

  LoginHistoryItem copyWith({
    bool? isActive,
    String? status,
    String? statusName,
  }) {
    return LoginHistoryItem(
      id: id,
      deviceId: deviceId,
      deviceName: deviceName,
      platform: platform,
      ipAddress: ipAddress,
      userAgent: userAgent,
      status: status ?? this.status,
      statusName: statusName ?? this.statusName,
      osLabel: osLabel,
      location: location,
      loginTimeLabel: loginTimeLabel,
      loginAt: loginAt,
      lastSeenAt: lastSeenAt,
      isCurrentDevice: isCurrentDevice,
      isActive: isActive ?? this.isActive,
    );
  }

  static String _fallbackDeviceName(String? userAgent) {
    final ua = (userAgent ?? '').toLowerCase();
    if (ua.contains('iphone')) return 'iPhone';
    if (ua.contains('ipad')) return 'iPad';
    if (ua.contains('android')) return 'Android';
    if (ua.contains('windows')) return 'Windows PC';
    if (ua.contains('macintosh') || ua.contains('macos')) return 'Mac';
    if (ua.contains('linux')) return 'Linux';
    return 'Unknown Device';
  }

  /// GET /api/Auth/sessions cavabındakı sessiya obyektini parse edir
  factory LoginHistoryItem.fromJson(
    Map<String, dynamic> json, {
    String? currentDeviceId,
    bool forceCurrent = false,
  }) {
    final userAgent = json['userAgent']?.toString().trim();
    final ipAddress = json['ipAddress']?.toString().trim();
    final rawDeviceName =
        (json['deviceName'] ?? json['device'] ?? '').toString().trim();
    final deviceName = rawDeviceName.isNotEmpty
        ? rawDeviceName
        : _fallbackDeviceName(userAgent);
    final devId = json['deviceId']?.toString().trim();
    final platformRaw = json['platform']?.toString().trim();

    final platform = detectDevicePlatform(
      deviceName: deviceName,
      platform: platformRaw,
      userAgent: userAgent,
    );

    final statusRaw = json['status']?.toString().trim();
    final statusNameRaw = json['statusName']?.toString().trim();
    final statusLower = statusRaw?.toLowerCase() ?? '';

    final bool isActive;
    if (json.containsKey('isActive') && json['isActive'] != null) {
      isActive = parseBoolFlag(json['isActive']);
    } else if (statusLower.isNotEmpty) {
      isActive = statusLower == 'active' || statusLower == '1';
    } else {
      isActive = false;
    }

    final rawCurrent = json['isCurrent'] ??
        json['isCurrentSession'] ??
        json['isCurrentDevice'];
    final bool isCurrentDevice;
    if (forceCurrent) {
      isCurrentDevice = true;
    } else if (rawCurrent != null) {
      isCurrentDevice = parseBoolFlag(rawCurrent);
    } else {
      isCurrentDevice = isActive &&
          currentDeviceId != null &&
          currentDeviceId.isNotEmpty &&
          devId != null &&
          devId == currentDeviceId;
    }

    final rawLoginAt = json['loginAt'] ??
        json['loggedInAt'] ??
        json['createdAt'] ??
        json['issuedAt'];
    final loginAt = parseBackendDateTime(rawLoginAt);
    final lastSeenAt = parseBackendDateTime(
      json['lastSeenAt'] ??
          json['lastActivityAt'] ??
          json['lastUsedAt'] ??
          json['updatedAt'],
    );

    final loginTimeLabel = loginAt != null
        ? formatSecurityDateTime(loginAt)
        : (rawLoginAt?.toString().trim().isNotEmpty == true
            ? rawLoginAt.toString().trim()
            : '—');

    return LoginHistoryItem(
      id: (json['id'] ?? json['sessionId'] ?? '').toString().trim(),
      deviceId: (devId == null || devId.isEmpty) ? null : devId,
      deviceName: deviceName,
      platform: platform,
      ipAddress: (ipAddress == null || ipAddress.isEmpty) ? null : ipAddress,
      userAgent: (userAgent == null || userAgent.isEmpty) ? null : userAgent,
      status: (statusRaw == null || statusRaw.isEmpty) ? null : statusRaw,
      statusName: (statusNameRaw == null || statusNameRaw.isEmpty)
          ? null
          : statusNameRaw,
      osLabel: (json['osVersion'] ?? json['os'] ?? '').toString().trim(),
      location: (json['location'] ?? json['city'] ?? '').toString().trim(),
      loginTimeLabel: loginTimeLabel,
      loginAt: loginAt,
      lastSeenAt: lastSeenAt,
      isCurrentDevice: isCurrentDevice,
      isActive: isActive,
    );
  }
}
