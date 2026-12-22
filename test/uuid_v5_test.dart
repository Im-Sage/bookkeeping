import 'package:bookkeeping/core/utils/uuid_v5.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generates valid deterministic RFC 4122 UUID v5 values', () {
    final first = UuidV5.legacyCategoryUuid(userId: 'user-1', legacyId: 42);
    final second = UuidV5.legacyCategoryUuid(userId: 'user-1', legacyId: 42);
    final other = UuidV5.legacyCategoryUuid(userId: 'user-1', legacyId: 43);

    expect(first, second);
    expect(first, isNot(other));
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(first),
      isTrue,
    );
  });

  test('legacyTransactionUuid depends on userId, legacyId and createdAt only', () {
    final a = UuidV5.legacyTransactionUuid(
      userId: 'u1',
      legacyId: 7,
      createdAt: '2026-07-11T12:01:00.000',
    );
    final b = UuidV5.legacyTransactionUuid(
      userId: 'u1',
      legacyId: 7,
      createdAt: '2026-07-11T12:01:00.000',
    );
    final c = UuidV5.legacyTransactionUuid(
      userId: 'u1',
      legacyId: 7,
      createdAt: '2026-07-11T12:02:00.000',
    );
    final d = UuidV5.legacyTransactionUuid(
      userId: 'u2',
      legacyId: 7,
      createdAt: '2026-07-11T12:01:00.000',
    );

    expect(a, b);
    expect(a, isNot(c));
    expect(a, isNot(d));
  });
}
