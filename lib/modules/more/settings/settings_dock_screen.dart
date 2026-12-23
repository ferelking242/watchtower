import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/more/data_and_storage/auto_backup_settings_screen.dart';
import 'package:watchtower/modules/more/settings/advanced/advanced_screen.dart';
import 'package:watchtower/modules/more/settings/appearance/appearance_screen.dart';
import 'package:watchtower/modules/more/settings/browse/browse_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/downloads_screen.dart';
import 'package:watchtower/modules/more/settings/general/general_screen.dart';
import 'package:watchtower/modules/more/settings/library/library_settings_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_overview_screen.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/modules/more/settings/security/security_screen.dart';
import 'package:watchtower/modules/more/settings/settings_hub_items.dart';
import 'package:watchtower/modules/more/settings/sync/sync.dart';
import 'package:watchtower/modules/more/settings/track/track.dart';
import 'package:watchtower/modules/more/settings/tv/remote_controls_screen.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';

/// The page behind a hub entry, mounted beside the dock instead of pushed.
///
/// Everything the hub offers is a plain, argument-free screen, so the same
/// widget the router builds can be shown inline. Entries that need route
/// arguments (local folders, the music hub) return null and keep navigating.
Widget? settingsPageFor(String route) => switch (route) {
  '/general' => const GeneralScreen(),
  '/appearance' => const AppearanceScreen(),
  '/librarySettings' => const LibrarySettingsScreen(),
  '/readerMode' => const ReaderScreen(),
  '/playerOverview' => const PlayerOverviewScreen(),
  '/downloads' => const DownloadsScreen(),
  '/autoBackup' => const AutoBackupSettingsScreen(),
  '/track' => const TrackScreen(),
  '/sync' => const SyncScreen(),
  '/browseS' => const BrowseSScreen(),
  '/security' => const SecurityScreen(),
  '/advanced' => const AdvancedScreen(),
  '/remoteControls' => const RemoteControlsScreen(),
  // `/remoteMode` and `/about` bring their own app bar, so they would show two
  // titles inside the pane. They keep the full-page path.
  _ => null,
};

/// Two-pane settings for televisions and desktops.
///
/// A 10-foot screen has room for the whole map at once, so the categories stay
/// on a left dock and the chosen page renders beside them: no navigation, no
/// full-screen reload, and the D-pad only ever travels horizontally. The same
/// idea as Android TV and Windows 11 settings.
class SettingsDockScreen extends StatefulWidget {
  const SettingsDockScreen({super.key, required this.items});

  final List<SettingsHubItem> items;

  @override
  State<SettingsDockScreen> createState() => _SettingsDockScreenState();
}

class _SettingsDockScreenState extends State<SettingsDockScreen> {
  String _route = '';

  @override
  void initState() {
    super.initState();
    _route = widget.items.first.route;
  }

  @override
  void didUpdateWidget(SettingsDockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.items.any((item) => item.route == _route)) {
      _route = widget.items.first.route;
    }
  }

  SettingsHubItem get _selected =>
      widget.items.firstWhere((item) => item.route == _route);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Dock(
              items: widget.items,
              selected: _route,
              onSelected: (route) => setState(() => _route = route),
            ),
            VerticalDivider(width: 1, thickness: 1, color: cs.outlineVariant),
            Expanded(child: _Pane(item: _selected, selectedKey: _route)),
          ],
        ),
      ),
    );
  }
}

class _Dock extends StatefulWidget {
  const _Dock({
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<SettingsHubItem> items;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  State<_Dock> createState() => _DockState();
}

class _DockState extends State<_Dock> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<SettingsHubItem> get _visible {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return widget.items;
    return widget.items.where((item) {
      final haystack = [
        item.title,
        item.subtitle,
        ...item.keywords,
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final languageCode = Localizations.localeOf(context).languageCode;
    final french = languageCode == 'fr';
    final visible = _visible;

    final groups = <SettingsHubGroup, List<SettingsHubItem>>{};
    for (final item in visible) {
      groups.putIfAbsent(item.group, () => []).add(item);
    }

    return Container(
      width: 330,
      color: cs.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 28, 22, 12),
            child: Text(
              french ? 'Réglages' : 'Settings',
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                height: 1.1,
                letterSpacing: -0.4,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: isTvUi(context)
                ? TvSearchEntry(
                    controller: _search,
                    hint: french ? 'Chercher un réglage' : 'Find a setting',
                    height: 42,
                    borderRadius: 12,
                    foregroundColor: cs.onSurface,
                    accentColor: cs.primary,
                    onChanged: (_) => setState(() {}),
                  )
                : TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText:
                          french ? 'Chercher un réglage' : 'Find a setting',
                      prefixIcon:
                          const Icon(Broken.search_normal, size: 18),
                      filled: true,
                      fillColor: cs.onSurface.withValues(alpha: 0.06),
                      contentPadding:
                          const EdgeInsets.symmetric(vertical: 11),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 26),
              children: [
                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 14, 7),
                    child: Text(
                      entry.key.label(languageCode).toUpperCase(),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final item in entry.value)
                    _DockTile(
                      item: item,
                      selected: item.route == widget.selected,
                      onTap: () => widget.onSelected(item.route),
                    ),
                ],
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: Text(
                      french ? 'Aucun résultat' : 'No match',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DockTile extends StatefulWidget {
  const _DockTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final SettingsHubItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DockTile> createState() => _DockTileState();
}

class _DockTileState extends State<_DockTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final highlighted = _focused || selected;

    final Color background = selected
        ? cs.primary.withValues(alpha: 0.16)
        : _focused
        ? cs.onSurface.withValues(alpha: 0.08)
        : Colors.transparent;
    final Color foreground = highlighted ? cs.onSurface : cs.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: FocusableActionDetector(
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        },
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            onTap: widget.onTap,
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _focused ? cs.primary : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: Icon(widget.item.icon, size: 20, color: foreground),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: foreground,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Broken.arrow_right_3,
                        size: 16,
                        color: cs.primary,
                      ),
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

class _Pane extends StatelessWidget {
  const _Pane({required this.item, required this.selectedKey});

  final SettingsHubItem item;
  final String selectedKey;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final page = settingsPageFor(item.route);

    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 26, 32, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.subtitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              IconButton(
                tooltip: Localizations.localeOf(context).languageCode == 'fr'
                    ? 'Ouvrir en pleine page'
                    : 'Open full page',
                icon: const Icon(Broken.maximize_4),
                onPressed: () => context.push(item.route),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            // Material, not a decorated Container: the embedded pages are full
            // of ListTiles, which paint their ink on the nearest Material and
            // assert when a coloured box hides it.
            child: Material(
              color: cs.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: cs.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: page == null
                  ? _OpenFullPage(item: item)
                  : SettingsHostScope(
                      key: ValueKey(selectedKey),
                      embedded: true,
                      child: page,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown for the few pages that need route arguments. They cannot be built
/// from a route name alone, so the pane offers a single clear way in.
class _OpenFullPage extends StatelessWidget {
  const _OpenFullPage({required this.item});

  final SettingsHubItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(item.icon, size: 44, color: cs.onSurfaceVariant),
            const SizedBox(height: 14),
            Text(
              item.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              item.subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => context.push(item.route),
              icon: const Icon(Broken.arrow_right_3),
              label: Text(
                Localizations.localeOf(context).languageCode == 'fr'
                    ? 'Ouvrir'
                    : 'Open',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
