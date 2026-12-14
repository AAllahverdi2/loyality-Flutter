class GoogleLoginRequest {
  final String idToken;
  final String deviceId;
  final String deviceName;
  final String? deviceTrustToken;

  GoogleLoginRequest({
    required this.idToken,
    required this.deviceId,
    required this.deviceName,
    this.deviceTrustToken,
  });

  GoogleLoginRequest copyWith({String? deviceTrustToken}) {
    return GoogleLoginRequest(
      idToken: idToken,
      deviceId: deviceId,
      deviceName: deviceName,
      deviceTrustToken: deviceTrustToken ?? this.deviceTrustToken,
    );
  }

  Map<String, dynamic> toJson() {
    final normalizedTrustToken = deviceTrustToken?.trim();
    return {
      'idToken': idToken,
      'deviceId': deviceId,
      'deviceName': deviceName,
      if (normalizedTrustToken != null && normalizedTrustToken.isNotEmpty)
        'deviceTrustToken': normalizedTrustToken,
    };
  }

  factory GoogleLoginRequest.fromJson(Map<String, dynamic> json) {
    return GoogleLoginRequest(
      idToken: json['idToken'] as String? ?? '',
      deviceId: json['deviceId'] as String? ?? '',
      deviceName: json['deviceName'] as String? ?? '',
      deviceTrustToken: json['deviceTrustToken']?.toString(),
    );
  }
}
