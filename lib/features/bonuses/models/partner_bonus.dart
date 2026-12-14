import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/features/profile/models/two_factor_models.dart';

/// GET /api/Wallets/myBalance cavabının tam modeli
class WalletPartnerBalancesResponse {
  const WalletPartnerBalancesResponse({
    required this.totalCoinBalance,
    required this.totalPartnerCount,
    required this.coinBalance,
    required this.partnerCount,
    required this.partnerBalances,
  });

  /// Yuxarı kart üçün (filtrdən asılı deyil)
  final double totalCoinBalance;
  final int totalPartnerCount;

  /// Siyahı başlığı üçün (aktiv filtrə uyğun)
  final double coinBalance;
  final int partnerCount;

  final List<PartnerBonus> partnerBalances;

  static const empty = WalletPartnerBalancesResponse(
    totalCoinBalance: 0,
    totalPartnerCount: 0,
    coinBalance: 0,
    partnerCount: 0,
    partnerBalances: [],
  );

  static double _parseDouble(dynamic raw, {double fallback = 0.0}) {
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString().trim() ?? '') ?? fallback;
  }

  factory WalletPartnerBalancesResponse.fromJson(Map<String, dynamic> json) {
    final rawList = json['partnerBalances'] ?? json['items'];
    final items = <PartnerBonus>[];
    if (rawList is List) {
      for (var i = 0; i < rawList.length; i++) {
        final entry = rawList[i];
        if (entry is Map) {
          items.add(
            PartnerBonus.fromJson(
              Map<String, dynamic>.from(entry),
              fallbackColorIndex: i,
            ),
          );
        }
      }
    }

    final filteredCoin = _parseDouble(
      json['coinBalance'],
      fallback: items.fold<double>(0.0, (s, e) => s + e.bonusAmount),
    );
    final totalCoin = _parseDouble(
      json['totalCoinBalance'],
      fallback: filteredCoin,
    );
    final filteredPartners = parseIntValue(
      json['partnerCount'],
      fallback: items.length,
    );
    final totalPartners = parseIntValue(
      json['totalPartnerCount'],
      fallback: filteredPartners,
    );

    return WalletPartnerBalancesResponse(
      totalCoinBalance: totalCoin,
      totalPartnerCount: totalPartners,
      coinBalance: filteredCoin,
      partnerCount: filteredPartners,
      partnerBalances: items,
    );
  }
}

class PartnerBonus {
  const PartnerBonus({
    required this.partnerId,
    required this.partnerName,
    required this.categoryName,
    required this.bonusAmount,
    required this.accentColor,
    required this.icon,
    this.partnerCategoryId,
    this.fileId,
    this.fileName,
    this.directLogoUrl,
    this.lastActivityAt,
    this.rawLastActivityLabel,
  });

  final String partnerId;
  final String partnerName;
  final String? partnerCategoryId;
  final String categoryName;
  final double bonusAmount;
  final Color accentColor;
  final IconData icon;
  final String? fileId;
  final String? fileName;
  final String? directLogoUrl;
  final DateTime? lastActivityAt;
  final String? rawLastActivityLabel;

  String get formattedAmount => bonusAmount.toString();

  /// Tərəfdaş şəklinin / loqosunun tam yüklənmə URL-i
  String? get logoUrl {
    if (directLogoUrl != null && directLogoUrl!.trim().isNotEmpty) {
      return directLogoUrl!.trim();
    }
    if (fileName != null &&
        fileName!.trim().isNotEmpty &&
        (fileName!.startsWith('http://') || fileName!.startsWith('https://'))) {
      return fileName!.trim();
    }
    if (fileId != null && fileId!.trim().isNotEmpty) {
      return '${ApiEndpoints.baseUrl}${ApiEndpoints.fileDownload(fileId!.trim())}';
    }
    return null;
  }

  /// Son bonus tarixini cari dilə uyğun nisbi formatda qaytarır (məs: "Bu gün", "5 gün əvvəl")
  String? get lastActivityLabel {
    if (lastActivityAt != null) {
      return formatRelativeBonusDate(lastActivityAt!);
    }
    final raw = rawLastActivityLabel?.trim();
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  static const List<Color> _accentPalette = [
    Color(0xFFD97706), // Amber
    Color(0xFF0EA5E9), // Sky
    Color(0xFF16A34A), // Emerald
    Color(0xFF8B5CF6), // Violet
    Color(0xFFE11D48), // Rose
    Color(0xFF0D9488), // Teal
    Color(0xFFF97316), // Orange
    Color(0xFF3B82F6), // Blue
  ];

  static (IconData, Color) _resolveStyle(
    String categoryName,
    String partnerName,
    String partnerId,
    int fallbackIndex,
  ) {
    final text = '$categoryName $partnerName'.toLowerCase();

    if (text.contains('restoran') ||
        text.contains('restaurant') ||
        text.contains('ресторан') ||
        text.contains('yemək') ||
        text.contains('food')) {
      return (Icons.restaurant_rounded, const Color(0xFFD97706));
    }
    if (text.contains('kafe') ||
        text.contains('cafe') ||
        text.contains('coffee') ||
        text.contains('bakery') ||
        text.contains('кафе') ||
        text.contains('кофе')) {
      return (Icons.local_cafe_rounded, const Color(0xFFE11D48));
    }
    if (text.contains('sağlam') ||
        text.contains('tibb') ||
        text.contains('klinik') ||
        text.contains('medical') ||
        text.contains('health') ||
        text.contains('hospital') ||
        text.contains('aptek') ||
        text.contains('pharma') ||
        text.contains('медиц') ||
        text.contains('здоров')) {
      return (Icons.local_hospital_rounded, const Color(0xFF0EA5E9));
    }
    if (text.contains('zoo') ||
        text.contains('pet') ||
        text.contains('heyvan') ||
        text.contains('животн')) {
      return (Icons.pets_rounded, const Color(0xFF8B5CF6));
    }
    if (text.contains('market') ||
        text.contains('mağaza') ||
        text.contains('shop') ||
        text.contains('store') ||
        text.contains('маркет') ||
        text.contains('магазин')) {
      return (Icons.shopping_bag_rounded, const Color(0xFF16A34A));
    }
    if (text.contains('avto') ||
        text.contains('auto') ||
        text.contains('car') ||
        text.contains('yanacaq') ||
        text.contains('авто')) {
      return (Icons.directions_car_rounded, const Color(0xFF3B82F6));
    }
    if (text.contains('gözəl') ||
        text.contains('beauty') ||
        text.contains('spa') ||
        text.contains('salon') ||
        text.contains('красот')) {
      return (Icons.auto_awesome_rounded, const Color(0xFFEC4899));
    }

    final hash = partnerId.isNotEmpty
        ? partnerId.codeUnits.fold<int>(0, (a, b) => a + b)
        : fallbackIndex;
    final color = _accentPalette[hash.abs() % _accentPalette.length];
    return (Icons.storefront_rounded, color);
  }

  factory PartnerBonus.fromJson(
    Map<String, dynamic> json, {
    int fallbackColorIndex = 0,
  }) {
    final amountRaw =
        json['coinBalance'] ??
        json['bonusAmount'] ??
        json['balance'] ??
        json['amount'] ??
        0;
    final amount = amountRaw is num
        ? amountRaw.toDouble()
        : double.tryParse(amountRaw.toString().trim()) ?? 0.0;

    final partnerId = (json['partnerId'] ?? json['id'] ?? '').toString().trim();
    final partnerName = (json['partnerName'] ?? json['name'] ?? '')
        .toString()
        .trim();
    final categoryName =
        (json['partnerCategoryName'] ??
                json['categoryName'] ??
                json['category'] ??
                '')
            .toString()
            .trim();

    final (icon, accentColor) = _resolveStyle(
      categoryName,
      partnerName,
      partnerId,
      fallbackColorIndex,
    );

    final rawLast = json['lastActivityAt'] ?? json['lastActivityDate'];
    final parsedDate = parseBackendDateTime(rawLast);

    return PartnerBonus(
      partnerId: partnerId,
      partnerName: partnerName,
      partnerCategoryId: json['partnerCategoryId']?.toString().trim(),
      categoryName: categoryName,
      bonusAmount: amount,
      accentColor: accentColor,
      icon: icon,
      fileId: json['fileId']?.toString().trim(),
      fileName: json['fileName']?.toString().trim(),
      directLogoUrl: (json['logoUrl'] ?? json['imageUrl'])?.toString().trim(),
      lastActivityAt: parsedDate,
      rawLastActivityLabel: parsedDate == null ? rawLast?.toString() : null,
    );
  }
}

String formatRelativeBonusDate(DateTime dateTime) {
  final local = dateTime.toLocal();
  final now = DateTime.now();

  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(local.year, local.month, local.day);
  final diffDays = today.difference(targetDay).inDays;

  if (diffDays <= 0) {
    return tr('bonuses_time_today');
  }
  if (diffDays == 1) {
    return tr('bonuses_time_yesterday');
  }
  if (diffDays < 7) {
    return tr('bonuses_time_days_ago', {'count': '$diffDays'});
  }
  if (diffDays < 30) {
    final weeks = (diffDays ~/ 7).clamp(1, 4);
    return tr('bonuses_time_weeks_ago', {'count': '$weeks'});
  }
  if (diffDays < 365) {
    final months = (diffDays ~/ 30).clamp(1, 11);
    return tr('bonuses_time_months_ago', {'count': '$months'});
  }
  final years = (diffDays ~/ 365).clamp(1, 99);
  return tr('bonuses_time_years_ago', {'count': '$years'});
}
