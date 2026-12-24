import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_prefs_provider.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';

/// Reader settings for Android TV, shown as a centred card.
///
/// The card mirrors the chapter browser: one bounded surface, rounded corners,
/// a dimmed barrier, and a short fade/scale entrance. A plain
/// [SingleChildScrollView] builds every control, so D-pad traversal can reach
/// the last button even before the user scrolls to it.
Future<void> showTvReaderSettings(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) {
      final size = MediaQuery.sizeOf(dialogContext);
      final cardWidth = math.min(920.0, size.width - 48);
      final cardHeight = math.min(720.0, size.height - 48);
      return Center(
        child: Container(
          width: cardWidth,
          height: cardHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Theme.of(dialogContext).colorScheme.outlineVariant,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: const _TvReaderSettingsScreen(),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _TvReaderSettingsScreen extends ConsumerStatefulWidget {
  const _TvReaderSettingsScreen();

  @override
  ConsumerState<_TvReaderSettingsScreen> createState() =>
      _TvReaderSettingsScreenState();
}

class _TvReaderSettingsScreenState
    extends ConsumerState<_TvReaderSettingsScreen> {
  final prefs = TvReaderPrefs.instance;

  void _update(VoidCallback change) => setState(change);

  void _close() => Navigator.of(context).pop();

  void _changeSpeed(int delta) {
    final next = (prefs.autoScrollPxPerSecond + delta).clamp(8, 80);
    prefs.setAutoScrollPxPerSecond(next);
    _update(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: cs.surface,
      child: SafeArea(
        child: FocusScope(
          autofocus: true,
          child: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Column(
            children: [
              _Header(onClose: _close),
              Divider(height: 1, color: cs.outlineVariant),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 980),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SectionCard(
                            title: 'Disposition',
                            icon: Broken.category_2,
                            children: [
                              _choice(
                                icon: Broken.magic_star,
                                title: 'Auto',
                                subtitle:
                                    'Détecte un webtoon même découpé en '
                                    'centaines de pages, sinon double page.',
                                selected: prefs.mode == TvReaderMode.auto,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.auto);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.mobile,
                                title: 'Comme le téléphone',
                                subtitle:
                                    'Réutilise le mode choisi dans les '
                                    'réglages du lecteur.',
                                selected: prefs.mode == TvReaderMode.inherit,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.inherit);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.book_1,
                                title: 'Page seule',
                                subtitle: 'Une page à la fois, centrée.',
                                selected: prefs.mode == TvReaderMode.single,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.single);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.book,
                                title: 'Manga — double page',
                                subtitle:
                                    'Deux pages côte à côte, navigation '
                                    'horizontale au D-pad.',
                                selected: prefs.mode == TvReaderMode.spread,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.spread);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.layer,
                                title: 'Webtoon — vertical continu',
                                subtitle:
                                    'Une colonne pleine largeur, sans '
                                    'séparateur entre les pages.',
                                selected: prefs.mode == TvReaderMode.cinema,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.cinema);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.arrow_swap_horizontal,
                                title: 'Horizontal continu',
                                subtitle:
                                    'Les pages défilent de gauche à droite.',
                                selected:
                                    prefs.mode == TvReaderMode.horizontal,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.horizontal);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.crop,
                                title: 'Focus panneaux',
                                subtitle: 'Une case à la fois, plein écran.',
                                selected: prefs.mode == TvReaderMode.panel,
                                onTap: () {
                                  prefs.setMode(TvReaderMode.panel);
                                  _update(() {});
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionCard(
                            title: 'Télécommande',
                            icon: Broken.command,
                            children: [
                              _choice(
                                icon: Broken.search_zoom_in,
                                title: 'Volume + / − : zoom',
                                subtitle:
                                    'Zoome et dézoome la page ou la bande.',
                                selected:
                                    prefs.volumeAction == TvVolumeAction.zoom,
                                onTap: () {
                                  prefs.setVolumeAction(TvVolumeAction.zoom);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.arrow_down_2,
                                title: 'Volume + / − : défilement',
                                subtitle:
                                    'Fait défiler le webtoon comme les '
                                    'touches CH.',
                                selected:
                                    prefs.volumeAction == TvVolumeAction.scroll,
                                onTap: () {
                                  prefs.setVolumeAction(TvVolumeAction.scroll);
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.book_1,
                                title: 'Volume + / − : pages',
                                subtitle: 'Page précédente / suivante.',
                                selected:
                                    prefs.volumeAction == TvVolumeAction.page,
                                onTap: () {
                                  prefs.setVolumeAction(TvVolumeAction.page);
                                  _update(() {});
                                },
                              ),
                              _switch(
                                icon: Broken.arrow_swap,
                                title: 'Inverser CH haut / CH bas',
                                subtitle:
                                    'CH haut descend, CH bas remonte dans la '
                                    'bande.',
                                value: prefs.invertChannel,
                                onChanged: (value) {
                                  prefs.setInvertChannel(value);
                                  _update(() {});
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionCard(
                            title: 'Compteur de pages',
                            icon: Broken.hashtag,
                            children: [
                              _choice(
                                icon: Broken.arrow_left_2,
                                title: 'À gauche',
                                subtitle: 'Le compteur se place en bas à gauche.',
                                selected: prefs.pageIndicator ==
                                    TvPageIndicatorPosition.left,
                                onTap: () {
                                  prefs.setPageIndicator(
                                    TvPageIndicatorPosition.left,
                                  );
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.menu_board,
                                title: 'Au milieu',
                                subtitle: 'Position par défaut.',
                                selected: prefs.pageIndicator ==
                                    TvPageIndicatorPosition.center,
                                onTap: () {
                                  prefs.setPageIndicator(
                                    TvPageIndicatorPosition.center,
                                  );
                                  _update(() {});
                                },
                              ),
                              _choice(
                                icon: Broken.arrow_right_2,
                                title: 'À droite',
                                subtitle:
                                    'Le compteur se place en bas à droite.',
                                selected: prefs.pageIndicator ==
                                    TvPageIndicatorPosition.right,
                                onTap: () {
                                  prefs.setPageIndicator(
                                    TvPageIndicatorPosition.right,
                                  );
                                  _update(() {});
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionCard(
                            title: 'Confort',
                            icon: Broken.sun,
                            children: [
                              _switch(
                                icon: Broken.image,
                                title: 'Côtés ambiants',
                                subtitle:
                                    'Remplit les bandes noires avec la page '
                                    'floutée.',
                                value: prefs.ambient,
                                onChanged: (value) {
                                  prefs.setAmbient(value);
                                  _update(() {});
                                },
                              ),
                              _switch(
                                icon: Broken.book_saved,
                                title: 'Couverture seule',
                                subtitle:
                                    'La première page reste seule, comme un '
                                    'livre.',
                                value: prefs.coverAlone,
                                onChanged: (value) {
                                  prefs.setCoverAlone(value);
                                  _update(() {});
                                },
                              ),
                              _switch(
                                icon: Broken.maximize,
                                title: 'Page large seule',
                                subtitle:
                                    'Une double page scannée n\'est jamais '
                                    'réduite de moitié.',
                                value: prefs.wideAlone,
                                onChanged: (value) {
                                  prefs.setWideAlone(value);
                                  _update(() {});
                                },
                              ),
                              _cropSwitch(),
                              _textScaleTile(),
                              _speedTile(),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SectionCard(
                            title: 'Sens de lecture',
                            icon: Broken.arrow_swap_horizontal,
                            children: [
                              _direction(
                                icon: Broken.magic_star,
                                title: 'Auto',
                                subtitle:
                                    'Suit le mode du manga (RTL pour un manga '
                                    'japonais).',
                                value: TvReaderDirection.auto,
                              ),
                              _direction(
                                icon: Broken.arrow_left_2,
                                title: 'Droite vers gauche',
                                subtitle: 'Manga japonais.',
                                value: TvReaderDirection.rtl,
                              ),
                              _direction(
                                icon: Broken.arrow_right_2,
                                title: 'Gauche vers droite',
                                subtitle:
                                    'Comic, bande dessinée occidentale.',
                                value: TvReaderDirection.ltr,
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          _FocusAutoScroll(
                            builder: (node) => FilledButton.icon(
                              focusNode: node,
                              onPressed: _close,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(54),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Broken.close_circle),
                              label: const Text('Fermer'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _choice({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return _FocusAutoScroll(
      builder: (node) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: ListTile(
          focusNode: node,
          focusColor: cs.primary.withValues(alpha: 0.22),
          selected: selected,
          selectedTileColor: cs.primary.withValues(alpha: 0.10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: Icon(icon, color: selected ? cs.primary : cs.onSurfaceVariant),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          trailing: Icon(
            selected ? Broken.tick_circle : Broken.record_circle,
            color: selected ? cs.primary : cs.outline,
          ),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _direction({
    required IconData icon,
    required String title,
    required String subtitle,
    required TvReaderDirection value,
  }) {
    return _choice(
      icon: icon,
      title: title,
      subtitle: subtitle,
      selected: prefs.direction == value,
      onTap: () {
        prefs.setDirection(value);
        _update(() {});
      },
    );
  }

  Widget _switch({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return _FocusAutoScroll(
      builder: (node) => SwitchListTile(
        focusNode: node,
        secondary: Icon(icon),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Widget _cropSwitch() {
    final crop = ref.watch(cropBordersStateProvider);
    return _switch(
      icon: Broken.crop,
      title: 'Rogner les bords',
      subtitle: 'Supprime les marges uniformes autour de la page.',
      value: crop,
      onChanged: (value) {
        ref.read(cropBordersStateProvider.notifier).set(value);
        _update(() {});
      },
    );
  }

  Widget _textScaleTile() {
    final scale = ref.watch(tvTextScaleProvider).clamp(1.0, 1.75).toDouble();
    final notifier = ref.read(tvTextScaleProvider.notifier);
    return _FocusAutoScroll(
      builder: (node) => ListTile(
        focusNode: node,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: const Icon(Broken.text),
        title: const Text(
          'Taille du texte TV',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text('${(scale * 100).round()} % — menus et lecteur'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _FocusAutoScroll(
              builder: (buttonNode) => IconButton(
                focusNode: buttonNode,
                onPressed: scale <= 1.0
                    ? null
                    : () => notifier.set(
                        (scale - 0.1).clamp(1.0, 1.75).toDouble(),
                      ),
                tooltip: 'Réduire le texte',
                icon: const Icon(Broken.minus_square),
              ),
            ),
            _FocusAutoScroll(
              builder: (buttonNode) => IconButton(
                focusNode: buttonNode,
                onPressed: scale >= 1.75
                    ? null
                    : () => notifier.set(
                        (scale + 0.1).clamp(1.0, 1.75).toDouble(),
                      ),
                tooltip: 'Agrandir le texte',
                icon: const Icon(Broken.add_square),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _speedTile() {
    return _FocusAutoScroll(
      builder: (node) => ListTile(
        focusNode: node,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: const Icon(Broken.play),
        title: const Text(
          'Vitesse du défilement',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text('${prefs.autoScrollPxPerSecond} px/s'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _FocusAutoScroll(
              builder: (buttonNode) => IconButton(
                focusNode: buttonNode,
                onPressed: () => _changeSpeed(-4),
                tooltip: 'Ralentir',
                icon: const Icon(Broken.minus),
              ),
            ),
            _FocusAutoScroll(
              builder: (buttonNode) => IconButton(
                focusNode: buttonNode,
                onPressed: () => _changeSpeed(4),
                tooltip: 'Accélérer',
                icon: const Icon(Broken.add),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Broken.setting_2, color: cs.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lecteur TV',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Image, télécommande et confort',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            icon: const Icon(Broken.close_circle),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.8)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: cs.primary),
              const SizedBox(width: 9),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: cs.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}

/// Keeps the focused control visible inside the settings scroll view.
class _FocusAutoScroll extends StatefulWidget {
  final Widget Function(FocusNode node) builder;

  const _FocusAutoScroll({required this.builder});

  @override
  State<_FocusAutoScroll> createState() => _FocusAutoScrollState();
}

class _FocusAutoScrollState extends State<_FocusAutoScroll> {
  final FocusNode _node = FocusNode();

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!_node.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 140),
      );
    });
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChange);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_node);
}
