// Settings hub. Mirrors the re:otaku "Paramètres" page: app header, large
// title, search, account card and grouped setting cards.

import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/home/widgets/home_header.dart'
    show showAccountSheet;
import 'package:watchtower/modules/main_view/widgets/watchtower_header.dart';
import 'package:watchtower/modules/profile/account_avatar.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_search_index.dart';
import 'package:watchtower/modules/profile/auth_flow.dart';
import 'package:watchtower/providers/l10n_providers.dart';

class _SettingItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
  final List<String> keywords;

  const _SettingItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
    this.keywords = const [],
  });
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_SettingItem> _buildItems(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    return [
      _SettingItem(
        title: 'Lecture',
        subtitle: l10n.settings_player_subtitle,
        icon: Broken.play_circle,
        route: '/playerOverview',
        keywords: ['lecture', 'player', 'vidéo', 'video', 'lecteur'],
      ),
      _SettingItem(
        title: 'Sous-titres',
        subtitle: l10n.settings_player_subtitle,
        icon: Broken.subtitle,
        route: '/playerSubtitleScreen',
        keywords: ['sous-titre', 'subtitle', 'langue', 'piste'],
      ),
      _SettingItem(
        title: 'Téléchargements',
        subtitle: l10n.settings_downloads_subtitle,
        icon: Broken.document_download,
        route: '/downloads',
        keywords: ['téléchargement', 'download', 'hors ligne', 'offline'],
      ),
      _SettingItem(
        title: 'Apparence',
        subtitle: l10n.settings_display_subtitle,
        icon: Broken.moon,
        route: '/appearance',
        keywords: [
          'apparence',
          'appearance',
          'affichage',
          'display',
          'thème',
          'theme',
          'noir',
          'sombre',
          'clair',
        ],
      ),
      _SettingItem(
        title: l10n.general,
        subtitle: l10n.settings_general_subtitle,
        icon: Broken.setting_2,
        route: '/general',
        keywords: ['général', 'general'],
      ),
      _SettingItem(
        title: 'Langues',
        subtitle: 'Langue de l’interface et des contenus',
        icon: Broken.language_circle,
        route: '/appLanguage',
        keywords: ['langue', 'language', 'français', 'francais', 'english'],
      ),
      _SettingItem(
        title: 'Notifications',
        subtitle: 'Nouveaux épisodes et mises à jour',
        icon: Broken.notification_1,
        route: '/notifications',
        keywords: ['notification', 'alerte', 'épisode', 'episode'],
      ),
      _SettingItem(
        title: l10n.library,
        subtitle: l10n.settings_library_subtitle,
        icon: Broken.book_1,
        route: '/librarySettings',
        keywords: [
          'bibliothèque',
          'library',
          'catégorie',
          'category',
          'tri',
          'sort',
          'mise à jour',
          'update',
        ],
      ),
      _SettingItem(
        title: l10n.reader_manga,
        subtitle: l10n.settings_reader_subtitle,
        icon: Broken.chrome,
        route: '/readerMode',
        keywords: ['lecture', 'reader', 'manga', 'page', 'lecteur manga'],
      ),
      _SettingItem(
        title: l10n.browse,
        subtitle: l10n.settings_browse_subtitle,
        icon: Broken.global_search,
        route: '/browseS',
        keywords: ['browse', 'explorer', 'source', 'extension'],
      ),
      _SettingItem(
        title: l10n.tracking,
        subtitle: l10n.settings_tracking_subtitle,
        icon: Broken.refresh_circle,
        route: '/track',
        keywords: ['tracking', 'suivi', 'anilist', 'myanimelist', 'mal'],
      ),
      _SettingItem(
        title: l10n.syncing,
        subtitle: l10n.settings_sync_subtitle,
        icon: Broken.cloud_connection,
        route: '/sync',
        keywords: ['sync', 'synchronisation', 'cloud'],
      ),
      _SettingItem(
        title: l10n.data_and_storage,
        subtitle: l10n.settings_auto_backup_subtitle,
        icon: Broken.folder_open,
        route: '/autoBackup',
        keywords: [
          'sauvegarde',
          'backup',
          'restauration',
          'restore',
          'cache',
          'stockage',
          'storage',
        ],
      ),
      _SettingItem(
        title: l10n.settings_local_sources,
        subtitle: l10n.settings_local_sources_subtitle,
        icon: Broken.folder,
        route: '/localSources',
        keywords: ['local', 'dossier', 'folder', 'fichier', 'file'],
      ),
      if (kIsWeb || !Platform.isLinux)
        _SettingItem(
          title: l10n.security,
          subtitle: l10n.settings_security_subtitle,
          icon: Broken.shield_tick,
          route: '/security',
          keywords: ['sécurité', 'security', 'mdp', 'mot de passe', 'biométrie'],
        ),
      _SettingItem(
        title: l10n.advanced,
        subtitle: l10n.settings_advanced_subtitle,
        icon: Broken.setting_4,
        route: '/advanced',
        keywords: ['avancé', 'advanced', 'debug', 'cache', 'logs'],
      ),
      _SettingItem(
        title: l10n.settings_music_hub,
        subtitle: l10n.settings_music_hub_subtitle,
        icon: Broken.music_playlist,
        route: '/MusicHubSettings',
        keywords: ['musique', 'music', 'audio', 'namida'],
      ),
      if (kIsWeb)
        _SettingItem(
          title: l10n.settings_remote_connection,
          subtitle: l10n.settings_remote_connection_subtitle,
          icon: Broken.link,
          route: '/remoteSetup',
          keywords: ['remote', 'distant', 'connexion', 'web'],
        )
      else
        _SettingItem(
          title: l10n.settings_remote_mode,
          subtitle: l10n.settings_remote_mode_subtitle,
          icon: Broken.wifi_square,
          route: '/remoteMode',
          keywords: ['remote', 'distant', 'wifi', 'tethering'],
        ),
      _SettingItem(
        title: l10n.about,
        subtitle: l10n.settings_about_subtitle,
        icon: Broken.info_circle,
        route: '/about',
        keywords: ['à propos', 'about', 'version', 'info'],
      ),
    ];
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/WatchtowerHome');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = l10nLocalizations(context)!;
    final items = _buildItems(context);
    final query = _query.trim();
    final searchResults = query.isEmpty
        ? const <SettingsSearchEntry>[]
        : kSettingsSearchIndex
              .where((entry) => entry.matches(query, l10n))
              .toList();

    final lecture = items.take(3).toList();
    final app = items.skip(3).take(4).toList();
    final content = items.skip(7).toList();

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            WatchtowerHeader(
              padding: const EdgeInsets.fromLTRB(12, 10, 20, 8),
              leading: _SettingsBackButton(onTap: _back),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 120),
                children: [
                  Text(
                    'Paramètres',
                    style: TextStyle(
                      fontSize: 34,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SettingsSearchField(
                    controller: _search,
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 16),
                  _AccountCard(
                    onTap: () {
                      if (AccountStore.instance.isSignedIn) {
                        showAccountSheet(context);
                      } else {
                        showLoginSheet(context);
                      }
                    },
                    onLogin: () => showLoginSheet(context),
                  ),
                  const SizedBox(height: 20),
                  if (query.isNotEmpty) ...[
                    _SettingsSectionTitle(
                      title: searchResults.isEmpty
                          ? 'Aucun résultat'
                          : '${searchResults.length} résultat${searchResults.length > 1 ? 's' : ''}',
                    ),
                    if (searchResults.isEmpty)
                      _EmptySearchCard(query: _query)
                    else
                      _SearchResultsGroup(entries: searchResults),
                  ] else ...[
                    _SettingsSectionTitle(title: 'Lecture'),
                    _SettingsGroup(items: lecture),
                    _SettingsSectionTitle(title: 'L’app'),
                    _SettingsGroup(items: app),
                    _SettingsSectionTitle(title: 'Contenu'),
                    _SettingsGroup(items: content),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsBackButton extends StatelessWidget {
  const _SettingsBackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cs.surfaceContainerHigh,
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.16),
          ),
        ),
        child: Icon(
          Broken.arrow_left_2,
          size: 20,
          color: cs.primary,
        ),
      ),
    );
  }
}

class _SettingsSearchField extends StatelessWidget {
  const _SettingsSearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(23),
      ),
      child: Row(
        children: [
          Icon(Broken.search_normal_1, size: 19, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 16, color: cs.onSurface),
              cursorColor: cs.primary,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Chercher dans les réglages',
                hintStyle: TextStyle(
                  fontSize: 16,
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: Icon(
                Broken.close_circle,
                size: 19,
                color: cs.primary.withValues(alpha: 0.8),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.onTap, required this.onLogin});

  final VoidCallback onTap;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: AccountStore.instance,
      builder: (context, _) {
        final profile = AccountStore.instance.profile;
        final signedIn = profile.signedIn;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(22),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  children: [
                    AccountAvatar(size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            signedIn ? profile.name : 'Invité',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            signedIn
                                ? (profile.displayHandle.isEmpty
                                      ? 'Profil, photo et succès'
                                      : profile.displayHandle)
                                : 'Connexion ou inscription',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: cs.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Broken.arrow_right_3,
                      size: 18,
                      color: cs.primary.withValues(alpha: 0.6),
                    ),
                  ],
                ),
              ),
            ),
            if (!signedIn) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: onLogin,
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.surfaceContainerHighest,
                    foregroundColor: cs.onSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: const Text(
                    'Connexion ou inscription',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SettingsSectionTitle extends StatelessWidget {
  const _SettingsSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 9),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: cs.onSurface.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.items});

  final List<_SettingItem> items;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < items.length; index++) ...[
            _SettingsRow(item: items[index]),
            if (index != items.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 52,
                color: cs.outlineVariant.withValues(alpha: 0.14),
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.item});

  final _SettingItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => context.push(item.route),
      child: SizedBox(
        height: 58,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(item.icon, size: 21, color: cs.primary),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
              ),
              Icon(
                Broken.arrow_right_3,
                size: 16,
                color: cs.onSurface.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchResultsGroup extends StatelessWidget {
  const _SearchResultsGroup({required this.entries});

  final List<SettingsSearchEntry> entries;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = l10nLocalizations(context)!;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < entries.length; index++) ...[
            InkWell(
              onTap: () => context.push(entries[index].route),
              child: SizedBox(
                height: 60,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(
                        Broken.search_normal_1,
                        size: 19,
                        color: cs.primary,
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entries[index].title(l10n),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entries[index].page(l10n),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurface.withValues(alpha: 0.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Broken.arrow_right_3,
                        size: 16,
                        color: cs.onSurface.withValues(alpha: 0.4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (index != entries.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 50,
                color: cs.outlineVariant.withValues(alpha: 0.14),
              ),
          ],
        ],
      ),
    );
  }
}

class _EmptySearchCard extends StatelessWidget {
  const _EmptySearchCard({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Text(
        'Aucun réglage ne correspond à « $query ».',
        style: TextStyle(
          fontSize: 13.5,
          height: 1.4,
          color: cs.onSurface.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}
