import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/utils/social_auth_helper.dart';
import 'package:loyallig_flutter/features/profile/delete_account_screen.dart';
import 'package:loyallig_flutter/features/profile/profile_screen.dart';
import 'package:loyallig_flutter/features/profile/security_screen.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CapturedRequest {
  _CapturedRequest(this.method, this.path, this.data);

  final String method;
  final String path;
  final dynamic data;
}

class _FakeDeleteAccountAdapter implements HttpClientAdapter {
  final List<_CapturedRequest> requests = [];
  bool failNextDelete = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(_CapturedRequest(options.method, options.path, options.data));

    if (options.path == ApiEndpoints.deleteProfileSendCode &&
        options.method == 'POST') {
      return _jsonResponse(
        200,
        {
          'version': 'v1.0',
          'isSuccess': true,
          'errorCode': '',
          'errorMessage': '',
          'result': 'Code sent',
        },
      );
    }

    if (options.path == ApiEndpoints.deleteProfile &&
        options.method == 'DELETE') {
      if (failNextDelete) {
        failNextDelete = false;
        return _jsonResponse(
          400,
          {
            'version': 'v1.0',
            'isSuccess': false,
            'errorCode': 'invalid_otp',
            'errorMessage': 'Kod yanlışdır',
            'result': null,
          },
        );
      }

      return _jsonResponse(
        200,
        {
          'version': 'v1.0',
          'isSuccess': true,
          'errorCode': '',
          'errorMessage': '',
          'result': 'Deleted',
        },
      );
    }

    if (options.path == ApiEndpoints.myProfile && options.method == 'GET') {
      return _jsonResponse(
        200,
        {
          'version': 'v1.0',
          'isSuccess': true,
          'errorCode': '',
          'errorMessage': '',
          'result': {
            'id': 'user-1',
            'email': 'user@azera.az',
            'firstName': 'Turan',
            'lastName': 'Hasanov',
            'authProvider': 'Email',
          },
        },
      );
    }

    return _jsonResponse(
      200,
      {
        'version': 'v1.0',
        'isSuccess': true,
        'result': null,
      },
    );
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
  late _FakeDeleteAccountAdapter adapter;
  late List<String> secureStorageMethods;
  late Map<String, String> secureStore;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language_code': 'az'});

    secureStorageMethods = [];
    secureStore = {
      'access_token': 'fake-access-token',
      'refresh_token': 'fake-refresh-token',
    };

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        secureStorageMethods.add(call.method);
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

    await AppLocalizations.init();
    messenger.setMockMethodCallHandler(
      const MethodChannel(
        'com.example.loyallig_flutter/notification_permissions',
      ),
      (call) async => {'status': 'granted'},
    );
    adapter = _FakeDeleteAccountAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  test('ProfileService sendDeleteAccountCode and deleteMyAccount match API contract',
      () async {
    final service = ProfileService();

    await service.sendDeleteAccountCode();
    await service.deleteMyAccount(' 654321 ');

    expect(adapter.requests.length, 2);
    expect(adapter.requests[0].method, 'POST');
    expect(adapter.requests[0].path, ApiEndpoints.deleteProfileSendCode);

    expect(adapter.requests[1].method, 'DELETE');
    expect(adapter.requests[1].path, ApiEndpoints.deleteProfile);
    expect(adapter.requests[1].data, {'code': '654321'});
  });

  test('SocialAuthHelper maps auth.account_pending_deletion to localized message',
      () {
    final dioError = DioException(
      requestOptions: RequestOptions(path: ApiEndpoints.register),
      response: Response(
        requestOptions: RequestOptions(path: ApiEndpoints.register),
        statusCode: 400,
        data: {
          'isSuccess': false,
          'errorCode': 'auth.account_pending_deletion',
          'errorMessage': 'raw backend error',
        },
      ),
      type: DioExceptionType.badResponse,
    );

    final msg = SocialAuthHelper.extractErrorMessage(
      dioError,
      fallbackMessage: 'fallback',
    );
    expect(msg, tr('auth_account_pending_deletion'));
    expect(msg.contains('30'), isTrue);
  });

  testWidgets('DeleteAccountScreen confirm cancel does not request OTP code',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => DeleteAccountScreen.confirmAndOpen(
                  context,
                  currentEmail: 'user@azera.az',
                ),
                child: const Text('OpenDelete'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenDelete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text(tr('delete_account_confirm_title')), findsOneWidget);
    expect(find.text('user@azera.az'), findsOneWidget);

    await tester.tap(find.text(tr('common_cancel')));
    await tester.pump(const Duration(milliseconds: 200));

    expect(adapter.requests, isEmpty);
    expect(find.byType(DeleteAccountScreen), findsNothing);
  });

  testWidgets(
      'DeleteAccountScreen sends code on mount, keeps session on wrong OTP, clears session on 200',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DeleteAccountScreen(currentEmail: 'user@azera.az'),
      ),
    );

    // İlk sendCode sorğusu bitənə qədər gözlə
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      adapter.requests
          .where((r) =>
              r.method == 'POST' && r.path == ApiEndpoints.deleteProfileSendCode)
          .length,
      1,
    );
    expect(find.text(tr('delete_account_otp_title')), findsOneWidget);
    expect(find.text('user@azera.az'), findsOneWidget);
    expect(find.text(tr('delete_account_grace_note')), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(6));

    // Səhv OTP cəhdi — sessiya silinməməlidir
    adapter.failNextDelete = true;
    await tester.enterText(fields.at(0), '000000');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final deleteReqsAfterFail = adapter.requests
        .where((r) => r.method == 'DELETE' && r.path == ApiEndpoints.deleteProfile)
        .toList();
    expect(deleteReqsAfterFail.length, 1);
    expect(deleteReqsAfterFail.first.data, {'code': '000000'});
    expect(find.text('Kod yanlışdır'), findsOneWidget);
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    expect(secureStorageMethods.contains('delete'), isFalse);

    // Düzgün OTP cəhdi — hesabı silir, lokal sessiyanı təmizləyir, LoginScreen-ə keçir
    await tester.enterText(fields.at(0), '123456');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 400));

    final deleteReqsAfterSuccess = adapter.requests
        .where((r) => r.method == 'DELETE' && r.path == ApiEndpoints.deleteProfile)
        .toList();
    expect(deleteReqsAfterSuccess.length, 2);
    expect(deleteReqsAfterSuccess.last.data, {'code': '123456'});
    expect(
      adapter.requests.any((r) => r.path == ApiEndpoints.logout),
      isFalse,
    );
    expect(secureStorageMethods.contains('delete'), isTrue);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets(
      'ProfileScreen hides Delete Account and Account Notifications row, keeping Delete Account inside SecurityScreen',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ProfileScreen(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text(tr('delete_account_button')), findsNothing);
    expect(find.text(tr('profile_notifications')), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);

    await tester.tap(find.text(tr('security_title')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(SecurityScreen), findsOneWidget);

    final deleteTitleFinder = find.text(tr('delete_account_title'));
    final deleteSubtitleFinder =
        find.text(tr('delete_account_security_subtitle'));
    await tester.ensureVisible(deleteSubtitleFinder);
    await tester.pump();

    expect(deleteTitleFinder, findsOneWidget);
    final titleWidget = tester.widget<Text>(deleteTitleFinder);
    expect(titleWidget.style?.color, isNot(const Color(0xFFDC2626)));

    final subtitleBox = tester.getSize(deleteSubtitleFinder);
    expect(subtitleBox.height, lessThan(24.0));
  });
}
