class LoginRequest {
  final String email;
  final String? password;
  final String? otpCode;
  final String deviceId;
  final String deviceName;
  final String? deviceTrustToken;

  LoginRequest({
    required this.email,
    this.password,
    this.otpCode,
    required this.deviceId,
    required this.deviceName,
    this.deviceTrustToken,
  });

  LoginRequest copyWith({String? deviceTrustToken}) {
    return LoginRequest(
      email: email,
      password: password,
      otpCode: otpCode,
      deviceId: deviceId,
      deviceName: deviceName,
      deviceTrustToken: deviceTrustToken ?? this.deviceTrustToken,
    );
  }

  Map<String, dynamic> toJson() {
    final normalizedPassword = _nonEmptyOrNull(password);
    final normalizedOtp = _nonEmptyOrNull(otpCode);
    final normalizedTrustToken = _nonEmptyOrNull(deviceTrustToken);
    return {
      'email': email,
      'password': ?normalizedPassword,
      'otpCode': ?normalizedOtp,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'deviceTrustToken': ?normalizedTrustToken,
    };
  }

  factory LoginRequest.fromJson(Map<String, dynamic> json) {
    return LoginRequest(
      email: json['email'] as String? ?? '',
      password: _nonEmptyOrNull(json['password']?.toString()),
      otpCode: _nonEmptyOrNull(json['otpCode']?.toString()),
      deviceId: json['deviceId'] as String? ?? 'mobile_device',
      deviceName: json['deviceName'] as String? ?? 'Flutter Mobile',
      deviceTrustToken: _nonEmptyOrNull(json['deviceTrustToken']?.toString()),
    );
  }

  static String? _nonEmptyOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
