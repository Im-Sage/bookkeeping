import 'package:bookkeeping/core/supabase/supabase_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SupabaseConfig.validateCredentials', () {
    test('rejects missing url or key', () {
      expect(
        SupabaseConfig.validateCredentials(url: '', publishableKey: 'abc'),
        isNotNull,
      );
      expect(
        SupabaseConfig.validateCredentials(
          url: 'https://example.supabase.co',
          publishableKey: '   ',
        ),
        isNotNull,
      );
    });

    test('rejects malformed URL', () {
      expect(
        SupabaseConfig.validateCredentials(
          url: 'not-a-url',
          publishableKey: 'sb_publishable_123',
        ),
        isNotNull,
      );
    });

    test('rejects sb_secret_ keys on client', () {
      expect(
        SupabaseConfig.validateCredentials(
          url: 'https://example.supabase.co',
          publishableKey: 'sb_secret_do_not_use',
        ),
        contains('sb_secret_'),
      );
    });

    test('accepts valid URL and publishable key', () {
      expect(
        SupabaseConfig.validateCredentials(
          url: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_valid_key',
        ),
        isNull,
      );
    });
  });
}
