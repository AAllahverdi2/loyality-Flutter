/// A validated backend session, including the PIN state used for navigation.
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.hasPinCode,
  });

  final String accessToken;
  final String? refreshToken;
  final bool hasPinCode;

  factory AuthSession.fromJson(dynamic json) {
    if (json is! Map) {
      throw const FormatException('Invalid authentication response');
    }

    final nested = json['result'] ?? json['data'];
    final result = nested is Map ? nested : json;
    final token =
        (result['token'] ??
                result['accessToken'] ??
                result['jwtToken'] ??
                json['token'] ??
                json['accessToken'] ??
                json['jwtToken'])
            ?.toString()
            .trim();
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
    );
  }
}
