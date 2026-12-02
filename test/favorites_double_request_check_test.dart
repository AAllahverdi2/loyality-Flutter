import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/widgets/app_bottom_nav.dart';
import 'package:loyallig_flutter/features/favorites/widgets/favorite_card.dart';
import 'package:loyallig_flutter/features/main/main_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAdapter implements HttpClientAdapter {
  final List<String> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add('${options.method} ${options.path}');
    String body = jsonEncode({
      'version': 'v1.0',
      'isSuccess': true,
      'result': <dynamic>[],
    });
    if (options.path.contains('myFavorites')) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      body = jsonEncode({
        'version': 'v1.0',
        'isSuccess': true,
        'result': [
          {
            'id': '73794646-e532-4347-8371-af6bf9507c6a',
            'name': 'Test Partner',
            'isFavorite': true,
          }
        ],
      });
    } else if (options.path.contains('getById')) {
      body = jsonEncode({
        'version': 'v1.0',
        'isSuccess': true,
        'result': {
          'id': '73794646-e532-4347-8371-af6bf9507c6a',
          'name': 'Test Partner',
          'isFavorite': true,
        },
      });
    }
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  testWidgets('Favorites tab triggers only one myFavorites request per visit',
      (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        if (call.method == 'read') return 'true';
        if (call.method == 'readAll') return <String, String>{};
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel(
        'com.example.loyallig_flutter/notification_permissions',
      ),
      (call) async => {'status': 'granted'},
    );

    final adapter = _RecordingAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;

    await tester.pumpWidget(
      const MaterialApp(
        home: MainScreen(initialIndex: 0),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    adapter.requests.clear();

    final navFinder = find.descendant(
      of: find.byType(AppBottomNav),
      matching: find.byType(GestureDetector),
    );

    // 1. First visit: Home -> Favorites
    await tester.tap(navFinder.at(2));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final afterFirstVisit =
        adapter.requests.where((r) => r.contains('myFavorites')).toList();
    expect(afterFirstVisit, hasLength(1));
    adapter.requests.clear();

    // 2. Open PartnerDetailScreen -> Pop back
    expect(find.byType(FavoriteCard), findsOneWidget);
    await tester.tap(find.byType(FavoriteCard).first);
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(
      adapter.requests.where((r) => r.contains('getById')),
      hasLength(1),
    );
    adapter.requests.clear();

    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final afterDetailPop =
        adapter.requests.where((r) => r.contains('myFavorites')).toList();
    expect(afterDetailPop, hasLength(1));

    // 3. Return to Home and open Favorites again
    await tester.tap(navFinder.at(0));
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    adapter.requests.clear();

    await tester.tap(navFinder.at(2));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final afterSecondVisit =
        adapter.requests.where((r) => r.contains('myFavorites')).toList();
    expect(afterSecondVisit, hasLength(1));
  });
}
