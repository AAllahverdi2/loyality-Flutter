import 'package:loyallig_flutter/core/constants/api_endpoints.dart';

class UserProfile {
  final String? id;
  final String? email;
  final String? phoneNumber;
  final String? barcode;
  final bool isPremium;
  final bool isEmployee;
  final String? personalCode;
  final dynamic customerType;
  final String? customerTypeName;
  final String? authProvider;
  final DateTime? lastLoginAt;
  final String? firstName;
  final String? lastName;
  final String? fullName;
  final String? birthDate;
  final dynamic gender;
  final String? genderName;
  final String? avatarFileId;
  final String? avatarFileName;
  final bool hasPinCode;
  final bool isHideEmail;
  final bool isTwoFactorEnabled;

  const UserProfile({
    this.id,
    this.email,
    this.phoneNumber,
    this.barcode,
    this.isPremium = false,
    this.isEmployee = false,
    this.personalCode,
    this.customerType,
    this.customerTypeName,
    this.authProvider,
    this.lastLoginAt,
    this.firstName,
    this.lastName,
    this.fullName,
    this.birthDate,
    this.gender,
    this.genderName,
    this.avatarFileId,
    this.avatarFileName,
    this.hasPinCode = false,
    this.isHideEmail = false,
    this.isTwoFactorEnabled = false,
  });

  static bool _parseBool(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    final s = raw?.toString().trim().toLowerCase();
    return s == 'true' || s == '1';
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final customerType = json['customerType'] ?? json['CustomerType'];
    final customerTypeName =
        (json['customerTypeName'] ?? json['CustomerTypeName'])?.toString();
    final ctLower = customerType?.toString().trim().toLowerCase() ?? '';
    final ctNameLower = customerTypeName?.trim().toLowerCase() ?? '';

    final detectedEmployee = _parseBool(json['isEmployee']) ||
        _parseBool(json['IsEmployee']) ||
        _parseBool(json['is_employee']) ||
        ctLower == 'employee' ||
        ctLower == 'əməkdaş' ||
        ctLower == 'emekdas' ||
        ctNameLower.contains('employee') ||
        ctNameLower.contains('əməkdaş') ||
        ctNameLower.contains('emekdas') ||
        ctNameLower.contains('сотрудник');

    final detectedPremium = !detectedEmployee &&
        (_parseBool(json['isPremium']) ||
            _parseBool(json['IsPremium']) ||
            _parseBool(json['is_premium']) ||
            ctLower == 'premium' ||
            ctNameLower.contains('premium') ||
            ctNameLower.contains('премиум'));

    return UserProfile(
      id: json['id'] as String?,
      email: json['email'] as String?,
      phoneNumber: json['phoneNumber'] as String?,
      barcode: json['barcode'] as String?,
      isPremium: detectedPremium,
      isEmployee: detectedEmployee,
      personalCode: (json['personalCode'] ?? json['PersonalCode'])?.toString(),
      customerType: customerType,
      customerTypeName: customerTypeName,
      authProvider: json['authProvider']?.toString(),
      lastLoginAt: json['lastLoginAt'] != null
          ? DateTime.tryParse(json['lastLoginAt'].toString())
          : null,
      firstName: json['firstName'] as String?,
      lastName: json['lastName'] as String?,
      fullName: json['fullName'] as String?,
      birthDate: json['birthDate'] as String?,
      gender: json['gender'],
      genderName: json['genderName'] as String?,
      avatarFileId: json['avatarFileId'] as String?,
      avatarFileName: json['avatarFileName'] as String?,
      hasPinCode: json['hasPinCode'] == true ||
          json['hasPinCode']?.toString().toLowerCase() == 'true',
      isHideEmail: json['isHideEmail'] == true ||
          json['isHideEmail']?.toString().toLowerCase() == 'true',
      isTwoFactorEnabled: json['isTwoFactorEnabled'] == true ||
          json['isTwoFactorEnabled']?.toString().toLowerCase() == 'true',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'phoneNumber': phoneNumber,
      'barcode': barcode,
      'isPremium': isPremium,
      'isEmployee': isEmployee,
      'personalCode': personalCode,
      'customerType': customerType,
      'customerTypeName': customerTypeName,
      'authProvider': authProvider,
      'lastLoginAt': lastLoginAt?.toIso8601String(),
      'firstName': firstName,
      'lastName': lastName,
      'fullName': fullName,
      'birthDate': birthDate,
      'gender': gender,
      'genderName': genderName,
      'avatarFileId': avatarFileId,
      'avatarFileName': avatarFileName,
      'hasPinCode': hasPinCode,
      'isHideEmail': isHideEmail,
      'isTwoFactorEnabled': isTwoFactorEnabled,
    };
  }

  UserProfile copyWith({
    bool? isPremium,
    bool? isEmployee,
    String? personalCode,
    dynamic customerType,
    String? customerTypeName,
    bool? isTwoFactorEnabled,
  }) {
    return UserProfile(
      id: id,
      email: email,
      phoneNumber: phoneNumber,
      barcode: barcode,
      isPremium: isPremium ?? this.isPremium,
      isEmployee: isEmployee ?? this.isEmployee,
      personalCode: personalCode ?? this.personalCode,
      customerType: customerType ?? this.customerType,
      customerTypeName: customerTypeName ?? this.customerTypeName,
      authProvider: authProvider,
      lastLoginAt: lastLoginAt,
      firstName: firstName,
      lastName: lastName,
      fullName: fullName,
      birthDate: birthDate,
      gender: gender,
      genderName: genderName,
      avatarFileId: avatarFileId,
      avatarFileName: avatarFileName,
      hasPinCode: hasPinCode,
      isHideEmail: isHideEmail,
      isTwoFactorEnabled: isTwoFactorEnabled ?? this.isTwoFactorEnabled,
    );
  }

  /// Sosial provayderlə (Google/Apple) daxil olub-olmadığını bildirir.
  bool get isSocialAuth {
    final provider = authProvider?.trim().toLowerCase();
    return provider == 'google' || provider == 'apple';
  }

  bool get canChangePassword => !isSocialAuth;

  bool get canChangeEmail => true;

  /// E-poçt gizlədilibsə (`isHideEmail == true`) null qaytarır.
  String? get visibleEmail => isHideEmail ? null : email;

  String get displayName {
    if (fullName != null && fullName!.trim().isNotEmpty) {
      return fullName!.trim();
    }
    final combined = '${firstName ?? ''} ${lastName ?? ''}'.trim();
    if (combined.isNotEmpty) return combined;
    if (!isHideEmail && email != null && email!.isNotEmpty) return email!;
    return 'İstifadəçi';
  }

  /// Profil şəklinin URL ünvanı (/api/File/download/{avatarFileId} və ya birbaşa URL)
  String? get avatarUrl {
    if (avatarFileName != null &&
        avatarFileName!.trim().isNotEmpty &&
        (avatarFileName!.startsWith('http://') ||
            avatarFileName!.startsWith('https://'))) {
      return avatarFileName!.trim();
    }
    if (avatarFileId != null && avatarFileId!.trim().isNotEmpty) {
      return '${ApiEndpoints.baseUrl}${ApiEndpoints.fileDownload(avatarFileId!.trim())}';
    }
    return null;
  }
}
