import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What the user gets when the launch dies before the first frame.
///
/// Without it the native splash stays on screen forever and the app looks like
/// it "does nothing": no message, no button, no way out but the home screen.
/// The view depends on nothing but `material`, so it cannot fail in the same
/// way the tree it replaces did.
class LaunchRecoveryView extends StatelessWidget {
  const LaunchRecoveryView({super.key, required this.detail});

  /// Technical detail of the failure, kept for a bug report.
  final String detail;

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFF0E0E10);
    const surface = Color(0xFF1B1B1D);
    const muted = Color(0xFFA0A0A6);
    const gold = Color(0xFFD8B25A);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        backgroundColor: background,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'WATCHTOWER',
                    style: TextStyle(
                      color: gold,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    "L'application n'a pas pu démarrer.",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Le démarrage s\'est arrêté avant le premier écran. '
                    'Fermez l\'application et relancez-la depuis le menu de la '
                    'télévision. Si cela se répète, copiez le détail ci-dessous.',
                    style: TextStyle(color: muted, fontSize: 16, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        detail,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      _RecoveryButton(
                        label: 'Copier le détail',
                        icon: Icons.copy_all_rounded,
                        onTap: () => Clipboard.setData(
                          ClipboardData(text: detail),
                        ),
                      ),
                      const SizedBox(width: 16),
                      _RecoveryButton(
                        label: "Fermer l'application",
                        icon: Icons.close_rounded,
                        onTap: () {
                          if (!Platform.isAndroid && !Platform.isIOS) {
                            exit(0);
                          }
                          SystemNavigator.pop();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button that a remote can reach and see: a real `OutlinedButton`, so the
/// D-pad's OK activates it through the framework's own action mapping.
class _RecoveryButton extends StatelessWidget {
  const _RecoveryButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  static const _gold = Color(0xFFD8B25A);

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      autofocus: false,
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? _gold
              : Colors.white70,
        ),
        backgroundColor: const WidgetStatePropertyAll(Color(0xFF1B1B1D)),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? _gold
                : Colors.white24,
            width: states.contains(WidgetState.focused) ? 2 : 1,
          ),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }
}
