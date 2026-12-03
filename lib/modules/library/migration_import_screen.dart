import 'package:flutter/material.dart';
import 'package:watchtower/modules/onboarding/migration/migration_page.dart';

/// The Mihon / Aniyomi / other-app import surface, reachable from the library
/// overflow menu instead of only from the first-run onboarding.
class MigrationImportScreen extends StatelessWidget {
  const MigrationImportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Emportez votre bibliothèque'),
      ),
      body: MigrationPage(onNext: () => Navigator.of(context).pop()),
    );
  }
}
