class AssetSnapshotModel {
  const AssetSnapshotModel({
    required this.id,
    required this.snapshotDate,
    required this.totalAssetsCents,
    required this.totalLiabilitiesCents,
    required this.netWorthCents,
    required this.liquidAssetsCents,
    required this.wealthAssetsCents,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final DateTime snapshotDate;
  final int totalAssetsCents;
  final int totalLiabilitiesCents;
  final int netWorthCents;
  final int liquidAssetsCents;
  final int wealthAssetsCents;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory AssetSnapshotModel.fromMap(Map<String, Object?> map) {
    final parsedDate = DateTime.parse(map['snapshot_date'] as String);
    return AssetSnapshotModel(
      id: map['id'] as String,
      snapshotDate: DateTime(parsedDate.year, parsedDate.month, parsedDate.day),
      totalAssetsCents: (map['total_assets_cents'] as num).toInt(),
      totalLiabilitiesCents: (map['total_liabilities_cents'] as num).toInt(),
      netWorthCents: (map['net_worth_cents'] as num).toInt(),
      liquidAssetsCents: (map['liquid_assets_cents'] as num).toInt(),
      wealthAssetsCents: (map['wealth_assets_cents'] as num).toInt(),
      createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toLocal(),
    );
  }
}

class AssetSlice {
  const AssetSlice({required this.label, required this.cents});

  final String label;
  final int cents;
}
