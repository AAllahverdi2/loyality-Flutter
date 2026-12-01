import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/features/auth/login_otp_screen.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/models/login_initiate_response.dart';
import 'package:loyallig_flutter/features/auth/models/login_request.dart';
import 'package:loyallig_flutter/features/auth/widgets/primary_button.dart';
import 'package:loyallig_flutter/features/profile/pin_code_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CapturedAuthRequest {
  _CapturedAuthRequest(this.method, this.path, this.data);

  final String method;
  final String path;
  final dynamic data;
}

class _FakeAuthAdapter implements HttpClientAdapter {
  final List<_CapturedAuthRequest> requests = [];
  String? nextInitiateError;
  String? nextLoginError;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(_CapturedAuthRequest(options.method, options.path, options.data));

    if (options.path == ApiEndpoints.loginInitiate && options.method == 'POST') {
      if (nextInitiateError != null) {
        final msg = nextInitiateError!;
        nextInitiateError = null;
        return _jsonResponse(400, {
          'version': 'v1.0',
          'isSuccess': false,
          'errorCode': 'auth_blocked',
          'errorMessage': msg,
        });
      }

      final email =
          (options.data is Map ? options.data['email']?.toString() : null) ?? '';
      if (email.contains('google')) {
        return _jsonResponse(200, {
          'version': 'v1.0',
          'isSuccess': true,
          'errorCode': '',
          'errorMessage': '',
          'result': {
            'authProvider': 'Google',
            'requiresOtp': true,
            'requiresPassword': false,
          },
        });
      }

      return _jsonResponse(200, {
        'version': 'v1.0',
        'isSuccess': true,
        'errorCode': '',
        'errorMessage': '',
        'result': {
          'authProvider': 'Local',
          'requiresOtp': false,
          'requiresPassword': true,
        },
      });
    }

    if (options.path == ApiEndpoints.login && options.method == 'POST') {
      if (nextLoginError != null) {
        final msg = nextLoginError!;
        nextLoginError = null;
        return _jsonResponse(400, {
          'version': 'v1.0',
          'isSuccess': false,
          'errorCode': 'invalid_login',
          'errorMessage': msg,
        });
      }

      return _jsonResponse(200, {
        'version': 'v1.0',
        'isSuccess': true,
        'errorCode': '',
        'errorMessage': '',
        'result': {
          'token': 'jwt-access-token',
          'refreshToken': 'jwt-refresh-token',
          'hasPinCode': false,
        },
      });
    }

    return _jsonResponse(200, {
      'version': 'v1.0',
      'isSuccess': true,
      'result': null,
    });
  }

  ResponseBody _jsonResponse(int statusCode, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  late _FakeAuthAdapter adapter;
  late Map<String, String> secureStore;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language_code': 'az'});

    secureStore = {};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = call.arguments as Map<dynamic, dynamic>?;
        final key = args?['key'] as String?;
        switch (call.method) {
          case 'read':
            return key != null ? secureStore[key] : null;
          case 'write':
            if (key != null && args?['value'] != null) {
              secureStore[key] = args!['value'] as String;
            }
            return null;
          case 'delete':
            if (key != null) secureStore.remove(key);
            return null;
          case 'deleteAll':
            secureStore.clear();
            return null;
          case 'readAll':
            return Map<String, String>.from(secureStore);
          default:
            return null;
        }
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel(
        'com.example.loyallig_flutter/notification_permissions',
      ),
      (call) async => {'status': 'granted'},
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/device_info'),
      (call) async => throw MissingPluginException(),
    );

    await AppLocalizations.init();
    adapter = _FakeAuthAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int maxSteps = 40,
  }) async {
    for (int i = 0; i < maxSteps; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  test('LoginRequest serializes only password or only otpCode and LoginInitiateResult parses flags',
      () {
    final passwordReq = LoginRequest(
      email: 'local@azera.az',
      password: 'Password123',
      deviceId: 'dev-1',
      deviceName: 'Pixel',
    ).toJson();
    expect(passwordReq['password'], 'Password123');
    expect(passwordReq.containsKey('otpCode'), isFalse);

    final otpReq = LoginRequest(
      email: 'google@gmail.com',
      otpCode: '123456',
      deviceId: 'dev-1',
      deviceName: 'Pixel',
    ).toJson();
    expect(otpReq['otpCode'], '123456');
    expect(otpReq.containsKey('password'), isFalse);

    final initiateGoogle = LoginInitiateResult.fromJson({
      'authProvider': 'Google',
      'requiresOtp': true,
      'requiresPassword': false,
    });
    expect(initiateGoogle.authProvider, 'Google');
    expect(initiateGoogle.requiresOtp, isTrue);
    expect(initiateGoogle.requiresPassword, isFalse);
  });

  testWidgets('LoginScreen initiates first, animates from Email to Password hiding Email, supports going back, and logs in',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    expect(find.text(tr('auth_continue_button')), findsOneWidget);
    expect(find.text(tr('auth_email_label')), findsOneWidget);
    expect(find.text(tr('auth_password_label')), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'local@azera.az');
    await tester.tap(find.text(tr('auth_continue_button')));
    await pumpUntilFound(tester, find.text(tr('auth_password_label')));
    await tester.pumpAndSettle();

    expect(adapter.requests.length, 1);
    expect(adapter.requests.first.path, ApiEndpoints.loginInitiate);
    expect(adapter.requests.first.data, {'email': 'local@azera.az'});
    expect(find.text(tr('auth_password_label')), findsOneWidget);
    expect(find.text(tr('auth_email_label')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    final loginBtnFinder = find.descendant(
      of: find.byType(PrimaryButton),
      matching: find.text(tr('auth_login_button')),
    );
    expect(loginBtnFinder, findsOneWidget);

    // Geri qayıtdıqda e-poçt mərhələsi bərpa olunmalı və əvvəlki e-poçt qalmalıdır
    await tester.tap(find.byKey(const ValueKey('login_back_to_email')));
    await tester.pumpAndSettle();
    expect(find.text(tr('auth_continue_button')), findsOneWidget);
    expect(find.text(tr('auth_email_label')), findsOneWidget);
    expect(find.text(tr('auth_password_label')), findsNothing);
    expect(find.text('local@azera.az'), findsOneWidget);

    // Yeni e-poçt ilə yenidən initiate -> şifrə ilə giriş
    await tester.enterText(find.byType(TextField).first, 'other@azera.az');
    await tester.tap(find.text(tr('auth_continue_button')));
    await pumpUntilFound(tester, find.text(tr('auth_password_label')));
    await tester.pumpAndSettle();
    expect(find.text(tr('auth_password_label')), findsOneWidget);
    expect(find.text(tr('auth_email_label')), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'Pass1234');
    await tester.tap(loginBtnFinder);
    await pumpUntilFound(tester, find.byType(PinCodeSettingsScreen));

    final loginReq =
        adapter.requests.lastWhere((r) => r.path == ApiEndpoints.login);
    expect(loginReq.data['email'], 'other@azera.az');
    expect(loginReq.data['password'], 'Pass1234');
    expect((loginReq.data as Map).containsKey('otpCode'), isFalse);
    expect(find.byType(PinCodeSettingsScreen), findsOneWidget);
  });

  testWidgets('LoginScreen opens LoginOtpScreen for Google user, handles wrong OTP, and completes OTP login',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'user.google@gmail.com');
    await tester.tap(find.text(tr('auth_continue_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      adapter.requests
          .where((r) => r.path == ApiEndpoints.loginInitiate)
          .length,
      1,
    );
    expect(find.byType(LoginOtpScreen), findsOneWidget);
    expect(
      find.text(tr('auth_login_otp_desc_provider', {'provider': 'Google'})),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(LoginOtpScreen),
        matching: find.text('user.google@gmail.com'),
      ),
      findsOneWidget,
    );

    final otpFields = find.descendant(
      of: find.byType(LoginOtpScreen),
      matching: find.byType(TextField),
    );
    expect(otpFields, findsNWidgets(6));

    // Səhv OTP
    adapter.nextLoginError = 'OTP kodu yanlışdır';
    await tester.enterText(otpFields.first, '000000');
    await pumpUntilFound(tester, find.text('OTP kodu yanlışdır'));

    expect(find.text('OTP kodu yanlışdır'), findsOneWidget);
    expect(find.byType(LoginOtpScreen), findsOneWidget);

    // Düzgün OTP
    await tester.enterText(otpFields.first, '123456');
    await pumpUntilFound(tester, find.byType(PinCodeSettingsScreen));

    final loginReq =
        adapter.requests.lastWhere((r) => r.path == ApiEndpoints.login);
    expect(loginReq.data['email'], 'user.google@gmail.com');
    expect(loginReq.data['otpCode'], '123456');
    expect((loginReq.data as Map).containsKey('password'), isFalse);
    expect(find.byType(PinCodeSettingsScreen), findsOneWidget);
  });

  testWidgets('LoginScreen displays backend error when login/initiate fails',
      (tester) async {
    adapter.nextInitiateError = 'Bu hesab bloklanıb';

    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'blocked@azera.az');
    await tester.tap(find.text(tr('auth_continue_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Bu hesab bloklanıb'), findsOneWidget);
    expect(find.byType(LoginOtpScreen), findsNothing);
    expect(find.text(tr('auth_password_label')), findsNothing);
  });
}
