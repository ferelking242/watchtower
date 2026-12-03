import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/profile/account_store.dart';

class ProfileOnboardingScreen extends StatefulWidget {
  const ProfileOnboardingScreen({super.key});

  @override
  State<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

enum _AvatarTab { popular, series, originals, photo }

class _ProfileOnboardingScreenState extends State<ProfileOnboardingScreen> {
  static const _popular = [
    '🐰', '🐼', '🦊', '🐸', '🐯', '🐨', '🐷', '🐵', '🦄', '🐙', '🐳', '🐲',
  ];
  static const _series = ['⚔️', '🦸', '🧙', '👒', '🍥', '🐉', '🧛', '🧝'];
  static const _originals = ['👾', '🤖', '👽', '🎃', '💀', '🦉', '🐺', '🦋'];
  static const _genreOptions = [
    'Action',
    'Aventure',
    'Comédie',
    'Drame',
    'Fantasy',
    'Horreur',
    'Romance',
    'Sci-Fi',
    'Slice of Life',
    'Mystère',
    'Sport',
    'Surnaturel',
  ];
  static const _rhythms = [
    'Tous les jours',
    'Quelques fois par semaine',
    'Occasionnellement',
  ];

  final _nameController = TextEditingController();
  final _genres = <String>{};
  _AvatarTab _tab = _AvatarTab.popular;
  String _avatarEmoji = '🐰';
  Uint8List? _photoBytes;
  String? _photoBase64;
  String _rhythm = '';
  String _handle = '';
  int _step = 0;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final profile = AccountStore.instance.profile;
    _nameController.text =
        profile.signedIn && profile.name != 'Invité' ? profile.name : '';
    _handle = profile.handle;
    _avatarEmoji = profile.avatarEmoji.isEmpty ? '🐰' : profile.avatarEmoji;
    _genres.addAll(profile.genres);
    _rhythm = profile.rhythm;
    _photoBase64 = profile.avatarBase64;
    if (_photoBase64 != null && _photoBase64!.isNotEmpty) {
      try {
        _photoBytes = base64Decode(_photoBase64!);
      } catch (_) {
        _photoBytes = null;
      }
    }
    _nameController.addListener(_syncHandle);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_syncHandle)
      ..dispose();
    super.dispose();
  }

  void _syncHandle() {
    final value = _nameController.text.trim();
    final cleaned = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '')
        .trim();
    setState(() {
      _handle = cleaned.isEmpty ? '' : cleaned;
      _error = null;
    });
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoBase64 = base64Encode(bytes);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de sélectionner cette photo.'),
        ),
      );
    }
  }

  Future<void> _skip() async {
    await AccountStore.instance.skipOnboarding();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _next() async {
    if (_step == 0) {
      final name = _nameController.text.trim();
      if (name.isEmpty) {
        setState(() => _error = 'Choisis un nom pour continuer.');
        return;
      }
      await AccountStore.instance.updateProfile(
        name: name,
        handle: _handle,
        avatarEmoji: _avatarEmoji,
        avatarBase64: _photoBase64 ?? '',
        clearAvatarBase64: _photoBase64 == null,
      );
      setState(() {
        _error = null;
        _step = 1;
      });
      return;
    }
    if (_step == 1) {
      if (_genres.isEmpty) {
        setState(() => _error = 'Choisis au moins un genre.');
        return;
      }
      setState(() {
        _error = null;
        _step = 2;
      });
      return;
    }
    if (_step == 2) {
      if (_rhythm.isEmpty) {
        setState(() => _error = 'Choisis ton rythme de visionnage.');
        return;
      }
      setState(() {
        _error = null;
        _step = 3;
      });
      return;
    }

    setState(() => _saving = true);
    await AccountStore.instance.completeOnboarding(
      genres: _genres.toList(growable: false),
      rhythm: _rhythm,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _error = null;
      _step -= 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 12, 4),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _back,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.surfaceContainerHigh,
                      ),
                      child: Icon(
                        Broken.arrow_left_2,
                        size: 19,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _StepDots(step: _step, color: cs.primary),
                  const Spacer(),
                  TextButton(
                    onPressed: _skip,
                    style: TextButton.styleFrom(
                      foregroundColor: cs.onSurface.withValues(alpha: 0.6),
                    ),
                    child: const Text('Plus tard'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: SingleChildScrollView(
                  key: ValueKey(_step),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: _buildStep(context, cs),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(fontSize: 12.5, color: cs.error),
                      ),
                    ),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _saving ? null : _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: _saving
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: cs.onPrimary,
                              ),
                            )
                          : Text(
                              _step == 3 ? 'Commencer' : 'Continuer',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context, ColorScheme cs) {
    switch (_step) {
      case 0:
        return _buildProfileStep(cs);
      case 1:
        return _buildGenresStep(cs);
      case 2:
        return _buildRhythmStep(cs);
      default:
        return _buildSummaryStep(cs);
    }
  }

  Widget _buildProfileStep(ColorScheme cs) {
    final name = _nameController.text.trim();
    final avatars = switch (_tab) {
      _AvatarTab.popular => _popular,
      _AvatarTab.series => _series,
      _AvatarTab.originals => _originals,
      _AvatarTab.photo => const <String>[],
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Créez votre profil',
          style: TextStyle(
            fontSize: 32,
            height: 1.05,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.primary.withValues(alpha: 0.16),
                cs.surfaceContainerHigh,
              ],
            ),
          ),
          child: Column(
            children: [
              _AvatarPreview(
                size: 96,
                emoji: _avatarEmoji,
                bytes: _photoBytes,
              ),
              const SizedBox(height: 14),
              Text(
                name.isEmpty ? 'Votre nom' : name,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: name.isEmpty
                      ? cs.onSurface.withValues(alpha: 0.4)
                      : cs.onSurface,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _handle.isEmpty ? '@votre.nom' : '@$_handle',
                style: TextStyle(
                  fontSize: 14,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Text(
                'Nom',
                style: TextStyle(
                  fontSize: 14.5,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: TextField(
                  controller: _nameController,
                  textAlign: TextAlign.end,
                  textInputAction: TextInputAction.done,
                  style: TextStyle(fontSize: 15.5, color: cs.onSurface),
                  cursorColor: cs.primary,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'Ton nom',
                    hintStyle: TextStyle(
                      fontSize: 15.5,
                      color: cs.onSurface.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final entry in const [
              (_AvatarTab.popular, 'Populaires'),
              (_AvatarTab.series, 'Par série'),
              (_AvatarTab.originals, 'Originaux'),
              (_AvatarTab.photo, 'Votre photo'),
            ])
              Expanded(
                child: _AvatarTabButton(
                  label: entry.$2,
                  selected: _tab == entry.$1,
                  onTap: () => setState(() => _tab = entry.$1),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_tab == _AvatarTab.photo)
          _PhotoPicker(
            bytes: _photoBytes,
            onPick: _pickPhoto,
            onClear: () => setState(() {
              _photoBytes = null;
              _photoBase64 = null;
            }),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: avatars.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemBuilder: (context, index) {
              final emoji = avatars[index];
              final selected = _photoBase64 == null && _avatarEmoji == emoji;
              return _AvatarChoice(
                emoji: emoji,
                selected: selected,
                onTap: () => setState(() {
                  _avatarEmoji = emoji;
                  _photoBytes = null;
                  _photoBase64 = null;
                }),
              );
            },
          ),
      ],
    );
  }

  Widget _buildGenresStep(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Vos genres',
          style: TextStyle(
            fontSize: 32,
            height: 1.05,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Choisis ce que tu aimes regarder et lire. Tu pourras changer plus tard.',
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: cs.onSurface.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final genre in _genreOptions)
              _ChoiceChip(
                label: genre,
                selected: _genres.contains(genre),
                onTap: () => setState(() {
                  if (_genres.contains(genre)) {
                    _genres.remove(genre);
                  } else {
                    _genres.add(genre);
                  }
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildRhythmStep(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Votre rythme',
          style: TextStyle(
            fontSize: 32,
            height: 1.05,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'À quelle fréquence regardes-tu des animés ou lis-tu des mangas ?',
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: cs.onSurface.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 20),
        for (final rhythm in _rhythms) ...[
          _RhythmCard(
            label: rhythm,
            selected: _rhythm == rhythm,
            onTap: () => setState(() => _rhythm = rhythm),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildSummaryStep(ColorScheme cs) {
    final name = _nameController.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tout est prêt',
          style: TextStyle(
            fontSize: 32,
            height: 1.05,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Ton profil est configuré. Tu gagnes de l’XP en regardant et en lisant.',
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: cs.onSurface.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              _AvatarPreview(
                size: 86,
                emoji: _avatarEmoji,
                bytes: _photoBytes,
              ),
              const SizedBox(height: 12),
              Text(
                name.isEmpty ? 'Membre' : name,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
              Text(
                _handle.isEmpty ? '@membre' : '@$_handle',
                style: TextStyle(
                  fontSize: 13.5,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 16),
              Divider(
                color: cs.outlineVariant.withValues(alpha: 0.2),
                height: 1,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Broken.medal, size: 20, color: cs.primary),
                  const SizedBox(width: 10),
                  Text(
                    'Niveau 1 · 0 / 25 XP',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final genre in _genreOptions)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        genre,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.step, required this.color});

  final int step;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 4; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: i == step ? 22 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == step
                  ? color
                  : cs.onSurface.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          if (i != 3) const SizedBox(width: 5),
        ],
      ],
    );
  }
}

class _AvatarPreview extends StatelessWidget {
  const _AvatarPreview({
    required this.size,
    required this.emoji,
    required this.bytes,
  });

  final double size;
  final String emoji;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primary.withValues(alpha: 0.15),
        border: Border.all(
          color: cs.primary.withValues(alpha: 0.5),
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(bytes!, fit: BoxFit.cover)
          : Center(
              child: Text(
                emoji,
                style: TextStyle(fontSize: size * 0.48, height: 1),
              ),
            ),
    );
  }
}

class _AvatarTabButton extends StatelessWidget {
  const _AvatarTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
        decoration: BoxDecoration(
          color: selected ? cs.surfaceContainerHighest : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? cs.onSurface
                : cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}

class _AvatarChoice extends StatelessWidget {
  const _AvatarChoice({
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected
              ? cs.primary.withValues(alpha: 0.18)
              : cs.surfaceContainerHigh,
          border: Border.all(
            color: selected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.15),
            width: selected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            emoji,
            style: const TextStyle(fontSize: 26, height: 1),
          ),
        ),
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.bytes,
    required this.onPick,
    required this.onClear,
  });

  final Uint8List? bytes;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.primary.withValues(alpha: 0.12),
            ),
            clipBehavior: Clip.antiAlias,
            child: bytes != null
                ? Image.memory(bytes!, fit: BoxFit.cover)
                : Icon(Broken.camera, size: 24, color: cs.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              bytes == null
                  ? 'Choisis une photo depuis ta galerie.'
                  : 'Photo sélectionnée.',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: cs.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: bytes == null ? onPick : onClear,
            child: Text(bytes == null ? 'Choisir' : 'Retirer'),
          ),
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? cs.primary.withValues(alpha: 0.16)
              : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.15),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? cs.primary : cs.onSurface,
          ),
        ),
      ),
    );
  }
}

class _RhythmCard extends StatelessWidget {
  const _RhythmCard({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: selected
              ? cs.primary.withValues(alpha: 0.12)
              : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.15),
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: selected ? cs.primary : cs.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
