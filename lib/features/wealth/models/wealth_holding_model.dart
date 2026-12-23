import '../../../core/utils/money_utils.dart';

class WealthProductTypes {
  WealthProductTypes._();

  static const String fixedDeposit = 'fixed_deposit';
  static const String cd = 'cd';
  static const String navWealth = 'nav_wealth';
  static const String liquidWealth = 'liquid_wealth';

  static const List<String> depositTypes = [fixedDeposit, cd];
  static const List<String> wealthTypes = [navWealth, liquidWealth];
  static const List<String> all = [
    fixedDeposit,
    cd,
    navWealth,
    liquidWealth,
  ];

  static bool isDeposit(String type) => type == fixedDeposit || type == cd;
  static bool isWealth(String type) =>
      type == navWealth || type == liquidWealth;

  static String label(String type) {
    switch (type) {
      case fixedDeposit:
        return '定期存款';
      case cd:
        return '大额存单';
      case navWealth:
        return '净值型理财';
      case liquidWealth:
        return '活期理财';
      default:
        return type;
    }
  }
}

class WealthHoldingStatuses {
  WealthHoldingStatuses._();

  static const String active = 'active';
  static const String matured = 'matured';
  static const String redeemed = 'redeemed';

  static String label(String status) {
    switch (status) {
      case active:
        return '持有中';
      case matured:
        return '已到期';
      case redeemed:
        return '已赎回';
      default:
        return status;
    }
  }
}

enum MaturityAlertLevel { overdue, within7Days, within30Days, normal, none }

class WealthHoldingModel {
  const WealthHoldingModel({
    required this.id,
    required this.accountId,
    this.accountName,
    this.bankName,
    required this.productName,
    required this.productType,
    required this.principalCents,
    required this.currentValueCents,
    this.annualRateBps,
    this.startDate,
    this.maturityDate,
    this.status = WealthHoldingStatuses.active,
    this.lastCalibratedAt,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  final String id;
  final String accountId;
  final String? accountName;
  final String? bankName;
  final String productName;
  final String productType;
  final int principalCents;
  final int currentValueCents;
  final int? annualRateBps;
  final DateTime? startDate;
  final DateTime? maturityDate;
  final String status;
  final DateTime? lastCalibratedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  /// True when the holding is still unredeemed (`active` or `matured`).
  bool get isActive =>
      !isDeleted &&
      (status == WealthHoldingStatuses.active ||
          status == WealthHoldingStatuses.matured);
  bool get isDeposit => WealthProductTypes.isDeposit(productType);
  bool get isWealth => WealthProductTypes.isWealth(productType);
  int get totalReturnCents => currentValueCents - principalCents;

  String get accountDisplayName {
    final bank = bankName?.trim();
    final name = accountName?.trim();
    if (name == null || name.isEmpty) return bank ?? '未命名账户';
    if (bank == null || bank.isEmpty) return name;
    return '$bank · $name';
  }

  /// Accrued simple interest estimated for active fixed deposits / CDs.
  int accruedInterestCents({DateTime? asOf}) {
    if (!isActive || !isDeposit) return 0;
    final rate = annualRateBps;
    final start = startDate;
    if (rate == null || rate <= 0 || start == null) return 0;
    return calculateAccruedInterestCents(
      principalCents: principalCents,
      annualRateBps: rate,
      startDate: start,
      maturityDate: maturityDate,
      asOf: asOf,
    );
  }

  /// Full-term simple interest when both rate and dates are provided.
  int expectedMaturityInterestCents() {
    final rate = annualRateBps;
    final start = startDate;
    final maturity = maturityDate;
    if (rate == null || rate <= 0 || start == null || maturity == null) {
      return 0;
    }
    return calculateAccruedInterestCents(
      principalCents: principalCents,
      annualRateBps: rate,
      startDate: start,
      maturityDate: maturity,
      asOf: maturity,
    );
  }

  /// Elapsed days / total term days, clamped to `[0.0, 1.0]`.
  double? termProgress({DateTime? asOf}) {
    final start = startDate;
    final maturity = maturityDate;
    if (start == null || maturity == null) return null;
    final startUtc = DateTime.utc(start.year, start.month, start.day);
    final matUtc = DateTime.utc(maturity.year, maturity.month, maturity.day);
    final totalDays = matUtc.difference(startUtc).inDays;
    if (totalDays <= 0) return null;
    final ref = asOf ?? DateTime.now();
    final todayUtc = DateTime.utc(ref.year, ref.month, ref.day);
    final elapsed = todayUtc.difference(startUtc).inDays;
    return (elapsed / totalDays).clamp(0.0, 1.0);
  }

  int? elapsedDays({DateTime? asOf}) {
    final start = startDate;
    if (start == null) return null;
    final startUtc = DateTime.utc(start.year, start.month, start.day);
    final ref = asOf ?? DateTime.now();
    final todayUtc = DateTime.utc(ref.year, ref.month, ref.day);
    final diff = todayUtc.difference(startUtc).inDays;
    if (diff <= 0) return 0;
    final total = totalTermDays();
    if (total != null && diff > total) return total;
    return diff;
  }

  int? totalTermDays() {
    final start = startDate;
    final maturity = maturityDate;
    if (start == null || maturity == null) return null;
    final startUtc = DateTime.utc(start.year, start.month, start.day);
    final matUtc = DateTime.utc(maturity.year, maturity.month, maturity.day);
    final diff = matUtc.difference(startUtc).inDays;
    return diff > 0 ? diff : null;
  }

  /// Calendar days remaining until maturity (`< 0` means overdue).
  int? daysUntilMaturity({DateTime? asOf}) {
    final maturity = maturityDate;
    if (maturity == null) return null;
    final matUtc = DateTime.utc(maturity.year, maturity.month, maturity.day);
    final ref = asOf ?? DateTime.now();
    final todayUtc = DateTime.utc(ref.year, ref.month, ref.day);
    return matUtc.difference(todayUtc).inDays;
  }

  MaturityAlertLevel maturityAlertLevel({DateTime? asOf}) {
    if (!isActive || maturityDate == null) return MaturityAlertLevel.none;
    final days = daysUntilMaturity(asOf: asOf)!;
    if (days < 0) return MaturityAlertLevel.overdue;
    if (days <= 7) return MaturityAlertLevel.within7Days;
    if (days <= 30) return MaturityAlertLevel.within30Days;
    return MaturityAlertLevel.normal;
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    final parsed = DateTime.parse(raw);
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  factory WealthHoldingModel.fromMap(Map<String, Object?> map) {
    final account = map['account'];
    final accountName = account is Map ? account['name'] as String? : null;
    final bankName = account is Map ? account['bank_name'] as String? : null;
    final rawCalibrated = map['last_calibrated_at'] as String?;

    return WealthHoldingModel(
      id: map['id'] as String,
      accountId: map['account_id'] as String,
      accountName: accountName,
      bankName: bankName,
      productName: map['product_name'] as String,
      productType: map['product_type'] as String,
      principalCents: (map['principal_cents'] as num).toInt(),
      currentValueCents: (map['current_value_cents'] as num).toInt(),
      annualRateBps: (map['annual_rate_bps'] as num?)?.toInt(),
      startDate: _parseDate(map['start_date']),
      maturityDate: _parseDate(map['maturity_date']),
      status: map['status'] as String? ?? WealthHoldingStatuses.active,
      lastCalibratedAt: rawCalibrated == null
          ? null
          : DateTime.parse(rawCalibrated).toLocal(),
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toLocal(),
      isDeleted: map['is_deleted'] as bool? ?? false,
    );
  }
}

class CalibrationDraftItem {
  const CalibrationDraftItem({
    required this.holdingId,
    required this.newValueCents,
    this.note,
  });

  final String holdingId;
  final int newValueCents;
  final String? note;

  Map<String, Object?> toJson() => {
    'holding_id': holdingId,
    'new_value_cents': newValueCents,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

class BatchCalibrationResult {
  const BatchCalibrationResult({
    required this.calibratedCount,
    required this.adjustedCount,
  });

  final int calibratedCount;
  final int adjustedCount;

  factory BatchCalibrationResult.fromMap(Map<String, Object?> map) =>
      BatchCalibrationResult(
        calibratedCount: (map['calibrated_count'] as num?)?.toInt() ?? 0,
        adjustedCount: (map['adjusted_count'] as num?)?.toInt() ?? 0,
      );
}
