import 'package:flutter/foundation.dart';

/// What a physical button does inside Watchtower.
///
/// The remote and the gamepads all end up here: a key is resolved to one of
/// these actions by `RemoteBindings`, and the app reacts to the action, never
/// to the raw key. That is what makes remapping possible at all — an action
/// never knows which button produced it.
enum RemoteActionGroup { navigation, playback, library, system }

enum RemoteAction {
  // Navigation — the D-pad and the equivalent sticks/buttons.
  focusUp,
  focusDown,
  focusLeft,
  focusRight,
  activate,
  back,
  menu,
  search,
  home,
  settings,
  sectionNext,
  sectionPrevious,

  // Playback — transport keys, mostly while a video is playing.
  playPause,
  play,
  pause,
  stop,
  seekForward,
  seekBackward,
  seekForwardLong,
  seekBackwardLong,
  nextItem,
  previousItem,
  volumeUp,
  volumeDown,
  mute,
  subtitles,
  audioTrack,
  fullscreen,
  stats,

  // Library and browsing — the same actions on every list in the app.
  refresh,
  toggleLayout,
  pageUp,
  pageDown,
  zoomIn,
  zoomOut,
  favourite,
  download,
}

/// Static description of an action: labels, group and help text.
@immutable
class RemoteActionInfo {
  const RemoteActionInfo({
    required this.action,
    required this.group,
    required this.label,
    required this.labelEn,
    required this.description,
    required this.descriptionEn,
    this.global = false,
  });

  final RemoteAction action;
  final RemoteActionGroup group;
  final String label;
  final String labelEn;
  final String description;
  final String descriptionEn;

  /// Handled by the app shell, so it works on every screen. Non-global actions
  /// are only delivered to the screen that listens for them (the player, the
  /// Live TV guide, a library list).
  final bool global;

  String labelFor(String languageCode) =>
      languageCode == 'fr' ? label : labelEn;

  String descriptionFor(String languageCode) =>
      languageCode == 'fr' ? description : descriptionEn;
}

/// Every action, in the order the settings screen shows them.
const List<RemoteActionInfo> kRemoteActions = [
  RemoteActionInfo(
    action: RemoteAction.focusUp,
    group: RemoteActionGroup.navigation,
    label: 'Focus vers le haut',
    labelEn: 'Focus up',
    description: 'Déplace le focus vers l\'élément du dessus.',
    descriptionEn: 'Moves focus to the element above.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.focusDown,
    group: RemoteActionGroup.navigation,
    label: 'Focus vers le bas',
    labelEn: 'Focus down',
    description: 'Déplace le focus vers l\'élément du dessous.',
    descriptionEn: 'Moves focus to the element below.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.focusLeft,
    group: RemoteActionGroup.navigation,
    label: 'Focus vers la gauche',
    labelEn: 'Focus left',
    description: 'Déplace le focus vers la gauche.',
    descriptionEn: 'Moves focus to the left.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.focusRight,
    group: RemoteActionGroup.navigation,
    label: 'Focus vers la droite',
    labelEn: 'Focus right',
    description: 'Déplace le focus vers la droite.',
    descriptionEn: 'Moves focus to the right.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.activate,
    group: RemoteActionGroup.navigation,
    label: 'OK / Valider',
    labelEn: 'OK / Select',
    description: 'Ouvre l\'élément qui a le focus.',
    descriptionEn: 'Opens the focused item.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.back,
    group: RemoteActionGroup.navigation,
    label: 'Retour',
    labelEn: 'Back',
    description: 'Revient à l\'écran précédent.',
    descriptionEn: 'Goes back to the previous screen.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.menu,
    group: RemoteActionGroup.navigation,
    label: 'Menu',
    labelEn: 'Menu',
    description: 'Ouvre le tiroir de navigation.',
    descriptionEn: 'Opens the navigation drawer.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.search,
    group: RemoteActionGroup.navigation,
    label: 'Recherche',
    labelEn: 'Search',
    description: 'Ouvre la recherche globale.',
    descriptionEn: 'Opens global search.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.home,
    group: RemoteActionGroup.navigation,
    label: 'Accueil',
    labelEn: 'Home',
    description: 'Ramène à l\'onglet d\'accueil de l\'app.',
    descriptionEn: 'Returns to the app home tab.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.settings,
    group: RemoteActionGroup.system,
    label: 'Réglages',
    labelEn: 'Settings',
    description: 'Ouvre les réglages de l\'app.',
    descriptionEn: 'Opens the app settings.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.sectionNext,
    group: RemoteActionGroup.navigation,
    label: 'Section suivante',
    labelEn: 'Next section',
    description: 'Passe à l\'onglet suivant du hub.',
    descriptionEn: 'Switches to the next hub tab.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.sectionPrevious,
    group: RemoteActionGroup.navigation,
    label: 'Section précédente',
    labelEn: 'Previous section',
    description: 'Revient à l\'onglet précédent du hub.',
    descriptionEn: 'Switches to the previous hub tab.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.playPause,
    group: RemoteActionGroup.playback,
    label: 'Lecture / Pause',
    labelEn: 'Play / pause',
    description: 'Met en pause ou reprend la vidéo.',
    descriptionEn: 'Pauses or resumes the video.',
  ),
  RemoteActionInfo(
    action: RemoteAction.play,
    group: RemoteActionGroup.playback,
    label: 'Lecture',
    labelEn: 'Play',
    description: 'Démarre la lecture.',
    descriptionEn: 'Starts playback.',
  ),
  RemoteActionInfo(
    action: RemoteAction.pause,
    group: RemoteActionGroup.playback,
    label: 'Pause',
    labelEn: 'Pause',
    description: 'Met la lecture en pause.',
    descriptionEn: 'Pauses playback.',
  ),
  RemoteActionInfo(
    action: RemoteAction.stop,
    group: RemoteActionGroup.playback,
    label: 'Stop',
    labelEn: 'Stop',
    description: 'Arrête la lecture et ferme le lecteur.',
    descriptionEn: 'Stops playback and closes the player.',
  ),
  RemoteActionInfo(
    action: RemoteAction.seekForward,
    group: RemoteActionGroup.playback,
    label: 'Avance 10 s',
    labelEn: 'Seek forward 10s',
    description: 'Saute 10 secondes en avant.',
    descriptionEn: 'Jumps 10 seconds forward.',
  ),
  RemoteActionInfo(
    action: RemoteAction.seekBackward,
    group: RemoteActionGroup.playback,
    label: 'Recule 10 s',
    labelEn: 'Seek back 10s',
    description: 'Saute 10 secondes en arrière.',
    descriptionEn: 'Jumps 10 seconds back.',
  ),
  RemoteActionInfo(
    action: RemoteAction.seekForwardLong,
    group: RemoteActionGroup.playback,
    label: 'Avance 60 s',
    labelEn: 'Seek forward 60s',
    description: 'Saute 60 secondes en avant.',
    descriptionEn: 'Jumps 60 seconds forward.',
  ),
  RemoteActionInfo(
    action: RemoteAction.seekBackwardLong,
    group: RemoteActionGroup.playback,
    label: 'Recule 60 s',
    labelEn: 'Seek back 60s',
    description: 'Saute 60 secondes en arrière.',
    descriptionEn: 'Jumps 60 seconds backward.',
  ),
  RemoteActionInfo(
    action: RemoteAction.nextItem,
    group: RemoteActionGroup.playback,
    label: 'Suivant',
    labelEn: 'Next',
    description: 'Épisode suivant, chaîne suivante ou chapitre suivant.',
    descriptionEn: 'Next episode, channel or chapter.',
  ),
  RemoteActionInfo(
    action: RemoteAction.previousItem,
    group: RemoteActionGroup.playback,
    label: 'Précédent',
    labelEn: 'Previous',
    description: 'Épisode précédent, chaîne précédente ou chapitre précédent.',
    descriptionEn: 'Previous episode, channel or chapter.',
  ),
  RemoteActionInfo(
    action: RemoteAction.volumeUp,
    group: RemoteActionGroup.playback,
    label: 'Volume +',
    labelEn: 'Volume up',
    description: 'Monte le volume du lecteur.',
    descriptionEn: 'Raises the player volume.',
  ),
  RemoteActionInfo(
    action: RemoteAction.volumeDown,
    group: RemoteActionGroup.playback,
    label: 'Volume -',
    labelEn: 'Volume down',
    description: 'Baisse le volume du lecteur.',
    descriptionEn: 'Lowers the player volume.',
  ),
  RemoteActionInfo(
    action: RemoteAction.mute,
    group: RemoteActionGroup.playback,
    label: 'Muet',
    labelEn: 'Mute',
    description: 'Coupe ou rétablit le son.',
    descriptionEn: 'Mutes or unmutes.',
  ),
  RemoteActionInfo(
    action: RemoteAction.subtitles,
    group: RemoteActionGroup.playback,
    label: 'Sous-titres',
    labelEn: 'Subtitles',
    description: 'Passe au sous-titre suivant, ou les coupe.',
    descriptionEn: 'Cycles subtitles, or turns them off.',
  ),
  RemoteActionInfo(
    action: RemoteAction.audioTrack,
    group: RemoteActionGroup.playback,
    label: 'Piste audio',
    labelEn: 'Audio track',
    description: 'Passe à la piste audio suivante.',
    descriptionEn: 'Switches to the next audio track.',
  ),
  RemoteActionInfo(
    action: RemoteAction.fullscreen,
    group: RemoteActionGroup.playback,
    label: 'Plein écran',
    labelEn: 'Fullscreen',
    description: 'Bascule le lecteur en plein écran.',
    descriptionEn: 'Toggles fullscreen playback.',
  ),
  RemoteActionInfo(
    action: RemoteAction.stats,
    group: RemoteActionGroup.playback,
    label: 'Infos lecture',
    labelEn: 'Playback info',
    description: 'Affiche la résolution, le débit et la position.',
    descriptionEn: 'Shows resolution, bitrate and position.',
  ),
  RemoteActionInfo(
    action: RemoteAction.refresh,
    group: RemoteActionGroup.library,
    label: 'Rafraîchir',
    labelEn: 'Refresh',
    description: 'Recharge la liste ou le catalogue affiché.',
    descriptionEn: 'Reloads the current list or catalogue.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.toggleLayout,
    group: RemoteActionGroup.library,
    label: 'Grille / Liste',
    labelEn: 'Grid / list',
    description: 'Change la disposition de la liste.',
    descriptionEn: 'Switches the list layout.',
  ),
  RemoteActionInfo(
    action: RemoteAction.pageUp,
    group: RemoteActionGroup.library,
    label: 'Page précédente',
    labelEn: 'Page up',
    description: 'Fait défiler d\'un écran vers le haut.',
    descriptionEn: 'Scrolls up one screen.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.pageDown,
    group: RemoteActionGroup.library,
    label: 'Page suivante',
    labelEn: 'Page down',
    description: 'Fait défiler d\'un écran vers le bas.',
    descriptionEn: 'Scrolls down one screen.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.zoomIn,
    group: RemoteActionGroup.system,
    label: 'Interface plus grande',
    labelEn: 'Bigger UI',
    description: 'Agrandit l\'interface, utile à distance du téléviseur.',
    descriptionEn: 'Scales the UI up, useful across the room.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.zoomOut,
    group: RemoteActionGroup.system,
    label: 'Interface plus petite',
    labelEn: 'Smaller UI',
    description: 'Réduit l\'interface.',
    descriptionEn: 'Scales the UI down.',
    global: true,
  ),
  RemoteActionInfo(
    action: RemoteAction.favourite,
    group: RemoteActionGroup.library,
    label: 'Favori',
    labelEn: 'Favourite',
    description: 'Ajoute ou retire l\'élément des favoris.',
    descriptionEn: 'Adds or removes the item from favourites.',
  ),
  RemoteActionInfo(
    action: RemoteAction.download,
    group: RemoteActionGroup.library,
    label: 'Télécharger',
    labelEn: 'Download',
    description: 'Lance le téléchargement du chapitre ou de l\'épisode.',
    descriptionEn: 'Downloads the current chapter or episode.',
  ),
];

final Map<RemoteAction, RemoteActionInfo> _byAction = {
  for (final info in kRemoteActions) info.action: info,
};

RemoteActionInfo remoteActionInfo(RemoteAction action) => _byAction[action]!;

/// Human label for an action in the current UI language.
String remoteActionLabel(RemoteAction action, String languageCode) =>
    remoteActionInfo(action).labelFor(languageCode);

/// All actions of one group, in declaration order.
List<RemoteActionInfo> remoteActionsOf(RemoteActionGroup group) =>
    kRemoteActions.where((info) => info.group == group).toList();
