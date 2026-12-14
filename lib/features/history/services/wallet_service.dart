import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/models/lookup_item.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/features/bonuses/models/partner_bonus.dart';
import 'package:loyallig_flutter/features/history/models/wallet_balance.dart';

class WalletService {
  final ApiClient _client = ApiClient.instance;

  static WalletBalance? cachedBalance;
  static final ValueNotifier<WalletBalance?> balanceNotifier =
      ValueNotifier<WalletBalance?>(null);

  static WalletPartnerBalancesResponse? cachedPartnerBonuses;
  static List<LookupItem>? _cachedSortOptions;
  static String? _cachedSortOptionsLang;

  /// İstifadəçi çıxış etdikdə və ya başqa hesabla daxil olduqda balans keşini təmizləyir
  static void clearCache() {
    cachedBalance = null;
    balanceNotifier.value = null;
    cachedPartnerBonuses = null;
    _cachedSortOptions = null;
    _cachedSortOptionsLang = null;
  }

  /// Şəxsi cüzdan balansını gətirir (/api/Wallets/myBalance)
  Future<WalletBalance?> getMyBalance({bool forceRefresh = false}) async {
    if (!forceRefresh && cachedBalance != null) {
      return cachedBalance;
    }

    try {
      final response = await _client.get(
        ApiEndpoints.walletMyBalance,
        queryParameters: {
          'languageCode': AppLocalizations.currentLanguageCode,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data;
        if (data is Map) {
          final result = data['result'] ?? data['data'];
          if (result is Map) {
            final resultMap = Map<String, dynamic>.from(result);
            final balance = WalletBalance.fromJson(resultMap);
            cachedBalance = balance;
            balanceNotifier.value = balance;
            cachedPartnerBonuses ??= WalletPartnerBalancesResponse.fromJson(
              resultMap,
            );
            return balance;
          }
        }
      }
      return cachedBalance;
    } on DioException catch (e) {
      debugPrint('Cüzdan balansı gətirilərkən Dio xətası: ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('Cüzdan balansı gətirilərkən xəta: $e');
      rethrow;
    }
  }

  /// Tərəfdaşlar üzrə bonus balanslarını gətirir (GET /api/Wallets/myBalance)
  Future<WalletPartnerBalancesResponse> getMyPartnerBonuses({
    List<String>? partnerIds,
    String? search,
    String sortBy = 'HighestBonus',
    String? languageCode,
  }) async {
    final lang = languageCode ?? AppLocalizations.currentLanguageCode;
    final cleanPartnerIds = partnerIds
        ?.map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    final cleanSearch = search?.trim();
    final cleanSort = sortBy.trim().isNotEmpty ? sortBy.trim() : 'HighestBonus';

    final queryParams = <String, dynamic>{
      'languageCode': lang,
      'sortBy': cleanSort,
      if (cleanSearch != null && cleanSearch.isNotEmpty) 'search': cleanSearch,
      if (cleanPartnerIds != null && cleanPartnerIds.isNotEmpty)
        'partnerIds': cleanPartnerIds,
    };

    final response = await _client.get(
      ApiEndpoints.walletMyBalance,
      queryParameters: queryParams,
      options: Options(listFormat: ListFormat.multi),
    );

    final data = response.data;
    if (data is Map) {
      if (data['isSuccess'] == false) {
        final errMsg = data['errorMessage']?.toString().trim() ??
            data['message']?.toString().trim();
        throw Exception(
          (errMsg != null && errMsg.isNotEmpty) ? errMsg : tr('common_error'),
        );
      }

      final result = data['result'] ?? data['data'];
      if (result is Map) {
        final resultMap = Map<String, dynamic>.from(result);
        final parsed = WalletPartnerBalancesResponse.fromJson(resultMap);

        // Yuxarı kartdakı ümumi balansı HomeScreen keşi ilə də sinxron saxlayırıq
        final updatedTotal = WalletBalance(
          walletId: resultMap['walletId']?.toString() ??
              cachedBalance?.walletId ??
              '',
          userId:
              resultMap['userId']?.toString() ?? cachedBalance?.userId ?? '',
          coinBalance: parsed.totalCoinBalance,
          isActive: resultMap['isActive'] as bool? ??
              cachedBalance?.isActive ??
              true,
        );
        cachedBalance = updatedTotal;
        balanceNotifier.value = updatedTotal;

        final isUnfiltered =
            (cleanPartnerIds == null || cleanPartnerIds.isEmpty) &&
            (cleanSearch == null || cleanSearch.isEmpty);
        if (isUnfiltered) {
          cachedPartnerBonuses = parsed;
        }
        return parsed;
      }
    }

    return WalletPartnerBalancesResponse.empty;
  }

  /// Sıralama seçimlərini gətirir (GET /api/Lookups/walletPartnerBalanceSortOptions)
  Future<List<LookupItem>> getPartnerBalanceSortOptions({
    String? languageCode,
    bool forceRefresh = false,
  }) async {
    final lang = languageCode ?? AppLocalizations.currentLanguageCode;
    if (!forceRefresh &&
        _cachedSortOptions != null &&
        _cachedSortOptions!.isNotEmpty &&
        _cachedSortOptionsLang == lang) {
      return _cachedSortOptions!;
    }

    try {
      final response = await _client.get(
        ApiEndpoints.lookupWalletPartnerBalanceSortOptions,
        queryParameters: {'languageCode': lang},
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data;
        List<dynamic>? rawList;
        if (data is Map) {
          final result = data['result'] ?? data['data'];
          if (result is List) rawList = result;
        } else if (data is List) {
          rawList = data;
        }

        if (rawList != null) {
          final options = rawList
              .whereType<Map>()
              .map((m) => LookupItem.fromJson(Map<String, dynamic>.from(m)))
              .where((item) => !item.disabled && item.value.trim().isNotEmpty)
              .toList();
          if (options.isNotEmpty) {
            _cachedSortOptions = options;
            _cachedSortOptionsLang = lang;
            return options;
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ [LOOKUP SORT OPTIONS XƏTASI]: $e');
    }

    return defaultSortOptions();
  }

  static List<LookupItem> defaultSortOptions() {
    return [
      LookupItem(value: 'HighestBonus', label: tr('bonuses_sort_highest')),
      LookupItem(value: 'LowestBonus', label: tr('bonuses_sort_lowest')),
      LookupItem(value: 'NameAsc', label: tr('bonuses_sort_name')),
    ];
  }

  /// Google Wallet loyallıq kartının əlavə edilməsi linkini gətirir (GET /api/Wallet/google-pass)
  Future<String> getGoogleWalletPassSaveUrl() async {
    final response = await _client.get(ApiEndpoints.walletGooglePass);
    final data = response.data;

    if (data is Map) {
      if (data['isSuccess'] == false) {
        final errMsg = data['errorMessage']?.toString().trim() ??
            data['message']?.toString().trim();
        throw Exception(
          (errMsg != null && errMsg.isNotEmpty)
              ? errMsg
              : tr('wallet_google_pass_error'),
        );
      }

      final result = data['result'] ?? data['data'];
      String? saveUrl;
      if (result is Map) {
        saveUrl = (result['saveUrl'] ?? result['url'])?.toString().trim();
      } else if (result is String) {
        saveUrl = result.trim();
      } else {
        saveUrl = data['saveUrl']?.toString().trim();
      }

      if (saveUrl != null && saveUrl.isNotEmpty) {
        return saveUrl;
      }
    } else if (data is String && data.trim().startsWith('http')) {
      return data.trim();
    }

    throw Exception(tr('wallet_google_pass_error'));
  }

  /// Apple Wallet loyallıq kartının .pkpass baytlarını gətirir (GET /api/Wallet/apple-pass)
  Future<Uint8List> getAppleWalletPassBytes() async {
    final response = await _client.get(ApiEndpoints.walletApplePass);
    final data = response.data;

    if (data is Uint8List && data.isNotEmpty) {
      return data;
    }

    if (data is Map) {
      if (data['isSuccess'] == false) {
        final errMsg = data['errorMessage']?.toString().trim() ??
            data['message']?.toString().trim();
        throw Exception(
          (errMsg != null && errMsg.isNotEmpty)
              ? errMsg
              : tr('wallet_apple_pass_error'),
        );
      }

      final result = data['result'] ?? data['data'];
      String? rawBase64;
      if (result is Map) {
        rawBase64 = (result['passBase64'] ??
                result['passData'] ??
                result['base64'])
            ?.toString();
      } else if (result is String) {
        rawBase64 = result;
      } else {
        rawBase64 = (data['passBase64'] ?? data['passData'])?.toString();
      }

      if (rawBase64 != null && rawBase64.trim().isNotEmpty) {
        var cleaned = rawBase64.trim();
        final commaIdx = cleaned.indexOf(',');
        if (cleaned.startsWith('data:') && commaIdx != -1) {
          cleaned = cleaned.substring(commaIdx + 1);
        }
        cleaned = cleaned.replaceAll(RegExp(r'\s+'), '');

        try {
          final bytes = base64.decode(base64.normalize(cleaned));
          if (bytes.isNotEmpty) {
            return Uint8List.fromList(bytes);
          }
        } on FormatException {
          throw Exception(tr('wallet_apple_invalid_pass'));
        }
      }
    }

    throw Exception(tr('wallet_apple_pass_error'));
  }
}
