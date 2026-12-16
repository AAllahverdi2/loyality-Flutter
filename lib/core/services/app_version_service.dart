import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/network_monitor.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

enum AppUpdateKind { none, optional, required }

class AppVersionPlatformConfig {
  const AppVersionPlatformConfig({
    this.minVersion,
    this.minBuildNumber,
    this.latestVersion,
    this.latestBuildNumber,
    this.forceUpdate = false,
    this.storeUrl,
    this.title,
    this.message,
  });

  final String? minVersion;
  final int? minBuildNumber;
  final String? latestVersion;
  final int? latestBuildNumber;
  final bool forceUpdate;
  final String? storeUrl;
  final String? title;
  final String? message;

  String get formattedVersion {
    final ver = (latestVersion?.trim().isNotEmpty ?? false)
        ? latestVersion!.trim()
        : (minVersion?.trim() ?? '');
    final build = latestBuildNumber ?? minBuildNumber;
    if (ver.isEmpty) return '';
    if (build != null && build > 0) {
      return '$ver ($build)';
    }
    return ver;
  }

  factory AppVersionPlatformConfig.fromJson(Map<String, dynamic> json) {
    return AppVersionPlatformConfig(
      minVersion: _readString(json, const ['minVersion', 'MinVersion']),
      minBuildNumber: _readInt(json, const [
        'minBuildNumber',
        'MinBuildNumber',
      ]),
      latestVersion: _readString(json, const [
        'latestVersion',
        'LatestVersion',
      ]),
      latestBuildNumber: _readInt(json, const [
        'latestBuildNumber',
        'LatestBuildNumber',
      ]),
      forceUpdate: _readBool(json, const ['forceUpdate', 'ForceUpdate']),
      storeUrl: _readString(json, const ['storeUrl', 'StoreUrl']),
      title: _readString(json, const ['title', 'Title']),
      message: _readString(json, const ['message', 'Message']),
    );
  }

  static String? _readString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value != null) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
    }
    return null;
  }

  static int? _readInt(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value != null) {
        final parsed = int.tryParse(value.toString().trim());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static bool _readBool(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value != null) {
        final normalized = value.toString().trim().toLowerCase();
        if (normalized == 'true' || normalized == '1') return true;
        if (normalized == 'false' || normalized == '0') return false;
      }
    }
    return false;
  }
}

class AppUpdateState {
  const AppUpdateState({
    required this.kind,
    this.currentVersion = '',
    this.currentBuildNumber = 0,
    this.config,
  });

  const AppUpdateState.none()
      : kind = AppUpdateKind.none,
        currentVersion = '',
        currentBuildNumber = 0,
        config = null;

  static const String defaultAndroidStoreUrl =
      'https://play.google.com/store/apps/details?id=com.azeraholding.loyalty';
  static const String defaultIosStoreUrl =
      'https://apps.apple.com/app/id6841950176';

  final AppUpdateKind kind;
  final String currentVersion;
  final int currentBuildNumber;
  final AppVersionPlatformConfig? config;

  bool get isForceRequired => kind == AppUpdateKind.required;
  bool get isOptionalAvailable => kind == AppUpdateKind.optional;
  bool get hasUpdate => kind != AppUpdateKind.none;

  String get targetVersion {
    final latest = config?.latestVersion?.trim();
    if (latest != null && latest.isNotEmpty) return latest;
    final min = config?.minVersion?.trim();
    if (min != null && min.isNotEmpty) return min;
    return '';
  }

  String? get resolvedStoreUrl {
    final raw = config?.storeUrl?.trim();
    if (raw != null && raw.isNotEmpty && !raw.contains('idXXXXXXXXXX')) {
      return raw;
    }
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
      return defaultAndroidStoreUrl;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return defaultIosStoreUrl;
    }
    return null;
  }
}

/// Mobil tətbiq versiyasını backend-dən yoxlayır və məcburi/istəyə bağlı yeniləmə vəziyyətini idarə edir.
class AppVersionService {
  AppVersionService._internal();
  static final AppVersionService instance = AppVersionService._internal();

  final ValueNotifier<AppUpdateState> stateNotifier =
      ValueNotifier<AppUpdateState>(const AppUpdateState.none());
  final ValueNotifier<AppVersionPlatformConfig?> platformConfigNotifier =
      ValueNotifier<AppVersionPlatformConfig?>(null);

  Future<AppUpdateState>? _activeCheck;
  DateTime? _lastSuccessfulCheck;
  int? _dismissedOptionalBuild;
  String? _dismissedOptionalVersion;
  bool _reconnectAttached = false;

  AppUpdateState get state => stateNotifier.value;
  AppVersionPlatformConfig? get latestPlatformConfig =>
      platformConfigNotifier.value;
  bool get isForceUpdateRequired => stateNotifier.value.isForceRequired;

  String get _currentPlatformKey => kIsWeb
      ? 'android'
      : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');

  /// Cari platforma (Android/iOS) üçün `/api/AppVersion` məlumatını gətirir.
  Future<AppVersionPlatformConfig?> fetchPlatformConfig({
    bool force = false,
  }) async {
    if (!force && platformConfigNotifier.value != null) {
      return platformConfigNotifier.value;
    }

    final dio = Dio(
      BaseOptions(
        baseUrl: ApiEndpoints.baseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        headers: {
          'Accept': 'application/json',
          ApiEndpoints.appTokenHeader: ApiEndpoints.appToken,
          'Accept-Language': AppLocalizations.currentLanguageCode,
        },
      ),
    );

    try {
      final response = await dio.get<dynamic>(ApiEndpoints.appVersion);
      if (response.statusCode != 200 || response.data is! Map) {
        return platformConfigNotifier.value;
      }

      final body = Map<String, dynamic>.from(response.data as Map);
      final isSuccess = body['isSuccess'] ?? body['IsSuccess'];
      if (isSuccess is bool && !isSuccess) {
        return platformConfigNotifier.value;
      }

      final rawResult = body['result'] ?? body['Result'];
      if (rawResult is! Map) {
        return platformConfigNotifier.value;
      }

      final resultMap = Map<String, dynamic>.from(rawResult);
      final platformJson = _extractPlatformMap(resultMap, _currentPlatformKey);
      if (platformJson == null) {
        return platformConfigNotifier.value;
      }

      final config = AppVersionPlatformConfig.fromJson(platformJson);
      platformConfigNotifier.value = config;
      return config;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [APP VERSION] Platform config fetch failed: $e');
      }
      return platformConfigNotifier.value;
    } finally {
      dio.close();
    }
  }

  void init() {
    if (_reconnectAttached) return;
    _reconnectAttached = true;
    NetworkMonitor.instance.reconnectNotifier.addListener(_onNetworkReconnected);
  }

  void _onNetworkReconnected() {
    unawaited(checkForUpdate(force: true));
  }

  Future<AppUpdateState> checkForUpdate({bool force = false}) {
    final isMobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final isWebDebug = kIsWeb && kDebugMode;
    if (!isMobile && !isWebDebug) {
      return Future<AppUpdateState>.value(const AppUpdateState.none());
    }

    if (_activeCheck != null) {
      return _activeCheck!;
    }

    if (!force &&
        !isForceUpdateRequired &&
        _lastSuccessfulCheck != null &&
        DateTime.now().difference(_lastSuccessfulCheck!) <
            const Duration(seconds: 30)) {
      return Future<AppUpdateState>.value(stateNotifier.value);
    }

    _activeCheck = _performCheck().whenComplete(() {
      _activeCheck = null;
    });
    return _activeCheck!;
  }

  Future<AppUpdateState> _performCheck() async {
    final platformKey = kIsWeb
        ? 'android'
        : (defaultTargetPlatform == TargetPlatform.android ? 'android' : 'ios');

    final dio = Dio(
      BaseOptions(
        baseUrl: ApiEndpoints.baseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        headers: {
          'Accept': 'application/json',
          ApiEndpoints.appTokenHeader: ApiEndpoints.appToken,
          'Accept-Language': AppLocalizations.currentLanguageCode,
        },
      ),
    );

    try {
      String currentVersion = '';
      int currentBuildNumber = 0;
      try {
        final packageInfo = await PackageInfo.fromPlatform();
        currentVersion = packageInfo.version.trim();
        currentBuildNumber =
            int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('⚠️ [APP VERSION] PackageInfo oxunmadı: $e');
        }
      }

      if (kDebugMode) {
        debugPrint(
          '🔎 [APP VERSION] GET ${ApiEndpoints.baseUrl}${ApiEndpoints.appVersion} '
          '(platform=$platformKey, current=$currentVersion+$currentBuildNumber)',
        );
      }

      final response = await dio.get<dynamic>(ApiEndpoints.appVersion);
      if (response.statusCode != 200 || response.data is! Map) {
        return stateNotifier.value;
      }

      final body = Map<String, dynamic>.from(response.data as Map);
      final isSuccess = body['isSuccess'] ?? body['IsSuccess'];
      if (isSuccess is bool && !isSuccess) {
        return stateNotifier.value;
      }

      final rawResult = body['result'] ?? body['Result'];
      if (rawResult is! Map) {
        return stateNotifier.value;
      }

      final resultMap = Map<String, dynamic>.from(rawResult);
      final platformJson = _extractPlatformMap(resultMap, platformKey);
      if (platformJson == null) {
        return stateNotifier.value;
      }

      final config = AppVersionPlatformConfig.fromJson(platformJson);
      platformConfigNotifier.value = config;
      final kind = _evaluateUpdateKind(
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        config: config,
      );

      if (kDebugMode) {
        debugPrint(
          '✅ [APP VERSION] status=$kind '
          '(min=${config.minVersion}+${config.minBuildNumber}, '
          'latest=${config.latestVersion}+${config.latestBuildNumber}, '
          'force=${config.forceUpdate})',
        );
      }

      final nextState = AppUpdateState(
        kind: kind,
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        config: kind == AppUpdateKind.none ? null : config,
      );

      _lastSuccessfulCheck = DateTime.now();
      stateNotifier.value = nextState;
      return nextState;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [APP VERSION] Versiya yoxlanışı uğursuz oldu: $e');
      }
      // Mövcud vəziyyəti qoruyuruq: ilk açılışda xəta olarsa istifadəçi bloklanmır,
      // əvvəlcədən məcburi yeniləmə aktivdirsə oflayn olaraq bypass edilə bilmir.
      return stateNotifier.value;
    } finally {
      dio.close();
    }
  }

  Map<String, dynamic>? _extractPlatformMap(
    Map<String, dynamic> resultMap,
    String platformKey,
  ) {
    for (final entry in resultMap.entries) {
      if (entry.key.toLowerCase() == platformKey && entry.value is Map) {
        return Map<String, dynamic>.from(entry.value as Map);
      }
    }

    // Əgər backend birbaşa tək platforma obyekti qaytararsa (?platform=... kimi)
    const directConfigKeys = {
      'minversion',
      'minbuildnumber',
      'latestversion',
      'latestbuildnumber',
      'forceupdate',
      'storeurl',
    };
    final hasDirectKey = resultMap.keys.any(
      (k) => directConfigKeys.contains(k.toLowerCase()),
    );
    if (hasDirectKey) {
      return resultMap;
    }

    return null;
  }

  AppUpdateKind _evaluateUpdateKind({
    required String currentVersion,
    required int currentBuildNumber,
    required AppVersionPlatformConfig config,
  }) {
    final belowMin = _isCurrentBelowTarget(
      currentVersion: currentVersion,
      currentBuildNumber: currentBuildNumber,
      targetVersion: config.minVersion,
      targetBuildNumber: config.minBuildNumber,
    );

    if (belowMin) {
      if (config.forceUpdate) {
        return AppUpdateKind.required;
      }
      return _isOptionalDismissed(config)
          ? AppUpdateKind.none
          : AppUpdateKind.optional;
    }

    final belowLatest = _isCurrentBelowTarget(
      currentVersion: currentVersion,
      currentBuildNumber: currentBuildNumber,
      targetVersion: config.latestVersion,
      targetBuildNumber: config.latestBuildNumber,
    );

    if (belowLatest) {
      if (config.forceUpdate) {
        return AppUpdateKind.required;
      }
      return _isOptionalDismissed(config)
          ? AppUpdateKind.none
          : AppUpdateKind.optional;
    }

    return AppUpdateKind.none;
  }

  bool _isOptionalDismissed(AppVersionPlatformConfig config) {
    final targetBuild = config.latestBuildNumber ?? config.minBuildNumber;
    if (targetBuild != null &&
        targetBuild > 0 &&
        _dismissedOptionalBuild != null) {
      return _dismissedOptionalBuild == targetBuild;
    }

    final targetVersion =
        (config.latestVersion ?? config.minVersion)?.trim() ?? '';
    if (targetVersion.isNotEmpty && _dismissedOptionalVersion != null) {
      return _dismissedOptionalVersion == targetVersion;
    }

    return false;
  }

  static int _normalizeCurrentBuildNumber(
    int rawBuildNumber, {
    int? targetBuildNumber,
  }) {
    if (rawBuildNumber <= 0) return rawBuildNumber;
    // Flutter `flutter build apk --split-per-abi` Android-da versionCode-un önünə
    // ABI prefiksi (1000/2000/3000/4000) əlavə edir (məs: 6 -> 2006).
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final targetIsPlain = targetBuildNumber == null ||
        (targetBuildNumber > 0 && targetBuildNumber < 1000);
    if (isAndroid &&
        targetIsPlain &&
        rawBuildNumber >= 1000 &&
        rawBuildNumber < 5000) {
      final stripped = rawBuildNumber % 1000;
      if (stripped > 0) return stripped;
    }
    return rawBuildNumber;
  }

  static bool _isCurrentBelowTarget({
    required String currentVersion,
    required int currentBuildNumber,
    required String? targetVersion,
    required int? targetBuildNumber,
  }) {
    final effectiveBuildNumber = _normalizeCurrentBuildNumber(
      currentBuildNumber,
      targetBuildNumber: targetBuildNumber,
    );

    if (targetBuildNumber != null &&
        targetBuildNumber > 0 &&
        effectiveBuildNumber > 0) {
      return effectiveBuildNumber < targetBuildNumber;
    }

    if (targetVersion != null &&
        targetVersion.trim().isNotEmpty &&
        currentVersion.trim().isNotEmpty) {
      return compareSemanticVersions(currentVersion, targetVersion) < 0;
    }

    return false;
  }

  static int compareSemanticVersions(String current, String target) {
    List<int> parseParts(String version) {
      final clean = version.trim().split('+').first.split('-').first;
      return clean
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList();
    }

    final currentParts = parseParts(current);
    final targetParts = parseParts(target);
    final maxLen = currentParts.length > targetParts.length
        ? currentParts.length
        : targetParts.length;

    for (var i = 0; i < maxLen; i++) {
      final a = i < currentParts.length ? currentParts[i] : 0;
      final b = i < targetParts.length ? targetParts[i] : 0;
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  void dismissOptionalUpdate() {
    final current = stateNotifier.value;
    if (!current.isOptionalAvailable) return;

    _dismissedOptionalBuild =
        current.config?.latestBuildNumber ?? current.config?.minBuildNumber;
    _dismissedOptionalVersion =
        (current.config?.latestVersion ?? current.config?.minVersion)?.trim();
    stateNotifier.value = const AppUpdateState.none();
  }

  Future<bool> openStore() async {
    final rawUrl = stateNotifier.value.resolvedStoreUrl;
    if (rawUrl == null || rawUrl.isEmpty) return false;

    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return false;

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [APP VERSION] Store linki açılmadı: $e');
      }
      return false;
    }
  }
}
