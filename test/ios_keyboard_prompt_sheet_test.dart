import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/utils/keyboard_utils.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/auth/widgets/biometric_prompt_sheet.dart';
import 'package:loyallig_flutter/features/auth/widgets/social_auth_section.dart';
import 'package:loyallig_flutter/features/notifications/widgets/notification_permission_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language_code': 'en'});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (_) async => null);
    await AppLocalizations.init();
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets(
    'tapping social login unfocuses email input and hides keyboard before native modal',
    (tester) async {
      final gate = Completer<String?>();
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            authService: AuthService(
              googleIdTokenProvider: () => gate.future,
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      final editable = tester.widget<EditableText>(
        find.byType(EditableText).first,
      );
      expect(editable.focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      final section = tester.widget<SocialAuthSection>(
        find.byType(SocialAuthSection),
      );
      section.onGoogleTap!();
      await tester.pump();

      expect(editable.focusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);

      gate.complete(null);
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets(
    'BiometricPromptSheet keeps action buttons above simulated keyboard inset',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: 320),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: const BiometricPromptSheet(biometricName: 'Face ID'),
              ),
            ),
          ),
        ),
      );

      final notNowFinder = find.text(tr('biometric_not_now'));
      expect(notNowFinder, findsOneWidget);
      final notNowRect = tester.getRect(notNowFinder);
      // Button must sit strictly above the 320px simulated keyboard area (844 - 320 = 524).
      expect(notNowRect.bottom, lessThanOrEqualTo(524));
    },
  );

  testWidgets(
    'NotificationPermissionSheet keeps allow and skip buttons above simulated keyboard inset',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: 320),
            ),
            child: const Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: NotificationPermissionSheet(),
              ),
            ),
          ),
        ),
      );

      final allowFinder = find.text(tr('notifications_prompt_allow'));
      final skipFinder = find.text(tr('notifications_prompt_not_now'));
      expect(allowFinder, findsOneWidget);
      expect(skipFinder, findsOneWidget);
      expect(tester.getRect(skipFinder).bottom, lessThanOrEqualTo(524));
    },
  );

  testWidgets('dismissKeyboard hides active software keyboard', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TextField()),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    dismissKeyboard();
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
