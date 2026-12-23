import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';

/// RE:OTAKU-style full-height menu sheet opened from the hamburger.
void showReOtakuMenuSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (_) => const _MenuSheet(),
  );
}

class _MenuEntry {
  const _MenuEntry({
    required this.label,
    required this.icon,
    this.route,
    this.comingSoon = false,
  });

  final String label;
  final IconData icon;
  final String? route;
  final bool comingSoon;
}

class _MenuSection {
  const _MenuSection(this.title, this.entries);

  final String title;
  final List<_MenuEntry> entries;
}

const _sections = <_MenuSection>[
  _MenuSection('Découvrir', [
    _MenuEntry(label: 'Que regarder ?', icon: Broken.shuffle, route: '/discover'),
    _MenuEntry(label: 'Nouveautés', icon: Broken.flash, route: '/updates'),
    _MenuEntry(label: 'Calendrier', icon: Broken.calendar, route: '/schedule'),
    _MenuEntry(label: 'Films', icon: Broken.video, route: '/MoviesLibrary'),
    _MenuEntry(label: 'Manga', icon: Broken.book, route: '/MangaLibrary'),
    _MenuEntry(label: 'Genres', icon: Broken.category, route: '/browse'),
    _MenuEntry(label: 'Au hasard', icon: Broken.gameboy, route: '/Library'),
  ]),
  _MenuSection('À vous', [
    _MenuEntry(label: 'Ma liste', icon: Broken.bookmark, route: '/Library'),
    _MenuEntry(label: 'Historique', icon: Broken.clock, route: '/history'),
    _MenuEntry(
      label: 'Téléchargements',
      icon: Broken.document_download,
      route: '/downloadQueue',
    ),
    _MenuEntry(label: 'Add-ons', icon: Broken.add_circle, route: '/browse'),
    _MenuEntry(label: 'Sources', icon: Broken.book, route: '/browse'),
    _MenuEntry(
      label: 'Statistiques',
      icon: Broken.presention_chart,
      route: '/statistics',
    ),
  ]),
  _MenuSection('Entre amis', [
    _MenuEntry(
      label: 'Communauté',
      icon: Broken.messages_2,
      comingSoon: true,
    ),
    _MenuEntry(
      label: 'Regarder ensemble',
      icon: Broken.profile_2user,
      comingSoon: true,
    ),
    _MenuEntry(label: 'Chat', icon: Broken.message_circle, comingSoon: true),
  ]),
  _MenuSection('Compte', [
    _MenuEntry(label: 'Profil', icon: Broken.user, route: '/profile'),
    _MenuEntry(label: 'Paramètres', icon: Broken.setting, route: '/settings'),
    _MenuEntry(
      label: 'Langue',
      icon: Broken.language_circle,
      route: '/appLanguage',
    ),
  ]),
];

const _helpEntries = <_MenuEntry>[
  _MenuEntry(
    label: 'Demander un anime',
    icon: Broken.add_circle,
    route: '/about',
  ),
  _MenuEntry(
    label: 'Signaler un problème',
    icon: Broken.flag,
    route: '/about',
  ),
  _MenuEntry(label: 'Aide', icon: Broken.info_circle, route: '/about'),
  _MenuEntry(
    label: 'À propos de Watchtower',
    icon: Broken.information,
    route: '/about',
  ),
];

class _MenuSheet extends StatefulWidget {
  const _MenuSheet();

  @override
  State<_MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends State<_MenuSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(_MenuEntry entry) {
    if (entry.comingSoon) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('${entry.label} bientôt disponible')),
      );
      return;
    }
    final route = entry.route;
    if (route == null) return;
    Navigator.of(context).pop();
    context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.94;
    final all = <_MenuEntry>[
      for (final section in _sections) ...section.entries,
      ..._helpEntries,
    ];
    final matches = _query.isEmpty
        ? const <_MenuEntry>[]
        : all
              .where(
                (entry) =>
                    entry.label.toLowerCase().contains(_query.toLowerCase()),
              )
              .toList();

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        height: maxHeight,
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Broken.search_normal,
                        size: 20,
                        color: cs.primary.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: isTvUi(context)
                            ? TvSearchEntry(
                                controller: _search,
                                decorated: false,
                                padding: EdgeInsets.zero,
                                height: 52,
                                hint: 'Séries, réglages, fonctions...',
                                foregroundColor: cs.onSurface,
                                accentColor: cs.primary,
                                onChanged: (value) =>
                                    setState(() => _query = value.trim()),
                              )
                            : TextField(
                                controller: _search,
                                onChanged: (value) =>
                                    setState(() => _query = value.trim()),
                                textInputAction: TextInputAction.search,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: cs.onSurface,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  hintText: 'Séries, réglages, fonctions...',
                                  hintStyle: TextStyle(
                                    fontSize: 15,
                                    color: cs.onSurface.withValues(alpha: 0.4),
                                  ),
                                ),
                              ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                          child: Icon(
                            Broken.close_circle,
                            size: 18,
                            color: cs.primary.withValues(alpha: 0.8),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _query.isNotEmpty
                    ? _SearchResults(entries: matches, onOpen: _open)
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        children: [
                          for (final section in _sections) ...[
                            _SectionTitle(title: section.title),
                            _MenuGrid(
                              entries: section.entries,
                              onOpen: _open,
                            ),
                          ],
                          const _SectionTitle(title: 'Aide'),
                          _HelpCard(entries: _helpEntries, onOpen: _open),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
          color: cs.onSurface.withValues(alpha: 0.42),
        ),
      ),
    );
  }
}

class _MenuGrid extends StatelessWidget {
  const _MenuGrid({required this.entries, required this.onOpen});

  final List<_MenuEntry> entries;
  final ValueChanged<_MenuEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final entry in entries)
              SizedBox(
                width: width,
                height: 64,
                child: _MenuTile(entry: entry, onTap: () => onOpen(entry)),
              ),
          ],
        );
      },
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.entry, required this.onTap});

  final _MenuEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.14),
          ),
        ),
        child: Row(
          children: [
            Icon(entry.icon, size: 20, color: cs.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                entry.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: cs.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard({required this.entries, required this.onOpen});

  final List<_MenuEntry> entries;
  final ValueChanged<_MenuEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            InkWell(
              onTap: () => onOpen(entries[i]),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(i == 0 ? 20 : 0),
                bottom: Radius.circular(i == entries.length - 1 ? 20 : 0),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                child: Row(
                  children: [
                    Icon(
                      entries[i].icon,
                      size: 20,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        entries[i].label,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (i != entries.length - 1)
              Divider(
                height: 1,
                indent: 50,
                color: cs.outlineVariant.withValues(alpha: 0.2),
              ),
          ],
        ],
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.entries, required this.onOpen});

  final List<_MenuEntry> entries;
  final ValueChanged<_MenuEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (entries.isEmpty) {
      return Center(
        child: Text(
          'Aucun résultat',
          style: TextStyle(
            fontSize: 15,
            color: cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        _MenuGrid(entries: entries, onOpen: onOpen),
      ],
    );
  }
}
