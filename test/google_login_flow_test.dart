import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/models/auth_session.dart';
import 'package:loyallig_flutter/features/auth/register_screen.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/auth/widgets/social_auth_section.dart';
import 'package:loyallig_flutter/features/chat/services/support_chat_hub_service.dart';
import 'package:loyallig_flutter/features/main/main_screen.dart';
import 'package:loyallig_flutter/features/notifications/services/notifications_hub_service.dart';
import 'package:loyallig_flutter/features/profile/pin_code_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _GoogleLoginAdapter implements HttpClientAdapter {
  bool hasPinCode = false;
  bool omitToken = false;
  bool fail = false;
  int loginRequests = 0;
  String? loginMethod;
  dynamic loginData;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final isLogin = options.path == ApiEndpoints.googleLogin;
    if (isLogin) {
      loginRequests++;
      loginMethod = options.method;
      loginData = options.data;
    }
    return ResponseBody.fromString(
      jsonEncode({
        'isSuccess': !(isLogin && fail),
        if (isLogin && fail)
          'errorMessage': 'Google hesabı ilə giriş rədd edildi',
        'result': isLogin
            ? {
                if (!omitToken) 'token': 'backend-access-token',
                'refreshToken': 'backend-refresh-token',
                'hasPinCode': hasPinCode,
              }
            : null,
      }),
      isLogin && fail ? 400 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _GoogleLoginAdapter adapter;
  late Map<String, String> secureStore;
  late Map<String, Completer<void>> writeGates;
  late List<String?> pinReads;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language_code': 'az'});
    secureStore = {};
    writeGates = {};
    pinReads = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = call.arguments as Map<dynamic, dynamic>?;
        final key = args?['key'] as String?;
        switch (call.method) {
          case 'read':
            if (key == 'user_has_pin_code') {
              pinReads.add(key);
              // Navigation must use the server's flag even with stale storage.
              return 'false';
            }
            return secureStore[key];
          case 'write':
            final gate = writeGates[key];
            if (gate != null) await gate.future;
            secureStore[key!] = args!['value'] as String;
            return null;
          case 'delete':
            secureStore.remove(key);
            return null;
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
    ApiClient.instance.clearAuthToken();
    await TokenStorage.clearTokens();
    adapter = _GoogleLoginAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  tearDown(() async {
    for (final gate in writeGates.values) {
      if (!gate.isCompleted) gate.complete();
    }
    await SupportChatHubService.instance.stop();
    await NotificationsHubService.instance.stop();
  });

  Future<void> pumpUntil(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 80 && !ready(); i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(ready(), isTrue);
  }

  Future<void> tapGoogle(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(SocialAuthSection));
    final section = tester.widget<SocialAuthSection>(
      find.byType(SocialAuthSection),
    );
    section.onGoogleTap!();
    await tester.pump();
  }

  Future<void> disposeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  AuthService service() =>
      AuthService(googleIdTokenProvider: () async => 'google-id-token');

  test(
    'session accepts supported response envelopes and rejects missing tokens',
    () {
      for (final field in ['result', 'data']) {
        final session = AuthSession.fromJson({
          field: {'accessToken': ' access ', 'hasPinCode': 'true'},
        });
        expect(session.accessToken, 'access');
        expect(session.hasPinCode, isTrue);
      }
      expect(
        () => AuthSession.fromJson({'isSuccess': true, 'result': {}}),
        throwsFormatException,
      );
    },
  );

  testWidgets('Google login waits for token and PIN writes before navigating', (
    tester,
  ) async {
    final tokenGate = Completer<void>();
    final pinGate = Completer<void>();
    writeGates['auth_refresh_token'] = tokenGate;
    writeGates['user_has_pin_code'] = pinGate;
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(authService: service())),
    );
    await tapGoogle(tester);
    await pumpUntil(tester, () => secureStore.containsKey('auth_access_token'));
    expect(find.byType(PinCodeSettingsScreen), findsNothing);
    expect(
      tester
          .widget<SocialAuthSection>(find.byType(SocialAuthSection))
          .isGoogleLoading,
      isTrue,
    );

    tokenGate.complete();
    await tester.pump();
    expect(find.byType(PinCodeSettingsScreen), findsNothing);
    pinGate.complete();
    await pumpUntil(
      tester,
      () => find.byType(PinCodeSettingsScreen).evaluate().isNotEmpty,
    );
    expect(secureStore['auth_refresh_token'], 'backend-refresh-token');
    expect(secureStore['user_has_pin_code'], 'false');
    expect(adapter.loginRequests, 1);
    expect(adapter.loginMethod, 'POST');
    expect(adapter.loginData['idToken'], 'google-id-token');
    await disposeScreen(tester);
  });

  testWidgets(
    'existing Google user reaches MainScreen using the server PIN flag',
    (tester) async {
      adapter.hasPinCode = true;
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(authService: service())),
      );
      await tapGoogle(tester);
      await pumpUntil(
        tester,
        () => find.byType(MainScreen).evaluate().isNotEmpty,
      );
      expect(find.byType(PinCodeSettingsScreen), findsNothing);
      expect(pinReads, isEmpty);
      expect(secureStore['user_has_pin_code'], 'true');
      await disposeScreen(tester);
    },
  );

  testWidgets(
    'unresponsive secure storage falls back and does not trap login',
    (tester) async {
      writeGates['auth_access_token'] = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(authService: service())),
      );
      await tapGoogle(tester);
      await pumpUntil(tester, () => adapter.loginRequests == 1);
      await tester.pump(const Duration(seconds: 4));
      await pumpUntil(
        tester,
        () => find.byType(PinCodeSettingsScreen).evaluate().isNotEmpty,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('auth_access_token'), 'backend-access-token');
      expect(ApiClient.instance.accessToken, 'backend-access-token');
      await disposeScreen(tester);
    },
  );

  for (final register in [false, true]) {
    final screen = register ? 'RegisterScreen' : 'LoginScreen';
    Future<void> show(WidgetTester tester, AuthService authService) async {
      await tester.pumpWidget(
        MaterialApp(
          home: register
              ? RegisterScreen(authService: authService)
              : LoginScreen(authService: authService),
        ),
      );
    }

    testWidgets('$screen resets loading after Google cancellation', (
      tester,
    ) async {
      await show(tester, AuthService(googleIdTokenProvider: () async => null));
      await tapGoogle(tester);
      await tester.pump();
      expect(
        tester
            .widget<SocialAuthSection>(find.byType(SocialAuthSection))
            .isGoogleLoading,
        isFalse,
      );
      expect(adapter.loginRequests, 0);
      await disposeScreen(tester);
    });

    testWidgets('$screen shows backend errors and allows retry', (
      tester,
    ) async {
      adapter.fail = true;
      await show(tester, service());
      await tapGoogle(tester);
      await pumpUntil(
        tester,
        () => find
            .text('Google hesabı ilə giriş rədd edildi')
            .evaluate()
            .isNotEmpty,
      );
      expect(
        tester
            .widget<SocialAuthSection>(find.byType(SocialAuthSection))
            .isGoogleLoading,
        isFalse,
      );
      adapter.fail = false;
      await tapGoogle(tester);
      await pumpUntil(
        tester,
        () => find.byType(PinCodeSettingsScreen).evaluate().isNotEmpty,
      );
      expect(adapter.loginRequests, 2);
      await disposeScreen(tester);
    });
  }

  testWidgets('missing backend token shows an error instead of navigating', (
    tester,
  ) async {
    adapter.omitToken = true;
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(authService: service())),
    );
    await tapGoogle(tester);
    await pumpUntil(
      tester,
      () => find.text(tr('auth_google_auth_failed')).evaluate().isNotEmpty,
    );
    expect(find.byType(PinCodeSettingsScreen), findsNothing);
    expect(ApiClient.instance.accessToken, isNull);
    expect(
      tester
          .widget<SocialAuthSection>(find.byType(SocialAuthSection))
          .isGoogleLoading,
      isFalse,
    );
    await disposeScreen(tester);
  });

  testWidgets('stalled Google provider times out and resets the spinner', (
    tester,
  ) async {
    final provider = Completer<String?>();
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          authService: AuthService(
            googleIdTokenProvider: () => provider.future,
          ),
        ),
      ),
    );
    await tapGoogle(tester);
    await tester.pump(const Duration(minutes: 2, seconds: 1));
    await tester.pump();
    expect(find.text(tr('auth_sign_in_timeout')), findsOneWidget);
    expect(
      tester
          .widget<SocialAuthSection>(find.byType(SocialAuthSection))
          .isGoogleLoading,
      isFalse,
    );
    provider.complete('google-id-token');
    await tester.pump();
    expect(adapter.loginRequests, 0);
    await disposeScreen(tester);
  });
}
