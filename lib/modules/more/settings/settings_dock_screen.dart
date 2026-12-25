import 'package:flutter/material.dart';

import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/more/about/about_screen.dart';
import 'package:watchtower/modules/more/data_and_storage/auto_backup_settings_screen.dart';
import 'package:watchtower/modules/more/settings/advanced/advanced_screen.dart';
import 'package:watchtower/modules/more/settings/appearance/appearance_screen.dart';
import 'package:watchtower/modules/more/settings/browse/browse_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/downloads_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/local_source_import_page.dart';
import 'package:watchtower/modules/more/settings/general/general_screen.dart';
import 'package:watchtower/modules/music/music_discovery_screen.dart';
import 'package:watchtower/remote/remote_mode_screen.dart';
import 'package:watchtower/remote/remote_setup_screen.dart';
import 'package:watchtower/modules/more/settings/library/library_settings_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_overview_screen.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/modules/more/settings/security/security_screen.dart';
import 'package:watchtower/modules/more/settings/settings_hub_items.dart';
import 'package:watchtower/modules/more/settings/sync/sync.dart';
import 'package:watchtower/modules/more/settings/track/track.dart';
import 'package:watchtower/modules/more/settings/tv/remote_controls_screen.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/tv/seanime_sidebar.dart';
import 'package:watchtower/tv/tv_dock_shortcuts.dart';

/// The page behind a hub entry, mounted beside the dock instead of pushed.
///
/// Every entry is shown inline: the pane is the destination, so there is no
/// "open" step and no second window to come back from.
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
  '/localSources' => const LocalBrowserPage(itemType: ItemType.manga),
  '/MusicHubSettings' => const MusicDiscoveryScreen(initialRoute: 'settings'),
  '/remoteMode' => const RemoteModeScreen(embedded: true),
  '/remoteSetup' => const RemoteSetupScreen(embedded: true),
  '/about' => const AboutScreen(embedded: true),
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
  final _search = TextEditingController();
  final _collapsed = <SettingsHubGroup>{};

  /// The dock's own 1–9 handler, saved so the hub can hand it back on exit.
  bool Function(int)? _previousSlot;
  late final bool Function(int) _slotHandler = _handleSlot;

  @override
  void initState() {
    super.initState();
    _route = widget.items.first.route;
    // The floating dock registers 1–9 while it is mounted; the hub takes the
    // digits over so a remote picks a settings section instead of a tab.
    _previousSlot = TvDockShortcuts.instance.onSlot;
    TvDockShortcuts.instance.onSlot = _slotHandler;
  }

  @override
  void dispose() {
    if (TvDockShortcuts.instance.onSlot == _slotHandler) {
      TvDockShortcuts.instance.onSlot = _previousSlot;
    }
    _search.dispose();
    super.dispose();
  }

  /// Entries the remote can reach with 1–9, in reading order (column by
  /// column, folded columns skipped).
  List<SettingsHubItem> get _reachable => [
    for (final group in SettingsHubGroup.values)
      if (!_collapsed.contains(group))
        ..._visible.where((item) => item.group == group),
  ];

  bool _handleSlot(int slot) {
    final targets = _reachable;
    if (slot < 1 || slot > targets.length || slot > 9) return false;
    setState(() => _route = targets[slot - 1].route);
    return true;
  }

  int _shortcutOf(String route) {
    final index = _reachable.indexWhere((item) => item.route == route);
    return index < 0 || index > 8 ? 0 : index + 1;
  }

  void _toggleGroup(SettingsHubGroup group) {
    setState(() {
      if (!_collapsed.remove(group)) _collapsed.add(group);
    });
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
    return Scaffold(
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Dock(
              items: _visible,
              selected: _route,
              collapsed: _collapsed,
              onToggle: _toggleGroup,
              shortcutOf: _shortcutOf,
              onSelected: (route) => setState(() => _route = route),
            ),
            Expanded(
              child: _Pane(
                item: _selected,
                selectedKey: _route,
                search: _search,
                onSearchChanged: () => setState(() {}),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({
    required this.items,
    required this.selected,
    required this.collapsed,
    required this.onToggle,
    required this.shortcutOf,
    required this.onSelected,
  });

  final List<SettingsHubItem> items;
  final String selected;
  final Set<SettingsHubGroup> collapsed;
  final ValueChanged<SettingsHubGroup> onToggle;
  final int Function(String route) shortcutOf;
  final ValueChanged<String> onSelected;

  /// One column per group, as `settings_hub_items.dart` describes. Each
  /// column folds on its own, so a 10-foot screen keeps every section in
  /// reach without scrolling.
  static const double columnWidth = 96;

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;
    final french = languageCode == 'fr';

    final columns = <Widget>[
      for (final group in SettingsHubGroup.values)
        if (items.any((item) => item.group == group))
          _HubColumn(
            label: group.label(languageCode),
            items: [
              for (final item in items)
                if (item.group == group) item,
            ],
            selected: selected,
            collapsed: collapsed.contains(group),
            onToggle: () => onToggle(group),
            shortcutOf: shortcutOf,
            onSelected: onSelected,
          ),
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 20, top: 40),
          child: Text(
            french ? 'Aucun résultat' : 'No match',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: columns,
    );
  }
}

/// One group of the hub: a heading that folds its icons away, and the icons
/// themselves. The fold is vertical and animated, so the columns next to it
/// never jump.
class _HubColumn extends StatelessWidget {
  const _HubColumn({
    required this.label,
    required this.items,
    required this.selected,
    required this.collapsed,
    required this.onToggle,
    required this.shortcutOf,
    required this.onSelected,
  });

  final String label;
  final List<SettingsHubItem> items;
  final String selected;
  final bool collapsed;
  final VoidCallback onToggle;
  final int Function(String route) shortcutOf;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      width: _Dock.columnWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: !collapsed,
            label: label,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 6, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .9,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: collapsed ? -.25 : 0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeInOutCubic,
                      child: Icon(
                        Broken.arrow_down_2,
                        size: 12,
                        color: cs.onSurfaceVariant.withValues(alpha: .7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: collapsed
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        children: [
                          for (final item in items)
                            SeanimeSidebarEntry(
                              item: SeanimeSidebarItem(
                                icon: item.icon,
                                label: item.title,
                                active: item.route == selected,
                                shortcut: shortcutOf(item.route) == 0
                                    ? null
                                    : shortcutOf(item.route),
                                onTap: () => onSelected(item.route),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The search box of the hub. It lives in the pane header, not in the rail:
/// Seanime's rail only ever holds icons, and a field there would either widen
/// it or hide the categories behind a scroll.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final french = Localizations.localeOf(context).languageCode == 'fr';
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        hintText: french ? 'Chercher' : 'Search',
        hintStyle: const TextStyle(fontSize: 13),
        prefixIcon: const Icon(Broken.search_normal, size: 16),
        prefixIconConstraints: const BoxConstraints(minWidth: 34),
        filled: true,
        fillColor: cs.onSurface.withValues(alpha: .06),
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _Pane extends StatelessWidget {
  const _Pane({
    required this.item,
    required this.selectedKey,
    required this.search,
    required this.onSearchChanged,
  });

  final SettingsHubItem item;
  final String selectedKey;
  final TextEditingController search;
  final VoidCallback onSearchChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fr = Localizations.localeOf(context).languageCode == 'fr';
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
              SizedBox(
                width: 240,
                child: isTvUi(context)
                    ? TvSearchEntry(
                        controller: search,
                        hint: fr ? 'Chercher un réglage' : 'Find a setting',
                        height: 40,
                        borderRadius: 12,
                        foregroundColor: cs.onSurface,
                        accentColor: cs.primary,
                        onChanged: (_) => onSearchChanged(),
                      )
                    : _SearchField(
                        controller: search,
                        onChanged: onSearchChanged,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            // Material, not a decorated Container: the embedded pages are full
            // of ListTiles, which paint their ink on the nearest Material and
            // assert when a coloured box hides it.
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: cs.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: page == null
                  ? _UnavailablePage(item: item)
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

/// Shown only if a hub entry has no inline page mapping. The pane never sends
/// the user to a separate "open" screen: the settings map is the page.
class _UnavailablePage extends StatelessWidget {
  const _UnavailablePage({required this.item});

  final SettingsHubItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final french = Localizations.localeOf(context).languageCode == 'fr';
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
              french
                  ? 'Cette page ne peut pas être affichée ici.'
                  : 'This page cannot be shown here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
