import 'package:dio/dio.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/features/profile/models/two_factor_models.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

class SecuritySettingsService {
  final ApiClient _client = ApiClient.instance;

  dynamic _unwrapResult(Response response) {
    final data = response.data;
    if (data is Map) {
      if (data['isSuccess'] == false) {
        final errMsg = data['errorMessage']?.toString().trim() ??
            data['message']?.toString().trim();
        throw Exception(
          (errMsg != null && errMsg.isNotEmpty) ? errMsg : tr('common_error'),
        );
      }
      if (data.containsKey('result')) return data['result'];
      if (data.containsKey('data')) return data['data'];
    }
    return data;
  }

  /// GET /api/users/twoFactor/status
  Future<TwoFactorStatus> getTwoFactorStatus() async {
    final response = await _client.get(ApiEndpoints.twoFactorStatus);
    final result = _unwrapResult(response);
    if (result is Map) {
      final status = TwoFactorStatus.fromJson(
        Map<String, dynamic>.from(result),
      );
      if (ProfileService.cachedProfile != null) {
        ProfileService.cachedProfile = ProfileService.cachedProfile!.copyWith(
          isTwoFactorEnabled: status.isEnabled,
        );
      }
      return status;
    }
    throw Exception(tr('common_error'));
  }

  /// POST /api/users/twoFactor/setup
  Future<TwoFactorSetupData> setupTwoFactor() async {
    final response = await _client.post(ApiEndpoints.twoFactorSetup);
    final result = _unwrapResult(response);
    if (result is Map) {
      return TwoFactorSetupData.fromJson(Map<String, dynamic>.from(result));
    }
    throw Exception(tr('common_error'));
  }

  /// POST /api/users/twoFactor/enable
  Future<TwoFactorEnableResult> enableTwoFactor({
    required String code,
    bool trustThisDevice = false,
    String? deviceId,
    String? deviceName,
  }) async {
    var resolvedDeviceId = deviceId?.trim() ?? '';
    var resolvedDeviceName = deviceName?.trim() ?? '';

    if (resolvedDeviceId.isEmpty) {
      resolvedDeviceId = await DeviceHelper.getDeviceId();
    }
    if (resolvedDeviceName.isEmpty) {
      resolvedDeviceName = await DeviceHelper.getDeviceName();
    }

    final payload = <String, dynamic>{
      'code': code.trim(),
      'trustThisDevice': trustThisDevice,
      if (resolvedDeviceId.isNotEmpty) 'deviceId': resolvedDeviceId,
      if (resolvedDeviceName.isNotEmpty) 'deviceName': resolvedDeviceName,
    };

    final response = await _client.post(
      ApiEndpoints.twoFactorEnable,
      data: payload,
    );
    final result = _unwrapResult(response);
    final enableResult = result is Map
        ? TwoFactorEnableResult.fromJson(Map<String, dynamic>.from(result))
        : const TwoFactorEnableResult(isEnabled: true);

    if (enableResult.deviceTrustToken != null &&
        enableResult.deviceTrustToken!.isNotEmpty) {
      await TokenStorage.saveDeviceTrustToken(enableResult.deviceTrustToken!);
    }

    if (ProfileService.cachedProfile != null) {
      ProfileService.cachedProfile = ProfileService.cachedProfile!.copyWith(
        isTwoFactorEnabled: enableResult.isEnabled,
      );
    }

    return enableResult;
  }

  /// POST /api/users/twoFactor/disable
  /// Bütün trusted cihazlar da ləğv olur -> lokal deviceTrustToken silinir.
  Future<void> disableTwoFactor({required String code}) async {
    final response = await _client.post(
      ApiEndpoints.twoFactorDisable,
      data: {'code': code.trim()},
    );
    _unwrapResult(response);

    await TokenStorage.clearDeviceTrustToken();

    if (ProfileService.cachedProfile != null) {
      ProfileService.cachedProfile = ProfileService.cachedProfile!.copyWith(
        isTwoFactorEnabled: false,
      );
    }
  }

  /// GET /api/users/trustedDevices?deviceId={cariDeviceId}
  Future<List<TrustedDeviceItem>> getTrustedDevices({String? deviceId}) async {
    final resolvedDeviceId =
        (deviceId != null && deviceId.trim().isNotEmpty)
            ? deviceId.trim()
            : await DeviceHelper.getDeviceId();

    final response = await _client.get(
      ApiEndpoints.trustedDevices,
      queryParameters: {
        if (resolvedDeviceId.isNotEmpty) 'deviceId': resolvedDeviceId,
      },
    );
    final result = _unwrapResult(response);

    List<dynamic> rawList = const [];
    if (result is List) {
      rawList = result;
    } else if (result is Map) {
      final nested = result['items'] ?? result['devices'] ?? result['data'];
      if (nested is List) {
        rawList = nested;
      }
    }

    final devices = rawList
        .whereType<Map>()
        .map(
          (entry) => TrustedDeviceItem.fromJson(
            Map<String, dynamic>.from(entry),
            currentDeviceId: resolvedDeviceId,
          ),
        )
        .toList();

    // Cari cihazı həmişə siyahının başında göstəririk
    devices.sort((a, b) {
      if (a.isCurrent && !b.isCurrent) return -1;
      if (!a.isCurrent && b.isCurrent) return 1;
      final aTime = a.lastUsedAt ?? a.trustedAt;
      final bTime = b.lastUsedAt ?? b.trustedAt;
      if (aTime != null && bTime != null) return bTime.compareTo(aTime);
      return 0;
    });

    return devices;
  }

  /// POST /api/users/trustedDevices/{id}/revoke
  Future<void> revokeTrustedDevice({
    required String id,
    bool isCurrent = false,
  }) async {
    final response = await _client.post(ApiEndpoints.revokeTrustedDevice(id));
    _unwrapResult(response);
    if (isCurrent) {
      await TokenStorage.clearDeviceTrustToken();
    }
  }

  /// POST /api/users/trustedDevices/revokeAll
  Future<void> revokeAllTrustedDevices() async {
    final response = await _client.post(ApiEndpoints.revokeAllTrustedDevices);
    _unwrapResult(response);
    await TokenStorage.clearDeviceTrustToken();
  }

  /// GET /api/auth/sessions?status=&isActive=&deviceId=&excludeCurrent=false
  Future<AuthSessionsResponse> getAuthSessions({
    String? status,
    bool? isActive,
    String? deviceId,
    bool excludeCurrent = false,
  }) async {
    final resolvedDeviceId =
        (deviceId != null && deviceId.trim().isNotEmpty)
            ? deviceId.trim()
            : await DeviceHelper.getDeviceId();

    final queryParams = <String, dynamic>{
      'excludeCurrent': excludeCurrent,
      if (resolvedDeviceId.isNotEmpty) 'deviceId': resolvedDeviceId,
      if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
      'isActive': ?isActive,
    };

    final response = await _client.get(
      ApiEndpoints.authSessions,
      queryParameters: queryParams,
    );
    final result = _unwrapResult(response);
    if (result is Map) {
      return AuthSessionsResponse.fromJson(
        Map<String, dynamic>.from(result),
        currentDeviceId: resolvedDeviceId,
      );
    }
    throw Exception(tr('common_error'));
  }

  /// POST /api/auth/sessions/{id}/revoke
  Future<void> revokeAuthSession(String id) async {
    final response = await _client.post(ApiEndpoints.revokeAuthSession(id));
    _unwrapResult(response);
  }

  /// POST /api/auth/sessions/revokeAll
  /// Bütün cihazlardakı sessiyaları dərhal bağlayır (push tokenlər də deaktiv edilir).
  Future<void> revokeAllAuthSessions() async {
    final response = await _client.post(ApiEndpoints.revokeAllAuthSessions);
    _unwrapResult(response);
  }
}
