import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/network_monitor.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/services/google_auth_service.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/core/widgets/remote_image.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/chat/services/support_chat_hub_service.dart';
import 'package:loyallig_flutter/features/chat/services/support_conversations_store.dart';
import 'package:loyallig_flutter/features/discounts/services/discounts_service.dart';
import 'package:loyallig_flutter/features/history/services/transaction_service.dart';
import 'package:loyallig_flutter/features/history/services/wallet_service.dart';
import 'package:loyallig_flutter/features/notifications/services/notifications_hub_service.dart';
import 'package:loyallig_flutter/features/notifications/services/notifications_store.dart';
import 'package:loyallig_flutter/features/partners/services/partners_service.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:loyallig_flutter/main.dart';

class ApiClient {
  ApiClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiEndpoints.baseUrl,
        connectTimeout: ApiEndpoints.connectTimeout,
        sendTimeout: ApiEndpoints.connectTimeout,
        receiveTimeout: ApiEndpoints.receiveTimeout,
        headers: {
          'Accept': 'application/json',
          ApiEndpoints.appTokenHeader: ApiEndpoints.appToken,
        },
      ),
    );

    // 1. Auth & Auto-Refresh Token Interceptor
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Gateway iki qat təhlükəsizlik başlığı (bütün sorğularda məcburidir)
          options.headers[ApiEndpoints.appTokenHeader] = ApiEndpoints.appToken;

          // Dil başlığı
          options.headers['Accept-Language'] =
              AppLocalizations.currentLanguageCode;

          // Əgər token hələ RAM-da yoxdursa, storage-dən oxuyuruq
          if (_accessToken == null || _accessToken!.isEmpty) {
            await _initTokensFromStorage();
          }

          // Əgər Access Token varsa, Authorization başlığına 'Bearer <token>' əlavə edirik
          if (_accessToken != null && _accessToken!.trim().isNotEmpty) {
            String token = _accessToken!.trim();
            if (token.startsWith('Bearer ')) {
              token = token.substring(7).trim();
            }
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onResponse: (response, handler) {
          NetworkMonitor.instance.reportOnline();
          return handler.next(response);
        },
        onError: (DioException error, handler) async {
          final statusCode = error.response?.statusCode;
          if (NetworkMonitor.isServerUnavailableStatus(statusCode) &&
              error.requestOptions.extra['skipOfflineOverlay'] != true) {
            NetworkMonitor.instance.reportOffline();
            return handler.next(error);
          }
          if (error.response != null) {
            NetworkMonitor.instance.reportOnline();
          } else if (NetworkMonitor.isNetworkError(error) &&
              error.requestOptions.extra['skipOfflineOverlay'] != true) {
            NetworkMonitor.instance.reportOffline();
            return handler.next(error);
          }

          // 401 Unauthorized: Access Token-in vaxtı bitdikdə və ya etibarsız olduqda
          if (error.response?.statusCode == 401) {
            if (kDebugMode) {
              debugPrint('🚨 [401 UNAUTHORIZED]: ${error.requestOptions.path}');
            }

            // Əgər sorğu artıq bir dəfə təkrar olunubsa və yenə 401 alıbsa, Login-ə yönləndiririk
            if (error.requestOptions.extra['retried'] == true) {
              _handleAuthFailure();
              return handler.next(error);
            }

            final path = error.requestOptions.path;
            final lowerPath = path.toLowerCase();
            final isProtectedAuthEndpoint =
                lowerPath.contains('/api/auth/sessions') ||
                lowerPath.contains('/api/auth/changepassword') ||
                lowerPath.contains('/api/auth/me');
            final isAuthEndpoint =
                !isProtectedAuthEndpoint &&
                (lowerPath.contains('/api/auth/') ||
                    path.contains(ApiEndpoints.refreshToken) ||
                    path.contains(ApiEndpoints.login) ||
                    path.contains(ApiEndpoints.loginVerifyTwoFactor) ||
                    path.contains(ApiEndpoints.appleLogin) ||
                    path.contains(ApiEndpoints.logout));

            // Əgər refresh token endpoint-i özü 401 alıbsa, dərhal Login-ə atırıq
            if (path.contains(ApiEndpoints.refreshToken) ||
                path.contains('/refreshToken')) {
              if (kDebugMode) {
                debugPrint('🚨 [REFRESH TOKEN İSTİFADƏ MÜDDƏTİ BİTİB (401)]');
              }
              _handleAuthFailure();
              return handler.next(error);
            }

            // Əgər auth endpoint deyilsə
            if (!isAuthEndpoint) {
              // Əgər əlimizdə heç Refresh Token yoxdursa, birbaşa Login-ə atırıq
              if (_refreshToken == null || _refreshToken!.trim().isEmpty) {
                if (kDebugMode) {
                  debugPrint(
                    '⚠️ [REFRESH TOKEN YOXDUR - LOGIN-Ə YÖNLƏNDİRİLİR]',
                  );
                }
                _handleAuthFailure();
                return handler.next(error);
              }

              if (kDebugMode) {
                debugPrint(
                  '🔄 [ACCESS TOKEN BİTİB (401) - REFRESH TOKEN İŞƏ DÜŞÜR]',
                );
              }

              final refreshed = await _refreshAccessToken();
              if (refreshed &&
                  _accessToken != null &&
                  _accessToken!.trim().isNotEmpty) {
                String token = _accessToken!.trim();
                if (token.startsWith('Bearer ')) {
                  token = token.substring(7).trim();
                }

                // Orijinal sorğunu yeni Access Token ilə təkrar göndəririk
                final options = error.requestOptions;
                options.headers[ApiEndpoints.appTokenHeader] =
                    ApiEndpoints.appToken;
                options.headers['Authorization'] = 'Bearer $token';
                options.extra['retried'] =
                    true; // Təkrar dövrənin qarşısını alırıq

                try {
                  final retryResponse = await _dio.fetch(options);
                  return handler.resolve(retryResponse);
                } catch (e) {
                  if (NetworkMonitor.isNetworkError(e)) {
                    NetworkMonitor.instance.reportOffline();
                  }
                  return handler.next(error);
                }
              } else if (_lastRefreshWasNetworkError) {
                NetworkMonitor.instance.reportOffline();
                return handler.next(error);
              } else {
                // Refresh token uğursuz olduqda dərhal Login-ə yönləndiririk
                _handleAuthFailure();
                return handler.next(error);
              }
            }
          }
          return handler.next(error);
        },
      ),
    );

    // Başlanğıcda yaddaşdan tokenləri oxuyuruq
    _initTokensFromStorage();
  }

  static final ApiClient instance = ApiClient._internal();
  late final Dio _dio;
  String? _accessToken;
  String? _refreshToken;
  int _sessionVersion = 0;
  bool _isRefreshing = false;
  bool _lastRefreshWasNetworkError = false;
  Completer<bool>? _refreshCompleter;
  static DateTime? _lastRedirectTime;

  Dio get dio => _dio;
  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;

  Map<String, String> get authHeaders {
    final headers = <String, String>{
      ApiEndpoints.appTokenHeader: ApiEndpoints.appToken,
    };
    if (_accessToken != null && _accessToken!.trim().isNotEmpty) {
      String token = _accessToken!.trim();
      if (token.startsWith('Bearer ')) {
        token = token.substring(7).trim();
      }
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<void> _initTokensFromStorage() async {
    final version = _sessionVersion;
    final accessToken = await TokenStorage.getAccessToken();
    final refreshToken = await TokenStorage.getRefreshToken();
    // A delayed startup read must not overwrite a login or restore a logout.
    if (version != _sessionVersion) return;
    _accessToken = accessToken;
    _refreshToken = refreshToken;
  }

  // Tokenləri həm yaddaşda (RAM), həm də yerli yaddaşda (Storage) saxlayır
  Future<void> setTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    _sessionVersion++;
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    await TokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: _refreshToken,
    );
  }

  void setAuthToken(String token) {
    unawaited(setTokens(accessToken: token, refreshToken: _refreshToken));
  }

  // Bütün tokenləri və istifadəçi keşlərini silmək (Çıxış zamanı)
  void clearAuthToken() {
    _sessionVersion++;
    _accessToken = null;
    _refreshToken = null;
    RemoteImage.clearCache();
    ProfileService.clearCache();
    WalletService.clearCache();
    PartnersService.clearCache();
    TransactionService.clearLookupsCache();
    DiscountsService.clearLookupsCache();
    unawaited(TokenStorage.clearTokens());
  }

  // İstifadəçini çıxarıb Login ekranına yönləndirmək
  static void redirectToLogin() {
    instance.clearAuthToken();
    unawaited(GoogleAuthService.signOut().catchError((_) {}));
    unawaited(SupportChatHubService.instance.stop());
    unawaited(NotificationsHubService.instance.stop());
    SupportConversationsStore.instance.clear();
    NotificationsStore.instance.clear();

    final now = DateTime.now();
    if (_lastRedirectTime != null &&
        now.difference(_lastRedirectTime!) < const Duration(seconds: 2)) {
      return;
    }
    _lastRedirectTime = now;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    });
  }

  void _handleAuthFailure() {
    redirectToLogin();
  }

  // 10 dəqiqəlik Access Token bitdikdə arxa planda yeni token almaq
  Future<bool> _refreshAccessToken() async {
    // Əgər paralel digər sorğu artıq refresh edirsə, onun cavabını gözləyirik
    if (_isRefreshing && _refreshCompleter != null) {
      return await _refreshCompleter!.future;
    }

    _isRefreshing = true;
    _lastRefreshWasNetworkError = false;
    _refreshCompleter = Completer<bool>();

    try {
      final deviceId = await DeviceHelper.getDeviceId();
      final deviceName = await DeviceHelper.getDeviceName();

      String cleanAccessToken = _accessToken?.trim() ?? '';
      if (cleanAccessToken.startsWith('Bearer ')) {
        cleanAccessToken = cleanAccessToken.substring(7).trim();
      }

      String cleanRefreshToken = _refreshToken?.trim() ?? '';
      if (cleanRefreshToken.startsWith('Bearer ')) {
        cleanRefreshToken = cleanRefreshToken.substring(7).trim();
      }

      // Sonsuz dövrə düşməsin deyə ayrı müstəqil Dio çağırışı edirik
      final refreshDio = Dio(
        BaseOptions(
          baseUrl: ApiEndpoints.baseUrl,
          connectTimeout: ApiEndpoints.connectTimeout,
          receiveTimeout: ApiEndpoints.receiveTimeout,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            ApiEndpoints.appTokenHeader: ApiEndpoints.appToken,
          },
        ),
      );

      final response = await refreshDio.post(
        ApiEndpoints.refreshToken,
        data: {
          'accessToken': cleanAccessToken,
          'refreshToken': cleanRefreshToken,
          'deviceId': deviceId,
          'deviceName': deviceName,
        },
      );

      if (response.statusCode == 200 && response.data is Map) {
        final result = response.data['result'];
        final newToken = result != null && result is Map
            ? (result['token'] ?? result['accessToken'] ?? result['jwtToken'])
                  ?.toString()
            : (response.data['token'] ??
                      response.data['accessToken'] ??
                      response.data['jwtToken'])
                  ?.toString();
        final newRefreshToken = result != null && result is Map
            ? result['refreshToken']?.toString()
            : response.data['refreshToken']?.toString();

        if (newToken != null && newToken.isNotEmpty) {
          await setTokens(
            accessToken: newToken,
            refreshToken: newRefreshToken ?? _refreshToken,
          );
          if (result != null &&
              result is Map &&
              result.containsKey('hasPinCode')) {
            final hasPin =
                result['hasPinCode'] == true ||
                result['hasPinCode']?.toString().toLowerCase() == 'true';
            TokenStorage.setHasPinCode(hasPin);
          } else if (response.data is Map &&
              response.data.containsKey('hasPinCode')) {
            final hasPin =
                response.data['hasPinCode'] == true ||
                response.data['hasPinCode']?.toString().toLowerCase() == 'true';
            TokenStorage.setHasPinCode(hasPin);
          }
          if (kDebugMode) {
            debugPrint('✅ [TOKEN UĞURLA YENİLƏNDİ!]');
          }
          Future<void>.microtask(() {
            if (!NotificationsHubService.instance.isConnected) {
              NotificationsHubService.instance.initAndConnect();
            }
          });
          _refreshCompleter?.complete(true);
          return true;
        }
      }

      _refreshCompleter?.complete(false);
      return false;
    } catch (e) {
      if (kDebugMode) {
        final detail = e is DioException
            ? (e.response?.statusCode?.toString() ?? e.type.name)
            : e.runtimeType.toString();
        debugPrint('❌ [REFRESH TOKEN XƏTASI]: $detail');
      }
      _lastRefreshWasNetworkError = NetworkMonitor.isNetworkError(e);
      _refreshCompleter?.complete(false);
      return false;
    } finally {
      _isRefreshing = false;
      _refreshCompleter = null;
    }
  }

  // GET sorğusu
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return await _dio.get<T>(
      path,
      queryParameters: queryParameters,
      options: options,
    );
  }

  // POST sorğusu
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return await _dio.post<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
    );
  }

  // PUT sorğusu
  Future<Response<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return await _dio.put<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
    );
  }

  // DELETE sorğusu
  Future<Response<T>> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return await _dio.delete<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
    );
  }
}
