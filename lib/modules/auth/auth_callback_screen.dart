import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/auth/auth_service.dart';

/// Landing route for the web OAuth callback. On mobile/desktop the same
/// exchange is handled by `supabase_flutter`'s deep-link observer before this
/// screen is reached; this page keeps a direct `/auth/callback` visit from
/// showing a 404 while the session is restored.
class AuthCallbackScreen extends StatefulWidget {
  const AuthCallbackScreen({super.key});

  @override
  State<AuthCallbackScreen> createState() => _AuthCallbackScreenState();
}

class _AuthCallbackScreenState extends State<AuthCallbackScreen> {
  @override
  void initState() {
    super.initState();
    _finish();
  }

  Future<void> _finish() async {
    await AuthService.instance.initialize();
    for (var attempt = 0; attempt < 20; attempt++) {
      if (AuthService.instance.currentSession != null) {
        if (mounted) context.go('/Library');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (mounted) context.go('/Library');
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
