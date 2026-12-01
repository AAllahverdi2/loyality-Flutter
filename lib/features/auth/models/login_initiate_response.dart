class LoginInitiateResult {
  final String authProvider;
  final bool requiresOtp;
  final bool requiresPassword;

  const LoginInitiateResult({
    required this.authProvider,
    required this.requiresOtp,
    required this.requiresPassword,
  });

  factory LoginInitiateResult.fromJson(Map<String, dynamic> json) {
    return LoginInitiateResult(
      authProvider: json['authProvider']?.toString().trim() ?? 'Local',
      requiresOtp: _parseBool(json['requiresOtp']),
      requiresPassword: _parseBool(json['requiresPassword']),
    );
  }

  static bool _parseBool(dynamic value) {
    return value == true || value?.toString().toLowerCase() == 'true';
  }
}
