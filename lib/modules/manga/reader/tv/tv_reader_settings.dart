import 'package:flutter/material.dart';

import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';

Future<void> showTvReaderSettings(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _TvReaderSettingsDialog(),
  );
}

class _TvReaderSettingsDialog extends StatefulWidget {
  const _TvReaderSettingsDialog();

  @override
  State<_TvReaderSettingsDialog> createState() =>
      _TvReaderSettingsDialogState();
}

class _TvReaderSettingsDialogState extends State<_TvReaderSettingsDialog> {
  final prefs = TvReaderPrefs.instance;

  void _update(VoidCallback change) {
    setState(change);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Lecteur TV'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const _SectionTitle('Disposition'),
              _modeTile(
                TvReaderMode.auto,
                'Auto',
                'Double page pour le manga, cinéma pour le webtoon.',
              ),
              _modeTile(
                TvReaderMode.spread,
                'Double page',
                'Deux pages côte à côte, à la hauteur de l\'écran.',
              ),
              _modeTile(
                TvReaderMode.cinema,
                'Cinéma webtoon',
                'Une colonne à sa taille native, défilement auto.',
              ),
              _modeTile(
                TvReaderMode.panel,
                'Focus panneaux',
                'Une case à la fois, plein écran.',
              ),
              const Divider(height: 28),
              const _SectionTitle('Confort'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.ambient,
                title: const Text('Côtés ambiants'),
                subtitle: const Text(
                  'Remplit les bandes noires avec la page floutée.',
                ),
                onChanged: (value) {
                  prefs.setAmbient(value);
                  _update(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.coverAlone,
                title: const Text('Couverture seule'),
                subtitle: const Text(
                  'La première page reste seule, comme un livre.',
                ),
                onChanged: (value) {
                  prefs.setCoverAlone(value);
                  _update(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.wideAlone,
                title: const Text('Page large seule'),
                subtitle: const Text(
                  'Une double page scannée n\'est jamais réduite de moitié.',
                ),
                onChanged: (value) {
                  prefs.setWideAlone(value);
                  _update(() {});
                },
              ),
              const SizedBox(height: 8),
              Text(
                'Vitesse du défilement : ${prefs.autoScrollPxPerSecond} px/s',
              ),
              Slider(
                value: prefs.autoScrollPxPerSecond.toDouble(),
                min: 8,
                max: 80,
                divisions: 18,
                label: '${prefs.autoScrollPxPerSecond} px/s',
                onChanged: (value) {
                  prefs.setAutoScrollPxPerSecond(value.round());
                  _update(() {});
                },
              ),
              const Divider(height: 28),
              const _SectionTitle('Sens de lecture'),
              _directionTile(
                TvReaderDirection.auto,
                'Auto',
                'Suit le mode du manga (RTL pour un manga japonais).',
              ),
              _directionTile(
                TvReaderDirection.rtl,
                'Droite vers gauche',
                'Manga japonais.',
              ),
              _directionTile(
                TvReaderDirection.ltr,
                'Gauche vers droite',
                'Comic, webtoon occidental.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _modeTile(TvReaderMode value, String title, String subtitle) {
    return RadioListTile<TvReaderMode>(
      contentPadding: EdgeInsets.zero,
      value: value,
      groupValue: prefs.mode,
      title: Text(title),
      subtitle: Text(subtitle),
      onChanged: (selected) {
        if (selected == null) return;
        prefs.setMode(selected);
        _update(() {});
      },
    );
  }

  Widget _directionTile(
    TvReaderDirection value,
    String title,
    String subtitle,
  ) {
    return RadioListTile<TvReaderDirection>(
      contentPadding: EdgeInsets.zero,
      value: value,
      groupValue: prefs.direction,
      title: Text(title),
      subtitle: Text(subtitle),
      onChanged: (selected) {
        if (selected == null) return;
        prefs.setDirection(selected);
        _update(() {});
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
