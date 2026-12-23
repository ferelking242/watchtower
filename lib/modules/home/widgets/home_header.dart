import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/profile/account_avatar.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'package:watchtower/modules/profile/auth_flow.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Tab definitions — must stay in sync with _HomeTab in watchtower_home_screen
// ─────────────────────────────────────────────────────────────────────────────

/// Number of pills in the home tab row. The labels are resolved at render time
/// by [homeTabLabel] so the tab row follows the app locale.
const kHomeTabs = 12;

/// Anime sits right after Series; Music follows it.
String homeTabLabel(BuildContext context, int index) {
  final l10n = context.l10n;
  switch (index) {
    case 1:
      return l10n.home_tab_movie;
    case 2:
      return l10n.home_tab_series;
    case 3:
      return l10n.home_tab_anime;
    case 4:
      return l10n.home_tab_music;
    case 5:
      return l10n.home_tab_asia;
    case 6:
      return l10n.home_tab_kids;
    case 7:
      return l10n.home_tab_western;
    case 8:
      return l10n.home_tab_africa;
    case 9:
      return l10n.home_tab_tv_short;
    case 10:
      return l10n.home_tab_football;
    case 11:
      return l10n.home_tab_games;
    default:
      return l10n.home_tab_all;
  }
}

// Icons kept for potential future use but not shown in tab bar (Seanime style — text only)
const kHomeTabIcons = <int, IconData>{
  0: Icons.all_inclusive_rounded,
  1: Icons.movie_creation_rounded,
  2: Icons.live_tv_rounded,
  3: Icons.headphones_rounded,   // Musique
  4: Icons.animation_rounded,
  5: Icons.language_rounded,
  6: Icons.child_care_rounded,
  7: Icons.public_rounded,
  8: Icons.flag_rounded,
  9: Icons.timer_rounded,
  10: Icons.sports_soccer_rounded,
  11: Icons.videogame_asset_rounded,
};

// ─────────────────────────────────────────────────────────────────────────────
// Account 3-D button — exported for LibraryHeaderBar
// ─────────────────────────────────────────────────────────────────────────────

class Account3DButton extends StatelessWidget {
  final VoidCallback onTap;
  final double size;
  const Account3DButton({super.key, required this.onTap, this.size = 42});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: AccountStore.instance,
      builder: (context, _) => TvTapRow(
        onTap: onTap,
        borderRadius: size / 2,
        semanticLabel: 'Mon compte',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.primary.withValues(alpha: 0.92),
                cs.tertiary.withValues(alpha: 0.88),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: cs.primary.withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.20),
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.all(3),
          child: AccountAvatar(size: size - 6),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Account bottom sheet
// ─────────────────────────────────────────────────────────────────────────────

void showAccountSheet(BuildContext context, {Widget? marketplaceOptions}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AccountSheet(marketplaceOptions: marketplaceOptions),
  );
}

class _AccountSheet extends StatelessWidget {
  const _AccountSheet({this.marketplaceOptions});

  /// Extra rows the Marketplace adds to the same account surface, so the
  /// account box stays one component instead of a second copy living in the
  /// extension catalogue.
  final Widget? marketplaceOptions;

  void _close(BuildContext context) => Navigator.of(context).pop();

  void _go(BuildContext context, String route) {
    _close(context);
    context.push(route);
  }

  void _comingSoon(BuildContext context, String label) {
    final messenger = ScaffoldMessenger.of(context);
    _close(context);
    messenger.showSnackBar(
      SnackBar(content: Text('$label bientôt disponible')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
    final profile = AccountStore.instance.profile;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        // Rows are ListTiles: they paint their ink on the nearest Material, so
        // the coloured container below must not be their Material ancestor.
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            top: false,
            child: TvSheetFocus(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Votre compte',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        _RoundSheetButton(
                          icon: Broken.close_circle,
                          onTap: () => _close(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _ProfileCard(
                      name: profile.signedIn ? profile.name : 'Invité',
                      subtitle: profile.signedIn
                          ? (profile.displayHandle.isEmpty
                                ? 'Profil, photo et succès'
                                : profile.displayHandle)
                          : 'Sans compte · vos données restent sur cet appareil',
                      onTap: () {
                        if (profile.signedIn) {
                          _go(context, '/profile');
                        } else {
                          final rootContext = Navigator.of(
                            context,
                            rootNavigator: true,
                          ).context;
                          _close(context);
                          showLoginSheet(rootContext);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _XpCard(color: cs.primary, surface: cs.surfaceContainerHigh),
                    const SizedBox(height: 12),
                    GridView.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.7,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _AccountActionCard(
                          icon: Broken.task_square,
                          label: 'Ma liste',
                          onTap: () => _go(context, '/Library'),
                        ),
                        _AccountActionCard(
                          icon: Broken.clock,
                          label: 'Reprendre la lecture',
                          onTap: () => _go(context, '/history'),
                        ),
                        _AccountActionCard(
                          icon: Broken.presention_chart,
                          label: l10n.statistics,
                          onTap: () => _go(context, '/statistics'),
                        ),
                        _AccountActionCard(
                          icon: Broken.messages_2,
                          label: 'Communauté',
                          onTap: () => _comingSoon(context, 'Communauté'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(
                      color: cs.outlineVariant.withValues(alpha: 0.3),
                      height: 1,
                    ),
                    if (marketplaceOptions != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Marketplace',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          color: cs.onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                      const SizedBox(height: 2),
                      marketplaceOptions!,
                    ],
                    _AccountRow(
                      icon: Broken.setting,
                      label: l10n.account_settings,
                      onTap: () => _go(context, '/settings'),
                    ),
                    _AccountRow(
                      icon: Broken.login,
                      label: profile.signedIn
                          ? 'Se déconnecter'
                          : 'Connexion ou inscription',
                      onTap: () {
                        if (profile.signedIn) {
                          AccountStore.instance.signOut();
                          _close(context);
                        } else {
                          final rootContext = Navigator.of(
                            context,
                            rootNavigator: true,
                          ).context;
                          _close(context);
                          showLoginSheet(rootContext);
                        }
                      },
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
}

class _RoundSheetButton extends StatelessWidget {
  const _RoundSheetButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TvTapRow(
      onTap: onTap,
      borderRadius: 22,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cs.surfaceContainerHigh,
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.2),
          ),
        ),
        child: Icon(icon, size: 20, color: cs.primary),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.subtitle,
    required this.onTap,
  });

  final String name;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.14),
          ),
        ),
        child: Row(
          children: [
            const AccountAvatar(size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.35,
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
    );
  }
}

class _XpCard extends StatelessWidget {
  const _XpCard({required this.color, required this.surface});

  final Color color;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: AccountStore.instance,
      builder: (context, _) {
        final store = AccountStore.instance;
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Niveau ${store.level}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${store.xpInLevel} / ${store.xpToNext} XP',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: store.progress),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => Stack(
                    children: [
                      LinearProgressIndicator(
                        value: value,
                        minHeight: 4,
                        backgroundColor: cs.onSurface.withValues(alpha: 0.10),
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AccountActionCard extends StatelessWidget {
  const _AccountActionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: cs.primary),
            const Spacer(),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 22, color: cs.primary),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
