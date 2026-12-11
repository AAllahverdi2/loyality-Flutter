enum LoginDevicePlatform { ios, android, web }

class LoginHistoryItem {
  const LoginHistoryItem({
    required this.id,
    required this.deviceName,
    required this.platform,
    required this.osLabel,
    required this.location,
    required this.loginTimeLabel,
    this.logoutTimeLabel,
    this.isCurrentDevice = false,
    this.isActive = false,
  });

  final String id;
  final String deviceName;
  final LoginDevicePlatform platform;
  final String osLabel;
  final String location;
  final String loginTimeLabel;
  final String? logoutTimeLabel;
  final bool isCurrentDevice;
  final bool isActive;

  LoginHistoryItem copyWith({
    bool? isActive,
    String? logoutTimeLabel,
  }) {
    return LoginHistoryItem(
      id: id,
      deviceName: deviceName,
      platform: platform,
      osLabel: osLabel,
      location: location,
      loginTimeLabel: loginTimeLabel,
      logoutTimeLabel: logoutTimeLabel ?? this.logoutTimeLabel,
      isCurrentDevice: isCurrentDevice,
      isActive: isActive ?? this.isActive,
    );
  }

  /// Backend API hazır olduqda birbaşa JSON-dan parse etmək üçün
  factory LoginHistoryItem.fromJson(Map<String, dynamic> json) {
    final deviceName =
        (json['deviceName'] ?? json['device'] ?? 'Unknown Device')
            .toString()
            .trim();
    final lower = deviceName.toLowerCase();
    final platformRaw = (json['platform'] ?? '').toString().toLowerCase();

    final LoginDevicePlatform platform;
    if (platformRaw.contains('ios') ||
        lower.contains('iphone') ||
        lower.contains('ipad')) {
      platform = LoginDevicePlatform.ios;
    } else if (platformRaw.contains('web') ||
        lower.contains('chrome') ||
        lower.contains('safari') ||
        lower.contains('windows') ||
        lower.contains('mac')) {
      platform = LoginDevicePlatform.web;
    } else {
      platform = LoginDevicePlatform.android;
    }

    return LoginHistoryItem(
      id: (json['id'] ?? json['sessionId'] ?? '').toString(),
      deviceName: deviceName,
      platform: platform,
      osLabel: (json['osVersion'] ?? json['os'] ?? '').toString().trim(),
      location: (json['location'] ?? json['city'] ?? '').toString().trim(),
      loginTimeLabel:
          (json['loginAt'] ?? json['createdAt'] ?? '').toString().trim(),
      logoutTimeLabel: json['logoutAt']?.toString().trim(),
      isCurrentDevice: json['isCurrentDevice'] == true,
      isActive: json['isActive'] == true,
    );
  }
}
