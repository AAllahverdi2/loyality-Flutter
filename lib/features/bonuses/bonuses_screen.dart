import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/models/lookup_item.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/widgets/remote_image.dart';
import 'package:loyallig_flutter/features/bonuses/models/partner_bonus.dart';
import 'package:loyallig_flutter/features/history/services/wallet_service.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

class BonusesScreen extends StatefulWidget {
  const BonusesScreen({super.key});

  @override
  State<BonusesScreen> createState() => _BonusesScreenState();
}

class _BonusesScreenState extends State<BonusesScreen> {
  static const String _defaultSortBy = 'HighestBonus';

  final WalletService _walletService = WalletService();

  WalletPartnerBalancesResponse? _data;
  List<PartnerBonus> _allPartners = const [];
  final Map<String, String> _partnerNamesById = {};
  List<LookupItem> _sortOptions = const [];

  final Set<String> _selectedPartnerIds = {};
  String _searchQuery = '';
  String _sortBy = _defaultSortBy;

  bool _loading = true;
  bool _filtering = false;
  String? _errorMessage;
  int _requestToken = 0;

  bool get _isContentFiltered =>
      _selectedPartnerIds.isNotEmpty || _searchQuery.trim().isNotEmpty;

  bool get _hasActiveFilters => _isContentFiltered || _sortBy != _defaultSortBy;

  int get _activeBadgeCount {
    var count = _selectedPartnerIds.length;
    if (_searchQuery.trim().isNotEmpty) count += 1;
    return count;
  }

  @override
  void initState() {
    super.initState();
    final cached = WalletService.cachedPartnerBonuses;
    if (cached != null) {
      _data = cached;
      _allPartners = cached.partnerBalances;
      for (final p in cached.partnerBalances) {
        if (p.partnerId.isNotEmpty && p.partnerName.isNotEmpty) {
          _partnerNamesById[p.partnerId] = p.partnerName;
        }
      }
      _loading = false;
    }
    AppLocalizations.languageNotifier.addListener(_onLanguageChanged);
    _loadInitial(silent: cached != null);
  }

  @override
  void dispose() {
    AppLocalizations.languageNotifier.removeListener(_onLanguageChanged);
    super.dispose();
  }

  void _onLanguageChanged() {
    if (!mounted) return;
    _loadInitial(silent: _data != null, forceLookupRefresh: true);
  }

  Future<void> _loadInitial({
    bool silent = false,
    bool forceLookupRefresh = false,
  }) async {
    final token = ++_requestToken;
    if (!silent) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      final results = await Future.wait<dynamic>([
        _walletService.getPartnerBalanceSortOptions(
          forceRefresh: forceLookupRefresh,
        ),
        _walletService.getMyPartnerBonuses(
          partnerIds: _selectedPartnerIds.toList(),
          search: _searchQuery,
          sortBy: _sortBy,
        ),
        if (_isContentFiltered)
          _walletService.getMyPartnerBonuses(sortBy: _defaultSortBy),
      ]);

      if (!mounted || token != _requestToken) return;

      final sortOpts = results[0] as List<LookupItem>;
      final mainRes = results[1] as WalletPartnerBalancesResponse;
      final unfilteredRes = results.length > 2
          ? results[2] as WalletPartnerBalancesResponse
          : mainRes;

      for (final p in unfilteredRes.partnerBalances) {
        if (p.partnerId.isNotEmpty && p.partnerName.isNotEmpty) {
          _partnerNamesById[p.partnerId] = p.partnerName;
        }
      }
      for (final p in mainRes.partnerBalances) {
        if (p.partnerId.isNotEmpty && p.partnerName.isNotEmpty) {
          _partnerNamesById[p.partnerId] = p.partnerName;
        }
      }

      setState(() {
        _sortOptions = sortOpts;
        _data = mainRes;
        _allPartners = unfilteredRes.partnerBalances;
        _loading = false;
        _filtering = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted || token != _requestToken) return;
      setState(() {
        _loading = false;
        _filtering = false;
        if (_data == null) {
          _errorMessage = ProfileService.extractErrorMessage(
            e,
            tr('bonuses_load_error'),
          );
        }
      });
    }
  }

  Future<void> _applyFiltersAndFetch() async {
    final token = ++_requestToken;
    setState(() {
      _filtering = true;
      _errorMessage = null;
    });

    try {
      final res = await _walletService.getMyPartnerBonuses(
        partnerIds: _selectedPartnerIds.toList(),
        search: _searchQuery,
        sortBy: _sortBy,
      );
      if (!mounted || token != _requestToken) return;

      for (final p in res.partnerBalances) {
        if (p.partnerId.isNotEmpty && p.partnerName.isNotEmpty) {
          _partnerNamesById[p.partnerId] = p.partnerName;
        }
      }

      setState(() {
        _data = res;
        if (!_isContentFiltered) {
          _allPartners = res.partnerBalances;
        }
        _filtering = false;
      });
    } catch (e) {
      if (!mounted || token != _requestToken) return;
      setState(() => _filtering = false);
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              ProfileService.extractErrorMessage(e, tr('bonuses_load_error')),
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
    }
  }

  Future<void> _openFilterSheet() async {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
    final options = _sortOptions.isNotEmpty
        ? _sortOptions
        : WalletService.defaultSortOptions();

    final partnersForModal = _allPartners.isNotEmpty
        ? _allPartners
        : (_data?.partnerBalances ?? const <PartnerBonus>[]);

    final result = await _PartnerBonusFilterSheet.show(
      context,
      walletService: _walletService,
      allBonuses: partnersForModal,
      sortOptions: options,
      selectedPartnerIds: _selectedPartnerIds,
      initialSearch: _searchQuery,
      sortBy: _sortBy,
    );
    if (result == null || !mounted) return;

    for (final entry in result.knownPartnerNames.entries) {
      _partnerNamesById[entry.key] = entry.value;
    }

    setState(() {
      _selectedPartnerIds
        ..clear()
        ..addAll(result.selectedPartnerIds);
      _searchQuery = result.searchQuery;
      _sortBy = result.sortBy;
    });
    await _applyFiltersAndFetch();
  }

  void _removePartnerFilter(String partnerId) {
    setState(() => _selectedPartnerIds.remove(partnerId));
    unawaited(_applyFiltersAndFetch());
  }

  void _clearSearchFilter() {
    setState(() => _searchQuery = '');
    unawaited(_applyFiltersAndFetch());
  }

  void _clearAllFilters() {
    setState(() {
      _selectedPartnerIds.clear();
      _searchQuery = '';
      _sortBy = _defaultSortBy;
    });
    unawaited(_applyFiltersAndFetch());
  }

  void _openBonusDetailSheet(PartnerBonus item, double grandTotal) {
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
    _PartnerBonusDetailSheet.show(context, item: item, grandTotal: grandTotal);
  }

  String _sortLabelFor(String sortValue) {
    for (final opt in _sortOptions) {
      if (opt.value.toLowerCase() == sortValue.toLowerCase()) {
        return opt.label;
      }
    }
    switch (sortValue) {
      case 'LowestBonus':
        return tr('bonuses_sort_lowest');
      case 'NameAsc':
        return tr('bonuses_sort_name');
      default:
        return tr('bonuses_sort_highest');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark
        ? const Color(0xFF000000)
        : const Color(0xFFF6F7F9);
    final cardBg = isDark ? const Color(0xFF141519) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE5E7EB);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF6B7280);

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        bottom: false,
        child: _loading && _data == null
            ? _buildInitialLoading(
                textColor: textColor,
                cardBg: cardBg,
                borderColor: borderColor,
                isDark: isDark,
              )
            : _errorMessage != null && _data == null
            ? _buildErrorState(
                isDark: isDark,
                cardBg: cardBg,
                borderColor: borderColor,
                textColor: textColor,
                secondaryTextColor: secondaryTextColor,
              )
            : _buildContent(
                isDark: isDark,
                cardBg: cardBg,
                borderColor: borderColor,
                textColor: textColor,
                secondaryTextColor: secondaryTextColor,
              ),
      ),
    );
  }

  Widget _buildInitialLoading({
    required Color textColor,
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: borderColor),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.tune_rounded, size: 20, color: textColor),
              ),
            ],
          ),
        ),
        const Expanded(
          child: Center(
            child: CircularProgressIndicator(color: AppColors.base),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorState({
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Text(
            tr('bonuses_title'),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: textColor,
              letterSpacing: -0.5,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 40,
                      color: AppColors.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: secondaryTextColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => _loadInitial(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.base,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(tr('common_retry')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent({
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    final currentData = _data ?? WalletPartnerBalancesResponse.empty;
    final items = currentData.partnerBalances;
    final totalCoinBalance = currentData.totalCoinBalance;
    final totalPartnerCount = currentData.totalPartnerCount;
    final filteredCoinBalance = currentData.coinBalance;
    final filteredPartnerCount = currentData.partnerCount;
    final heroDistributionItems = _allPartners.isNotEmpty
        ? _allPartners
        : items;
    final badgeCount = _activeBadgeCount;

    return RefreshIndicator(
      color: AppColors.base,
      onRefresh: () => _loadInitial(silent: true),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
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
                                    child: badgeCount > 0
                                        ? Text(
                                            '$badgeCount',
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

                  // Yuxarı kart (filtrdən asılı deyil): totalCoinBalance & totalPartnerCount
                  _TotalBonusesHeroCard(
                    totalCoinBalance: totalCoinBalance,
                    totalPartnerCount: totalPartnerCount,
                    distributionItems: heroDistributionItems,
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
                          if (_searchQuery.trim().isNotEmpty)
                            _ActiveFilterPill(
                              label: '"${_searchQuery.trim()}"',
                              icon: Icons.search_rounded,
                              isDark: isDark,
                              onRemove: _clearSearchFilter,
                            ),
                          ..._selectedPartnerIds.map(
                            (id) => _ActiveFilterPill(
                              label: _partnerNamesById[id] ?? id,
                              isDark: isDark,
                              onRemove: () => _removePartnerFilter(id),
                            ),
                          ),
                          if (_sortBy != _defaultSortBy)
                            _ActiveFilterPill(
                              label: _sortLabelFor(_sortBy),
                              icon: Icons.swap_vert_rounded,
                              isDark: isDark,
                              onRemove: () {
                                setState(() => _sortBy = _defaultSortBy);
                                unawaited(_applyFiltersAndFetch());
                              },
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

                  // Siyahı başlığı (filtrə uyğun): coinBalance & partnerCount
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                tr('bonuses_by_partners').toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7,
                                  color: secondaryTextColor,
                                ),
                              ),
                            ),
                            if (_filtering) ...[
                              const SizedBox(width: 8),
                              const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: AppColors.base,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _isContentFiltered
                              ? AppColors.base.withValues(
                                  alpha: isDark ? 0.16 : 0.10,
                                )
                              : (isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : const Color(0xFFE5E7EB)
                                          .withValues(alpha: 0.7)),
                          borderRadius: BorderRadius.circular(999),
                          border: _isContentFiltered
                              ? Border.all(
                                  color: AppColors.base.withValues(alpha: 0.30),
                                )
                              : null,
                        ),
                        child: Text(
                          _isContentFiltered
                              ? '${filteredCoinBalance.toString()} • ${tr('bonuses_partner_count', {'count': '$filteredPartnerCount'})}'
                              : tr('bonuses_partner_count', {
                                  'count': '$filteredPartnerCount',
                                }),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _isContentFiltered
                                ? (isDark
                                      ? const Color(0xFFFCA5A5)
                                      : AppColors.base)
                                : secondaryTextColor,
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
          if (items.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              sliver: SliverToBoxAdapter(
                child: _EmptyBonusesCard(
                  isDark: isDark,
                  hasActiveFilters: _hasActiveFilters,
                  onReset: _clearAllFilters,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final share = totalCoinBalance > 0
                      ? (item.bonusAmount / totalCoinBalance).clamp(0.06, 1.0)
                      : 0.0;
                  return _PartnerBonusCard(
                    item: item,
                    shareRatio: share,
                    isDark: isDark,
                    onTap: () => _openBonusDetailSheet(item, totalCoinBalance),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ActiveFilterPill extends StatelessWidget {
  const _ActiveFilterPill({
    required this.label,
    required this.isDark,
    required this.onRemove,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool isDark;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Container(
        padding: const EdgeInsets.only(left: 11, right: 6),
        decoration: BoxDecoration(
          color: AppColors.base.withValues(alpha: isDark ? 0.16 : 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.base.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13.5,
                color: isDark ? const Color(0xFFFCA5A5) : AppColors.base,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFFFCA5A5) : AppColors.dark,
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: isDark ? const Color(0xFFF87171) : AppColors.base,
                ),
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
    required this.totalCoinBalance,
    required this.totalPartnerCount,
    required this.distributionItems,
    required this.isDark,
  });

  final double totalCoinBalance;
  final int totalPartnerCount;
  final List<PartnerBonus> distributionItems;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final parts = totalCoinBalance.toString().split('.');
    final wholePart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
    final nonZeroItems = distributionItems
        .where((e) => e.bonusAmount > 0)
        .toList();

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
            colors: [Color(0xFF333947), Color(0xFF151821), Color(0xFF0A0B0F)],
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
                                  color: AppColors.base.withValues(alpha: 0.42),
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
                              tr('bonuses_total_label'),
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
                              'count': '$totalPartnerCount',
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
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Tərəfdaş paylarını göstərən zərif çoxrəngli xətt
                    if (nonZeroItems.isNotEmpty && totalCoinBalance > 0) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 5,
                          child: Row(
                            children: [
                              for (var i = 0; i < nonZeroItems.length; i++) ...[
                                Expanded(
                                  flex: (nonZeroItems[i].bonusAmount * 100)
                                      .round()
                                      .clamp(1, 100000),
                                  child: Container(
                                    color: nonZeroItems[i].accentColor,
                                  ),
                                ),
                                if (i < nonZeroItems.length - 1)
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
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFEAECEF);
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF6B7280);
    final progressTrack = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : const Color(0xFFF1F5F9);

    final lastActivity = item.lastActivityLabel;
    final subtitleParts = <String>[
      if (item.categoryName.isNotEmpty) item.categoryName,
      if (lastActivity != null && lastActivity.isNotEmpty) lastActivity,
    ];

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
                      _PartnerLogoAvatar(
                        item: item,
                        size: 50,
                        borderRadius: 15,
                        iconSize: 24,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 13),

                      // Tərəfdaş adı + kateqoriya + son aktivlik + pay xətti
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
                            if (subtitleParts.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                subtitleParts.join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: secondaryTextColor,
                                ),
                              ),
                            ],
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
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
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

class _PartnerLogoAvatar extends StatelessWidget {
  const _PartnerLogoAvatar({
    required this.item,
    required this.size,
    required this.borderRadius,
    required this.iconSize,
    required this.isDark,
  });

  final PartnerBonus item;
  final double size;
  final double borderRadius;
  final double iconSize;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final logoUrl = item.logoUrl;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: item.accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: item.accentColor.withValues(alpha: isDark ? 0.34 : 0.22),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: (logoUrl != null && logoUrl.isNotEmpty)
          ? RemoteImage(
              url: logoUrl,
              headers: ApiClient.instance.authHeaders,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_) =>
                  Icon(item.icon, size: iconSize, color: item.accentColor),
            )
          : Icon(item.icon, size: iconSize, color: item.accentColor),
    );
  }
}

class _EmptyBonusesCard extends StatelessWidget {
  const _EmptyBonusesCard({
    required this.isDark,
    required this.hasActiveFilters,
    required this.onReset,
  });

  final bool isDark;
  final bool hasActiveFilters;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF6B7280);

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
            hasActiveFilters
                ? tr('bonuses_empty_title')
                : tr('bonuses_no_bonuses_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
          if (!hasActiveFilters) ...[
            const SizedBox(height: 6),
            Text(
              tr('bonuses_no_bonuses_desc'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: secondaryTextColor,
              ),
            ),
          ],
          if (hasActiveFilters) ...[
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
        ],
      ),
    );
  }
}

class _BonusFilterResult {
  const _BonusFilterResult({
    required this.selectedPartnerIds,
    required this.searchQuery,
    required this.sortBy,
    required this.knownPartnerNames,
  });

  final Set<String> selectedPartnerIds;
  final String searchQuery;
  final String sortBy;
  final Map<String, String> knownPartnerNames;
}

class _PartnerBonusFilterSheet extends StatefulWidget {
  const _PartnerBonusFilterSheet({
    required this.walletService,
    required this.allBonuses,
    required this.sortOptions,
    required this.initialSelectedIds,
    required this.initialSearch,
    required this.initialSortBy,
  });

  final WalletService walletService;
  final List<PartnerBonus> allBonuses;
  final List<LookupItem> sortOptions;
  final Set<String> initialSelectedIds;
  final String initialSearch;
  final String initialSortBy;

  static Future<_BonusFilterResult?> show(
    BuildContext context, {
    required WalletService walletService,
    required List<PartnerBonus> allBonuses,
    required List<LookupItem> sortOptions,
    required Set<String> selectedPartnerIds,
    required String initialSearch,
    required String sortBy,
  }) {
    return showModalBottomSheet<_BonusFilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PartnerBonusFilterSheet(
        walletService: walletService,
        allBonuses: allBonuses,
        sortOptions: sortOptions,
        initialSelectedIds: selectedPartnerIds,
        initialSearch: initialSearch,
        initialSortBy: sortBy,
      ),
    );
  }

  @override
  State<_PartnerBonusFilterSheet> createState() =>
      _PartnerBonusFilterSheetState();
}

class _PartnerBonusFilterSheetState extends State<_PartnerBonusFilterSheet> {
  static const String _defaultSortBy = 'HighestBonus';

  late final TextEditingController _searchController;
  late final Set<String> _selectedIds;
  late String _sortBy;
  late String _query;

  List<PartnerBonus>? _serverSearchResults;
  bool _searchingServer = false;
  Timer? _searchDebounce;
  final Map<String, String> _knownNames = {};

  @override
  void initState() {
    super.initState();
    _selectedIds = Set<String>.from(widget.initialSelectedIds);
    _sortBy = widget.initialSortBy;
    _query = widget.initialSearch;
    _searchController = TextEditingController(text: widget.initialSearch);
    for (final b in widget.allBonuses) {
      if (b.partnerId.isNotEmpty && b.partnerName.isNotEmpty) {
        _knownNames[b.partnerId] = b.partnerName;
      }
    }
    if (_query.trim().isNotEmpty) {
      _triggerServerSearch(_query);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    setState(() {
      _query = val;
      if (val.trim().isEmpty) {
        _serverSearchResults = null;
        _searchingServer = false;
      }
    });

    _searchDebounce?.cancel();
    if (val.trim().isEmpty) return;

    _searchDebounce = Timer(const Duration(milliseconds: 280), () {
      _triggerServerSearch(val);
    });
  }

  Future<void> _triggerServerSearch(String rawQuery) async {
    final clean = rawQuery.trim();
    if (clean.isEmpty) return;

    setState(() => _searchingServer = true);
    try {
      final res = await widget.walletService.getMyPartnerBonuses(
        search: clean,
        sortBy: _sortBy,
      );
      if (!mounted || _query.trim() != clean) return;
      for (final p in res.partnerBalances) {
        if (p.partnerId.isNotEmpty && p.partnerName.isNotEmpty) {
          _knownNames[p.partnerId] = p.partnerName;
        }
      }
      setState(() {
        _serverSearchResults = res.partnerBalances;
        _searchingServer = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchingServer = false);
    }
  }

  List<PartnerBonus> get _visiblePartners {
    List<PartnerBonus> list;
    if (_query.trim().isEmpty) {
      list = List<PartnerBonus>.from(widget.allBonuses);
    } else if (_serverSearchResults != null) {
      list = List<PartnerBonus>.from(_serverSearchResults!);
    } else {
      final q = _query.trim().toLowerCase();
      list = widget.allBonuses.where((b) {
        return b.partnerName.toLowerCase().contains(q) ||
            b.categoryName.toLowerCase().contains(q);
      }).toList();
    }

    switch (_sortBy) {
      case 'LowestBonus':
        list.sort((a, b) => a.bonusAmount.compareTo(b.bonusAmount));
      case 'NameAsc':
        list.sort(
          (a, b) => a.partnerName.toLowerCase().compareTo(
            b.partnerName.toLowerCase(),
          ),
        );
      default:
        list.sort((a, b) => b.bonusAmount.compareTo(a.bonusAmount));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF121317) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF6B7280);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : const Color(0xFFE5E7EB);
    final inputBg = isDark ? const Color(0xFF1A1B21) : const Color(0xFFF3F4F6);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    final filteredList = _visiblePartners;
    final hasModalChanges =
        _selectedIds.isNotEmpty ||
        _query.trim().isNotEmpty ||
        _sortBy != _defaultSortBy;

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
                    if (hasModalChanges)
                      TextButton(
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _searchController.clear();
                          setState(() {
                            _selectedIds.clear();
                            _query = '';
                            _serverSearchResults = null;
                            _searchingServer = false;
                            _sortBy = _defaultSortBy;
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

              // Sıralama çipləri (GET /api/Lookups/walletPartnerBalanceSortOptions)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < widget.sortOptions.length; i++) ...[
                          _SortChip(
                            label: widget.sortOptions[i].label,
                            selected:
                                _sortBy.toLowerCase() ==
                                widget.sortOptions[i].value.toLowerCase(),
                            isDark: isDark,
                            onTap: () => setState(
                              () => _sortBy = widget.sortOptions[i].value,
                            ),
                          ),
                          if (i < widget.sortOptions.length - 1)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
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
                          onChanged: _onSearchChanged,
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
                      if (_searchingServer) ...[
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: AppColors.base,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            setState(() {
                              _query = '';
                              _serverSearchResults = null;
                              _searchingServer = false;
                            });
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
              if (filteredList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: Text(
                    tr('bonuses_empty_title'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: secondaryTextColor,
                    ),
                  ),
                )
              else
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
                              if (item.partnerName.isNotEmpty) {
                                _knownNames[item.partnerId] = item.partnerName;
                              }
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
                              _PartnerLogoAvatar(
                                item: item,
                                size: 38,
                                borderRadius: 11,
                                iconSize: 19,
                                isDark: isDark,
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
                                    if (item.categoryName.isNotEmpty)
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
                                        : secondaryTextColor.withValues(
                                            alpha: 0.45,
                                          ),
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
                      // İstifadəçi konkret tərəfdaş checkbox-ları seçibsə, axtarış mətnini
                      // yalnız modal içi axtarış kimi qəbul edirik; seçməyibsə search kimi tətbiq edirik.
                      final appliedSearch = _selectedIds.isNotEmpty
                          ? ''
                          : _query.trim();
                      Navigator.of(context).pop(
                        _BonusFilterResult(
                          selectedPartnerIds: _selectedIds,
                          searchQuery: appliedSearch,
                          sortBy: _sortBy,
                          knownPartnerNames: _knownNames,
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
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _PartnerBonusDetailSheet(item: item, grandTotal: grandTotal),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF141519) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF111827);
    final secondaryTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF6B7280);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : const Color(0xFFE5E7EB);
    final sharePercent = grandTotal > 0
        ? ((item.bonusAmount / grandTotal) * 100).round()
        : 0;
    final lastActivity = item.lastActivityLabel;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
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
              _PartnerLogoAvatar(
                item: item,
                size: 60,
                borderRadius: 18,
                iconSize: 30,
                isDark: isDark,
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
              if (item.categoryName.isNotEmpty ||
                  (lastActivity != null && lastActivity.isNotEmpty)) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    if (item.categoryName.isNotEmpty) item.categoryName,
                    if (lastActivity != null && lastActivity.isNotEmpty)
                      lastActivity,
                  ].join(' • '),
                  style: TextStyle(fontSize: 13.5, color: secondaryTextColor),
                ),
              ],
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
