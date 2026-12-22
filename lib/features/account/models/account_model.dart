class AccountTypes {
  AccountTypes._();

  static const String cashChecking = 'cash_checking';
  static const String fixedDeposit = 'fixed_deposit';
  static const String wealthProduct = 'wealth_product';
  static const String liability = 'liability';

  static const List<String> all = [
    cashChecking,
    fixedDeposit,
    wealthProduct,
    liability,
  ];

  static String label(String type) {
    switch (type) {
      case cashChecking:
        return '活期现金流';
      case fixedDeposit:
        return '定期存款 / 存单';
      case wealthProduct:
        return '银行理财';
      case liability:
        return '短期负债';
      default:
        return type;
    }
  }

  static bool defaultIsLiquid(String type) => type == cashChecking;

  static bool isWealthManaged(String type) =>
      type == fixedDeposit || type == wealthProduct;
}

class AccountModel {
  const AccountModel({
    required this.id,
    required this.name,
    this.bankName,
    required this.type,
    this.balanceCents = 0,
    this.isLiquid = true,
    this.currency = 'CNY',
    this.sortOrder = 0,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? bankName;
  final String type;
  final int balanceCents;
  final bool isLiquid;
  final String currency;
  final int sortOrder;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isLiability => type == AccountTypes.liability;
  bool get isWealthManaged => AccountTypes.isWealthManaged(type);

  String get displayName {
    final bank = bankName?.trim();
    if (bank == null || bank.isEmpty) return name;
    return '$bank · $name';
  }

  factory AccountModel.fromMap(Map<String, Object?> map) => AccountModel(
    id: map['id'] as String,
    name: map['name'] as String,
    bankName: map['bank_name'] as String?,
    type: map['type'] as String,
    balanceCents: (map['balance_cents'] as num?)?.toInt() ?? 0,
    isLiquid: map['is_liquid'] as bool? ?? true,
    currency: map['currency'] as String? ?? 'CNY',
    sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
    isDeleted: map['is_deleted'] as bool? ?? false,
    createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
    updatedAt: DateTime.parse(map['updated_at'] as String).toLocal(),
  );
}
