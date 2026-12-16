import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/services/apple_auth_service.dart';
import 'package:loyallig_flutter/core/services/google_auth_service.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/widgets/remote_image.dart';
import 'package:loyallig_flutter/features/auth/models/apple_login_request.dart';
import 'package:loyallig_flutter/features/auth/models/auth_session.dart';
import 'package:loyallig_flutter/features/auth/models/change_password_request.dart';
import 'package:loyallig_flutter/features/auth/models/forgot_password_request.dart';
import 'package:loyallig_flutter/features/auth/models/google_login_request.dart';
import 'package:loyallig_flutter/features/auth/models/login_initiate_response.dart';
import 'package:loyallig_flutter/features/auth/models/login_request.dart';
import 'package:loyallig_flutter/features/auth/models/logout_request.dart';
import 'package:loyallig_flutter/features/auth/models/refresh_token_request.dart';
import 'package:loyallig_flutter/features/auth/models/register_request.dart';
import 'package:loyallig_flutter/features/auth/models/reset_password_request.dart';
import 'package:loyallig_flutter/features/auth/models/send_register_code_request.dart';
import 'package:loyallig_flutter/features/auth/models/verify_reset_code_request.dart';
import 'package:loyallig_flutter/features/chat/services/support_chat_hub_service.dart';
import 'package:loyallig_flutter/features/chat/services/support_conversations_store.dart';
import 'package:loyallig_flutter/features/discounts/services/discounts_service.dart';
import 'package:loyallig_flutter/features/history/services/transaction_service.dart';
import 'package:loyallig_flutter/features/history/services/wallet_service.dart';
import 'package:loyallig_flutter/features/notifications/services/notifications_hub_service.dart';
import 'package:loyallig_flutter/features/notifications/services/notifications_store.dart';
import 'package:loyallig_flutter/features/notifications/services/push_notification_service.dart';
import 'package:loyallig_flutter/features/partners/services/partners_service.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

class AuthService {
  AuthService({Future<String?> Function()? googleIdTokenProvider})
    : _googleIdTokenProvider =
          googleIdTokenProvider ?? GoogleAuthService.signInAndGetIdToken;

  final ApiClient _client = ApiClient.instance;
  final Future<String?> Function() _googleIdTokenProvider;

  /// İstifadəçi dəyişdikdə və ya çıxış etdikdə bütün RAM və lokal istifadəçi keşlərini təmizləyir
  Future<void> _resetUserCaches() async {
    RemoteImage.clearCache();
    ProfileService.clearCache();
    WalletService.clearCache();
    PartnersService.clearCache();
    TransactionService.clearLookupsCache();
    DiscountsService.clearLookupsCache();
    SupportConversationsStore.instance.clear();
    NotificationsStore.instance.clear();
    await TokenStorage.clearCachedUserProfileData();
  }

  Future<void> _saveSession(AuthSession session) async {
    await _client.setTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    await TokenStorage.setHasPinCode(session.hasPinCode);
    if (session.deviceTrustToken != null &&
        session.deviceTrustToken!.trim().isNotEmpty) {
      await TokenStorage.saveDeviceTrustToken(session.deviceTrustToken!);
    }
    if (kDebugMode) {
      debugPrint(
        '🔐 [AUTH SESSION READY]: hasPinCode=${session.hasPinCode}, hasTrustToken=${session.deviceTrustToken != null}',
      );
    }
  }

  Future<String?> _resolveDeviceTrustToken(String? explicitToken) async {
    final trimmed = explicitToken?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return trimmed;
    }
    return TokenStorage.getDeviceTrustToken();
  }

  void _throwIfResponseFailed(dynamic responseData, String fallbackError) {
    if (responseData is Map && responseData['isSuccess'] == false) {
      final errors = responseData['errors'];
      String? listError;
      if (errors is List && errors.isNotEmpty) {
        final first = errors.first?.toString().trim();
        if (first != null && first.isNotEmpty) listError = first;
      }
      final rawMessage =
          (responseData['errorMessage'] ?? responseData['message'])
              ?.toString()
              .trim();
      final message = (rawMessage != null && rawMessage.isNotEmpty)
          ? rawMessage
          : (listError ?? fallbackError);
      throw Exception(message);
    }
  }

  Future<AuthSession> _applyAuthSessionResponse(
    Response response, {
    required String fallbackError,
  }) async {
    _throwIfResponseFailed(response.data, fallbackError);
    final session = AuthSession.fromJson(response.data);

    // 2FA təsdiqi tələb olunduqda tam sessiya hələ açılmır
    if (session.requiresTwoFactor) {
      if (kDebugMode) {
        debugPrint('🛡️ [AUTH 2FA REQUIRED]: twoFactorToken received');
      }
      return session;
    }

    await SupportChatHubService.instance.stop();
    await NotificationsHubService.instance.stop();
    await _resetUserCaches();
    await _saveSession(session);
    unawaited(ProfileService().getMyBarcode(forceRefresh: true).catchError((_) => null));
    unawaited(SupportConversationsStore.instance.initGlobalSession());
    unawaited(NotificationsStore.instance.initGlobalSession());
    unawaited(
      PushNotificationService.instance.syncSessionPushSettings(
        enabled: NotificationsStore.instance.isNotificationsEnabled,
        force: true,
      ),
    );
    return session;
  }

  // Giriş başlanğıcı: E-poçt yoxlanışı və provider-ə uyğun axının təyini
  Future<LoginInitiateResult> initiateLogin(String email) async {
    try {
      final response = await _client.post(
        ApiEndpoints.loginInitiate,
        data: {'email': email.trim()},
      );
      _throwIfResponseFailed(response.data, 'Giriş yoxlanışı uğursuz oldu.');
      final data = response.data;
      if (data is Map) {
        final result = data['result'] ?? data['data'] ?? data;
        if (result is Map) {
          return LoginInitiateResult.fromJson(
            Map<String, dynamic>.from(result),
          );
        }
      }
      throw Exception('Giriş yoxlanışı uğursuz oldu.');
    } catch (e) {
      rethrow;
    }
  }

  // Giriş (Login) - LoginRequest modeli ilə
  Future<AuthSession> login(LoginRequest request) async {
    try {
      final trustToken = await _resolveDeviceTrustToken(
        request.deviceTrustToken,
      );
      final effectiveRequest = (trustToken != null && trustToken.isNotEmpty)
          ? request.copyWith(deviceTrustToken: trustToken)
          : request;

      final response = await _client.post(
        ApiEndpoints.login,
        data: effectiveRequest.toJson(),
      );
      return await _applyAuthSessionResponse(
        response,
        fallbackError: 'Giriş uğursuz oldu.',
      );
    } catch (e) {
      rethrow;
    }
  }

  // 2FA Giriş Təsdiqi (/api/auth/login/verify-2fa)
  Future<AuthSession> verifyTwoFactorLogin({
    required String twoFactorToken,
    required String code,
    required bool trustThisDevice,
    String? deviceId,
    String? deviceName,
  }) async {
    try {
      var resolvedDeviceId = deviceId?.trim() ?? '';
      var resolvedDeviceName = deviceName?.trim() ?? '';

      if (resolvedDeviceId.isEmpty) {
        resolvedDeviceId = await DeviceHelper.getDeviceId();
      }
      if (resolvedDeviceName.isEmpty) {
        resolvedDeviceName = await DeviceHelper.getDeviceName();
      }

      final payload = <String, dynamic>{
        'twoFactorToken': twoFactorToken.trim(),
        'code': code.trim(),
        'trustThisDevice': trustThisDevice,
        if (resolvedDeviceId.isNotEmpty) 'deviceId': resolvedDeviceId,
        if (resolvedDeviceName.isNotEmpty) 'deviceName': resolvedDeviceName,
      };

      final response = await _client.post(
        ApiEndpoints.loginVerifyTwoFactor,
        data: payload,
      );
      return await _applyAuthSessionResponse(
        response,
        fallbackError: 'İkili təhlükəsizlik kodu təsdiqlənmədi.',
      );
    } catch (e) {
      rethrow;
    }
  }

  // Giriş üçün köməkçi rahat metod (şifrə və ya OTP kodu ilə)
  Future<AuthSession> loginWithFields({
    required String email,
    String? password,
    String? otpCode,
    required String deviceId,
    required String deviceName,
  }) async {
    return login(
      LoginRequest(
        email: email,
        password: password,
        otpCode: otpCode,
        deviceId: deviceId,
        deviceName: deviceName,
      ),
    );
  }

  // Google ilə Giriş API Sorğusu (/api/Auth/google-login)
  Future<AuthSession> loginWithGoogle(GoogleLoginRequest request) async {
    try {
      final trustToken = await _resolveDeviceTrustToken(
        request.deviceTrustToken,
      );
      final effectiveRequest = (trustToken != null && trustToken.isNotEmpty)
          ? request.copyWith(deviceTrustToken: trustToken)
          : request;

      if (kDebugMode) {
        debugPrint(
          '🌐 [GOOGLE LOGIN] POST ${ApiEndpoints.baseUrl}${ApiEndpoints.googleLogin}',
        );
      }
      final response = await _client.post(
        ApiEndpoints.googleLogin,
        data: effectiveRequest.toJson(),
      );
      if (kDebugMode) {
        debugPrint(
          '✅ [GOOGLE LOGIN] status=${response.statusCode} uri=${response.requestOptions.uri}',
        );
      }
      return await _applyAuthSessionResponse(
        response,
        fallbackError: 'Google ilə giriş uğursuz oldu.',
      );
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '❌ [GOOGLE LOGIN API XƏTASI]: type=${e.type.name} status=${e.response?.statusCode} uri=${e.requestOptions.uri} msg=${e.message} err=${e.error} body=${e.response?.data}',
        );
      }
      rethrow;
    } catch (e) {
      rethrow;
    }
  }

  // Google Giriş Bütöv Flow (Hesab seçimi -> idToken -> Cihaz məlumatları -> Backend API)
  Future<AuthSession?> signInWithGoogle() async {
    // 1. Google hesab seçicisi açılır və idToken əldə edilir
    final idToken = await _googleIdTokenProvider().timeout(
      const Duration(minutes: 2),
    );
    if (idToken == null) {
      return null; // İstifadəçi pəncərəni bağladı
    }

    // 2. Mövcud real cihaz məlumatları
    final deviceId = await DeviceHelper.getDeviceId().timeout(
      const Duration(seconds: 5),
      onTimeout: () => 'unknown_device_id',
    );
    final deviceName = await DeviceHelper.getDeviceName().timeout(
      const Duration(seconds: 5),
      onTimeout: () => 'Flutter Device',
    );

    // 3. Backend-ə göndərilir və tokenlər avtomatik yaddaşa yazılır
    return await loginWithGoogle(
      GoogleLoginRequest(
        idToken: idToken,
        deviceId: deviceId,
        deviceName: deviceName,
      ),
    );
  }

  // Apple ilə Giriş API Sorğusu (/api/auth/apple-login)
  Future<AuthSession> loginWithApple(AppleLoginRequest request) async {
    try {
      final trustToken = await _resolveDeviceTrustToken(
        request.deviceTrustToken,
      );
      final effectiveRequest = (trustToken != null && trustToken.isNotEmpty)
          ? request.copyWith(deviceTrustToken: trustToken)
          : request;

      final response = await _client.post(
        ApiEndpoints.appleLogin,
        data: effectiveRequest.toJson(),
      );
      return await _applyAuthSessionResponse(
        response,
        fallbackError: 'Apple ilə giriş uğursuz oldu.',
      );
    } catch (e) {
      rethrow;
    }
  }

  // Apple Giriş Bütöv Flow (Apple Credential -> Cihaz məlumatları -> Backend API)
  Future<AuthSession?> signInWithApple() async {
    final credential = await AppleAuthService.signInAndGetCredential();
    if (credential == null) {
      return null; // İstifadəçi pəncərəni bağladı
    }

    final deviceId = await DeviceHelper.getDeviceId();
    final deviceName = await DeviceHelper.getDeviceName();

    return await loginWithApple(
      AppleLoginRequest(
        identityToken: credential.identityToken,
        firstName: credential.firstName,
        lastName: credential.lastName,
        deviceId: deviceId,
        deviceName: deviceName,
        isHideEmail: credential.isHideEmail,
      ),
    );
  }

  // Qeydiyyat Kodu Göndərmək (Step 1: /api/Auth/sendRegisterCode)
  Future<Response> sendRegisterCode(SendRegisterCodeRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.sendRegisterCode,
        data: request.toJson(),
      );
      return response;
    } catch (e) {
      rethrow;
    }
  }

  // sendRegisterCode üçün köməkçi rahat metod
  Future<Response> sendRegisterCodeWithFields({
    required String email,
    required String password,
    required String confirmPassword,
    required String firstName,
    required String lastName,
  }) async {
    return sendRegisterCode(
      SendRegisterCodeRequest(
        email: email,
        password: password,
        confirmPassword: confirmPassword,
        firstName: firstName,
        lastName: lastName,
      ),
    );
  }

  // Qeydiyyatı tamamlamaq və kodu təsdiqləmək (Step 2: /api/Auth/register)
  Future<AuthSession> register(RegisterRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.register,
        data: request.toJson(),
      );
      return await _applyAuthSessionResponse(
        response,
        fallbackError: 'Qeydiyyat uğursuz oldu.',
      );
    } catch (e) {
      rethrow;
    }
  }

  // Refresh Token Xidməti (/api/Auth/refreshToken)
  Future<Response> refreshToken(RefreshTokenRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.refreshToken,
        data: request.toJson(),
      );

      _throwIfResponseFailed(response.data, 'Sessiya yenilənə bilmədi.');
      await _saveSession(AuthSession.fromJson(response.data));
      return response;
    } catch (e) {
      rethrow;
    }
  }

  // Şifrəni unutdum (Step 1: /api/Auth/forgotPassword)
  Future<Response> forgotPassword(ForgotPasswordRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.forgotPassword,
        data: request.toJson(),
      );
      return response;
    } catch (e) {
      rethrow;
    }
  }

  // Şifrə sıfırlama kodunu təsdiqləmək (Step 2: /api/Auth/verifyResetCode)
  Future<Response> verifyResetCode(VerifyResetCodeRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.verifyResetCode,
        data: request.toJson(),
      );
      return response;
    } catch (e) {
      rethrow;
    }
  }

  // Yeni şifrəni təyin etmək (Step 3: /api/Auth/resetPassword)
  Future<Response> resetPassword(ResetPasswordRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.resetPassword,
        data: request.toJson(),
      );
      return response;
    } catch (e) {
      rethrow;
    }
  }

  // Cari şifrəni dəyişmək (/api/Auth/changePassword)
  Future<Response> changePassword(ChangePasswordRequest request) async {
    try {
      final response = await _client.post(
        ApiEndpoints.changePassword,
        data: request.toJson(),
      );
      return response;
    } catch (e) {
      rethrow;
    }
  }

  /// Sessiya bitdikdə və ya hesab silindikdə bütün lokal token, keş və hub bağlantılarını təmizləyir
  Future<void> clearLocalSession({bool unregisterPushToken = false}) async {
    if (unregisterPushToken) {
      await PushNotificationService.instance.unregisterDeviceToken();
    }
    await SupportChatHubService.instance.stop();
    await NotificationsHubService.instance.stop();
    await _resetUserCaches();
    await GoogleAuthService.signOut();
    _client.clearAuthToken();
    await TokenStorage.clearTokens();
  }

  // Çıxış (Logout - /api/Auth/logout)
  Future<void> logout() async {
    try {
      final refreshToken =
          _client.refreshToken ?? await TokenStorage.getRefreshToken() ?? '';

      await _client.post(
        ApiEndpoints.logout,
        data: LogoutRequest(refreshToken: refreshToken).toJson(),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [LOGOUT API XƏTASI]: ${e.runtimeType}');
      }
    } finally {
      await clearLocalSession(unregisterPushToken: true);
    }
  }
}
