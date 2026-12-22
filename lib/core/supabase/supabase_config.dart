import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseInitResult {
  const SupabaseInitResult._({required this.isReady, this.errorMessage});

  const SupabaseInitResult.ready() : this._(isReady: true);

  const SupabaseInitResult.unavailable(String message)
    : this._(isReady: false, errorMessage: message);

  final bool isReady;
  final String? errorMessage;
}

/// Reads Supabase configuration strictly from `--dart-define` /
/// `--dart-define-from-file` and initializes `supabase_flutter`.
///
/// Never hardcode project URLs or keys in source code.
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool _initialized = false;

  static bool get isInitialized => _initialized;

  static SupabaseClient get client {
    if (!_initialized) {
      throw StateError('Supabase 尚未初始化，请先通过 --dart-define-from-file=.env 注入配置。');
    }
    return Supabase.instance.client;
  }

  static String? validateCredentials({
    required String url,
    required String publishableKey,
  }) {
    final trimmedUrl = url.trim();
    final trimmedKey = publishableKey.trim();
    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return '缺少 SUPABASE_URL 或 SUPABASE_PUBLISHABLE_KEY。\n'
          '请复制 .env.example 为 .env 并填入项目配置，随后使用：\n'
          'flutter run --dart-define-from-file=.env';
    }
    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      return 'SUPABASE_URL 格式无效：$trimmedUrl';
    }
    if (trimmedKey.startsWith('sb_secret_')) {
      return '安全拦截：严禁在客户端使用 sb_secret_ 密钥，请改用 publishable key。';
    }
    return null;
  }

  static Future<SupabaseInitResult> initialize() async {
    if (_initialized) return const SupabaseInitResult.ready();
    final validationError = validateCredentials(
      url: url,
      publishableKey: publishableKey,
    );
    if (validationError != null) {
      return SupabaseInitResult.unavailable(validationError);
    }
    try {
      await Supabase.initialize(
        url: url.trim(),
        publishableKey: publishableKey.trim(),
      );
      _initialized = true;
      return const SupabaseInitResult.ready();
    } catch (error) {
      return SupabaseInitResult.unavailable('Supabase 初始化失败：$error');
    }
  }
}
