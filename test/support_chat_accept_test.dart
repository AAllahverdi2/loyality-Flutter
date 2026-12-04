import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/services/file_service.dart';
import 'package:loyallig_flutter/features/chat/models/support_chat_message.dart';
import 'package:loyallig_flutter/features/chat/widgets/chat_message_bubble.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'app_language_code': 'az'});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (_) async => null);
    await AppLocalizations.init();
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test('parses accept broadcast DTO as non-user system message', () {
    const customerId = 'cust-123';
    final fromDto = SupportChatMessage.fromJson(
      {
        'id': 'msg-accept-1',
        'conversationId': 'conv-1',
        'customerUserId': customerId,
        'senderUserId': customerId,
        'senderType': 3,
        'messageType': 'System',
        'content': 'Operator təyin edildi. Operator: Allahverdi Agamaliyev',
        'createdDate': '2026-12-03T12:08:00Z',
      },
      currentUserId: customerId,
    );

    expect(fromDto.isUser, isFalse);
    expect(fromDto.isSystemMessage, isTrue);

    final minimalPayload = SupportChatMessage.fromJson(
      {
        'id': 'msg-accept-2',
        'conversationId': 'conv-1',
        'content': 'Operator təyin edildi. Operator: Allahverdi Agamaliyev',
      },
      currentUserId: customerId,
    );

    expect(minimalPayload.isUser, isFalse);
    expect(minimalPayload.isSystemMessage, isTrue);
  });

  test('keeps customer message as user bubble even with similar phrasing', () {
    const customerId = 'cust-123';
    final userMsg = SupportChatMessage.fromJson(
      {
        'id': 'msg-user-1',
        'conversationId': 'conv-1',
        'senderUserId': customerId,
        'senderType': 1,
        'messageType': 'Text',
        'content': 'Operator təyin edildi mi?',
      },
      currentUserId: customerId,
    );

    expect(userMsg.isUser, isTrue);
    expect(userMsg.isSystemMessage, isFalse);
  });

  testWidgets('ChatMessageBubble renders operator assigned banner cleanly', (
    tester,
  ) async {
    final msg = SupportChatMessage.fromJson({
      'id': 'msg-accept-ui',
      'conversationId': 'conv-1',
      'senderType': 3,
      'messageType': 'System',
      'content': 'Operator təyin edildi. Operator: Allahverdi Agamaliyev',
      'createdDate': '2026-12-03T12:08:00Z',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatMessageBubble(
            message: msg,
            fileService: FileService(),
          ),
        ),
      ),
    );

    expect(find.text('Operator təyin edildi'), findsOneWidget);
    expect(find.text('Allahverdi Agamaliyev'), findsOneWidget);
  });
}
