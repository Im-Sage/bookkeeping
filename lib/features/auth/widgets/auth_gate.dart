import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_config.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../dashboard/pages/app_shell_page.dart';
import '../pages/login_page.dart';

/// Guards the application behind Supabase email authentication.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.initResult,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final SupabaseInitResult initResult;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  Widget build(BuildContext context) {
    if (!initResult.isReady) {
      return Scaffold(
        appBar: AppBar(title: const Text('轻账本')),
        body: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: '云端配置未就绪',
          subtitle: initResult.errorMessage,
        ),
      );
    }

    final auth = SupabaseConfig.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      initialData: AuthState(AuthChangeEvent.initialSession, auth.currentSession),
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? auth.currentSession;
        if (session == null) {
          return const LoginPage();
        }
        return AppShellPage(
          userEmail: session.user.email ?? session.user.id,
          onSignOut: () => auth.signOut(),
          themeMode: themeMode,
          onThemeModeChanged: onThemeModeChanged,
        );
      },
    );
  }
}
