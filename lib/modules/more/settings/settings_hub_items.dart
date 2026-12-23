import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/tv.dart';

/// Section the hub groups an entry under. The dock shows one column per group,
/// the phone list keeps a flat order.
enum SettingsHubGroup { device, playback, data, system }

extension SettingsHubGroupLabel on SettingsHubGroup {
  String label(String languageCode) {
    final fr = languageCode == 'fr';
    return switch (this) {
      SettingsHubGroup.device => fr ? 'Appareil' : 'Device',
      SettingsHubGroup.playback => fr ? 'Lecture' : 'Playback',
      SettingsHubGroup.data => fr ? 'Données' : 'Data',
      SettingsHubGroup.system => fr ? 'Système' : 'System',
    };
  }
}

/// One row of the settings hub.
class SettingsHubItem {
  const SettingsHubItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
    required this.group,
    this.keywords = const [],
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
  final SettingsHubGroup group;
  final List<String> keywords;
}

/// Every settings page, in display order.
///
/// Shared by the phone list and the television/desktop dock so the two can
/// never drift apart. `keyword` lists feed the cross-page search index.
List<SettingsHubItem> buildSettingsHubItems(BuildContext context) {
  final l10n = l10nLocalizations(context)!;
  final french = Localizations.localeOf(context).languageCode == 'fr';

  return [
    SettingsHubItem(
      title: l10n.general,
      subtitle: l10n.settings_general_subtitle,
      icon: Broken.setting_2,
      route: '/general',
      group: SettingsHubGroup.device,
      keywords: ['général', 'general'],
    ),
    SettingsHubItem(
      title: l10n.display,
      subtitle: l10n.settings_display_subtitle,
      icon: Broken.monitor,
      route: '/appearance',
      group: SettingsHubGroup.device,
      keywords: [
        'affichage',
        'display',
        'apparence',
        'appearance',
        'thème',
        'theme',
        'couleur',
        'color',
        'police',
        'font',
        'sombre',
        'dark',
        'clair',
        'light',
      ],
    ),
    // Only meaningful where a remote or a real keyboard exists: a phone would
    // never see a D-pad press.
    if (isDesktopOrTv(context))
      SettingsHubItem(
        title: french ? 'Contrôleurs' : 'Controllers',
        subtitle: french
            ? 'Télécommande, manettes et clavier'
            : 'Remote, gamepads and keyboard',
        icon: Broken.game,
        route: '/remoteControls',
        group: SettingsHubGroup.device,
        keywords: [
          'contrôleur',
          'controleur',
          'controller',
          'télécommande',
          'remote',
          'manette',
          'gamepad',
          'dpad',
          'touches',
          'keys',
          'ps4',
          'ps5',
        ],
      ),
    if (kIsWeb || !Platform.isLinux)
      SettingsHubItem(
        title: l10n.security,
        subtitle: l10n.settings_security_subtitle,
        icon: Broken.shield_tick,
        route: '/security',
        group: SettingsHubGroup.device,
        keywords: ['sécurité', 'security', 'mdp', 'mot de passe', 'biométrie'],
      ),
    SettingsHubItem(
      title: l10n.settings_local_sources,
      subtitle: l10n.settings_local_sources_subtitle,
      icon: Broken.folder_open,
      route: '/localSources',
      group: SettingsHubGroup.device,
      keywords: ['local', 'dossier', 'folder', 'fichier', 'file'],
    ),
    SettingsHubItem(
      title: l10n.library,
      subtitle: l10n.settings_library_subtitle,
      icon: Broken.book_1,
      route: '/librarySettings',
      group: SettingsHubGroup.playback,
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
    SettingsHubItem(
      title: l10n.reader_manga,
      subtitle: l10n.settings_reader_subtitle,
      icon: Broken.chrome,
      route: '/readerMode',
      group: SettingsHubGroup.playback,
      keywords: ['lecture', 'reader', 'manga', 'page', 'lecteur manga'],
    ),
    SettingsHubItem(
      title: l10n.player_video,
      subtitle: l10n.settings_player_subtitle,
      icon: Broken.play_circle,
      route: '/playerOverview',
      group: SettingsHubGroup.playback,
      keywords: [
        'video',
        'vidéo',
        'player',
        'lecteur',
        'watch',
        'lecteur vidéo',
      ],
    ),
    SettingsHubItem(
      title: l10n.settings_music_hub,
      subtitle: l10n.settings_music_hub_subtitle,
      icon: Broken.music_playlist,
      route: '/MusicHubSettings',
      group: SettingsHubGroup.playback,
      keywords: ['musique', 'music', 'audio', 'namida'],
    ),
    SettingsHubItem(
      title: l10n.browse,
      subtitle: l10n.settings_browse_subtitle,
      icon: Broken.global_search,
      route: '/browseS',
      group: SettingsHubGroup.playback,
      keywords: ['browse', 'explorer', 'source', 'extension'],
    ),
    SettingsHubItem(
      title: l10n.downloads,
      subtitle: l10n.settings_downloads_subtitle,
      icon: Broken.document_download,
      route: '/downloads',
      group: SettingsHubGroup.data,
      keywords: ['téléchargement', 'download'],
    ),
    SettingsHubItem(
      title: l10n.data_and_storage,
      subtitle: l10n.settings_auto_backup_subtitle,
      icon: Broken.document_download,
      route: '/autoBackup',
      group: SettingsHubGroup.data,
      keywords: [
        'sauvegarde',
        'backup',
        'restauration',
        'restore',
        'cache',
        'réglages',
        'settings',
        'bibliothèque',
      ],
    ),
    SettingsHubItem(
      title: l10n.tracking,
      subtitle: l10n.settings_tracking_subtitle,
      icon: Broken.refresh_circle,
      route: '/track',
      group: SettingsHubGroup.data,
      keywords: ['tracking', 'suivi', 'anilist', 'myanimelist', 'mal'],
    ),
    SettingsHubItem(
      title: l10n.syncing,
      subtitle: l10n.settings_sync_subtitle,
      icon: Broken.cloud_connection,
      route: '/sync',
      group: SettingsHubGroup.data,
      keywords: ['sync', 'synchronisation', 'cloud'],
    ),
    if (kIsWeb)
      SettingsHubItem(
        title: l10n.settings_remote_connection,
        subtitle: l10n.settings_remote_connection_subtitle,
        icon: Broken.link,
        route: '/remoteSetup',
        group: SettingsHubGroup.system,
        keywords: ['remote', 'distant', 'connexion', 'web'],
      )
    else
      SettingsHubItem(
        title: l10n.settings_remote_mode,
        subtitle: l10n.settings_remote_mode_subtitle,
        icon: Broken.wifi_square,
        route: '/remoteMode',
        group: SettingsHubGroup.system,
        keywords: ['remote', 'distant', 'wifi', 'tethering'],
      ),
    SettingsHubItem(
      title: l10n.advanced,
      subtitle: l10n.settings_advanced_subtitle,
      icon: Broken.setting_4,
      route: '/advanced',
      group: SettingsHubGroup.system,
      keywords: ['avancé', 'advanced', 'debug', 'cache', 'logs'],
    ),
    SettingsHubItem(
      title: l10n.about,
      subtitle: l10n.settings_about_subtitle,
      icon: Broken.info_circle,
      route: '/about',
      group: SettingsHubGroup.system,
      keywords: ['à propos', 'about', 'version', 'info'],
    ),
  ];
}
