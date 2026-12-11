import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/widgets/remote_image.dart';
import 'package:loyallig_flutter/features/bonuses/models/partner_bonus.dart';

enum _BonusSortOrder { highestFirst, lowestFirst, nameAsc }

class BonusesScreen extends StatefulWidget {
  const BonusesScreen({super.key});

  @override
  State<BonusesScreen> createState() => _BonusesScreenState();
}

class _BonusesScreenState extends State<BonusesScreen> {
  // Mock tərəfdaş bonusları — backend API qoşulanda real məlumatlarla əvəz olunacaq
  static const List<PartnerBonus> _mockPartnerBonuses = [
    PartnerBonus(
      partnerId: 'hill_restoran',
      partnerName: 'Hill Restoran',
      categoryName: 'Restoran',
      bonusAmount: 3.00,
      accentColor: Color(0xFFD97706),
      icon: Icons.restaurant_rounded,
      lastActivityLabel: 'Bu gün',
    ),
    PartnerBonus(
      partnerId: 'baku_medical_plaza',
      partnerName: 'Baku Medical Plaza',
      categoryName: 'Sağlamlıq',
      bonusAmount: 2.00,
      accentColor: Color(0xFF0EA5E9),
      icon: Icons.local_hospital_rounded,
      lastActivityLabel: '2 gün əvvəl',
    ),
    PartnerBonus(
      partnerId: 'nane_garden',
      partnerName: 'Nane Garden',
      categoryName: 'Restoran & Kafe',
      bonusAmount: 4.50,
      accentColor: Color(0xFF16A34A),
      icon: Icons.eco_rounded,
      lastActivityLabel: '5 gün əvvəl',
    ),
    PartnerBonus(
      partnerId: 'zoo_market',
      partnerName: 'Pet & Zoo Market',
      categoryName: 'Heyvan məhsulları',
      bonusAmount: 1.80,
      accentColor: Color(0xFF8B5CF6),
      icon: Icons.pets_rounded,
      lastActivityLabel: '1 həftə əvvəl',
    ),
    PartnerBonus(
      partnerId: 'azera_coffee',
      partnerName: 'Coffee & Bakery',
      categoryName: 'Kafe',
      bonusAmount: 2.40,
      accentColor: Color(0xFFE11D48),
      icon: Icons.local_cafe_rounded,
      lastActivityLabel: '10 gün əvvəl',
    ),
  ];

  final Set<String> _selectedPartnerIds = {};
  _BonusSortOrder _sortOrder = _BonusSortOrder.highestFirst;

  bool get _hasActiveFilters =>
      _selectedPartnerIds.isNotEmpty ||
      _sortOrder != _BonusSortOrder.highestFirst;

  double get _grandTotalBonus => _mockPartnerBonuses.fold<double>(
        0.0,
        (sum, item) => sum + item.bonusAmount,
      );

  List<PartnerBonus> get _filteredBonuses {
    final list = _selectedPartnerIds.isEmpty
        ? List<PartnerBonus>.from(_mockPartnerBonuses)
        : _mockPartnerBonuses
            .where((item) => _selectedPartnerIds.contains(item.partnerId))
            .toList();

    switch (_sortOrder) {
      case _BonusSortOrder.highestFirst:
        list.sort((a, b) => b.bonusAmount.compareTo(a.bonusAmount));
      case _BonusSortOrder.lowestFirst:
        list.sort((a, b) => a.bonusAmount.compareTo(b.bonusAmount));
      case _BonusSortOrder.nameAsc:
        list.sort(
          (a, b) => a.partnerName
              .toLowerCase()
              .compareTo(b.partnerName.toLowerCase()),
        );
    }
    return list;
  }

  double get _filteredTotalBonus => _filteredBonuses.fold<double>(
        0.0,
        (sum, item) => sum + item.bonusAmount,
      );

  Future<void> _openFilterSheet() async {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    final result = await _PartnerBonusFilterSheet.show(
      context,
      allBonuses: _mockPartnerBonuses,
      selectedPartnerIds: _selectedPartnerIds,
      sortOrder: _sortOrder,
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedPartnerIds
        ..clear()
        ..addAll(result.selectedPartnerIds);
      _sortOrder = result.sortOrder;
    });
  }

  void _removePartnerFilter(String partnerId) {
    setState(() => _selectedPartnerIds.remove(partnerId));
  }

  void _clearAllFilters() {
    setState(() {
      _selectedPartnerIds.clear();
      _sortOrder = _BonusSortOrder.highestFirst;
    });
  }

  void _openBonusDetailSheet(PartnerBonus item) {
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
    _PartnerBonusDetailSheet.show(
      context,
      item: item,
      grandTotal: _grandTotalBonus,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? const Color(0xFF000000) : const Color(0xFFF6F7F9);
    final cardBg = isDark ? const Color(0xFF141519) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE5E7EB);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    final filtered = _filteredBonuses;
    final grandTotal = _grandTotalBonus;
    final filteredTotal = _filteredTotalBonus;
    final isPartnerFiltered = _selectedPartnerIds.isNotEmpty;

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            // Header + Hero Card + Active Filter Chips
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Bar: "Bonuslarım" + Filter düyməsi
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          tr('bonuses_title'),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                            letterSpacing: -0.5,
                          ),
                        ),
                        InkWell(
                          onTap: _openFilterSheet,
                          borderRadius: BorderRadius.circular(13),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: _hasActiveFilters
                                  ? AppColors.base.withValues(alpha: 0.15)
                                  : cardBg,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: _hasActiveFilters
                                    ? AppColors.base
                                    : borderColor,
                                width: _hasActiveFilters ? 1.5 : 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.28 : 0.04,
                                  ),
                                  offset: const Offset(0, 2),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(
                                  Icons.tune_rounded,
                                  size: 20,
                                  color: _hasActiveFilters
                                      ? AppColors.base
                                      : textColor,
                                ),
                                if (_hasActiveFilters)
                                  Positioned(
                                    top: 7,
                                    right: 7,
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minWidth: 15,
                                        minHeight: 15,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      decoration: const BoxDecoration(
                                        color: AppColors.base,
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: _selectedPartnerIds.isNotEmpty
                                          ? Text(
                                              '${_selectedPartnerIds.length}',
                                              style: const TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                                height: 1,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Hero "Ümumi bonuslarım" kartı
                    _TotalBonusesHeroCard(
                      grandTotal: grandTotal,
                      filteredTotal: filteredTotal,
                      isFiltered: isPartnerFiltered,
                      visibleItems: filtered,
                      totalPartnersCount: _mockPartnerBonuses.length,
                      isDark: isDark,
                    ),

                    // Aktiv filtr çipləri
                    if (_hasActiveFilters) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            ..._mockPartnerBonuses
                                .where(
                                  (b) => _selectedPartnerIds
                                      .contains(b.partnerId),
                                )
                                .map(
                                  (b) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Container(
                                      padding: const EdgeInsets.only(
                                        left: 11,
                                        right: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.base.withValues(
                                          alpha: isDark ? 0.16 : 0.10,
                                        ),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: AppColors.base
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            b.partnerName,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? const Color(0xFFFCA5A5)
                                                  : AppColors.dark,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          GestureDetector(
                                            onTap: () =>
                                                _removePartnerFilter(
                                              b.partnerId,
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(2),
                                              child: Icon(
                                                Icons.close_rounded,
                                                size: 15,
                                                color: isDark
                                                    ? const Color(0xFFF87171)
                                                    : AppColors.base,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            GestureDetector(
                              onTap: _clearAllFilters,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: borderColor),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  tr('bonuses_clear_filter'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: secondaryTextColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 22),

                    // Bölmə başlığı: TƏRƏFDAŞLAR ÜZRƏ BONUSLAR
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('bonuses_by_partners').toUpperCase(),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: secondaryTextColor,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : const Color(0xFFE5E7EB)
                                    .withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tr('bonuses_partner_count', {
                              'count': '${filtered.length}',
                            }),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: secondaryTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),

            // Partner bonus kartları siyahısı
            if (filtered.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                sliver: SliverToBoxAdapter(
                  child: _EmptyBonusesCard(
                    isDark: isDark,
                    onReset: _clearAllFilters,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final share = grandTotal > 0
                        ? (item.bonusAmount / grandTotal).clamp(0.06, 1.0)
                        : 0.0;
                    return _PartnerBonusCard(
                      item: item,
                      shareRatio: share,
                      isDark: isDark,
                      onTap: () => _openBonusDetailSheet(item),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TotalBonusesHeroCard extends StatelessWidget {
  const _TotalBonusesHeroCard({
    required this.grandTotal,
    required this.filteredTotal,
    required this.isFiltered,
    required this.visibleItems,
    required this.totalPartnersCount,
    required this.isDark,
  });

  final double grandTotal;
  final double filteredTotal;
  final bool isFiltered;
  final List<PartnerBonus> visibleItems;
  final int totalPartnersCount;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final displayAmount = isFiltered ? filteredTotal : grandTotal;
    final parts = displayAmount.toStringAsFixed(2).split('.');
    final wholePart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '.00';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.62 : 0.22),
            offset: const Offset(0, 16),
            blurRadius: 30,
            spreadRadius: -6,
          ),
          BoxShadow(
            color: AppColors.base.withValues(alpha: isDark ? 0.18 : 0.10),
            offset: const Offset(0, 4),
            blurRadius: 22,
            spreadRadius: -4,
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: Colors.white.withValues(alpha: isDark ? 0.13 : 0.08),
          ),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF333947),
              Color(0xFF151821),
              Color(0xFF0A0B0F),
            ],
            stops: [0.0, 0.56, 1.0],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: Stack(
            children: [
              // Sağ yuxarı qırmızı atmosferik parıltı
              Positioned(
                top: -68,
                right: -52,
                width: 210,
                height: 210,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.base.withValues(alpha: 0.36),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Alt-sol zərif işıq halqası
              Positioned(
                bottom: -85,
                left: -40,
                width: 200,
                height: 200,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.045),
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Üst sətir: İkon + "Ümumi bonuslarım" + Tərəfdaş sayı
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.base.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color:
                                      AppColors.base.withValues(alpha: 0.42),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.card_giftcard_rounded,
                                size: 18,
                                color: Color(0xFFFCA5A5),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              isFiltered
                                  ? tr('bonuses_filtered_total')
                                  : tr('bonuses_total_label'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Text(
                            tr('bonuses_partner_count', {
                              'count':
                                  '${isFiltered ? visibleItems.length : totalPartnersCount}',
                            }),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Böyük ümumi bonus məbləği
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          wholePart,
                          style: const TextStyle(
                            fontSize: 40,
                            height: 1.0,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -1.2,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          decimalPart,
                          style: TextStyle(
                            fontSize: 24,
                            height: 1.0,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '₼',
                          style: TextStyle(
                            fontSize: 26,
                            height: 1.0,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),

                    if (isFiltered) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${tr('bonuses_total_label')}: ${grandTotal.toStringAsFixed(2)} ₼',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.56),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // Tərəfdaş paylarını göstərən zərif çoxrəngli xətt
                    if (visibleItems.isNotEmpty && displayAmount > 0) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 5,
                          child: Row(
                            children: [
                              for (var i = 0; i < visibleItems.length; i++) ...[
                                Expanded(
                                  flex: (visibleItems[i].bonusAmount * 100)
                                      .round()
                                      .clamp(1, 100000),
                                  child: Container(
                                    color: visibleItems[i].accentColor,
                                  ),
                                ),
                                if (i < visibleItems.length - 1)
                                  const SizedBox(width: 2.5),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    Text(
                      tr('bonuses_hero_hint'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.56),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PartnerBonusCard extends StatefulWidget {
  const _PartnerBonusCard({
    required this.item,
    required this.shareRatio,
    required this.isDark,
    required this.onTap,
  });

  final PartnerBonus item;
  final double shareRatio;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_PartnerBonusCard> createState() => _PartnerBonusCardState();
}

class _PartnerBonusCardState extends State<_PartnerBonusCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isDark = widget.isDark;
    final cardSurface = isDark ? const Color(0xFF141519) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFEAECEF);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final progressTrack =
        isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFF1F5F9);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          decoration: BoxDecoration(
            color: cardSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
                spreadRadius: -3,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              children: [
                // Sol yuxarıda tərəfdaşın rənginə uyğun incə aura
                Positioned(
                  top: -36,
                  left: -36,
                  width: 110,
                  height: 110,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            item.accentColor.withValues(
                              alpha: isDark ? 0.14 : 0.07,
                            ),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Row(
                    children: [
                      // Tərəfdaş loqosu / ikon bloku
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: item.accentColor.withValues(
                            alpha: isDark ? 0.16 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: item.accentColor.withValues(
                              alpha: isDark ? 0.34 : 0.22,
                            ),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        alignment: Alignment.center,
                        child: (item.logoUrl != null &&
                                item.logoUrl!.trim().isNotEmpty)
                            ? RemoteImage(
                                url: item.logoUrl!,
                                headers: ApiClient.instance.authHeaders,
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                                errorBuilder: (_) => Icon(
                                  item.icon,
                                  size: 24,
                                  color: item.accentColor,
                                ),
                              )
                            : Icon(
                                item.icon,
                                size: 24,
                                color: item.accentColor,
                              ),
                      ),
                      const SizedBox(width: 13),

                      // Tərəfdaş adı + kateqoriya + pay xətti
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.partnerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                                letterSpacing: -0.15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.lastActivityLabel != null
                                        ? '${item.categoryName} • ${item.lastActivityLabel}'
                                        : item.categoryName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: SizedBox(
                                height: 3.5,
                                child: Stack(
                                  children: [
                                    Container(color: progressTrack),
                                    FractionallySizedBox(
                                      widthFactor: widget.shareRatio,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: item.accentColor,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Sağ tərəf: Bonus məbləği pill bloku
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.formattedAmount,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              tr('bonuses_unit_label'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: item.accentColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyBonusesCard extends StatelessWidget {
  const _EmptyBonusesCard({
    required this.isDark,
    required this.onReset,
  });

  final bool isDark;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141519) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.card_giftcard_rounded,
            size: 42,
            color: secondaryTextColor,
          ),
          const SizedBox(height: 12),
          Text(
            tr('bonuses_empty_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          const SizedBox(height: 14),
          TextButton(
            onPressed: onReset,
            child: Text(
              tr('bonuses_clear_filter'),
              style: const TextStyle(
                color: AppColors.base,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BonusFilterResult {
  const _BonusFilterResult({
    required this.selectedPartnerIds,
    required this.sortOrder,
  });

  final Set<String> selectedPartnerIds;
  final _BonusSortOrder sortOrder;
}

class _PartnerBonusFilterSheet extends StatefulWidget {
  const _PartnerBonusFilterSheet({
    required this.allBonuses,
    required this.initialSelectedIds,
    required this.initialSortOrder,
  });

  final List<PartnerBonus> allBonuses;
  final Set<String> initialSelectedIds;
  final _BonusSortOrder initialSortOrder;

  static Future<_BonusFilterResult?> show(
    BuildContext context, {
    required List<PartnerBonus> allBonuses,
    required Set<String> selectedPartnerIds,
    required _BonusSortOrder sortOrder,
  }) {
    return showModalBottomSheet<_BonusFilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PartnerBonusFilterSheet(
        allBonuses: allBonuses,
        initialSelectedIds: selectedPartnerIds,
        initialSortOrder: sortOrder,
      ),
    );
  }

  @override
  State<_PartnerBonusFilterSheet> createState() =>
      _PartnerBonusFilterSheetState();
}

class _PartnerBonusFilterSheetState extends State<_PartnerBonusFilterSheet> {
  final TextEditingController _searchController = TextEditingController();
  late final Set<String> _selectedIds;
  late _BonusSortOrder _sortOrder;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selectedIds = Set<String>.from(widget.initialSelectedIds);
    _sortOrder = widget.initialSortOrder;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF121317) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);
    final inputBg =
        isDark ? const Color(0xFF1A1B21) : const Color(0xFFF3F4F6);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    final filteredList = _query.trim().isEmpty
        ? widget.allBonuses
        : widget.allBonuses.where((b) {
            final q = _query.trim().toLowerCase();
            return b.partnerName.toLowerCase().contains(q) ||
                b.categoryName.toLowerCase().contains(q);
          }).toList();

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 14),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF3F3F46)
                      : const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Başlıq + Sıfırla
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('bonuses_filter_title'),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (_selectedIds.isNotEmpty ||
                        _sortOrder != _BonusSortOrder.highestFirst)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _selectedIds.clear();
                            _sortOrder = _BonusSortOrder.highestFirst;
                          });
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.base,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(
                          tr('bonuses_clear_filter'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Sıralama çipləri
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _SortChip(
                        label: tr('bonuses_sort_highest'),
                        selected: _sortOrder == _BonusSortOrder.highestFirst,
                        isDark: isDark,
                        onTap: () => setState(
                          () => _sortOrder = _BonusSortOrder.highestFirst,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SortChip(
                        label: tr('bonuses_sort_lowest'),
                        selected: _sortOrder == _BonusSortOrder.lowestFirst,
                        isDark: isDark,
                        onTap: () => setState(
                          () => _sortOrder = _BonusSortOrder.lowestFirst,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SortChip(
                        label: tr('bonuses_sort_name'),
                        selected: _sortOrder == _BonusSortOrder.nameAsc,
                        isDark: isDark,
                        onTap: () => setState(
                          () => _sortOrder = _BonusSortOrder.nameAsc,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Axtarış qutusu
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: borderColor),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: secondaryTextColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          style: TextStyle(fontSize: 14, color: textColor),
                          decoration: InputDecoration(
                            hintText: tr('bonuses_filter_search_hint'),
                            hintStyle: TextStyle(
                              fontSize: 14,
                              color: secondaryTextColor,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: secondaryTextColor,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Tərəfdaş siyahısı
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  itemCount: filteredList.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = filteredList[index];
                    final selected = _selectedIds.contains(item.partnerId);

                    return InkWell(
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _selectedIds.remove(item.partnerId);
                          } else {
                            _selectedIds.add(item.partnerId);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(15),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.base.withValues(
                                  alpha: isDark ? 0.14 : 0.06,
                                )
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.03)
                                  : const Color(0xFFF9FAFB)),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: selected ? AppColors.base : borderColor,
                            width: selected ? 1.3 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: item.accentColor.withValues(
                                  alpha: isDark ? 0.18 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                item.icon,
                                size: 19,
                                color: item.accentColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.partnerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                  Text(
                                    item.categoryName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              item.formattedAmount,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.base
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.base
                                      : secondaryTextColor
                                          .withValues(alpha: 0.45),
                                  width: 1.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: selected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Tətbiq et düyməsi
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop(
                        _BonusFilterResult(
                          selectedPartnerIds: _selectedIds,
                          sortOrder: _sortOrder,
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.base,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _selectedIds.isEmpty
                          ? tr('bonuses_filter_apply')
                          : '${tr('bonuses_filter_apply')} (${_selectedIds.length})',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? AppColors.base
        : (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : const Color(0xFFE5E7EB));

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.base.withValues(alpha: isDark ? 0.20 : 0.10)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF3F4F6)),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? (isDark ? const Color(0xFFFCA5A5) : AppColors.base)
                : (isDark ? const Color(0xFFD4D4D8) : const Color(0xFF4B5563)),
          ),
        ),
      ),
    );
  }
}

class _PartnerBonusDetailSheet extends StatelessWidget {
  const _PartnerBonusDetailSheet({
    required this.item,
    required this.grandTotal,
  });

  final PartnerBonus item;
  final double grandTotal;

  static Future<void> show(
    BuildContext context, {
    required PartnerBonus item,
    required double grandTotal,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _PartnerBonusDetailSheet(
        item: item,
        grandTotal: grandTotal,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF141519) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF6B7280);
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.09) : const Color(0xFFE5E7EB);
    final sharePercent = grandTotal > 0
        ? ((item.bonusAmount / grandTotal) * 100).round()
        : 0;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF3F3F46)
                      : const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: item.accentColor.withValues(
                    alpha: isDark ? 0.18 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: item.accentColor.withValues(alpha: 0.35),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(item.icon, size: 30, color: item.accentColor),
              ),
              const SizedBox(height: 14),
              Text(
                item.partnerName,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.categoryName,
                style: TextStyle(fontSize: 13.5, color: secondaryTextColor),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('bonuses_available_label'),
                          style: TextStyle(
                            fontSize: 12,
                            color: secondaryTextColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.formattedAmount,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: textColor,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: item.accentColor.withValues(
                          alpha: isDark ? 0.18 : 0.12,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$sharePercent%',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: item.accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                tr('bonuses_partner_spend_hint', {'partner': item.partnerName}),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: secondaryTextColor,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.base,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    tr('common_close'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
