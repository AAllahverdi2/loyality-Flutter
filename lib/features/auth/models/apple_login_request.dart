class AppleLoginRequest {
  final String identityToken;
  final String? firstName;
  final String? lastName;
  final String deviceId;
  final String deviceName;
  final bool isHideEmail;
  final String? deviceTrustToken;

  AppleLoginRequest({
    required this.identityToken,
    this.firstName,
    this.lastName,
    required this.deviceId,
    required this.deviceName,
    this.isHideEmail = false,
    this.deviceTrustToken,
  });

  AppleLoginRequest copyWith({String? deviceTrustToken}) {
    return AppleLoginRequest(
      identityToken: identityToken,
      firstName: firstName,
      lastName: lastName,
      deviceId: deviceId,
      deviceName: deviceName,
      isHideEmail: isHideEmail,
      deviceTrustToken: deviceTrustToken ?? this.deviceTrustToken,
    );
  }

  Map<String, dynamic> toJson() {
    final normalizedTrustToken = deviceTrustToken?.trim();
    return {
      'identityToken': identityToken,
      'firstName': firstName,
      'lastName': lastName,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'isHideEmail': isHideEmail,
      if (normalizedTrustToken != null && normalizedTrustToken.isNotEmpty)
        'deviceTrustToken': normalizedTrustToken,
    };
  }
}
