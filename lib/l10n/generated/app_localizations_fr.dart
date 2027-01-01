// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get library => 'Bibliothèque';

  @override
  String get updates => 'Nouveautés';

  @override
  String get history => 'Historique';

  @override
  String get browse => 'Explorer';

  @override
  String get more => 'Plus';

  @override
  String get open_random_entry => 'Ouvrir une entrée au hasard';

  @override
  String get import => 'Importer';

  @override
  String get filter => 'Filtre';

  @override
  String get ignore_filters => 'Ignorer les filtres';

  @override
  String get downloaded => 'Téléchargé';

  @override
  String get unread => 'Non lus';

  @override
  String get unwatched => 'Non regardé';

  @override
  String get started => 'Commencé';

  @override
  String get bookmarked => 'Signets';

  @override
  String get sort => 'Trier';

  @override
  String get alphabetically => 'Alphabétiquement';

  @override
  String get last_read => 'Dernier lu';

  @override
  String get last_watched => 'Dernièrement regardé';

  @override
  String get last_update_check => 'Dernière mise à jour';

  @override
  String last_entry_delete_warning(
    num count,
    Object entryType,
    Object entryTypePlural,
    Object mediaType,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Tu es en train de supprimer les $count $entryTypePlural de ce $mediaType de ta bibliothèque.',
      one:
          'Tu es en train de supprimer le seul $entryType de ce $mediaType de ta bibliothèque.',
    );
    return '$_temp0\nÇa va aussi supprimer tout le $mediaType de ta bibliothèque.\n\nNote : Les fichiers ne seront pas supprimés.';
  }

  @override
  String get chapter => 'chapitre';

  @override
  String get episode => 'épisode';

  @override
  String get unread_count => 'Nombre de non-lus';

  @override
  String get unwatched_count => 'Nombre non vu';

  @override
  String get latest_chapter => 'Dernier chapitre';

  @override
  String get latest_episode => 'Dernier épisode';

  @override
  String get date_added => 'Date ajoutée';

  @override
  String get display => 'Affichage';

  @override
  String get display_mode => 'Mode d\'affichage';

  @override
  String get compact_grid => 'Grille compacte';

  @override
  String get compression_level => 'Niveau de compression';

  @override
  String compression_info(Object level) {
    return 'La compression plus élevée = moins d\'espace mais plus d\'utilisation CPU. Par défaut: $level';
  }

  @override
  String get comfortable_grid => 'Grille espacée';

  @override
  String get cover_only_grid => 'Grille avec seulement la couverture';

  @override
  String get list => 'Liste';

  @override
  String get badges => 'Badges';

  @override
  String get downloaded_chapters => 'Chapitres téléchargés';

  @override
  String get downloaded_episodes => 'Épisodes téléchargés';

  @override
  String get language => 'Langue';

  @override
  String get local_source => 'Source locale';

  @override
  String get overlay => 'Superposition';

  @override
  String get show_unread_chapters => 'Chapitres non lus';

  @override
  String get random => 'Aléatoire';

  @override
  String get release_date => 'Date de sortie';

  @override
  String get folder_name => 'Nom du dossier';

  @override
  String get chapter_fetch_date => 'Date de récupération du chapitre';

  @override
  String get nsfw_only => 'R18';

  @override
  String get tabs => 'Onglets';

  @override
  String get show_category_tabs => 'Afficher les onglets des catégories';

  @override
  String get show_numbers_of_items => 'Afficher le nombre d’entrées';

  @override
  String get other => 'Autre';

  @override
  String get show_continue_reading_buttons =>
      'Afficher le bouton Continuer la lecture';

  @override
  String get show_continue_watching_buttons =>
      'Afficher les boutons de reprise';

  @override
  String get empty_library => 'Votre bibliothèque est vide';

  @override
  String get library_title => 'Bibliothèque';

  @override
  String get library_empty_title => 'Votre liste est vide';

  @override
  String get library_empty_hint => 'Touchez + sur une affiche pour l\'ajouter.';

  @override
  String get library_empty_cta => 'Explorer';

  @override
  String get library_search_hint => 'Rechercher dans ma bibliothèque';

  @override
  String get library_tab_watch => 'Watch';

  @override
  String get library_tab_shorts => 'Shorts';

  @override
  String get search => 'Rechercher...';

  @override
  String get no_recent_updates => 'Aucune mise à jour disponible';

  @override
  String get remove_everything => 'Tout retirer';

  @override
  String get remove_everything_msg =>
      'Êtes-vous sûr(e) ? Tout l\'historique sera effacé.';

  @override
  String get remove_all_update_msg =>
      'Êtes-vous sûr ? Toute la mise à jour sera effacée';

  @override
  String get ok => 'OK';

  @override
  String get cancel => 'Annuler';

  @override
  String get remove => 'Supprimer';

  @override
  String get remove_history_msg =>
      'Ceci enlèvera la date de lecture de ce chapitre. Êtes-vous sûr(e) ?';

  @override
  String get last_used => 'Dernière utilisée';

  @override
  String get pinned => 'Épinglé';

  @override
  String get sources => 'Sources';

  @override
  String get install => 'Installer';

  @override
  String get update => 'Mettre à jour';

  @override
  String get latest => 'Récents';

  @override
  String get extensions => 'Extensions';

  @override
  String get migrate => 'Migrer';

  @override
  String get mass_migration_title => 'Migration massive';

  @override
  String get local_link_action => 'Relier à une extension';

  @override
  String get local_link_action_desc =>
      'Récupère la cover et les infos d\'une extension et déplace les téléchargements dans son dossier';

  @override
  String get local_link_title => 'Relier les entrées locales';

  @override
  String get local_link_intro =>
      'Sélectionne des vidéos ou mangas locaux, puis choisis l\'extension qui doit fournir la cover, la description et les infos. Les fichiers téléchargés sont déplacés dans son dossier.';

  @override
  String get local_link_choose_source => 'Choisir l\'extension';

  @override
  String local_link_confirm(int count, String source) {
    return 'Relier $count élément(s) à $source ? Les fichiers téléchargés seront déplacés dans son dossier.';
  }

  @override
  String get local_link_no_items => 'Aucun élément local à relier.';

  @override
  String local_link_result(int success, int failed) {
    return '$success relié(s), $failed échec(s)';
  }

  @override
  String local_link_more_failures(int count) {
    return 'Et $count autre(s)…';
  }

  @override
  String get mass_migration_preview_items => 'Aperçu des éléments';

  @override
  String get mass_migration_destination_source => 'Destination source';

  @override
  String get mass_migration_no_library_items =>
      'No library items are available for mass migration.';

  @override
  String get mass_migration_no_destination_sources =>
      'No installed destination sources are available.';

  @override
  String get mass_migration_installed => 'Installed';

  @override
  String mass_migration_items_ready_for_review(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items ready for review',
      one: '1 item ready for review',
    );
    return '$_temp0';
  }

  @override
  String mass_migration_item_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get mass_migration_select_destination_source =>
      'Select destination source';

  @override
  String mass_migration_finding_matches(Object source, Object language) {
    return 'Finding matches in $source • $language';
  }

  @override
  String mass_migration_processing_item(int current, int total) {
    return 'Processing item $current of $total';
  }

  @override
  String get mass_migration_waiting_next_item =>
      'Waiting 2 seconds before the next item...';

  @override
  String get mass_migration_waiting_next_migration =>
      'Waiting 2 seconds before the next migration...';

  @override
  String mass_migration_matched_so_far(int count) {
    return 'Matched so far: $count';
  }

  @override
  String mass_migration_no_match_count(int count) {
    return 'No match: $count';
  }

  @override
  String mass_migration_review_matches(Object source) {
    return 'Review matches for $source';
  }

  @override
  String mass_migration_found_matches(int count) {
    return 'Found matches: $count';
  }

  @override
  String mass_migration_no_matches(int count) {
    return 'No matches: $count';
  }

  @override
  String mass_migration_selected_to_migrate(int count) {
    return 'Selected to migrate: $count';
  }

  @override
  String get mass_migration_finish_review => 'Finish review';

  @override
  String mass_migration_migrate_selected(int count) {
    return 'Migrate selected items ($count)';
  }

  @override
  String mass_migration_migrating_selected(Object source) {
    return 'Migrating selected items to $source';
  }

  @override
  String get mass_migration_no_items_selected =>
      'No items selected for migration.';

  @override
  String mass_migration_migrating_item(int current, int total) {
    return 'Migrating item $current of $total';
  }

  @override
  String get mass_migration_complete => 'Mass migration complete';

  @override
  String get mass_migration_complete_success_message =>
      'All selected items were processed successfully.';

  @override
  String get mass_migration_complete_partial_message =>
      'Migration finished with a few items that still need manual attention.';

  @override
  String mass_migration_route_summary(Object source, Object destination) {
    return '$source → $destination';
  }

  @override
  String get mass_migration_processed => 'Processed';

  @override
  String get mass_migration_matched => 'Matched';

  @override
  String get mass_migration_migrated => 'Migrated';

  @override
  String get mass_migration_skipped => 'Skipped';

  @override
  String get mass_migration_failed => 'Failed';

  @override
  String get mass_migration_failed_items => 'Failed Items';

  @override
  String get mass_migration_exit => 'Exit Mass Migration';

  @override
  String get mass_migration_no_destination_match =>
      'No destination match found';

  @override
  String mass_migration_query(Object query) {
    return 'Query: $query';
  }

  @override
  String get mass_migration_skip => 'Skip';

  @override
  String get mass_migration_loading => 'Loading...';

  @override
  String get mass_migration_choose_another_result => 'Choose another result';

  @override
  String get mass_migration_source_chapters => 'Source chapters';

  @override
  String get mass_migration_destination_chapters => 'Destination chapters';

  @override
  String mass_migration_chapter_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String mass_migration_source_chapter_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count source chapters',
      one: '1 source chapter',
    );
    return '$_temp0';
  }

  @override
  String mass_migration_destination_chapter_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count destination chapters',
      one: '1 destination chapter',
    );
    return '$_temp0';
  }

  @override
  String get mass_migration_no_chapters_found => 'No chapters found.';

  @override
  String mass_migration_and_more_chapters(int count) {
    return 'And $count more...';
  }

  @override
  String get mass_migration_unknown_title => 'Unknown title';

  @override
  String get mass_migration_unknown_match => 'Unknown match';

  @override
  String get mass_migration_unknown_source => 'Unknown source';

  @override
  String get mass_migration_unknown_chapter => 'Unknown chapter';

  @override
  String get migrate_confirm => 'Migrer vers une autre source';

  @override
  String get clean_database => 'Nettoyer la base de données';

  @override
  String cleaned_database(Object x) {
    return 'Base de données nettoyée ! $x entrées supprimées';
  }

  @override
  String get clean_database_desc =>
      'Cela supprimera tous les éléments qui ne sont pas ajoutés à la bibliothèque !';

  @override
  String get incognito_mode => 'Mode navigation privée';

  @override
  String get incognito_mode_description => 'Suspend l\'historique de lecture';

  @override
  String get downloaded_only => 'Téléchargés uniquement';

  @override
  String get downloaded_only_description =>
      'Afficher uniquement les entrées téléchargées dans votre bibliothèque';

  @override
  String get download_queue => 'File de téléchargement';

  @override
  String get categories => 'Catégories';

  @override
  String get statistics => 'Statistiques';

  @override
  String get settings => 'Paramètres';

  @override
  String get about => 'À propos';

  @override
  String get help => 'Aide';

  @override
  String get no_downloads => 'Aucun téléchargement en cours';

  @override
  String get edit_categories => 'Modifier les catégories';

  @override
  String get edit_categories_description =>
      'Vous n\'avez aucune catégorie. Appuyez sur le bouton « + » pour en créer une afin d\'organiser votre bibliothèque.';

  @override
  String get add => 'Ajouter';

  @override
  String get add_category => 'Ajouter une catégorie';

  @override
  String get name => 'Nom';

  @override
  String get category_name_required => '*obligatoire';

  @override
  String get add_category_error_exist =>
      'Une catégorie avec ce nom existe déjà !';

  @override
  String get delete_category => 'Effacer catégorie';

  @override
  String delete_category_msg(Object name) {
    return 'Souhaitez-vous supprimer la catégorie $name?';
  }

  @override
  String get rename_category => 'Renommer la catégorie';

  @override
  String get general => 'Général';

  @override
  String get general_subtitle => 'Langue de l\'application';

  @override
  String get app_language => 'Langue de l\'application';

  @override
  String get default_subtitle_language => 'Langue des sous-titres par défaut';

  @override
  String get appearance => 'Apparence';

  @override
  String get appearance_subtitle => 'Thème, format de la date et de l\'heure';

  @override
  String get theme => 'Thème';

  @override
  String get sleep_timer => 'Minuteur';

  @override
  String get sleep_timer_off => 'Arrêt';

  @override
  String sleep_timer_minutes(int count) {
    return '$count min';
  }

  @override
  String get dark_mode => 'Mode sombre';

  @override
  String get follow_system_theme => 'Suivre le thème du système';

  @override
  String get on => 'Activé';

  @override
  String get off => 'Desactivé';

  @override
  String get pure_black_dark_mode => 'Mode noir pur';

  @override
  String get timestamp => 'Horodatage';

  @override
  String get relative_timestamp => 'Horodatages relatifs';

  @override
  String get relative_timestamp_short => 'Court (Aujourd\'hui, Hier)';

  @override
  String get relative_timestamp_long => 'Long (Court+, il y a n jours)';

  @override
  String get date_format => 'Format de date';

  @override
  String get reader => 'Lecteur';

  @override
  String get reader_manga => 'Lecteur manga';

  @override
  String get refresh => 'Actualiser';

  @override
  String get reader_subtitle => 'Mode de lecture, affichage, navigation';

  @override
  String get default_reading_mode => 'Mode de lecture par défaut';

  @override
  String get reading_mode_vertical => 'Vertical';

  @override
  String get reading_mode_horizontal => 'Horizontal';

  @override
  String get reading_mode_left_to_right => 'De gauche à droite';

  @override
  String get reading_mode_right_to_left => 'De droite à gauche';

  @override
  String get reading_mode_vertical_continuous => 'Vertical continu';

  @override
  String get reading_mode_webtoon => 'Webtoon';

  @override
  String get double_tap_animation_speed =>
      'Vitesse d\'animation du double-clic';

  @override
  String get normal => 'Normale';

  @override
  String get fast => 'Rapide';

  @override
  String get no_animation => 'Sans animation';

  @override
  String get animate_page_transitions => 'Activer les transitions';

  @override
  String get crop_borders => 'Rogner les bordures';

  @override
  String get downloads => 'Téléchargements';

  @override
  String get downloads_subtitle => 'Paramètres de téléchargement';

  @override
  String get download_location => 'Répertoire de téléchargement';

  @override
  String get custom_location => 'Répertoire personnalisé';

  @override
  String get only_on_wifi => 'Uniquement en Wi-Fi';

  @override
  String get save_as_cbz_archive => 'Enregistrer comme archive CBZ';

  @override
  String get delete_download_after_reading => 'Supprimer après la lecture';

  @override
  String get concurrent_downloads => 'Téléchargements simultanés';

  @override
  String get browse_subtitle => 'Sources, extensions, recherche globale';

  @override
  String get only_include_pinned_sources =>
      'N\'inclure que les sources épinglées';

  @override
  String get nsfw_sources => 'Contenu +18';

  @override
  String get nsfw_sources_show =>
      'Afficher dans les listes de sources et d\'extensions';

  @override
  String get nsfw_sources_info =>
      'Ceci n\'empêche pas les extensions non officielles ou potentiellement mal signalées de diffuser du contenu +18 dans l\'application.';

  @override
  String get version => 'Version';

  @override
  String get check_for_update => 'Rechercher des mises à jour';

  @override
  String get logs_on => 'Activer la journalisation';

  @override
  String get share_app_logs => 'Partager les journaux de l\'application';

  @override
  String get no_app_logs => 'Aucun fichier log.txt disponible !';

  @override
  String get failed => 'Échoué !';

  @override
  String n_days_ago(Object days) {
    return 'Il y a $days jours';
  }

  @override
  String get today => 'Aujourd\'hui';

  @override
  String get yesterday => 'Hier';

  @override
  String get a_week_ago => 'Il y a une semaine';

  @override
  String get next_week => 'La semaine prochaine';

  @override
  String get add_to_library => 'Ajouter à la bibliothèque';

  @override
  String get added_to_library => 'Ajouté à la bibliothèque';

  @override
  String get completed => 'Terminé';

  @override
  String get ongoing => 'En cours';

  @override
  String get on_hiatus => 'En pause';

  @override
  String get canceled => 'Annulé';

  @override
  String get publishing_finished => 'Publication terminée';

  @override
  String get unknown => 'Inconnue';

  @override
  String get designer => 'Dessinateur';

  @override
  String get set_categories => 'Ajouter une catégorie';

  @override
  String get edit => 'Modifier';

  @override
  String get in_library => 'Dans la bibliothèque';

  @override
  String get filter_scanlator_groups => 'Filtrer les groupes des traducteurs';

  @override
  String get reset => 'Réinitialiser';

  @override
  String get by_source => 'Par source';

  @override
  String get by_chapter_number => 'Par numéro de chapitre';

  @override
  String get by_episode_number => 'Par numéro d\'épisode';

  @override
  String get by_upload_date => 'Par date de téléversement';

  @override
  String get source_title => 'Titre de la source';

  @override
  String get chapter_number => 'Numéro de chapitre';

  @override
  String get episode_number => 'Numéro d\'épisode';

  @override
  String get copy => 'Copier';

  @override
  String get search_in_extension => 'Rechercher dans l\'extension';

  @override
  String get share => 'Partager';

  @override
  String n_chapters(Object n) {
    return '$n chapitres';
  }

  @override
  String get no_description => 'Aucune description';

  @override
  String get resume => 'Reprendre';

  @override
  String get read => 'Commencer';

  @override
  String get watch => 'Vidéos';

  @override
  String get popular => 'Populaire';

  @override
  String get open_in_browser => 'Ouvrir dans le navigateur';

  @override
  String get clear_cookie => 'Effacer les cookies';

  @override
  String get show_page_number => 'Afficher le numéro des pages';

  @override
  String get from_library => 'De la bibliothèque';

  @override
  String get downloaded_chapter => 'Chapitres téléchargés';

  @override
  String page(Object page) {
    return 'Page $page';
  }

  @override
  String get global_search => 'Recherche globale';

  @override
  String get color_blend_level => 'Mélange des couleurs';

  @override
  String current(Object char) {
    return 'En cours $char';
  }

  @override
  String finished(Object char) {
    return 'Terminé $char';
  }

  @override
  String next(Object char) {
    return 'Suivant $char';
  }

  @override
  String previous(Object char) {
    return 'Précédent $char';
  }

  @override
  String get no_more_chapter => 'C\'était le dernier chapitre';

  @override
  String get no_result => 'Aucun résultat';

  @override
  String get send => 'Envoyer';

  @override
  String get delete => 'Supprimer';

  @override
  String get start_downloading => 'Commencer à télécharger';

  @override
  String get retry => 'Réessayer';

  @override
  String get add_chapters => 'Ajouter des chapitres';

  @override
  String get delete_chapters => 'Supprimer le chapitre ?';

  @override
  String get default0 => 'défaut';

  @override
  String get total_chapters => 'Nombre de chapitres';

  @override
  String get total_episodes => 'Total des épisodes';

  @override
  String get import_local_file => 'Importer des fichiers';

  @override
  String get import_files => 'Fichiers';

  @override
  String get split_epub_chapters => 'Diviser en chapitres';

  @override
  String get split_epub_chapters_description =>
      'Importer chaque chapitre EPUB comme une entrée séparée';

  @override
  String get nothing_read_recently => 'Rien de lu recemment';

  @override
  String get status => 'Statut';

  @override
  String get not_started => 'Pas commencé';

  @override
  String get score => 'Note';

  @override
  String get start_date => 'Date de début';

  @override
  String get finish_date => 'Date de fin';

  @override
  String get reading => 'En cours';

  @override
  String get on_hold => 'En pause';

  @override
  String get dropped => 'Abandonné';

  @override
  String get plan_to_read => 'À lire';

  @override
  String get re_reading => 'Relecture';

  @override
  String get chapters => 'Chapitres';

  @override
  String get add_tracker => 'Ajouter le suivi';

  @override
  String get one_tracker => 'Suivi par 1 service';

  @override
  String n_tracker(Object n) {
    return 'Suivi par $n services';
  }

  @override
  String get tracking => 'Suivi';

  @override
  String get syncing => 'Synchronisation';

  @override
  String get sync_password => 'Mot de passe (au moins 8 caractères)';

  @override
  String get sync_logged => 'Connexion réussie';

  @override
  String get syncing_subtitle =>
      'Synchronisez votre progression sur plusieurs appareils via un serveur auto-hébergé. Consultez notre serveur discord pour plus d\'informations !';

  @override
  String get last_sync_manga => 'Dernière synchro du manga à :';

  @override
  String get last_sync_history => 'Dernière synchro historique au :';

  @override
  String get last_sync_update =>
      'Dernière mise à jour de la synchronisation au :';

  @override
  String get sync_server => 'Adresse du serveur de synchronisation';

  @override
  String get sync_login_invalid_creds => 'E-mail ou mot de passe invalide';

  @override
  String get sync_starting => 'Synchronisation de départ...';

  @override
  String get sync_finished => 'Synchronisation terminée';

  @override
  String get sync_failed => 'Échec de la synchronisation';

  @override
  String get sync_button_sync => 'Synchroniser les progrès';

  @override
  String get sync_button_upload => 'Téléverser uniquement';

  @override
  String get sync_button_upload_info =>
      'Cette opération remplacera complètement les données distantes par les données locales !';

  @override
  String get sync_button_download => 'Télécharger uniquement';

  @override
  String get sync_button_download_info =>
      'Cette opération remplacera complètement les données locales par les données distantes !';

  @override
  String get sync_on => 'Activer la synchronisation';

  @override
  String get sync_auto => 'Synchronisation automatique';

  @override
  String get sync_auto_warning =>
      'La synchronisation automatique est actuellement une fonctionnalité expérimentale !';

  @override
  String get sync_auto_off => 'Désactivé';

  @override
  String get sync_auto_5_minutes => 'Toutes les 5 minutes';

  @override
  String get sync_auto_10_minutes => 'Toutes les 10 minutes';

  @override
  String get sync_auto_30_minutes => 'Toutes les 30 minutes';

  @override
  String get sync_auto_1_hour => 'Toutes les 1 heure';

  @override
  String get sync_auto_3_hours => 'Toutes les 3 heures';

  @override
  String get sync_auto_6_hours => 'Toutes les 6 heures';

  @override
  String get sync_auto_12_hours => 'Toutes les 12 heures';

  @override
  String get server_error => 'Erreur du serveur !';

  @override
  String get dialog_confirm => 'Confirmer';

  @override
  String get description => 'Description';

  @override
  String get reorder_navigation => 'Personnaliser la navigation';

  @override
  String get reorder_navigation_description =>
      'Réorganisez et ajustez chaque navigation selon vos besoins.';

  @override
  String get full_screen_player => 'Utiliser le mode plein écran';

  @override
  String get full_screen_player_info =>
      'Utiliser automatiquement le mode plein écran lors de la lecture d\'une vidéo.';

  @override
  String episode_progress(Object n) {
    return 'Progression: $n';
  }

  @override
  String n_episodes(Object n) {
    return '$n épisodes';
  }

  @override
  String get manga_sources => 'Sources des mangas';

  @override
  String get anime_sources => 'Sources d\'animés';

  @override
  String get novel_sources => 'Sources de romans';

  @override
  String get anime_extensions => 'Extensions Watch';

  @override
  String get manga_extensions => 'Extensions des mangas';

  @override
  String get novel_extensions => 'Extensions de romans';

  @override
  String get extension_settings => 'Paramètres de l\'extension';

  @override
  String get anime => 'Anime';

  @override
  String get manga => 'Manga';

  @override
  String get novel => 'Roman';

  @override
  String get library_no_category_exist =>
      'Vous n\'avez pas encore de catégories';

  @override
  String get watching => 'En lecture';

  @override
  String get plan_to_watch => 'À regarder';

  @override
  String get re_watching => 'Revisionnage';

  @override
  String get episodes => 'Épisodes';

  @override
  String get download => 'Télécharger';

  @override
  String get new_update_available => 'Une nouvelle version est disponible';

  @override
  String app_version(Object v) {
    return 'Version de l\'application : v$v';
  }

  @override
  String get searching_for_updates => 'Vérification des mise à jours';

  @override
  String get no_new_updates_available => 'Aucune mise à jours disponible';

  @override
  String get uninstall => 'Désinstaller';

  @override
  String get plugin_default_badge => 'Par défaut';

  @override
  String get plugin_requires_authentication => 'Authentification requise';

  @override
  String get supports_scrobbling => 'Scrobbling';

  @override
  String uninstall_extension(Object ext) {
    return 'Désinstaller l\'extension $ext?';
  }

  @override
  String get langauage => 'Langue';

  @override
  String get extension_detail => 'Informations de l\'extension';

  @override
  String get scale_type => 'Type de mise à l\'échelle';

  @override
  String get scale_type_fit_screen => 'Adapter à l\'écran';

  @override
  String get scale_type_stretch => 'Étirer';

  @override
  String get scale_type_fit_width => 'Adapter à la largeur';

  @override
  String get scale_type_fit_height => 'Adapter à la hauteur';

  @override
  String get scale_type_original_size => 'Taille originale';

  @override
  String get scale_type_smart_fit => 'Adaptation intelligente';

  @override
  String get page_preload_amount => 'Nombre de page à précharger';

  @override
  String get page_preload_amount_subtitle =>
      'Le nombre de pages à précharger pendant la lecture. De plus grandes valeurs rendront la lecture plus fluide au coût d\'un plus grand cache et d\'une plus grande utilisation de données.';

  @override
  String get image_loading_error => 'L\'image n\'a pas pu être chargée';

  @override
  String get add_episodes => 'Ajouter Épisodes';

  @override
  String get video_quality => 'Qualité';

  @override
  String get video_subtitle => 'Sous-titre';

  @override
  String get check_for_extension_updates =>
      'Vérifier les mise à jour d\'extensions';

  @override
  String get auto_extensions_updates => 'Mises à jour auto des extensions';

  @override
  String get auto_extensions_updates_subtitle =>
      'Mettra automatiquement à jour l\'extension lorsqu\'une nouvelle version est disponible.';

  @override
  String get check_for_app_updates =>
      'Vérifier les mises à jour de l\'application au démarrage';

  @override
  String get reading_mode => 'Mode de lecture';

  @override
  String get custom_filter => 'Filtre personnalisé';

  @override
  String get background_color => 'Couleur de fond';

  @override
  String get white => 'Blanc';

  @override
  String get black => 'Noir';

  @override
  String get grey => 'Gris';

  @override
  String get automaic => 'Automatique';

  @override
  String get preferred_domain => 'Domaine préféré';

  @override
  String get load_more => 'Charger plus';

  @override
  String get cancel_all_for_this_series => 'Tout annuler pour cette serie';

  @override
  String get login => 'Connexion';

  @override
  String login_into(Object tracker) {
    return 'Connexion à $tracker';
  }

  @override
  String get email_adress => 'Adresse couriel';

  @override
  String get password => 'Mot de passe';

  @override
  String log_out_from(Object tracker) {
    return 'Se déconnecter de $tracker ?';
  }

  @override
  String get log_out => 'Se déconnecter';

  @override
  String get update_pending => 'Mises à jour en attente';

  @override
  String get update_all => 'Tout mettre à jour';

  @override
  String get backup_and_restore => 'Sauvegarder et restaurer';

  @override
  String get create_backup => 'Créer une sauvegarde';

  @override
  String get create_backup_dialog_title => 'Que voulez-vous sauvegarder ?';

  @override
  String get create_backup_subtitle =>
      'Peut être utilisé pour restaurer la bibliothèque actuelle';

  @override
  String get restore_backup => 'Restaurer une sauvegarde';

  @override
  String get restore_backup_subtitle =>
      'Restaurer la bibliothèque à partir d\'un fichier de sauvegarde';

  @override
  String get automatic_backups => 'Sauvegardes automatiques';

  @override
  String get backup_frequency => 'Fréquence de sauvegarde';

  @override
  String get backup_location => 'Dossier de sauvegarde';

  @override
  String get backup_options => 'Options de sauvegarde';

  @override
  String get backup_options_dialog_title => 'Que voulez-vous sauvegarder ?';

  @override
  String get backup_options_subtitle =>
      'Quelle information inclure dans le fichier de sauvegarde';

  @override
  String get backup_and_restore_warning_info =>
      'Vous devez égalemement conserver des copies des sauvegardes à d\'atures endroits';

  @override
  String get library_entries => 'Entrées de la bibliothèque';

  @override
  String get chapters_and_episode => 'Chapitres et épisodes';

  @override
  String get every_6_hours => 'Toutes les 6 heures';

  @override
  String get every_12_hours => 'Toutes les 12 heures';

  @override
  String get daily => 'Tous les jours';

  @override
  String get every_2_days => 'Tous les 2 jours';

  @override
  String get weekly => 'Chaque semaine';

  @override
  String get restore_backup_warning_title =>
      'La restauration d\'une sauvegarde écrasera toutes les données existantes.\n\nContinuer la restauration ?';

  @override
  String get services => 'Services';

  @override
  String get tracking_warning_info =>
      'Synchronisation à sens unique pour mettre à jour la progression du chapitre dans les services de suivi. Configurez le suivi des entrées individuelles à partir de leur boutton de suivi.';

  @override
  String get tracking_no_service =>
      'Aucun service de suivi n\'est encore connecté.';

  @override
  String get tracking_connect_service => 'Connecter un service';

  @override
  String get use_page_tap_zones => 'Utiliser les zones tactiles';

  @override
  String get manage_trackers => 'Gérer les suivis';

  @override
  String get restore => 'Restaurer';

  @override
  String get backups => 'Sauvegardes';

  @override
  String get by_scanlator => 'Par traducteur';

  @override
  String get by_name => 'Par nom';

  @override
  String get installed => 'Installé';

  @override
  String get auto_scroll => 'Défilement automatique';

  @override
  String get video_audio => 'Audio';

  @override
  String get video_audio_info =>
      'Langues préférées, correction de la hauteur tonale, canaux audio';

  @override
  String get player => 'Lecteur';

  @override
  String get player_video => 'Lecteur vidéo';

  @override
  String get markEpisodeAsSeenSetting =>
      'À quel moment marquer l\'épisode comme vu';

  @override
  String get default_skip_intro_length =>
      'Longueur par défaut du passage de l\'intro';

  @override
  String get default_playback_speed_length =>
      'Longueur par défaut de la vitesse de lecture';

  @override
  String get updateProgressAfterReading =>
      'Synchroniser la progression après lecture';

  @override
  String get no_sources_installed => 'Aucune source installée !';

  @override
  String get show_extensions => 'Afficher les extensions';

  @override
  String get default_skip_forward_skip_length => 'Longueur de saut par défaut';

  @override
  String get aniskip_requires_info =>
      'AniSkip nécessite que l\'anime soit suivi sur MAL ou Anilist pour fonctionner.';

  @override
  String get enable_aniskip => 'Activer AniSkip';

  @override
  String get enable_auto_skip => 'Activer le saut automatique';

  @override
  String get aniskip_button_timeout => 'Délai du bouton';

  @override
  String get skip_opening => 'Passer l\'opening';

  @override
  String get skip_ending => 'Passer l\'ending';

  @override
  String get fullscreen => 'Plein écran';

  @override
  String get update_library => 'Mettre à jour la bibliothèque';

  @override
  String updating_library(Object cur, Object failed, Object max) {
    return 'Mise à jour de la bibliothèque ($cur / $max) - Échec: $failed';
  }

  @override
  String get next_chapter => 'Chapitre suivant';

  @override
  String get next_5_chapters => '5 chapitres suivants';

  @override
  String get next_10_chapters => '10 chapitres suivants';

  @override
  String get next_25_chapters => '25 chapitres suivants';

  @override
  String get all_chapters => 'Tous les chapitres';

  @override
  String get next_episode => 'Épisode suivant';

  @override
  String get next_5_episodes => '5 épisodes suivants';

  @override
  String get next_10_episodes => '10 épisodes suivants';

  @override
  String get next_25_episodes => '25 épisodes suivants';

  @override
  String get all_episodes => 'Tous les épisodes';

  @override
  String get cover_saved => 'Couverture enregistrée';

  @override
  String get set_as_cover => 'Définir comme couverture';

  @override
  String get use_this_as_cover_art =>
      'Utiliser ceci comme illustration de couverture ?';

  @override
  String get save => 'Enregistrer';

  @override
  String get picture_saved => 'Image enregistrée';

  @override
  String get cover_updated => 'Couverture mise à jour';

  @override
  String get include_subtitles => 'Inclure les sous-titres';

  @override
  String get blend_mode_default => 'Par défaut';

  @override
  String get blend_mode_multiply => 'Multiplier';

  @override
  String get blend_mode_screen => 'Écran';

  @override
  String get blend_mode_overlay => 'Incrustation';

  @override
  String get blend_mode_colorDodge => 'Densité Couleur';

  @override
  String get blend_mode_lighten => 'Éclaircir';

  @override
  String get blend_mode_colorBurn => 'Incandescence';

  @override
  String get blend_mode_darken => 'Assombrir';

  @override
  String get blend_mode_difference => 'Différence';

  @override
  String get blend_mode_saturation => 'Saturation';

  @override
  String get blend_mode_softLight => 'Lumière Douce';

  @override
  String get blend_mode_plus => 'Ajout';

  @override
  String get blend_mode_exclusion => 'Exclusion';

  @override
  String get custom_color_filter => 'Filtre de couleur personnalisé';

  @override
  String get color_filter_blend_mode => 'Mode de fusion du filtre de couleur';

  @override
  String get enable_all => 'Activer tout';

  @override
  String get disable_all => 'Désactiver tout';

  @override
  String get font => 'Police';

  @override
  String get color => 'Couleur';

  @override
  String get font_size => 'Taille de police';

  @override
  String get text => 'Texte';

  @override
  String get border => 'Bordure';

  @override
  String get background => 'Arrière-plan';

  @override
  String get no_subtite_warning_message =>
      'N\'a aucun effet car il n\'y a pas de pistes de sous-titres dans cette vidéo';

  @override
  String get grid_size => 'Taille de la grille';

  @override
  String n_per_row(Object n) {
    return '$n par ligne';
  }

  @override
  String get horizontal_continious => 'Horizontal continu';

  @override
  String get edit_code => 'Modifier le code';

  @override
  String get use_libass => 'Activer libass';

  @override
  String get use_libass_info =>
      'Utilisez le rendu des sous-titres basé sur libass pour le backend natif.';

  @override
  String get libass_not_disable_message =>
      'Désactivez `use libass` dans les paramètres du lecteur pour pouvoir personnaliser les sous-titres.';

  @override
  String get torrent_stream => 'Flux Torrent';

  @override
  String get add_torrent => 'Ajouter un torrent';

  @override
  String get enter_torrent_hint_text =>
      'Entrez l\'URL du fichier magnet ou torrent';

  @override
  String get torrent_url => 'URL du torrent';

  @override
  String get or => 'OU';

  @override
  String get advanced => 'Avancé';

  @override
  String get advanced_info => 'Configuration mpv';

  @override
  String get use_native_http_client => 'Utiliser le client HTTP natif';

  @override
  String get use_native_http_client_info =>
      'Il supporte automatiquement les fonctionnalités de la plateforme telles que les VPN, et prend en charge plus de fonctionnalités HTTP telles que HTTP/3 et la gestion personnalisée des redirections.';

  @override
  String n_hour_ago(Object hour) {
    return 'Il y a $hour heure';
  }

  @override
  String n_hours_ago(Object hours) {
    return 'Il y a $hours heures';
  }

  @override
  String n_minute_ago(Object minute) {
    return 'Il y a $minute minute';
  }

  @override
  String n_minutes_ago(Object minutes) {
    return 'Il y a $minutes minutes';
  }

  @override
  String n_day_ago(Object day) {
    return 'Il y a $day jour';
  }

  @override
  String get now => 'maintenant';

  @override
  String library_last_updated(Object lastUpdated) {
    return 'Dernière mise à jour de la bibliothèque : $lastUpdated';
  }

  @override
  String get data_and_storage => 'Données et stockage';

  @override
  String get download_location_info =>
      'Utilisé pour les téléchargements de chapitres';

  @override
  String get storage => 'Stockage';

  @override
  String get clear_chapter_and_episode_cache =>
      'Effacer le cache des chapitres et épisodes';

  @override
  String get cache_cleared => 'Cache effacé';

  @override
  String get clear_chapter_or_episode_cache_on_app_launch =>
      'Effacer le cache des chapitres/épisodes au lancement de l\'application';

  @override
  String get app_settings => 'Paramètres de l\'application';

  @override
  String get sources_settings => 'Paramètres des sources';

  @override
  String get include_sensitive_settings =>
      'Inclure les paramètres sensibles (par ex., jetons de connexion des traceurs)';

  @override
  String get create => 'Créer';

  @override
  String get downloads_are_limited_to_wifi =>
      'Les téléchargements sont limités au Wi-Fi uniquement';

  @override
  String get recommendations => 'Recommandations';

  @override
  String get recommendations_similar => 'similaire';

  @override
  String get recommendations_weights => 'Poids des recommandations';

  @override
  String get recommendations_weights_genre => 'Similarité de genre';

  @override
  String get recommendations_weights_setting => 'Similarité de cadre';

  @override
  String get recommendations_weights_synopsis => 'Similarité d\'histoire';

  @override
  String get recommendations_weights_theme => 'Similarité de thème';

  @override
  String get manga_extensions_repo => 'Dépôt d\'extensions de mangas';

  @override
  String get anime_extensions_repo => 'Dépôt d\'extensions Watch';

  @override
  String get novel_extensions_repo => 'Dépôt d\'extensions de romans';

  @override
  String get custom_dns =>
      'DNS personnalisé (laisser vide pour utiliser le DNS système)';

  @override
  String get android_proxy_server => 'Serveur proxy Android (ApkBridge)';

  @override
  String get get_apk_bridge => 'Obtenir ApkBridge';

  @override
  String get get_sync_server => 'Obtenir le serveur de synchronisation ici';

  @override
  String get undefined => 'Indéfini';

  @override
  String get empty_extensions_repo =>
      'Vous n\'avez aucune URL de dépôt ici. Cliquez sur le bouton plus pour en ajouter une !';

  @override
  String get add_extensions_repo => 'Ajouter une URL de dépôt';

  @override
  String get remove_extensions_repo => 'Supprimer l\'URL du dépôt';

  @override
  String get manage_manga_repo_urls => 'Gérer les URL du dépôt de mangas';

  @override
  String get manage_anime_repo_urls => 'Gérer les URL du dépôt Watch';

  @override
  String get manage_novel_repo_urls => 'Gérer les URL du dépôt de romans';

  @override
  String get url_cannot_be_empty => 'L\'URL ne peut pas être vide';

  @override
  String get url_must_end_with_dot_json => 'L\'URL doit se terminer par .json';

  @override
  String get repo_url => 'URL du dépôt';

  @override
  String get invalid_url_format => 'Format d\'URL invalide';

  @override
  String get clear_all_sources => 'Effacer toutes les sources';

  @override
  String get clear_all_sources_msg =>
      'Cela effacera complètement toutes les sources de l\'application. Êtes-vous sûr de vouloir continuer ?';

  @override
  String get sources_cleared => 'Sources effacées !';

  @override
  String get repo_added => 'Dépôt de sources ajouté !';

  @override
  String get add_repo => 'Ajouter un dépôt ?';

  @override
  String get genre_search_library => 'Rechercher un genre dans la bibliothèque';

  @override
  String get genre_search_source => 'Explorer dans la source';

  @override
  String get source_not_added => 'La source n\'est pas installée !';

  @override
  String get load_own_subtitles => 'Charger vos propres sous-titres...';

  @override
  String get search_subtitles => 'Rechercher des sous-titres en ligne...';

  @override
  String extension_notes(Object notes) {
    return 'Notes : $notes';
  }

  @override
  String get unsupported_repo =>
      'Vous avez essayé d\'ajouter un dépôt qui n\'est pas pris en charge. Veuillez consulter le serveur discord pour obtenir de l\'aide!';

  @override
  String get end_of_chapter => 'Fin du chapitre';

  @override
  String get chapter_completed => 'Chapitre terminé';

  @override
  String get continue_to_next_chapter =>
      'Continuez à faire défiler pour lire le chapitre suivant';

  @override
  String get no_next_chapter => 'Pas de prochain chapitre';

  @override
  String get you_have_finished_reading => 'Vous avez terminé la lecture';

  @override
  String get return_to_the_list_of_chapters =>
      'Retournez à la liste des chapitres';

  @override
  String get hwdec => 'Décodeur matériel';

  @override
  String get enable_hardware_accel => 'Accélération matérielle';

  @override
  String get enable_hardware_accel_info =>
      'Activez/désactivez si vous rencontrez des bugs ou des plantages';

  @override
  String get track_library_navigate => 'Accéder à l\'entrée locale existante';

  @override
  String get track_library_add => 'Ajouter à la bibliothèque locale';

  @override
  String get track_library_add_confirm =>
      'Ajouter l\'élément suivi à la bibliothèque locale';

  @override
  String get track_library_not_logged =>
      'Connectez-vous au tracker correspondant pour utiliser cette fonctionnalité !';

  @override
  String get track_library_switch => 'Changer pour un autre tracker';

  @override
  String get go_back => 'Retour';

  @override
  String get merge_library_nav_mobile =>
      'Fusionner la navigation de la bibliothèque sur mobile';

  @override
  String get enable_discord_rpc => 'Activer Discord RPC';

  @override
  String get hide_discord_rpc_incognito =>
      'Masquer Discord RPC en mode Incognito';

  @override
  String get rpc_show_reading_watching_progress =>
      'Afficher le chapitre actuel dans Discord (nécessite un redémarrage)';

  @override
  String get rpc_show_title => 'Afficher le titre actuel dans Discord';

  @override
  String get rpc_show_cover_image =>
      'Afficher l\'image de couverture actuelle dans Discord';

  @override
  String get sync_enable_histories => 'Synchroniser les données d\'historique';

  @override
  String get sync_enable_updates => 'Synchroniser les données de mise à jour';

  @override
  String get sync_enable_settings => 'Synchroniser les paramètres';

  @override
  String get enable_mpv => 'Activer les shaders / scripts mpv';

  @override
  String get mpv_info => 'Supporte les scripts .js sous mpv/scripts/';

  @override
  String get mpv_redownload =>
      'Retélécharger les fichiers de configuration mpv';

  @override
  String get mpv_redownload_info =>
      'Remplace les anciens fichiers de configuration par les nouveaux !';

  @override
  String get mpv_download =>
      'Les fichiers de configuration MPV sont requis !\nTélécharger maintenant ?';

  @override
  String get custom_buttons => 'Boutons personnalisés';

  @override
  String get custom_buttons_info =>
      'Exécuter du code lua avec des boutons personnalisés';

  @override
  String get custom_buttons_edit => 'Modifier les boutons personnalisés';

  @override
  String get custom_buttons_add => 'Ajouter un bouton personnalisé';

  @override
  String get custom_buttons_added => 'Bouton personnalisé ajouté !';

  @override
  String get custom_buttons_delete => 'Supprimer le bouton personnalisé';

  @override
  String get custom_buttons_text => 'Texte du bouton';

  @override
  String get custom_buttons_text_req => 'Texte du bouton requis';

  @override
  String get custom_buttons_js_code => 'Code lua';

  @override
  String get custom_buttons_js_code_req => 'Code lua requis';

  @override
  String get custom_buttons_js_code_long => 'Code lua (sur appui long)';

  @override
  String get custom_buttons_startup => 'Code lua (au démarrage)';

  @override
  String n_days(Object n) {
    return '$n jours';
  }

  @override
  String get decoder => 'Décodeur';

  @override
  String get decoder_info => 'Décodage matériel, format de pixel, debanding';

  @override
  String get enable_gpu_next => 'Activer gpu-next (Android uniquement)';

  @override
  String get enable_gpu_next_info => 'Un nouveau moteur de rendu vidéo';

  @override
  String get debanding => 'Debanding';

  @override
  String get use_yuv420p => 'Utiliser le format de pixel YUV420P';

  @override
  String get use_yuv420p_info =>
      'Peut corriger les écrans noirs sur certains codecs vidéo, peut également améliorer les performances au détriment de la qualité';

  @override
  String get audio_preferred_languages => 'Langues préférées';

  @override
  String get audio_preferred_languages_info =>
      'Langue(s) audio à sélectionner par défaut sur une vidéo avec plusieurs flux audio, codes de langue à 2/3 lettres (par exemple : fr, en, de). Plusieurs valeurs peuvent être délimitées par une virgule.';

  @override
  String get enable_audio_pitch_correction =>
      'Activer la correction de hauteur tonale audio';

  @override
  String get enable_audio_pitch_correction_info =>
      'Empêche l\'audio de devenir aigu à des vitesses plus rapides et grave à des vitesses plus lentes';

  @override
  String get audio_channels => 'Canaux audio';

  @override
  String get volume_boost_cap => 'Limite d\'amplification du volume';

  @override
  String get internal_player => 'Lecteur interne';

  @override
  String get internal_player_info => 'Progression, contrôles, orientation';

  @override
  String get subtitle_delay_text => 'Délai des sous-titres';

  @override
  String get subtitle_delay => 'Délai (ms)';

  @override
  String get subtitle_speed => 'Vitesse';

  @override
  String get calendar => 'Calendrier';

  @override
  String get schedule => 'Planning';

  @override
  String get calendar_no_data => 'Aucune donnée pour l\'instant.';

  @override
  String get calendar_info =>
      'Le calendrier ne peut prédire le prochain téléversement de chapitre que sur la base des téléversements précédents. Certaines données peuvent ne pas être précises à 100% !';

  @override
  String in_n_day(Object days) {
    return 'dans $days jour';
  }

  @override
  String in_n_days(Object days) {
    return 'dans $days jours';
  }

  @override
  String get clear_library => 'Vider la bibliothèque';

  @override
  String get clear_library_desc =>
      'Choisissez d\'effacer toutes les entrées manga, anime et/ou roman';

  @override
  String get clear_library_input =>
      'Tapez \'manga\', \'anime\' et/ou \'novel\' (séparés par une virgule) pour supprimer toutes les entrées associées';

  @override
  String get watch_order => 'Ordre de visionnage';

  @override
  String get sequels => 'Suites';

  @override
  String get recommendations_similarity => 'Similarité :';

  @override
  String get local_folder_structure => 'Structure d\'un dossier local';

  @override
  String get local_folder => 'Dossiers locaux';

  @override
  String get add_local_folder => 'Ajouter un dossier local';

  @override
  String get rescan_local_folder =>
      'Réanalyser tous les dossiers locaux maintenant';

  @override
  String get export_metadata => 'Exporter les métadonnées';

  @override
  String get exported => 'Exporté';

  @override
  String get text_size => 'Taille du texte :';

  @override
  String get text_align => 'Alignement du texte';

  @override
  String get line_height => 'Hauteur de ligne';

  @override
  String get show_scroll_percentage => 'Afficher le pourcentage de défilement';

  @override
  String get remove_extra_paragraph_spacing =>
      'Supprimer l\'espacement supplémentaire des paragraphes';

  @override
  String select_label_color(Object label) {
    return 'Sélectionner la couleur $label';
  }

  @override
  String get default_user_agent => 'Agent utilisateur par défaut';

  @override
  String get forceLandscapeMode => 'Forcer le mode paysage';

  @override
  String get forceLandscapeModeSubtitle =>
      'Forcer le lecteur à utiliser l\'orientation paysage.';

  @override
  String get dns_over_https => 'DNS-sur-HTTPS (DoH)';

  @override
  String get dns_provider => 'Fournisseur DNS';

  @override
  String get tracked => 'Suivi';

  @override
  String get auth_unlock_msg =>
      'Authentifiez-vous pour déverrouiller Watchtower';

  @override
  String get app_locked => 'Watchtower est verrouillé';

  @override
  String get auth_to_continue => 'Authentifiez-vous pour continuer';

  @override
  String get authenticating => 'Authentification en cours...';

  @override
  String get unlock => 'Déverrouiller';

  @override
  String get security => 'Sécurité';

  @override
  String get auth_to_change_security_setting =>
      'Authentifiez-vous pour modifier les paramètres de sécurité';

  @override
  String get app_lock => 'Verrouillage de l\'application';

  @override
  String get require_biometric_or_device_credential =>
      'Exiger l\'authentification biométrique ou les identifiants de l\'appareil pour ouvrir l\'application';

  @override
  String get biometric_or_device_credential_not_available =>
      'L\'authentification biométrique n\'est pas disponible sur cet appareil';

  @override
  String get app_lock_description =>
      'Lorsque le verrouillage de l\'application est activé, vous serez invité à vous authentifier\nchaque fois que vous ouvrez l\'application ou que vous la restaurez à partir de l\'arrière-plan.';

  @override
  String get keep_screen_on => 'Garder l\'écran allumé';

  @override
  String get webtoon_side_padding => 'Remplissage latéral Webtoon';

  @override
  String get show_page_gaps => 'Afficher les écarts entre les pages';

  @override
  String get invert_colors => 'Inverser les couleurs';

  @override
  String get grayscale => 'Niveaux de gris';

  @override
  String get brightness => 'Luminosité';

  @override
  String get contrast => 'Contraste';

  @override
  String get saturation => 'Saturation';

  @override
  String get navigation_layout => 'Disposition de navigation';

  @override
  String get nav_layout_default => 'Défaut';

  @override
  String get nav_layout_l_shaped => 'En forme de L';

  @override
  String get nav_layout_kindle => 'Kindle';

  @override
  String get nav_layout_edge => 'Bord';

  @override
  String get nav_layout_right_and_left => 'Droite et gauche';

  @override
  String get nav_layout_disabled => 'Désactivé';

  @override
  String get color_enhancements => 'Améliorations des couleurs';

  @override
  String get total => 'Total';

  @override
  String get mean_per_title => 'Moyenne par titre';

  @override
  String get completion_rate => 'Taux de réussite';

  @override
  String get watching_time => 'Temps de visionnage';

  @override
  String get reading_time => 'Temps de lecture';

  @override
  String average_chapters_per_title(Object title) {
    return 'Chapitres moyens par titre';
  }

  @override
  String get read_percentage => 'Pourcentage lu';

  @override
  String get entries => 'Entrées';

  @override
  String get android_proxy_server_mihon => 'Serveur proxy Android (Mihon)';

  @override
  String get android_proxy_server_mihon_description =>
      'Téléchargez et configurez le serveur proxy requis pour utiliser les extensions Mihon.';

  @override
  String get mihon_proxy_server => 'Serveur proxy Mihon';

  @override
  String get extension_server_intro_with_jre =>
      'Download the proxy server bundle before using Mihon extensions. The bundle includes the JRE and extension server JAR.';

  @override
  String get extension_server_intro_ios =>
      'Download the proxy server JAR before using Mihon extensions. iOS only needs the extension server JAR.';

  @override
  String get checking_files => 'Checking files';

  @override
  String get files_installed => 'Files installed';

  @override
  String get files_missing => 'Files missing';

  @override
  String get update_files => 'Update files';

  @override
  String get up_to_date => 'Up to date';

  @override
  String get choose_location => 'Choose location';

  @override
  String get import_existing_jar => 'Import existing JAR';

  @override
  String get detect_files_in_selected_folder =>
      'Detect files in selected folder';

  @override
  String get preparing_download => 'Preparing download...';

  @override
  String get app_install_location => 'App install location';

  @override
  String get install_location => 'Install location';

  @override
  String get jre_executable => 'JRE executable';

  @override
  String get extension_server_jar => 'Extension server JAR';

  @override
  String get installed_version => 'Installed version';

  @override
  String get latest_version => 'Latest version';

  @override
  String get apkbridge_description =>
      'Use ApkBridge when you need a separate Android device proxy. Set the proxy address here and download the APK from GitHub.';

  @override
  String get set_proxy_address => 'Set proxy address';

  @override
  String get no_newer_proxy_server_release_available =>
      'Aucune nouvelle version du serveur proxy disponible.';

  @override
  String get could_not_check_proxy_server_updates =>
      'Impossible de vérifier les mises à jour du serveur proxy.';

  @override
  String get no_extension_server_bundle_available_for_this_platform =>
      'No extension server bundle is available for this platform.';

  @override
  String failed_to_download_bundle(Object statusCode) {
    return 'Failed to download bundle ($statusCode).';
  }

  @override
  String get downloaded_bundle_missing_expected_files =>
      'The downloaded bundle does not contain the expected files.';

  @override
  String get extension_server_files_ready =>
      'Extension server files are ready.';

  @override
  String get ios_extension_server_import_hint =>
      'On iOS the server is installed inside the app sandbox. Use \"Import existing JAR\" to bring in a downloaded file.';

  @override
  String get select_extension_server_folder => 'Select extension server folder';

  @override
  String get selected_folder_does_not_exist =>
      'The selected folder does not exist.';

  @override
  String get no_extension_server_files_found_in_selected_folder =>
      'No extension server files were found in the selected folder.';

  @override
  String get extension_server_files_linked =>
      'Extension server files were linked.';

  @override
  String get select_extension_server_jar =>
      'Sélectionner le JAR du serveur d\'extension';

  @override
  String get selected_file_could_not_be_accessed =>
      'The selected file could not be accessed.';

  @override
  String get extension_server_jar_imported =>
      'Extension server JAR was imported.';

  @override
  String get could_not_launch_apk_bridge_page =>
      'Could not launch the ApkBridge page.';

  @override
  String get proxy_server_ip_hint =>
      'IP du serveur (ex: 10.0.0.5 ou https://example.com)';

  @override
  String get not_configured => 'Not configured';

  @override
  String get webview => 'Webview';

  @override
  String get tts => 'Synthèse vocale';

  @override
  String get tts_speed => 'Vitesse';

  @override
  String get tts_pitch => 'Tonalité';

  @override
  String get tts_language => 'Langue';

  @override
  String get tts_voice => 'Voix';

  @override
  String get tts_stop => 'Arrêter';

  @override
  String get tts_play => 'Lire';

  @override
  String get tts_pause => 'Pause';

  @override
  String get tts_previous => 'Paragraphe précédent';

  @override
  String get tts_next => 'Paragraphe suivant';

  @override
  String tts_paragraph_progress(Object current, Object total) {
    return 'Paragraphe $current sur $total';
  }

  @override
  String get tts_settings => 'Paramètres TTS';

  @override
  String get tts_default => 'Par défaut';

  @override
  String get view_all => 'Voir tout';

  @override
  String get for_you => 'Pour toi';

  @override
  String get following_tab => 'Suivis';

  @override
  String get explore_tab => 'Explorer';

  @override
  String get browser_dock_tabs => 'Onglets';

  @override
  String get browser_dock_new_tab => 'Nouvel onglet';

  @override
  String get browser_dock_more => 'Plus d\'options';

  @override
  String get browser_dock_collapse => 'Replier la barre';

  @override
  String get browser_dock_expand => 'Afficher la barre';

  @override
  String get catalog_tag_watch => 'À regarder';

  @override
  String get catalog_tag_read => 'À lire';

  @override
  String get catalog_tag_manga => 'Manga';

  @override
  String get catalog_tag_manhwa => 'Manhwa';

  @override
  String get catalog_tag_manhua => 'Manhua';

  @override
  String get catalog_tag_webtoon => 'Webtoon';

  @override
  String get catalog_tag_comics => 'BD et comics';

  @override
  String get catalog_tag_novel => 'Roman';

  @override
  String get catalog_tag_anime => 'Anime';

  @override
  String get catalog_tag_animation => 'Animation';

  @override
  String get catalog_tag_movies => 'Movies';

  @override
  String get catalog_tag_series => 'Series';

  @override
  String get catalog_tag_documentary => 'Documentaires';

  @override
  String get catalog_tag_jav => 'JAV';

  @override
  String get catalog_tag_hentai => 'Hentai';

  @override
  String get catalog_tag_amateur => 'Amateur';

  @override
  String get catalog_tag_anal => 'Anal';

  @override
  String get catalog_tag_arab => 'Arabe';

  @override
  String get catalog_tag_asian => 'Asiatique';

  @override
  String get catalog_tag_bbw => 'BBW';

  @override
  String get catalog_tag_bdsm => 'BDSM';

  @override
  String get catalog_tag_bisexual => 'Bisexuel';

  @override
  String get catalog_tag_blowjob => 'Fellation';

  @override
  String get catalog_tag_cams => 'Caméras en direct';

  @override
  String get catalog_tag_cartoon => 'Cartoon';

  @override
  String get catalog_tag_cosplay => 'Cosplay';

  @override
  String get catalog_tag_creampie => 'Éjaculation interne';

  @override
  String get catalog_tag_ebony => 'Ébène';

  @override
  String get catalog_tag_fetish => 'Fétiche';

  @override
  String get catalog_tag_gay => 'Gay';

  @override
  String get catalog_tag_hairy => 'Poilu';

  @override
  String get catalog_tag_indian => 'Indien';

  @override
  String get catalog_tag_interracial => 'Interracial';

  @override
  String get catalog_tag_latina => 'Latina';

  @override
  String get catalog_tag_lesbian => 'Lesbienne';

  @override
  String get catalog_tag_mature => 'Mature';

  @override
  String get catalog_tag_milf => 'MILF';

  @override
  String get catalog_tag_onlyfans => 'OnlyFans';

  @override
  String get catalog_tag_pictures => 'Photos';

  @override
  String get catalog_tag_pov => 'POV';

  @override
  String get catalog_tag_teen => '18+';

  @override
  String get catalog_tag_threesome => 'Plan à trois';

  @override
  String get catalog_tag_trans => 'Trans';

  @override
  String get catalog_tag_vintage => 'Vintage';

  @override
  String get catalog_tag_voyeur => 'Voyeur';

  @override
  String get catalog_tag_vr => 'VR';

  @override
  String get catalog_tag_music => 'Musique';

  @override
  String get catalog_tag_game => 'Jeux';

  @override
  String get catalog_tag_metadata_provider => 'Fournisseur de métadonnées';

  @override
  String get catalog_tag_audio_provider => 'Fournisseur audio';

  @override
  String get catalog_shelf_jav => 'JAV';

  @override
  String get catalog_shelf_hentai => 'Hentai';

  @override
  String get catalog_shelf_amateur => 'Amateur';

  @override
  String get catalog_shelf_music_metadata => 'Fournisseurs de métadonnées';

  @override
  String get catalog_shelf_music_audio => 'Fournisseurs audio';

  @override
  String get catalog_shelf_music_sources => 'Sources musicales';

  @override
  String get marketplace_languages_title => 'Langues des extensions';

  @override
  String get marketplace_languages_hint =>
      'Seules les langues choisies sont affichées. Les extensions multilingues restent toujours visibles.';

  @override
  String get marketplace_languages_device => 'Langue de l\'appareil';

  @override
  String get marketplace_languages_all => 'Toutes les langues';

  @override
  String get marketplace_languages_device_badge => 'Votre appareil';

  @override
  String marketplace_languages_selected(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count langues',
      one: '1 langue',
      zero: 'Langue de l\'appareil',
    );
    return '$_temp0';
  }

  @override
  String get marketplace_browse_by_category => 'Parcourir par catégorie';

  @override
  String get catalog_tag_action => 'Action';

  @override
  String get catalog_tag_adventure => 'Aventure';

  @override
  String get catalog_tag_fantasy => 'Fantasy';

  @override
  String get catalog_tag_science_fiction => 'Science-fiction';

  @override
  String get catalog_tag_romance => 'Romance';

  @override
  String get catalog_tag_mystery => 'Mystère';

  @override
  String get catalog_tag_drama => 'Drame';

  @override
  String get catalog_tag_comedy => 'Comédie';

  @override
  String get catalog_tag_horror => 'Horreur';

  @override
  String get catalog_tag_thriller => 'Thriller';

  @override
  String get catalog_tag_historical => 'Historique';

  @override
  String get catalog_tag_slice_of_life => 'Tranche de vie';

  @override
  String get catalog_tag_mecha => 'Mecha';

  @override
  String get catalog_tag_sports => 'Sport';

  @override
  String get catalog_tag_multilingual => 'Multilingue';

  @override
  String get catalog_tag_french => 'Français';

  @override
  String get catalog_tag_english => 'Anglais';

  @override
  String get catalog_tag_spanish => 'Espagnol';

  @override
  String get catalog_tag_german => 'Allemand';

  @override
  String get catalog_tag_italian => 'Italien';

  @override
  String get catalog_tag_portuguese => 'Portugais';

  @override
  String get catalog_tag_japanese => 'Japonais';

  @override
  String get catalog_tag_korean => 'Coréen';

  @override
  String get catalog_tag_chinese => 'Chinois';

  @override
  String get catalog_tag_arabic => 'Arabe';

  @override
  String get catalog_tag_russian => 'Russe';

  @override
  String get catalog_tag_turkish => 'Turc';

  @override
  String get catalog_tag_thai => 'Thaï';

  @override
  String get catalog_tag_indonesian => 'Indonésien';

  @override
  String get catalog_tag_hindi => 'Hindi';

  @override
  String get catalog_tag_vietnamese => 'Vietnamien';

  @override
  String get catalog_tag_polish => 'Polonais';

  @override
  String get catalog_tag_dutch => 'Néerlandais';

  @override
  String get catalog_tag_featured => 'Mis en avant';

  @override
  String get catalog_tag_new => 'Nouveau';

  @override
  String get catalog_tag_popular => 'Populaire';

  @override
  String get catalog_tag_trending => 'Tendance';

  @override
  String get catalog_tag_dead => 'Hors service';

  @override
  String get catalog_shelf_watch_popular => 'Populaire à regarder';

  @override
  String get catalog_shelf_read_popular => 'Populaire à lire';

  @override
  String get catalog_shelf_new_watch => 'Nouvelles sources vidéo';

  @override
  String get catalog_shelf_new_read => 'Nouvelles sources de lecture';

  @override
  String get catalog_shelf_new => 'Récemment ajoutées';

  @override
  String get catalog_shelf_recommended => 'Recommandé pour toi';

  @override
  String get catalog_shelf_featured => 'Mises en avant';

  @override
  String get catalog_shelf_movies => 'Films';

  @override
  String get catalog_shelf_series => 'Séries';

  @override
  String get catalog_shelf_anime => 'Anime';

  @override
  String get catalog_shelf_animation => 'Animation';

  @override
  String get catalog_shelf_documentaries => 'Documentaires';

  @override
  String get catalog_shelf_science_fiction => 'Science-fiction';

  @override
  String get catalog_shelf_fantasy => 'Fantasy';

  @override
  String get catalog_shelf_action_adventure => 'Action et aventure';

  @override
  String get catalog_shelf_romance_mystery => 'Romance et mystère';

  @override
  String get catalog_shelf_manga => 'Manga';

  @override
  String get catalog_shelf_manga_manhwa => 'Manga et manhwa';

  @override
  String get catalog_shelf_manhwa => 'Manhwa';

  @override
  String get catalog_shelf_manhua => 'Manhua';

  @override
  String get catalog_shelf_webtoons => 'Webtoons';

  @override
  String get catalog_shelf_comics => 'BD et comics';

  @override
  String get catalog_shelf_novels => 'Romans et light novels';

  @override
  String get catalog_shelf_french => 'Sources françaises';

  @override
  String get catalog_shelf_english => 'Sources anglaises';

  @override
  String get catalog_shelf_multilingual => 'Sources multilingues';

  @override
  String get catalog_shelf_scifi_fantasy => 'Science-fiction et fantasy';

  @override
  String get catalog_shelf_music => 'Musique';

  @override
  String get catalog_shelf_games => 'Jeux';

  @override
  String get catalog_shelf_order_curated =>
      'Mises en avant d\'abord, puis les plus récemment ajoutées';

  @override
  String get catalog_shelf_empty =>
      'Aucune extension ne correspond encore à cette sélection.';

  @override
  String get catalog_see_all => 'Voir tout';

  @override
  String get catalog_back => 'Retour';

  @override
  String get catalog_error => 'Impossible de charger le catalogue.';

  @override
  String marketplace_all_extensions(Object type) {
    return 'Toutes les extensions $type';
  }

  @override
  String catalog_shelf_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions',
      one: '$count extension',
    );
    return '$_temp0';
  }

  @override
  String get marketplace_explore_by_language => 'Explorer par langue';

  @override
  String get marketplace_whole_catalogue => 'Tout le catalogue';

  @override
  String get catalog_shelf_adult_watch => 'Midnight World';

  @override
  String get catalog_shelf_adult_read => 'Midnight Library';

  @override
  String get catalog_shelf_for_you_watch => 'Pour toi · à regarder';

  @override
  String get catalog_shelf_for_you_read => 'Pour toi · à lire';

  @override
  String get catalog_card_see_more => 'Voir plus';

  @override
  String get catalog_card_see_less => 'Voir moins';

  @override
  String get catalog_card_open_site => 'Ouvrir le site';

  @override
  String get catalog_card_open_site_unavailable =>
      'Aucun site pour cette extension';

  @override
  String get plugins_section_builtin => 'Plugins intégrés';

  @override
  String get plugins_section_engines => 'Composants et moteurs';

  @override
  String get plugins_section_empty => 'Aucun plugin disponible.';

  @override
  String get plugins_nfile_title => 'NFile — gestionnaire de fichiers';

  @override
  String get plugins_nfile_description =>
      'Explorateur de fichiers intégré avec lecteurs et outils de gestion.';

  @override
  String get plugins_smart_library_description =>
      'Analyse et organise les vidéos, mangas et musiques déjà présents sur l’appareil.';

  @override
  String get plugins_ffmpeg_bundled =>
      'Fourni avec l’application — aucune installation requise.';

  @override
  String get plugins_mpv_description =>
      'Télécharge uniquement mpv.conf, input.conf et les scripts.';

  @override
  String get plugins_action_open => 'Ouvrir';

  @override
  String get plugins_action_info => 'Info';

  @override
  String get plugins_action_install => 'Installer';

  @override
  String get plugins_action_close => 'Fermer';

  @override
  String get plugins_mpv_config_exception =>
      'Le dossier de configuration MPV est indisponible.';

  @override
  String get plugins_ffmpeg_title => 'FFmpeg';

  @override
  String get plugins_ffmpeg_info =>
      'FFmpeg est fourni avec Watchtower. Il réalise un unique muxage en copie de flux des fragments HLS téléchargés (MPEG-TS ou fMP4) vers le fichier MP4 final.\n\nAucun téléchargement, aucun runtime séparé : l’assemblage fonctionne hors ligne et ne dépend d’aucun exécutable externe.';

  @override
  String get plugins_smart_library_title => 'Smart Library';

  @override
  String get plugins_mpv_title => 'Configuration MPV';

  @override
  String get plugins_music_title => 'Plugins Musique';

  @override
  String get catalog_tab_for_you => 'Pour vous';

  @override
  String get catalog_tab_watch => 'Vidéos';

  @override
  String get catalog_tab_manga => 'Manga';

  @override
  String get catalog_tab_music => 'Musique';

  @override
  String get catalog_tab_games => 'Jeux';

  @override
  String get catalog_tab_novels => 'Romans';

  @override
  String get catalog_tab_live => 'Direct';

  @override
  String get marketplace_live_title => 'Télévision en direct';

  @override
  String get marketplace_live_subtitle =>
      'Les fournisseurs sont des données, pas du code : installer n\'ajoute qu\'une playlist.';

  @override
  String get marketplace_live_installed => 'Installés';

  @override
  String get marketplace_live_available => 'Disponibles';

  @override
  String get marketplace_live_empty =>
      'Aucun autre fournisseur n\'est publié pour le moment.';

  @override
  String get marketplace_live_disabled => 'Désactivé';

  @override
  String marketplace_live_channels(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chaînes',
      one: '$count chaîne',
    );
    return '$_temp0';
  }

  @override
  String marketplace_live_installed_toast(Object name) {
    return '$name installé';
  }

  @override
  String get marketplace_search_results => 'Résultats de recherche';

  @override
  String get marketplace_empty_search_title => 'Aucune extension trouvée';

  @override
  String get marketplace_empty_catalog_title => 'Aucune extension disponible';

  @override
  String get marketplace_empty_search_hint =>
      'Essaie un autre nom ou actualise le catalogue.';

  @override
  String get marketplace_empty_catalog_hint =>
      'Le catalogue est vide pour le moment. Réessaie plus tard.';

  @override
  String get marketplace_empty_semantics => 'Catalogue vide';

  @override
  String get marketplace_settings_tooltip => 'Paramètres du Marketplace';

  @override
  String get marketplace_search_hint => 'Rechercher des extensions';

  @override
  String get marketplace_recent_searches => 'Recherches récentes';

  @override
  String get marketplace_popular_searches => 'Recherches populaires';

  @override
  String get marketplace_nsfw_gate_title => 'Contenu adulte masqué';

  @override
  String get marketplace_nsfw_gate_body =>
      'Active le contenu adulte dans les préférences pour afficher ces extensions.';

  @override
  String get marketplace_nsfw_gate_show => 'Afficher le contenu adulte';

  @override
  String get marketplace_account_title => 'Compte Watchtower';

  @override
  String get marketplace_manage_installed => 'Gérer les extensions installées';

  @override
  String get marketplace_preferences => 'Préférences du Marketplace';

  @override
  String get marketplace_help_feedback => 'Aide et commentaires';

  @override
  String get marketplace_details_title => 'Détails';

  @override
  String marketplace_coming_soon(Object label) {
    return '$label sera disponible prochainement.';
  }

  @override
  String marketplace_source_blurb(Object language, Object kind) {
    return 'Source $language pour découvrir $kind dans Watchtower.';
  }

  @override
  String get marketplace_kind_anime => 'anime et séries';

  @override
  String get marketplace_kind_manga => 'mangas et bandes dessinées';

  @override
  String get marketplace_kind_novel => 'romans et light novels';

  @override
  String get marketplace_kind_music => 'musique et audio';

  @override
  String get marketplace_kind_default => 'contenus';

  @override
  String get marketplace_lang_french => 'français';

  @override
  String get marketplace_lang_english => 'anglais';

  @override
  String get marketplace_lang_multilingual => 'multilingue';

  @override
  String get marketplace_unknown_size => 'Taille inconnue';

  @override
  String marketplace_reviews_count(Object count) {
    return '$count avis';
  }

  @override
  String get marketplace_reviews_unavailable => 'Avis non disponibles';

  @override
  String get marketplace_update => 'Mettre à jour';

  @override
  String get marketplace_extension_installed => 'Extension installée';

  @override
  String get marketplace_about_extension => 'À propos de cette extension';

  @override
  String get marketplace_info_access => 'Accès';

  @override
  String get marketplace_info_community => 'Communauté';

  @override
  String get marketplace_info_repo => 'Dépôt et provenance';

  @override
  String get marketplace_official_repo_note =>
      'Mise à jour via le dépôt officiel Watchtower Extensions.';

  @override
  String get marketplace_ntfy_signals => 'Signaux ntfy';

  @override
  String marketplace_source_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    return '$_temp0';
  }

  @override
  String marketplace_installed_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions installées',
      one: '$count extension installée',
    );
    return '$_temp0';
  }

  @override
  String get marketplace_info_information => 'Informations';

  @override
  String get marketplace_info_technology => 'Technologie';

  @override
  String get marketplace_info_reading => 'Lecture';

  @override
  String get marketplace_info_catalog => 'Catalogue';

  @override
  String get marketplace_info_content => 'Contenu';

  @override
  String get marketplace_access_required => 'Compte requis';

  @override
  String get marketplace_aggregator => 'Agrégateur';

  @override
  String get marketplace_comments => 'Commentaires';

  @override
  String marketplace_available_version(Object version) {
    return 'disponible v$version';
  }

  @override
  String get marketplace_catalog_unavailable => 'Le catalogue est indisponible';

  @override
  String get marketplace_check_connection =>
      'Vérifie ta connexion puis réessaie.';

  @override
  String marketplace_update_available(String version) {
    return 'Mise à jour disponible · v$version';
  }

  @override
  String marketplace_installed_version_label(String version) {
    return 'Installée v$version';
  }

  @override
  String get marketplace_info_size => 'Taille';

  @override
  String get marketplace_load_error => 'Impossible de charger le Marketplace';

  @override
  String get marketplace_search_extension_hint => 'Rechercher une extension…';

  @override
  String get marketplace_search_apps_hint =>
      'Rechercher des applis et des jeux…';

  @override
  String get marketplace_filter_extensions => 'Filtrer les extensions';

  @override
  String get marketplace_search_language_hint => 'Rechercher une langue…';

  @override
  String get marketplace_browse_extensions => 'Parcourir les extensions';

  @override
  String get marketplace_clear_all_filters => 'Effacer tout';

  @override
  String get marketplace_installed_only => 'Installées uniquement';

  @override
  String get marketplace_installed_only_sub =>
      'Masquer les extensions non installées';

  @override
  String get marketplace_updates_available => 'Mises à jour disponibles';

  @override
  String get marketplace_updates_available_sub =>
      'Extensions avec une nouvelle version';

  @override
  String get marketplace_all_option => '(toutes)';

  @override
  String get marketplace_nothing_to_install => 'Rien à installer';

  @override
  String get marketplace_check_updates_subtitle => 'Au démarrage de l’app';

  @override
  String get marketplace_auto_update_subtitle => 'Sans confirmation';

  @override
  String get marketplace_adult_content_title => 'Contenu 18+';

  @override
  String get marketplace_adult_content_subtitle =>
      'Afficher les extensions NSFW';

  @override
  String get marketplace_manage_repositories => 'Gérer les dépôts';

  @override
  String get marketplace_reload_catalogue => 'Recharger le catalogue';

  @override
  String get marketplace_for_you_new => 'Nouvelles extensions';

  @override
  String get marketplace_for_you_new_desc =>
      'Les sources publiées le plus récemment, les dernières d\'abord.';

  @override
  String get marketplace_for_you_recommended => 'Recommandé pour toi';

  @override
  String get marketplace_for_you_recommended_desc =>
      'D\'après ta bibliothèque, ton historique et les extensions que tu utilises.';

  @override
  String get marketplace_for_you_watch_desc =>
      'Films, séries et animés des sources que tu installes.';

  @override
  String get marketplace_for_you_read_desc =>
      'Mangas, manhwas, webtoons et romans.';

  @override
  String get marketplace_for_you_short_desc =>
      'Drames verticaux courts, un épisode à la fois.';

  @override
  String get marketplace_for_you_music_desc =>
      'Sources musicales et plugins de streaming.';

  @override
  String get marketplace_for_you_games_desc =>
      'Catalogues de jeux et sources de métadonnées.';

  @override
  String get marketplace_section_install_all => 'Tout installer';

  @override
  String marketplace_reason_tag(String tag) {
    return 'Parce que tu aimes $tag';
  }

  @override
  String marketplace_reason_source(String name) {
    return 'Comme $name';
  }

  @override
  String get marketplace_bulk_install => 'Installer en masse';

  @override
  String get marketplace_ntfy_error_subtitle =>
      'Pousser une alerte en cas d’erreur';

  @override
  String get plugins_third_party_confirm_title => 'Installer ce plugin ?';

  @override
  String plugins_third_party_confirm_body(Object owner) {
    return 'Plugin tiers de $owner.\n\nIl accèdera aux APIs déclarées dans son manifest.\n\nAppui long sur la carte pour désinstaller.';
  }

  @override
  String get plugins_auth_required_body =>
      'Ce plugin nécessite une authentification.\nOuvrez le Hub Musique → Paramètres → Sources, sélectionnez ce plugin comme source par défaut, puis appuyez sur « Se connecter ».';

  @override
  String marketplace_error_load_failed(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Échec du chargement de $count dépôts',
      one: 'Échec du chargement de $count dépôt',
    );
    return '$_temp0';
  }

  @override
  String marketplace_error_http(Object status, Object url) {
    return 'HTTP $status pour $url';
  }

  @override
  String marketplace_error_empty_response(Object url) {
    return 'Réponse vide pour $url';
  }

  @override
  String marketplace_error_plugin_not_registered(Object name) {
    return 'Le plugin $name n’a pas été enregistré après le téléchargement.';
  }

  @override
  String marketplace_error_generic(Object error) {
    return 'Erreur : $error';
  }

  @override
  String marketplace_error_uninstall(Object error) {
    return 'Erreur désinstallation : $error';
  }

  @override
  String marketplace_error_not_installed(Object name) {
    return 'L’extension $name n’a pas pu être installée. Aucune source active n’a été enregistrée.';
  }

  @override
  String marketplace_error_layout_not_saved(Object name) {
    return 'Le layout UI de $name n’a pas été enregistré.';
  }

  @override
  String marketplace_error_layout_unreadable(Object name) {
    return 'Le layout UI de $name est illisible.';
  }

  @override
  String marketplace_error_categories_not_saved(Object name) {
    return 'Les catégories de $name n’ont pas été enregistrées.';
  }

  @override
  String marketplace_error_content_types_not_saved(Object name) {
    return 'Les types de contenu de $name n’ont pas été enregistrés.';
  }

  @override
  String get marketplace_error_audio_plugin_missing =>
      'Plugin audio introuvable dans le stockage local.';

  @override
  String get marketplace_error_extension_missing =>
      'Extension introuvable dans le stockage local.';

  @override
  String marketplace_uninstall_title(Object name) {
    return 'Désinstaller $name';
  }

  @override
  String get marketplace_uninstall_body =>
      'L’extension sera désinstallée. Réinstallable à tout moment.';

  @override
  String marketplace_uninstalled_toast(Object name) {
    return '$name désinstallée';
  }

  @override
  String marketplace_bulk_install_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Installer $count extensions',
      one: 'Installer $count extension',
    );
    return '$_temp0';
  }

  @override
  String marketplace_bulk_install_confirm(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions à installer',
      one: '$count extension à installer',
    );
    return '$_temp0';
  }

  @override
  String get marketplace_settings_section_behavior => 'Comportement';

  @override
  String get marketplace_settings_section_repositories => 'Dépôts';

  @override
  String get marketplace_settings_section_cache => 'Cache';

  @override
  String get marketplace_settings_section_actions => 'Actions';

  @override
  String get marketplace_force_reload => 'Forcer rechargement (bypass cache)';

  @override
  String marketplace_installed_toast(Object name) {
    return '$name installée';
  }

  @override
  String get marketplace_repository => 'Dépôt';

  @override
  String get marketplace_default_metadata_provider =>
      'Provider par défaut (métadonnées)';

  @override
  String get marketplace_currently_default => 'Actuellement par défaut';

  @override
  String get marketplace_set_default_provider =>
      'Définir comme provider par défaut';

  @override
  String get marketplace_default_audio_source => 'Source audio par défaut';

  @override
  String get marketplace_set_default_audio_source =>
      'Définir comme source audio par défaut';

  @override
  String get marketplace_update_available_short => 'Màj dispo';

  @override
  String get marketplace_with_updates_short => 'Avec màj';

  @override
  String get marketplace_section_show => 'AFFICHER';

  @override
  String get marketplace_section_active_filters => 'FILTRES ACTIFS';

  @override
  String get marketplace_advanced_filters => 'Filtres avancés';

  @override
  String get marketplace_sort_installed => 'Installées';

  @override
  String marketplace_selected_count(Object count) {
    return '$count sélectionnées';
  }

  @override
  String marketplace_progress(Object done, Object total) {
    return '$done / $total traitées';
  }

  @override
  String marketplace_failed_count(Object count) {
    return '$count échec(s)';
  }

  @override
  String marketplace_size_kb(Object value) {
    return '$value Ko';
  }

  @override
  String marketplace_size_mb(Object value) {
    return '$value Mo';
  }

  @override
  String get marketplace_kind_subtitles =>
      'sous-titres et pistes de sous-titres';

  @override
  String get marketplace_type_subtitles => 'Sous-titres';

  @override
  String get marketplace_got_it => 'Compris';

  @override
  String marketplace_installing_progress(Object done, Object total) {
    return 'Installation… $done/$total';
  }

  @override
  String get browse_installing_all => 'Installation de toutes les extensions…';

  @override
  String browse_installed_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions installées',
      one: '$count extension installée',
    );
    return '$_temp0';
  }

  @override
  String get browse_uninstall_all_title => 'Désinstaller tout';

  @override
  String get browse_uninstall_all_body =>
      'Voulez-vous vraiment désinstaller toutes les extensions installées ?';

  @override
  String browse_uninstalled_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions désinstallées',
      one: '$count extension désinstallée',
    );
    return '$_temp0';
  }

  @override
  String get browse_updating_all => 'Mise à jour de toutes les extensions…';

  @override
  String browse_updated_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions mises à jour',
      one: '$count extension mise à jour',
    );
    return '$_temp0';
  }

  @override
  String get browse_no_active_source => 'Aucune source active installée.';

  @override
  String browse_opening_source(Object name) {
    return 'Ouverture de \"$name\"…';
  }

  @override
  String get browse_global_search_tooltip =>
      'Recherche globale · appui long = diagnostic';

  @override
  String get browse_more_options => 'Plus d\'options';

  @override
  String get browse_custom_sections => 'Mes sections';

  @override
  String get browse_marketplace => 'Marketplace';

  @override
  String get browse_how_to_local_source => 'How To — Source Locale';

  @override
  String get browse_random_source => 'Source aléatoire';

  @override
  String get browse_diagnostic => 'Diagnostic';

  @override
  String get browse_plugins => 'Plugins';

  @override
  String browse_sources_limited(Object lang) {
    return 'Sources limitées à $lang + EN';
  }

  @override
  String get browse_all_languages_restored => 'Toutes les langues réactivées';

  @override
  String get marketplace_tag_adult => 'Adulte';

  @override
  String get marketplace_sort_alpha => 'A → Z';

  @override
  String get notifications_title => 'Notifications';

  @override
  String get notifications_refresh_tooltip => 'Actualiser';

  @override
  String get notifications_load_error =>
      'Impossible de charger les notifications.';

  @override
  String get notifications_checking_updates => 'Vérification des mises à jour…';

  @override
  String get notifications_updates_subtitle =>
      'Tes extensions installées ont une nouvelle version.';

  @override
  String notifications_update_single(Object name) {
    return 'Mise à jour de l’extension $name';
  }

  @override
  String notifications_update_message(Object name) {
    return 'Mise à jour de l’extension $name';
  }

  @override
  String notifications_updates_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mises à jour d’extensions',
      one: '$count mise à jour d’extension',
    );
    return '$_temp0';
  }

  @override
  String get notifications_install_all => 'Tout installer';

  @override
  String get notifications_install => 'Installer';

  @override
  String get notifications_dismiss_update => 'Masquer cette mise à jour';

  @override
  String notifications_updated_toast(Object name) {
    return '$name mise à jour';
  }

  @override
  String notifications_install_failed(Object error) {
    return 'Installation impossible : $error';
  }

  @override
  String notifications_new_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouvelles extensions publiées',
      one: '$count nouvelle extension publiée',
    );
    return '$_temp0';
  }

  @override
  String get notifications_new_subtitle =>
      'Découvre les dernières extensions du catalogue.';

  @override
  String get notifications_browse_marketplace => 'Parcourir le Marketplace';

  @override
  String get notifications_hide => 'Masquer cette notification';

  @override
  String notifications_library_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mises à jour de bibliothèque',
      one: '$count mise à jour de bibliothèque',
    );
    return '$_temp0';
  }

  @override
  String get notifications_library_subtitle =>
      'De nouveaux chapitres sont disponibles.';

  @override
  String get notifications_view_updates => 'Voir les mises à jour';

  @override
  String get notifications_none => 'Aucune nouvelle notification';

  @override
  String get marketplace_search_categories_title => 'Parcourir par catégorie';

  @override
  String get marketplace_search_recommended => 'Recommandations';

  @override
  String get marketplace_search_all_results => 'Tous les résultats';

  @override
  String get marketplace_search_sort => 'Trier';

  @override
  String get marketplace_search_filters => 'Filtres';

  @override
  String get marketplace_search_no_results_title => 'Aucun résultat';

  @override
  String get marketplace_search_no_results_body =>
      'Rien ne correspond à ta recherche.';

  @override
  String get marketplace_sort_recent => 'Récemment ajoutées';

  @override
  String get marketplace_search_sort_title => 'Trier par';

  @override
  String get marketplace_search_suggestions => 'Suggestions';

  @override
  String get marketplace_search_clear => 'Effacer';

  @override
  String marketplace_search_results_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats',
      one: '$count résultat',
    );
    return '$_temp0';
  }

  @override
  String get obNext => 'Suivant';

  @override
  String get obStart => 'Commencer';

  @override
  String get obBack => 'Retour';

  @override
  String get obContinue => 'Continuer';

  @override
  String get obSkipForNow => 'Passer pour l\'instant';

  @override
  String get obEnterWatchtower => 'Accéder à Watchtower';

  @override
  String get obPermissionsTitle => 'Autorisations';

  @override
  String get obPermissionsSubtitle =>
      'Watchtower a besoin de quelques accès pour fonctionner correctement.';

  @override
  String get obOptionalSection => 'OPTIONNEL';

  @override
  String get obPermStorageTitle => 'Stockage';

  @override
  String get obPermStorageSubtitle =>
      'Autoriser « accès à tous les fichiers » pour les téléchargements et Smart Library.';

  @override
  String get obPermStorageIosSubtitle =>
      'Accès sandbox iOS — aucune action requise.';

  @override
  String get obPermNotifTitle => 'Notifications';

  @override
  String get obPermNotifSubtitle =>
      'Téléchargements, mises à jour de la bibliothèque.';

  @override
  String get obPermInstallTitle => 'Installation d\'apps';

  @override
  String get obPermInstallSubtitle =>
      'Installer les mises à jour APK directement depuis l\'app.';

  @override
  String get obPermOverlayTitle => 'Overlay / PiP';

  @override
  String get obPermOverlaySubtitle =>
      'Afficher la vidéo en flottant par-dessus d\'autres apps.';

  @override
  String get obPermBatteryTitle => 'Pas de restriction batterie';

  @override
  String get obPermBatterySubtitle =>
      'Empêche Android de tuer les téléchargements en arrière-plan (Doze, veille).';

  @override
  String get obGrant => 'Autoriser';

  @override
  String get obGranted => 'Accordé';

  @override
  String get obShowcaseHeadline =>
      'Anime, mangas, romans, musique, films, séries et jeux — au même endroit.';

  @override
  String get obSloganWatch => 'Regarde.';

  @override
  String get obSloganRead => 'Lis.';

  @override
  String get obSloganListen => 'Écoute.';

  @override
  String get obSloganAll => 'Tout.';

  @override
  String get obSloganSub => 'Un seul endroit pour tout ce que tu aimes.';

  @override
  String get migTitle => 'Migration';

  @override
  String get migHeadline => 'Emportez votre bibliothèque avec vous.';

  @override
  String get migSpeech =>
      'Vous venez de Mihon, Aniyomi ou d\'une autre app ? Watchtower lit leurs sauvegardes et leurs dossiers, puis reconstruit ici votre bibliothèque, vos catégories, votre progression de lecture et vos téléchargements.';

  @override
  String get migTabManga => 'Manga';

  @override
  String get migTabAnime => 'Animé';

  @override
  String get migTabUniversal => 'Universel';

  @override
  String get migSearchHint => 'Rechercher une app…';

  @override
  String get migFilterTitle => 'Filtre';

  @override
  String get migFilterPlatform => 'Plateforme';

  @override
  String get migFilterOpenSource => 'Open source uniquement';

  @override
  String get migFilterWithBackup => 'Import de sauvegarde pris en charge';

  @override
  String get migFilterReset => 'Réinitialiser les filtres';

  @override
  String get migSortTitle => 'Trier';

  @override
  String get migSortName => 'Alphabétiquement';

  @override
  String get migSortPlatform => 'Par plateforme';

  @override
  String get migMoreTitle => 'Options';

  @override
  String get migMoreSelectAll => 'Tout sélectionner';

  @override
  String get migMoreClear => 'Effacer la sélection';

  @override
  String get migMoreGuide => 'Guide de migration';

  @override
  String get migMoreRefresh => 'Actualiser';

  @override
  String migAppsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apps',
      one: '1 app',
    );
    return '$_temp0';
  }

  @override
  String get migEmptySearch => 'Aucune app ne correspond à votre recherche.';

  @override
  String get migPros => 'Avantages';

  @override
  String get migCons => 'Inconvénients';

  @override
  String get migOfficialSite => 'Site officiel';

  @override
  String get migBackupFormat => 'Format de sauvegarde';

  @override
  String get migPlatforms => 'Plateformes';

  @override
  String get migSupported => 'Import pris en charge';

  @override
  String get migSelect => 'Sélectionner';

  @override
  String get migSelected => 'Sélectionné';

  @override
  String get migWhatToImport => 'Quoi importer';

  @override
  String get migImportLibrary => 'Bibliothèque et catégories';

  @override
  String get migImportLibrarySub =>
      'Titres, couvertures, catégories et état de lecture.';

  @override
  String get migImportDownloads => 'Chapitres téléchargés';

  @override
  String get migImportDownloadsSub =>
      'Copier ou déplacer les fichiers déjà téléchargés par Mihon.';

  @override
  String get migImportHistory => 'Historique de lecture';

  @override
  String get migImportHistorySub =>
      'Reprendre chaque série là où vous vous êtes arrêté.';

  @override
  String get migImportSettings => 'Réglages de l\'app';

  @override
  String get migImportSettingsSub =>
      'Thème, lecteur et préférences de téléchargement.';

  @override
  String get migBackupSource => 'Fichier de sauvegarde';

  @override
  String get migBackupSourceHint =>
      'Choisissez le fichier .tachibk exporté par l\'app.';

  @override
  String get migPickBackup => 'Choisir un fichier';

  @override
  String get migDownloadFolder => 'Dossier des téléchargements';

  @override
  String get migDownloadFolderHint =>
      'Le dossier où l\'autre app a stocké ses téléchargements.';

  @override
  String get migPickFolder => 'Choisir un dossier';

  @override
  String get migNoFile => 'Aucun fichier sélectionné';

  @override
  String get migFileMode => 'Traitement des fichiers';

  @override
  String get migCopy => 'Copier';

  @override
  String get migCopySub => 'Conserve les fichiers originaux.';

  @override
  String get migMove => 'Déplacer';

  @override
  String get migMoveSub => 'Libère l\'espace utilisé par l\'autre app.';

  @override
  String get migScan => 'Analyser';

  @override
  String get migScanning => 'Analyse…';

  @override
  String migScanResultLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entrées dans la sauvegarde',
      one: '1 entrée dans la sauvegarde',
    );
    return '$_temp0';
  }

  @override
  String migScanResultDownloads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapitres téléchargés trouvés',
      one: '1 chapitre téléchargé trouvé',
    );
    return '$_temp0';
  }

  @override
  String get migScanResultNone => 'Rien détecté pour l\'instant.';

  @override
  String get migStartImport => 'Lancer l\'import';

  @override
  String get migImporting => 'Import en cours…';

  @override
  String get migImportDone => 'Import terminé';

  @override
  String migImportLibraryDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entrées importées',
      one: '1 entrée importée',
    );
    return '$_temp0';
  }

  @override
  String migImportDownloadsDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count téléchargements importés',
      one: '1 téléchargement importé',
    );
    return '$_temp0';
  }

  @override
  String get migImportFailed => 'L\'import n\'a pas pu se terminer.';

  @override
  String get migNeedSelection => 'Choisissez au moins un élément à importer.';

  @override
  String get migDetectedApps => 'Apps détectées sur cet appareil';

  @override
  String get migNoDetectedApps =>
      'Aucune donnée d\'une autre app trouvée. Vous pouvez tout de même choisir une sauvegarde.';

  @override
  String get migFeatureTitle => 'Plus qu\'une bibliothèque';

  @override
  String get migFeatureTrackers =>
      'Les trackers et la progression AniList/MAL suivent vos titres.';

  @override
  String get migFeatureSync =>
      'La synchronisation cloud aligne tous vos appareils.';

  @override
  String get migFeatureExtensions =>
      'Installez des extensions pour ajouter des sources.';

  @override
  String get migFeatureSmart =>
      'Smart Library reconstruit vos étagères depuis vos fichiers.';

  @override
  String get migFooterHint =>
      'Tout est traité sur votre appareil. Rien n\'est envoyé.';

  @override
  String get migProMangaReader => 'Application de lecture de mangas';

  @override
  String get migProAnimeWatcher => 'Application de visionnage d\'anime';

  @override
  String get migProLightNovelReader => 'Application de lecture de light novels';

  @override
  String get migProBothAnimeManga => 'Prend en charge l\'anime et le manga';

  @override
  String get migProAnimeLnManga =>
      'Prend en charge anime, light novels et manga';

  @override
  String get migProManySources =>
      'De nombreuses sources d\'extensions disponibles';

  @override
  String get migProManySourcesShort => 'De nombreuses sources disponibles';

  @override
  String get migProOpenSource => 'Open source';

  @override
  String get migProActivelyDeveloped => 'Développement actif';

  @override
  String get migProLongTrackRecord => 'Longue expérience';

  @override
  String get migProCrossPlatform =>
      'Multiplateforme (Android, iOS, Mac, Windows, Linux)';

  @override
  String get migProDesktopPlatforms => 'Compatible Windows, Linux et Mac';

  @override
  String get migProOpenExtensionSystem => 'Système d\'extensions ouvert';

  @override
  String get migProNiceUi => 'Belle interface';

  @override
  String get migProIntegration =>
      'S\'intègre à de nombreuses apps (sauvegardes et extensions)';

  @override
  String get migProTracker => 'Tracker de mangas';

  @override
  String get migProTrackReleases =>
      'Suit les nouvelles sorties de chapitres sur plusieurs sites';

  @override
  String get migProEbookOutput => 'Génère des e-books';

  @override
  String get migProBatchZip => 'Téléchargement .zip par lot';

  @override
  String get migProLargeLibrary => 'Très grande bibliothèque';

  @override
  String get migProMangadexClient => 'Client MangaDex ciblé';

  @override
  String get migProSameAsMihon => 'Tout ce que fait Mihon, et plus';

  @override
  String get migProCombinesForks =>
      'Combine les fonctions de plusieurs forks de Mihon';

  @override
  String get migProEh => 'Intégration E-Hentai et ExHentai';

  @override
  String get migConAndroidOnly => 'Android uniquement';

  @override
  String get migConDesktopOnly => 'Bureau uniquement';

  @override
  String get migConNeedExtension =>
      'Nécessite l\'installation d\'une extension';

  @override
  String get migConExtensionSeparate => 'Extensions installées séparément';

  @override
  String get migConOriginalUnmaintained => 'Dépôt d\'origine plus maintenu';

  @override
  String get migConNotIosStore => 'Absent de l\'App Store iOS';

  @override
  String get migConNeedPlugins => 'Nécessite l\'installation de plugins';

  @override
  String get migConLessPopular => 'Moins populaire';

  @override
  String get migConNewApp => 'App récente, moins populaire';

  @override
  String get migConOnlyMangadex => 'Contenu MangaDex uniquement';

  @override
  String get migConCannotReadOffline => 'Pas de lecture hors ligne';

  @override
  String get migConArchived => 'Dépôt d\'origine archivé';

  @override
  String get migConTorrent => 'Dépend d\'une connexion torrent';

  @override
  String get migConIosDonors => 'Version iOS réservée aux donateurs';

  @override
  String get migConRaw => 'Mangas non traduits (raw)';

  @override
  String get migConBareboneSearch => 'Recherche et filtres minimalistes';

  @override
  String get migConNotDifferent => 'Pas radicalement différent';

  @override
  String get migConRelativelyNew => 'Relativement récent';

  @override
  String get migConMissingNewFeatures =>
      'Il manque des fonctions ajoutées à l\'app parente';

  @override
  String get migDetectedBackup => 'Sauvegarde trouvée';

  @override
  String get migDetectedDownloads => 'Téléchargements trouvés';

  @override
  String get transfer_title => 'Salle de partage';

  @override
  String get transfer_subtitle =>
      'Partagez vos téléchargements avec d\'autres appareils sur le même réseau WiFi, sans internet.';

  @override
  String transfer_chapters_available(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapitres disponibles à partager',
      one: '1 chapitre disponible à partager',
    );
    return '$_temp0';
  }

  @override
  String get transfer_join_room => 'REJOINDRE LA SALLE';

  @override
  String get transfer_lan_only =>
      'LAN / Hotspot uniquement · aucun serveur externe';

  @override
  String get transfer_devices_in_room => 'Appareils dans la salle';

  @override
  String get transfer_active_downloads => 'Téléchargements en cours';

  @override
  String get transfer_completed => 'Terminés';

  @override
  String transfer_started_download(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Téléchargement de $count fichiers démarré',
      one: 'Téléchargement de 1 fichier démarré',
    );
    return '$_temp0';
  }

  @override
  String get transfer_local_room => 'Salle locale';

  @override
  String get transfer_active => 'ACTIF';

  @override
  String get transfer_my_device => 'Mon appareil';

  @override
  String get transfer_me => 'Moi';

  @override
  String transfer_shared_summary(num mangaCount, num chapterCount) {
    String _temp0 = intl.Intl.pluralLogic(
      mangaCount,
      locale: localeName,
      other: '$mangaCount mangas',
      one: '1 manga',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chapterCount,
      locale: localeName,
      other: '$chapterCount chapitres',
      one: '1 chapitre',
    );
    return '$_temp0 · $_temp1 partagés';
  }

  @override
  String get transfer_searching_devices => 'Recherche d\'appareils…';

  @override
  String get transfer_same_wifi_hint =>
      'Assurez-vous d\'être sur le même WiFi ou hotspot que les autres appareils.';

  @override
  String get transfer_loading_catalog => 'Chargement du catalogue…';

  @override
  String get transfer_catalog_unavailable => 'Catalogue non disponible';

  @override
  String transfer_catalog_summary(num mangaCount, num chapterCount) {
    String _temp0 = intl.Intl.pluralLogic(
      mangaCount,
      locale: localeName,
      other: '$mangaCount mangas',
      one: '1 manga',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chapterCount,
      locale: localeName,
      other: '$chapterCount chapitres',
      one: '1 chapitre',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get transfer_browse => 'Parcourir';

  @override
  String transfer_file_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers',
      one: '1 fichier',
    );
    return '$_temp0';
  }

  @override
  String get transfer_status_done => 'Terminé';

  @override
  String get transfer_status_failed => 'Échec';

  @override
  String get transfer_catalog_empty => 'Catalogue vide';

  @override
  String get transfer_no_files => 'Aucun fichier disponible';

  @override
  String get transfer_select_chapters => 'Sélectionner des chapitres';

  @override
  String transfer_download_count(Object count) {
    return 'Télécharger ($count)';
  }

  @override
  String get transfer_type_anime => 'ANIME';

  @override
  String get transfer_type_novel => 'ROMAN';

  @override
  String get transfer_type_other => 'AUTRE';

  @override
  String get transfer_type_manga => 'MANGA';

  @override
  String get transfer_howto_title => 'Comment transférer';

  @override
  String get transfer_howto_step1 =>
      'Connectez les deux appareils au même réseau WiFi ou hotspot.';

  @override
  String get transfer_howto_step2 =>
      'Sur l\'autre appareil, ouvrez Téléchargements → Transfert et rejoignez la salle.';

  @override
  String get transfer_howto_step3 =>
      'Touchez un appareil pour parcourir sa bibliothèque, choisissez des chapitres puis téléchargez.';

  @override
  String get transfer_platform_android => 'Android';

  @override
  String get transfer_platform_ios => 'iPhone / iPad';

  @override
  String get transfer_platform_windows => 'Windows';

  @override
  String get transfer_platform_macos => 'macOS';

  @override
  String get transfer_platform_linux => 'Linux';

  @override
  String get transfer_platform_web => 'Web';

  @override
  String get transfer_platform_unknown => 'Appareil';

  @override
  String get copied => 'Copié';

  @override
  String get copied_to_clipboard => 'Copié dans le presse-papiers';

  @override
  String get author_works => 'Oeuvres de cet auteur';

  @override
  String get designer_works => 'Oeuvres de ce dessinateur';

  @override
  String get select_range => 'Sélectionner la plage';

  @override
  String get select_all => 'Tout sélectionner';

  @override
  String get select_invert => 'Inverser la sélection';

  @override
  String get select_none => 'Tout désélectionner';

  @override
  String get download_range => 'Télécharger une plage';

  @override
  String get range_start => 'Début';

  @override
  String get range_end => 'Fin';

  @override
  String get download_range_hint =>
      'Les chapitres entre les deux numéros sont téléchargés, dans l\'ordre de lecture.';

  @override
  String get invalid_range => 'Plage invalide';

  @override
  String get no_comments => 'Aucun commentaire';

  @override
  String get plugins_ffmpeg_ready =>
      'Exécutable vérifié disponible pour les fichiers HLS.';

  @override
  String get plugins_ffmpeg_optional =>
      'Optionnel : la concaténation directe reste utilisée automatiquement.';

  @override
  String get browse_global_search_hint => 'Rechercher dans les extensions…';

  @override
  String get browse_intelligent_search => 'Recherche intelligente';

  @override
  String get browse_intelligent_search_tooltip =>
      'Qu’est-ce que la recherche intelligente ?';

  @override
  String get browse_intelligent_search_help =>
      'Une extension a sa propre recherche : quand elle n’a pas le titre exact, elle renvoie souvent des résultats proches mais non pertinents.\n\nLa recherche intelligente garde ce que l’extension a trouvé, mais ne montre que les résultats dont le nom correspond vraiment à votre recherche. L’algorithme est tolérant : « Narufo » retrouve « Naruto », et une recherche par un autre titre fonctionne aussi (par exemple « Attaque des Titans » pour « Shingeki no Kyojin »).';

  @override
  String get browse_pinned_sources => 'Sources épinglées';

  @override
  String get browse_clear_filters => 'Effacer les filtres';

  @override
  String get browse_filters => 'FILTRES';

  @override
  String get browse_clear => 'Effacer';

  @override
  String get browse_content => 'Contenu';

  @override
  String get browse_all_content => 'Tout le contenu';

  @override
  String get browse_sfw_only => 'SFW uniquement';

  @override
  String get browse_nsfw_only => 'NSFW uniquement';

  @override
  String get browse_source_type => 'Type de source';

  @override
  String get browse_no_source_found => 'Aucune source trouvée';

  @override
  String get browse_no_source_matches_filters =>
      'Aucune source ne correspond\naux filtres actifs';

  @override
  String get browse_try_another_term => 'Essayez un autre terme de recherche';

  @override
  String get browse_reset_filters => 'Réinitialiser les filtres';

  @override
  String get browse_retry_intelligently => 'Réessayer intelligemment';

  @override
  String get browse_got_it => 'Compris';

  @override
  String get browse_understood => 'Compris';

  @override
  String get browse_download_what => 'Que télécharger ?';

  @override
  String get browse_download_options => 'Options de téléchargement';

  @override
  String get browse_download_prompt_search =>
      'Lancez une recherche pour voir les titres à télécharger.';

  @override
  String get browse_from => 'De';

  @override
  String get browse_to => 'À';

  @override
  String get browse_wifi_only => 'Wi-Fi uniquement';

  @override
  String get browse_cbz_archive => 'Archive CBZ';

  @override
  String get browse_cbz_archive_subtitle =>
      'Empaqueter chaque chapitre dans un .cbz';

  @override
  String browse_connections_count(Object count) {
    return '$count connexion(s)';
  }

  @override
  String browse_download_queued(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapitres en file de téléchargement',
      one: '$count chapitre en file de téléchargement',
    );
    return '$_temp0';
  }

  @override
  String browse_download_failed(Object error) {
    return 'Téléchargement impossible : $error';
  }

  @override
  String get browse_chapter_label => 'Chapitre';

  @override
  String get browse_download_no_link =>
      'Cette entrée n’a pas de lien exploitable.';

  @override
  String get browse_download_no_chapters =>
      'Aucun chapitre disponible pour ce titre.';

  @override
  String get browse_download_no_valid_chapter =>
      'Aucun chapitre valide à télécharger.';

  @override
  String get browse_section_new => 'Nouvelle section';

  @override
  String get browse_section_rename => 'Renommer la section';

  @override
  String get browse_section_rename_short => 'Renommer';

  @override
  String browse_section_delete_title(Object name) {
    return 'Supprimer « $name » ?';
  }

  @override
  String get browse_section_delete_body =>
      'La section est supprimée. Les extensions restent installées.';

  @override
  String get browse_section_name_hint => 'Nom de la section';

  @override
  String get browse_section_empty_title => 'Aucune section';

  @override
  String get browse_section_empty_body =>
      'Crée une section (par ex. « Hentai ») puis ajoute-lui les extensions que tu veux y regrouper.';

  @override
  String browse_section_extension_count(Object count) {
    return '$count extension(s)';
  }

  @override
  String get browse_section_add_extensions => 'Ajouter des extensions';

  @override
  String get browse_section_detail_empty =>
      'Cette section est vide. Ajoute des extensions pour les retrouver ici.';

  @override
  String get browse_section_picker_title => 'Extensions de la section';

  @override
  String get browse_section_no_extensions =>
      'Aucune extension installée pour ce type.';

  @override
  String browse_section_add_to(Object name) {
    return 'Ajouter « $name » à une section';
  }

  @override
  String get browse_section_create_first =>
      'Crée d’abord une section depuis le menu ⋮ de l’Explorateur.';

  @override
  String get browse_section_default_name => 'Section';

  @override
  String get browse_validate => 'Valider';

  @override
  String get browse_remove_tooltip => 'Retirer';

  @override
  String get browse_section_options => 'Options de la section';

  @override
  String get browse_section_enable => 'Activer la section';

  @override
  String get browse_section_disable => 'Désactiver la section';

  @override
  String get browse_section_pin => 'Épingler la section';

  @override
  String get browse_section_unpin => 'Désépingler la section';

  @override
  String get browse_load_extensions_failed =>
      'Impossible de charger les extensions';

  @override
  String get browse_check_connection =>
      'Réessaie après avoir vérifié la connexion.';

  @override
  String get browse_install_from_marketplace =>
      'Installe une extension depuis le Marketplace';

  @override
  String get browse_go_to_market => 'Aller au Marketplace';

  @override
  String get browse_no_matching_extension =>
      'Aucune extension ne correspond à la recherche ou aux filtres.';

  @override
  String get browse_scanning_extensions => 'Analyse des extensions…';

  @override
  String get browse_extension_settings => 'Paramètres de l’extension';

  @override
  String get browse_pin => 'Épingler';

  @override
  String get browse_unpin => 'Désépingler';

  @override
  String get browse_filter_installed => 'Extensions installées';

  @override
  String get browse_filter_active_only => 'Sources actives uniquement';

  @override
  String get browse_filter_content_nsfw => 'Contenu et NSFW';

  @override
  String get browse_filter_all_languages => 'Toutes les langues';

  @override
  String browse_filter_language_prefix(Object code) {
    return 'Langue : $code';
  }

  @override
  String get browse_filter_tags => 'Tags des extensions';

  @override
  String browse_filter_tags_count(Object count) {
    return '$count tag(s) sélectionné(s)';
  }

  @override
  String get browse_filter_done => 'Terminé';

  @override
  String get browse_filter_clear_search => 'Effacer la recherche';

  @override
  String get browse_filter_search_installed =>
      'Rechercher une extension installée';

  @override
  String get browse_tag_cloudflare => 'Cloudflare';

  @override
  String get browse_tag_account => 'Compte requis';

  @override
  String get browse_tag_drm => 'DRM';

  @override
  String get browse_tag_aggregator => 'Agrégateur';

  @override
  String get browse_tag_comments => 'Commentaires';

  @override
  String get browse_tag_torrent => 'Torrent';

  @override
  String get browse_tag_update => 'Mise à jour disponible';

  @override
  String get browse_tag_javascript => 'JavaScript';

  @override
  String get browse_tag_dart => 'Dart';

  @override
  String get browse_url_copied => 'URL copiée !';

  @override
  String browse_launch_failed(Object url) {
    return 'Impossible de lancer $url';
  }

  @override
  String get browse_no_local_layout =>
      'Aucun layout local disponible pour cette extension.';

  @override
  String get browse_layout_root_object =>
      'La racine du layout doit être un objet.';

  @override
  String get browse_save_card_failed =>
      'Impossible d’enregistrer la carte de recherche.';

  @override
  String get browse_search_card_saved => 'Carte de recherche enregistrée.';

  @override
  String browse_search_layout_invalid(Object error) {
    return 'Layout de recherche invalide : $error';
  }

  @override
  String get browse_invalid_site_url => 'URL du site invalide.';

  @override
  String get browse_login_open_failed =>
      'Impossible d’ouvrir la page de connexion.';

  @override
  String get browse_session_cleared => 'Session effacée pour cette extension.';

  @override
  String get browse_session_clear_failed =>
      'Impossible d’effacer la session de cette extension.';

  @override
  String get browse_session_checking => 'Vérification de la connexion…';

  @override
  String get browse_session_logging_in => 'Connexion en cours…';

  @override
  String get browse_session_logging_out => 'Déconnexion en cours…';

  @override
  String get browse_session_saved => 'Session du site enregistrée';

  @override
  String browse_session_connected(Object identity) {
    return 'Connecté : $identity';
  }

  @override
  String get browse_session_not_connected => 'Non connecté';

  @override
  String get browse_session_unavailable => 'État de connexion indisponible';

  @override
  String get browse_check_connection_short => 'Vérifier la connexion';

  @override
  String get browse_account_connected => 'Compte connecté';

  @override
  String get browse_account_fallback => 'Compte';

  @override
  String get browse_no_favorites => 'Aucun favori disponible.';

  @override
  String get browse_untitled => 'Sans titre';

  @override
  String browse_more_favorites(Object count) {
    return '+$count autres favoris';
  }

  @override
  String browse_expires_on(Object date) {
    return 'Expire le $date';
  }

  @override
  String get browse_details_unavailable => 'Détails indisponibles';

  @override
  String get browse_premium_status => 'Statut Premium';

  @override
  String get browse_status_unavailable => 'Statut indisponible';

  @override
  String get browse_status_active => 'Actif';

  @override
  String get browse_status_inactive => 'Inactif';

  @override
  String get browse_favorites => 'Favoris';

  @override
  String get browse_edit_base_url => 'Modifier l’URL de base';

  @override
  String get browse_base_url => 'URL de base';

  @override
  String get browse_base_url_updated => 'URL mise à jour !';

  @override
  String get browse_base_url_undefined => 'URL de base non définie.';

  @override
  String get browse_import_cookies => 'Importer des cookies';

  @override
  String get browse_cookies_format =>
      'Collez les cookies au format : clé=valeur; clé2=valeur2';

  @override
  String get browse_cookies_hint => 'session=abc123; token=xyz789';

  @override
  String get browse_cookies_imported => 'Cookies importés !';

  @override
  String get browse_cookies_import_failed =>
      'Erreur lors de l’import des cookies.';

  @override
  String get browse_cookies_none_available =>
      'Aucun cookie disponible pour cette extension.';

  @override
  String get browse_cookies_copied => 'Cookies copiés !';

  @override
  String get browse_cookies_none_stored =>
      'Aucun cookie stocké pour cette extension.';

  @override
  String get browse_export_cookies => 'Exporter les cookies';

  @override
  String get browse_stored_cookies => 'Cookies stockés';

  @override
  String get browse_user_agent => 'User-Agent';

  @override
  String get browse_user_agent_help =>
      'Laissez vide pour utiliser le User-Agent par défaut.';

  @override
  String get browse_reset => 'Réinitialiser';

  @override
  String get browse_user_agent_reset => 'User-Agent réinitialisé.';

  @override
  String get browse_user_agent_updated => 'User-Agent mis à jour !';

  @override
  String get browse_clear_data_title => 'Effacer les données ?';

  @override
  String get browse_clear_data_body =>
      'Cela supprimera toutes les préférences, cookies et données associés à cette extension.';

  @override
  String get browse_clear_data_confirm => 'Effacer';

  @override
  String get browse_data_cleared => 'Données effacées !';

  @override
  String get browse_clear_cache_title => 'Vider le cache ?';

  @override
  String get browse_clear_cache_body =>
      'Cela rechargera les préférences de l’extension depuis la base locale et tentera d’invalider le cache HTTP de cette source. Les cookies ne sont pas affectés.';

  @override
  String get browse_cache_emptied => 'Vider';

  @override
  String get browse_prefs_reloaded =>
      'Préférences rechargées. Rouvrez la source pour actualiser le cache.';

  @override
  String get browse_http_headers => 'En-têtes HTTP';

  @override
  String get browse_no_headers => 'Aucun en-tête défini.';

  @override
  String get browse_headers_copied => 'En-têtes copiés !';

  @override
  String get browse_extension_missing =>
      'Cette extension n’existe plus dans le stockage local.';

  @override
  String get browse_extension_uninstalled => 'Extension désinstallée.';

  @override
  String browse_uninstall_failed(Object error) {
    return 'Erreur lors de la désinstallation : $error';
  }

  @override
  String get browse_uninstall_extension => 'Désinstaller l’extension';

  @override
  String get browse_cookies_deleted => 'Cookies supprimés !';

  @override
  String get browse_import_cookie => 'Importer cookie';

  @override
  String get browse_view_cookies => 'Voir cookies';

  @override
  String get browse_clear_cookies => 'Effacer cookies';

  @override
  String get browse_clear_cache_short => 'Effacer le cache';

  @override
  String get browse_clear_data_short => 'Effacer les données';

  @override
  String get browse_edit_url => 'Modifier l’URL';

  @override
  String get browse_view_headers => 'Voir les en-têtes';

  @override
  String get browse_edit_user_agent => 'Modifier User-Agent';

  @override
  String get browse_obsolete => 'Obsolète';

  @override
  String get browse_not_installed => 'Non installée';

  @override
  String get browse_account_required => 'Compte requis';

  @override
  String get browse_repository => 'Dépôt';

  @override
  String get browse_available => 'Disponible';

  @override
  String get browse_account_and_features => 'Compte et fonctionnalités';

  @override
  String get browse_account_desc =>
      'La connexion et les informations affichées sont propres à cette extension. Les données de session utilisées par ses requêtes restent séparées.';

  @override
  String get browse_account_desc_generic =>
      'Les informations affichées sont fournies par les méthodes déclarées par cette extension.';

  @override
  String get browse_sign_in => 'Se connecter';

  @override
  String get browse_clear_session => 'Effacer la session';

  @override
  String get browse_home_layout => 'Disposition de l’accueil';

  @override
  String get browse_edit_visually => 'Éditer visuellement';

  @override
  String get browse_search_results => 'Résultats de recherche';

  @override
  String get browse_choose_result_card => 'Choisir une carte de résultat';

  @override
  String get browse_extension_word => 'Extension';

  @override
  String get browse_open_settings => 'Ouvrir les paramètres';

  @override
  String get browse_diag_export_report => 'Exporter le rapport';

  @override
  String browse_diag_files_count(Object count) {
    return '$count fichiers';
  }

  @override
  String get browse_diag_summary_view => 'Vue synthèse';

  @override
  String get browse_diag_view_raw => 'Voir le rapport brut';

  @override
  String get browse_diag_copy => 'Copier';

  @override
  String browse_diag_raw_report(Object format) {
    return 'Rapport brut — $format';
  }

  @override
  String browse_diag_chars_count(Object count) {
    return '$count characters';
  }

  @override
  String get browse_diag_tab_extension => 'Extension';

  @override
  String get browse_diag_tab_detail => 'Détail';

  @override
  String get browse_diag_in_progress => 'Diagnostic en cours…';

  @override
  String get browse_diag_waiting => 'En attente du diagnostic';

  @override
  String get browse_diag_test_extension => 'Tester cette extension';

  @override
  String get browse_diag_interrupted =>
      'Diagnostic interrompu — certaines étapes n’ont pas pu être exécutées.';

  @override
  String get browse_diag_retest => 'Retester cette extension';

  @override
  String browse_diag_results_count(Object count) {
    return '$count résultats';
  }

  @override
  String browse_diag_logs(Object label) {
    return 'LOGS — $label';
  }

  @override
  String get browse_diag_no_trace => 'Aucune trace pour cette étape.';

  @override
  String browse_diag_sources_count(Object count) {
    return '$count sources';
  }

  @override
  String browse_diag_page_of(Object page, Object total) {
    return 'Page $page / $total';
  }

  @override
  String get browse_diag_image_unreachable => 'Image inaccessible';

  @override
  String get browse_diag_open_detail => 'Ouvrir le détail';

  @override
  String get browse_diag_no_errors => 'Aucune erreur détectée sur les étapes.';

  @override
  String browse_diag_running(Object label) {
    return 'Diagnostic $label en cours…';
  }

  @override
  String browse_diag_title(Object label) {
    return 'Diagnostic $label';
  }

  @override
  String get browse_diag_no_extension_installed => 'Aucune extension installée';

  @override
  String get browse_diag_change_filters =>
      'Modifiez la recherche ou les filtres depuis le panneau Panel.';

  @override
  String get browse_diag_no_extension_selected =>
      'Aucune extension sélectionnée';

  @override
  String get browse_diag_no_results_yet => 'Pas encore de résultats';

  @override
  String get browse_diag_no_report => 'Aucun rapport';

  @override
  String get browse_diag_control_panel => 'Panel de contrôle';

  @override
  String get browse_diag_all => 'Toutes';

  @override
  String get browse_diag_everything => 'Tout';

  @override
  String get browse_diag_sfw => 'SFW';

  @override
  String get browse_diag_only_errors => 'Afficher uniquement les erreurs';

  @override
  String get browse_diag_only_tested =>
      'Afficher uniquement les extensions testées';

  @override
  String get browse_diag_canceling => 'Annulation…';

  @override
  String get browse_diag_panel => 'Panel';

  @override
  String get browse_diag_results => 'Résultats';

  @override
  String get browse_diag_all_respond => 'Toutes les sources répondent ✓';

  @override
  String browse_diag_unanalyzed(Object count) {
    return '$count non analysée(s)';
  }

  @override
  String browse_diag_remaining(Object count) {
    return '$count restantes';
  }

  @override
  String get browse_diag_restart => 'Relancer';

  @override
  String get browse_diag_err_short => 'Err.';

  @override
  String get browse_diag_tested => 'Testées';

  @override
  String get browse_create_title => 'Créer une extension';

  @override
  String get browse_create_language => 'LANGAGE';

  @override
  String get browse_create_information => 'INFORMATIONS';

  @override
  String get browse_create_name => 'Nom';

  @override
  String get browse_create_name_hint => 'ex : myAnime';

  @override
  String get browse_create_api_url => 'API URL (optionnel)';

  @override
  String get browse_create_icon_url => 'URL icône';

  @override
  String get browse_create_notes => 'Notes';

  @override
  String get browse_create_notes_hint => 'ex : nécessite une connexion';

  @override
  String get browse_create_type => 'TYPE';

  @override
  String get browse_create_source => 'Source';

  @override
  String get browse_create_lang_iso => 'Langue (code ISO)';

  @override
  String get browse_create_lang_hint => 'ex : fr, en, ja';

  @override
  String get browse_create_exists => 'Ce nom d’extension existe déjà.';

  @override
  String get browse_create_native_recommended => 'Native · Recommandé';

  @override
  String get browse_create_js_universal => 'JS universel';

  @override
  String get browse_layout_format => 'Formater (indenté)';

  @override
  String get browse_layout_minify => 'Minifier';

  @override
  String get browse_layout_save => 'Enregistrer le layout';

  @override
  String get browse_layout_placeholder => 'Le JSON du layout apparaîtra ici';

  @override
  String get browse_layout_saving => 'Enregistrement…';

  @override
  String get browse_layout_wrap => 'Retour à la ligne';

  @override
  String get browse_layout_numbers => 'Numéros';

  @override
  String get browse_layout_left => 'Gauche';

  @override
  String get browse_layout_center => 'Centre';

  @override
  String get browse_code_import_file => 'Importer un fichier';

  @override
  String browse_code_file_imported(Object name) {
    return 'Fichier importé : $name';
  }

  @override
  String browse_code_import_error(Object error) {
    return 'Erreur import : $error';
  }

  @override
  String get browse_code_save => 'Sauvegarder';

  @override
  String get browse_code_saved => 'Sauvegardé';

  @override
  String get browse_code_clear_logs => 'Effacer les logs';

  @override
  String get browse_pref_setting => 'Réglage';

  @override
  String get browse_pref_choice => 'Choix';

  @override
  String get browse_pref_multi_choice => 'Choix multiples';

  @override
  String browse_anime_episode(Object number) {
    return 'Épisode $number';
  }

  @override
  String browse_anime_play_failed(Object error) {
    return 'Lecture impossible : $error';
  }

  @override
  String get browse_anime_episode_sources => 'Sources de l’épisode';

  @override
  String get browse_anime_play_episode => 'Lire cet épisode';

  @override
  String browse_local_how_to_title(Object type) {
    return 'Local $type — Comment utiliser';
  }

  @override
  String get browse_alternative => 'Alternatif';

  @override
  String get browse_close => 'Fermer';

  @override
  String get browse_copy => 'Copier';

  @override
  String browse_diag_steps_header(Object media) {
    return 'Étapes — Popular · Latest · Détail · $media';
  }

  @override
  String get browse_diag_videos => 'Vidéos';

  @override
  String get browse_diag_pages => 'Pages';

  @override
  String get browse_diag_not_tested => 'non testé';

  @override
  String browse_diag_lang_filter(Object name) {
    return 'Langue: $name';
  }

  @override
  String browse_diag_type_filter(Object name) {
    return 'Type: $name';
  }

  @override
  String get browse_diag_nsfw_only => 'NSFW seulement';

  @override
  String get browse_diag_sfw_only => 'SFW seulement';

  @override
  String get browse_diag_all_extensions => 'Toutes les extensions';

  @override
  String browse_diag_notify_running(Object label) {
    return 'Diagnostic $label en cours…';
  }

  @override
  String browse_diag_notify_title(Object label) {
    return 'Diagnostic $label';
  }

  @override
  String browse_diag_cancelled(Object done, Object total) {
    return 'Diagnostic annulé — $done / $total analysée(s).';
  }

  @override
  String browse_diag_finished(Object failed, Object ok) {
    return 'Diagnostic terminé — $ok OK · $failed échec(s).';
  }

  @override
  String get browse_diag_cancelling_snack => 'Annulation du diagnostic…';

  @override
  String browse_diag_retest_cancelled(Object name) {
    return 'Retest annulé pour $name.';
  }

  @override
  String browse_diag_retest_ok(Object name) {
    return '✅ $name répond correctement maintenant.';
  }

  @override
  String browse_diag_retest_fail(Object name) {
    return '❌ $name échoue toujours — voir les logs de l’étape.';
  }

  @override
  String get browse_diag_no_report_available =>
      'Aucun rapport disponible — lancez un diagnostic.';

  @override
  String browse_diag_report_copied(Object format) {
    return 'Rapport $format copié ✓';
  }

  @override
  String get browse_diag_no_extension_selected_snack =>
      'Aucune extension sélectionnée — activez-en au moins une.';

  @override
  String get browse_diag_no_extension_filter =>
      'Aucune extension pour ce filtre.';

  @override
  String get browse_diag_ready => 'Prêt à diagnostiquer';

  @override
  String get browse_diag_paused => 'En pause';

  @override
  String get browse_diag_running_state => 'Diagnostic en cours';

  @override
  String get browse_diag_interrupted_state => 'Interrompu';

  @override
  String get browse_diag_complete => 'Diagnostic terminé';

  @override
  String get browse_diag_complete_errors => 'Terminé avec erreurs';

  @override
  String get browse_diag_ready_short => 'Prêt';

  @override
  String browse_diag_extensions_analyzed(
    Object done,
    Object elapsed,
    Object total,
  ) {
    return '$done / $total extensions analysées · $elapsed';
  }

  @override
  String browse_diag_select_hint(Object count) {
    return 'Cochez les extensions à tester · $count sélectionnées';
  }

  @override
  String get browse_diag_panel_type => 'Type';

  @override
  String get browse_diag_panel_content => 'Contenu';

  @override
  String get browse_diag_panel_options => 'Options';

  @override
  String get browse_diag_resume => 'Reprendre';

  @override
  String get browse_diag_pause => 'Pause';

  @override
  String get browse_diag_start => 'Lancer le diagnostic';

  @override
  String get browse_diag_view_extensions => 'Voir les extensions';

  @override
  String get browse_diag_open_panel => 'Ouvrir le Panel';

  @override
  String get browse_diag_back => 'Retour';

  @override
  String get browse_diag_add_extensions =>
      'Ajoutez des extensions depuis le Marketplace avant de lancer un diagnostic.';

  @override
  String get browse_diag_no_extension_filters =>
      'Aucune extension pour ces filtres';

  @override
  String get browse_diag_touch_extension =>
      'Touchez une extension dans la liste pour afficher ses étapes, logs et erreurs détaillées.';

  @override
  String get browse_diag_results_appear =>
      'Les extensions analysées apparaîtront ici avec leurs étapes et logs.';

  @override
  String get browse_diag_run_for_report =>
      'Lancez un diagnostic pour obtenir un rapport détaillé exportable (Markdown, JSON, TXT, CSV).';

  @override
  String browse_diag_step_failed(Object count) {
    return '$count étape(s) en échec — ouvrez chaque étape pour les logs.';
  }

  @override
  String get browse_diag_extension_word => 'Extension';

  @override
  String get browse_diag_analyzing => 'Analyse en cours…';

  @override
  String get browse_diag_waiting_short => 'En attente…';

  @override
  String get browse_local_folder => '📁 Dossier local';

  @override
  String get browse_local_formats => '🗂️ Formats supportés';

  @override
  String get browse_local_organization => '🗃️ Organisation des dossiers';

  @override
  String get browse_local_recommended_structure => 'Structure recommandée :';

  @override
  String get browse_local_tips => 'Astuces';

  @override
  String get browse_local_default => 'Par défaut';

  @override
  String get browse_local_alt => 'Alternatif';

  @override
  String browse_local_default_path(Object type) {
    return 'Sur mon iPhone → Watchtower → Local/$type';
  }

  @override
  String browse_local_alt_path(Object type) {
    return 'Sur mon iPhone → Watchtower → $type';
  }

  @override
  String get browse_local_scan_note =>
      'Watchtower scannera ce dossier automatiquement à l’ouverture de la source locale.';

  @override
  String browse_local_hero_title(Object type) {
    return 'Source Locale $type';
  }

  @override
  String get browse_local_hero_subtitle =>
      'Lis tes fichiers locaux directement depuis ton appareil, sans connexion internet.';

  @override
  String browse_local_tip_source(Object type) {
    return 'Ouvre la source « $type Local » dans Browse → Sources pour voir tes fichiers.';
  }

  @override
  String get browse_local_tip_subfolder =>
      'Crée un sous-dossier par titre pour une meilleure organisation.';

  @override
  String get browse_local_tip_cover =>
      'Un fichier cover.jpg dans le dossier du titre sera utilisé comme couverture.';

  @override
  String get browse_local_tip_pull =>
      'Tire vers le bas sur la bibliothèque locale pour rescanner les fichiers.';

  @override
  String get browse_local_type_music => 'Musique';

  @override
  String get browse_local_type_game => 'Jeu';

  @override
  String get browse_local_type_plugin => 'Plugin';

  @override
  String get browse_create_base_url => 'URL de base';

  @override
  String get browse_account_required_chip => '🔐 Compte requis';

  @override
  String get browse_drm_chip => '🔒 DRM';

  @override
  String browse_version_up(Object version) {
    return '↑ v$version';
  }

  @override
  String browse_version_short(Object version) {
    return 'v$version';
  }

  @override
  String get browse_cookies => 'Cookies';

  @override
  String get browse_user_agent_hint => 'Mozilla/5.0 ...';

  @override
  String get browse_cloudflare => 'Cloudflare';

  @override
  String get settings_remote_bypass_title => 'Serveur de contournement distant';

  @override
  String get settings_remote_bypass_help =>
      'Entrez l’URL de votre instance FlareSolverr (ex : http://192.168.1.10:8191)';

  @override
  String get settings_remote_server_url => 'URL du serveur';

  @override
  String get settings_remote_api_key => 'Clé API (optionnel)';

  @override
  String get settings_remote_timeout => 'Délai d’attente (ms)';

  @override
  String get settings_remote_trigger_mode => 'Mode de déclenchement';

  @override
  String get settings_remote_mode_auto => 'Automatique';

  @override
  String get settings_remote_mode_auto_desc =>
      'Utilise le serveur distant dès que les 2 tentatives locales échouent';

  @override
  String get settings_remote_mode_on_demand => 'Sur demande';

  @override
  String get settings_remote_mode_on_demand_desc =>
      'Utilise le serveur distant uniquement quand vous appuyez sur « Contourner via serveur distant »';

  @override
  String get settings_save => 'Enregistrer';

  @override
  String get settings_clear_database => 'Effacer la base de données';

  @override
  String settings_clear_database_body(Object count) {
    return '$count série(s) non enregistrées dans votre bibliothèque seront supprimées.\n\nCette action est irréversible.';
  }

  @override
  String get settings_clear_image_caches_title =>
      'Vider tous les caches d’images ?';

  @override
  String get settings_clear_image_caches_body =>
      'Les couvertures et les icônes d’extensions seront rechargées au prochain affichage. Vos téléchargements ne sont pas affectés.';

  @override
  String get settings_share_crash_reports =>
      'Partager les rapports de plantage';

  @override
  String get settings_share_crash_reports_desc =>
      'Enregistre les rapports de plantage dans un fichier pour les partager avec les développeurs';

  @override
  String get settings_detailed_reports => 'Rapports détaillés';

  @override
  String get settings_detailed_reports_desc =>
      'Inclut des rapports détaillés dans les traces systèmes (réduit les performances de l’application)';

  @override
  String get settings_onboarding_guide => 'Guide de premier lancement';

  @override
  String get settings_onboarding_guide_desc =>
      'Relancer le tutoriel de démarrage';

  @override
  String get settings_manage_notifications =>
      'Gérer les alertes de l’application';

  @override
  String get settings_disable_battery_optimisation =>
      'Désactiver la fonction d’optimisation de la batterie';

  @override
  String get settings_disable_battery_optimisation_desc =>
      'Facilite les mises à jour et sauvegardes de la bibliothèque en arrière-plan';

  @override
  String get settings_dont_kill_my_app_desc =>
      'Certains fabricants ont mis en place des restrictions supplémentaires sur les applications qui tuent les services d’arrière-plan. Ce site Web contient plus d’informations sur la manière de résoudre ce problème.';

  @override
  String get settings_remote_enable => 'Activer le serveur distant';

  @override
  String settings_remote_connected(Object url) {
    return 'Connecté à $url';
  }

  @override
  String get settings_remote_none_configured =>
      'Aucun serveur configuré — Appuyez sur Configurer';

  @override
  String get settings_remote_configure => 'Configurer le serveur distant';

  @override
  String get settings_remote_configure_desc =>
      'URL, clé API, délai, mode de déclenchement';

  @override
  String get settings_flaresolverr_help =>
      'FlareSolverr est un serveur proxy qui utilise un navigateur headless pour résoudre les challenges Cloudflare. Installez-le sur votre machine ou serveur local et entrez son URL ici.';

  @override
  String get settings_reindex_downloads => 'Réindexer les téléchargements';

  @override
  String get settings_reindex_downloads_desc =>
      'Recherche les fichiers déjà présents sur le disque et corrige les entrées manquantes';

  @override
  String get settings_downloads_not_in_library =>
      'Ajouter les téléchargements manquants';

  @override
  String get settings_downloads_not_in_library_desc =>
      'Ajoute à la bibliothèque les séries téléchargées qui n’y sont pas encore';

  @override
  String get settings_clear_database_desc =>
      'Supprimer l’historique des séries qui ne sont pas enregistrées dans votre bibliothèque';

  @override
  String get settings_clear_cookies => 'Effacer les cookies';

  @override
  String get settings_clear_webview_data => 'Effacer les données WebView';

  @override
  String get settings_doh => 'DNS sur HTTPS (DoH)';

  @override
  String get settings_default_user_agent_list =>
      'Liste d’agents utilisateurs par défaut';

  @override
  String get settings_reset_user_agent =>
      'Réinitialiser la liste d’agents utilisateurs';

  @override
  String get settings_icon_cover_cache => 'Cache des icônes et couvertures';

  @override
  String get settings_max_cache_size => 'Taille maximale du cache';

  @override
  String get settings_max_cache_size_desc =>
      'Plafond total de tous les caches d’images. Le plus ancien est supprimé en premier quand la limite est atteinte.';

  @override
  String get settings_clear_icon_cache =>
      'Vider le cache des icônes d’extensions';

  @override
  String get settings_clear_cover_cache =>
      'Vider le cache des couvertures de bibliothèque';

  @override
  String get settings_clear_all_image_caches =>
      'Vider tous les caches d’images';

  @override
  String get settings_refresh_cache_sizes => 'Rafraîchir les tailles de cache';

  @override
  String get settings_refresh_cache_sizes_desc =>
      'Recalcule la taille des caches disque';

  @override
  String settings_current_size(Object size) {
    return 'Taille actuelle : $size';
  }

  @override
  String settings_current_total_size(Object size) {
    return 'Taille totale actuelle : $size';
  }

  @override
  String get settings_refresh_library_covers =>
      'Actualiser les couvertures de la bibliothèque';

  @override
  String get settings_refreshing_covers => 'Actualisation des couvertures…';

  @override
  String get settings_reset_reader_per_series =>
      'Réinitialiser les paramètres du lecteur par série';

  @override
  String get settings_reset_reader_per_series_desc =>
      'Réinitialise le mode de lecture et l’orientation de toutes les séries';

  @override
  String get settings_reset_reader_title =>
      'Réinitialiser les paramètres du lecteur';

  @override
  String get settings_reader_reset_done =>
      'Paramètres du lecteur réinitialisés';

  @override
  String get settings_error => 'Erreur';

  @override
  String get settings_update_library_titles =>
      'Mettre à jour les titres des séries de la bibliothèque';

  @override
  String get settings_update_library_titles_desc =>
      'Attention : si une série est renommée, elle sera supprimée de la file d’attente de téléchargement.';

  @override
  String get settings_updating_titles => 'Mise à jour des titres en cours…';

  @override
  String get settings_no_non_ascii =>
      'Interdire les noms de fichiers non ASCII';

  @override
  String get settings_no_non_ascii_desc =>
      'Assure la compatibilité avec certains supports de stockage qui ne prennent pas en charge Unicode';

  @override
  String get settings_bitmap_threshold =>
      'Seuil de bitmap matériel personnalisé';

  @override
  String get settings_bitmap_threshold_desc =>
      'Si le lecteur charge une image vierge, réduire progressivement le seuil.';

  @override
  String get settings_old_decoder =>
      'Utiliser l’ancien décodeur pour le lecteur de bandes longues';

  @override
  String get settings_old_decoder_desc =>
      'Affecte les performances. Ne l’activer que si la réduction du seuil de bitmap ne résout pas les problèmes d’images vierges';

  @override
  String get settings_custom_display_profile =>
      'Profil d’affichage personnalisé';

  @override
  String get settings_installer => 'Installeur';

  @override
  String get settings_revoke_extra_repo_extensions =>
      'Révoquer les extensions provenant d’un répertoire additionnel';

  @override
  String get settings_revoke_extensions_title => 'Révoquer les extensions';

  @override
  String get settings_revoke_extensions_body =>
      'Toutes les extensions provenant de dépôts additionnels seront révoquées.';

  @override
  String get settings_revoke => 'Révoquer';

  @override
  String get settings_extensions_revoked => 'Extensions révoquées';

  @override
  String get settings_interface_scale => 'Échelle de l’interface';

  @override
  String get settings_interface_scale_desc =>
      'Adapte la taille de l’interface (texte + espacements). Utile pour les petits écrans comme l’iPhone 7.';

  @override
  String settings_default_suffix(Object value) {
    return '$value (défaut)';
  }

  @override
  String get settings_logs_enable_hint =>
      'Activez les logs dans À propos > Développeur pour configurer ces options.';

  @override
  String get settings_log_mode => 'Mode de logging';

  @override
  String get settings_log_suppress_images => 'Supprimer erreurs d’images';

  @override
  String get settings_log_suppress_images_desc =>
      'Ne pas enregistrer les erreurs de logos 404';

  @override
  String get settings_log_active_categories => 'Catégories actives';

  @override
  String get settings_log_customisable => 'personnalisables';

  @override
  String get settings_log_tag_ext => 'Extensions [EXT]';

  @override
  String get settings_log_tag_ext_desc =>
      'Installation, mise à jour, erreurs d’extensions';

  @override
  String get settings_log_tag_install => 'Installation détaillée [INSTALL]';

  @override
  String get settings_log_tag_install_desc =>
      'Chaque étape d’installation/désinstallation';

  @override
  String get settings_log_tag_dl => 'Téléchargements [DL]';

  @override
  String get settings_log_tag_dl_desc =>
      'Progression, reprise, erreurs de téléchargements';

  @override
  String get settings_log_tag_hls => 'HLS streaming [HLS]';

  @override
  String get settings_log_tag_hls_desc =>
      'Segments HLS, manifest, erreurs de stream';

  @override
  String get settings_log_tag_net => 'Réseau [NET]';

  @override
  String get settings_log_tag_net_desc =>
      'Requêtes HTTP, redirections, erreurs réseau';

  @override
  String get settings_log_tag_manga => 'Manga [MANGA]';

  @override
  String get settings_log_tag_manga_desc =>
      'Chargement série, chapitres, métadonnées';

  @override
  String get settings_log_tag_reader => 'Lecteur [READER]';

  @override
  String get settings_log_tag_reader_desc =>
      'Navigation lecteur, zoom, orientation';

  @override
  String get settings_log_tag_page => 'Pages manga [PAGE]';

  @override
  String get settings_log_tag_page_desc =>
      '⚡ Chaque page chargée (très verbeux)';

  @override
  String get settings_log_tag_watch => 'Lecture vidéo [WATCH]';

  @override
  String get settings_log_tag_watch_desc =>
      'Ouverture épisode, buffering, watchdog 60 s';

  @override
  String get settings_log_tag_maint => 'Maintenance [MAINT]';

  @override
  String get settings_log_tag_maint_desc =>
      'Nettoyage cookies, BDD, réindexation, tâches d’arrière-plan';

  @override
  String get settings_log_tag_ui => 'Interface [UI]';

  @override
  String get settings_log_tag_ui_desc => 'Événements et erreurs d’interface';

  @override
  String get settings_log_tag_img => 'Images [IMG]';

  @override
  String get settings_log_tag_img_desc =>
      'Téléchargement des couvertures : cache, réseau, échecs';

  @override
  String get settings_silent_updates => 'Mises à jour silencieuses';

  @override
  String get settings_silent_active =>
      'Actif — les mises à jour s’installent automatiquement sans confirmation.';

  @override
  String get settings_silent_shizuku_required =>
      'Shizuku est nécessaire pour une configuration initiale unique. Appuyez pour configurer.';

  @override
  String get settings_silent_shizuku_not_running =>
      'Shizuku n’est pas démarré. Ouvrez Shizuku puis revenez ici.';

  @override
  String get settings_silent_checking => 'Vérification…';

  @override
  String get settings_auto_install => 'Installation automatique';

  @override
  String get settings_data => 'Données';

  @override
  String get settings_network => 'Réseau';

  @override
  String get settings_reader => 'Lecteur';

  @override
  String get settings_display => 'Affichage';

  @override
  String get settings_advanced_logs => 'Logs avancés';

  @override
  String get settings_background_activity => 'Activité en arrière-plan';

  @override
  String get settings_advanced => 'Avancé';

  @override
  String get settings_remote_section => 'Contournement Cloudflare distant';

  @override
  String get settings_library => 'Bibliothèque';

  @override
  String get settings_cookies_cleared => 'Cookies effacés';

  @override
  String get settings_webview_data_cleared => 'Données WebView effacées';

  @override
  String get settings_cookies_clear_failed =>
      'Erreur lors de la suppression des cookies';

  @override
  String get settings_webview_clear_failed =>
      'Erreur lors de la suppression des données WebView';

  @override
  String settings_db_cleared(Object count) {
    return 'Base de données nettoyée ($count supprimées)';
  }

  @override
  String get settings_clear => 'Effacer';

  @override
  String get settings_empty => 'Vider';

  @override
  String get settings_reindexing => 'Réindexation en cours…';

  @override
  String settings_reindex_done(Object fixed, Object total) {
    return '$fixed chapitre(s) réindexé(s) sur $total';
  }

  @override
  String get settings_checking => 'Vérification en cours…';

  @override
  String settings_added_to_library(Object count) {
    return '$count série(s) ajoutées à la bibliothèque';
  }

  @override
  String settings_bytes_o(Object bytes) {
    return '$bytes o';
  }

  @override
  String settings_bytes_ko(Object value) {
    return '$value Ko';
  }

  @override
  String settings_bytes_mo(Object value) {
    return '$value Mo';
  }

  @override
  String settings_bytes_go(Object value) {
    return '$value Go';
  }

  @override
  String get settings_icon_cache_cleared => 'Cache des icônes vidé';

  @override
  String get settings_cover_cache_cleared => 'Cache des couvertures vidé';

  @override
  String get settings_all_caches_cleared =>
      'Tous les caches d’images ont été vidés';

  @override
  String get settings_user_agent_reset => 'Agent utilisateur réinitialisé';

  @override
  String get settings_user_agent_reset_failed =>
      'Erreur lors de la réinitialisation';

  @override
  String get settings_battery_settings_failed =>
      'Impossible d’ouvrir les paramètres d’optimisation de batterie.\nAllez dans Paramètres > Batterie > Optimisation de batterie.';

  @override
  String get settings_notifications_hint_android =>
      'Ouvrez Paramètres > Notifications pour gérer les alertes.';

  @override
  String get settings_notifications_hint_ios =>
      'Ouvrez les Réglages système pour gérer les notifications.';

  @override
  String get settings_extreme_warning =>
      '⚡ Extreme – tout est logué. RAM +++. À utiliser avec précaution.';

  @override
  String get settings_debug_warning =>
      '⚠ Mode Debug actif – consommation RAM élevée';

  @override
  String get settings_log_mode_normal => 'Normal';

  @override
  String get settings_log_mode_normal_desc =>
      'INFO+ · extensions & installs uniquement';

  @override
  String get settings_log_mode_verbose => 'Verbose';

  @override
  String get settings_log_mode_verbose_desc =>
      'DEBUG+ · réseau, téléchargements, manga, HLS';

  @override
  String get settings_log_mode_debug => 'Debug';

  @override
  String get settings_log_mode_debug_desc =>
      'DEBUG+ · tout sauf lectures page par page';

  @override
  String get settings_log_mode_extreme => 'Extreme';

  @override
  String get settings_log_mode_extreme_desc =>
      '⚡ TOUT logger – chaque page, segment HLS, événement lecteur';

  @override
  String get settings_scale_default => '100% (défaut)';

  @override
  String settings_percent(Object value) {
    return '$value%';
  }

  @override
  String get reader_show_reading_mode => 'Afficher le mode de lecture';

  @override
  String get reader_show_reading_mode_desc =>
      'Affiche la liste des modes de lecture à l’ouverture du lecteur';

  @override
  String get reader_show_tap_zones =>
      'Afficher les zones tactiles (superposition)';

  @override
  String get reader_show_tap_zones_desc =>
      'Affichage bref à l’ouverture du lecteur';

  @override
  String get reader_load_ahead_wifi => 'Précharger uniquement en Wi-Fi';

  @override
  String get reader_load_ahead_wifi_desc =>
      'Économise les données mobiles en ne chargeant que les pages proches de celle en cours de lecture';

  @override
  String get reader_pages_preload => 'Nombre de pages à précharger';

  @override
  String get reader_pages_preload_desc =>
      'Le nombre de pages à précharger pendant la lecture. Une valeur plus élevée rend la lecture plus fluide, au prix d’un cache plus grand et d’une consommation de données plus importante.';

  @override
  String get reader_section_display => 'Affichage';

  @override
  String get reader_default_rotation => 'Rotation par défaut';

  @override
  String get reader_cutout => 'Utiliser la zone de l’encoche';

  @override
  String get reader_show_page_number => 'Afficher le numéro des pages';

  @override
  String get reader_section_eink => 'E-Ink';

  @override
  String get reader_eink_flash => 'Flash lors du changement de page';

  @override
  String get reader_eink_flash_desc =>
      'Réduire le ghosting sur les écrans e-ink';

  @override
  String get reader_section_reading => 'En cours';

  @override
  String get reader_skip_read => 'Passer les chapitres marqués comme lus';

  @override
  String get reader_skip_filtered => 'Passer les chapitres filtrés';

  @override
  String get reader_skip_duplicate => 'Ignorer les chapitres en double';

  @override
  String get reader_always_transition =>
      'Toujours afficher la transition entre les chapitres';

  @override
  String get reader_section_pages => 'Pages';

  @override
  String get reader_invert_tap_zones => 'Inverser les zones tactiles';

  @override
  String get reader_zoom_start => 'Position du zoom initial';

  @override
  String get reader_panorama => 'Panoramique des images larges';

  @override
  String get reader_split_wide => 'Diviser les pages larges';

  @override
  String get reader_rotate_wide =>
      'Tourner les pages larges pour qu’elles rentrent';

  @override
  String get reader_disable_zoom_out => 'Désactiver le zoom arrière';

  @override
  String get reader_disable_zoom_out_desc =>
      'Le double-clic ne fait plus que zoomer';

  @override
  String get reader_section_continuous => 'Bande continue';

  @override
  String get reader_side_padding => 'Décalage latéral';

  @override
  String get reader_menu_hide_sensitivity =>
      'Sensibilité pour masquer le menu lors du défilement';

  @override
  String get reader_section_navigation => 'Navigation';

  @override
  String get reader_volume_buttons => 'Avec les boutons de volume';

  @override
  String get reader_volume_buttons_desc =>
      'Utilisez ▲/▼ pour tourner les pages';

  @override
  String get reader_lock_screen => 'Verrouiller l\'écran';

  @override
  String get reader_unlock_screen => 'Déverrouiller l\'écran';

  @override
  String get reader_invert_volume => 'Inverser les boutons de volume';

  @override
  String get reader_volume_forward =>
      '▲ → page suivante  •  ▼ → page précédente';

  @override
  String get reader_volume_backward =>
      '▲ → page précédente  •  ▼ → page suivante';

  @override
  String get reader_vertical_navigator => 'Navigateur de chapitres vertical';

  @override
  String get reader_section_actions => 'Actions';

  @override
  String get reader_long_press_actions =>
      'Afficher les actions en appuyant longuement';

  @override
  String get reader_save_pages_separate =>
      'Enregistrer les pages dans des dossiers séparés';

  @override
  String get reader_option_free => 'Libre';

  @override
  String get reader_option_portrait => 'Portrait';

  @override
  String get reader_option_landscape => 'Paysage';

  @override
  String get reader_option_auto => 'Automatique';

  @override
  String get reader_option_left => 'Gauche';

  @override
  String get reader_option_right => 'Droite';

  @override
  String get reader_option_center => 'Centre';

  @override
  String get reader_option_none => 'Aucun(e)';

  @override
  String get reader_option_both => 'Les deux';

  @override
  String get reader_option_low => 'Basse';

  @override
  String get reader_option_medium => 'Moyenne';

  @override
  String get reader_option_high => 'Haute';

  @override
  String get settings_general_subtitle =>
      'Langue, DNS, recommandations, Discord';

  @override
  String get settings_display_subtitle =>
      'Thème, couleurs, polices, mode sombre';

  @override
  String get settings_library_subtitle =>
      'Catégories, tri, mises à jour automatiques';

  @override
  String get settings_reader_subtitle =>
      'Lecteur manga : page, zoom, sens de lecture';

  @override
  String get settings_player_subtitle =>
      'Lecteur vidéo : qualité, gestes, sous-titres';

  @override
  String get settings_downloads_subtitle =>
      'Dossier, file d’attente, Wi-Fi uniquement';

  @override
  String get settings_auto_backup => 'Sauvegarde automatique';

  @override
  String get settings_auto_backup_subtitle =>
      'Bibliothèque, réglages et cache — survit à la désinstallation';

  @override
  String get settings_tracking_subtitle =>
      'AniList, MyAnimeList, synchronisation du suivi';

  @override
  String get settings_sync_subtitle => 'Sauvegarde cloud et synchronisation';

  @override
  String get settings_browse_subtitle =>
      'Dépôts d’extensions, sources installées';

  @override
  String get settings_security_subtitle =>
      'Verrouillage, mot de passe, biométrie';

  @override
  String get settings_local_sources => 'Sources Locales';

  @override
  String get settings_local_sources_subtitle =>
      'Importer des fichiers depuis un dossier local';

  @override
  String get settings_advanced_subtitle =>
      'Journalisation, cache, options techniques';

  @override
  String get settings_music_hub => 'Music Hub';

  @override
  String get settings_music_hub_subtitle =>
      'Lecteur audio et bibliothèque musicale';

  @override
  String get settings_remote_connection => 'Connexion Distante';

  @override
  String get settings_remote_connection_subtitle =>
      'Accéder à la bibliothèque depuis un navigateur';

  @override
  String get settings_remote_mode => 'Mode Distant';

  @override
  String get settings_remote_mode_subtitle =>
      'Partager la bibliothèque sur le réseau local';

  @override
  String get settings_about_subtitle => 'Version, crédits, licence';

  @override
  String settings_search_no_results(Object query) {
    return 'Aucun résultat pour « $query »';
  }

  @override
  String get settings_search_results => 'Résultats dans les paramètres';

  @override
  String get downloads_section_per_media => 'Par média';

  @override
  String get downloads_watch_engine_subtitle =>
      'Moteur, connexions, épisodes, fillers';

  @override
  String get downloads_manga_subtitle =>
      'Format d’archive, compression, chapitres';

  @override
  String get downloads_wifi_subtitle => 'Connexions, téléchargements Wi-Fi';

  @override
  String get downloads_simultaneous => 'Téléchargements simultanés (max)';

  @override
  String get downloads_speed_limit => 'Limite de vitesse';

  @override
  String get downloads_disk_write_mode => 'Mode d’écriture disque';

  @override
  String get downloads_cards_gestures => 'Cartes & Gestes';

  @override
  String get downloads_cards => 'Cartes de téléchargement';

  @override
  String get downloads_cards_subtitle =>
      'Boutons affichés et actions de balayage';

  @override
  String get downloads_auto_delete => 'Suppression automatique après lecture';

  @override
  String get downloads_quick_nav => 'Navigation rapide (dock)';

  @override
  String get downloads_dock_history => 'Historique dans le dock';

  @override
  String get downloads_dock_updates => 'Mises à jour dans le dock';

  @override
  String get downloads_folder_structure => 'Folder Structure';

  @override
  String get downloads_delete_folder => 'Supprimer le dossier';

  @override
  String get downloads_watchtower_folders => 'Dossiers Watchtower';

  @override
  String get downloads_allow_access => 'Autoriser l’accès';

  @override
  String get settings_idx_title_dns_over_https => 'DNS over HTTPS';

  @override
  String get settings_idx_title_dns_personnalise => 'DNS personnalisé';

  @override
  String get settings_idx_title_user_agent_par_defaut =>
      'User-Agent par défaut';

  @override
  String get settings_idx_title_discord_rich_presence =>
      'Discord Rich Presence';

  @override
  String get settings_idx_title_afficher_la_progression_discord =>
      'Afficher la progression Discord';

  @override
  String get settings_idx_title_mode_tablette => 'Mode tablette';

  @override
  String get settings_idx_title_durees_relatives => 'Durées relatives';

  @override
  String
  get settings_idx_title_rendre_les_images_dans_les_descriptions_de_mangas =>
      'Rendre les images dans les descriptions de mangas';

  @override
  String get settings_idx_title_mode_sombre_pur => 'Mode sombre pur';

  @override
  String get settings_idx_title_niveau_de_melange_des_couleurs =>
      'Niveau de mélange des couleurs';

  @override
  String get settings_idx_title_reorganiser_la_navigation =>
      'Réorganiser la navigation';

  @override
  String get settings_idx_title_interface_effets => 'Interface & Effets';

  @override
  String get settings_idx_title_categorie_par_defaut => 'Catégorie par défaut';

  @override
  String get settings_idx_title_reglages_de_tri_par_categorie =>
      'Réglages de tri par catégorie';

  @override
  String get settings_idx_title_mises_a_jour_automatiques =>
      'Mises à jour automatiques';

  @override
  String
  get settings_idx_title_restrictions_materielles_pour_les_mises_a_jour =>
      'Restrictions matérielles pour les mises à jour';

  @override
  String get settings_idx_title_categories_des_mises_a_jour_inclure_exclure =>
      'Catégories des mises à jour (inclure / exclure)';

  @override
  String get settings_idx_title_actualiser_automatiquement_les_metadonnees =>
      'Actualiser automatiquement les métadonnées';

  @override
  String
  get settings_idx_title_verifier_sil_y_a_une_nouvelle_couverture_ou_synopsis =>
      'Vérifier s’il y a une nouvelle couverture ou synopsis';

  @override
  String get settings_idx_title_mise_a_jour_intelligente =>
      'Mise à jour intelligente';

  @override
  String get settings_idx_title_afficher_le_nombre_de_chapitres_non_lus =>
      'Afficher le nombre de chapitres non lus';

  @override
  String get settings_idx_title_action_de_glisser_a_gauche =>
      'Action de glisser à gauche';

  @override
  String get settings_idx_title_action_de_glisser_a_droite =>
      'Action de glisser à droite';

  @override
  String get settings_idx_title_marquer_un_chapitre_duplique_comme_lu =>
      'Marquer un chapitre dupliqué comme lu';

  @override
  String get settings_idx_title_masquer_les_indicateurs_de_chapitre_manquants =>
      'Masquer les indicateurs de chapitre manquants';

  @override
  String get settings_idx_title_type_de_mise_a_lechelle =>
      'Type de mise à l’échelle';

  @override
  String get settings_idx_title_garder_lecran_allume => 'Garder l’écran allumé';

  @override
  String get settings_idx_title_navigation_par_boutons_de_volume =>
      'Navigation par boutons de volume';

  @override
  String get settings_idx_page_lecteur_video => 'Lecteur Vidéo';

  @override
  String get settings_idx_title_gestes => 'Gestes';

  @override
  String get settings_idx_title_sous_titres => 'Sous-titres';

  @override
  String get settings_idx_title_editeur_de_scripts => 'Éditeur de scripts';

  @override
  String get settings_idx_title_torrent => 'Torrent';

  @override
  String get settings_idx_title_fichiers_utilisateur => 'Fichiers utilisateur';

  @override
  String get settings_idx_page_sources_locales => 'Sources locales';

  @override
  String get settings_idx_title_sources_locales => 'Sources locales';

  @override
  String get settings_idx_title_dont_kill_my_app => 'Don\'t kill my app!';

  @override
  String get settings_idx_page_mode_distant => 'Mode distant';

  @override
  String get settings_idx_title_mode_distant => 'Mode distant';

  @override
  String get settings_search_hint => 'Rechercher dans les paramètres…';

  @override
  String get downloads_simultaneous_title => 'Téléchargements simultanés';

  @override
  String downloads_simultaneous_subtitle(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count téléchargements en parallèle',
      one: '$count téléchargement en parallèle',
    );
    return '$_temp0';
  }

  @override
  String get downloads_disabled => 'Désactivée';

  @override
  String get downloads_write_part => '.part + reprise';

  @override
  String get downloads_write_part_desc =>
      'Écrit dans un fichier .part puis renomme à la fin. Reprise automatique après interruption ; le partiel reste lisible.';

  @override
  String get downloads_write_prealloc => 'Pré-allocation';

  @override
  String get downloads_write_prealloc_desc =>
      'Réserve la taille finale du fichier avant de télécharger. Évite la fragmentation sur les gros fichiers.';

  @override
  String get downloads_write_direct => 'Direct';

  @override
  String get downloads_write_direct_desc =>
      'Écrit directement au chemin final (ancien comportement). Risque de fichier corrompu si interruption.';

  @override
  String get downloads_section_deletion => 'Suppression';

  @override
  String get downloads_auto_delete_subtitle =>
      'Supprime le fichier une fois le contenu lu/visionné';

  @override
  String get downloads_allow_bookmarked_delete =>
      'Autoriser la suppression des chapitres marqués';

  @override
  String get downloads_allow_bookmarked_delete_subtitle =>
      'Permet de supprimer les chapitres avec un marque-page';

  @override
  String get downloads_dock_history_subtitle =>
      'Affiche l’onglet Historique dans la barre de navigation';

  @override
  String get downloads_dock_updates_subtitle =>
      'Affiche l’onglet Mises à jour dans la barre de navigation';

  @override
  String get downloads_default_folder => 'Par défaut';

  @override
  String get downloads_storage_unavailable_snack =>
      'Le dossier de téléchargement n’est pas accessible. Vérifiez l’espace de stockage puis réessayez.';

  @override
  String get downloads_no_folder =>
      'Aucun dossier de téléchargement n’est disponible.';

  @override
  String get downloads_folder_prepare_failed =>
      'Impossible de préparer le dossier de téléchargement.';

  @override
  String downloads_file_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers',
      one: '$count fichier',
    );
    return '$_temp0';
  }

  @override
  String get downloads_folder_not_created => 'Dossier non encore créé';

  @override
  String get library_settings_title => 'Bibliothèque';

  @override
  String get library_settings_section_updates => 'Mises à jour';

  @override
  String get library_settings_section_behavior => 'Comportement';

  @override
  String get library_settings_categories_subtitle =>
      'Créer, renommer et supprimer vos catégories';

  @override
  String get library_settings_edit_categories_subtitle =>
      'Réorganiser et affecter les titres';

  @override
  String get library_settings_default_category => 'Catégorie par défaut';

  @override
  String get library_settings_per_category_sort =>
      'Rendre les réglages de tri propres à chaque catégorie';

  @override
  String get library_settings_update_restrictions =>
      'Restrictions matérielles pour les mises à jour automatiques';

  @override
  String get library_settings_restrictions => 'Restrictions';

  @override
  String library_settings_restrictions_summary(Object list) {
    return 'Restrictions : $list';
  }

  @override
  String library_settings_categories_summary(Object exclude, Object include) {
    return 'Inclure : $include\nExclure : $exclude';
  }

  @override
  String get library_settings_auto_refresh_metadata =>
      'Actualiser automatiquement les métadonnées';

  @override
  String get library_settings_check_new_cover =>
      'Vérifier s’il y a une nouvelle couverture ou synopsis lors des mises à jour de la bibliothèque';

  @override
  String get library_settings_unread_badge =>
      'Afficher le nombre de chapitres non lus sur l’icône des mises à jour';

  @override
  String get library_settings_swipe_left => 'Action de glisser à gauche';

  @override
  String get library_settings_swipe_right => 'Action de glisser à droite';

  @override
  String get library_settings_mark_duplicate =>
      'Marquer un chapitre dupliqué comme lu';

  @override
  String get library_settings_hide_missing =>
      'Masquer les indicateurs de chapitre manquants';

  @override
  String get library_settings_include => 'Inclure';

  @override
  String get library_settings_exclude => 'Exclure';

  @override
  String get library_settings_no_category => 'Aucune catégorie.';

  @override
  String get library_settings_everything => 'Tout';

  @override
  String get library_settings_charging_only => 'Uniquement en charge';

  @override
  String get library_settings_manual => 'Manuelle';

  @override
  String get library_settings_every_2_days => 'Tous les 2 jours';

  @override
  String get library_settings_every_2_weeks => 'Toutes les 2 semaines';

  @override
  String get library_settings_every_month => 'Chaque mois';

  @override
  String get library_settings_smart_new_chapters =>
      'Nouveaux chapitres uniquement';

  @override
  String get library_settings_always => 'Toujours';

  @override
  String get library_settings_mark_chapter => 'Marquer le chapitre';

  @override
  String get library_settings_mark_as_read => 'Marquer comme lu';

  @override
  String get library_settings_swipe_none => 'Aucun(e)';

  @override
  String get downloads_watch_title => 'Téléchargements — Watch';

  @override
  String get downloads_novel_title => 'Téléchargements — Roman';

  @override
  String get downloads_music_title => 'Téléchargements — Musique';

  @override
  String get downloads_game_title => 'Téléchargements — Jeu';

  @override
  String get downloads_engine_section => 'Moteur de téléchargement';

  @override
  String get downloads_connections_section => 'Connexions';

  @override
  String get downloads_behavior_section => 'Comportement';

  @override
  String get downloads_hls_connections => 'Connexions HLS simultanées';

  @override
  String get downloads_hls_connections_subtitle =>
      'Segments téléchargés en parallèle par épisode';

  @override
  String get downloads_episodes_queue => 'Épisodes simultanés (file)';

  @override
  String get downloads_episodes_queue_subtitle =>
      'Nombre d’épisodes téléchargés en même temps';

  @override
  String get downloads_wifi_only => 'Wi-Fi uniquement';

  @override
  String get downloads_wifi_only_subtitle => 'Télécharger uniquement via Wi-Fi';

  @override
  String get downloads_new_episodes => 'Télécharger les nouveaux épisodes';

  @override
  String get downloads_new_episodes_subtitle =>
      'Télécharge automatiquement les nouveaux épisodes disponibles';

  @override
  String get downloads_filler => 'Autoriser les épisodes filler';

  @override
  String get downloads_filler_subtitle =>
      'Inclure les épisodes filler dans les téléchargements automatiques';

  @override
  String get downloads_anticipatory => 'Téléchargement anticipé';

  @override
  String get downloads_anticipatory_watch_subtitle =>
      'Pré-télécharge pendant le visionnage si les 2 éps suivants sont disponibles';

  @override
  String get downloads_external_section => 'Téléchargeur externe';

  @override
  String get downloads_always_external =>
      'Toujours utiliser un téléchargeur externe';

  @override
  String get downloads_always_external_subtitle =>
      'Délègue chaque téléchargement à l’app externe choisie ci-dessous';

  @override
  String get downloads_no_app => 'Aucune app sélectionnée';

  @override
  String get downloads_no_app_subtitle =>
      'L’application demandera à chaque téléchargement.';

  @override
  String get downloads_preferred_app => 'App de téléchargement préférée';

  @override
  String get downloads_none_app => 'Aucune';

  @override
  String downloads_test_launch(Object name) {
    return 'Tester (lance $name)';
  }

  @override
  String downloads_launched(Object name) {
    return '$name lancé via intent';
  }

  @override
  String downloads_launch_failed(Object name) {
    return 'Échec du lancement de $name (app installée ?)';
  }

  @override
  String get downloads_official_site => 'Site officiel';

  @override
  String get downloads_ext_adm_desc =>
      'Gestionnaire de téléchargement multi-thread pour Android.';

  @override
  String get downloads_ext_1dm_desc =>
      'Téléchargeur rapide avec support HLS et DASH pour Android.';

  @override
  String get downloads_ext_fdm_desc =>
      'Téléchargeur multiplateforme gratuit et open-source.';

  @override
  String get downloads_ext_idm_desc =>
      'Téléchargeur haute vitesse avec reprise (Windows).';

  @override
  String get downloads_ext_jdownloader_desc =>
      'Téléchargeur open-source multiplateforme très populaire.';

  @override
  String get downloads_ext_motrix_desc =>
      'Téléchargeur Aria2 open-source avec interface moderne.';

  @override
  String get downloads_mode_internal => 'Interne';

  @override
  String get downloads_mode_external => 'Externe';

  @override
  String get downloads_mode_internal_desc =>
      'Téléchargeur HLS intégré à l’application. Idéal pour la majorité des streams.';

  @override
  String get downloads_mode_aria2_desc =>
      'Moteur aria2c haute performance. Connexions multiples et reprise des téléchargements.';

  @override
  String get downloads_mode_external_desc =>
      'Délègue à une app externe (ADM, 1DM, FDM, IDM…). Le téléchargement quitte l’application.';

  @override
  String get downloads_mode_zeus_desc =>
      'Extracteur Python (ZeusDL) pour les pages web : TikTok, Facebook, Instagram… sans filigrane.';

  @override
  String get downloads_manga_engine_note =>
      'Le Manga utilise toujours le téléchargeur interne : les pages d’un chapitre sont récupérées en parallèle automatiquement.';

  @override
  String get downloads_archive_section => 'Format d’archive';

  @override
  String get downloads_compression_section => 'Compression';

  @override
  String get downloads_compression_disabled =>
      'Choisissez un format d’archive pour activer la compression.';

  @override
  String get downloads_compression_none =>
      'Aucune recompression : les pages originales sont conservées, seul le rangement ZIP est appliqué (le plus rapide).';

  @override
  String downloads_compression_level(Object level) {
    return 'Niveau $level/9 · les pages sont ré-encodées en JPEG plus léger puis rangées dans l’archive : fichier plus petit, un peu de qualité en moins.';
  }

  @override
  String get downloads_less_compressed => 'Moins compressé';

  @override
  String get downloads_more_compressed => 'Plus compressé';

  @override
  String get downloads_compression_fast => 'Rapide';

  @override
  String get downloads_compression_light => 'Léger';

  @override
  String get downloads_compression_light_plus => 'Léger +';

  @override
  String get downloads_compression_standard => 'Standard';

  @override
  String get downloads_compression_standard_plus => 'Standard +';

  @override
  String get downloads_compression_strong => 'Fort';

  @override
  String get downloads_compression_strong_plus => 'Fort +';

  @override
  String get downloads_compression_intense => 'Intense';

  @override
  String get downloads_compression_intense_plus => 'Intense +';

  @override
  String get downloads_compression_maximum => 'Maximum';

  @override
  String get downloads_archive_cbz_title => 'Comic Book ZIP';

  @override
  String get downloads_archive_cbz_subtitle =>
      'Le plus compatible · images ZIP';

  @override
  String get downloads_archive_cbr_title => 'Comic Book RAR';

  @override
  String get downloads_archive_cbr_subtitle =>
      'Conteneur CBR · lisible partout';

  @override
  String get downloads_archive_cb7_title => 'Comic Book 7-Zip';

  @override
  String get downloads_archive_cb7_subtitle => 'Conteneur CB7 · très compressé';

  @override
  String get downloads_archive_zip_title => 'ZIP standard';

  @override
  String get downloads_archive_zip_subtitle => 'Archive ZIP brute';

  @override
  String get downloads_archive_folder_title => 'Dossier d’images';

  @override
  String get downloads_archive_folder_subtitle =>
      'Aucune archive · accès direct';

  @override
  String get downloads_manga_new_chapters =>
      'Télécharger les nouveaux chapitres';

  @override
  String get downloads_manga_new_chapters_subtitle =>
      'Télécharge automatiquement les nouveaux chapitres disponibles';

  @override
  String get downloads_anticipatory_read => 'Téléchargement anticipé (lecture)';

  @override
  String get downloads_anticipatory_read_subtitle =>
      'Pré-télécharge si le chapitre actuel et le suivant sont déjà présents';

  @override
  String get downloads_delete_after_read => 'Supprimer après lecture';

  @override
  String get downloads_delete_after_read_subtitle =>
      'Supprime le chapitre dès qu’il est marqué comme lu';

  @override
  String get downloads_delete_marked => 'Supprimer même les chapitres marqués';

  @override
  String get downloads_delete_marked_subtitle =>
      'La suppression automatique s’applique aussi aux chapitres avec marque-page';

  @override
  String get downloads_novel_note =>
      'Le Roman utilise le téléchargeur interne via l’extension source. Les chapitres sont sauvegardés en HTML et regroupés par titre.';

  @override
  String get downloads_music_note =>
      'La Musique utilise le téléchargeur interne via l’extension source.';

  @override
  String get downloads_game_note =>
      'Le Jeu utilise le téléchargeur interne via l’extension source.';

  @override
  String get downloads_connections_simultaneous => 'Connexions simultanées';

  @override
  String get downloads_connections_per_chapter =>
      'Connexions parallèles par chapitre';

  @override
  String get downloads_connections_per_download =>
      'Connexions parallèles par téléchargement';

  @override
  String get downloads_chapters_queue => 'Chapitres simultanés (file)';

  @override
  String get downloads_chapters_queue_subtitle =>
      'Nombre de chapitres téléchargés en même temps';

  @override
  String get downloads_items_queue => 'Téléchargements simultanés (file)';

  @override
  String get downloads_items_queue_subtitle =>
      'Nombre d’éléments téléchargés en même temps';

  @override
  String get downloads_cards_buttons_section =>
      'Boutons des cartes de téléchargement';

  @override
  String get downloads_cards_buttons_subtitle =>
      'Choisissez les boutons affichés sur chaque carte de téléchargement.';

  @override
  String get downloads_card_preview => 'Aperçu de la carte';

  @override
  String get downloads_swipe_subtitle =>
      'Action déclenchée en balayant une carte à gauche ou à droite.';

  @override
  String get downloads_swipe_left => 'Balayer à gauche';

  @override
  String get downloads_swipe_right => 'Balayer à droite';

  @override
  String get downloads_no_buttons =>
      'Aucun bouton affiché — balayez pour agir.';

  @override
  String get downloads_storage_format => 'Format de stockage';

  @override
  String get downloads_archive_folder_desc =>
      'Pages vérifiées, conservées dans un dossier.';

  @override
  String get downloads_archive_cbz_desc =>
      'Archive créée après validation de toutes les pages.';

  @override
  String get downloads_archive_zip_desc =>
      'Archive ZIP créée après validation des pages.';

  @override
  String get downloads_archive_unsupported =>
      'Format non pris en charge : un CBZ sera produit.';

  @override
  String get downloads_archive_label_folder => 'Dossier (images)';

  @override
  String get downloads_swipe_pause_resume => 'Pause / Reprendre';

  @override
  String get downloads_swipe_cancel => 'Annuler';

  @override
  String get downloads_swipe_delete => 'Supprimer';

  @override
  String get downloads_swipe_retry => 'Réessayer';

  @override
  String get downloads_swipe_disabled => 'Désactivé';

  @override
  String get downloads_open_folder => 'Ouvrir dossier';

  @override
  String get downloads_swipe_section => 'Actions de balayage';

  @override
  String get queue_title => 'Téléchargements';

  @override
  String get queue_load_error =>
      'Impossible de charger la file de téléchargement.';

  @override
  String queue_unfinished(Object count) {
    return 'Non terminés ($count)';
  }

  @override
  String get queue_manage => 'Gérer';

  @override
  String get queue_empty_watch => 'Aucun téléchargement Watch';

  @override
  String get queue_empty_manga => 'Aucun téléchargement Manga';

  @override
  String get queue_empty_novel => 'Aucun téléchargement Novel';

  @override
  String get queue_empty_music => 'Aucun téléchargement Musique';

  @override
  String get queue_empty_game => 'Aucun téléchargement Jeu';

  @override
  String get queue_download_canceled => 'Téléchargement annulé.';

  @override
  String get queue_chapter_not_found => 'Chapitre introuvable.';

  @override
  String get queue_manage_downloads => 'Gérer les téléchargements';

  @override
  String queue_settings_for(Object name) {
    return 'Paramètres $name';
  }

  @override
  String get queue_act_on_all => 'Agir sur toute la file d’attente';

  @override
  String get queue_stop => 'Arrêter';

  @override
  String get queue_simultaneous => 'Simultanés';

  @override
  String get queue_simultaneous_help =>
      'Nombre de téléchargements parallèles par type et par source';

  @override
  String get queue_density_help =>
      'Densité d’affichage des éléments de la file';

  @override
  String get queue_background => 'Arrière-plan';

  @override
  String get queue_continue_closed => 'Continuer même app fermée';

  @override
  String get queue_background_enabled =>
      'Téléchargement en arrière-plan activé';

  @override
  String get queue_clear_completed => 'Effacer les terminés';

  @override
  String get queue_clear_completed_subtitle =>
      'Retirer de la file les éléments finis';

  @override
  String get queue_completed_removed => 'Terminés supprimés de la file';

  @override
  String queue_simultaneous_for(Object name) {
    return 'Téléchargements parallèles pour $name';
  }

  @override
  String get queue_connections => 'Connexions';

  @override
  String get queue_connections_help =>
      'Connexions parallèles par unité téléchargée';

  @override
  String get queue_segments_per_episode => 'Segments HLS par épisode';

  @override
  String get queue_connections_per_chapter => 'Connexions par chapitre';

  @override
  String queue_params_for(Object name) {
    return 'Paramètres $name';
  }

  @override
  String get queue_delete_series => 'Supprimer la série';

  @override
  String get queue_resume_series => 'Reprendre la série';

  @override
  String get queue_pause_series => 'Pause série';

  @override
  String get queue_pause_series_full => 'Mettre la série en pause';

  @override
  String get queue_hide => 'Masquer';

  @override
  String get queue_challenge_resolved =>
      'Challenge résolu — reprise du téléchargement';

  @override
  String get queue_priority_high => 'Priorité haute activée';

  @override
  String get queue_priority_normal => 'Priorité normale';

  @override
  String get queue_status_completed => 'Terminé';

  @override
  String get queue_status_failed => 'Échec';

  @override
  String get queue_status_canceled => 'Annulé';

  @override
  String get queue_unit_chapter => 'Chapitre';

  @override
  String get queue_unit_episodes => 'épisodes';

  @override
  String get queue_unit_chapters => 'chapitres';

  @override
  String get queue_download_finished => 'Téléchargement terminé';

  @override
  String queue_received(Object size) {
    return '$size reçus';
  }

  @override
  String get queue_transfer => 'Téléchargement';

  @override
  String queue_rate_limited(Object remaining) {
    return 'Limité par la source · reprise dans $remaining';
  }

  @override
  String get queue_quick_actions => 'Actions rapides';

  @override
  String get queue_start => 'Lancer';

  @override
  String get queue_retry => 'Réessayer';

  @override
  String get queue_layout => 'Disposition';

  @override
  String get queue_status_muxing => 'Assemblage';

  @override
  String get queue_status_compressing => 'Compression';

  @override
  String get queue_status_paused => 'En pause';

  @override
  String get queue_status_rate_limited => 'Limité par la source';

  @override
  String get queue_status_waiting => 'En attente';

  @override
  String queue_cloudflare_challenge(Object source) {
    return 'Challenge Cloudflare — $source';
  }

  @override
  String get queue_resume => 'Reprendre';

  @override
  String get queue_pause => 'Pause';

  @override
  String get appearance_ui_title => 'Interface & Effets';

  @override
  String get appearance_ui_section_ui => 'UI & DÉCOUVERTE';

  @override
  String get appearance_ui_carousel_style => 'Style Carousel';

  @override
  String get appearance_ui_carousel_synopsis => 'Synopsis dans le Carousel';

  @override
  String get appearance_ui_carousel_synopsis_subtitle =>
      'Afficher la description sous la bannière';

  @override
  String get appearance_ui_glow => 'Effets de Lueur';

  @override
  String get appearance_ui_glow_subtitle =>
      'Ombres lumineuses sur les couvertures';

  @override
  String get appearance_ui_animated_bg => 'Fond animé (détail)';

  @override
  String get appearance_ui_animated_bg_subtitle =>
      'Effet Ken Burns sur les bannières de la fiche';

  @override
  String get appearance_ui_petals => 'Fleurs qui tombent';

  @override
  String get appearance_ui_petals_subtitle =>
      'Animation florale discrète sur les écrans';

  @override
  String get appearance_ui_section_blur => 'FLOU & VERRE';

  @override
  String get appearance_ui_frosted_header => 'En-tête givré';

  @override
  String get appearance_ui_frosted_header_subtitle =>
      'Flou de l’en-tête pendant le défilement';

  @override
  String get appearance_ui_frosted_sheets => 'Feuilles givrées';

  @override
  String get appearance_ui_frosted_sheets_subtitle =>
      'Flou du fond derrière les bottom sheets';

  @override
  String get appearance_ui_blur_intensity => 'Intensité du flou';

  @override
  String get appearance_ui_section_transitions => 'TRANSITIONS & ANIMATIONS';

  @override
  String get appearance_ui_transition_style => 'Style de transition';

  @override
  String get appearance_ui_carousel_classic => 'Classique';

  @override
  String get appearance_ui_carousel_cinematic => 'Cinématique';

  @override
  String get appearance_ui_carousel_compact => 'Compact';

  @override
  String get appearance_ui_transition_fade => 'Fondu';

  @override
  String get appearance_ui_transition_slide => 'Glissement';

  @override
  String get appearance_ui_transition_scale => 'Échelle';

  @override
  String get appearance_ui_transition_none => 'Aucun';

  @override
  String get appearance_display_title => 'Affichage';

  @override
  String get appearance_display_system_default => 'Système (par défaut)';

  @override
  String get appearance_display_date_format => 'Format de date';

  @override
  String get appearance_display_relative_times => 'Durées relatives';

  @override
  String get appearance_display_render_images =>
      'Rendre les images dans les descriptions de mangas';

  @override
  String get appearance_font_picker => 'Police';

  @override
  String get appearance_font_search => 'Rechercher une police…';

  @override
  String get app_language_title => 'Langue de l’application';

  @override
  String get nav_home => 'Accueil';

  @override
  String get general_section_network => 'Réseau';

  @override
  String get general_disabled => 'Désactivé';

  @override
  String get general_close => 'Fermer';

  @override
  String get general_section_recommendations => 'Recommandations';

  @override
  String get general_recommendations_subtitle =>
      'Algorithme, similarité et poids de pertinence';

  @override
  String get general_section_activity => 'Activité';

  @override
  String get general_system_default => 'Système par défaut';

  @override
  String get general_doh_subtitle =>
      'Chiffre vos requêtes DNS pour empêcher votre opérateur ou réseau de voir les sites que vous visitez.';

  @override
  String get general_user_agent_hint =>
      'Ouvre le site, copie ton User Agent, puis colle-le ci-dessus.';

  @override
  String get player_gestures_subtitle => 'Chercher, double tap, contrôles';

  @override
  String get player_subtitles_subtitle =>
      'Langues préférées, liste blanche, liste noire';

  @override
  String get player_script_editor_subtitle =>
      'Modifier et créer de nouveaux scripts et options de script';

  @override
  String get player_torrent_subtitle => 'TorrServer options';

  @override
  String get player_user_files_subtitle =>
      'Scripts, shaders et polices personnalisés';

  @override
  String get player_script_editor_title => 'Éditeur de scripts';

  @override
  String get player_gestures_title => 'Gestes';

  @override
  String get player_double_tap_seek => 'Chercher par double-clic';

  @override
  String get player_double_tap_seek_subtitle =>
      'Avance ou recule dans la vidéo en double-cliquant sur les côtés';

  @override
  String get player_double_tap_duration => 'Durée du double-clic';

  @override
  String player_seconds(Object count) {
    return '$count secondes';
  }

  @override
  String get player_swipe_gestures => 'Gestes de balayage';

  @override
  String get player_swipe_gestures_subtitle =>
      'Balayage horizontal pour chercher, vertical pour le volume et la luminosité';

  @override
  String get player_gesture_overlay => 'Superposition des gestes';

  @override
  String get player_gesture_overlay_subtitle =>
      'Affiche un aperçu pendant un geste';

  @override
  String get player_center_double_tap =>
      'Double-clic au centre pour lecture/pause';

  @override
  String get player_subtitles_title => 'Sous-titres';

  @override
  String get player_preferred_languages => 'Langues préférées';

  @override
  String get player_whitelist => 'Liste blanche';

  @override
  String get player_whitelist_hint => 'Filtres à conserver';

  @override
  String get player_blacklist => 'Liste noire';

  @override
  String get player_blacklist_hint => 'Filtres à masquer';

  @override
  String get player_subtitle_text_size => 'Taille du texte';

  @override
  String get player_custom_buttons => 'Boutons personnalisés';

  @override
  String get player_custom_buttons_subtitle =>
      'Créer et modifier des boutons exécutant du code lua';

  @override
  String get player_load_user_files => 'Charger les fichiers utilisateur';

  @override
  String get player_load_user_files_subtitle =>
      'Exécute les scripts mpv placés dans le dossier utilisateur';

  @override
  String get player_scripts_folder => 'Dossier des scripts';

  @override
  String get player_not_defined => 'Non défini';

  @override
  String get player_not_configured => 'Non configuré';

  @override
  String get player_resume_last_position => 'Reprendre à la dernière position';

  @override
  String get player_resume_last_position_subtitle =>
      'Reprend la lecture là où elle s’est arrêtée';

  @override
  String get player_ask_next_episode => 'Demander l’épisode suivant';

  @override
  String get player_ask_next_episode_subtitle =>
      'Affiche une invite à la fin d’un épisode';

  @override
  String get player_lock_landscape =>
      'Verrouille l’orientation en paysage pendant la lecture';

  @override
  String get player_decoder_mode => 'Mode de décodage';

  @override
  String get player_debanding => 'Désentrelacement';

  @override
  String get player_debanding_subtitle => 'Améliore les vidéos entrelacées';

  @override
  String get player_torrent_prebuffer =>
      'Démarre la lecture dès que suffisamment de morceaux sont disponibles';

  @override
  String get player_keep_audio_channels => 'Conserver les canaux audio';

  @override
  String get player_keep_audio_channels_subtitle =>
      'Ne pas réduire le mixage au stéréo';

  @override
  String get player_load_user_assets =>
      'Charger les scripts, shaders et polices du dossier utilisateur';

  @override
  String get player_orientation_landscape => 'Orientation paysage';

  @override
  String get player_decoder_auto => 'Automatique';

  @override
  String get player_decoder_hw => 'Décodage matériel';

  @override
  String get player_decoder_sw => 'Décodage logiciel';

  @override
  String get settings_search_in_settings => 'Rechercher dans les paramètres…';

  @override
  String get settings_search_tooltip => 'Rechercher';

  @override
  String get settings_close_search => 'Fermer la recherche';

  @override
  String get settings_extensions_display => 'Affichage des extensions';

  @override
  String get settings_layout_list => 'Liste';

  @override
  String get settings_layout_grid => 'Grille';

  @override
  String get settings_layout_extended => 'Étendu';

  @override
  String get settings_remote_server => 'Serveur distant';

  @override
  String get settings_remote_server_subtitle =>
      'Connecter votre appareil pour synchroniser la bibliothèque';

  @override
  String get media_filters_title => 'Filtres';

  @override
  String media_filters_active(Object count) {
    return 'Filtres · $count actif(s)';
  }

  @override
  String get media_clear_filters => 'Retirer les filtres';

  @override
  String get media_apply => 'Appliquer';

  @override
  String get media_done => 'Terminé';

  @override
  String get media_display_mode => 'Mode d\'affichage';

  @override
  String get media_items_per_row => 'Éléments par ligne';

  @override
  String get media_columns_count => 'Nombre de colonnes';

  @override
  String media_columns_n(Object count) {
    return '$count colonnes';
  }

  @override
  String get media_columns_one => '1 colonne';

  @override
  String get media_automatic => 'Automatique';

  @override
  String get media_years => 'Années';

  @override
  String get media_all_years => 'Toutes les années';

  @override
  String get media_genres => 'Genres';

  @override
  String get media_rating => 'Note';

  @override
  String get media_sort => 'Ordre';

  @override
  String get media_search_option => 'Rechercher une option…';

  @override
  String get media_search_page => 'Rechercher dans cette page…';

  @override
  String get media_all => 'Tous';

  @override
  String get media_all_durations => 'Toutes les durées';

  @override
  String get media_all_languages => 'Toutes les langues';

  @override
  String get media_all_qualities => 'Qualité (toutes)';

  @override
  String get media_language => 'Langue';

  @override
  String get media_upper => 'Supérieure';

  @override
  String get media_lower => 'Inférieure';

  @override
  String get media_deselect_all => 'Tout décocher';

  @override
  String get media_download_all => 'Tout télécharger';

  @override
  String media_download_count(Object count, Object unit) {
    return '$count $unit';
  }

  @override
  String media_download_selection(Object count) {
    return 'Télécharger la sélection ($count)';
  }

  @override
  String get media_custom_download => 'Téléchargement personnalisé';

  @override
  String get media_item_count => 'Nombre d\'éléments';

  @override
  String get media_enter_positive => 'Entre un nombre supérieur à zéro.';

  @override
  String get media_nothing_downloadable => 'Aucun élément téléchargeable.';

  @override
  String get media_no_selection => 'Aucune vidéo sélectionnée.';

  @override
  String media_episodes_count(Object count) {
    return '$count épisodes';
  }

  @override
  String get media_episode => 'Épisode';

  @override
  String media_episode_n(Object number) {
    return 'Épisode $number';
  }

  @override
  String media_ep_short(Object number) {
    return 'Ép. $number';
  }

  @override
  String get media_season => 'Saison';

  @override
  String get media_series => 'Série';

  @override
  String get media_tv_movie => 'Téléfilm';

  @override
  String get media_reality => 'Téléréalité';

  @override
  String get media_top_rated => 'Mieux notés';

  @override
  String get media_new_releases => 'Nouveautés';

  @override
  String get media_most_popular => 'Les plus populaires';

  @override
  String get media_top_10_week => 'Top 10 cette semaine';

  @override
  String get media_discover => 'À découvrir';

  @override
  String get media_watch_this_week => 'À voir cette semaine';

  @override
  String get media_watch_tonight => 'À voir ce soir';

  @override
  String get media_categories => 'Catégories';

  @override
  String get media_no_result => 'Aucun résultat';

  @override
  String get media_no_result_filters => 'Aucun résultat pour ces filtres';

  @override
  String get media_load_failed =>
      'Impossible de charger \$title pour le moment.';

  @override
  String get media_no_summary => 'Aucun résumé disponible.';

  @override
  String get media_no_synopsis => 'Aucun synopsis disponible.';

  @override
  String get media_no_similar => 'Aucun titre similaire disponible.';

  @override
  String get media_no_wallpaper => 'Aucun wallpaper disponible.';

  @override
  String get media_no_episode => 'Aucun épisode disponible.';

  @override
  String get media_no_comments => 'Aucun commentaire pour le moment.';

  @override
  String get media_comments_load_failed =>
      'Impossible de charger les commentaires.';

  @override
  String get media_episodes_load_failed =>
      'Impossible de charger les épisodes.';

  @override
  String get media_people_load_failed =>
      'Impossible de charger la distribution.';

  @override
  String get media_details => 'Détails';

  @override
  String get media_details_unavailable => 'Détails indisponibles.';

  @override
  String get media_duration => 'Durée';

  @override
  String get media_episode_duration => 'Durée épisode';

  @override
  String get media_release_date => 'Date de sortie';

  @override
  String get media_first_air_date => 'Première diffusion';

  @override
  String get media_last_episode => 'Dernier épisode';

  @override
  String get media_original_language => 'Langue originale';

  @override
  String get media_spoken_languages => 'Langues parlées';

  @override
  String get media_networks => 'Réseaux';

  @override
  String get media_created_by => 'Créé par';

  @override
  String get media_where_to_watch => 'Où regarder';

  @override
  String get media_popularity => 'Popularité';

  @override
  String get media_add_to_list => 'Ajouter à ma liste';

  @override
  String get media_watch_series => 'Voir la série';

  @override
  String get media_watch_episodes => 'Voir les épisodes';

  @override
  String get media_watch_season => 'Voir la saison';

  @override
  String get media_view_all_languages => 'Voir toutes les langues';

  @override
  String get media_retry => 'Réessayer';

  @override
  String get media_loading_failed_retry => 'Chargement échoué · Réessayer';

  @override
  String get media_prev_chapter => 'Chapitre précédent';

  @override
  String get media_next_chapter => 'Chapitre suivant';

  @override
  String get media_next_episode => 'Prochain épisode';

  @override
  String get media_new_chapter => 'Nouveau chapitre';

  @override
  String get media_next_chapter_soon => 'Prochain chapitre';

  @override
  String get media_latest_releases => 'Dernières sorties';

  @override
  String get media_release_calendar => 'Calendrier des sorties';

  @override
  String get media_recent_results => 'Résultats récents';

  @override
  String get media_resume_reading => 'Reprendre la lecture';

  @override
  String get media_quick_access => 'Accès rapide';

  @override
  String get media_reader_settings => 'Réglages du reader';

  @override
  String get media_brightness => 'Luminosité';

  @override
  String get media_volumes_preview => 'Aperçu des volumes';

  @override
  String get media_upcoming_volumes => 'Volumes à venir';

  @override
  String get media_other_works => 'Autres œuvres de l’univers';

  @override
  String get media_editions_by_language => 'Éditions par langue';

  @override
  String get media_universe_by_country => 'Univers par pays / langue';

  @override
  String get media_trailers => 'Trailers et vidéos';

  @override
  String get media_video => 'Vidéo';

  @override
  String get media_soon => 'Bientôt';

  @override
  String get media_tv => 'Téléfilm';

  @override
  String get media_announced => 'Prévue';

  @override
  String get media_cancelled => 'Annulée';

  @override
  String get media_completed => 'Terminée';

  @override
  String get media_dropped => 'Abandonné';

  @override
  String get media_status_ongoing => 'En cours';

  @override
  String get media_available_channels => 'Chaînes disponibles';

  @override
  String get media_open_channel_failed => 'Impossible d’ouvrir la chaîne';

  @override
  String get media_world_channels =>
      'Accédez aux pages officielles des chaînes depuis Watchtower.';

  @override
  String get media_world_content => 'Explorez des contenus du monde entier.';

  @override
  String get media_european_news => 'Actualités européennes';

  @override
  String get media_international_news => 'Actualités internationales';

  @override
  String get media_no_network => 'Aucune connexion réseau';

  @override
  String get media_connect_internet =>
      'Connectez-vous à Internet pour charger \$title.';

  @override
  String get media_check_connection =>
      'Vérifiez votre Wi-Fi ou vos données mobiles.';

  @override
  String get media_catalog_load_failed =>
      'Impossible de charger le catalogue. Réessayez plus tard.';

  @override
  String get media_hub_unavailable => '\$title est temporairement indisponible';

  @override
  String get media_refine_with_tags => 'Affinez vos recherches avec les tags.';

  @override
  String get media_find_favourite_genres => 'Retrouve tes genres préférés.';

  @override
  String get media_personalise_reading =>
      'Personnalise ton expérience de lecture.';

  @override
  String get media_resume_where_left => 'Reprends là où tu t’es arrêté.';

  @override
  String get media_official_manga =>
      'Manga officiel disponible sur les plateformes légales.';

  @override
  String get media_no_badge => 'Aucun badge publié par cette source.';

  @override
  String get media_remind_me => 'Me le rappeler';

  @override
  String get media_computing_size => 'Calcul du poids…';

  @override
  String get media_fetching_formats => 'Récupération des formats…';

  @override
  String get media_background => 'Arrière-plan';

  @override
  String get media_collapse => 'Réduire';

  @override
  String get media_expand => 'Développer';

  @override
  String media_videos_processed(Object done, Object total) {
    return '$done/$total vidéos traitées';
  }

  @override
  String media_videos_selected(Object size, Object total) {
    return '$total vidéos · $size';
  }

  @override
  String get media_selection_mode => 'Sélection multiple';

  @override
  String get media_finish_selection => 'Terminer la sélection';

  @override
  String get media_quality_all => 'Qualité (toutes)';

  @override
  String get media_language_all => 'Langue (toutes)';

  @override
  String get media_in_5_min => 'Dans 5 min';

  @override
  String get media_quick_summary => 'Résumé rapide';

  @override
  String get media_summary => 'Résumé';

  @override
  String get media_creator => 'Réalisateur :';

  @override
  String get media_read_direction => 'Sens de lecture des planches.';

  @override
  String get media_official_badge => 'SÉRIE';

  @override
  String get media_recent => 'Récents';

  @override
  String get media_bulk_download => 'Télécharger';

  @override
  String media_show_more(Object count) {
    return 'Afficher plus ($count restantes)';
  }

  @override
  String get media_comment_video => 'Vidéo du commentaire';

  @override
  String media_replies(Object count) {
    return '$count réponse';
  }

  @override
  String media_videos_count(Object count) {
    return '$count vidéos';
  }

  @override
  String get media_unit_video => 'vidéo';

  @override
  String get media_unit_videos => 'vidéos';

  @override
  String get media_unit_manga => 'manga';

  @override
  String get media_unit_mangas => 'mangas';

  @override
  String get media_unit_novel => 'roman';

  @override
  String get media_unit_novels => 'romans';

  @override
  String get media_unit_chapter => 'chapitre';

  @override
  String get media_unit_chapters => 'chapitres';

  @override
  String get media_unit_episode => 'épisode';

  @override
  String get media_unit_episodes => 'épisodes';

  @override
  String get media_unit_track => 'piste';

  @override
  String get media_unit_tracks => 'pistes';

  @override
  String get media_unit_music => 'album';

  @override
  String get media_unit_musics => 'albums';

  @override
  String get media_unit_game => 'jeu';

  @override
  String get media_unit_games => 'jeux';

  @override
  String media_download_n_items(Object count, Object unit) {
    return 'Télécharger $count $unit';
  }

  @override
  String media_n_items_size(Object count, Object size, Object unit) {
    return '$count $unit · $size';
  }

  @override
  String get media_bulk_sheet_title => 'Rafale';

  @override
  String media_n_items_ratio(Object selected, Object total, Object unit) {
    return '$selected/$total $unit';
  }

  @override
  String media_download_unit_header(Object unit) {
    return 'Télécharger des $unit';
  }

  @override
  String media_elements_count(Object count) {
    return '$count éléments';
  }

  @override
  String media_element_n(Object number) {
    return 'Élément $number';
  }

  @override
  String get media_queue_added => 'Téléchargements ajoutés à la file : ';

  @override
  String media_queue_cancelled(Object queued) {
    return 'Annulé · $queued ajouté(s), ';
  }

  @override
  String media_queue_failed(Object failed, Object remaining) {
    return '$failed échec(s), $remaining restant(s).';
  }

  @override
  String get media_series_suffix => 'séries';

  @override
  String get media_february => 'février';

  @override
  String get media_august => 'août';

  @override
  String get media_december => 'décembre';

  @override
  String get media_comedy => 'Comédie';

  @override
  String get media_already_downloaded_hidden => 'déjà téléchargé(s) masqué(s)';

  @override
  String get media_first_card => 'première carte';

  @override
  String get media_censored_hint =>
      'Indique si la vidéo est censurée, non censurée ou fuie.';

  @override
  String get media_audio_language_hint => 'Langue de la vidéo';

  @override
  String get media_country_flag_hint =>
      'Drapeau du pays associé à la langue publiée.';

  @override
  String get media_subtitle_flag_hint =>
      'Drapeau de la langue des sous-titres disponibles.';

  @override
  String get media_dub_flag_hint =>
      'Drapeau de la langue du doublage disponible.';

  @override
  String get media_platforms => 'Voir les plateformes';

  @override
  String get media_stats => 'Voir les statistiques';

  @override
  String get media_teams => 'Voir toutes les équipes';

  @override
  String get media_collection => 'Voir la collection';

  @override
  String get media_list => 'Voir la liste';

  @override
  String get media_more_like => 'Top 20 séries comme Superman…';

  @override
  String get media_all_chapters => 'Tous les chapitres';

  @override
  String media_episode_count(Object count) {
    return '$count épisodes';
  }

  @override
  String get media_episodes => 'Épisodes';

  @override
  String get media_grid_comfortable => 'Grille espacée';

  @override
  String get media_grid_compact => 'Grille compacte';

  @override
  String get media_grid_cover_only => 'Grille avec seulement la couverture';

  @override
  String get media_download_nb => 'Télécharger nb';

  @override
  String get media_badge_language => 'Langue de la vidéo';

  @override
  String get media_download_failed => 'Échec du téléchargement';

  @override
  String get media_classic => 'Classique';

  @override
  String get media_type => 'Type';

  @override
  String get media_text_filter_hint => 'Saisir…';

  @override
  String get media_love_shows => 'Shows d\'amour';

  @override
  String get media_talk_shows => 'Talk-shows';

  @override
  String get media_extension_only =>
      'Téléchargement disponible uniquement pour les catalogues d’extension.';

  @override
  String get media_status_paused => 'En pause';

  @override
  String media_queue_queued(Object count) {
    return '$count téléchargement(s) mis en file, ';
  }

  @override
  String media_queue_failed_short(Object count) {
    return '$count échec(s)';
  }

  @override
  String get media_anime => 'Anime';

  @override
  String get media_manga => 'Manga';

  @override
  String get media_movie => 'Film';

  @override
  String get media_animation => 'Animation';

  @override
  String get media_documentary => 'Documentaire';

  @override
  String get media_popular => 'Populaire';

  @override
  String get media_trending => 'Tendance';

  @override
  String get media_favorites => 'Favoris';

  @override
  String get media_a_z => 'A — Z';

  @override
  String get media_options => 'Options';

  @override
  String get media_selection => 'Sélection';

  @override
  String get media_remove_from_list => 'Retirer de ma liste';

  @override
  String get media_similar => 'Similaires';

  @override
  String get media_media => 'Média';

  @override
  String get media_read_more => 'Lire plus';

  @override
  String get media_see_all => 'Tout';

  @override
  String media_wallpapers_count(Object count) {
    return 'Wallpapers ($count)';
  }

  @override
  String get media_no_trailer => 'Aucune bande-annonce disponible.';

  @override
  String get media_information => 'Informations';

  @override
  String get media_title => 'Titre';

  @override
  String get media_original_title => 'Titre original';

  @override
  String get media_format => 'Format';

  @override
  String get media_status => 'Statut';

  @override
  String get media_seasons => 'Saisons';

  @override
  String get media_origin_countries => 'Pays d’origine';

  @override
  String get media_votes_tmdb => 'Votes TMDB';

  @override
  String get media_rating_tmdb => 'Note TMDB';

  @override
  String get media_budget => 'Budget';

  @override
  String get media_revenue => 'Recettes';

  @override
  String get media_in_production => 'En production';

  @override
  String get media_official_site => 'Site officiel';

  @override
  String get media_countries => 'Pays';

  @override
  String get media_production => 'Production';

  @override
  String get media_released => 'Sorti';

  @override
  String get media_status_ongoing2 => 'En cours';

  @override
  String get media_load_title_failed => 'Impossible de charger cette fiche';

  @override
  String get media_retry_when_online =>
      'Réessayez lorsque la connexion sera disponible.';

  @override
  String get media_cast_load_failed => 'Impossible de charger la distribution.';

  @override
  String get media_load_page_failed => 'Impossible de charger cette fiche.';

  @override
  String get media_series_lower => 'séries';

  @override
  String get media_no_video_filter => 'Aucune vidéo ne correspond au filtre.';

  @override
  String get media_load_failed_retry => 'Chargement échoué · Réessayer';

  @override
  String get media_job => 'Métier';

  @override
  String get media_as => 'Rôle';

  @override
  String get media_born_on => 'Naissance';

  @override
  String get media_age => 'Âge';

  @override
  String get media_from => 'Origine';

  @override
  String get media_films => 'films';

  @override
  String media_videos_loaded(Object loaded, Object more, Object total) {
    return '$loaded / $total vidéos$more';
  }

  @override
  String get media_see_all_arrow => 'Tout >';

  @override
  String get media_weight_calculating => 'Calcul du poids…';

  @override
  String media_weight_known(Object size) {
    return 'Calcul en cours · $size connus';
  }

  @override
  String get media_weight_unavailable => 'Poids indisponible';

  @override
  String media_weight_partial(Object size) {
    return '$size connus · poids partiel';
  }

  @override
  String media_weight_total(Object size) {
    return '$size au total';
  }

  @override
  String get media_no_video_selected => 'Aucune vidéo sélectionnée.';

  @override
  String media_download_n_videos(Object count) {
    return 'Télécharger $count vidéo(s)';
  }

  @override
  String get media_auto_best => 'Auto (meilleure)';

  @override
  String get media_if_missing => 'Si absente';

  @override
  String get media_higher => 'Supérieure';

  @override
  String get media_exact => 'Exacte';

  @override
  String get media_formats_loading => 'Récupération des formats…';

  @override
  String get media_format_unavailable => 'Format indisponible';

  @override
  String get media_all_fem => 'Toutes';

  @override
  String get media_uncheck_all => 'Tout décocher';

  @override
  String get media_check_all => 'Tout cocher';

  @override
  String media_episodes_ratio(Object selected, Object total) {
    return '$selected/$total épisodes';
  }

  @override
  String get media_one_video => '1 vidéo';

  @override
  String media_fetching_parallel(Object count) {
    return 'Récupération en parallèle · $count éléments';
  }

  @override
  String media_catalogue_loading(Object count) {
    return 'Chargement du catalogue · $count éléments';
  }

  @override
  String media_fetching(Object count) {
    return 'Récupération · $count éléments';
  }

  @override
  String media_n_videos_size(Object count, Object size) {
    return '$count vidéos · $size';
  }

  @override
  String media_comments_count(Object count) {
    return '$count commentaires';
  }

  @override
  String get media_best => 'Meilleures';

  @override
  String get media_no_comment => 'Aucun commentaire pour le moment.';

  @override
  String media_replies_count(Object count) {
    return '$count réponse(s)';
  }

  @override
  String media_replies_hidden(Object count) {
    return '$count réponse(s) masquée(s)';
  }

  @override
  String get media_chapter => 'Chapitre';

  @override
  String get media_see_list => 'Voir la liste';

  @override
  String get media_reading_direction => 'Sens de lecture des planches.';

  @override
  String get media_reader_settings_sub =>
      'Personnalise ton expérience de lecture.';

  @override
  String get media_previous_chapter => 'Chapitre précédent';

  @override
  String get media_next_chapter_alt => 'Chapitre suivant';

  @override
  String get media_reading_direction_label => 'Direction de lecture';

  @override
  String get media_see_episodes => 'Voir les épisodes';

  @override
  String get media_see_series => 'Voir la série';

  @override
  String get media_share => 'Partager';

  @override
  String get media_director_colon => 'Réalisateur : ';

  @override
  String get marketplace_official => 'Officiel';

  @override
  String get marketplace_third_party => 'Tiers';

  @override
  String get marketplace_sign_in => 'Se connecter';

  @override
  String marketplace_connect_title(Object name) {
    return 'Connexion — $name';
  }

  @override
  String get marketplace_plugin_kind_music => 'Plugin musical';

  @override
  String get marketplace_topic_metadata => 'Métadonnées';

  @override
  String get marketplace_topic_audio_source => 'Source audio';

  @override
  String get watch_home_layout_unavailable =>
      'Le layout de cette extension est indisponible.';

  @override
  String watch_home_layout_save_failed(Object error) {
    return 'Échec de l’enregistrement du layout : $error';
  }

  @override
  String get watch_home_layout_not_saved =>
      'Le layout n’a pas pu être enregistré.';

  @override
  String get watch_home_hold_section_first =>
      'Maintiens d’abord une section, puis choisis « Remplacer ».';

  @override
  String get watch_home_section_gone =>
      'Cette section n’existe plus dans le layout.';

  @override
  String get watch_home_episode_card_incompatible =>
      'Cette carte épisode n’est pas compatible avec cette sélection.';

  @override
  String get watch_home_episode_card_grid_only =>
      'Les cartes épisode personnalisées sont disponibles sur les sections en grille.';

  @override
  String get watch_home_chapter_card_incompatible =>
      'Cette carte de chapitre n’est pas compatible avec cette sélection.';

  @override
  String get watch_home_chapter_card_grid_only =>
      'Les cartes de chapitre personnalisées sont disponibles sur les sections en grille.';

  @override
  String get watch_home_manga_card_incompatible =>
      'Cette carte Manga n’est pas compatible avec cette sélection.';

  @override
  String get watch_home_manga_card_grid_only =>
      'Les cartes Manga personnalisées sont disponibles sur les sections en grille.';

  @override
  String watch_home_preview_refresh_failed(Object error) {
    return 'Layout enregistré, mais aperçu impossible à actualiser : $error';
  }

  @override
  String get watch_home_no_video_in_playlist =>
      'Aucune vidéo disponible dans cette playlist.';

  @override
  String watch_home_playlist_load_failed(Object error) {
    return 'Impossible de charger la playlist : $error';
  }

  @override
  String get watch_home_default_poster => 'Affiche standard';

  @override
  String get watch_home_default_card => 'Carte par défaut';

  @override
  String get watch_home_section_actions => 'Actions sur cette section';

  @override
  String get watch_home_move_up => 'Déplacer d’un niveau vers le haut';

  @override
  String get watch_home_move_down => 'Déplacer d’un niveau vers le bas';

  @override
  String get watch_home_replace_component => 'Remplacer le composant';

  @override
  String get watch_home_manga_card_style => 'Style des cartes manga';

  @override
  String get watch_home_episode_card_style => 'Style des cartes épisode';

  @override
  String get watch_home_chapter_card_style => 'Style des cartes de chapitre';

  @override
  String watch_home_current_value(Object value) {
    return 'Actuel : $value';
  }

  @override
  String get watch_home_delete_section => 'Supprimer la section';

  @override
  String get watch_home_delete_section_title => 'Supprimer cette section ?';

  @override
  String watch_home_delete_section_body(Object title) {
    return '« $title » sera retirée de cet accueil.';
  }

  @override
  String get watch_home_no_section =>
      'Aucune section. Utilise l’éditeur JSON pour en créer une.';

  @override
  String get watch_home_hold_to_edit => 'Maintenir pour modifier';

  @override
  String get watch_home_home => 'Accueil';

  @override
  String get watch_home_component_gallery => 'Galerie composants';

  @override
  String get watch_home_json_editor => 'Éditeur JSON';

  @override
  String get watch_home_close_edit_dock => 'Fermer le dock d\'édition';

  @override
  String get watch_home_open_edit_dock => 'Ouvrir le dock d\'édition';

  @override
  String get watch_home_choose_month => 'Choisir un mois';

  @override
  String get watch_home_source_unavailable =>
      'La source est momentanément indisponible.';

  @override
  String get watch_home_no_content => 'Aucun contenu';

  @override
  String get watch_home_extension => 'Extension';

  @override
  String watch_home_search_in_source(Object source) {
    return 'Rechercher dans $source';
  }

  @override
  String get watch_home_search_in_extension => 'Rechercher dans l’extension';

  @override
  String get watch_home_search_video_hint =>
      'Recherchez une vidéo dans cette extension';

  @override
  String get watch_home_search_failed => 'Recherche impossible';

  @override
  String get watch_home_reel_follow => 'Suivre';

  @override
  String get watch_home_reel_following => 'Abonné';

  @override
  String get watch_home_reel_like => 'J’aime';

  @override
  String get watch_home_reel_comments => 'Commentaires';

  @override
  String get watch_home_reel_share => 'Partager';

  @override
  String get watch_home_reel_no_comment => 'Aucun commentaire pour le moment.';

  @override
  String get watch_home_search => 'Rechercher';

  @override
  String get watch_home_collection => 'Collection';

  @override
  String get watch_home_no_episode_from_source =>
      'Aucun épisode numéroté avec une URL valide n’a été fourni par cette source.';

  @override
  String get watch_home_preview_search_unavailable =>
      'La recherche d’aperçu est momentanément indisponible.';

  @override
  String get watch_home_search_unavailable => 'Recherche indisponible';

  @override
  String get watch_home_search_source_unavailable =>
      'La source est momentanément indisponible. Réessaie dans quelques instants.';

  @override
  String watch_home_nothing_matches_query(Object query) {
    return 'Rien ne correspond à « $query ».';
  }

  @override
  String get watch_home_no_chapter_from_source =>
      'Aucun chapitre avec un titre et une URL valides n’a été fourni par cette source.';

  @override
  String source_err_access_denied_http(Object code) {
    return 'Accès refusé (HTTP $code)';
  }

  @override
  String source_err_not_found_http(Object code) {
    return 'Introuvable (HTTP $code)';
  }

  @override
  String source_err_rate_limited_http(Object code) {
    return 'Trop de requêtes (HTTP $code)';
  }

  @override
  String source_err_server_http(Object code) {
    return 'Erreur serveur (HTTP $code)';
  }

  @override
  String source_err_http(Object code) {
    return 'Erreur HTTP $code';
  }

  @override
  String get source_err_access_blocked => 'Accès bloqué';

  @override
  String source_err_access_blocked_http(Object code) {
    return 'Accès bloqué (HTTP $code)';
  }

  @override
  String get source_err_verification_required => 'Vérification requise';

  @override
  String source_err_verification_required_http(Object code) {
    return 'Vérification requise (HTTP $code)';
  }

  @override
  String get source_err_connection_dropped => 'Connexion coupée';

  @override
  String get source_err_check_network => 'Vérifie le réseau';

  @override
  String get source_err_access_denied => 'Accès refusé';

  @override
  String get source_err_no_content => 'Aucun contenu disponible';

  @override
  String get source_err_cloudflare_required =>
      'Vérification Cloudflare requise';

  @override
  String get source_err_api_blocked => 'Accès API bloqué';

  @override
  String get source_err_antibot_dropped =>
      'Blocage anti-bot — connexion coupée';

  @override
  String get source_err_connection_failed => 'Connexion impossible';

  @override
  String get source_err_source_unavailable => 'Source indisponible';

  @override
  String get source_err_empty_box => 'Boîte vide';

  @override
  String get source_err_cloudflare_needed =>
      'Vérification Cloudflare nécessaire';

  @override
  String get source_err_source_connection_failed =>
      'Échec de connexion à la source';

  @override
  String get source_err_finish_verification =>
      'Termine la vérification dans le panneau, puis réessaye.';

  @override
  String get source_err_nothing_returned =>
      'La source n’a renvoyé aucun élément. Réessaye, ou mets l’extension à jour.';

  @override
  String get source_err_pull_to_refresh => 'Tirer vers le bas pour actualiser';

  @override
  String get source_err_details => 'Détails de l’erreur';

  @override
  String get source_err_hide_details => 'Masquer les détails';

  @override
  String get source_err_copy_details => 'Copier le détail de l’erreur';

  @override
  String get source_err_copied => 'Erreur copiée';

  @override
  String get media_trending_week => 'Tendances de la semaine';

  @override
  String get media_airing_today => 'Diffusé aujourd’hui';

  @override
  String get media_on_the_air => 'En diffusion';

  @override
  String get media_now_playing => 'Au cinéma';

  @override
  String get media_upcoming => 'À venir';

  @override
  String get media_movies => 'Films';

  @override
  String get media_live_tv => 'TV en direct';

  @override
  String get media_library => 'Bibliothèque';

  @override
  String get media_tv_genres => 'Genres TV';

  @override
  String get media_streaming_services => 'Services de streaming';

  @override
  String get media_stories => 'Histoires';

  @override
  String get media_documentaries => 'Documentaires';

  @override
  String media_docu_prefix(Object name) {
    return 'Docu · $name';
  }

  @override
  String media_max_available(Object count) {
    return 'Maximum disponible : $count';
  }

  @override
  String get media_continue => 'Continuer';

  @override
  String get media_customize_ellipsis => 'Personnaliser…';

  @override
  String get media_untitled => 'Sans titre';

  @override
  String get media_catalogue_unavailable => 'Catalogue indisponible';

  @override
  String media_catalogue_load_failed(Object title) {
    return 'Impossible de charger $title pour le moment.';
  }

  @override
  String get media_back => 'Retour';

  @override
  String get media_all_episodes_queued => 'Tous les épisodes mis en file';

  @override
  String media_start_failed(Object error) {
    return 'Impossible de démarrer : $error';
  }

  @override
  String get media_reel_mode => 'Mode Reel';

  @override
  String media_season_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count saisons',
      one: '$count saison',
    );
    return '$_temp0';
  }

  @override
  String media_season_n(Object number) {
    return 'Saison $number';
  }

  @override
  String get media_synopsis => 'Synopsis';

  @override
  String get media_crew_info => 'Équipe & Infos';

  @override
  String get media_country => 'Pays';

  @override
  String get media_director => 'Réalisateur';

  @override
  String get media_cast => 'Distribution';

  @override
  String get media_unknown => 'Inconnu';

  @override
  String get media_licenced => 'Licencié';

  @override
  String get media_add_to_library => 'Ajouter à la library';

  @override
  String get media_resources => 'Ressources';

  @override
  String get media_provided_by => 'Fourni par';

  @override
  String get media_source_options => 'Options de la source';

  @override
  String get media_refresh => 'Actualiser';

  @override
  String get media_choose_season => 'Choisissez la saison';

  @override
  String get media_choose_language => 'Choisissez la langue';

  @override
  String get media_choose_resolution => 'Choisissez la résolution';

  @override
  String get media_no_episode_available => 'Aucun épisode disponible';

  @override
  String get media_watch_now => 'Regarder';

  @override
  String get media_year => 'Année';

  @override
  String get media_no_details => 'Aucun détail disponible';

  @override
  String get media_previews => 'Aperçus';

  @override
  String media_episodes_label(Object count) {
    return 'Épisodes ($count)';
  }

  @override
  String get media_status_ongoing_label => 'En cours';

  @override
  String get media_status_completed_label => 'Terminé';

  @override
  String get media_status_cancelled_label => 'Annulé';

  @override
  String get media_status_on_hold_label => 'En pause';

  @override
  String get media_film => 'Film';

  @override
  String get media_casting => 'Distribution';

  @override
  String get media_no_recommendation => 'Aucune recommandation';

  @override
  String get media_suggestions_here => 'Les suggestions apparaîtront ici.';

  @override
  String get media_anonymous => 'Anonyme';

  @override
  String get media_loading_comments => 'Chargement des commentaires…';

  @override
  String media_reply_to(Object author) {
    return 'Répondre à $author…';
  }

  @override
  String get media_your_comment => 'Votre commentaire…';

  @override
  String get media_add_comment => 'Ajouter un commentaire…';

  @override
  String get media_me => 'Moi';

  @override
  String get media_just_now => 'à l’instant';

  @override
  String get media_reply => 'Répondre';

  @override
  String media_time_ago_hours(Object count) {
    return 'il y a ${count}h';
  }

  @override
  String media_time_ago_days(Object count) {
    return 'il y a ${count}j';
  }

  @override
  String get media_sample_comment_1 =>
      'Excellent film ! La scène de parkour du début m’a coupé le souffle.';

  @override
  String get media_sample_comment_2 =>
      'D’accord, et la chorégraphie est clairement réelle, pas du CGI.';

  @override
  String get media_sample_comment_3 =>
      'Exactement ! On ressent chaque réception.';

  @override
  String get media_sample_comment_4 =>
      'Une performance qui nous manque encore aujourd’hui.';

  @override
  String get media_sample_comment_5 =>
      'L’original avec l’autre acteur principal est encore meilleur !';

  @override
  String get media_sample_comment_6 => 'Le cinéma d’action français au sommet.';

  @override
  String get media_sample_comment_7 =>
      'L’action est bonne mais le scénario est assez prévisible. 3,5/5 pour moi.';

  @override
  String get media_sample_comment_8 =>
      'Je viens de le finir. La fin est satisfaisante même si on la voit venir.';

  @override
  String get media_sample_comment_9 =>
      'Pareil, parfait pour une soirée détente.';

  @override
  String get media_not_available => 'N/D';

  @override
  String get media_webview => 'WebView';

  @override
  String get player_fit_contain => 'Ajuster';

  @override
  String get player_fit_cover => 'Plein écran';

  @override
  String get player_fit_fill => 'Remplir';

  @override
  String get player_fit_height => '↕ Hauteur';

  @override
  String get player_speed_title => 'Vitesse de lecture';

  @override
  String get player_speed_short => 'Vitesse';

  @override
  String get player_unlock => 'Déverrouiller';

  @override
  String get player_capture => 'Capture';

  @override
  String get player_capture_saved => 'Capture sauvegardée';

  @override
  String get player_capture_failed => 'Capture impossible';

  @override
  String get player_auto => 'Auto';

  @override
  String get player_portrait => 'Portrait';

  @override
  String get player_landscape_left => 'Paysage ←';

  @override
  String get player_landscape_right => 'Paysage →';

  @override
  String get player_orientation => 'Orientation';

  @override
  String player_rotation_toast(Object mode) {
    return 'Rotation : $mode';
  }

  @override
  String player_resume_at(Object time) {
    return 'Reprise à $time';
  }

  @override
  String get player_load_failed => 'Impossible de lire cette vidéo';

  @override
  String get player_retry => 'Réessayer';

  @override
  String get player_no_source_to_download => 'Aucune source à télécharger';

  @override
  String get player_already_downloaded =>
      'Cette résolution est déjà téléchargée';

  @override
  String get player_episode_not_in_library =>
      'Épisode introuvable dans la bibliothèque';

  @override
  String player_download_added(Object quality) {
    return 'Téléchargement $quality ajouté';
  }

  @override
  String get player_download_duplicate =>
      'Cette résolution est déjà téléchargée ou en cours';

  @override
  String get player_queue_failed => 'Impossible de mettre en file';

  @override
  String get player_quality_label => 'Qualité';

  @override
  String get player_download_quality => 'Télécharger · qualité';

  @override
  String get player_no_quality => 'Aucune qualité';

  @override
  String player_quality_toast(Object quality) {
    return 'Qualité : $quality';
  }

  @override
  String get player_track_none => 'Aucune';

  @override
  String player_track_n(Object number) {
    return 'Piste $number';
  }

  @override
  String player_subtitle_n(Object number) {
    return 'Sous-titre $number';
  }

  @override
  String player_sub_n(Object number) {
    return 'Sub $number';
  }

  @override
  String get player_tab_playback => 'Lecture';

  @override
  String get player_tab_audio => 'Audio';

  @override
  String get player_tab_subtitles => 'Sous-titres';

  @override
  String get player_seek_interval => 'INTERVALLE DE NAVIGATION';

  @override
  String get player_video_adjust => 'AJUSTEMENT VIDÉO';

  @override
  String get player_no_audio_track => 'Aucune piste audio';

  @override
  String get player_no_subtitle => 'Aucun sous-titre';

  @override
  String get player_disabled => 'Désactivé';

  @override
  String get player_disable => 'Désactiver';

  @override
  String get player_bilingual => 'Bilingue';

  @override
  String get player_subtitle_offset => 'Décalage sous-titres';

  @override
  String get player_subtitle_style => 'Style des sous-titres';

  @override
  String get player_style_outline => 'Contour';

  @override
  String get player_style_background => 'Fond';

  @override
  String get player_player_settings => 'Réglages du lecteur';

  @override
  String get player_loop => 'Boucle';

  @override
  String get player_loop_none => 'Aucune';

  @override
  String get player_loop_one => 'Une';

  @override
  String get player_loop_all => 'Tout';

  @override
  String get player_brightness => 'Luminosité';

  @override
  String get player_more => 'Plus';

  @override
  String get player_audio_only => 'Audio seul';

  @override
  String get player_mirror => 'Miroir';

  @override
  String get player_night_mode => 'Mode nuit';

  @override
  String get player_loop_episode => 'Épisode';

  @override
  String get player_ab_repeat => 'AB Répétition';

  @override
  String get player_ab_set_a => 'Déf. A';

  @override
  String get player_ab_set_b => 'Déf. B';

  @override
  String get player_audio_track => 'Piste audio';

  @override
  String get player_no_track => 'Aucune piste';

  @override
  String get player_episodes => 'Épisodes';

  @override
  String get player_no_episode => 'Aucun épisode';

  @override
  String player_episode_n(Object number) {
    return 'Épisode $number';
  }

  @override
  String player_ep_short(Object number) {
    return 'EP $number';
  }

  @override
  String get player_next_episode_in => 'Épisode suivant dans';

  @override
  String get player_play_now => 'Lire maintenant';

  @override
  String get player_language => 'Langue';

  @override
  String get player_webview_error =>
      'Échec de la requête de mise en file du lecteur';

  @override
  String get discover_title => 'Explorer';

  @override
  String get discover_mode_watch => 'Tout';

  @override
  String get discover_mode_manga => 'Manga';

  @override
  String get discover_mode_novel => 'Roman';

  @override
  String get discover_mode_music => 'Musique';

  @override
  String get discover_mode_custom => 'Personnalisé';

  @override
  String get discover_type_all => 'Tout anime';

  @override
  String get discover_type_film => 'Film';

  @override
  String get discover_type_series => 'Série TV';

  @override
  String get discover_type_ova => 'OVA / ONA';

  @override
  String get discover_type_manga => 'Manga';

  @override
  String get discover_type_webtoon => 'Webtoon';

  @override
  String get discover_type_novel => 'Roman';

  @override
  String get discover_type_one_shot => 'One shot';

  @override
  String get discover_sort_trending => 'Tendance';

  @override
  String get discover_sort_popularity => 'Popularité';

  @override
  String get discover_sort_score => 'Meilleure note';

  @override
  String get discover_sort_newest => 'Plus récent';

  @override
  String get discover_sort_az => 'A–Z';

  @override
  String get discover_season_any => 'Toutes saisons';

  @override
  String get discover_season_winter => 'Hiver';

  @override
  String get discover_season_spring => 'Printemps';

  @override
  String get discover_season_summer => 'Été';

  @override
  String get discover_season_fall => 'Automne';

  @override
  String get discover_status_any => 'Tous statuts';

  @override
  String get discover_status_finished => 'Terminé';

  @override
  String get discover_status_releasing => 'En cours';

  @override
  String get discover_status_not_yet_released => 'Pas encore sorti';

  @override
  String get discover_status_cancelled => 'Annulé';

  @override
  String get discover_status_hiatus => 'En pause';

  @override
  String get discover_score_any => 'Tous scores';

  @override
  String get discover_clear_filters => 'Effacer les filtres';

  @override
  String get discover_section_sort => 'TRIER PAR';

  @override
  String get discover_section_display => 'MODE D’AFFICHAGE';

  @override
  String get discover_section_grid_size => 'TAILLE DE GRILLE';

  @override
  String get discover_display_compact => 'Grille compacte';

  @override
  String get discover_display_comfortable => 'Grille confortable';

  @override
  String get discover_display_cinema => 'Cinéma';

  @override
  String get discover_display_list => 'Liste';

  @override
  String get discover_adult_on => 'Adulte activé';

  @override
  String get discover_adult => 'Contenu adulte';

  @override
  String get discover_filters => 'Filtres';

  @override
  String get discover_clear => 'Effacer';

  @override
  String get discover_content_type => 'Type de contenu';

  @override
  String get discover_sort_by => 'Trier par';

  @override
  String get discover_genre => 'Genre';

  @override
  String get discover_genres => 'Genres';

  @override
  String get discover_all_genres => 'Tous genres';

  @override
  String get discover_format => 'Format';

  @override
  String get discover_formats => 'Formats';

  @override
  String get discover_all_formats => 'Tous formats';

  @override
  String get discover_season => 'Saison';

  @override
  String get discover_year => 'Année';

  @override
  String get discover_status => 'Statut';

  @override
  String get discover_score_min => 'Score min';

  @override
  String get discover_score_minimum => 'Score minimum';

  @override
  String get discover_load_failed => 'Impossible de charger';

  @override
  String get discover_retry => 'Réessayer';

  @override
  String get discover_offline_hint =>
      'La découverte garde le dernier catalogue en cache. Vérifiez votre connexion, puis réessayez.';

  @override
  String discover_no_results_for(Object query) {
    return 'Aucun résultat trouvé pour $query';
  }

  @override
  String get discover_no_results_hint =>
      'Essaie un autre terme ou modifie les filtres.';

  @override
  String get discover_timeless => 'Intemporel';

  @override
  String get discover_choose_extension => 'Choisir une extension';

  @override
  String get discover_choose_extension_body =>
      'Sélectionne une extension installée pour explorer son contenu.';

  @override
  String get discover_select_extension => 'Sélectionner une extension';

  @override
  String get discover_reset => 'Réinitialiser';

  @override
  String get discover_change => 'Changer';

  @override
  String get discover_load_error => 'Erreur de chargement';

  @override
  String get discover_no_result => 'Aucun résultat';

  @override
  String get discover_no_extension_installed => 'Aucune extension installée';

  @override
  String get discover_install_hint =>
      'Installe des extensions depuis Browse → Extensions.';

  @override
  String get discover_search => 'Rechercher…';

  @override
  String discover_search_in(Object name) {
    return 'Rechercher dans $name…';
  }

  @override
  String get discover_all => 'Tout';

  @override
  String get discover_sources_label => 'SOURCE';

  @override
  String get discover_extension => 'Extension';

  @override
  String get discover_unknown_title => 'Inconnu';

  @override
  String get discover_this_search => 'cette recherche';

  @override
  String get discover_search_start_hint => 'Tape ta recherche pour commencer.';

  @override
  String get discover_what_to_read => 'Que veux-tu lire ?';

  @override
  String get discover_what_to_watch => 'Que veux-tu regarder ?';

  @override
  String get discover_preview_unavailable => 'Aperçu indisponible';

  @override
  String get discover_channels => 'CHAÎNES';

  @override
  String get discover_actresses => 'ACTRICES';

  @override
  String get discover_videos => 'VIDÉOS';

  @override
  String get discover_tmdb_tab_all => 'Tout';

  @override
  String get discover_tmdb_tab_movies => 'Films';

  @override
  String get discover_tmdb_tab_series => 'Séries';

  @override
  String get discover_tmdb_tab_people => 'Célébrités';

  @override
  String get discover_tmdb_tab_collections => 'Collections';

  @override
  String get discover_tmdb_hint_movie => 'Rechercher un film…';

  @override
  String get discover_tmdb_hint_series => 'Rechercher une série…';

  @override
  String get discover_tmdb_hint_all => 'Film, série ou célébrité…';

  @override
  String get discover_tmdb_unavailable => 'Recherche indisponible';

  @override
  String get discover_tmdb_no_celebrity => 'Aucune célébrité';

  @override
  String get discover_tmdb_try_another_name => 'Essaie un autre nom.';

  @override
  String get discover_tmdb_no_collection => 'Aucune collection';

  @override
  String get discover_tmdb_no_collection_match =>
      'Aucune saga ou collection ne correspond.';

  @override
  String get discover_tmdb_try_another_title => 'Essaie un autre titre.';

  @override
  String get home_tab_all => 'Tout';

  @override
  String get home_tab_movie => 'Film';

  @override
  String get home_tab_series => 'Série';

  @override
  String get home_tab_music => 'Musique';

  @override
  String get home_tab_anime => 'Anime';

  @override
  String get home_tab_asia => 'Asia';

  @override
  String get home_tab_kids => 'Enfant';

  @override
  String get home_tab_western => 'Occidental';

  @override
  String get home_tab_africa => 'Africa';

  @override
  String get home_tab_tv_short => 'TV Court';

  @override
  String get home_tab_football => 'Football';

  @override
  String get home_tab_games => 'Jeux';

  @override
  String get home_for_you => 'Pour vous';

  @override
  String get home_search_hint => 'Rechercher un titre…';

  @override
  String get home_search_action => 'Recherche';

  @override
  String get home_offline_banner =>
      'Connexion non disponible — données mises en cache';

  @override
  String get home_spotlight => 'À la une';

  @override
  String get home_animation => 'Animation';

  @override
  String get home_popular_movies => 'Films populaires';

  @override
  String get home_trending_week => 'Tendances de la semaine';

  @override
  String get home_top_rated => 'Les mieux notés';

  @override
  String get home_now_playing => 'Films en ce moment';

  @override
  String get home_upcoming => 'Prochainement';

  @override
  String get home_movies => 'Films';

  @override
  String get home_movies_studio => 'Films · Studio';

  @override
  String get home_popular_series => 'Séries populaires';

  @override
  String get home_tv_trending_week => 'Tendances TV de la semaine';

  @override
  String get home_top_rated_series => 'Les mieux notées';

  @override
  String get home_watch_tonight => 'À voir ce soir';

  @override
  String get home_airing_today => 'Diffusées aujourd’hui';

  @override
  String get home_airing_now => 'En cours de diffusion';

  @override
  String get home_series => 'Séries';

  @override
  String get home_series_studio => 'Séries · Studio';

  @override
  String get home_country_fr => 'France';

  @override
  String get home_country_us_uk => 'États-Unis / Royaume-Uni';

  @override
  String get home_country_kr => 'Corée du Sud';

  @override
  String get home_country_jp => 'Japon';

  @override
  String get home_kids => 'Enfant';

  @override
  String get home_kids_sub => 'Dessins animés & contenus jeunesse';

  @override
  String get home_western => 'Occidental';

  @override
  String get home_western_sub => 'Séries & films US/EU';

  @override
  String get home_africa => 'Africa';

  @override
  String get home_africa_sub => 'Contenus africains';

  @override
  String get home_football => 'Football';

  @override
  String get home_football_sub => 'Matchs & résumés';

  @override
  String get home_games => 'Jeux';

  @override
  String get home_games_sub => 'Bibliothèque ROM';

  @override
  String get home_tv_short => 'TV Court';

  @override
  String get home_tv_short_sub => 'Mini-séries, shorts & drama courts';

  @override
  String get home_mini_dramas => 'Mini-dramas & courts';

  @override
  String get home_top_rated_short => 'Les mieux notés (court)';

  @override
  String get home_no_movie => 'Aucun film disponible';

  @override
  String get home_best_rated => 'Mieux notés';

  @override
  String get home_explore_genre => 'Explorer par genre';

  @override
  String get home_trending_series => 'Séries en tendance';

  @override
  String get home_sagas_long => 'Sagas & Longues Séries';

  @override
  String get home_top_popular => 'Top populaires';

  @override
  String get home_best_rated_fem => 'Mieux notées';

  @override
  String get home_kdrama_trending => 'K-Drama en tendance';

  @override
  String get home_cdrama_manhua => 'C-Drama / Manhua';

  @override
  String get home_top_asia => 'Top Asie';

  @override
  String get home_open => 'Ouvrir';

  @override
  String get home_see_all => 'Voir tout';

  @override
  String get home_view_all => 'Tout >';

  @override
  String get home_favorite => 'Coup de cœur';

  @override
  String get home_origin => 'Origine';

  @override
  String get home_continue_watching => 'Continuer à regarder';

  @override
  String get home_tonight_pick => 'SÉLECTION DU SOIR';

  @override
  String get home_recent_releases => 'Sorties récentes';

  @override
  String get home_trending_now => 'En ce moment';

  @override
  String get home_top_now => 'Top du moment';

  @override
  String get home_drama_k => 'K-Drama';

  @override
  String get home_drama_c => 'C-Drama';

  @override
  String get home_drama_j => 'J-Drama';

  @override
  String get account_guest => 'Invité';

  @override
  String get account_connect_tracker => 'Connecte un tracker pour synchroniser';

  @override
  String get account_settings => 'Paramètres';

  @override
  String get account_tracking => 'Tracking';

  @override
  String get account_history => 'Historique';

  @override
  String get account_downloads => 'Téléchargements';

  @override
  String get account_about => 'À propos';

  @override
  String get tmdb_cat_movies => 'Films';

  @override
  String get tmdb_cat_series => 'Séries';

  @override
  String get tmdb_cat_refresh => 'Actualiser';

  @override
  String get tmdb_cat_now_playing => 'En ce moment';

  @override
  String get tmdb_cat_airing_now => 'En cours de diffusion';

  @override
  String get tmdb_cat_airing_today => 'Diffusées aujourd’hui';

  @override
  String get tmdb_cat_movies_sub =>
      'Les films du moment, avec leurs affiches et informations TMDB.';

  @override
  String get tmdb_cat_series_sub =>
      'Les séries du moment, avec leurs affiches et informations TMDB.';

  @override
  String get tmdb_cat_empty => 'Aucun contenu disponible.';

  @override
  String tmdb_cat_rating(Object rating) {
    return 'Note TMDB : $rating/10';
  }

  @override
  String tmdb_cat_date(Object date) {
    return 'Date : $date';
  }

  @override
  String get tmdb_cat_catalogue => 'le catalogue TMDB';

  @override
  String get tmdb_cat_load_failed => 'Impossible de charger les contenus TMDB.';

  @override
  String get home_search_hint_all => 'Film, série, anime, musique…';

  @override
  String get home_search_recent => 'Récents';

  @override
  String get home_search_everyone => 'Tout le monde recherche';

  @override
  String get home_search_error => 'Erreur de recherche';

  @override
  String home_search_no_anilist(Object query) {
    return 'Aucun résultat AniList pour « $query »';
  }

  @override
  String get home_search_no_data => 'Aucune donnée';

  @override
  String get home_search_in_watch => 'Rechercher dans Watch';

  @override
  String home_search_in_watch_body(Object query) {
    return 'Cherche « $query » dans toutes tes extensions Watch installées, avec filtres par langue, source et plus.';
  }

  @override
  String get home_search_open_watch => 'Ouvrir la recherche Watch';

  @override
  String get episode_sources_tracks_failed =>
      'Impossible de charger les pistes.';

  @override
  String get episode_sources_title => 'Sources de l’épisode';

  @override
  String episode_sources_label(Object number, Object title) {
    return 'Épisode $number · $title';
  }

  @override
  String episode_sources_searching(Object checked, Object total) {
    return 'Recherche dans $checked / $total sources';
  }

  @override
  String get episode_sources_no_extension =>
      'Aucune extension anime active n’est installée.';

  @override
  String get episode_sources_searching_hint =>
      'Recherche de l’épisode sur les extensions installées…';

  @override
  String get episode_sources_none => 'Aucune extension ne propose cet épisode.';

  @override
  String episode_sources_unanswered(Object count) {
    return '$count source(s) n’ont pas répondu.';
  }

  @override
  String get episode_sources_extension => 'Extension';

  @override
  String episode_sources_episode_n(Object number) {
    return 'Épisode $number';
  }

  @override
  String get episode_sources_view_tracks => 'Voir qualité et sous-titres';

  @override
  String get episode_sources_retry_tracks => 'Réessayer les pistes';

  @override
  String get episode_sources_no_track => 'Aucune piste vidéo détectée.';

  @override
  String get episode_sources_quality => 'Qualité';

  @override
  String get episode_sources_audio => 'Audio';

  @override
  String get episode_sources_subtitles => 'Sous-titres';

  @override
  String get episode_sources_subtitles_none => 'Non indiqués';

  @override
  String get episode_sources_play => 'Lire cet épisode';

  @override
  String get download_sheet_title => 'Télécharger';

  @override
  String get download_sheet_resources => 'Ressources';

  @override
  String get download_sheet_added_by => 'Ajouté par';

  @override
  String get download_sheet_audio_original => 'Audio original';

  @override
  String get download_sheet_select_all => 'Tout sélectionner';

  @override
  String get download_sheet_website => 'Site web';

  @override
  String get download_sheet_source_code => 'Code source';

  @override
  String get download_sheet_no_resource => 'Aucune ressource disponible';

  @override
  String get download_sheet_all_downloaded =>
      'Toutes les qualités sont déjà téléchargées.';

  @override
  String get download_sheet_no_link => 'Aucun lien disponible.';

  @override
  String get download_sheet_no_episode => 'Aucun épisode disponible.';

  @override
  String download_sheet_no_link_for(Object name) {
    return 'Aucun lien pour $name';
  }

  @override
  String download_sheet_open_failed(Object app) {
    return 'Impossible d’ouvrir $app — vérifiez qu’il est installé.';
  }

  @override
  String download_sheet_season(Object number) {
    return 'Saison $number';
  }

  @override
  String get download_sheet_season_word => 'Saison';

  @override
  String get remote_server_title => 'Serveur Distant';

  @override
  String get remote_public_link => 'Lien public';

  @override
  String get remote_expose_nsfw => 'Exposer les sources NSFW via l’API';

  @override
  String get remote_expose_nsfw_hint =>
      'Désactivé par défaut. À activer seulement pour tes propres clients (Reel) — la clé API reste obligatoire.';

  @override
  String remote_tunnel_provider(Object provider) {
    return 'Tunnel : $provider';
  }

  @override
  String get remote_tunnel_retry => 'Réessayer';

  @override
  String get remote_downloading_tunnel =>
      'Téléchargement du binaire du tunnel…';

  @override
  String get remote_custom_url => 'URL publique personnalisée (optionnel)';

  @override
  String get remote_custom_url_hint =>
      'Ex. https://watchtower.mondomaine.fr — un reverse proxy vers ce serveur';

  @override
  String get remote_custom_url_save => 'Enregistrer';

  @override
  String get remote_custom_url_saved => 'URL publique enregistrée';

  @override
  String get remote_custom_url_clear => 'Effacer';

  @override
  String get remote_tunnel_local_hint =>
      'Lien même réseau — fonctionne sans tunnel';

  @override
  String get remote_paste_in_web => 'Coller ce lien dans la version web';

  @override
  String get remote_tunnel_starting => 'Tunnel en cours de démarrage...';

  @override
  String get remote_tunnel_ssh_hint =>
      'Ouverture du tunnel — quelques secondes';

  @override
  String get remote_local_link => 'Lien local (même réseau Wi-Fi)';

  @override
  String get remote_use_same_network =>
      'Utiliser si vous êtes sur le même réseau';

  @override
  String get remote_api_key => 'Clé API';

  @override
  String get remote_api_key_hint =>
      'Envoyée en en-tête X-Api-Key, Authorization: Bearer ou ?key=… sur chaque appel /api';

  @override
  String get remote_copy => 'Copier';

  @override
  String get remote_key_copied => 'Clé copiée';

  @override
  String get remote_regenerate => 'Régénérer (invalide l’ancienne clé)';

  @override
  String get remote_new_key => 'Nouvelle clé générée';

  @override
  String get remote_how_to_use => 'Comment utiliser';

  @override
  String get remote_how_to_use_body =>
      '1. Copiez le lien public ci-dessus\n2. Ouvrez Watchtower sur le web\n3. Allez dans Paramètres → Connexion distante\n4. Collez le lien et connectez-vous\n5. Toutes les extensions et sources seront disponibles';

  @override
  String get remote_how_it_works => 'Comment ça marche';

  @override
  String get remote_how_it_works_body =>
      'Quand le Mode Distant est actif, votre appareil devient un serveur. Un lien public HTTPS est créé automatiquement (tunnel Cloudflare, avec repli sur un tunnel SSH) — accessible depuis n’importe où, sans compte ni configuration réseau.\n\nLa version web de Watchtower peut ensuite se connecter à ce lien pour utiliser toutes vos extensions et sources installées.';

  @override
  String get remote_tunnel_unavailable => 'Tunnel indisponible';

  @override
  String get remote_copy_error => 'Copier l’erreur';

  @override
  String get remote_check_connection =>
      'Vérifiez votre connexion internet et réessayez.';

  @override
  String get remote_error_copied => 'Erreur copiée';

  @override
  String get remote_link_copied => 'Lien copié';

  @override
  String get remote_connect_title => 'Connexion au serveur Watchtower';

  @override
  String get remote_connect_steps =>
      '1. Ouvrez Watchtower sur votre téléphone ou PC\n2. Allez dans Paramètres → Mode Distant\n3. Activez le serveur, puis copiez le lien public et la clé API\n4. Collez-les ici — la prochaine visite sera automatique';

  @override
  String get remote_server_url_label => 'URL du serveur';

  @override
  String get remote_api_key_label => 'Clé API du serveur';

  @override
  String get remote_show_key => 'Afficher la clé';

  @override
  String get remote_hide_key => 'Masquer la clé';

  @override
  String get remote_enter_url => 'Entrez une URL de serveur.';

  @override
  String get remote_enter_api_key =>
      'Entrez la clé API affichée dans le Mode Distant.';

  @override
  String get remote_http_blocked =>
      'URL HTTP bloquée par le navigateur (cette page est HTTPS).\nUtilisez le lien public HTTPS du tunnel SSH :\nex. https://xxxx.lhr.life';

  @override
  String get remote_timeout_10 =>
      'Délai dépassé (10s) — serveur inaccessible ou URL incorrecte';

  @override
  String get remote_wrong_api_key =>
      'Clé API incorrecte. Copiez la clé affichée dans le Mode Distant.';

  @override
  String remote_api_unreachable(Object code) {
    return 'Le serveur répond, mais son API est inaccessible (HTTP $code).';
  }

  @override
  String get remote_connected_sync =>
      'Serveur connecté — synchronisation en cours…';

  @override
  String remote_not_found(Object code) {
    return 'Serveur introuvable (HTTP $code).\nVérifiez que le Mode Distant est actif sur votre appareil.';
  }

  @override
  String get remote_timeout_short => 'Délai dépassé';

  @override
  String remote_connect_failed(Object error) {
    return 'Impossible de se connecter : $error';
  }

  @override
  String get remote_connecting => 'Connexion...';

  @override
  String get remote_connect => 'Connecter';

  @override
  String get about_developer => 'Développeur';

  @override
  String get about_check_now => 'Vérifier maintenant';

  @override
  String get about_check_hint => 'Rechercher la dernière version disponible';

  @override
  String about_up_to_date(Object version) {
    return 'Vous avez la dernière version : $version';
  }

  @override
  String get about_read_logs => 'Lire les logs';

  @override
  String get about_logs_hint => 'Affichage complet, coloré et filtrable';

  @override
  String get about_binary_engines => 'MOTEURS BINAIRES';

  @override
  String get about_choose_engines =>
      'Choisissez les moteurs à installer selon vos besoins.';

  @override
  String get about_engine_download => 'Téléchargement';

  @override
  String get about_aria2_desc =>
      'Moteur multi-connexion pour HTTP, FTP, BitTorrent et Magnet.';

  @override
  String get about_more_engines =>
      'D’autres moteurs seront disponibles prochainement.';

  @override
  String get about_installed => 'Installé';

  @override
  String get about_available => 'Disponible';

  @override
  String get about_stable => 'Stable';

  @override
  String get about_aria2_tagline =>
      'Moteur de téléchargement multi-connexion haute performance';

  @override
  String get about_feature_multi => 'Multi-connexions';

  @override
  String get about_feature_resume => 'Reprise';

  @override
  String get about_feature_open_source => 'Open source';

  @override
  String get about_import_binary => 'Importer un binaire local';

  @override
  String about_aria2_fetch_failed(Object code) {
    return 'Impossible de récupérer la release aria2 ($code)';
  }

  @override
  String get about_aria2_none => 'Aucun binaire aria2 disponible';

  @override
  String about_aria2_error(Object error) {
    return 'Erreur récupération aria2 : $error';
  }

  @override
  String get about_download_aria2c => 'Télécharger aria2c';

  @override
  String get about_choose_aria2c => 'Choisir un binaire aria2c';

  @override
  String get about_file_unreachable => 'Fichier inaccessible';

  @override
  String about_binary_imported(Object name) {
    return 'Binaire aria2c importé : $name';
  }

  @override
  String about_import_failed(Object error) {
    return 'Import échoué : $error';
  }

  @override
  String get about_choose_binary => 'Choisir le binaire';

  @override
  String get about_compatible => 'Compatible';

  @override
  String get about_all_platforms => 'Toutes plateformes';

  @override
  String get about_download_complete => 'Téléchargement terminé';

  @override
  String get about_download_failed => 'Échec du téléchargement';

  @override
  String get log_viewer_title => 'Logs';

  @override
  String get log_viewer_copy_all => 'Copier tout';

  @override
  String get log_viewer_download_share => 'Télécharger / Partager';

  @override
  String get log_viewer_download_txt => 'Télécharger .txt';

  @override
  String get log_viewer_download_md => 'Télécharger .md';

  @override
  String get log_viewer_share => 'Partager';

  @override
  String get log_viewer_diagnostics_report => 'Rapport de diagnostic';

  @override
  String get log_viewer_prev_crash =>
      'La session précédente s’est arrêtée brutalement';

  @override
  String get log_viewer_prev_crash_hint =>
      'Partagez le rapport de diagnostic pour l’analyser.';

  @override
  String get log_viewer_prev_crash_share => 'Partager le rapport';

  @override
  String get log_viewer_refresh => 'Rafraîchir';

  @override
  String get log_viewer_options => 'Options';

  @override
  String get log_viewer_overlay_hide => 'Cacher overlay';

  @override
  String get log_viewer_overlay_live => 'Overlay live';

  @override
  String get log_viewer_autoscroll_on => 'Auto-scroll ON';

  @override
  String get log_viewer_autoscroll_off => 'Auto-scroll OFF';

  @override
  String get log_viewer_clear_logs => 'Vider les logs';

  @override
  String get log_viewer_filters => 'Filtres';

  @override
  String get log_viewer_no_log => 'Aucun log enregistré';

  @override
  String get log_viewer_no_result => 'Aucun résultat';

  @override
  String get log_viewer_clear_filters => 'Effacer les filtres';

  @override
  String get log_viewer_scroll_bottom => 'Aller en bas';

  @override
  String log_viewer_line(Object count) {
    return '$count ligne';
  }

  @override
  String log_viewer_lines(Object count) {
    return '$count lignes';
  }

  @override
  String log_viewer_filter(Object query) {
    return ' · filtre: \"$query\"';
  }

  @override
  String log_viewer_error(Object count) {
    return '$count erreur';
  }

  @override
  String log_viewer_errors(Object count) {
    return '$count erreurs';
  }

  @override
  String log_viewer_warning(Object count) {
    return '$count warning';
  }

  @override
  String log_viewer_warnings(Object count) {
    return '$count warnings';
  }

  @override
  String get log_viewer_filter_hint => 'Filtrer les logs…';

  @override
  String get log_viewer_content_type => 'Type de contenu';

  @override
  String get log_viewer_show_all => 'Tout afficher';

  @override
  String get log_viewer_level => 'Niveau';

  @override
  String get log_viewer_error_level => 'Erreur';

  @override
  String get log_viewer_warning_level => 'Avertissement';

  @override
  String get log_viewer_success_level => 'Réussite';

  @override
  String get log_viewer_info_level => 'Info';

  @override
  String get log_viewer_debug_level => 'Debug';

  @override
  String get log_viewer_tags => 'Tags';

  @override
  String get log_viewer_reset_filters => 'Réinitialiser tous les filtres';

  @override
  String get log_viewer_open_browser => 'Ouvrir dans le navigateur';

  @override
  String get log_viewer_cat_extensions => 'Extensions';

  @override
  String get log_viewer_cat_watch => 'Watch';

  @override
  String get log_viewer_cat_manga => 'Manga';

  @override
  String get log_viewer_cat_images => 'Images';

  @override
  String get log_viewer_no_file => 'Aucun fichier log trouvé';

  @override
  String log_viewer_saved(Object path) {
    return 'Enregistré : $path';
  }

  @override
  String log_viewer_download_error(Object error) {
    return 'Erreur téléchargement : $error';
  }

  @override
  String get log_viewer_copied => 'Logs copiés dans le presse-papiers';

  @override
  String get log_viewer_mode_extreme =>
      '⚡ Extreme – tout est logué. RAM +++. À utiliser avec précaution.';

  @override
  String get log_viewer_mode_debug_warn =>
      '⚠ Mode Debug actif – consommation RAM élevée';

  @override
  String get browse_diag2_actions => 'Actions';

  @override
  String get browse_diag2_status_ok => 'OK';

  @override
  String get browse_diag2_status_errors => 'Erreurs';

  @override
  String get browse_diag2_status_running => 'En cours';

  @override
  String get browse_diag2_status_idle => 'En attente';

  @override
  String browse_diag2_paused_progress(Object done, Object total) {
    return 'En pause — $done / $total';
  }

  @override
  String browse_diag2_running_progress(Object done, Object total) {
    return 'En cours — $done / $total';
  }

  @override
  String browse_diag2_interrupted_progress(Object done, Object total) {
    return 'Interrompu — $done / $total';
  }

  @override
  String browse_diag2_complete_progress(Object fail, Object ok) {
    return 'Terminé · $ok OK · $fail erreur(s)';
  }

  @override
  String browse_diag2_sources_selected(Object count, Object selected) {
    return '$count extensions · $selected sélectionnées';
  }

  @override
  String get browse_diag2_cancel_interrupt => 'Annuler / interrompre';

  @override
  String get browse_diag2_reset => 'Réinitialiser';

  @override
  String browse_diag2_copy_report(Object format) {
    return 'Copier le rapport $format';
  }

  @override
  String get browse_diag2_interrupted => 'Interrompu';

  @override
  String browse_diag2_steps_ok(Object ok, Object total) {
    return '$ok/$total étapes OK';
  }

  @override
  String browse_diag2_step_errors(Object count) {
    return ' · $count erreur(s)';
  }

  @override
  String get browse_diag2_search => 'Recherche';

  @override
  String get browse_diag2_search_hint => 'Rechercher une extension…';

  @override
  String get browse_diag2_status => 'Statut';

  @override
  String get browse_diag2_sort => 'Trier';

  @override
  String get browse_diag2_language => 'Langue';

  @override
  String browse_diag2_selected_for_diag(Object selected, Object total) {
    return '$selected / $total extensions sélectionnées pour le diagnostic';
  }

  @override
  String get browse_diag2_select_all => 'Tout sélectionner';

  @override
  String get browse_diag2_deselect_all => 'Tout désélectionner';

  @override
  String get browse_diag2_reset_filters => 'Réinitialiser les filtres';

  @override
  String get browse_diag2_sort_name => 'Nom';

  @override
  String get browse_diag2_sort_status => 'Statut';

  @override
  String get browse_diag2_sort_duration => 'Durée';

  @override
  String get browse_diag2_hint_run =>
      'Lancez l’analyse pour tester chaque étape (Popular · Latest · Détail · Médias).';

  @override
  String get browse_diag2_unknown => 'Inconnue';

  @override
  String get browse_diag2_video_preview => 'Prévisualisation vidéo';

  @override
  String get browse_diag2_page_preview => 'Prévisualisation pages';

  @override
  String get browse_diag2_all_ok => 'Tout OK';

  @override
  String browse_diag2_log_lines_hint(Object count) {
    return '$count lignes de log — ouvrez le détail pour les consulter';
  }

  @override
  String browse_diag2_progress_body(Object done, Object name, Object total) {
    return '$done / $total — $name';
  }

  @override
  String get browse_diag2_restart_diag => 'Relancer le diagnostic';

  @override
  String get browse_source_pref_setting => 'Réglage';

  @override
  String get browse_source_pref_saved_value => 'Valeur enregistrée';

  @override
  String get browse_save => 'Enregistrer';

  @override
  String get browse_layout_none =>
      'Aucun layout JSON n’est disponible pour cette extension.';

  @override
  String browse_layout_load_failed(Object error) {
    return 'Impossible de charger le layout : $error';
  }

  @override
  String get browse_layout_saved => 'Layout enregistré sur cet appareil.';

  @override
  String get browse_layout_line_numbers => 'Numéros';

  @override
  String get browse_edit_code_saved => 'Sauvegardé';

  @override
  String browse_layout_invalid_json(Object error) {
    return 'JSON invalide : $error';
  }

  @override
  String browse_layout_save_failed(Object error) {
    return 'Enregistrement impossible : $error';
  }

  @override
  String get browse_layout_view => 'Vue';

  @override
  String get browse_layout_alignment => 'Alignement';

  @override
  String get browse_layout_schema =>
      'Le layout ne respecte pas le schéma attendu.';

  @override
  String browse_layout_title(Object name) {
    return 'Layout JSON · $name';
  }

  @override
  String get browse_layout_align_left => 'Gauche';

  @override
  String get browse_layout_align_center => 'Centre';

  @override
  String get browse_create_extension => 'Créer une extension';

  @override
  String get webview_offline_title => 'WebView non disponible en version web';

  @override
  String get webview_offline_desc =>
      'Les sites ne peuvent pas être affichés dans l’iframe du navigateur en raison des politiques X-Frame-Options. Ouvrez le lien directement.';

  @override
  String webview_text_size_label(Object size) {
    return 'Taille du texte : $size';
  }

  @override
  String get webview_text_normal => 'Normal';

  @override
  String get webview_text_large => 'Grand';

  @override
  String get webview_text_xlarge => 'Très grand';

  @override
  String get webview_text_normal_full => 'Texte normal';

  @override
  String get webview_text_large_full => 'Texte grand';

  @override
  String get webview_text_xlarge_full => 'Texte très grand';

  @override
  String get webview_incognito_on => 'Mode incognito activé — cookies effacés';

  @override
  String get webview_incognito_off => 'Mode incognito désactivé';

  @override
  String get webview_url_copied_clipboard => 'URL copiée dans le presse-papier';

  @override
  String get webview_qr_hint => 'Ouvrez l’URL dans un générateur QR externe';

  @override
  String get webview_copy_url => 'Copier URL';

  @override
  String get webview_close => 'Fermer';

  @override
  String get webview_no_hidden_elements => 'Aucun élément masqué à restaurer';

  @override
  String get webview_hidden_elements => 'Éléments masqués';

  @override
  String get webview_restore_all => 'Tout restaurer';

  @override
  String get webview_restore => 'Restaurer';

  @override
  String get webview_element_selected => 'Élément sélectionné';

  @override
  String get webview_what_to_do => 'Que voulez-vous faire ?';

  @override
  String webview_hide(Object selector) {
    return 'Masquer $selector';
  }

  @override
  String webview_block_domain(Object domain) {
    return 'Bloquer $domain';
  }

  @override
  String webview_mpv_open_failed(Object error) {
    return 'Impossible d’ouvrir dans MPV : $error';
  }

  @override
  String get webview_address_or_search => 'Adresse ou recherche';

  @override
  String get webview_clear => 'Effacer';

  @override
  String get webview_open => 'Ouvrir';

  @override
  String get webview_no_results_found => 'Aucun résultat trouvé';

  @override
  String get webview_find_in_page => 'Chercher dans la page';

  @override
  String get webview_word_or_phrase => 'Mot ou expression';

  @override
  String get webview_previous => 'Précédent';

  @override
  String get webview_next => 'Suivant';

  @override
  String get webview_page_source => 'Code source de la page';

  @override
  String get webview_no_source => 'Aucun code source disponible.';

  @override
  String get webview_source_read_failed => 'Impossible de lire le code source';

  @override
  String get webview_url_copied => 'URL copiée';

  @override
  String get webview_tap_to_block => 'Tap sur un élément pour le bloquer';

  @override
  String get webview_cookies_cleared => 'Cookies effacés';

  @override
  String get webview_site_info => 'Informations sur le site';

  @override
  String get webview_page_actions => 'Actions de la page';

  @override
  String get webview_controls => 'Contrôles';

  @override
  String get webview_copy_link => 'Copier le lien';

  @override
  String get webview_share => 'Partager';

  @override
  String get webview_view_source => 'Afficher le code source';

  @override
  String get webview_clear_cookies => 'Effacer les cookies';

  @override
  String get webview_translate_page => 'Traduire la page';

  @override
  String get webview_download => 'Télécharger';

  @override
  String get webview_create_qr => 'Créer un QR code';

  @override
  String get webview_change_orientation => 'Changer l’orientation';

  @override
  String get webview_fullscreen => 'Plein écran';

  @override
  String get webview_minimize_window => 'Réduire la fenêtre';

  @override
  String get webview_close_webview => 'Fermer le WebView';

  @override
  String get webview_adblock => 'Bloqueur de pubs';

  @override
  String webview_blocked_count(Object count) {
    return '$count bloqués';
  }

  @override
  String get webview_disabled => 'Désactivé';

  @override
  String get webview_enabled => 'Activé';

  @override
  String get webview_night_mode => 'Mode nuit';

  @override
  String get webview_desktop_version => 'Version ordinateur';

  @override
  String get webview_incognito => 'Navigation privée';

  @override
  String get webview_tap_to_change => 'Toucher pour modifier';

  @override
  String get webview_select_element => 'Sélectionner un élément';

  @override
  String get webview_tap_page_element => 'Touchez un élément de la page';

  @override
  String get webview_reset_rules => 'Réinitialiser les règles';

  @override
  String webview_blocked_elements_count(Object count) {
    return '$count élément(s) bloqué(s)';
  }

  @override
  String get webview_refresh => 'Actualiser';

  @override
  String get webview_protection_active => 'Protection active';

  @override
  String get webview_protection_off => 'Protection désactivée';

  @override
  String get webview_pause_site => 'Pause\nce site';

  @override
  String get webview_pause_30min => 'Pause\n30 min';

  @override
  String get webview_pick_element_short => 'Sélect.\nélém.';

  @override
  String webview_restore_short(Object detail) {
    return 'Restaurer\n$detail';
  }

  @override
  String get webview_elem_short => 'élém.';

  @override
  String get webview_reset_short => 'Remise\nà zéro';

  @override
  String get webview_blocked_requests => 'Requêtes\nbloquées';

  @override
  String get webview_hidden_elements_short => 'Éléments\nmasqués';

  @override
  String get webview_active_rules => 'Règles\nactives';

  @override
  String get webview_adblock_settings => 'AdBlock – Paramètres';

  @override
  String get webview_enable_adblock => 'Activer l’AdBlock';

  @override
  String get webview_adblock_desc =>
      'Bloque les domaines publicitaires et injecte un filtre CSS/DOM';

  @override
  String get webview_statistics => 'Statistiques';

  @override
  String get webview_tools => 'Outils';

  @override
  String get webview_select_elements => 'Sélectionner des éléments';

  @override
  String get webview_floating_toolbar => 'Toolbar flottante · touch picker';

  @override
  String get webview_reset_rules_desc =>
      'Remet le compteur à 0 et efface les règles personnalisées';

  @override
  String webview_manually_blocked(Object count) {
    return 'Éléments bloqués manuellement ($count)';
  }

  @override
  String webview_more_elements(Object count) {
    return '+$count éléments…';
  }

  @override
  String get webview_play_in_watchtower => 'Lecture dans Watchtower';

  @override
  String get webview_back => 'Retour';

  @override
  String get webview_qr_code => 'QR code';

  @override
  String get more_appearance_subtitle => 'Thème, couleurs, mode sombre';

  @override
  String get more_navigation => 'Navigation';

  @override
  String get more_navigation_subtitle => 'Onglets, dock, rail latéral';

  @override
  String get more_reading_subtitle => 'Lecteur, qualité, sous-titres';

  @override
  String get more_customizations => 'Personnalisations';

  @override
  String get more_customizations_subtitle => 'Interface, polices, icônes';

  @override
  String get more_backup_restore => 'Sauvegarde et Restauration';

  @override
  String get more_backup_restore_subtitle => 'Exporter / importer vos données';

  @override
  String get more_advanced_subtitle => 'Options techniques avancées';

  @override
  String get more_about_subtitle => 'Version, crédits, licence';

  @override
  String get more_my_list => 'Ma Liste';

  @override
  String get more_web_view => 'Web View';

  @override
  String get nav_movies => 'Films';

  @override
  String get nav_series => 'Séries';

  @override
  String get nav_music => 'Musique';

  @override
  String get nav_games => 'Jeux';

  @override
  String get nav_search => 'Rechercher';

  @override
  String get nav_plugins => 'Plugins';

  @override
  String get nav_plugin => 'Plugin';

  @override
  String get nav_hub => 'Hub';

  @override
  String get nav_menu => 'Menu';

  @override
  String get nav_discover => 'Découvrir';

  @override
  String get nav_marketplace => 'Marketplace';

  @override
  String get nav_schedule => 'Planning';

  @override
  String get nav_expand_menu => 'Déplier le menu';

  @override
  String get nav_collapse_menu => 'Replier le menu';

  @override
  String get nav_desc_hub =>
      'Hub — appuyez pour déplier Manga, Regarder et Roman';

  @override
  String get nav_desc_hub_back => 'Appuyez pour revenir à la vue Hub';

  @override
  String get nav_desc_library =>
      'Bibliothèque — tout votre contenu réuni sur une page';

  @override
  String get nav_desc_watch =>
      'Regarder — votre bibliothèque d’anime et de vidéos';

  @override
  String get nav_desc_movies => 'Films — catalogue de films';

  @override
  String get nav_desc_series => 'Séries — catalogue de séries';

  @override
  String get nav_desc_manga => 'Manga — votre bibliothèque de mangas et de BD';

  @override
  String get nav_desc_novel => 'Roman — votre bibliothèque de light novels';

  @override
  String get nav_desc_music => 'Musique — écoutez et téléchargez de la musique';

  @override
  String get nav_desc_games => 'Jeux — parcourez et téléchargez des ROMs';

  @override
  String get nav_desc_home => 'Accueil — découvrez les tendances';

  @override
  String get nav_desc_browse =>
      'Explorer — parcourez et installez des sources et extensions';

  @override
  String get nav_desc_history =>
      'Historique — éléments lus ou regardés récemment';

  @override
  String get nav_desc_settings =>
      'Plus — réglages, à propos et options avancées';

  @override
  String get nav_desc_updates =>
      'Mises à jour — nouveaux chapitres et épisodes disponibles';

  @override
  String get nav_desc_tracking =>
      'Suivi — synchronisez la progression avec des trackers externes';

  @override
  String get nav_desc_menu =>
      'Menu — Historique, Mises à jour, Planning et plus';

  @override
  String get history_layout => 'Disposition';

  @override
  String get history_list => 'Liste';

  @override
  String get history_grid => 'Grille';

  @override
  String get history_sort_by => 'Trier par';

  @override
  String get history_sort_title => 'Titre';

  @override
  String get history_period => 'Période';

  @override
  String get history_period_all => 'Tout';

  @override
  String get history_period_today => 'Aujourd’hui';

  @override
  String get history_period_week => 'Cette semaine';

  @override
  String get history_period_month => 'Ce mois-ci';

  @override
  String get history_remove_entry => 'Supprimer de l’historique';

  @override
  String get download_finished => 'Téléchargement terminé';

  @override
  String get download_failed => 'Échec du téléchargement';

  @override
  String download_platform_detected(Object platform) {
    return 'Plateforme détectée : $platform';
  }

  @override
  String get download_paste_link => 'Coller un lien';

  @override
  String get download_resume_all => 'Reprendre tout';

  @override
  String get download_pause_all => 'Tout mettre en pause';

  @override
  String binary_info_title(Object name) {
    return '$name — Informations';
  }

  @override
  String binary_settings_title(Object name) {
    return '$name — Paramètres';
  }

  @override
  String get binary_source => 'Source';

  @override
  String get binary_source_bundled => 'Embarqué (intégré à l’APK)';

  @override
  String get binary_source_marketplace => 'Téléchargé depuis le marketplace';

  @override
  String get binary_native_path => 'Chemin natif (jniLibs)';

  @override
  String get binary_native_path_bundled => 'Chemin natif (embarqué)';

  @override
  String get binary_size => 'Taille';

  @override
  String get binary_size_unknown => 'inconnu';

  @override
  String get binary_unavailable => 'non disponible';

  @override
  String get binary_bundled_note =>
      'Ce binaire est intégré à l’application. Aucun téléchargement requis.\nIl sera mis à jour avec les futures versions de l’application.';

  @override
  String get binary_override_marketplace => 'Remplacement (marketplace)';

  @override
  String get binary_override_manual => 'Remplacement manuel';

  @override
  String get binary_override_note =>
      'Placez votre propre binaire à « Remplacement manuel » — il sera utilisé en priorité.';

  @override
  String get binary_uninstall_title => 'Désinstaller ?';

  @override
  String binary_uninstall_body(Object name) {
    return 'Supprimer $name de l’appareil ?';
  }

  @override
  String get binary_uninstall => 'Désinstaller';

  @override
  String get binary_badge_bundled => 'Embarqué';

  @override
  String get binary_badge_installed => 'installé';

  @override
  String binary_bundled_short(Object size) {
    return 'Intégré · $size';
  }

  @override
  String get binary_not_installed => 'Non installé';

  @override
  String get binary_reinstall => 'Réinstaller';

  @override
  String get binary_reinstall_update => 'Réinstaller / mettre à jour';

  @override
  String get binary_install => 'Installer';

  @override
  String get binary_installed_ok => 'Installé ✓';

  @override
  String get binary_uninstalled_ok => 'Désinstallé';

  @override
  String get binary_connecting => 'Connexion…';

  @override
  String get binary_extracting => 'Extraction…';

  @override
  String get binary_empty_download => 'Fichier téléchargé vide';

  @override
  String get binary_empty_zip => 'ZIP vide';

  @override
  String get binary_invalid_install => 'Installation invalide';

  @override
  String binary_error(Object error) {
    return 'Erreur : $error';
  }

  @override
  String get binary_redirect_no_location => 'Redirection sans Location';

  @override
  String binary_http_status(Object status) {
    return 'HTTP $status';
  }

  @override
  String get binary_architecture => 'Architecture CPU';

  @override
  String binary_detected(Object arch) {
    return 'Détecté : $arch';
  }

  @override
  String get binary_detecting => 'Détection en cours…';

  @override
  String get binary_recommended => 'Recommandé pour cet appareil';

  @override
  String get binary_reset_auto => 'Réinitialiser (auto)';

  @override
  String get download_resolving_link => 'Résolution du lien…';

  @override
  String download_done_path(Object path) {
    return 'Terminé → $path';
  }

  @override
  String error_generic(Object error) {
    return 'Erreur : $error';
  }

  @override
  String get download_paste_link_hint =>
      'Fichier direct (.mp4, .m3u8) ou page TikTok / Facebook / Instagram. Les pages sont résolues automatiquement.';

  @override
  String get download_paste => 'Coller';

  @override
  String get download_downloading => 'Téléchargement…';

  @override
  String get pause => 'Pause';

  @override
  String get music_word => 'Musique';

  @override
  String get binaries_aria2c_desc =>
      'Téléchargement HTTP/FTP/Magnet multi-segment haute performance.';

  @override
  String get binaries_zeus_desc =>
      'Runtime Python pour extraire TikTok, Facebook, Instagram… sans filigrane.';

  @override
  String get anime_word => 'Animés';

  @override
  String get novels_word => 'Novels';

  @override
  String get onboarding_tagline =>
      'Anime, manga, novels, musique,\nfilms, séries et jeux — au même endroit.';

  @override
  String get onboarding_next => 'Suivant';

  @override
  String get onboarding_start => 'Commencer';

  @override
  String get onboarding_continue => 'Continuer';

  @override
  String get onboarding_allow => 'Autoriser';

  @override
  String get onboarding_optional => 'OPTIONNEL';

  @override
  String get onboarding_watch_verb => 'Regarde.';

  @override
  String get onboarding_read_verb => 'Lis.';

  @override
  String get onboarding_listen_verb => 'Ecoute.';

  @override
  String get onboarding_all_verb => 'Tout.';

  @override
  String get onboarding_slogan_body =>
      'Un seul endroit pour tout ce\nque tu aimes.';

  @override
  String get onboarding_storage => 'Stockage';

  @override
  String get onboarding_storage_ios =>
      'Acces sandbox iOS — aucune action requise.';

  @override
  String get onboarding_storage_android =>
      'Autoriser « accès à tous les fichiers » pour les téléchargements et Smart Library.';

  @override
  String get onboarding_notifications => 'Notifications';

  @override
  String get onboarding_notifications_sub =>
      'Telechargements, mises a jour de la bibliotheque.';

  @override
  String get onboarding_install_apps => 'Installation d\'apps';

  @override
  String get onboarding_install_apps_sub =>
      'Installer les mises a jour APK directement depuis l\'app.';

  @override
  String get onboarding_overlay => 'Overlay / PiP';

  @override
  String get onboarding_overlay_sub =>
      'Afficher la video en flottant par-dessus d\'autres apps.';

  @override
  String get onboarding_battery => 'Pas de restriction batterie';

  @override
  String get onboarding_battery_sub =>
      'Empêche Android de tuer les téléchargements en arrière-plan (Doze, veille).';

  @override
  String get onboarding_device_language => 'Langue de l’appareil';

  @override
  String get onboarding_device_language_sub =>
      'Aucun choix manuel. La langue reste synchronisée avec le système.';

  @override
  String get onboarding_dubbing => 'Doublage et sous-titres';

  @override
  String get onboarding_dubbing_body =>
      'La langue audio et les sous-titres suivent automatiquement la langue détectée. Vous pourrez changer la piste pendant la lecture.';

  @override
  String get onboarding_audio_pref => 'Préférence audio';

  @override
  String get onboarding_audio_auto => 'Automatique';

  @override
  String get onboarding_audio_pref_sub =>
      'VF si disponible, sinon VO avec sous-titres.';

  @override
  String get onboarding_permissions_title => 'Autorisations';

  @override
  String get onboarding_permissions_body =>
      'Watchtower a besoin de quelques acces\npour fonctionner correctement.';

  @override
  String get onboarding_auto_detect => 'Détection automatique';

  @override
  String get onboarding_auto_detect_body =>
      'Watchtower suit la langue de votre appareil et choisit automatiquement le doublage le plus adapté.';

  @override
  String get reel_all => 'Tout';

  @override
  String get reel_empty => 'Aucun contenu';

  @override
  String get reel_popular_creators => 'Créateurs populaires';

  @override
  String reel_followers(Object count) {
    return '$count abonnés';
  }

  @override
  String get reel_follow => 'Suivre';

  @override
  String get reel_more_suffix => '…plus';

  @override
  String get reel_niche_for_you => 'Pour toi';

  @override
  String get reel_niche_just_boobs => 'Just Boobs';

  @override
  String get reel_niche_blowjobs => 'Blowjobs';

  @override
  String get reel_niche_thick_booty => 'Thick Booty';

  @override
  String get reel_niche_amateur_girls => 'Amateur Girls';

  @override
  String get reel_niche_real_couples => 'Real Couples';

  @override
  String get reel_niche_real_orgasms => 'Real Orgasms';

  @override
  String get reel_niche_curvy_chicks => 'Curvy Chicks';

  @override
  String get reel_niche_rough_sex => 'Rough Sex';

  @override
  String get reel_niche_legal_teens => 'Legal Teens';

  @override
  String get reel_niche_busty_asians => 'Busty Asians';

  @override
  String get reel_niche_goth_girls => 'Goth Girls';

  @override
  String get reel_niche_latinas => 'Latinas';

  @override
  String get creator_following => 'Suivis';

  @override
  String get creator_followers => 'Abonnés';

  @override
  String get creator_likes => 'J\'aime';

  @override
  String get creator_no_video => 'Aucune vidéo disponible';

  @override
  String get streaming_resume => 'Reprendre';

  @override
  String get streaming_replay => 'Revoir';

  @override
  String get streaming_watch_now => 'Voir maintenant';

  @override
  String get streaming_view_season => 'Voir la saison';

  @override
  String get watch_home_load_failed_retry => 'Chargement échoué · Réessayer';

  @override
  String get nav_hub_tooltip =>
      'Quand activé : Manga/Watch/Roman sont masqués derrière un seul bouton Hub sur le dock.';

  @override
  String get nav_hub_title => 'Navigation Hub sur mobile';

  @override
  String get nav_hub_subtitle =>
      'Regroupe Manga · Watch · Roman sous un bouton Hub';

  @override
  String get nav_hub_enabled =>
      'Hub activé → Manga, Watch et Roman sont désormais derrière le bouton Hub';

  @override
  String get nav_hub_disabled =>
      'Hub désactivé → Manga, Watch et Roman apparaissent séparément sur le dock';

  @override
  String get nav_merge_library_tooltip =>
      'Quand activé : un onglet Bibliothèque unifié apparaît sur le dock (tous les types sur une page).';

  @override
  String get nav_merge_library_title => 'Fusionner la bibliothèque';

  @override
  String get nav_merge_library_subtitle =>
      'Regroupe toutes les bibliothèques dans un seul onglet';

  @override
  String get nav_dock_items => 'Éléments du dock';

  @override
  String nav_item_hidden(Object name) {
    return '$name masqué du dock';
  }

  @override
  String nav_item_shown(Object name) {
    return '$name visible sur le dock';
  }

  @override
  String get nav_dock_style => 'Style du dock';

  @override
  String get nav_dock_mobile => 'Mobile';

  @override
  String get nav_dock_classic => 'Classique';

  @override
  String get nav_dock_classic_desc => 'Barre pleine largeur';

  @override
  String get nav_dock_classic_set =>
      'Style du dock : barre classique pleine largeur';

  @override
  String get nav_dock_immersive => 'Immersif';

  @override
  String get nav_dock_immersive_desc => 'Superposition en verre';

  @override
  String get nav_dock_immersive_set => 'Style du dock : dock immersif en verre';

  @override
  String get nav_dock_pc_tablet => 'PC / Tablette';

  @override
  String get nav_dock_pc_sidebar => 'Barre latérale PC';

  @override
  String get nav_dock_pc_sidebar_desc => 'Barre latérale';

  @override
  String get nav_dock_pc_sidebar_set =>
      'Barre latérale PC — navigation en barre latérale';

  @override
  String get nav_sidebar_side_tooltip =>
      'De quel côté se trouve la barre de navigation PC / TV.';

  @override
  String get nav_sidebar_side => 'Côté de la barre';

  @override
  String get nav_left => 'Gauche';

  @override
  String get nav_right => 'Droite';

  @override
  String get nav_sidebar_left => 'Barre à gauche';

  @override
  String get nav_sidebar_right => 'Barre à droite';

  @override
  String get nav_advanced_customisation => 'Personnalisation avancée';

  @override
  String get nav_icon_size => 'Taille des icônes';

  @override
  String get nav_icon_size_tooltip =>
      'Modifie la taille des icônes du dock. Affecte tous les éléments du dock.';

  @override
  String get nav_item_spacing => 'Espacement des éléments';

  @override
  String get nav_item_spacing_tooltip =>
      'Contrôle l\'écart horizontal entre chaque élément du dock. 0 = aucun écart, 16 = écart large.';

  @override
  String get nav_anim_speed => 'Vitesse d\'animation';

  @override
  String get nav_anim_speed_tooltip =>
      'Contrôle la vitesse des transitions du dock et des animations de sélection.';

  @override
  String nav_anim_speed_set(Object name) {
    return 'Vitesse d\'animation réglée sur $name';
  }

  @override
  String get nav_normal => 'Normale';

  @override
  String get nav_show_labels => 'Afficher les libellés';

  @override
  String get nav_show_labels_tooltip =>
      'Quand activé, des libellés apparaissent sous chaque icône du dock. Quand désactivé, icônes uniquement.';

  @override
  String get nav_labels_visible =>
      'Libellés visibles → texte affiché sous chaque icône du dock';

  @override
  String get nav_labels_hidden => 'Libellés masqués → mode icônes uniquement';

  @override
  String get nav_haptic => 'Retour haptique';

  @override
  String get nav_haptic_tooltip =>
      'Quand activé, le téléphone vibre légèrement quand vous changez d\'onglet du dock.';

  @override
  String get nav_haptic_enabled =>
      'Retour haptique activé → légère vibration au changement d\'onglet';

  @override
  String get nav_haptic_disabled => 'Retour haptique désactivé';

  @override
  String get anilist_open_webview => 'Ouvrir dans le navigateur';

  @override
  String get anilist_find_extensions => 'Chercher dans les extensions';

  @override
  String get anilist_share => 'Partager';

  @override
  String get anilist_report => 'Signaler';

  @override
  String get anilist_add_to_library => 'Ajouter à la bibliothèque';

  @override
  String get anilist_no_related => 'Aucun média lié';

  @override
  String get anilist_no_characters => 'Aucun personnage';

  @override
  String get anilist_no_staff => 'Aucune information sur l\'équipe';

  @override
  String get anilist_connect_reviews =>
      'Connectez-vous pour lire les critiques';

  @override
  String get anilist_reviews_hint =>
      'Les critiques AniList sont disponibles après avoir connecté votre compte AniList.';

  @override
  String get anilist_connect_threads =>
      'Connectez-vous pour voir les discussions';

  @override
  String get anilist_threads_hint =>
      'Rejoignez la discussion AniList après avoir connecté votre compte AniList.';

  @override
  String get anilist_no_recommendations => 'Aucune recommandation';

  @override
  String get anilist_no_watch_order => 'Aucun ordre de visionnage disponible';

  @override
  String get anilist_view_full_profile => 'Voir le profil complet sur AniList';

  @override
  String get anilist_connect => 'Se connecter à AniList';

  @override
  String get anilist_no_statistics => 'Aucune statistique disponible';

  @override
  String get anilist_no_activities => 'Aucune activité récente';

  @override
  String get anilist_total => 'Total';

  @override
  String get anilist_watched => 'Vus';

  @override
  String get anilist_remaining => 'Restants';

  @override
  String get anilist_type => 'Type';

  @override
  String get anilist_rating => 'Note';

  @override
  String get anilist_format => 'Format';

  @override
  String get anilist_status => 'Statut';

  @override
  String get anilist_popularity => 'Popularité';

  @override
  String get anilist_episodes => 'Épisodes';

  @override
  String get anilist_chapters => 'Chapitres';

  @override
  String get anilist_season => 'Saison';

  @override
  String get anilist_source => 'Source';

  @override
  String get anilist_mean_score => 'Score moyen';

  @override
  String get anilist_favourites => 'Favoris';

  @override
  String get anilist_duration => 'Durée';

  @override
  String get anilist_start_date => 'Date de début';

  @override
  String get anilist_end_date => 'Date de fin';

  @override
  String get anilist_studio => 'Studio';

  @override
  String get anilist_genres => 'Genres';

  @override
  String get anilist_relations => 'Relations';

  @override
  String get anilist_recommendations => 'Recommandations';

  @override
  String get anilist_global => 'Global';

  @override
  String get anilist_following => 'Suivis';

  @override
  String get anilist_self => 'Moi';

  @override
  String get anilist_score_distribution => 'Distribution des scores';

  @override
  String get anilist_status_distribution => 'Distribution des statuts';

  @override
  String get anilist_episodes_anime_only =>
      'Les données d\'épisodes ne sont disponibles que pour les animes';

  @override
  String anilist_episodes_load_failed(Object error) {
    return 'Impossible de charger les épisodes : $error';
  }

  @override
  String get anilist_no_episodes =>
      'Aucune donnée d\'épisode disponible pour le moment';

  @override
  String get anilist_episode_filters => 'Filtres d\'épisodes';

  @override
  String get anilist_regular_episodes => 'Épisodes normaux';

  @override
  String get anilist_include_specials => 'Inclure les spéciaux';

  @override
  String get anilist_episodes_with_synopsis => 'Épisodes avec synopsis';

  @override
  String get anilist_watch => 'Regarder';

  @override
  String get anilist_local_library => 'Bibliothèque locale';

  @override
  String get anilist_local_library_hint =>
      'Lire depuis les fichiers déjà dans votre bibliothèque';

  @override
  String get anilist_extensions_online => 'Extensions — En ligne';

  @override
  String get anilist_extensions_online_hint =>
      'Recherche intelligente via vos sources d\'anime installées';

  @override
  String get anilist_manual_url => 'URL manuelle';

  @override
  String get anilist_manual_url_hint =>
      'Collez un lien de flux direct à regarder';

  @override
  String get anilist_tab_overview => 'Aperçu';

  @override
  String get anilist_tab_episodes => 'Épisodes';

  @override
  String get anilist_tab_related => 'Liés';

  @override
  String get anilist_tab_characters => 'Personnages';

  @override
  String get anilist_tab_staff => 'Équipe';

  @override
  String get anilist_tab_reviews => 'Critiques';

  @override
  String get anilist_tab_threads => 'Discussions';

  @override
  String get anilist_tab_following => 'Suivis';

  @override
  String get anilist_tab_activities => 'Activités';

  @override
  String get anilist_tab_recommendations => 'Recommandations';

  @override
  String get anilist_tab_statistics => 'Statistiques';

  @override
  String get anilist_tab_watch_order => 'Ordre de visionnage';

  @override
  String get common_see_all => 'Tout >';

  @override
  String get anime_feed_featured => 'À la une';

  @override
  String get anime_feed_explore_world => 'Explorer le monde';

  @override
  String get anime_feed_top10 => 'Top 10 Anime';

  @override
  String get anime_feed_top10_subtitle => 'Les mieux notés sur AniList';

  @override
  String get anime_feed_top_anime => 'Top Anime';

  @override
  String get anime_feed_explore_tags => 'Explorer par tags';

  @override
  String get anime_feed_discover => 'À découvrir';

  @override
  String get anime_feed_anime_movies => 'Films anime';

  @override
  String get anime_feed_trending => 'Tendances';

  @override
  String get anime_feed_collections => 'Collections à découvrir';

  @override
  String get anime_feed_anime_collections => 'Collections anime';

  @override
  String get anime_feed_franchises => 'Franchises cultes';

  @override
  String get anime_feed_anime_franchises => 'Franchises anime';

  @override
  String get anime_feed_featured_studio => 'Studio en vedette';

  @override
  String get anime_feed_popular_studios => 'Studios populaires';

  @override
  String get anime_feed_featured_genres => 'Genres en vedette';

  @override
  String get anime_feed_genres => 'Genres';

  @override
  String get anime_feed_catalogue => 'Catalogue anime';

  @override
  String get anime_feed_popular_anime => 'Anime populaires';

  @override
  String get discover_row_trending_manga => 'Manga tendance';

  @override
  String get discover_row_popular_manga => 'Manga populaires';

  @override
  String get discover_row_origins => 'Origines';

  @override
  String get discover_row_genres => 'Genres';

  @override
  String get discover_row_trending_manhwa => 'Manhwa tendance';

  @override
  String get discover_row_trending_manhua => 'Manhua tendance';

  @override
  String get discover_row_highly_rated => 'Terminés les mieux notés';

  @override
  String get discover_row_top_rated => 'Les mieux notés';

  @override
  String get discover_row_action => 'Action';

  @override
  String get discover_row_romance => 'Romance';

  @override
  String get discover_row_fantasy => 'Fantastique';

  @override
  String get discover_row_slice_of_life => 'Tranche de vie';

  @override
  String get discover_row_trending_novels => 'Light novels tendance';

  @override
  String get discover_row_popular_novels => 'Romans populaires';

  @override
  String get game_install_hint =>
      'Installez des extensions de jeux pour parcourir et télécharger des ROMs depuis des sites comme RomsFun, Vimm\'s Lair, et plus.';

  @override
  String get game_feature_download_title => 'Télécharger des ROMs';

  @override
  String get game_feature_download_subtitle =>
      'PSP · PS2 · GBA · SNES · N64 et plus';

  @override
  String get game_feature_emulators_title => 'Lancer des émulateurs';

  @override
  String get game_feature_emulators_subtitle =>
      'S\'intègre aux émulateurs installés';

  @override
  String get game_feature_track_title => 'Suivez vos jeux';

  @override
  String get game_feature_track_subtitle =>
      'Marquez comme joué, en cours ou souhaité';

  @override
  String get game_browse_extensions => 'Parcourir les extensions de jeux';

  @override
  String game_platform_games(Object name) {
    return 'Jeux $name';
  }

  @override
  String get yes => 'Oui';

  @override
  String get no => 'Non';

  @override
  String get unavailable => 'Indisponible';

  @override
  String get common_select => 'Sélectionner';

  @override
  String get common_ascending => 'Croissant';

  @override
  String get common_descending => 'Décroissant';

  @override
  String get auto_backup_title => 'Sauvegarde automatique';

  @override
  String get auto_backup_subtitle =>
      'Enregistre régulièrement la bibliothèque, les réglages, les extensions et le cache dans un dossier qui survit à la désinstallation.';

  @override
  String get auto_backup_location => 'Emplacement de la sauvegarde';

  @override
  String get auto_backup_copy_path => 'Copier le chemin';

  @override
  String get auto_backup_path_copied => 'Chemin copié.';

  @override
  String get auto_backup_last => 'Dernière sauvegarde';

  @override
  String get auto_backup_on_disk => 'Sauvegarde présente sur le disque';

  @override
  String get auto_backup_now => 'Sauvegarder maintenant';

  @override
  String get auto_backup_restore => 'Restaurer';

  @override
  String get auto_backup_done => 'Sauvegarde effectuée.';

  @override
  String get auto_backup_restored =>
      'Sauvegarde restaurée. Redémarrez l\'application pour recharger la base.';

  @override
  String get auto_backup_none => 'Aucune sauvegarde à restaurer.';

  @override
  String get never => 'Jamais';

  @override
  String get queue_src => 'Src';

  @override
  String get recommendations_title => 'Recommandations';

  @override
  String get recommendations_algorithm => 'Algorithme';

  @override
  String get recommendations_algo_content_title => 'Filtrage par contenu';

  @override
  String get recommendations_algo_content_subtitle =>
      'Compare directement le genre, les thèmes et le synopsis. Rapide et hors ligne.';

  @override
  String get recommendations_algo_collaborative_title =>
      'Filtrage collaboratif';

  @override
  String get recommendations_algo_collaborative_subtitle =>
      'Recommande d\'après ce qu\'ont aimé des utilisateurs similaires. Nécessite le réseau.';

  @override
  String get recommendations_algo_hybrid_title => 'Hybride';

  @override
  String get recommendations_algo_hybrid_subtitle =>
      'Combine le filtrage par contenu et collaboratif pour une meilleure précision.';

  @override
  String get recommendations_weights_hint =>
      'Ajustez l\'influence de chaque facteur sur les recommandations.';

  @override
  String get extension_cookies_title => 'Cookies des extensions';

  @override
  String get extension_cookies_refresh => 'Actualiser';

  @override
  String get extension_cookies_paste => 'Coller depuis le presse-papiers';

  @override
  String extension_cookies_deleted(Object host) {
    return 'Cookie supprimé pour $host';
  }

  @override
  String get common_classification => 'Classification';

  @override
  String get log_viewer_date_on => 'Date · Activée';

  @override
  String get log_viewer_date_off => 'Date · Désactivée';

  @override
  String get log_viewer_collapse => 'Réduire';

  @override
  String get log_viewer_errors_only => 'Erreurs / avertissements uniquement';

  @override
  String get novel_theme_dark => 'Sombre';

  @override
  String get novel_theme_light => 'Clair';

  @override
  String get novel_theme_sepia => 'Sépia';

  @override
  String get novel_padding => 'Marge intérieure';

  @override
  String novel_search_in_source(Object name) {
    return 'Rechercher dans $name…';
  }

  @override
  String get novel_the_source => 'la source';

  @override
  String get novel_popular => 'Populaires';

  @override
  String get novel_recent => 'Récents';

  @override
  String get novel_latest_chapters => 'Derniers chapitres';

  @override
  String get novel_explore_catalogue => 'Explorer le catalogue';

  @override
  String get novel_search_hint => 'Chercher un roman…';

  @override
  String tmdb_vote_count(Object count) {
    return '$count avis';
  }

  @override
  String get tmdb_watch => 'Regarder';

  @override
  String get tmdb_wallpapers => 'Fonds d\'écran';

  @override
  String get tmdb_cast_unavailable => 'Acteurs indisponibles.';

  @override
  String get schedule_anime_hidden => 'Bibliothèque anime masquée';

  @override
  String get schedule_week_start => 'Début de semaine';

  @override
  String get schedule_monday => 'Lundi';

  @override
  String get schedule_sunday => 'Dimanche';

  @override
  String get schedule_status => 'Statut';

  @override
  String get schedule_paused => 'En pause';

  @override
  String get schedule_mark_watched => 'Indiquer les épisodes vus';

  @override
  String get schedule_disable_transitions =>
      'Désactiver les transitions d\'image';

  @override
  String schedule_error(Object error) {
    return 'Erreur : $error';
  }

  @override
  String get schedule_empty => 'Aucune sortie ce mois-ci';

  @override
  String get nav_merge_library_enabled =>
      'Fusion de la bibliothèque activée → bibliothèques regroupées';

  @override
  String get nav_merge_library_disabled =>
      'Fusion de la bibliothèque désactivée → bibliothèques séparées';

  @override
  String get nav_fast => 'Rapide';

  @override
  String get tmdb_cast_and_crew => 'Distribution et équipe';

  @override
  String get tmdb_crew => 'Équipe';

  @override
  String get tmdb_about => 'À propos';

  @override
  String get tmdb_no_description => 'Aucune description disponible.';

  @override
  String get tmdb_author => 'Auteur';

  @override
  String get tmdb_artist => 'Dessinateur';

  @override
  String get tmdb_tags => 'Tags';

  @override
  String get tmdb_biography => 'Biographie';

  @override
  String get tmdb_images => 'Images';

  @override
  String get tmdb_social_links => 'Réseaux sociaux';

  @override
  String get tmdb_x => 'X';

  @override
  String get tmdb_website => 'Site web';

  @override
  String get tmdb_no_link => 'Aucun lien disponible.';

  @override
  String get tmdb_no_info => 'Aucune information disponible.';

  @override
  String get similar_best_matches => 'Meilleures correspondances';

  @override
  String get similar_sort_title => 'Titre (A-Z)';

  @override
  String get similar_load_failed =>
      'Impossible de charger les titres similaires.';

  @override
  String get manage_categories => 'Gérer les catégories';

  @override
  String library_entries_count(Object count) {
    return '$count entrées';
  }

  @override
  String library_reading_count(Object count) {
    return '$count en cours';
  }

  @override
  String get theme_system => 'Système';

  @override
  String get torrent_address => 'Adresse TorrServer';

  @override
  String get torrent_streaming => 'Lecture en continu';

  @override
  String smart_scan_failed(Object error) {
    return 'Échec du scan : $error';
  }

  @override
  String get smart_scan_notif_starting => 'Analyse de l’appareil…';

  @override
  String smart_scan_notif_discovering(int discovered) {
    return '$discovered fichiers trouvés…';
  }

  @override
  String smart_scan_notif_progress_percent(
    int percent,
    int processed,
    int total,
  ) {
    return '$percent % · $processed/$total fichiers indexés';
  }

  @override
  String smart_scan_notif_progress(int discovered, int analyzed) {
    return '$discovered fichiers trouvés · $analyzed indexés';
  }

  @override
  String smart_scan_notif_summary(int analyzed, int resolved, int unmatched) {
    return '$analyzed indexés · $resolved identifiés · $unmatched à vérifier';
  }

  @override
  String smart_scan_notif_summary_body(
    int discovered,
    int analyzed,
    int resolved,
    int unmatched,
  ) {
    return '$discovered fichiers trouvés, $analyzed indexés. $resolved reconnus dans le catalogue, $unmatched à vérifier.';
  }

  @override
  String smart_scan_notif_done(String title) {
    return '$title — analyse terminée';
  }

  @override
  String smart_scan_notif_failed(String title) {
    return '$title — échec de l’analyse';
  }

  @override
  String smart_index_unreadable(Object error) {
    return 'Index illisible : $error';
  }

  @override
  String get smart_search_changes => 'Rechercher des changements';

  @override
  String get smart_verify_storage => 'Vérifier tout le stockage';

  @override
  String get update_install_now => 'Installer maintenant';

  @override
  String get update_close => 'Fermer';

  @override
  String get update_continue_background => 'Continuer en arrière-plan';

  @override
  String get update_cancel_download => 'Annuler le téléchargement';

  @override
  String get update_not_now => 'Pas maintenant';

  @override
  String get discover_change_extension => 'Changer d\'extension';

  @override
  String get about_link_github => 'GitHub';

  @override
  String get about_link_discord => 'Discord';

  @override
  String get about_link_email => 'E-mail';

  @override
  String get about_feature_http_ftp => 'HTTP / FTP';

  @override
  String get about_feature_bittorrent => 'BitTorrent';

  @override
  String get about_feature_magnet => 'Magnet';

  @override
  String get silent_install_active_title => 'Installation automatique active';

  @override
  String get silent_install_active_body =>
      'La configuration est déjà effectuée.\n\nLes mises à jour de Watchtower s\'installent automatiquement en arrière-plan.';

  @override
  String get silent_install_shizuku_title => 'Shizuku requis';

  @override
  String get silent_install_shizuku_body =>
      'Shizuku n\'est pas démarré.\n\n1. Installez Shizuku depuis le Play Store.\n2. Activez-le via le débogage sans fil (ADB).\n3. Revenez ici et appuyez à nouveau.';

  @override
  String get silent_install_setup_title => 'Configuration unique';

  @override
  String get silent_install_setup_body =>
      'Watchtower va demander la permission à Shizuku pour s\'accorder le droit d\'installer des paquets.\n\nCette étape n\'est nécessaire qu\'une seule fois.';

  @override
  String get silent_install_continue => 'Continuer';

  @override
  String get silent_install_enabled_title => 'Installation automatique activée';

  @override
  String get silent_install_enabled_body =>
      'Parfait ! Les prochaines mises à jour de Watchtower s\'installeront automatiquement en arrière-plan.\n\nShizuku n\'est plus nécessaire.';

  @override
  String get silent_install_understood => 'Compris';

  @override
  String get tmdb_facebook => 'Facebook';

  @override
  String get tmdb_instagram => 'Instagram';

  @override
  String get tmdb_imdb => 'IMDb';

  @override
  String get media_badge_video_language => 'Langue de la vidéo';

  @override
  String get media_badge_video_language_desc =>
      'Drapeau du pays associé à la langue publiée.';

  @override
  String get media_badge_censorship => 'Censure';

  @override
  String get media_badge_censorship_desc =>
      'Indique si la vidéo est censurée, non censurée ou fuie.';

  @override
  String get media_badge_subtitles => 'Sous-titres';

  @override
  String get media_badge_subtitles_desc =>
      'Drapeau de la langue des sous-titres disponibles.';

  @override
  String get media_badge_dubbing => 'Doublage';

  @override
  String get media_badge_dubbing_desc =>
      'Drapeau de la langue du doublage disponible.';

  @override
  String get media_top10_week => 'Top 10 cette semaine';

  @override
  String get browse_all => 'Tous';

  @override
  String get browse_diag_nsfw => 'NSFW';

  @override
  String get browse_diag_ok => 'OK';

  @override
  String get queue_total => 'Total';

  @override
  String get manga_stat_followers => 'Abonnés';

  @override
  String get manga_stat_titles => 'Titres';

  @override
  String get manga_stat_staff => 'Équipe';

  @override
  String get download_link_empty => 'Lien vide';

  @override
  String get download_link_empty_file => 'Fichier vide';

  @override
  String download_link_http_error(Object code) {
    return 'HTTP $code';
  }

  @override
  String download_link_failed_detail(Object detail) {
    return 'Échec du téléchargement : $detail';
  }

  @override
  String get browse_source_pref_default_quality => 'Qualité vidéo par défaut';

  @override
  String get browse_source_pref_default_quality_summary =>
      'Priorité utilisée quand plusieurs qualités sont disponibles.';

  @override
  String get browse_source_pref_fallback_quality => 'Qualité de secours';

  @override
  String get browse_source_pref_fallback_quality_summary =>
      'Choix appliqué si la qualité demandée est indisponible.';

  @override
  String get browse_source_pref_languages => 'Langues préférées';

  @override
  String get browse_source_pref_languages_summary =>
      'Sélectionnez une ou plusieurs langues proposées par la source.';

  @override
  String get browse_source_pref_keep_session => 'Conserver la connexion';

  @override
  String get browse_source_pref_keep_session_summary =>
      'Garder la session et les cookies pour les requêtes et le WebView.';

  @override
  String get browse_source_pref_quality_higher =>
      'Qualité immédiatement supérieure';

  @override
  String get browse_source_pref_quality_lower =>
      'Qualité immédiatement inférieure';

  @override
  String get browse_source_pref_all_languages => 'Toutes les langues';

  @override
  String get discover_origin_japan => 'Manga (JP)';

  @override
  String get discover_origin_korea => 'Manhwa (KR)';

  @override
  String get discover_origin_china => 'Manhua (CN)';

  @override
  String get discover_origin_webtoon => 'Webtoon';

  @override
  String get gallery_pick_component => 'Choisir un composant';

  @override
  String get gallery_reset_filters => 'Réinitialiser les filtres';

  @override
  String get gallery_close => 'Fermer la galerie';

  @override
  String get gallery_tab_cards => 'Cartes';

  @override
  String get gallery_tab_sections => 'Sections';

  @override
  String get gallery_clear_search => 'Effacer la recherche';

  @override
  String get gallery_filter_by_section => 'Filtrer par section';

  @override
  String get gallery_all_sections => 'Toutes les sections';

  @override
  String get gallery_result => 'Résultat';

  @override
  String get gallery_skeleton => 'Skeleton';

  @override
  String get gallery_use_component => 'Utiliser ce composant';

  @override
  String gallery_click_to_copy(Object name) {
    return 'Cliquer pour copier $name';
  }

  @override
  String get gallery_component_detail =>
      'Détail du composant et de ses paramètres';

  @override
  String get offline_no_connection => 'Pas de connexion Internet';

  @override
  String get offline_chapter_unavailable =>
      'Les pages de ce chapitre ne sont pas disponibles hors ligne. Reconnectez-vous pour les charger.';

  @override
  String offline_connect_for(Object title) {
    return 'Connectez-vous à Internet pour charger $title.';
  }

  @override
  String media_hub_temporarily_unavailable(Object title) {
    return '$title est temporairement indisponible';
  }

  @override
  String get media_watch_live => 'Regarder en direct';

  @override
  String get media_live_news => 'Actualités en direct';

  @override
  String get media_science_space => 'Science et espace';

  @override
  String get media_queue_canceling => 'Annulation…';

  @override
  String get media_queue_paused => 'Mise en file en pause';

  @override
  String get media_queue_queuing => 'Mise en file d’attente';

  @override
  String media_queue_added_count(Object count) {
    return '$count ajoutées';
  }

  @override
  String get media_format_tv_short => 'Court';

  @override
  String get media_format_special => 'Spécial';

  @override
  String get media_format_one_shot => '1-shot';

  @override
  String schedule_episode_count(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '1 épisode',
    );
    return '$_temp0';
  }

  @override
  String get profile_title => 'Moi';

  @override
  String get profile_anonymous_title => 'Compte anonyme';

  @override
  String get profile_anonymous_subtitle =>
      'Utilisez Watchtower sans compte. Vos préférences restent sur cet appareil.';

  @override
  String get profile_insights => 'Statistiques de visionnage';

  @override
  String get profile_insights_subtitle =>
      'Suivez vos habitudes de lecture et de visionnage';

  @override
  String get profile_server => 'État du serveur';

  @override
  String get profile_server_message =>
      'Les services TMDB et les sources sont vérifiés à la demande.';

  @override
  String get profile_share_message =>
      'Découvrez Watchtower, votre bibliothèque de contenus.';

  @override
  String get profile_account_message =>
      'La gestion de compte en ligne n’est pas activée dans cette version de Watchtower. Vous pouvez continuer avec le profil local et les réglages de l’application.';

  @override
  String get library_classification_unavailable =>
      'Bientôt disponible — aucune métadonnée de classification n’est encore associée aux entrées de la bibliothèque.';

  @override
  String get library_grid_auto => 'Auto';

  @override
  String get library_rating_safe => 'Safe';

  @override
  String get library_rating_suggestive => 'Suggéré';

  @override
  String get library_no_source_detected =>
      'Aucune source détectée dans cette bibliothèque.';

  @override
  String get library_no_category_created => 'Aucune catégorie créée.';

  @override
  String get common_grid => 'Grille';

  @override
  String get notifications_partially_unavailable =>
      'Certaines notifications sont momentanément indisponibles.';

  @override
  String get notifications_source_missing_after_install =>
      'La source installée est introuvable après téléchargement.';

  @override
  String get notifications_layout_not_installed =>
      'Le layout UI n’a pas été installé.';

  @override
  String get onboarding_dependencies_title => 'Dépendances';

  @override
  String get onboarding_dependencies_body =>
      'L’application garde son APK léger. Les composants optionnels s’installent après l’installation et peuvent être reportés.';

  @override
  String get smart_tmdb_unavailable =>
      'Les métadonnées TMDB sont indisponibles ; AniList reste utilisé.';

  @override
  String get smart_scanning_storage => 'Analyse du stockage…';

  @override
  String get smart_no_media_indexed => 'Aucun média indexé pour le moment';

  @override
  String get smart_no_storage_root =>
      'Aucun emplacement de stockage accessible n\'a été trouvé.';

  @override
  String get smart_to_review => 'À vérifier';

  @override
  String smart_work_episodes(Object count, Object title) {
    return '$title · $count épisodes';
  }

  @override
  String get anime_country_jp => 'Japon';

  @override
  String get anime_country_cn => 'Chine';

  @override
  String get anime_country_kr => 'Corée du Sud';

  @override
  String get anime_country_tw => 'Taïwan';

  @override
  String get anime_country_us => 'États-Unis';

  @override
  String get anime_country_fr => 'France';

  @override
  String get anime_country_gb => 'Royaume-Uni';

  @override
  String get anime_country_de => 'Allemagne';

  @override
  String get anime_country_ca => 'Canada';

  @override
  String get anime_country_ru => 'Russie';

  @override
  String get anime_country_it => 'Italie';

  @override
  String get anime_country_es => 'Espagne';

  @override
  String get anime_country_sg => 'Singapour';

  @override
  String get anime_country_hk => 'Hong Kong';

  @override
  String get anime_country_th => 'Thaïlande';

  @override
  String get anime_country_au => 'Australie';

  @override
  String get anime_country_in => 'Inde';

  @override
  String get anime_country_ph => 'Philippines';

  @override
  String get anime_country_br => 'Brésil';

  @override
  String get anime_country_mx => 'Mexique';

  @override
  String get anime_country_id => 'Indonésie';

  @override
  String get anime_country_vn => 'Vietnam';

  @override
  String get anime_country_my => 'Malaisie';

  @override
  String get anime_country_nz => 'Nouvelle-Zélande';

  @override
  String get anime_country_be => 'Belgique';

  @override
  String get anime_country_nl => 'Pays-Bas';

  @override
  String get anime_country_pl => 'Pologne';

  @override
  String get anime_country_se => 'Suède';

  @override
  String get anime_country_no => 'Norvège';

  @override
  String get anime_country_fi => 'Finlande';

  @override
  String get anime_country_ie => 'Irlande';

  @override
  String get anime_country_za => 'Afrique du Sud';

  @override
  String get anime_country_eg => 'Égypte';

  @override
  String get anime_country_ar => 'Argentine';

  @override
  String anime_directory_load_failed(Object error) {
    return 'Impossible de charger ce catalogue : $error';
  }

  @override
  String get anime_directory_empty => 'Aucun élément disponible.';

  @override
  String smart_scanning_storage_count(Object count) {
    return 'Analyse du stockage · $count fichiers';
  }

  @override
  String smart_scanning_storage_percent(Object percent) {
    return 'Analyse du stockage · $percent %';
  }

  @override
  String get smart_library_watch_title => 'Smart Library Watch';

  @override
  String get smart_library_manga_title => 'Smart Library Manga';

  @override
  String get smart_library_music_title => 'Smart Library Music';

  @override
  String get smart_filter_albums => 'Albums';

  @override
  String get smart_filter_social => 'Réseaux';

  @override
  String get smart_filter_singles => 'Singles';

  @override
  String get smart_edit_entry => 'Modifier l\'entrée';

  @override
  String get smart_edit_title => 'Titre';

  @override
  String get smart_edit_kind => 'Type';

  @override
  String get smart_edit_season => 'Saison';

  @override
  String get smart_edit_episode => 'Épisode';

  @override
  String get smart_edit_artist => 'Artiste';

  @override
  String get smart_edit_album => 'Album';

  @override
  String get smart_edit_save => 'Enregistrer';

  @override
  String get smart_edit_cancel => 'Annuler';

  @override
  String get smart_edit_saved => 'Entrée mise à jour';

  @override
  String get smart_requery => 'Rechercher à nouveau';

  @override
  String get smart_requery_running => 'Recherche dans le catalogue…';

  @override
  String smart_requery_found(Object title) {
    return 'Correspondance trouvée : $title';
  }

  @override
  String get smart_requery_none =>
      'Aucune correspondance. Vous pouvez remplir les champs à la main.';

  @override
  String smart_requery_failed(Object error) {
    return 'Échec de la recherche : $error';
  }

  @override
  String get smart_search_catalogue => 'Chercher dans le catalogue';

  @override
  String get smart_search_hint => 'Titre ou artiste à rechercher';

  @override
  String get smart_search_running => 'Recherche…';

  @override
  String get smart_search_none => 'Aucun résultat pour ce nom.';

  @override
  String smart_search_failed(String error) {
    return 'Échec de la recherche : $error';
  }

  @override
  String get smart_search_apply => 'Utiliser ce résultat';

  @override
  String get smart_search_use_title => 'Chercher ce nom';

  @override
  String get smart_edit_title_hint =>
      'Saisissez le vrai nom, puis cherchez dans le catalogue';

  @override
  String get smart_rename => 'Renommer';

  @override
  String get smart_rename_preview => 'Renommer en';

  @override
  String get smart_rename_apply => 'Renommer';

  @override
  String get smart_rename_done => 'Fichier renommé';

  @override
  String smart_rename_failed(Object reason) {
    return 'Échec du renommage : $reason';
  }

  @override
  String get smart_rename_not_needed => 'Déjà correctement nommé';

  @override
  String smart_track_count(Object count) {
    return '$count pistes';
  }

  @override
  String smart_missing_episodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count manquants',
      one: '1 manquant',
    );
    return '$_temp0';
  }

  @override
  String get smart_rename_all => 'Renommer tous les fichiers';

  @override
  String smart_rename_all_done(int renamed, int blocked) {
    return '$renamed renommés, $blocked ignorés';
  }

  @override
  String get smart_unknown_help =>
      'Cette entrée n\'a pas pu être classée. Modifiez-la ou relancez la recherche.';

  @override
  String get appearance_ui_subtitle =>
      'Carousel, flou, animations et effets visuels';

  @override
  String get extension_repositories_subtitle =>
      'Gérer les URL des dépôts Watch, Manga & Novel';

  @override
  String get data_storage_subtitle =>
      'Bibliothèque, réglages et cache — géré depuis les Paramètres';

  @override
  String get manage_categories_subtitle =>
      'Retirez les onglets dont vous n’avez plus besoin.\nLes titres restent dans votre bibliothèque.';

  @override
  String get media_info_pending =>
      'Les informations apparaîtront\nlorsqu’elles seront disponibles.';

  @override
  String get common_preview => 'Aperçu';

  @override
  String get video_preview_unavailable =>
      'L’aperçu vidéo n’est pas disponible sur cette plateforme.';

  @override
  String get manga_chapter_input_hint => 'Ex : 142, 100-110…';

  @override
  String get catalog_bulk_enqueue => 'Mettre en file d’attente';

  @override
  String get diag_video_preview_web_unavailable =>
      'Prévisualisation vidéo non disponible sur web.';

  @override
  String get extension_repositories => 'Dépôts d’extensions';

  @override
  String get reader_volume_buttons_title => 'Navigation par boutons de volume';

  @override
  String get anime_resolve_preparing => 'Préparation de la recherche…';

  @override
  String get anime_resolve_reading =>
      'Lecture des titres et de la date de référence…';

  @override
  String anime_resolve_searching(Object count) {
    return 'Recherche silencieuse dans $count extension(s)…';
  }

  @override
  String get anime_resolve_no_active_extension =>
      'Aucune extension anime active à interroger';

  @override
  String get anime_resolve_checking_streams =>
      'Épisode confirmé · vérification des flux disponibles…';

  @override
  String get anime_resolve_no_reliable_source =>
      'Aucune source fiable trouvée pour cet épisode';

  @override
  String anime_resolve_sources_verified(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources vérifiées',
      one: '$count source vérifiée',
    );
    return '$_temp0';
  }

  @override
  String get anime_resolve_hint =>
      'Les résultats bruts des extensions restent masqués. La page vérifie le titre, le format et le numéro d’épisode avant d’afficher une source.';

  @override
  String get anime_resolve_none_active => 'Aucune extension anime active';

  @override
  String get anime_resolve_none_reliable =>
      'Aucune source fiable pour cet épisode';

  @override
  String get anime_resolve_install_hint =>
      'Installe ou active une extension anime, puis relance la recherche.';

  @override
  String anime_resolve_failed_sources(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions n’ont pas répondu.',
      one: '$count extension n’a pas répondu.',
    );
    return '$_temp0 Vérifie aussi les variantes de titre et le numéro d’épisode.';
  }

  @override
  String get anime_resolve_no_match =>
      'Aucun résultat ne correspond assez au titre et à l’épisode sélectionnés. Essaie une autre extension anime.';

  @override
  String get anime_resolve_no_stream =>
      'Épisode trouvé, mais aucun flux vidéo n’a été renvoyé.';

  @override
  String get anime_resolve_episode_confirmed => 'Épisode confirmé';

  @override
  String get anime_resolve_exact => 'Exact';

  @override
  String get anime_resolve_probable => 'Probable';

  @override
  String anime_resolve_year_detected(Object year) {
    return 'Année détectée dans le titre de la source : $year';
  }

  @override
  String anime_resolve_confirmed_progress(
    Object count,
    Object scanned,
    Object total,
  ) {
    return '$scanned / $total extensions · $count épisode(s) confirmé(s)';
  }

  @override
  String app_version_beta(Object version) {
    return 'v$version · Bêta';
  }

  @override
  String library_items_percent(Object count, Object percent) {
    return '$count éléments · $percent%';
  }

  @override
  String get browse_create_next_code_editor => 'Suivant — Éditeur de code';

  @override
  String get browse_create_fill_required =>
      'Remplis le nom, la langue, l’URL de base et l’icône pour continuer.';

  @override
  String get browse_create_info_banner =>
      'Configure les métadonnées, puis passe à l’éditeur de code pour implémenter la logique.';

  @override
  String get common_search_hint => 'Rechercher…';

  @override
  String watch_trailer(Object name) {
    return 'Bande-annonce · $name';
  }

  @override
  String log_live_title(Object count) {
    return 'Journaux en direct · $count';
  }

  @override
  String get log_none =>
      'Aucun log pour l’instant.\nLance une lecture ou un téléchargement.';

  @override
  String get download_in_app => 'Télécharger dans l’application';

  @override
  String get download_open_external =>
      'Ouvrir dans un gestionnaire de téléchargement externe';

  @override
  String get download_connection_lost_resume =>
      'Connexion perdue — reprise automatique dès le retour du réseau';

  @override
  String get download_install_permission_denied =>
      'Permission d’installation refusée. Activez-la dans les paramètres système.';

  @override
  String get browse_diag_source_default => 'Source 1';

  @override
  String diag_tap_to_play(Object quality) {
    return '$quality — Toucher pour lire';
  }

  @override
  String watch_order_meta(
    Object episodes,
    Object period,
    Object score,
    Object type,
    Object voters,
  ) {
    return '$period | $type | $episodes épisodes | ★$score ($voters)';
  }

  @override
  String manga_rank_trending(Object rank) {
    return '#$rank · Tendance';
  }

  @override
  String anime_episode_label(Object number, Object title) {
    return 'ÉP $number · $title';
  }

  @override
  String get categories_empty_title => 'Aucune catégorie pour le moment';

  @override
  String get categories_empty_subtitle =>
      'Crée une catégorie pour organiser ta bibliothèque.';

  @override
  String get library_menu_activity => 'Activité';

  @override
  String get library_menu_maintenance => 'Maintenance';

  @override
  String get library_display_mode_hint =>
      'Compact = vignettes plus courtes, Confortable = vignettes plus hautes avec le titre visible.';

  @override
  String get library_clear_image_cache => 'Vider le cache des images';

  @override
  String get library_clear_image_cache_desc =>
      'Libère l’espace occupé par les couvertures et les pages déjà lues';

  @override
  String get library_restore_defaults => 'Rétablir les réglages par défaut';

  @override
  String get library_swipe_copy_link => 'Copier le lien';

  @override
  String get library_swipe_remove_from_library => 'Retirer de la bibliothèque';

  @override
  String get library_swipe_mark_unread => 'Marquer comme non lu';

  @override
  String get library_delete_storage_hint =>
      'Supprime les fichiers téléchargés de l\'appareil';

  @override
  String get library_delete_library_hint =>
      'Retire la série de la bibliothèque';

  @override
  String get library_show_provider_badge => 'Afficher le badge du fournisseur';

  @override
  String get settings_purge_missing_downloads =>
      'Nettoyer les téléchargements cassés';

  @override
  String get settings_purge_missing_downloads_desc =>
      'Supprime les entrées de téléchargement dont les fichiers ne sont plus sur l\'appareil';

  @override
  String settings_purged_downloads(String count) {
    return 'Nettoyés : $count';
  }

  @override
  String get chapter_sheet_sort_source => 'Ordre de la source';

  @override
  String get chapter_sheet_sort_newest => 'Plus récent d\'abord';

  @override
  String get chapter_sheet_sort_oldest => 'Plus ancien d\'abord';

  @override
  String get chapter_sheet_sort_alpha => 'A–Z';

  @override
  String get restore_notif_channel => 'Restauration';

  @override
  String get restore_notif_channel_desc =>
      'Progression de la restauration d’une sauvegarde';

  @override
  String get restore_notif_title => 'Restauration en cours';

  @override
  String get restore_phase_reading => 'Lecture du fichier…';

  @override
  String get restore_phase_parsing => 'Analyse de la sauvegarde…';

  @override
  String get restore_phase_applying => 'Restauration de la bibliothèque';

  @override
  String get restore_phase_extensions => 'Vérification des extensions…';

  @override
  String restore_progress_count(int done, int total) {
    return '$done sur $total';
  }

  @override
  String get restore_notif_done_title => 'Sauvegarde restaurée';

  @override
  String get restore_notif_done_body =>
      'Redémarrez Watchtower pour appliquer tous les réglages.';

  @override
  String get restore_notif_failed_title => 'Restauration échouée';

  @override
  String get restore_action_view => 'Voir';

  @override
  String get restore_action_restart => 'Redémarrer';

  @override
  String get restore_action_later => 'Plus tard';

  @override
  String get restore_screen_title => 'Restauration';

  @override
  String get restore_screen_running => 'Restauration en cours';

  @override
  String get restore_screen_done => 'Restauration terminée';

  @override
  String get restore_screen_failed => 'La restauration a échoué';

  @override
  String get restore_screen_waiting =>
      'La restauration continue en arrière-plan.';

  @override
  String get restore_missing_title => 'Extensions manquantes';

  @override
  String get restore_missing_body =>
      'La sauvegarde utilise des extensions qui ne sont pas installées sur cet appareil.';

  @override
  String get restore_missing_install => 'Installer les extensions';

  @override
  String get restore_missing_unavailable => 'Introuvables dans les dépôts';

  @override
  String get restore_missing_copy => 'Copier la liste';

  @override
  String get restore_missing_copied => 'Liste copiée dans le presse-papiers.';

  @override
  String get restore_missing_installing => 'Installation des extensions…';

  @override
  String restore_missing_installed(int count) {
    return '$count extension(s) installée(s).';
  }

  @override
  String get restore_missing_none =>
      'Toutes les extensions de la sauvegarde sont installées.';

  @override
  String get restore_done_restart_hint =>
      'Redémarrez l’application pour appliquer tous les réglages.';

  @override
  String get restore_phase_migrating =>
      'Réparation des couvertures et des sources mortes…';

  @override
  String get restore_report_title => 'Compte rendu de la restauration';

  @override
  String restore_report_notif_body(int mangas, int chapters, int extensions) {
    return '$mangas titres · $chapters chapitres · $extensions extension(s) prête(s)';
  }

  @override
  String get restore_report_entries => 'Titres';

  @override
  String get restore_report_chapters => 'Chapitres';

  @override
  String get restore_report_history => 'Historique';

  @override
  String get restore_report_read => 'Lus';

  @override
  String get restore_report_providers => 'Extensions';

  @override
  String get restore_report_section_sources => 'Restauré par extension';

  @override
  String restore_report_source_counts(
    int mangas,
    int chapters,
    int read,
    int history,
  ) {
    return '$mangas titres · $chapters chapitres · $read lus · $history historique';
  }

  @override
  String restore_report_source_migrated(int count) {
    return '$count migré(s)';
  }

  @override
  String restore_report_source_repaired(int count) {
    return '$count couverture(s) récupérée(s)';
  }

  @override
  String get restore_report_status_installed => 'Installée';

  @override
  String get restore_report_status_installed_now => 'Installée maintenant';

  @override
  String get restore_report_status_migrated => 'Migré';

  @override
  String get restore_report_status_unresolved => 'Introuvable';

  @override
  String get restore_report_unknown_extension => 'Extension inconnue';

  @override
  String get restore_report_failed_title =>
      'Extensions qui n’ont pas pu être installées';

  @override
  String get restore_report_unresolved_title => 'Titres sans source';

  @override
  String get restore_report_unresolved_body =>
      'Aucune extension installée ne sert ces titres et aucune correspondance n’a été trouvée. Ouvrez-en un depuis la bibliothèque pour le migrer à la main.';

  @override
  String get restore_report_copy => 'Copier';

  @override
  String restore_report_elapsed(String duration) {
    return 'Terminé en $duration';
  }

  @override
  String get restore_report_close => 'Fermer';

  @override
  String get restore_report_restart => 'Redémarrer';

  @override
  String get restore_tab_progress => 'Progression';

  @override
  String get restore_tab_extensions => 'Extensions';

  @override
  String get restore_tab_log => 'Historique';

  @override
  String get restore_tab_report => 'Compte rendu';

  @override
  String restore_log_imported(int titles, int sources) {
    return '$titles titres importés depuis $sources extensions';
  }

  @override
  String restore_log_missing(int count) {
    return '$count extensions manquantes';
  }

  @override
  String restore_log_install_ok(String name) {
    return '$name installée';
  }

  @override
  String restore_log_install_failed(String name) {
    return '$name n\'a pas pu être installée';
  }

  @override
  String get restore_log_relinked => 'Liens de la bibliothèque réparés';

  @override
  String restore_log_migrated(String title, String source) {
    return '$title déplacé vers $source';
  }

  @override
  String restore_log_covers(int count) {
    return '$count couvertures récupérées';
  }

  @override
  String restore_log_unresolved(int count) {
    return '$count titres sans provider';
  }

  @override
  String get restore_log_empty => 'Aucun événement pour le moment';

  @override
  String restore_extensions_summary(int installed, int total) {
    return '$installed sur $total installées';
  }

  @override
  String get restore_extensions_retry => 'Réinstaller les échecs';

  @override
  String get restore_report_pending =>
      'Le compte rendu s\'affiche à la fin de la restauration.';

  @override
  String get restore_background_hint =>
      'La restauration continue et la notification suit la progression.';

  @override
  String get restore_source_state_pending => 'En attente';

  @override
  String get restore_source_state_installing => 'Installation…';

  @override
  String get restore_source_state_failed => 'Échec';

  @override
  String restore_report_source_unresolved(int count) {
    return '$count introuvable(s)';
  }

  @override
  String get restore_export_report => 'Exporter le compte rendu';

  @override
  String restore_export_failed(String error) {
    return 'Export impossible : $error';
  }

  @override
  String restore_source_details(int covers, int titles) {
    return '$covers sur $titles titres ont une couverture dans la sauvegarde';
  }

  @override
  String restore_source_show_titles(int count) {
    return 'Voir $count titres';
  }

  @override
  String get restore_source_error_unpublished => 'Publiée par aucun dépôt';

  @override
  String get restore_source_error_repo => 'Son dépôt a disparu';

  @override
  String get restore_filter_all => 'Tout';

  @override
  String get restore_filter_installed => 'Installées';

  @override
  String get restore_filter_failed => 'Échecs';

  @override
  String get restore_filter_unavailable => 'Absentes';

  @override
  String get restore_filter_empty => 'Rien dans cette liste.';

  @override
  String get double_page => 'Double page';

  @override
  String get zoom_in => 'Zoom avant';

  @override
  String get zoom_out => 'Zoom arrière';

  @override
  String get zoom_reset => 'Taille réelle';

  @override
  String get tv_section => 'Android TV';

  @override
  String get tv_side_rail => 'Rail latéral';

  @override
  String get tv_side_rail_desc =>
      'Place les commandes du lecteur dans les marges vides.';

  @override
  String get tv_side_rail_auto => 'Auto';

  @override
  String get tv_side_rail_left => 'Gauche';

  @override
  String get tv_side_rail_right => 'Droite';

  @override
  String get tv_side_rail_off => 'Barre du bas';

  @override
  String get tv_text_scale => 'Taille du texte TV';

  @override
  String get tv_text_scale_desc =>
      'Agrandit les menus et réglages du lecteur sur un téléviseur.';

  @override
  String get tv_default_reader_mode => 'Mode de lecture TV par défaut';

  @override
  String get tv_default_page_mode => 'Double page sur TV';

  @override
  String get tv_default_page_mode_auto => 'Auto';

  @override
  String get tv_default_page_mode_always => 'Toujours';

  @override
  String get tv_default_page_mode_never => 'Jamais';

  @override
  String get tv_first_page_solo => 'Couverture seule';

  @override
  String get tv_first_page_solo_desc =>
      'Affiche la couverture seule avant la première double page.';

  @override
  String get tv_remote_zoom => 'Zoom télécommande';

  @override
  String get tv_remote_zoom_desc =>
      'Affiche les boutons de zoom dans le rail TV et gère les touches +/-.';

  @override
  String get tv_reader_mode_inherit => 'Utiliser le réglage du manga';

  @override
  String get restore_source_install => 'Installer';

  @override
  String get restore_source_request => 'Soumettre';

  @override
  String get restore_source_site => 'Site officiel';

  @override
  String get restore_source_lang => 'Langue';

  @override
  String get restore_source_request_title => 'Demande d\'extension';

  @override
  String get restore_source_request_body =>
      'Demande envoyée depuis Watchtower après la restauration d\'une sauvegarde Mihon.';

  @override
  String get restore_source_request_failed =>
      'Impossible d\'ouvrir la page de demande.';
}
