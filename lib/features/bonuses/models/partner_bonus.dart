import 'package:flutter/material.dart';

class PartnerBonus {
  const PartnerBonus({
    required this.partnerId,
    required this.partnerName,
    required this.categoryName,
    required this.bonusAmount,
    required this.accentColor,
    required this.icon,
    this.logoUrl,
    this.lastActivityLabel,
  });

  final String partnerId;
  final String partnerName;
  final String categoryName;
  final double bonusAmount;
  final Color accentColor;
  final IconData icon;
  final String? logoUrl;
  final String? lastActivityLabel;

  String get formattedAmount => '${bonusAmount.toStringAsFixed(2)} ₼';

  /// Backend API hazır olduqda birbaşa JSON-dan parse etmək üçün hazır model
  factory PartnerBonus.fromJson(Map<String, dynamic> json) {
    final amountRaw =
        json['bonusAmount'] ?? json['balance'] ?? json['amount'] ?? 0;
    final amount = amountRaw is num
        ? amountRaw.toDouble()
        : double.tryParse(amountRaw.toString()) ?? 0.0;

    return PartnerBonus(
      partnerId: (json['partnerId'] ?? json['id'] ?? '').toString(),
      partnerName:
          (json['partnerName'] ?? json['name'] ?? '').toString().trim(),
      categoryName:
          (json['categoryName'] ?? json['category'] ?? '').toString().trim(),
      bonusAmount: amount,
      accentColor: const Color(0xFFC91C1C),
      icon: Icons.storefront_rounded,
      logoUrl: (json['logoUrl'] ?? json['imageUrl'])?.toString(),
      lastActivityLabel: json['lastActivityDate']?.toString(),
    );
  }
}
