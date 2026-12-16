import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/services/biometric_service.dart';

class AppleWalletPassStatus {
  const AppleWalletPassStatus({
    required this.exists,
    this.serialNumber,
    this.passUrl,
  });

  static const AppleWalletPassStatus notAdded = AppleWalletPassStatus(
    exists: false,
  );

  final bool exists;
  final String? serialNumber;
  final String? passUrl;
}

class AppleWalletAddResult {
  const AppleWalletAddResult({
    required this.added,
    this.alreadyExists = false,
    this.serialNumber,
    this.passUrl,
  });

  final bool added;
  final bool alreadyExists;
  final String? serialNumber;
  final String? passUrl;
}

class AppleWalletService {
  AppleWalletService._();

  static final AppleWalletService instance = AppleWalletService._();

  static const String defaultPassTypeIdentifier =
      'pass.com.azeraholding.loyalty';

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

  /// Queries iOS PKPassLibrary directly to see whether the loyalty card
  /// is currently present in the user's Apple Wallet.
  Future<AppleWalletPassStatus> checkPassExists({
    String passTypeIdentifier = defaultPassTypeIdentifier,
    List<String>? serialNumbers,
    bool matchAnyForPassType = true,
  }) async {
    if (!isSupportedPlatform) return AppleWalletPassStatus.notAdded;

    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'checkPassExists',
        <String, dynamic>{
          'passTypeIdentifier': passTypeIdentifier,
          if (serialNumbers != null && serialNumbers.isNotEmpty)
            'serialNumbers': serialNumbers,
          'matchAnyForPassType': matchAnyForPassType,
        },
      );

      if (raw is Map) {
        final exists = raw['exists'] == true;
        final serial = raw['serialNumber']?.toString().trim();
        final url = raw['passUrl']?.toString().trim();
        return AppleWalletPassStatus(
          exists: exists,
          serialNumber: (serial != null && serial.isNotEmpty) ? serial : null,
          passUrl: (url != null && url.isNotEmpty) ? url : null,
        );
      }
      return AppleWalletPassStatus.notAdded;
    } on PlatformException catch (e) {
      debugPrint(
        '⚠️ [APPLE WALLET CHECK ERROR] code=${e.code}, message=${e.message}',
      );
      return AppleWalletPassStatus.notAdded;
    } on MissingPluginException {
      return AppleWalletPassStatus.notAdded;
    }
  }

  /// Opens an existing loyalty pass directly inside the Apple Wallet app.
  Future<bool> openPassInWallet({
    String? passUrl,
    String passTypeIdentifier = defaultPassTypeIdentifier,
  }) async {
    if (!isSupportedPlatform) return false;
    try {
      final opened = await BiometricService.instance.runWithSuppressedLock(
        () => _channel.invokeMethod<bool>(
          'openPassInWallet',
          <String, dynamic>{
            if (passUrl != null && passUrl.trim().isNotEmpty)
              'passUrl': passUrl.trim(),
            'passTypeIdentifier': passTypeIdentifier,
          },
        ),
      );
      return opened ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Presents iOS native Apple Wallet sheet (PKAddPassesViewController)
  /// for the signed .pkpass bytes.
  Future<AppleWalletAddResult> addPass(Uint8List passData) async {
    if (!isSupportedPlatform) {
      throw Exception(tr('wallet_apple_ios_only'));
    }
    if (passData.isEmpty) {
      throw Exception(tr('wallet_apple_invalid_pass'));
    }

    try {
      final raw = await BiometricService.instance.runWithSuppressedLock(
        () => _channel.invokeMethod<dynamic>('addPass', <String, dynamic>{
          'passData': passData,
        }),
      );

      if (raw is Map) {
        final added = raw['added'] == true;
        final alreadyExists = raw['alreadyExists'] == true;
        final serial = raw['serialNumber']?.toString().trim();
        final url = raw['passUrl']?.toString().trim();
        return AppleWalletAddResult(
          added: added,
          alreadyExists: alreadyExists,
          serialNumber: (serial != null && serial.isNotEmpty) ? serial : null,
          passUrl: (url != null && url.isNotEmpty) ? url : null,
        );
      }

      return AppleWalletAddResult(added: raw == true);
    } on PlatformException catch (e) {
      debugPrint(
        '⚠️ [APPLE WALLET ERROR] code=${e.code}, message=${e.message}, details=${e.details}',
      );
      switch (e.code) {
        case 'UNAVAILABLE':
          throw Exception(tr('wallet_apple_not_supported'));
        case 'INVALID_PASS':
        case 'INVALID_ARGUMENTS':
          throw Exception(tr('wallet_apple_invalid_pass'));
        case 'ALREADY_IN_PROGRESS':
          return const AppleWalletAddResult(added: false);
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
