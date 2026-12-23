import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_prefs_provider.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';

/// Full-width translucent settings panel for the TV reader.
///
/// The overlay keeps the page visible behind the card, and every control is a
/// normal focusable tile: the D-pad moves the focus, OK activates. There is no
/// slider on purpose — a Slider consumes Up/Down to change its value, which
/// made the remote adjust the speed instead of reaching the close button.
Future<void> showTvReaderSettings(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    useSafeArea: false,
    builder: (_) => const _TvReaderSettingsDialog(),
  );
}

class _TvReaderSettingsDialog extends ConsumerStatefulWidget {
  const _TvReaderSettingsDialog();

  @override
  ConsumerState<_TvReaderSettingsDialog> createState() =>
      _TvReaderSettingsDialogState();
}

class _TvReaderSettingsDialogState
    extends ConsumerState<_TvReaderSettingsDialog> {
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
    final closeLabel = MaterialLocalizations.of(context).closeButtonTooltip;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.48),
        child: SafeArea(
          minimum: const EdgeInsets.all(14),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 820, maxHeight: maxHeight),
              child: Material(
                color: cs.surface.withValues(alpha: 0.94),
                elevation: 18,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.settings_rounded,
                            size: 24,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Lecteur TV',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: _close,
                            tooltip: closeLabel,
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    Flexible(
                      child: FocusTraversalGroup(
                        policy: ReadingOrderTraversalPolicy(),
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
                          children: [
                            const _SectionTitle('Disposition'),
                            _choice(
                              icon: Icons.settings_suggest_rounded,
                              title: 'Comme le téléphone',
                              subtitle:
                                  'Reprend le mode de lecture choisi dans les '
                                  'réglages du lecteur.',
                              selected: prefs.mode == TvReaderMode.inherit,
                              autofocus: prefs.mode == TvReaderMode.inherit,
                              onTap: () {
                                prefs.setMode(TvReaderMode.inherit);
                                _update(() {});
                              },
                            ),
                            _choice(
                              icon: Icons.auto_awesome_rounded,
                              title: 'Auto',
                              subtitle:
                                  'Webtoon vertical pour un webtoon, double '
                                  'page pour un manga.',
                              selected: prefs.mode == TvReaderMode.auto,
                              autofocus: prefs.mode == TvReaderMode.auto,
                              onTap: () {
                                prefs.setMode(TvReaderMode.auto);
                                _update(() {});
                              },
                            ),
                            _choice(
                              icon: Icons.crop_portrait_rounded,
                              title: 'Page unique',
                              subtitle:
                                  'Une page à la fois, sans accouplement. '
                                  'Utile pour les scans pleine page.',
                              selected: prefs.mode == TvReaderMode.single,
                              autofocus: prefs.mode == TvReaderMode.single,
                              onTap: () {
                                prefs.setMode(TvReaderMode.single);
                                _update(() {});
                              },
                            ),
                            _choice(
                              icon: Icons.menu_book_rounded,
                              title: 'Manga — double page',
                              subtitle:
                                  'Deux pages côte à côte, navigation '
                                  'horizontale au D-pad.',
                              selected: prefs.mode == TvReaderMode.spread,
                              autofocus: prefs.mode == TvReaderMode.spread,
                              onTap: () {
                                prefs.setMode(TvReaderMode.spread);
                                _update(() {});
                              },
                            ),
                            _choice(
                              icon: Icons.view_carousel_rounded,
                              title: 'Lecture horizontale',
                              subtitle:
                                  'Défilement horizontal continu, page après '
                                  'page.',
                              selected: prefs.mode == TvReaderMode.horizontal,
                              autofocus: prefs.mode == TvReaderMode.horizontal,
                              onTap: () {
                                prefs.setMode(TvReaderMode.horizontal);
                                _update(() {});
                              },
                            ),
                            _choice(
                              icon: Icons.view_stream_rounded,
                              title: 'Webtoon — vertical continu',
                              subtitle:
                                  'Une seule colonne pleine largeur, sans '
                                  'séparateur entre les pages.',
                              selected: prefs.mode == TvReaderMode.cinema,
                              autofocus: prefs.mode == TvReaderMode.cinema,
                              onTap: () {
                                prefs.setMode(TvReaderMode.cinema);
                                _update(() {});
                              },
                            ),
                            _choice(
                              icon: Icons.crop_free_rounded,
                              title: 'Focus panneaux',
                              subtitle: 'Une case à la fois, plein écran.',
                              selected: prefs.mode == TvReaderMode.panel,
                              autofocus: prefs.mode == TvReaderMode.panel,
                              onTap: () {
                                prefs.setMode(TvReaderMode.panel);
                                _update(() {});
                              },
                            ),
                            const Divider(height: 24),
                            const _SectionTitle('Confort'),
                            _switch(
                              icon: Icons.wallpaper_rounded,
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
                              icon: Icons.book_rounded,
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
                              icon: Icons.aspect_ratio_rounded,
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
                            ListTile(
                              leading: const Icon(Icons.speed_rounded),
                              title: const Text('Vitesse du défilement'),
                              subtitle: Text(
                                '${prefs.autoScrollPxPerSecond} px/s',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _FocusAutoScroll(
                                    builder: (node) => IconButton(
                                      focusNode: node,
                                      onPressed: () => _changeSpeed(-4),
                                      tooltip: 'Ralentir',
                                      icon: const Icon(
                                        Icons.remove_rounded,
                                      ),
                                    ),
                                  ),
                                  _FocusAutoScroll(
                                    builder: (node) => IconButton(
                                      focusNode: node,
                                      onPressed: () => _changeSpeed(4),
                                      tooltip: 'Accélérer',
                                      icon: const Icon(Icons.add_rounded),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 24),
                            const _SectionTitle('Sens de lecture'),
                            _direction(
                              icon: Icons.swap_horiz_rounded,
                              title: 'Auto',
                              subtitle:
                                  'Suit le mode du manga (RTL pour un manga '
                                  'japonais).',
                              value: TvReaderDirection.auto,
                            ),
                            _direction(
                              icon: Icons.keyboard_double_arrow_left_rounded,
                              title: 'Droite vers gauche',
                              subtitle: 'Manga japonais.',
                              value: TvReaderDirection.rtl,
                            ),
                            _direction(
                              icon: Icons.keyboard_double_arrow_right_rounded,
                              title: 'Gauche vers droite',
                              subtitle: 'Comic, bande dessinée occidentale.',
                              value: TvReaderDirection.ltr,
                            ),
                            const SizedBox(height: 12),
                            _FocusAutoScroll(
                              builder: (node) => FilledButton.icon(
                                focusNode: node,
                                onPressed: _close,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                icon: const Icon(Icons.close_rounded),
                                label: Text(closeLabel),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
    bool autofocus = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return _FocusAutoScroll(
      builder: (node) => ListTile(
        focusNode: node,
        autofocus: autofocus,
        focusColor: cs.primary.withValues(alpha: 0.20),
        selected: selected,
        selectedTileColor: cs.primary.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: Icon(
          selected
              ? Icons.check_circle_rounded
              : Icons.circle_outlined,
          color: selected ? cs.primary : cs.outline,
        ),
        onTap: onTap,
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
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Widget _cropSwitch() {
    final crop = ref.watch(cropBordersStateProvider);
    return _switch(
      icon: Icons.crop_rounded,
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
    return ListTile(
      leading: const Icon(Icons.format_size_rounded),
      title: const Text('Taille du texte TV'),
      subtitle: Text('${(scale * 100).round()} % — menus et lecteur'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FocusAutoScroll(
            builder: (node) => IconButton(
              focusNode: node,
              onPressed: scale <= 1.0
                  ? null
                  : () => notifier.set((scale - 0.1).clamp(1.0, 1.75).toDouble()),
              tooltip: 'Réduire le texte',
              icon: const Icon(Icons.text_decrease_rounded),
            ),
          ),
          _FocusAutoScroll(
            builder: (node) => IconButton(
              focusNode: node,
              onPressed: scale >= 1.75
                  ? null
                  : () => notifier.set((scale + 0.1).clamp(1.0, 1.75).toDouble()),
              tooltip: 'Agrandir le texte',
              icon: const Icon(Icons.text_increase_rounded),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

/// Keeps the focused control visible inside the settings list.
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
