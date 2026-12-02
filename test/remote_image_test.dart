import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/widgets/remote_image.dart';
import 'package:loyallig_flutter/core/widgets/svg_normalizer.dart';
import 'package:loyallig_flutter/features/partners/models/partner.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFileDownloadAdapter implements HttpClientAdapter {
  final List<String> requestedUrls = [];
  int statusCode = 200;
  String contentType = 'image/svg+xml';
  List<int> bodyBytes = utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<rect width="24" height="24" fill="#FF0000"/>'
    '</svg>',
  );

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUrls.add(options.uri.toString());
    return ResponseBody.fromBytes(
      bodyBytes,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    );
  }
}

void main() {
  late _FakeFileDownloadAdapter adapter;

  Future<Uint8List> buildRealPngBytes() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 2, 2),
      Paint()..color = const Color(0xFFFF0000),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(2, 2);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        if (call.method == 'read') return null;
        if (call.method == 'readAll') return <String, String>{};
        return null;
      },
    );

    RemoteImage.clearCache();
    adapter = _FakeFileDownloadAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  test('RemoteImage detects SVG hints and SVG vs raster payloads accurately', () {
    expect(
      RemoteImage.isSvgHint(
        'https://apiloyalty.azeraholding.az/api/File/download/01a23096-18ae-7adf-9912-5380c8a94d55',
        'download.svg',
      ),
      isTrue,
    );
    expect(
      RemoteImage.isSvgHint(
        'https://cdn.example.com/logo.SVG?v=2',
        null,
      ),
      isTrue,
    );
    expect(
      RemoteImage.isSvgHint(
        'https://apiloyalty.azeraholding.az/api/File/download/123',
        'logo.png',
      ),
      isFalse,
    );

    final bomSvg = Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode('<?xml version="1.0"?><svg viewBox="0 0 10 10"></svg>'),
    ]);
    expect(RemoteImage.isSvgPayload(bomSvg, 'application/octet-stream'), isTrue);
    expect(
      RemoteImage.isSvgPayload(
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]),
        'image/svg+xml',
      ),
      isTrue,
    );
    expect(
      RemoteImage.isSvgPayload(
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        'image/png',
      ),
      isFalse,
    );
  });

  testWidgets('RemoteImage renders Vetart download.svg partner logo via SvgPicture and caches it',
      (tester) async {
    final vetart = Partner.fromJson({
      'id': 'a6948837-ec7e-4d5d-ab76-d193c4a84879',
      'fileId': '01a23096-18ae-7adf-9912-5380c8a94d55',
      'fileName': 'download.svg',
      'name': 'Vetart',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: RemoteImage(
              url: vetart.imageUrl!,
              fileName: vetart.fileName,
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );

    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('FALLBACK'), findsNothing);
    expect(adapter.requestedUrls.length, 1);

    // Eyni URL ikinci dəfə mount edildikdə keşdən götürülməlidir (yeni request getməməlidir)
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: RemoteImage(
              url: vetart.imageUrl!,
              fileName: vetart.fileName,
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(adapter.requestedUrls.length, 1);
  });

  test('SvgNormalizer inlines <style> CSS classes, variables, units, and extracts embedded raster', () {
    const cssSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%" viewBox="0 0 240 80" fill="none">
  <defs>
    <style>
      :root { --brand: #0099B8; }
      .cls-1 { fill: var(--brand); }
    </style>
  </defs>
  <path class="cls-1" d="M0 0 H240 V80 H0 Z"/>
</svg>
''';
    final normalized = SvgNormalizer.normalize(Uint8List.fromList(utf8.encode(cssSvg)));
    final out = utf8.decode(normalized);
    expect(out.contains('<style'), isFalse);
    expect(out.contains('style="fill:#0099B8"'), isTrue);
    expect(out.contains('width="240"'), isTrue);
    expect(out.contains('height="80"'), isTrue);

    const ptSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="75pt" height="30pt"><rect width="75" height="30"/></svg>';
    final ptOut = utf8.decode(SvgNormalizer.normalize(Uint8List.fromList(utf8.encode(ptSvg))));
    expect(ptOut.contains('width="100"'), isTrue);
    expect(ptOut.contains('height="40"'), isTrue);
    expect(ptOut.contains('viewBox="0 0 100 40"'), isTrue);
  });

  testWidgets('RemoteImage renders bmplogo-DRpjnXCQ.svg with <style> and fill=none inside PartnerDetailScreen layout without 0x0 or infinity issues',
      (tester) async {
    const bmpSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%" viewBox="0 0 300 100" fill="none">
  <style>.st0{fill:#0099B8;}.st1{fill:#F7C948;}</style>
  <rect class="st0" x="0" y="0" width="200" height="100"/>
  <circle class="st1" cx="250" cy="50" r="40"/>
</svg>
''';
    adapter.bodyBytes = utf8.encode(bmpSvg);

    final bmp = Partner.fromJson({
      'id': '2ad54150-bb50-4120-b6e2-0c4c1382ff7b',
      'fileId': '01a230ae-c7e9-7d04-9d5f-076a3bb73b43',
      'fileName': 'bmplogo-DRpjnXCQ.svg',
      'name': 'Baku Medical Plaza',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Container(
            width: double.infinity,
            height: 220,
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            child: RemoteImage(
              url: bmp.imageUrl!,
              fileName: bmp.fileName,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain,
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );

    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final svgFinder = find.byType(SvgPicture);
    expect(svgFinder, findsOneWidget);
    expect(find.text('FALLBACK'), findsNothing);
    final renderSize = tester.getSize(svgFinder);
    expect(renderSize.width, greaterThan(0));
    expect(renderSize.height, greaterThan(0));
    expect(renderSize.width.isFinite, isTrue);
    expect(renderSize.height.isFinite, isTrue);
  });

  testWidgets('RemoteImage extracts single embedded raster <image> inside SVG wrapper and renders cleanly',
      (tester) async {
    final pngBytes = (await tester.runAsync(buildRealPngBytes))!;
    final b64 = base64Encode(pngBytes);
    final wrappedSvg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2 2">'
        '<image width="2" height="2" href="data:image/png;base64,$b64"/>'
        '</svg>';
    adapter.bodyBytes = utf8.encode(wrappedSvg);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: RemoteImage(
              url: '${ApiEndpoints.baseUrl}${ApiEndpoints.fileDownload('embedded-webp-svg')}',
              fileName: 'embedded.svg',
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );

    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('FALLBACK'), findsNothing);
  });

  testWidgets('RemoteImage detects SVG even when fileName is null',
      (tester) async {
    final url =
        '${ApiEndpoints.baseUrl}${ApiEndpoints.fileDownload('svg-no-filename')}';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: RemoteImage(
              url: url,
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );

    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('FALLBACK'), findsNothing);
  });

  testWidgets('RemoteImage renders raster PNG bytes cleanly via Dio fallback and shows errorBuilder on 404',
      (tester) async {
    final pngUrl =
        '${ApiEndpoints.baseUrl}${ApiEndpoints.fileDownload('raster-png-id')}';
    adapter.contentType = 'image/png';
    adapter.bodyBytes = (await tester.runAsync(buildRealPngBytes))!;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: RemoteImage(
              url: pngUrl,
              fileName: 'banner.png',
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );

    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    expect(adapter.requestedUrls, [pngUrl]);
    expect(find.text('FALLBACK'), findsNothing);
    expect(find.byType(Image), findsOneWidget);

    // 404 zamanı fallback göstərilməlidir
    RemoteImage.clearCache();
    adapter.statusCode = 404;
    adapter.bodyBytes = [];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: RemoteImage(
              url:
                  '${ApiEndpoints.baseUrl}${ApiEndpoints.fileDownload('missing-id')}',
              fileName: 'missing.svg',
              errorBuilder: (_) => const Text('FALLBACK'),
            ),
          ),
        ),
      ),
    );

    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('FALLBACK'), findsOneWidget);
  });
}
