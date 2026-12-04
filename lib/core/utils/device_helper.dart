import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceHelper {
  static final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();
  static const MethodChannel _deviceIdentityChannel = MethodChannel(
    'com.azeraholding.loyalty/device_identity',
  );
  static const String _androidInstallationIdKey =
      'android_fallback_installation_id';
  static Future<String>? _androidDeviceIdFuture;

  /// Real Device ID-ni əldə edir (Android ID, iOS identifierForVendor, Windows deviceId və s.)
  static Future<String> getDeviceId() async {
    try {
      if (kIsWeb) {
        final webInfo = await _deviceInfo.webBrowserInfo;
        return webInfo.userAgent ?? 'web_browser';
      } else if (Platform.isAndroid) {
        return await (_androidDeviceIdFuture ??= _getAndroidDeviceId());
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfo.iosInfo;
        return iosInfo.identifierForVendor ?? 'ios_device';
      } else if (Platform.isWindows) {
        final winInfo = await _deviceInfo.windowsInfo;
        return winInfo.deviceId;
      } else if (Platform.isMacOS) {
        final macInfo = await _deviceInfo.macOsInfo;
        return macInfo.systemGUID ?? 'macos_device';
      } else if (Platform.isLinux) {
        final linuxInfo = await _deviceInfo.linuxInfo;
        return linuxInfo.machineId ?? 'linux_device';
      }
    } catch (e) {
      debugPrint('Device ID tapılarkən xəta: $e');
    }
    return 'unknown_device_id';
  }

  static Future<String> _getAndroidDeviceId() async {
    try {
      final androidId =
          (await _deviceIdentityChannel.invokeMethod<String>('getAndroidId'))
              ?.trim();
      if (androidId != null && androidId.isNotEmpty) {
        return androidId;
      }
    } on PlatformException {
      // Native kanal mövcud olmadıqda lokal installation ID istifadə olunur.
    } on MissingPluginException {
      // Testlər və köhnə native build-lər üçün fallback.
    }

    final preferences = await SharedPreferences.getInstance();
    final existing = preferences
        .getString(_androidInstallationIdKey)
        ?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final random = Random.secure();
    final generated = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await preferences.setString(_androidInstallationIdKey, generated);
    return generated;
  }

  /// Real Device Name-i əldə edir (Məsələn: "Samsung SM-S908B", "iPhone 14 Pro", "Lenovo-PC" və s.)
  static Future<String> getDeviceName() async {
    try {
      if (kIsWeb) {
        final webInfo = await _deviceInfo.webBrowserInfo;
        return webInfo.browserName.name;
      } else if (Platform.isAndroid) {
        final androidInfo = await _deviceInfo.androidInfo;
        return '${androidInfo.brand} ${androidInfo.model}';
      } else if (Platform.isIOS) {
        final iosInfo = await _deviceInfo.iosInfo;
        return iosInfo.utsname.machine;
      } else if (Platform.isWindows) {
        final winInfo = await _deviceInfo.windowsInfo;
        return winInfo.computerName;
      } else if (Platform.isMacOS) {
        final macInfo = await _deviceInfo.macOsInfo;
        return macInfo.computerName;
      }
    } catch (e) {
      debugPrint('Device Name tapılarkən xəta: $e');
    }
    return 'Flutter Device';
  }
}
