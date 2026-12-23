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
import 'package:watchtower/tv/seanime_sidebar.dart';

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
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _route = widget.items.first.route;
  }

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
    required this.onSelected,
  });

  final List<SettingsHubItem> items;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;
    final french = languageCode == 'fr';

    return SeanimeSidebar(
      logo: SizedBox(
        width: 40,
        height: 40,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Image.asset('assets/app_icons/icon.png', fit: BoxFit.cover),
        ),
      ),
      items: [
        for (final item in items)
          SeanimeSidebarItem(
            icon: item.icon,
            label: item.title,
            sectionLabel: item.group.label(languageCode),
            active: item.route == selected,
            onTap: () => onSelected(item.route),
          ),
        if (items.isEmpty)
          SeanimeSidebarItem(
            icon: Broken.search_status,
            label: french ? 'Aucun résultat' : 'No match',
            onTap: () {},
          ),
      ],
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
              const SizedBox(width: 8),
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
