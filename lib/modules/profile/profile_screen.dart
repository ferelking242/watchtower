import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/profile/account_avatar.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'package:watchtower/modules/profile/auth_flow.dart';
import 'package:watchtower/modules/profile/profile_onboarding_screen.dart';
import 'package:watchtower/providers/l10n_providers.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/WatchtowerHome');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = l10nLocalizations(context)!;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: AccountStore.instance,
          builder: (context, _) {
            final store = AccountStore.instance;
            final profile = store.profile;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 20, 4),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _back(context),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.surfaceContainerHigh,
                          ),
                          child: Icon(
                            Broken.arrow_left_2,
                            size: 20,
                            color: cs.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Profil',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: cs.onSurface,
                        ),
                      ),
                      const Spacer(),
                      if (profile.signedIn)
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ProfileOnboardingScreen(),
                            ),
                          ),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cs.surfaceContainerHigh,
                            ),
                            child: Icon(
                              Broken.edit_2,
                              size: 19,
                              color: cs.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
                    children: [
                      _ProfileHero(
                        name: profile.signedIn ? profile.name : 'Invité',
                        handle: profile.signedIn
                            ? (profile.displayHandle.isEmpty
                                  ? '@membre'
                                  : profile.displayHandle)
                            : 'Sans compte',
                        email: profile.email,
                        signedIn: profile.signedIn,
                        onLogin: () => showLoginSheet(context),
                        onEdit: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ProfileOnboardingScreen(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _ProfileXpCard(store: store),
                      const SizedBox(height: 24),
                      _SectionTitle(
                        title: 'Succès',
                        trailing: '${_unlockedCount(store)} / 4',
                      ),
                      const SizedBox(height: 10),
                      _AchievementsGrid(store: store),
                      const SizedBox(height: 24),
                      _SectionTitle(title: 'Mon compte'),
                      const SizedBox(height: 10),
                      _ActionGroup(
                        children: [
                          _ActionRow(
                            icon: Broken.presention_chart,
                            label: l10n.statistics,
                            onTap: () => context.push('/statistics'),
                          ),
                          _ActionRow(
                            icon: Broken.setting,
                            label: l10n.account_settings,
                            onTap: () => context.push('/settings'),
                          ),
                          _ActionRow(
                            icon: Broken.moon,
                            label: 'Apparence',
                            onTap: () => context.push('/appearance'),
                          ),
                          if (profile.signedIn)
                            _ActionRow(
                              icon: Broken.lock,
                              label: 'Mot de passe',
                              onTap: () => context.push('/account/password'),
                            ),
                          _ActionRow(
                            icon: Broken.folder_open,
                            label: 'Stockage',
                            onTap: () => context.push('/dataAndStorage'),
                          ),
                          _ActionRow(
                            icon: Broken.share,
                            label: l10n.share,
                            onTap: () => SharePlus.instance.share(
                              ShareParams(
                                text: 'Découvre Watchtower, mon app de suivi '
                                    'anime, manga et musique.',
                              ),
                            ),
                          ),
                          _ActionRow(
                            icon: Broken.info_circle,
                            label: l10n.about,
                            onTap: () => context.push('/about'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (profile.signedIn)
                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await store.signOut();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Tu es déconnecté.'),
                                  ),
                                );
                              }
                            },
                            icon: Icon(Broken.logout, size: 19),
                            label: const Text('Se déconnecter'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: cs.error,
                              side: BorderSide(
                                color: cs.error.withValues(alpha: 0.3),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(25),
                              ),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: () => showLoginSheet(context),
                            style: FilledButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(25),
                              ),
                            ),
                            child: const Text(
                              'Connexion ou inscription',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static int _unlockedCount(AccountStore store) {
    return [
      store.achievementProfile,
      store.achievementLevel2,
      store.achievementReader,
      store.achievementCollector,
    ].where((value) => value).length;
  }
}

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.name,
    required this.handle,
    required this.email,
    required this.signedIn,
    required this.onLogin,
    required this.onEdit,
  });

  final String name;
  final String handle;
  final String email;
  final bool signedIn;
  final VoidCallback onLogin;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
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
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        children: [
          AccountAvatar(size: 100, borderColor: cs.primary, borderWidth: 2),
          const SizedBox(height: 14),
          Text(
            name,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            handle,
            style: TextStyle(
              fontSize: 14,
              color: cs.onSurface.withValues(alpha: 0.55),
            ),
          ),
          if (signedIn && email.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              email,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (signedIn)
            TextButton.icon(
              onPressed: onEdit,
              icon: const Icon(Broken.edit_2, size: 17),
              label: const Text('Modifier le profil'),
              style: TextButton.styleFrom(
                foregroundColor: cs.primary,
              ),
            )
          else
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: onLogin,
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(23),
                  ),
                ),
                child: const Text(
                  'Connexion ou inscription',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProfileXpCard extends StatelessWidget {
  const _ProfileXpCard({required this.store});

  final AccountStore store;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  'Niveau ${store.level}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: cs.primary,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${store.xpInLevel} / ${store.xpToNext} XP',
                style: TextStyle(
                  fontSize: 12.5,
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: store.progress),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 5,
                backgroundColor: cs.onSurface.withValues(alpha: 0.10),
                valueColor: AlwaysStoppedAnimation(cs.primary),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            store.level == 1
                ? 'Gagne de l’XP en regardant un épisode ou en lisant un chapitre.'
                : 'Encore ${store.xpToNext - store.xpInLevel} XP pour le niveau ${store.level + 1}.',
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementsGrid extends StatelessWidget {
  const _AchievementsGrid({required this.store});

  final AccountStore store;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Premier profil', Broken.user, store.achievementProfile),
      ('Niveau 2', Broken.medal, store.achievementLevel2),
      ('Lecteur assidu', Broken.book_1, store.achievementReader),
      ('Explorateur', Broken.category, store.achievementCollector),
    ];
    return GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final item in items)
          _AchievementCard(
            label: item.$1,
            icon: item.$2,
            unlocked: item.$3,
          ),
      ],
    );
  }
}

class _AchievementCard extends StatelessWidget {
  const _AchievementCard({
    required this.label,
    required this.icon,
    required this.unlocked,
  });

  final String label;
  final IconData icon;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: unlocked
              ? cs.primary.withValues(alpha: 0.35)
              : cs.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        children: [
          Icon(
            unlocked ? icon : Broken.lock,
            size: 21,
            color: unlocked
                ? cs.primary
                : cs.onSurface.withValues(alpha: 0.25),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: unlocked
                    ? cs.onSurface
                    : cs.onSurface.withValues(alpha: 0.35),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: cs.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const Spacer(),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              fontSize: 12.5,
              color: cs.onSurface.withValues(alpha: 0.4),
            ),
          ),
      ],
    );
  }
}

class _ActionGroup extends StatelessWidget {
  const _ActionGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            children[index],
            if (index != children.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 52,
                color: cs.outlineVariant.withValues(alpha: 0.14),
              ),
          ],
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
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
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(icon, size: 21, color: cs.primary),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
              ),
              Icon(
                Broken.arrow_right_3,
                size: 16,
                color: cs.onSurface.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
