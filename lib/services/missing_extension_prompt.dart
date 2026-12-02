import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_job.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// Offers to install the extension that an imported entry needs.
///
/// Mihon backups keep the extension name but not its code. When the extension
/// is absent, tapping a chapter used to do nothing; this dialog searches the
/// configured repositories, installs the matching extension, and then lets the
/// existing source stream relink the entry.
Future<void> promptMissingExtension({
  required BuildContext context,
  required WidgetRef ref,
  required Manga manga,
}) async {
  if (manga.isLocalArchive == true) return;
  final sourceName = (manga.source ?? '').trim();
  if (sourceName.isEmpty || sourceName == 'Unknown') {
    await _showUnavailable(context, sourceName);
    return;
  }

  final job = ref.read(restoreJobProvider);
  RestoreMissingExtension? extension;
  try {
    extension = await job.findCatalogueExtension(sourceName);
  } catch (_) {
    extension = null;
  }
  if (!context.mounted) return;

  if (extension == null || !extension.installable) {
    await _showUnavailable(context, sourceName);
    return;
  }

  final l10n = l10nLocalizations(context)!;
  final install = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.install),
      content: Text('${l10n.source_not_added}\n\n${extension!.label}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.install),
        ),
      ],
    ),
  );
  if (install != true || !context.mounted) return;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(l10n.marketplace_installing_progress(0, 1))),
          ],
        ),
      ),
    ),
  );

  var installed = false;
  try {
    installed = await job.installCatalogueExtension(extension);
  } catch (_) {}
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        installed
            ? l10n.marketplace_extension_installed
            : l10n.marketplace_error_not_installed(extension.name),
      ),
    ),
  );
}

Future<void> _showUnavailable(BuildContext context, String sourceName) async {
  final l10n = l10nLocalizations(context)!;
  final open = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.marketplace_empty_search_title),
      content: Text(
        '${l10n.source_not_added}\n\n$sourceName\n\n'
        '${l10n.marketplace_empty_search_hint}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.nav_marketplace),
        ),
      ],
    ),
  );
  if (open == true && context.mounted) {
    context.push('/marketplace/search');
  }
}
