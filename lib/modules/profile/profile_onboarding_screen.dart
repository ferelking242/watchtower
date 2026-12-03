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
  final _nameController = TextEditingController();
  final _avatarQuery = TextEditingController();
  final _genres = <String>{};
  _AvatarTab _tab = _AvatarTab.popular;
  String _avatarEmoji = '🐰';
  Uint8List? _photoBytes;
  String? _photoBase64;
  String _rhythm = '';
  String _handle = '';
  String _query = '';
  String _frame = 'none';
  int? _colorValue;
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
    _frame = profile.avatarFrame;
    _colorValue = profile.profileColor;
    _photoBase64 = profile.avatarBase64;
    if (_photoBase64 != null && _photoBase64!.isNotEmpty) {
      try {
        _photoBytes = base64Decode(_photoBase64!);
      } catch (_) {
        _photoBytes = null;
      }
    }
    _nameController.addListener(_syncHandle);
    _avatarQuery.addListener(_syncQuery);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_syncHandle)
      ..dispose();
    _avatarQuery
      ..removeListener(_syncQuery)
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

  void _syncQuery() {
    setState(() => _query = _avatarQuery.text.trim().toLowerCase());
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
      setState(() {
        _error = null;
        _step = 1;
      });
      await AccountStore.instance.updateProfile(
        name: name,
        handle: _handle,
        avatarEmoji: _avatarEmoji,
        avatarBase64: _photoBase64 ?? '',
        avatarFrame: _frame,
        profileColor: _colorValue,
        clearAvatarBase64: _photoBase64 == null,
      );
      return;
    }
    if (_step == 1) {
      setState(() {
        _error = null;
        _step = 2;
      });
      await AccountStore.instance.updateProfile(
        avatarFrame: _frame,
        profileColor: _colorValue,
      );
      return;
    }
    if (_step == 2) {
      if (_genres.length < 3) {
        setState(() => _error = 'Choisis au moins trois genres.');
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
      rhythm: _rhythm.isEmpty ? 'Occasionnellement' : _rhythm,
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
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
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
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _buildStep(context, cs),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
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
        return _buildStyleStep(cs);
      case 2:
        return _buildGenresStep(cs);
      default:
        return _buildSummaryStep(cs);
    }
  }

  Widget _buildProfileStep(ColorScheme cs) {
    final name = _nameController.text.trim();
    final accent = Color(_colorValue ?? cs.primary.toARGB32());
    final avatars = switch (_tab) {
      _AvatarTab.popular => _popular,
      _AvatarTab.series => _series,
      _AvatarTab.originals => _originals,
      _AvatarTab.photo => const <String>[],
    };
    final visible = _query.isEmpty
        ? avatars
        : avatars
              .where(
                (e) =>
                    e.contains(_query) ||
                    _avatarLabel(e).toLowerCase().contains(_query),
              )
              .toList(growable: false);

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
        _profileCard(cs, name, accent),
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
                    hintText: 'Comment on vous appelle ?',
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
              (_AvatarTab.photo, 'Ma photo'),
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
        const SizedBox(height: 12),
        if (_tab == _AvatarTab.photo)
          _PhotoPicker(
            bytes: _photoBytes,
            onPick: _pickPhoto,
            onClear: () => setState(() {
              _photoBytes = null;
              _photoBase64 = null;
            }),
          )
        else ...[
          _AvatarSearchField(
            controller: _avatarQuery,
            hint: 'Rechercher un avatar',
            onChanged: (_) {},
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Aucun avatar trouvé.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurface.withValues(alpha: 0.45),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 500 ? 6 : 5;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visible.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemBuilder: (context, index) {
                    final emoji = visible[index];
                    final selected =
                        _photoBase64 == null && _avatarEmoji == emoji;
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
                );
              },
            ),
        ],
      ],
    );
  }

  Widget _profileCard(ColorScheme cs, String name, Color accent) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 166,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  bottom: 44,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          accent.withValues(alpha: 0.72),
                          accent.withValues(alpha: 0.10),
                          cs.surfaceContainerHigh,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 74,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _FramedAvatar(
                      size: 92,
                      emoji: _avatarEmoji,
                      bytes: _photoBytes,
                      frame: _frame,
                      accent: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Text(
            name.isEmpty ? 'Votre nom' : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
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
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Widget _buildStyleStep(ColorScheme cs) {
    final name = _nameController.text.trim();
    final accent = Color(_colorValue ?? cs.primary.toARGB32());
    const frames = <(String, String)>[
      ('none', 'Aucun'),
      ('halo', 'Halo'),
      ('orbit', 'Orbite'),
      ('gold', 'Or'),
      ('sakura', 'Sakura'),
      ('neon', 'Néon'),
      ('crown', 'Couronne'),
      ('stars', 'Étoiles'),
    ];
    const palette = <Color>[
      Color(0xFFFF6B00),
      Color(0xFF9D4EDD),
      Color(0xFF06D6A0),
      Color(0xFF3A86FF),
      Color(0xFFE63946),
      Color(0xFFFFD60A),
      Color(0xFFFF8FBF),
      Color(0xFF64D2FF),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Faites-le vôtre',
          style: TextStyle(
            fontSize: 32,
            height: 1.05,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 18),
        _profileCard(cs, name, accent),
        const SizedBox(height: 24),
        Text(
          'Cadre',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: frames.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.86,
          ),
          itemBuilder: (context, index) {
            final frame = frames[index];
            return _FrameChoice(
              frame: frame.$1,
              label: frame.$2,
              emoji: _avatarEmoji,
              accent: accent,
              selected: _frame == frame.$1,
              onTap: () => setState(() => _frame = frame.$1),
            );
          },
        ),
        const SizedBox(height: 24),
        Text(
          'Couleur',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final color in palette)
              _ColorChoice(
                color: color,
                selected: (_colorValue ?? cs.primary.toARGB32()) ==
                    color.toARGB32(),
                onTap: () => setState(() => _colorValue = color.toARGB32()),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildGenresStep(ColorScheme cs) {
    final accent = Color(_colorValue ?? cs.primary.toARGB32());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Qu’aimez-vous regarder ?',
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
          'Choisissez au moins trois genres pour affiner vos recommandations.',
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: cs.onSurface.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final genre in _genreOptions)
                  SizedBox(
                    width: width,
                    child: _GenreCard(
                      label: genre,
                      selected: _genres.contains(genre),
                      accent: accent,
                      onTap: () => setState(() {
                        if (_genres.contains(genre)) {
                          _genres.remove(genre);
                        } else {
                          _genres.add(genre);
                        }
                      }),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _avatarLabel(String emoji) {
    const labels = {
      '🐰': 'lapin',
      '🐼': 'panda',
      '🦊': 'renard',
      '🐸': 'grenouille',
      '🐯': 'tigre',
      '🐨': 'koala',
      '🐷': 'cochon',
      '🐵': 'singe',
      '🦄': 'licorne',
      '🐙': 'pieuvre',
      '🐳': 'baleine',
      '🐲': 'dragon',
      '⚔️': 'sabre',
      '🦸': 'héros',
      '🧙': 'mage',
      '👒': 'chapeau',
      '🍥': 'ramen',
      '🐉': 'dragon',
      '🧛': 'vampire',
      '🧝': 'elfe',
      '👾': 'alien',
      '🤖': 'robot',
      '👽': 'extraterrestre',
      '🎃': 'citrouille',
      '💀': 'crâne',
      '🦉': 'hibou',
      '🐺': 'loup',
      '🦋': 'papillon',
    };
    return labels[emoji] ?? '';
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
              _FramedAvatar(
                size: 86,
                emoji: _avatarEmoji,
                bytes: _photoBytes,
                frame: _frame,
                accent: Color(_colorValue ?? cs.primary.toARGB32()),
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
                  for (final genre in _genres)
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


class _FramedAvatar extends StatelessWidget {
  const _FramedAvatar({
    required this.size,
    required this.emoji,
    required this.bytes,
    required this.frame,
    required this.accent,
  });

  final double size;
  final String emoji;
  final Uint8List? bytes;
  final String frame;
  final Color accent;

  Color get _ring => switch (frame) {
    'gold' => const Color(0xFFFFD60A),
    'neon' => const Color(0xFF64D2FF),
    'sakura' => const Color(0xFFFF8FBF),
    'crown' => const Color(0xFFFFC857),
    'stars' => const Color(0xFFB8C0FF),
    _ => accent,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasFrame = frame != 'none';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.surfaceContainerHigh,
        border: hasFrame
            ? Border.all(color: _ring, width: size * 0.045)
            : null,
        boxShadow: hasFrame
            ? [
                BoxShadow(
                  color: _ring.withValues(alpha: 0.35),
                  blurRadius: size * 0.28,
                  spreadRadius: frame == 'halo' ? size * 0.04 : 0,
                ),
              ]
            : null,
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

class _AvatarSearchField extends StatelessWidget {
  const _AvatarSearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 19,
            color: cs.onSurface.withValues(alpha: 0.45),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: TextStyle(fontSize: 14.5, color: cs.onSurface),
              cursorColor: cs.primary,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: TextStyle(
                  fontSize: 14.5,
                  color: cs.onSurface.withValues(alpha: 0.32),
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              onPressed: () {
                controller.clear();
                onChanged('');
              },
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: cs.onSurface.withValues(alpha: 0.45),
              ),
            ),
        ],
      ),
    );
  }
}

class _FrameChoice extends StatelessWidget {
  const _FrameChoice({
    required this.frame,
    required this.label,
    required this.emoji,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final String frame;
  final String label;
  final String emoji;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.12)
              : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? accent
                : cs.outlineVariant.withValues(alpha: 0.18),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _FramedAvatar(
              size: 38,
              emoji: emoji,
              bytes: null,
              frame: frame,
              accent: accent,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? accent : cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorChoice extends StatelessWidget {
  const _ColorChoice({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? cs.onSurface : Colors.transparent,
            width: 3,
          ),
        ),
        child: selected
            ? const Icon(Icons.check_rounded, size: 20, color: Colors.white)
            : null,
      ),
    );
  }
}

class _GenreCard extends StatelessWidget {
  const _GenreCard({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 112,
        padding: const EdgeInsets.all(16),
        alignment: Alignment.bottomLeft,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? accent
                : cs.outlineVariant.withValues(alpha: 0.16),
            width: selected ? 2 : 1,
          ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: selected
                ? [accent.withValues(alpha: 0.55), accent.withValues(alpha: 0.12)]
                : [
                    cs.surfaceContainerHigh,
                    cs.surfaceContainerHigh.withValues(alpha: 0.65),
                  ],
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : cs.onSurface,
          ),
        ),
      ),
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
