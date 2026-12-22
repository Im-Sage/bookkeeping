import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Pure Dart RFC 4122 UUID v5 (SHA-1) helper for deterministic IDs.
class UuidV5 {
  UuidV5._();

  /// Project-scoped namespace UUID (randomly generated constant, never change
  /// after release so legacy imports stay idempotent forever).
  static const String bookkeepingNamespace =
      '9c4f2b8a-6d1e-4e7a-a3c5-1f8b2d4e6a90';

  static String generate(String name, {String namespace = bookkeepingNamespace}) {
    final nsBytes = _parseUuid(namespace);
    final nameBytes = utf8.encode(name);
    final buffer = BytesBuilder(copy: false)
      ..add(nsBytes)
      ..add(nameBytes);
    final digest = sha1.convert(buffer.toBytes()).bytes;
    final bytes = Uint8List.fromList(digest.sublist(0, 16));
    // Version 5 (0101xxxx)
    bytes[6] = (bytes[6] & 0x0f) | 0x50;
    // RFC 4122 variant (10xxxxxx)
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    return _formatUuid(bytes);
  }

  /// Deterministic UUID for a legacy SQLite category row.
  static String legacyCategoryUuid({
    required String userId,
    required int legacyId,
  }) => generate('$userId:category:$legacyId');

  /// Deterministic UUID for a legacy SQLite transaction row.
  ///
  /// Intentionally excludes `exported_at` so re-exporting and re-importing the
  /// same local database remains strictly idempotent.
  static String legacyTransactionUuid({
    required String userId,
    required int legacyId,
    required String createdAt,
  }) => generate('$userId:tx:$legacyId:${createdAt.trim()}');

  static Uint8List _parseUuid(String uuid) {
    final hex = uuid.replaceAll('-', '');
    if (hex.length != 32) {
      throw ArgumentError.value(uuid, 'uuid', 'Invalid UUID string');
    }
    final out = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static String _formatUuid(Uint8List b) {
    String hex(int start, int end) {
      final sb = StringBuffer();
      for (var i = start; i < end; i++) {
        sb.write(b[i].toRadixString(16).padLeft(2, '0'));
      }
      return sb.toString();
    }

    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }
}
