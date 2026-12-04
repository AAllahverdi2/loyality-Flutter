import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/features/chat/widgets/chat_header.dart';
import 'package:loyallig_flutter/features/chat/widgets/chat_typing_indicator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language_code': 'az'});
    await AppLocalizations.init();
  });

  Widget buildSubject({
    required bool isOperatorTyping,
    required bool isClosed,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ChatHeader(
          onBack: () {},
          isOperatorTyping: isOperatorTyping,
          isClosed: isClosed,
          onRefresh: () {},
          onClose: () {},
        ),
      ),
    );
  }

  testWidgets('hides online/offline status text and dot during active chat', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(isOperatorTyping: false, isClosed: false),
    );

    expect(find.text(tr('chat_header_title')), findsOneWidget);
    expect(find.text(tr('chat_status_online')), findsNothing);
    expect(find.text(tr('chat_status_offline')), findsNothing);
    expect(find.text(tr('chat_status_connecting')), findsNothing);
    expect(find.text(tr('chat_status_typing')), findsNothing);
    expect(find.byKey(const ValueKey('chat_header_status_dot')), findsNothing);
  });

  testWidgets('shows operator typing status when operator is typing', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(isOperatorTyping: true, isClosed: false),
    );

    expect(find.text(tr('chat_header_title')), findsOneWidget);
    expect(find.text(tr('chat_status_typing')), findsOneWidget);
    expect(find.text(tr('chat_status_online')), findsNothing);
    expect(find.text(tr('chat_status_offline')), findsNothing);
    expect(
      find.byKey(const ValueKey('chat_header_status_dot')),
      findsOneWidget,
    );
  });

  testWidgets('shows closed status when conversation is closed', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(isOperatorTyping: false, isClosed: true),
    );

    expect(find.text(tr('chat_header_title')), findsOneWidget);
    expect(find.text(tr('chat_status_closed')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('chat_header_status_dot')),
      findsOneWidget,
    );
  });

  testWidgets('ChatTypingIndicator localizes typing label for az, en, and ru', (
    tester,
  ) async {
    Future<void> pumpAndVerify(String langCode, String expectedText) async {
      AppLocalizations.languageNotifier.value = langCode;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(langCode),
          home: const Scaffold(body: ChatTypingIndicator()),
        ),
      );
      expect(find.text(expectedText), findsOneWidget);
    }

    try {
      await pumpAndVerify('en', 'Operator is typing');
      await pumpAndVerify('ru', 'Оператор печатает');
      await pumpAndVerify('az', 'Operator yazır');
    } finally {
      AppLocalizations.languageNotifier.value = 'az';
    }
  });
}
