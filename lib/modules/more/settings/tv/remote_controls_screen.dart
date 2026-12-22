import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/remote_bindings.dart';
import 'package:watchtower/tv/tv_key_router.dart';

import 'remote_mockup.dart';

/// Strings for the remote page.
///
/// Kept here rather than in the ARB files on purpose: adding twenty keys there
/// regenerates thirty locale files, which belongs in its own change.
class _S {
  const _S(this.fr);

  final bool fr;

  String get title =>
      fr ? 'Télécommande et manettes' : 'Remote and controllers';
  String get intro => fr
      ? 'Chaque touche peut faire autre chose. Choisis le type de contrôleur, '
            'puis touche un bouton de la maquette pour lui apprendre une touche.'
      : 'Every key can do something else. Pick the controller type, then tap a '
            'button on the mockup to teach it a key.';
  String get mockupHint => fr
      ? 'Les flèches montrent ce que fait chaque bouton. Touche un bouton ou son '
            'étiquette pour le modifier.'
      : 'The arrows show what each button does. Tap a button or its label to '
            'change it.';
  String get profile => fr ? 'Type de contrôleur' : 'Controller type';
  String get resetProfile =>
      fr ? 'Réinitialiser ce profil' : 'Reset this profile';
  String get bind => fr ? 'Apprendre une touche' : 'Learn a key';
  String get unbound => fr ? 'Non assignée' : 'Not bound';
  String get listen => fr ? 'Appuie sur une touche…' : 'Press a key…';
  String get listenHint => fr
      ? 'Télécommande, manette ou clavier. Échap annule.'
      : 'Remote, gamepad or keyboard. Escape cancels.';
  String get cancel => fr ? 'Annuler' : 'Cancel';
  String get test => fr ? 'Test' : 'Test';
  String get testHint => fr
      ? 'Dernière touche reçue, puis l\'action qu\'elle a déclenchée.'
      : 'Last key received, then the action it triggered.';
  String get none => fr ? 'aucune' : 'none';
  String get global => fr ? 'Partout' : 'Everywhere';
  String get contextual => fr ? 'Selon l\'écran' : 'Screen-specific';
  String get key => fr ? 'Touche' : 'Key';
  String get action => fr ? 'Action' : 'Action';
  String get reset => fr ? 'Valeur par défaut' : 'Default';

  String group(RemoteActionGroup group) => switch (group) {
    RemoteActionGroup.navigation => 'Navigation',
    RemoteActionGroup.playback => fr ? 'Lecture' : 'Playback',
    RemoteActionGroup.library => fr ? 'Bibliothèque' : 'Library',
    RemoteActionGroup.system => fr ? 'Système' : 'System',
  };
}

/// Full key-binding page: pick a controller, then teach each action a key.
class RemoteControlsScreen extends ConsumerStatefulWidget {
  const RemoteControlsScreen({super.key});

  @override
  ConsumerState<RemoteControlsScreen> createState() =>
      _RemoteControlsScreenState();
}

class _RemoteControlsScreenState extends ConsumerState<RemoteControlsScreen> {
  bool get _fr => Localizations.localeOf(context).languageCode == 'fr';
  String get _lang => _fr ? 'fr' : 'en';

  @override
  Widget build(BuildContext context) {
    final strings = _S(_fr);
    final bindings = ref.watch(remoteBindingsProvider);
    final notifier = ref.read(remoteBindingsProvider.notifier);

    return SettingsSubpageScaffold(
      title: strings.title,
      showSearch: false,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              strings.intro,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Text(
              strings.profile,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final profile in RemoteProfile.values)
                  ChoiceChip(
                    label: Text(profile.labelFor(_lang)),
                    selected: bindings.profile == profile,
                    onSelected: (_) => notifier.selectProfile(profile),
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(
              bindings.profile.hintFor(_lang),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: RemoteMockup(
              profile: bindings.profile,
              bindings: bindings,
              language: _lang,
              keyLabel: keyLabel,
              onButton: _capture,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              strings.mockupHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        for (final group in RemoteActionGroup.values) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 2),
              child: Text(
                strings.group(group),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ),
          SliverList.builder(
            itemCount: remoteActionsOf(group).length,
            itemBuilder: (context, index) {
              final info = remoteActionsOf(group)[index];
              return _ActionTile(
                info: info,
                strings: strings,
                language: _lang,
                keys: bindings.keysFor(info.action),
                customized:
                    bindings.overrides.containsKey(info.action) ||
                    bindings.cleared.contains(info.action),
                onBind: () => _capture(info.action),
                onReset: () => notifier.resetAction(info.action),
              );
            },
          ),
        ],
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 8, 0),
            child: Row(
              children: [
                Text(
                  strings.test,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: bindings.isDefault
                      ? null
                      : () => notifier.resetProfile(),
                  icon: const Icon(Broken.refresh, size: 18),
                  label: Text(strings.resetProfile),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            child: _TestPanel(strings: strings, language: _lang),
          ),
        ),
      ],
    );
  }

  Future<void> _capture(RemoteAction action) async {
    final key = await showDialog<LogicalKeyboardKey>(
      context: context,
      builder: (context) => _KeyCaptureDialog(strings: _S(_fr)),
    );
    if (key == null || !mounted) return;
    ref.read(remoteBindingsProvider.notifier).bind(action, key);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${remoteActionLabel(action, _lang)} → ${keyLabel(key)}',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _TestPanel extends StatelessWidget {
  const _TestPanel({required this.strings, required this.language});

  final _S strings;
  final String language;

  @override
  Widget build(BuildContext context) {
    final dispatcher = TvActionDispatcher.instance;
    return ValueListenableBuilder<LogicalKeyboardKey?>(
      valueListenable: dispatcher.lastKey,
      builder: (context, key, _) {
        return ValueListenableBuilder<RemoteAction?>(
          valueListenable: dispatcher.lastAction,
          builder: (context, action, _) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.testHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('${strings.key} : '),
                    _KeyChip(
                      label: key == null ? strings.none : keyLabel(key),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('${strings.action} : '),
                    _KeyChip(
                      label: action == null
                          ? strings.none
                          : remoteActionLabel(action, language),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.info,
    required this.strings,
    required this.language,
    required this.keys,
    required this.customized,
    required this.onBind,
    required this.onReset,
  });

  final RemoteActionInfo info;
  final _S strings;
  final String language;
  final List<LogicalKeyboardKey> keys;
  final bool customized;
  final VoidCallback onBind;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(info.labelFor(language)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            info.descriptionFor(language),
            style: const TextStyle(fontSize: 11),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final key in keys) _KeyChip(label: keyLabel(key)),
              if (keys.isEmpty) _KeyChip(label: strings.unbound, dim: true),
              _KeyChip(
                label: info.global ? strings.global : strings.contextual,
                dim: true,
              ),
            ],
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (customized)
            IconButton(
              tooltip: strings.reset,
              icon: const Icon(Broken.undo, size: 20),
              onPressed: onReset,
            ),
          IconButton(
            tooltip: strings.bind,
            icon: const Icon(Broken.keyboard, size: 20),
            onPressed: onBind,
          ),
        ],
      ),
      onTap: onBind,
    );
  }
}

class _KeyChip extends StatelessWidget {
  const _KeyChip({required this.label, this.dim = false});

  final String label;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: dim
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : scheme.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: dim ? scheme.onSurfaceVariant : scheme.primary,
        ),
      ),
    );
  }
}

/// Waits for the next key press and returns it.
///
/// A raw [Focus] rather than [KeyboardListener]: the dialog must swallow the
/// key, otherwise the app would navigate while the user teaches it a button.
class _KeyCaptureDialog extends StatefulWidget {
  const _KeyCaptureDialog({required this.strings});

  final _S strings;

  @override
  State<_KeyCaptureDialog> createState() => _KeyCaptureDialogState();
}

class _KeyCaptureDialogState extends State<_KeyCaptureDialog> {
  final FocusNode _node = FocusNode(debugLabel: 'KeyCapture');
  LogicalKeyboardKey? _seen;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    setState(() => _seen = key);
    // Let the label paint before closing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(key);
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      focusNode: _node,
      onKeyEvent: _onKey,
      child: AlertDialog(
        title: Text(widget.strings.bind),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.strings.listen),
            const SizedBox(height: 6),
            Text(
              widget.strings.listenHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_seen != null) ...[
              const SizedBox(height: 12),
              _KeyChip(label: keyLabel(_seen!)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(widget.strings.cancel),
          ),
        ],
      ),
    );
  }
}

/// Readable name for a physical key, in French where a French name exists.
String keyLabel(LogicalKeyboardKey key) {
  const names = <String, String>{
    'arrow up': '▲',
    'arrow down': '▼',
    'arrow left': '◀',
    'arrow right': '▶',
    'select': 'OK',
    'enter': 'Entrée',
    'escape': 'Échap',
    'space': 'Espace',
    'tab': 'Tab',
    'go back': 'Retour',
    'game button a': 'Croix / A',
    'game button b': 'Rond / B',
    'game button x': 'Carré / X',
    'game button y': 'Triangle / Y',
    'game button left 1': 'L1',
    'game button right 1': 'R1',
    'game button left 2': 'L2',
    'game button right 2': 'R2',
    'game button start': 'Start',
    'game button select': 'Select',
    'game button mode': 'PS',
    'game button thumb left': 'L3',
    'game button thumb right': 'R3',
    'media play pause': 'Lecture/Pause',
    'media play': 'Lecture',
    'media pause': 'Pause',
    'media stop': 'Stop',
    'media fast forward': 'Avance rapide',
    'media rewind': 'Retour rapide',
    'media track next': 'Suivant',
    'media track previous': 'Précédent',
    'audio volume up': 'Volume +',
    'audio volume down': 'Volume -',
    'audio volume mute': 'Muet',
    'channel up': 'Chaîne +',
    'channel down': 'Chaîne -',
    'info': 'Info',
    'guide': 'Guide',
    'search': 'Recherche',
    'settings': 'Réglages',
    'subtitle': 'Sous-titres',
    'tv': 'TV',
    'power': 'Power',
  };
  final mapped = names[key.keyLabel.toLowerCase()];
  if (mapped != null) return mapped;
  if (key.keyLabel.isEmpty) return key.debugName ?? '?';
  return key.keyLabel;
}
