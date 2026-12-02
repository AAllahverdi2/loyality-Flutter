class LoginRequest {
  final String email;
  final String? password;
  final String? otpCode;
  final String deviceId;
  final String deviceName;

  LoginRequest({
    required this.email,
    this.password,
    this.otpCode,
    required this.deviceId,
    required this.deviceName,
  });

  Map<String, dynamic> toJson() {
    final normalizedPassword = _nonEmptyOrNull(password);
    final normalizedOtp = _nonEmptyOrNull(otpCode);
    return {
      'email': email,
      'password': ?normalizedPassword,
      'otpCode': ?normalizedOtp,
      'deviceId': deviceId,
      'deviceName': deviceName,
    };
  }

  factory LoginRequest.fromJson(Map<String, dynamic> json) {
    return LoginRequest(
      email: json['email'] as String? ?? '',
      password: _nonEmptyOrNull(json['password']?.toString()),
      otpCode: _nonEmptyOrNull(json['otpCode']?.toString()),
      deviceId: json['deviceId'] as String? ?? 'mobile_device',
      deviceName: json['deviceName'] as String? ?? 'Flutter Mobile',
    );
  }

  static String? _nonEmptyOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
