/// A validated backend session (or pending 2FA challenge), including PIN & trust token state.
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.hasPinCode,
    this.requiresTwoFactor = false,
    this.twoFactorToken,
    this.deviceTrustToken,
  });

  final String accessToken;
  final String? refreshToken;
  final bool hasPinCode;
  final bool requiresTwoFactor;
  final String? twoFactorToken;
  final String? deviceTrustToken;

  factory AuthSession.fromJson(dynamic json) {
    if (json is! Map) {
      throw const FormatException('Invalid authentication response');
    }

    final nested = json['result'] ?? json['data'];
    final result = nested is Map ? nested : json;

    final rawRequires2fa =
        result['requiresTwoFactor'] ?? json['requiresTwoFactor'];
    final requiresTwoFactor =
        rawRequires2fa == true ||
        rawRequires2fa?.toString().toLowerCase() == 'true';

    final twoFactorToken =
        (result['twoFactorToken'] ?? json['twoFactorToken'])?.toString().trim();

    final deviceTrustToken =
        (result['deviceTrustToken'] ?? json['deviceTrustToken'])
            ?.toString()
            .trim();

    final token =
        (result['token'] ??
                result['accessToken'] ??
                result['jwtToken'] ??
                json['token'] ??
                json['accessToken'] ??
                json['jwtToken'])
            ?.toString()
            .trim();

    if (requiresTwoFactor) {
      if (twoFactorToken == null || twoFactorToken.isEmpty) {
        throw const FormatException(
          'Two-factor challenge response has no twoFactorToken',
        );
      }
      return AuthSession(
        accessToken: token ?? '',
        refreshToken: null,
        hasPinCode: false,
        requiresTwoFactor: true,
        twoFactorToken: twoFactorToken,
        deviceTrustToken:
            (deviceTrustToken == null || deviceTrustToken.isEmpty)
                ? null
                : deviceTrustToken,
      );
    }

    if (token == null || token.isEmpty) {
      throw const FormatException(
        'Authentication response has no access token',
      );
    }

    final refresh = (result['refreshToken'] ?? json['refreshToken'])
        ?.toString()
        .trim();
    final pin = json.containsKey('hasPinCode')
        ? json['hasPinCode']
        : result['hasPinCode'];

    return AuthSession(
      accessToken: token,
      refreshToken: refresh == null || refresh.isEmpty ? null : refresh,
      hasPinCode: pin == true || pin?.toString().toLowerCase() == 'true',
      requiresTwoFactor: false,
      twoFactorToken: null,
      deviceTrustToken:
          (deviceTrustToken == null || deviceTrustToken.isEmpty)
              ? null
              : deviceTrustToken,
    );
  }
}
