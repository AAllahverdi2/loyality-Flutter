import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/services/biometric_service.dart';

class AppleWalletService {
  AppleWalletService._();

  static final AppleWalletService instance = AppleWalletService._();

  static const MethodChannel _channel = MethodChannel(
    'com.azeraholding.loyalty/apple_wallet',
  );

  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> canAddPasses() async {
    if (!isSupportedPlatform) return false;
    try {
      final result = await _channel.invokeMethod<bool>('canAddPasses');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Presents iOS native Apple Wallet sheet (PKAddPassesViewController)
  /// for the signed .pkpass bytes.
  Future<void> addPass(Uint8List passData) async {
    if (!isSupportedPlatform) {
      throw Exception(tr('wallet_apple_ios_only'));
    }
    if (passData.isEmpty) {
      throw Exception(tr('wallet_apple_invalid_pass'));
    }

    try {
      await BiometricService.instance.runWithSuppressedLock(
        () => _channel.invokeMethod<dynamic>('addPass', <String, dynamic>{
          'passData': passData,
        }),
      );
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'UNAVAILABLE':
          throw Exception(tr('wallet_apple_not_supported'));
        case 'INVALID_PASS':
        case 'INVALID_ARGUMENTS':
          throw Exception(tr('wallet_apple_invalid_pass'));
        case 'ALREADY_IN_PROGRESS':
          return;
        default:
          final msg = e.message?.trim();
          throw Exception(
            (msg != null && msg.isNotEmpty)
                ? msg
                : tr('wallet_apple_open_error'),
          );
      }
    } on MissingPluginException {
      throw Exception(tr('wallet_apple_not_supported'));
    }
  }
}
