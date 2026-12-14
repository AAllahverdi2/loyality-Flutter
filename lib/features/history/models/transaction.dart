enum TransactionType { earn, spend, discount }

class Transaction {
  const Transaction({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.date,
    required this.type,
    this.secondaryAmount,
    this.spentBonus,
    this.earnedBonus,
  });

  final String id;
  final String title;
  final String subtitle;
  final String amount;
  final String date;
  final TransactionType type;
  final String? secondaryAmount;
  final double? spentBonus;
  final double? earnedBonus;
}
