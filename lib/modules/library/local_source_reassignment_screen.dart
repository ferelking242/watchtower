import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/eval/model/m_bridge.dart' show botToast;
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/library/services/local_provider_reassignment.dart';
import 'package:watchtower/utils/ref_bridge.dart';
import 'package:watchtower/modules/mass_migration/widgets/mass_migration_widgets.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/language.dart';

/// Selects local series and links them to an installed extension.
class LocalSourceReassignmentScreen extends ConsumerStatefulWidget {
  const LocalSourceReassignmentScreen({required this.itemType, super.key});

  final ItemType itemType;

  @override
  ConsumerState<LocalSourceReassignmentScreen> createState() =>
      _LocalSourceReassignmentScreenState();
}

class _LocalSourceReassignmentScreenState
    extends ConsumerState<LocalSourceReassignmentScreen> {
  List<Manga> _items = const [];
  final Set<int> _selected = {};
  bool _loading = true;
  bool _running = false;
  int _done = 0;
  int _total = 0;
  String? _currentTitle;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = localLibraryItems(widget.itemType);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
      final ids = items.map((item) => item.id).whereType<int>().toSet();
      _selected.removeWhere((id) => !ids.contains(id));
    });
  }

  void _toggle(Manga manga) {
    final id = manga.id;
    if (id == null || _running) return;
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _toggleAll() {
    if (_running) return;
    setState(() {
      final ids = _items.map((item) => item.id).whereType<int>().toSet();
      if (_selected.length == ids.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(ids);
      }
    });
  }

  Future<void> _pickSource() async {
    final l10n = context.l10n;
    final sources = localReassignmentSources(widget.itemType);
    if (sources.isEmpty) {
      botToast(l10n.mass_migration_no_destination_sources);
      return;
    }
    final selected = await showModalBottomSheet<Source>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _SourcePickerSheet(sources: sources),
    );
    if (selected == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.local_link_title),
        content: Text(
          l10n.local_link_confirm(_selected.length, selected.name ?? ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.migrate),
          ),
        ],
      ),
    );
    if (confirmed == true) await _run(selected);
  }

  Future<void> _run(Source destination) async {
    final selected = _items
        .where((item) => item.id != null && _selected.contains(item.id))
        .toList();
    if (selected.isEmpty) return;

    setState(() {
      _running = true;
      _done = 0;
      _total = selected.length;
      _currentTitle = null;
    });

    var success = 0;
    final failures = <String>[];
    final failedIds = <int>{};
    for (var index = 0; index < selected.length; index++) {
      final item = selected[index];
      if (!mounted) return;
      setState(() => _currentTitle = item.name);
      final result = await reassignLocalItemToSource(
        ref: widgetRefBridge(ref),
        manga: item,
        destination: destination,
      );
      if (result.success) {
        success++;
      } else {
        failures.add('${item.name ?? ''}: ${result.error ?? ''}');
        if (item.id != null) failedIds.add(item.id!);
      }
      if (!mounted) return;
      setState(() => _done = index + 1);
    }

    await _load();
    if (!mounted) return;
    setState(() {
      _running = false;
      _currentTitle = null;
      _selected
        ..clear()
        ..addAll(failedIds);
    });
    await _showSummary(success: success, failures: failures);
  }

  Future<void> _showSummary({
    required int success,
    required List<String> failures,
  }) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.local_link_title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.local_link_result(success, failures.length)),
            if (failures.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final failure in failures.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    failure,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (failures.length > 5)
                Text(
                  l10n.local_link_more_failures(failures.length - 5),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.ok),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: !_running,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.local_link_title),
          actions: [
            if (_items.isNotEmpty)
              IconButton(
                onPressed: _running ? null : _toggleAll,
                tooltip: _selected.length == _items.length
                    ? l10n.select_none
                    : l10n.select_all,
                icon: Icon(
                  _selected.length == _items.length
                      ? Icons.deselect_rounded
                      : Icons.select_all_rounded,
                ),
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.local_link_no_items,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      l10n.local_link_intro,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _items.length,
                      itemBuilder: (context, index) {
                        final manga = _items[index];
                        final id = manga.id;
                        final checked = id != null && _selected.contains(id);
                        final source = (manga.source ?? '').trim();
                        return CheckboxListTile(
                          value: checked,
                          onChanged: _running
                              ? null
                              : (_) => _toggle(manga),
                          secondary: MassMigrationCover(
                            libraryItem: manga,
                            width: 46,
                            height: 66,
                          ),
                          title: Text(
                            manga.name ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            source.isEmpty || source == 'local'
                                ? l10n.local_source
                                : source,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_running) ...[
                  LinearProgressIndicator(
                    value: _total == 0 ? null : _done / _total,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _currentTitle == null
                        ? l10n.mass_migration_migrating_item(_done, _total)
                        : '${l10n.mass_migration_migrating_item((_done + 1).clamp(1, _total), _total)} · $_currentTitle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.mass_migration_selected_to_migrate(
                          _selected.length,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _selected.isEmpty || _running
                          ? null
                          : _pickSource,
                      icon: const Icon(Icons.extension_rounded),
                      label: Text(l10n.local_link_choose_source),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SourcePickerSheet extends StatelessWidget {
  const _SourcePickerSheet({required this.sources});

  final List<Source> sources;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n.mass_migration_select_destination_source,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: sources.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final source = sources[index];
                final lang = (source.lang ?? '').trim();
                return ListTile(
                  leading: MassMigrationSourceIcon(source: source),
                  title: Text(source.name ?? ''),
                  subtitle: Text(
                    lang.isEmpty ? '' : completeLanguageName(lang),
                  ),
                  onTap: () => Navigator.of(context).pop(source),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
